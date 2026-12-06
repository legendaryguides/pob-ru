// Collects GitHub repository statistics into CSV files that accumulate over time.

import fs from 'node:fs';
import path from 'node:path';

const outDir = process.argv[2];
const token = process.env.GITHUB_TOKEN;
const repo = process.env.GITHUB_REPOSITORY;
const api = (process.env.GITHUB_API_URL || 'https://api.github.com').replace(/\/$/, '');

if (!outDir || !token || !repo) {
	console.error('Usage: GITHUB_TOKEN=... GITHUB_REPOSITORY=owner/name node collect-traffic.mjs <out-dir>');
	process.exit(2);
}
fs.mkdirSync(outDir, { recursive: true });

async function get(url) {
	const res = await fetch(url.startsWith('http') ? url : `${api}/repos/${repo}${url}`, {
		headers: {
			Authorization: `Bearer ${token}`,
			Accept: 'application/vnd.github+json',
			'X-GitHub-Api-Version': '2022-11-28',
			'User-Agent': 'traffic-collector',
		},
	});
	if (!res.ok) {
		let hint = '';
		if (res.status === 403 || res.status === 404) {
			hint = '\nThe traffic API needs a token with "Administration: read" on the repository (see tools/metrics/README.md).';
		}
		throw new Error(`GET ${url}: ${res.status} ${await res.text()}${hint}`);
	}
	const next = /<([^>]+)>;\s*rel="next"/.exec(res.headers.get('link') || '');
	return { body: await res.json(), next: next && next[1] };
}

async function getAll(url) {
	const items = [];
	for (let page = url; page; ) {
		const { body, next } = await get(page);
		items.push(...body);
		page = next;
	}
	return items;
}

// --- CSV ---

function csvField(v) {
	const s = String(v ?? '');
	return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

function parseCsv(text) {
	const rows = [];
	let row = [], field = '', quoted = false;
	for (let i = 0; i < text.length; i++) {
		const c = text[i];
		if (quoted) {
			if (c === '"' && text[i + 1] === '"') { field += '"'; i++; }
			else if (c === '"') quoted = false;
			else field += c;
		} else if (c === '"') quoted = true;
		else if (c === ',') { row.push(field); field = ''; }
		else if (c === '\n') { row.push(field.replace(/\r$/, '')); rows.push(row); row = []; field = ''; }
		else field += c;
	}
	if (field !== '' || row.length) { row.push(field); rows.push(row); }
	return rows;
}

function readCsv(name, header) {
	const file = path.join(outDir, name);
	if (!fs.existsSync(file)) return [];
	const rows = parseCsv(fs.readFileSync(file, 'utf8'));
	if (rows.length && rows[0].join(',') !== header.join(',')) {
		throw new Error(`${name}: unexpected header ${rows[0].join(',')}`);
	}
	return rows.slice(1);
}

function writeCsv(name, header, rows) {
	const lines = [header, ...rows].map(r => r.map(csvField).join(','));
	fs.writeFileSync(path.join(outDir, name), lines.join('\n') + '\n');
}

// Daily series: a newer value for the same date wins (today's count grows during the day).
function mergeDaily(name, items) {
	const header = ['date', 'count', 'uniques'];
	const byDate = new Map(readCsv(name, header).map(r => [r[0], r]));
	for (const it of items) {
		const date = it.timestamp.slice(0, 10);
		byDate.set(date, [date, it.count, it.uniques]);
	}
	writeCsv(name, header, [...byDate.values()].sort((a, b) => a[0].localeCompare(b[0])));
}

// Snapshot tables: rows of an earlier run on the same day are replaced.
function putSnapshot(name, header, snapshot, rows) {
	const kept = readCsv(name, header).filter(r => r[0] !== snapshot);
	writeCsv(name, header, [...kept, ...rows.map(r => [snapshot, ...r])]);
}

// --- collect ---

const snapshot = new Date().toISOString().slice(0, 10);

const views = (await get('/traffic/views?per=day')).body;
const clones = (await get('/traffic/clones?per=day')).body;
const referrers = (await get('/traffic/popular/referrers')).body;
const paths = (await get('/traffic/popular/paths')).body;
const releases = await getAll('/releases?per_page=100');
const info = (await get('')).body;

mergeDaily('views.csv', views.views);
mergeDaily('clones.csv', clones.clones);
putSnapshot('referrers.csv', ['snapshot', 'referrer', 'count', 'uniques'], snapshot,
	referrers.map(r => [r.referrer, r.count, r.uniques]));
putSnapshot('paths.csv', ['snapshot', 'path', 'count', 'uniques'], snapshot,
	paths.map(p => [p.path, p.count, p.uniques]));
const downloads = releases.flatMap(rel => rel.assets.map(a => [rel.tag_name, a.name, a.download_count]));
putSnapshot('downloads.csv', ['snapshot', 'tag', 'asset', 'downloads'], snapshot, downloads);
putSnapshot('repo.csv', ['snapshot', 'stars', 'forks', 'watchers', 'open_issues'], snapshot,
	[[info.stargazers_count, info.forks_count, info.subscribers_count, info.open_issues_count]]);

// --- summary ---

const totalDownloads = downloads.reduce((s, d) => s + d[2], 0);
const summary = [
	`### Traffic ${repo}, ${snapshot}`,
	'',
	'| Metric (last 14 days) | Count | Unique |',
	'|---|---|---|',
	`| Views | ${views.count} | ${views.uniques} |`,
	`| Clones | ${clones.count} | ${clones.uniques} |`,
	'',
	`Release downloads (all time): ${totalDownloads}. Stars: ${info.stargazers_count}.`,
	'',
	referrers.length ? '| Referrer | Count | Unique |\n|---|---|---|\n' +
		referrers.map(r => `| ${r.referrer} | ${r.count} | ${r.uniques} |`).join('\n') : 'No referrers.',
	'',
].join('\n');
console.log(summary);
if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, summary + '\n');
