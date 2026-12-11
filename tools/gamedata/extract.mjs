// Drop-in replacement for bun_extract_file.exe that downloads PoE2 game files
// from the GGG patch CDN instead of reading an installed Content.ggpk.
//
//   node extract.mjs version
//   node extract.mjs list-files SOURCE
//   node extract.mjs extract-files [--regex] SOURCE OUTPUT_DIR [FILE_PATHS...]
//
// SOURCE is "cdn" (latest patch) or "cdn:<version>", e.g. "cdn:0.5.5.7".
// Without FILE_PATHS the paths (or regexes) are read from stdin, one per line.
// Bundles are cached in .cache/<version> next to this script.

import * as fs from 'node:fs/promises';
import * as path from 'node:path';
import * as net from 'node:net';
import { fileURLToPath } from 'node:url';
import {
	decompressedBundleSize, decompressSliceInBundle,
	readIndexBundle, getFileInfo, toCdnUrl,
} from 'pathofexile-dat/bundles.js';

const CACHE_ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '.cache');

// Every file path in the index. Each 20-byte dirsInfo record (hash u64, offset i32,
// directSize i32, allSize i32) points at the packed paths of one directory's own
// files, so one pass over the records unpacks every path exactly once.
// pathofexile-dat only offers getDirContent, which rescans all records per directory.
function listIndexPaths(pathReps, dirsInfo) {
	const dirs = new DataView(dirsInfo.buffer, dirsInfo.byteOffset, dirsInfo.byteLength);
	const paths = new Set();
	for (let rec = 0; rec + 20 <= dirsInfo.byteLength; rec += 20) {
		const offset = dirs.getInt32(rec + 8, true);
		const directSize = dirs.getInt32(rec + 12, true);
		unpackPaths(pathReps.subarray(offset, offset + directSize), paths);
	}
	return [...paths];
}

// Same as unpackPaths in pathofexile-dat/dist/bundles/index-paths.js (not exported).
// A zero index toggles base mode; in base mode strings are prefixes, otherwise paths.
// A string with index N < bases.length is appended to bases[N].
const UTF8_DECODER = new TextDecoder('utf-8');
function unpackPaths(data, out) {
	const reader = new DataView(data.buffer, data.byteOffset, data.byteLength);
	let offset = 0;
	let baseMode = false;
	let bases = [];
	while (offset <= data.byteLength - 4) {
		const idx = reader.getInt32(offset, true) - 1;
		offset += 4;
		if (idx === -1) {
			baseMode = !baseMode;
			if (baseMode) bases = [];
			continue;
		}
		const nullChar = data.indexOf(0, offset);
		let str = UTF8_DECODER.decode(data.subarray(offset, nullChar));
		offset = nullChar + 1;
		if (idx < bases.length) str = bases[idx] + str;
		if (baseMode) bases.push(str);
		else out.add(str);
	}
}

