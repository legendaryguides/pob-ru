-- Path of Building
--
-- Module: Mod Line Translator
-- Translates an English mod line ("+15 to maximum Life") into the Russian one by
-- matching it against the English stat description templates, recovering the stat values
-- and describing them again with the Russian variants (StatDescriber). Display only:
-- item data, the passive tree, builds and exports keep the English text.
--
local ipairs = ipairs
local pairs = pairs
local t_insert = table.insert
local t_concat = table.concat
local m_floor = math.floor

-- Items use stat_descriptions; other scopes (passive_skill_stat_descriptions, ...) get
-- their own translator with M.forScope
local ITEM_SCOPE = "stat_descriptions"
local MAX_LINES = 6

local M = { }

-- A value as shown in a mod line: 15, +15, -1.5, (10-19), +(10-19), -(4-2), (-10--5)
local VALUE = "([%+%-]?%(?[%-%d%.]+%)?)"

local function escapePattern(text)
	return (text:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- Key used to find templates: the first word made of letters (Latin or Cyrillic)
local utf8lib = require("lua-utf8")
local function wordKey(text)
	local word = text:match("[%a\128-\255']+")
	return word and utf8lib.lower(word)
end

local function roundRaw(x)
	return m_floor(x * 1e6 + 0.5) / 1e6
end


-- Templates of one stat description file, built on first use and shared by every
-- translator whose scope chain includes the file:
-- { list = every English variant in file order, byWord = first word -> templates,
--   orderByIndex = description index -> statOrder (item scope), indexByStat = stat -> index }
-- reverse: templates from the Russian variants (Russian line -> English line)
local fileTemplates = { }
local function getFileTemplates(scopeName, reverse)
	local cacheKey = reverse and (scopeName .. "#ru") or scopeName
	if fileTemplates[cacheKey] then
		return fileTemplates[cacheKey]
	end
	local file = { list = { }, byWord = { }, orderByIndex = { }, indexByStat = { } }
	fileTemplates[cacheKey] = file
	local isItemScope = scopeName == ITEM_SCOPE
	local scope = data.describeStats.getScope(scopeName)
	-- statOrder in mod data counts descriptions only (the exporter skips no_description entries)
	local order = 0
	for index, description in ipairs(scope) do
		if description[1] then
			order = order + 1
			file.orderByIndex[index] = order
			for _, stat in ipairs(description.stats or { }) do
				file.indexByStat[stat] = file.indexByStat[stat] or index
			end
		end
		if description[1] and description.stats then
			local isLocal = false
			for _, stat in ipairs(description.stats) do
				isLocal = isLocal or stat:match("^local_") ~= nil
			end
			-- gem_quality variants are kept: some mod texts in PoB data come from them
			-- ("increased Spirit Reservation Efficiency"); they are tried last
			local variants = description[1]
			if reverse then
				local ruDescription = scope.ru and scope.ru[index]
				variants = ruDescription and ruDescription[1] or { }
			end
			for _, variant in ipairs(variants) do
				-- Lines of a multi-line description are separated by a line break (or a literal "\n")
				local text = variant.text:gsub("\\n", "\n")
				local pattern = { "^" }
				local slots = { }
				local pos = 1
				-- Placeholders: {0}, {1}, {0:+d}, {}, {:+d}
				for before, _, valueIndex, _, after in text:gmatch("()({(%d*)(:?[%+%-]?d?)})()") do
					t_insert(pattern, escapePattern(text:sub(pos, before - 1)))
					t_insert(pattern, VALUE)
					t_insert(slots, tonumber(valueIndex ~= "" and valueIndex or 0) + 1)
					pos = after
				end
				t_insert(pattern, escapePattern(text:sub(pos)))
				t_insert(pattern, "$")
				local _, lineBreaks = text:gsub("\n", "")
				local template = {
					scopeName = scopeName,
					index = index,
					-- statOrder is what item mod data uses; other files have no such numbering
					order = isItemScope and order or nil,
					isLocal = isLocal,
					description = description,
					variants = variants,
					variant = variant,
					reverse = reverse,
					quality = variant.gem_quality or nil,
					pattern = t_concat(pattern),
					slots = slots,
					lines = lineBreaks + 1,
				}
				t_insert(file.list, template)
				local key = wordKey(text:gsub("{[^}]*}", " ")) or ""
				file.byWord[key] = file.byWord[key] or { }
				t_insert(file.byWord[key], template)
			end
		end
	end
	return file
end

-- "+(10-19)" -> { min = 10, max = 19 }
local function parseValue(text)
	local sign, body = text:match("^([%+%-]?)(.*)$")
	local min, max
	local inner = body:match("^%((.*)%)$")
	if inner then
		min, max = inner:match("^(%-?[%d%.]+)%-(%-?[%d%.]+)$")
		min, max = tonumber(min), tonumber(max)
	else
		min = tonumber(body)
		max = min
	end
	if not min or not max then
		return nil
	end
	if sign == "-" then
		min, max = -min, -max
	end
	return { min = min, max = max }
end

-- Inverse of StatDescriber's applySpecial: displayed value -> stat value
local scale = {
	divide_by_two_0dp = 2, divide_by_three = 3, divide_by_four = 4, divide_by_five = 5, divide_by_six = 6,
	divide_by_ten_0dp = 10, divide_by_ten_1dp = 10, divide_by_ten_1dp_if_required = 10, divide_by_twelve = 12,
	divide_by_fifteen_0dp = 15, divide_by_twenty = 20, divide_by_fifty = 50,
	divide_by_one_hundred = 100, divide_by_one_hundred_0dp = 100, divide_by_one_hundred_1dp = 100,
	divide_by_one_hundred_2dp_if_required = 100, divide_by_one_hundred_2dp = 100,
	divide_by_one_thousand = 1000, divide_by_ten_thousand_1dp = 10000,
	per_minute_to_per_second = 60, per_minute_to_per_second_0dp = 60, per_minute_to_per_second_1dp = 60,
	per_minute_to_per_second_2dp_if_required = 60, per_minute_to_per_second_2dp = 60,
	milliseconds_to_seconds = 1000, milliseconds_to_seconds_0dp = 1000, milliseconds_to_seconds_1dp = 1000,
	milliseconds_to_seconds_2dp = 1000, milliseconds_to_seconds_2dp_if_required = 1000, milliseconds_to_seconds_halved = 2000,
	deciseconds_to_seconds = 10,
	["30%_of_value"] = 1 / 0.3, ["60%_of_value"] = 1 / 0.6,
	times_one_point_five = 1 / 1.5, double = 1 / 2, multiply_by_four = 1 / 4, multiply_by_ten = 1 / 10,
	times_twenty = 1 / 20, multiply_by_one_hundred = 1 / 100,
	divide_by_one_hundred_and_negate = -100, multiply_by_four_and_negate = -1 / 4, negate_and_double = -1 / 2,
	negate = -1,
}
local noOp = { reminderstring = true, canonical_line = true, canonical_stat = true }

local function invertSpecial(val, spec)
	local v = val[spec.v]
	if noOp[spec.k] then
		return true
	end
	if not v then
		return false
	end
	local factor = scale[spec.k]
	local f
	if factor then
		f = function(x) return x * factor end
	elseif spec.k == "invert_chance" then
		f = function(x) return 100 - x end
	elseif spec.k == "one_hundred_divide_by_value" then
		f = function(x) return x ~= 0 and 100 / x or 0 end
	elseif spec.k == "multiplicative_damage_modifier" then
		f = function(x) return x - 100 end
	elseif spec.k == "multiplicative_permyriad_damage_modifier" then
		f = function(x) return (x - 100) * 100 end
	elseif spec.k == "plus_two_hundred" then
		f = function(x) return x - 200 end
	else
		return false -- not invertible (e.g. mod_value_to_item_class)
	end
	local a, b = roundRaw(f(v.min)), roundRaw(f(v.max))
	-- Functions that flip the sign also swap the ends of a range
	if a > b then
		a, b = b, a
	end
	v.min, v.max = a, b
	return true
end

-- A value for a stat the text does not show, so the variant's limits still match
local function valueForLimit(limit)
	if limit[1] == "!" then
		-- "!|0": any value but 0
		return (limit[2] or 0) + 1
	elseif type(limit[1]) == "number" then
		return limit[1]
	elseif type(limit[2]) == "number" then
		return limit[2]
	end
	return 1
end

-- Decimals written the same way: PoB shows some values with trailing zeros ("0.20")
local function normaliseNumbers(text)
	return (text:gsub("%d+%.%d+", function(number)
		return string.format("%g", tonumber(number))
	end))
end

local function sameLines(a, b)
	return normaliseNumbers(t_concat(a, "\n")) == normaliseNumbers(t_concat(b, "\n"))
end

-- Russian lines for the English text (lines joined with "\n") if it matches template
local function tryTemplate(template, text, englishLines)
	local captures = { text:match(template.pattern) }
	if not captures[1] and #template.slots > 0 then
		return nil
	end
	if #template.slots == 0 and not text:match(template.pattern) then
		return nil
	end
	-- Displayed values by value index
	local val = { }
	for i, slot in ipairs(template.slots) do
		local value = parseValue(captures[i])
		if not value then
			return nil
		end
		if val[slot] and (val[slot].min ~= value.min or val[slot].max ~= value.max) then
			return nil
		end
		val[slot] = value
	end
	-- Displayed values -> stat values
	local variant = template.variant
	for i = #variant, 1, -1 do
		if not invertSpecial(val, variant[i]) then
			return nil
		end
	end
	local stats = { }
	local raw = { }
	for i, stat in ipairs(template.description.stats) do
		local v = val[i] or { min = valueForLimit(variant.limit[i] or { }), max = valueForLimit(variant.limit[i] or { }) }
		raw[i] = { min = v.min, max = v.max }
		stats[stat] = v.min == v.max and v.min or { min = v.min, max = v.max }
	end
	-- The variant StatDescriber would pick for these values must be this one
	if data.describeStats.matchLimit(template.variants, raw, template.quality) ~= variant then
		return nil
	end
	local english = data.describeStats.describeDescriptor(template.scopeName, template.index, stats, template.quality, true)
	local russian, isRussian = data.describeStats.describeDescriptor(template.scopeName, template.index, stats, template.quality)
	if not english or not isRussian then
		return nil
	end
	-- Rendering the source text again must give the original line (catches number formats);
	-- the other language is the result
	if template.reverse then
		return sameLines(russian, englishLines) and english or nil
	end
	return sameLines(english, englishLines) and russian or nil
end

-- Numbers and ranges replaced by "#", so a rolled line finds the mod it came from
local function normaliseLine(text)
	return (text:gsub("%(%-?[%d%.]+%-%-?[%d%.]+%)", "#"):gsub("%-?%d+%.?%d*", "#"):gsub("[%+%-]#", "#"))
end

-- Normalised mod text -> set of statOrders, from all item mod tables
local modOrders
local function getModOrders()
	if not modOrders then
		modOrders = { }
		for _, mods in pairs(data.itemMods) do
			for _, mod in pairs(mods) do
				if type(mod) == "table" and mod.statOrder then
					for i, line in ipairs(mod) do
						local order = mod.statOrder[i]
						if type(line) == "string" and order then
							local key = normaliseLine(line)
							modOrders[key] = modOrders[key] or { }
							modOrders[key][order] = true
						end
					end
				end
			end
		end
	end
	return modOrders
end

-- Several descriptions can have the same English text but different Russian ones
-- (a local mod on the item: "повышение брони", a global one: "увеличение брони")
local function choose(candidates, context, text)
	local pool = candidates
	local function keep(predicate)
		local kept = { }
		for _, candidate in ipairs(pool) do
			if predicate(candidate) then
				t_insert(kept, candidate)
			end
		end
		if kept[1] then
			pool = kept
		end
	end
	-- The trade site says whether its stat is local ("(Local)")
	if #pool > 1 and context and context.isLocal ~= nil then
		keep(function(c) return c.isLocal == context.isLocal end)
	end
	if #pool > 1 and context and context.order then
		keep(function(c) return c.order == context.order end)
	end
	if #pool > 1 then
		local orders = getModOrders()[normaliseLine(text)]
		if orders then
			keep(function(c) return orders[c.order] end)
		end
	end
	if #pool > 1 and context and context.isLocalCapable ~= nil then
		keep(function(c) return c.isLocal == context.isLocalCapable end)
	end
	return pool[1]
end

-- English skill or gem name -> Russian name
local skillNames
local function russianSkillName(name)
	if not skillNames then
		skillNames = { }
		for _, gemData in pairs(data.gems) do
			skillNames[gemData.name] = skillNames[gemData.name] or L.gemName(gemData)
		end
		for _, grantedEffect in pairs(data.skills) do
			if grantedEffect.name and not skillNames[grantedEffect.name] then
				skillNames[grantedEffect.name] = L.skill(grantedEffect, "name")
			end
		end
	end
	return skillNames[name]
end

-- "Grants Skill: Level (1-20) Herald of Ash" is written by PoB, not a stat description
local function translateGrantedSkill(line)
	local level, name = line:match("^Grants Skill: Level (%S+) (.+)$")
	if not level then
		name = line:match("^Grants Skill: (.+)$")
	end
	local ruName = name and russianSkillName(name)
	if not ruName or ruName == name then
		return nil
	end
	if level then
		return Tf("Grants Skill: Level {1} {0}", ruName, level)
	end
	return Tf("Grants Skill: {0}", ruName)
end


-- Russian lead-in of radius jewel lines ("Notable Passive Skills in Radius also grant "),
-- taken from a game description that starts with it
local radiusPrefixes = { }
local function radiusPrefix(kind)
	if radiusPrefixes[kind] == nil then
		radiusPrefixes[kind] = false
		local lead = kind .. " Passive Skills in Radius also grant {0}"
		for _, template in ipairs(getFileTemplates(ITEM_SCOPE).list) do
			local stat = template.description.stats[1]
			if not template.quality and template.variant.text:sub(1, #lead) == lead and #template.description.stats == 1 then
				local russian, isRussian = data.describeStats.describeDescriptor(ITEM_SCOPE, template.index, { [stat] = 7 })
				local prefix = isRussian and russian[1] and russian[1]:match("^(.-)7")
				if prefix and prefix ~= "" then
					radiusPrefixes[kind] = prefix
					break
				end
			end
		end
	end
	return radiusPrefixes[kind] or nil
end

-- Descriptions whose value is a passive node (passive_hash): "Allocates {0}", "Passives in Radius
-- of {} can be Allocated without being connected to your tree". PoB writes the node name in the
-- line (on one line, case may differ), so the English text is matched with the name captured.
local function hasPassiveHash(variant)
	for _, entry in ipairs(variant) do
		if type(entry) == "table" and entry.k == "passive_hash" then
			return true
		end
	end
	return false
end

local passiveHashTemplates
local function getPassiveHashTemplates()
	if passiveHashTemplates then
		return passiveHashTemplates
	end
	passiveHashTemplates = { }
	local scope = data.describeStats.getScope(ITEM_SCOPE)
	for _, template in ipairs(getFileTemplates(ITEM_SCOPE).list) do
		local ruDescription = hasPassiveHash(template.variant) and scope.ru[template.index]
		local russian
		for _, variant in ipairs(ruDescription and ruDescription[1] or { }) do
			if not russian and hasPassiveHash(variant) then
				russian = variant.text:gsub("\n", "\n")
			end
		end
		local english = template.variant.text:gsub("\n", "\n"):gsub("%s+", " ")
		local before, after = english:match("^(.-){0?}(.*)$")
		if russian and before and russian:find("{0?}") then
			t_insert(passiveHashTemplates, {
				pattern = "^" .. escapePattern(before:lower()) .. "()(.+)()" .. escapePattern(after:lower()) .. "$",
				russian = russian,
			})
		end
	end
	return passiveHashTemplates
end

-- Russian lines of a passive_hash description, or nil
local function translatePassiveHash(line)
	local normalised = line:gsub("%s+", " ")
	local lower = normalised:lower()
	for _, template in ipairs(getPassiveHashTemplates()) do
		local from, _, to = lower:match(template.pattern)
		local ruName = from and L.nodeNameByEnglish(normalised:sub(from, to - 1))
		if ruName then
			local russian = template.russian:gsub("{0?}", function() return ruName end)
			local lines = { }
			for ruLine in (russian .. "\n"):gmatch("([^\n]*)\n") do
				t_insert(lines, ruLine)
			end
			return lines
		end
	end
end

-- "Grants 4 Passive Skill Point(s)", "100 Passive Skill Points become Weapon Set Skill Points":
-- written by the PoB tree export; the game's texts are in ClientStrings (UI.lua)
local function translatePassivePoints(line)
	local count, key = line:match("^Grants (%d+) Passive Skill Points?$")
	if count then
		key = count == "1" and "Grants {0} Passive Skill Point" or "Grants {0} Passive Skill Points"
	else
		count = line:match("^(%d+) Passive Skill Points? becomes? a?%s?Weapon Set Skill Points?$")
		key = count and (count == "1" and "{0} Passive Skill Point becomes a Weapon Set Skill Point"
			or "{0} Passive Skill Points become Weapon Set Skill Points")
	end
	if key and T(key) ~= key then
		return Tf(key, count)
	end
end

-- A translator for the stat description scope scopeName (with its parent files)
-- reverse: Russian lines -> English lines (import of items copied from the Russian client)
local function newTranslator(scopeName, reverse)
	local translator = { }
	local files
	local cache = { }

	local function getFiles()
		if not files then
			files = { }
			for _, scope in ipairs(data.describeStats.getScope(scopeName).scopeList) do
				t_insert(files, getFileTemplates(scope.name, reverse))
			end
		end
		return files
	end

	-- Matches the English text against the templates of the scope chain: the scope's own
	-- file first, then its parents. Regular variants first, gem_quality ones only when
	-- nothing else matches.
	local function findCandidates(text, englishLines, count)
		local candidates = { }
		for _, file in ipairs(getFiles()) do
			local byWord = file.byWord[wordKey(englishLines[1]) or ""] or { }
			for pass = 1, 2 do
				local wantQuality = pass == 2
				if not candidates[1] then
					for _, template in ipairs(byWord) do
						if template.lines == count and (template.quality == true) == wantQuality then
							local russian = tryTemplate(template, text, englishLines)
							if russian then
								t_insert(candidates, { russian = russian, order = template.order, isLocal = template.isLocal })
							end
						end
					end
				end
			end
			if candidates[1] then
				break
			end
		end
		return candidates
	end

	-- Translates lines[start] (and following lines if the modifier spans several).
	-- context (optional): { order = statOrder known for the line, isLocalCapable = item is a weapon/armour/shield,
	--   isLocal = the stat is known to be local or not (trade site "(Local)"), checked first }
	-- Returns the Russian lines and how many English lines they replace, or nil.
	function translator.translate(lines, start, context)
		local first = lines[start]:gsub("^%s+", ""):gsub("%s+$", "")
		-- "Bonded: <mod>" (shaman runes): the caption is ClientStrings ItemDisplayShamanOnly
		local bondedFrom, bondedTo = "Bonded:", T("Bonded:")
		if reverse then
			bondedFrom, bondedTo = bondedTo, bondedFrom
		end
		if bondedTo ~= bondedFrom and first:sub(1, #bondedFrom + 1) == bondedFrom .. " " then
			local rest = { }
			for i = start, #lines do
				rest[i - start + 1] = lines[i]
			end
			rest[1] = first:sub(#bondedFrom + 2)
			local translated, count = translator.translate(rest, 1, context)
			if translated then
				-- A copy: the translated lines can be cached
				local out = { bondedTo .. " " .. translated[1] }
				for i = 2, #translated do
					out[i] = translated[i]
				end
				return out, count
			end
		end
		-- PoB-written lines ("Grants Skill", "Allocates") only in the English -> Russian direction
		if not reverse then
			local granted = translateGrantedSkill(first)
			if granted then
				return { granted }, 1
			end
			local passiveHash = translatePassiveHash(first)
			if passiveHash then
				return passiveHash, 1
			end
			local points = translatePassivePoints(first)
			if points then
				return { points }, 1
			end
		end
		-- Longest match first: a modifier spanning lines is more specific than its first line alone
		for count = math.min(MAX_LINES, #lines - start + 1), 1, -1 do
			local englishLines = { }
			for i = start, start + count - 1 do
				t_insert(englishLines, (lines[i]:gsub("^%s+", ""):gsub("%s+$", "")))
			end
			local text = t_concat(englishLines, "\n")
			local candidates = cache[text]
			if candidates == nil then
				candidates = findCandidates(text, englishLines, count)
				cache[text] = candidates
			end
			if candidates[1] then
				return choose(candidates, context, text).russian, count
			end
		end
		if reverse then
			return nil
		end
		return translator.translateRadiusLine(lines[start])
	end

	-- PoB writes radius jewel mods as the lead-in + the stat text (Data.lua); the game has a
	-- description only for a few of them, so the rest are translated in two parts
	function translator.translateRadiusLine(line)
		local kind, rest = line:match("^%s*(%a+) Passive Skills in Radius also grant (.+)$")
		local prefix = kind and radiusPrefix(kind)
		if not prefix then
			return nil
		end
		local russian = translator.translate({ rest }, 1, { isLocalCapable = false })
		if not russian or #russian ~= 1 then
			return nil
		end
		return { prefix .. russian[1] }, 1
	end

	-- Russian text of one English line (lines of a multi-line result joined with "\n"), or nil
	function translator.translateLine(line, context)
		local russian = translator.translate({ line }, 1, context)
		return russian and t_concat(russian, "\n")
	end

	return translator
end

-- The module itself translates item mod lines (stat_descriptions)
local itemTranslator = newTranslator(ITEM_SCOPE)
M.translate = itemTranslator.translate
M.translateLine = itemTranslator.translateLine
M.translateRadiusLine = itemTranslator.translateRadiusLine

local translators = { [ITEM_SCOPE] = itemTranslator }
function M.forScope(scopeName)
	translators[scopeName] = translators[scopeName] or newTranslator(scopeName)
	return translators[scopeName]
end

-- Russian -> English translator for a scope (item import from the Russian client)
local reverseTranslators = { }
function M.reverseForScope(scopeName)
	scopeName = scopeName or ITEM_SCOPE
	reverseTranslators[scopeName] = reverseTranslators[scopeName] or newTranslator(scopeName, true)
	return reverseTranslators[scopeName]
end

-- statOrder of the first description using the stat (as mod data and modLine.order use it)
function M.descriptionOrder(stat)
	local file = getFileTemplates(ITEM_SCOPE)
	return file.indexByStat[stat] and file.orderByIndex[file.indexByStat[stat]]
end

return M
