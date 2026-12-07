-- Russian translation check for CI. Run from src/:
--   CI:      cd src; luajit ../tools/ci/ru-translation.lua   (LUA_PATH as for HeadlessWrapper)
--   locally: tools/luarun/ru-check.sh
-- Fails (exit code 1) when:
--   - src/Lang/ru/UI.lua has a key twice, a character the fonts do not have, or a client Id
--     that ClientStrings.lua does not have (run langRu in Dat View), or a Russian text uses a
--     word the game does not (tools/ci/ru-terms.lua: "противник" for "враг" and so on);
--   - a generated file in src/Lang/ru has a character the fonts do not have and
--     Modules/LangGlyphs.lua does not replace;
--   - a literal T("...") / Tf("...") / L.ui("...") in Classes/ or Modules/ has no key in UI.lua;
--   - the coverage report (Modules/LangReport.lua) finds an untranslated text that
--     tools/ci/ru-baseline.txt does not list.
-- Environment:
--   RU_UPDATE_BASELINE=1  rewrite tools/ci/ru-baseline.txt from the current report;
--   RU_REPORT_PATH        also write the full coverage report there;
--   GITHUB_STEP_SUMMARY   the summary in Markdown is appended there (set by GitHub Actions).
if not build then
	dofile("HeadlessWrapper.lua")
end
if __mainObject__.promptMsg or not build then
	-- HeadlessWrapper has already printed the startup error
	print("The program did not start, the translation was not checked")
	os.exit(1)
end

local t_insert = table.insert
local baselinePath = "../tools/ci/ru-baseline.txt"
local errors, notes = { }, { }

local function readFile(path)
	local file = io.open(path, "rb")
	if not file then
		return nil
	end
	local text = file:read("*a")
	file:close()
	return text
end

local function addError(group, text)
	errors[group] = errors[group] or { }
	t_insert(errors[group], text)
end

local errorGroups = {
	"UI.lua: repeated keys",
	"UI.lua: characters the fonts do not have",
	"UI.lua: client Ids missing from ClientStrings.lua (run langRu in Dat View)",
	"Literal T()/Tf()/L.ui() texts without a key in UI.lua",
	"Untranslated texts that tools/ci/ru-baseline.txt does not list",
	"Generated Lang/ru files: characters the fonts do not have (add them to Modules/LangGlyphs.lua)",
	"UI.lua: words the game does not use (tools/ci/ru-terms.lua)",
}

-- 1. src/Lang/ru/UI.lua
local uiSource = readFile("Lang/ru/UI.lua")
local ui = dofile("Lang/ru/UI.lua")
local clientStrings = dofile("Lang/ru/ClientStrings.lua")
-- The fonts have ASCII and Cyrillic only (no — – « » ’ … − ·)
local glyphs = LoadModule("Modules/LangGlyphs")
local seen = { }
local lineNo = 0
for line in (uiSource .. "\n"):gmatch("([^\n]*)\n") do
	lineNo = lineNo + 1
	local literal = line:match("^%s*%[(\".-[^\\]\")%]%s*=") or line:match("^%s*%[(\"\")%]%s*=")
	if literal then
		local ok, key = pcall(function() return loadstring("return " .. literal)() end)
		if ok and key then
			if seen[key] then
				addError(errorGroups[1], string.format("line %d (first at line %d): %s", lineNo, seen[key], key))
			else
				seen[key] = lineNo
			end
		end
	end
	if not line:match("^%s*%-%-") and glyphs.undrawable(line) then
		addError(errorGroups[2], string.format("line %d: %s", lineNo, line:gsub("^%s+", "")))
	end
end
for key, entry in pairs(ui) do
	if type(entry) == "table" and entry.client and not clientStrings[entry.client] then
		addError(errorGroups[3], entry.client .. "  (" .. key .. ")")
	end
end

