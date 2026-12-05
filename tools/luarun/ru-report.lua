-- Writes the Russian translation coverage report (Modules/LangReport.lua) without the program.
-- Run with tools/luarun/ru-report.sh; the report goes to tools/luarun/bin/ru-report.txt.
local summary = LoadModule("Modules/LangReport").write(LUARUN_DIR .. "/bin/ru-report.txt")
print(summary)
