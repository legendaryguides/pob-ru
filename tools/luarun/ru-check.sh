#!/usr/bin/env bash
# Russian translation check, as CI runs it (tools/ci/ru-translation.lua).
# RU_UPDATE_BASELINE=1 tools/luarun/ru-check.sh rewrites tools/ci/ru-baseline.txt.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
exe="$here/bin/out/luarun.exe"
[ -x "$exe" ] || dotnet build "$here" -c Release -o "$here/bin/out" > /dev/null
"$exe" ../tools/ci/ru-translation.lua < /dev/null
