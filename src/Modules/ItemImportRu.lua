-- Path of Building
--
-- Module: Item Import Ru
-- Turns the text of an item copied in the Russian game client (Ctrl+C) into the English item
-- text PoB parses: headers and properties by the client's own captions (UI.lua), names by the
-- generated name tables, mod lines by ModLineTranslator in the Russian -> English direction.
-- Only for input: items are stored and shown from the English text as before.
--
local t_insert = table.insert
local t_concat = table.concat
local utf8 = require("lua-utf8")

local M = { }

local function hasCyrillic(text)
	return text and text:find("[\208\209]") ~= nil
end
M.hasCyrillic = hasCyrillic

local function trim(text)
	return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function escapePattern(text)
	return (text:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

local glyphs = LoadModule("Modules/LangGlyphs")

-- Characters the fonts lack (« » — …) are replaced as in Lang.lua; the pasted text too
local function loadLang(name)
	local ok, tbl = pcall(LoadModule, "Lang/ru/" .. name)
	return ok and type(tbl) == "table" and glyphs.table(tbl) or { }
end

-- Maps built on first use
local maps
local function getMaps()
	if maps then
		return maps
	end
	maps = { }
	-- Header and property captions: Russian (as the client writes them) -> English
	maps.captions = { }
	for _, english in ipairs({
		"Item Class", "Rarity", "Item Level", "Sockets", "Quality", "Level", "Spirit", "Charm Slots",
		"Armour", "Evasion Rating", "Energy Shield", "Runic Ward", "Physical Damage", "Elemental Damage",
		"Chaos Damage", "Critical Hit Chance", "Attacks per Second", "Reload Time", "Chance to Block",
		"Limited to", "Radius", "Weapon Range", "Note",
	}) do
		local russian = T(english)
		if russian ~= english then
			maps.captions[utf8.lower(russian)] = english
		end
	end
	maps.rarities = { }
	for _, english in ipairs({ "Normal", "Magic", "Rare", "Unique" }) do
		maps.rarities[utf8.lower(T(english))] = english
	end
	maps.flags = { }
	for _, english in ipairs({ "Corrupted", "Unidentified", "Mirrored", "Sanctified", "Twice Corrupted" }) do
		maps.flags[T(english)] = english
	end
	maps.requires = T("Requires: ")
	maps.attributes = { }
	for _, english in ipairs({ "Str", "Dex", "Int", "Strength", "Dexterity", "Intelligence", "Level" }) do
		maps.attributes[T(english)] = english
	end
	-- Names: Russian -> English
	maps.bases, maps.baseList = { }, { }
	for english, entry in pairs(loadLang("Bases")) do
		if data.itemBasesByName[english] then
			local key = utf8.lower(entry.name)
			-- Prefer a base without a variant suffix when names repeat
			if not maps.bases[key] or #english < #maps.bases[key] then
				maps.bases[key] = english
			end
		end
	end
	for key, english in pairs(maps.bases) do
		t_insert(maps.baseList, { key = key, english = english })
	end
	-- Longest names first: a magic name contains the base among other words
	table.sort(maps.baseList, function(a, b) return #a.key > #b.key end)
	-- Rare names: Russian adjective form -> English prefixes, Russian noun -> English suffixes
	maps.rareAdjectives, maps.rareNouns = { }, { }
	local rareNames = loadLang("RareNames")
	for english, forms in pairs(rareNames.prefixes or { }) do
		for form, russian in pairs(forms) do
			maps.rareAdjectives[russian] = maps.rareAdjectives[russian] or { }
			t_insert(maps.rareAdjectives[russian], { english = english, form = form })
		end
	end
	for english, entry in pairs(rareNames.suffixes or { }) do
		maps.rareNouns[entry.name] = maps.rareNouns[entry.name] or { }
		t_insert(maps.rareNouns[entry.name], { english = english, inflection = entry.inflection or "MS" })
	end
	maps.uniques = { }
	for english, russian in pairs(loadLang("Uniques")) do
		maps.uniques[russian] = english
	end
	maps.itemClasses = { }
	for english, russian in pairs(loadLang("ItemClasses")) do
		maps.itemClasses[russian] = english
	end
	-- Skill names for "Grants Skill" lines
	maps.skills = { }
	for _, gem in pairs(data.gems) do
		maps.skills[L.gemName(gem)] = maps.skills[L.gemName(gem)] or gem.name
	end
	for _, grantedEffect in pairs(data.skills) do
		local russian = grantedEffect.name and L.skill(grantedEffect, "name")
		if russian and not maps.skills[russian] then
			maps.skills[russian] = grantedEffect.name
		end
	end
	-- "Дарует умение: {0} {1} уровня" -> pattern with the skill name and level captures
	maps.grants = { }
	for _, english in ipairs({ "Grants Skill: Level {1} {0}", "Grants Skill: {0}" }) do
		local russian = T(english)
		if russian ~= english then
			local order = { }
			local pattern = "^" .. escapePattern(russian):gsub("{(%d)}", function(i)
				t_insert(order, tonumber(i))
				return i == "1" and "(%S+)" or "(.+)"
			end) .. "$"
			t_insert(maps.grants, { pattern = pattern, order = order, english = english })
		end
	end
	-- Item lines the client writes from ClientStrings (flask and charm properties): Russian
	-- pattern -> English text, so PoB treats them as for an item copied in the English client
	maps.lineTemplates = { }
	for _, english in ipairs({
		"Recovers {0} Life over {1} Second", "Recovers {0} Life over {1} Seconds",
		"Recovers {0} Life every {1} Second", "Recovers {0} Life every {1} Seconds",
		"Recovers {0} Mana over {1} Second", "Recovers {0} Mana over {1} Seconds",
		"Recovers {0} Mana every {1} Second", "Recovers {0} Mana every {1} Seconds",
		"Lasts {0} Second", "Lasts {0} Seconds", "Protects you from {0} Damage from Hits",
		"Consumes {0} of {1} Charge on use", "Consumes {0} of {1} Charges on use",
		"Currently has {0} Charge", "Currently has {0} Charges",
		"Currently has {0} of {1} Charge", "Currently has {0} of {1} Charges",
	}) do
		local russian = T(english)
		if russian ~= english then
			local order = { }
			local pattern = "^" .. escapePattern(russian):gsub("{(%d)}", function(i)
				t_insert(order, tonumber(i))
				return "(%S+)"
			end) .. "$"
			t_insert(maps.lineTemplates, { pattern = pattern, order = order, english = english })
		end
	end
	return maps
end

-- English text of a flask or charm property line, or nil. The Russian singular and plural
-- texts are the same ("за {1} сек."), so the English singular is taken only for a count of 1
-- (the last value: "over {1} Second", "Currently has {0} Charge")
local function translateLineTemplate(line)
	for _, rule in ipairs(getMaps().lineTemplates) do
		local captures = { line:match(rule.pattern) }
		if captures[1] then
			local values = { }
			local last = 0
			for i, index in ipairs(rule.order) do
				values[index] = captures[i]
				last = math.max(last, index)
			end
			local singular = rule.english:match(" Second$") or rule.english:match(" Charge$") or rule.english:match(" Charge on use$")
			if not singular or tonumber(values[last]) == 1 then
				return (rule.english:gsub("{(%d)}", function(i) return values[tonumber(i)] or "" end))
			end
		end
	end
end

-- Advanced copy (Ctrl+Alt+C) writes the roll range after a value: "25(20-30)" -> "25".
-- Decimals with a comma ("1,50") -> "1.50", as PoB and the stat descriptions write them.
local function normaliseValues(line)
	return (line:gsub("(%d)%(%-?[%d%.,]+%-%-?[%d%.,]+%)", "%1"):gsub("(%d),(%d)", "%1.%2"))
end

-- English name of a rare item named by the game ("Роковая петля" -> "Doom Loop"): the adjective
-- form must agree with the noun. nil for other names (a player's own name stays as it is).
local function englishRareName(title)
	local m = getMaps()
	for pos in title:gmatch("() ") do
		local adjective, noun = title:sub(1, pos - 1), title:sub(pos + 1)
		for _, suffix in ipairs(m.rareNouns[noun] or { }) do
			for _, prefix in ipairs(m.rareAdjectives[adjective] or { }) do
				if prefix.form == suffix.inflection then
					return prefix.english .. suffix.english
				end
			end
		end
	end
end

local function translateCaption(caption)
	return getMaps().captions[utf8.lower(trim(caption))]
end

local function englishBase(name)
	return getMaps().bases[utf8.lower(trim(name))]
end

-- A base name inside a magic or normal item name ("Бурлящий совершенный флакон жизни зелени")
local function findBase(name)
	local lower = utf8.lower(name)
	for _, entry in ipairs(getMaps().baseList) do
		if lower:find(entry.key, 1, true) then
			return entry.english
		end
	end
end

local function translateGrants(line)
	for _, rule in ipairs(getMaps().grants) do
		local captures = { line:match(rule.pattern) }
		if captures[1] then
			local values = { }
			for i, index in ipairs(rule.order) do
				values[index] = captures[i]
			end
			local skill = getMaps().skills[values[0]]
			if skill then
				return (rule.english:gsub("{(%d)}", function(i)
					return i == "0" and skill or values[tonumber(i)]
				end))
			end
		end
	end
end

-- "Требуется: Уровень 65, 120 Сил" -> "Requires: Level 65, 120 Str"
local function translateRequires(rest)
	local attributes = getMaps().attributes
	return "Requires: " .. rest:gsub("[\128-\255%a]+", function(word)
		return attributes[word] or word
	end)
end

-- Mod lines with a trailing tag the client writes in English: "... (implicit)"
local function splitTag(line)
	local body, tag = line:match("^(.-)(%s%(%a+%))$")
	if body and hasCyrillic(body) then
		return body, tag
	end
	return line, ""
end

-- Is this the text of an item copied in the Russian client? (a Russian "Rarity" or
-- "Item Class" caption in the first lines; an English item with a Russian rare name is not)
function M.isRussianItem(raw)
	if not hasCyrillic(raw) then
		return false
	end
	local n = 0
	for line in raw:gmatch("[^\n]+") do
		local caption = line:match("^%s*(.-):")
		local english = caption and hasCyrillic(caption) and translateCaption(caption)
		if english == "Rarity" or english == "Item Class" then
			return true
		end
		n = n + 1
		if n >= 3 then
			break
		end
	end
	return false
end

-- Converts the Russian item text; returns the English text and the lines that could not be
-- translated (kept out of the result). Text without Cyrillic is returned unchanged.
function M.toEnglish(raw)
	if not hasCyrillic(raw) then
		return raw, { }
	end
	local m = getMaps()
	raw = glyphs.text(raw)
	local reverse = LoadModule("Modules/ModLineTranslator").reverseForScope()
	local lines = { }
	for line in (raw:gsub("\r", "") .. "\n"):gmatch("([^\n]*)\n") do
		line = trim(line)
		-- Advanced copy: "{ Префикс ... }" headers of modifiers carry nothing PoB needs
		if line ~= "" and not line:match("^{.*}$") then
			t_insert(lines, normaliseValues(line))
		end
	end
	local out, dropped = { }, { }
	local rarity
	local i = 1
	-- Header: item class, rarity and the name lines
	local caption, value = (lines[i] or ""):match("^(.-):%s*(.*)$")
	if caption and translateCaption(caption) == "Item Class" then
		t_insert(out, "Item Class: " .. (m.itemClasses[value] or value))
		i = i + 1
	end
	caption, value = (lines[i] or ""):match("^(.-):%s*(.*)$")
	if caption and translateCaption(caption) == "Rarity" then
		rarity = m.rarities[utf8.lower(value)] or value
		t_insert(out, "Rarity: " .. rarity)
		i = i + 1
		if rarity == "Unique" or rarity == "Rare" then
			local title, base = lines[i], lines[i + 1]
			if base and base ~= "--------" and englishBase(base) then
				t_insert(out, rarity == "Unique" and (m.uniques[title] or title) or englishRareName(title) or title)
				t_insert(out, englishBase(base))
				i = i + 2
			elseif title and englishBase(title) then
				-- Unidentified: only the base
				t_insert(out, englishBase(title))
				i = i + 1
			end
		elseif lines[i] then
			t_insert(out, englishBase(lines[i]) or findBase(lines[i]) or lines[i])
			i = i + 1
		end
	end
	-- Body: separators, properties, flags, requirements and mod lines
	while i <= #lines do
		local line = lines[i]
		local consumed = 1
		caption, value = line:match("^(.-):%s*(.*)$")
		local englishCaption = caption and translateCaption(caption)
		if line == "--------" or not hasCyrillic(line) then
			t_insert(out, line)
		elseif m.flags[line] then
			t_insert(out, m.flags[line])
		elseif line:sub(1, #m.requires) == m.requires then
			t_insert(out, translateRequires(line:sub(#m.requires + 1)))
		elseif translateLineTemplate(line) then
			t_insert(out, translateLineTemplate(line))
		elseif englishCaption then
			t_insert(out, englishCaption .. ": " .. value)
		else
			local body, tag = splitTag(line)
			local grants = translateGrants(body)
			if grants then
				t_insert(out, grants .. tag)
			else
				-- A modifier can span several lines; tags only end single lines
				local block = { body }
				local j = i + 1
				while lines[j] and lines[j] ~= "--------" and hasCyrillic(lines[j]) and select(2, splitTag(lines[j])) == "" and #block < 6 do
					t_insert(block, lines[j])
					j = j + 1
				end
				local english, count = reverse.translate(block, 1)
				if english then
					for k, englishLine in ipairs(english) do
						t_insert(out, englishLine .. (k == #english and tag or ""))
					end
					consumed = count
				else
					t_insert(dropped, line)
				end
			end
		end
		i = i + consumed
	end
	return t_concat(out, "\n"), dropped
end

-- sanitiseText for an imported item: Cyrillic (a rare item's own name) is kept, the rest of
-- the text is cleaned as usual
function M.sanitise(text)
	local out = { }
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		local withoutCyrillic = line:gsub("[\208\209][\128-\191]", "")
		if hasCyrillic(line) and not withoutCyrillic:find("[\128-\255]") then
			t_insert(out, line)
		else
			t_insert(out, sanitiseText(line) or line)
		end
	end
	return t_concat(out, "\n")
end

return M