// Asks the patch server for the current CDN url, e.g. https://patch-poe2.poecdn.com/0.5.5.7/
function fetchLatestVersion() {
	return new Promise((resolve, reject) => {
		const socket = net.connect(13060, 'patch.pathofexile2.com', () => socket.write(Buffer.from([1, 7])));
		let data = Buffer.alloc(0);
		const timer = setTimeout(() => socket.destroy(new Error('patch server timeout')), 10000);
		socket.on('data', chunk => {
			data = Buffer.concat([data, chunk]);
			// The reply is UTF-16 with a 1-byte header
			const match = data.subarray(1).toString('utf16le').match(/https?:\/\/[^/]+\/([\d.]+)\//);
			if (match) {
				clearTimeout(timer);
				socket.destroy();
				resolve(match[1]);
			}
		});
		socket.on('error', err => { clearTimeout(timer); reject(err); });
		socket.on('close', () => { clearTimeout(timer); reject(new Error('patch server closed connection without a version')); });
	});
}

// The CDN refuses requests for a while (HTTP 403 from Akamai) after many downloads in a
// row, and sometimes answers 429/5xx: wait and retry instead of failing at once.
const RETRY_DELAYS = [15, 30, 60, 120, 180, 300];
async function fetchWithRetry(url, options) {
	for (let attempt = 0; ; attempt++) {
		let response;
		try {
			response = await fetch(url, options);
		} catch (err) {
			if (attempt >= RETRY_DELAYS.length) throw err;
			response = { ok: false, status: err.message };
		}
		const retryable = !response.ok && (response.status === 403 || response.status === 429 || !(response.status >= 400 && response.status < 500));
		if (response.ok || !retryable || attempt >= RETRY_DELAYS.length) {
			return response;
		}
		const delay = RETRY_DELAYS[attempt];
		console.error(`HTTP ${response.status} for ${url}, retrying in ${delay} s (${attempt + 1} of ${RETRY_DELAYS.length})`);
		await new Promise(resolve => setTimeout(resolve, delay * 1000));
	}
}

async function resolveVersion(source) {
	const match = source.match(/^cdn(?::(.+))?$/i);
	if (!match) {
		throw new Error(`Unsupported source "${source}", expected "cdn" or "cdn:<version>"`);
	}
	return match[1] && match[1] !== 'latest' ? match[1] : fetchLatestVersion();
}

async function openCdn(version) {
	const cacheDir = path.join(CACHE_ROOT, version);
	try {
		await fs.access(cacheDir);
	} catch {
		// New patch: drop bundles of older versions
		await fs.rm(CACHE_ROOT, { recursive: true, force: true });
		await fs.mkdir(cacheDir, { recursive: true });
	}
	const bundles = new Map();
	async function fetchBundle(name) {
		let bundle = bundles.get(name);
		if (bundle) return bundle;
		const cached = path.join(cacheDir, name.replace(/\//g, '@'));
		try {
			bundle = new Uint8Array(await fs.readFile(cached));
		} catch {
			console.error(`Downloading ${name} ...`);
			const response = await fetchWithRetry(toCdnUrl(version, name));
			if (!response.ok) {
				let hint = '';
				if (response.status === 404) {
					// The CDN only keeps the current patch
					const latest = await fetchLatestVersion().catch(() => null);
					if (latest && latest !== version) {
						hint = `. Patch ${version} is no longer on the CDN, the current one is ${latest}: use source "cdn" or "cdn:${latest}"`;
					}
				}
				throw new Error(`Failed to download ${name}: HTTP ${response.status}${hint}`);
			}
			bundle = new Uint8Array(await response.arrayBuffer());
			await fs.writeFile(cached, bundle);
		}
		bundles.set(name, bundle);
		return bundle;
	}
	function decompress(bundle) {
		const out = new Uint8Array(decompressedBundleSize(bundle));
		decompressSliceInBundle(bundle, 0, out);
		return out;
	}
	const index = readIndexBundle(decompress(await fetchBundle('_.index.bin')));
	let allFiles;
	return {
		bundleOf(filePath) {
			return getFileInfo(filePath, index.bundlesInfo, index.filesInfo)?.bundle ?? '';
		},
		async read(filePath) {
			const info = getFileInfo(filePath, index.bundlesInfo, index.filesInfo);
			if (!info) return null;
			const bundle = await fetchBundle(info.bundle);
			const contents = new Uint8Array(info.size);
			decompressSliceInBundle(bundle, info.offset, contents);
			// Bundle data is only needed once per file group, keep memory in check
			if (bundles.size > 8) bundles.clear();
			return contents;
		},
		listFiles() {
			allFiles ??= listIndexPaths(decompress(index.pathRepsBundle), index.dirsInfo);
			return allFiles;
		},
	};
}

async function readStdinLines() {
	if (process.stdin.isTTY) return [];
	let text = '';
	for await (const chunk of process.stdin) text += chunk;
	return text.split(/\r?\n/).map(line => line.trim()).filter(Boolean);
}

async function main(args) {
	const command = args.shift();
	if (command === 'version') {
		console.log(await fetchLatestVersion());
		return;
	}
	if (command === 'list-files') {
		const version = await resolveVersion(args[0] ?? 'cdn');
		const cdn = await openCdn(version);
		// One console.log per path takes longer than building the list itself
		const files = cdn.listFiles();
		for (let i = 0; i < files.length; i += 100000) {
			const chunk = files.slice(i, i + 100000).join('\n') + '\n';
			if (!process.stdout.write(chunk)) await new Promise(resolve => process.stdout.once('drain', resolve));
		}
		return;
	}
	if (command === 'bundles') {
		// What extracting these files would download: bundle, cached or its size (HEAD request)
		const [source, ...paths] = args;
		const version = await resolveVersion(source ?? 'cdn');
		const cdn = await openCdn(version);
		const cacheDir = path.join(CACHE_ROOT, version);
		const seen = new Map();
		let total = 0;
		for (const filePath of paths.length ? paths : await readStdinLines()) {
			const bundle = cdn.bundleOf(filePath);
			if (!bundle) {
				console.log(`${filePath}\tnot found`);
				continue;
			}
			if (!seen.has(bundle)) {
				let status;
				try {
					await fs.access(path.join(cacheDir, bundle.replace(/\//g, '@')));
					status = 'cached';
				} catch {
					const response = await fetch(toCdnUrl(version, bundle), { method: 'HEAD' });
					const size = Number(response.headers.get('content-length') ?? 0);
					total += size;
					status = `download ${(size / 1048576).toFixed(2)} MB`;
				}
				seen.set(bundle, status);
			}
			console.log(`${filePath}\t${bundle}\t${seen.get(bundle)}`);
		}
		console.log(`To download: ${(total / 1048576).toFixed(2)} MB`);
		return;
	}
	if (command !== 'extract-files') {
		console.error('Usage: extract.mjs version | list-files SOURCE | bundles SOURCE [FILE_PATHS...] | extract-files [--regex] SOURCE OUTPUT_DIR [FILE_PATHS...]');
		process.exitCode = 1;
		return;
	}
	const useRegex = args[0] === '--regex';
	if (useRegex) args.shift();
	const [source, outDir, ...paths] = args;
	const requested = paths.length ? paths : await readStdinLines();
	const version = await resolveVersion(source);
	console.error(`PoE2 patch ${version}`);
	const cdn = await openCdn(version);

	let targets = requested;
	if (useRegex) {
		const regexes = requested.map(pattern => new RegExp(pattern, 'i'));
		targets = cdn.listFiles().filter(file => regexes.some(re => re.test(file)));
	}
	// Files of the same bundle go together so each bundle is loaded once
	const bundleOf = new Map(targets.map(file => [file, cdn.bundleOf(file)]));
	targets = [...targets].sort((a, b) => bundleOf.get(a).localeCompare(bundleOf.get(b)));
	let missing = 0;
	for (const filePath of targets) {
		const contents = await cdn.read(filePath);
		if (!contents) {
			console.error(`Not found: ${filePath}`);
			missing++;
			continue;
		}
		const outPath = path.join(outDir, filePath);
		await fs.mkdir(path.dirname(outPath), { recursive: true });
		await fs.writeFile(outPath, contents);
	}
	console.error(`Extracted ${targets.length - missing} of ${targets.length} files`);
}

main(process.argv.slice(2)).catch(err => {
	console.error(err.message ?? err);
	process.exitCode = 1;
});
