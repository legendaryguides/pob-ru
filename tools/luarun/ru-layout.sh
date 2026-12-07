#!/usr/bin/env bash
# Layout check of the Russian captions (tools/ci/ru-layout.lua): captions shrunk a lot or not
# fitting, measured with the real fonts. RU_LAYOUT_STRICT=1 fails on a caption that does not fit.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
exe="$here/bin/out/luarun.exe"
[ -x "$exe" ] || dotnet build "$here" -c Release -o "$here/bin/out" > /dev/null
"$exe" ../tools/ci/ru-layout.lua < /dev/null | sed -n '/^Russian captions/,$p' | grep -v "passed, .* failed, .* pending"
exit "${PIPESTATUS[0]}"