-- 1a. Terms: the Russian texts of UI.lua use the words of the game (tools/ci/ru-terms.lua)
do
	local utf8lib = require("lua-utf8")
	local terms = dofile("../tools/ci/ru-terms.lua")
	local lineNumber = 0
	for line in (uiSource .. "\n"):gmatch("([^\n]*)\n") do
		lineNumber = lineNumber + 1
		local literal = not line:match("^%s*%-%-") and line:match("%]%s*=%s*(\".*\")%s*,?%s*$")
		local chunk = literal and loadstring("return " .. literal)
		local ok, text = false, nil
		if chunk then
			ok, text = pcall(chunk)
		end
		if ok and type(text) == "string" then
			local lower = utf8lib.lower(text)
			for _, rule in ipairs(terms) do
				local checked = lower
				for _, exception in ipairs(rule.except or { }) do
					checked = checked:gsub(exception, "")
				end
				local start = 1
				while true do
					local pos = checked:find(rule.avoid, start, true)
					if not pos then
						break
					end
					-- Only at the start of a word: no Cyrillic letter (two bytes) right before it
					if not checked:sub(pos - 2, pos - 1):match("^[\208\209][\128-\191]$") then
						addError(errorGroups[7], string.format("line %d: '%s' -> '%s': %s", lineNumber, rule.avoid, rule.use, text:gsub("\n", " / ")))
						break
					end
					start = pos + 1
				end
			end
		end
	end
end

-- 1b. Generated files: what is left after Modules/LangGlyphs.lua replaced characters on load
local isWindows = package.config:sub(1, 1) == "\\"
do
	local langCommand = isWindows and 'dir /s /b /a-d "Lang\\ru\\*.lua"' or "find Lang/ru -name '*.lua'"
	local found = { }
	local function scan(value, file, seenTables)
		if type(value) == "string" then
			local char = glyphs.undrawable(value)
			if char and not found[char] then
				found[char] = string.format("%s: %s", file, require("lua-utf8").sub(value, 1, 60))
			end
		elseif type(value) == "table" and not seenTables[value] then
			seenTables[value] = true
			for _, item in pairs(value) do
				scan(item, file, seenTables)
			end
		end
	end
	for path in io.popen(langCommand):lines() do
		local relPath = path:gsub("\\", "/"):match("(Lang/ru/.+)%.lua$")
		if relPath and relPath ~= "Lang/ru/UI" then
			local ok, tbl = pcall(LoadModule, relPath)
			if ok and type(tbl) == "table" then
				scan(glyphs.table(tbl), relPath:match("[^/]+$"), { })
			end
		end
	end
	for char, example in pairs(found) do
		local codes = { }
		for i = 1, #char do
			t_insert(codes, char:byte(i))
		end
		addError(errorGroups[6], string.format("bytes %s in %s", table.concat(codes, " "), example))
	end
end

-- 2. Literal texts passed to the translation functions
local listCommand = isWindows and 'dir /s /b /a-d "Classes\\*.lua" "Modules\\*.lua"' or "find Classes Modules -name '*.lua'"
local files = { }
for path in io.popen(listCommand):lines() do
	t_insert(files, path)
end
table.sort(files)
local literalCount = 0
for _, path in ipairs(files) do
	local text = readFile(path) or ""
	for name, key in text:gmatch("[^%w_.:]([TL][%.%w]*)%(%s*\"([^\"\\]*)\"") do
		-- Texts without letters ("{0} ", ": ") are glue, not captions
		if (name == "T" or name == "Tf" or name == "L.ui") and key:find("%a") then
			literalCount = literalCount + 1
			if ui[key] == nil then
				addError(errorGroups[4], (path:match("[^\\/]+$") or path) .. ": " .. name .. "(\"" .. key .. "\")")
			end
		end
	end
end

-- 3. Coverage against the baseline list
local langReport = LoadModule("Modules/LangReport")
local counters = langReport.build()

-- Baseline: "== <counter title>" followed by its untranslated texts, line breaks as \n
local function escape(text)
	return (text:gsub("\\", "\\\\"):gsub("\n", "\\n"))
