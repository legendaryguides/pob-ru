#!/usr/bin/env bash
# Runs every spec/System/*_spec.lua in its own luarun process and prints a summary.
#   tools/luarun/run-all.sh [output dir]
set -u
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="${1:-$here/bin/results}"
exe="$here/bin/out/luarun.exe"
[ -x "$exe" ] || dotnet build "$here" -c Release -o "$here/bin/out" > /dev/null
mkdir -p "$out"
failedFiles=0
for spec in "$root"/spec/System/*_spec.lua; do
	name="$(basename "$spec" .lua)"
	timeout 900 "$exe" "../spec/System/$name.lua" < /dev/null > "$out/$name.txt" 2>&1
	code=$?
	summary="$(grep -E '^[0-9]+ passed' "$out/$name.txt" | tail -1)"
	[ -z "$summary" ] && summary="$(grep -m1 -E '^ERROR' "$out/$name.txt")"
	[ $code -ne 0 ] && failedFiles=$((failedFiles + 1))
	printf '%-45s exit %-3s %s\n' "$name" "$code" "$summary"
done
echo "files with failures: $failedFiles"
exit $(( failedFiles > 0 ))
