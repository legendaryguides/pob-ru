#!/usr/bin/env bash
# Russian translation coverage report: tools/luarun/bin/ru-report.txt
set -u
here="$(cd "$(dirname "$0")" && pwd)"
exe="$here/bin/out/luarun.exe"
[ -x "$exe" ] || dotnet build "$here" -c Release -o "$here/bin/out" > /dev/null
mkdir -p "$here/bin"
"$exe" ../tools/luarun/ru-report.lua < /dev/null