end
local function formatBaseline()
	local out = {
		"# Texts the Russian translation does not cover yet. CI (tools/ci/ru-translation.lua) fails",
		"# on an untranslated text that is not listed here. Rewrite: RU_UPDATE_BASELINE=1 tools/luarun/ru-check.sh",
	}
	for _, counter in ipairs(counters) do
		t_insert(out, "")
		t_insert(out, "== " .. counter.title)
		local texts = { }
		for text in pairs(counter.missed) do
			t_insert(texts, escape(text))
		end
		table.sort(texts)
		for _, text in ipairs(texts) do
			t_insert(out, text)
		end
	end
	return table.concat(out, "\n") .. "\n"
end

if os.getenv("RU_UPDATE_BASELINE") == "1" then
	local file = assert(io.open(baselinePath, "wb"))
	file:write(formatBaseline())
	file:close()
	t_insert(notes, "Baseline rewritten: tools/ci/ru-baseline.txt")
end

local baseline = { }
local section
for line in (readFile(baselinePath) or ""):gmatch("([^\r\n]*)\r?\n") do
	local title = line:match("^== (.+)$")
	if title then
		section = title
		baseline[section] = baseline[section] or { }
	elseif section and line ~= "" and not line:match("^#") then
		baseline[section][line] = true
	end
end
local fixedCount = 0
for _, counter in ipairs(counters) do
	local listed = baseline[counter.title] or { }
	for text in pairs(counter.missed) do
		if not listed[escape(text)] then
			addError(errorGroups[5], counter.title .. ": " .. text:gsub("\n", " / "))
		end
	end
	for text in pairs(listed) do
		local found = false
		for missed in pairs(counter.missed) do
			if escape(missed) == text then
				found = true
				break
			end
		end
		if not found then
			fixedCount = fixedCount + 1
		end
	end
end
if fixedCount > 0 then
	t_insert(notes, string.format("%d texts from the baseline are translated now; remove them: RU_UPDATE_BASELINE=1 tools/luarun/ru-check.sh", fixedCount))
end

-- Output
local reportPath = os.getenv("RU_REPORT_PATH")
if reportPath and reportPath ~= "" then
	langReport.write(reportPath)
end

local summary = { "## Russian translation", "", "| What | Translated | Share |", "|---|---|---|" }
local consoleLines = { "Russian translation" }
for _, counter in ipairs(counters) do
	local share = counter.total > 0 and counter.translated / counter.total * 100 or 100
	t_insert(summary, string.format("| %s | %d of %d | %.1f%% |", counter.title, counter.translated, counter.total, share))
	t_insert(consoleLines, string.format("  %-40s %6d of %6d  %5.1f%%", counter.title, counter.translated, counter.total, share))
end
t_insert(consoleLines, string.format("  Literal T()/Tf()/L.ui() texts checked: %d", literalCount))
t_insert(summary, "")
t_insert(summary, string.format("Literal T()/Tf()/L.ui() texts checked: %d", literalCount))

local failed = false
for _, group in ipairs(errorGroups) do
	local list = errors[group]
	if list then
		failed = true
		table.sort(list)
		t_insert(consoleLines, "")
		t_insert(consoleLines, string.format("ERROR %s (%d):", group, #list))
		t_insert(summary, "")
		t_insert(summary, string.format("### %s (%d)", group, #list))
		t_insert(summary, "")
		for _, text in ipairs(list) do
			t_insert(consoleLines, "  " .. text)
			t_insert(summary, "- `" .. text:gsub("`", "'") .. "`")
		end
	end
end
for _, note in ipairs(notes) do
	t_insert(consoleLines, "")
	t_insert(consoleLines, note)
	t_insert(summary, "")
	t_insert(summary, note)
end
print(table.concat(consoleLines, "\n"))

local summaryPath = os.getenv("GITHUB_STEP_SUMMARY")
if summaryPath and summaryPath ~= "" then
	local file = io.open(summaryPath, "ab")
	if file then
		file:write(table.concat(summary, "\n") .. "\n")
		file:close()
	end
end

if failed then
	print("\nRussian translation check failed")
	os.exit(1)
end
print("\nRussian translation check passed")
