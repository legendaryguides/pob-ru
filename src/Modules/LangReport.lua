-- Path of Building
--
-- Module: Lang Report
-- Coverage of the Russian translation: how much of the data the Lang lookups translate,
-- with the lines and names that stay English. Written to a text file:
--   - in the program: devMode and the environment variable POB_RU_REPORT=1 (runtime/ru-report.txt);
--   - without the program: tools/luarun/ru-report.sh.
--
local t_insert = table.insert
local t_sort = table.sort

local report = { }

local function hasCyrillic(text)
	return text and text:find("[\208\209]") ~= nil
end

-- Counter with a list of what was not translated; repeats of a missed text are counted
local function newCounter(title)
	return { title = title, total = 0, translated = 0, missed = { }, missedOrder = { } }
end

local function count(counter, ok, text, weight)
	weight = weight or 1
	counter.total = counter.total + weight
	if ok then
		counter.translated = counter.translated + weight
	elseif text then
		if not counter.missed[text] then
			counter.missed[text] = 0
			t_insert(counter.missedOrder, text)
		end
		counter.missed[text] = counter.missed[text] + 1
	end
end

local function sortedKeys(tbl)
	local keys = { }
	for key in pairs(tbl) do
		t_insert(keys, key)
	end
	t_sort(keys)
	return keys
end

-- Visible mod lines of each item group, as the tooltip shows them
local function visibleLines(item, group)
	local lines, modLines = { }, { }
	for _, modLine in ipairs(group) do
		if item:GetModLineVariantCount(modLine) > 0 then
			t_insert(lines, modLine.line)
			t_insert(modLines, modLine)
		end
	end
	return lines, modLines
end

local function countModLines(counter, lines, context)
	for _, group in ipairs(L.modLineGroups(lines, context)) do
		count(counter, group.translated, not group.translated and lines[group.first] or nil, group.count)
	end
end

function report.build()
	local bases = newCounter("Base names (data.itemBases)")
	for name, list in pairs(data.itemBasesByName) do
		-- skip names from before 1.0 (data.renamedBases): aliases of the renamed bases
		if list[1].name == name then
			count(bases, hasCyrillic(L.base(name)), name)
		end
	end

	local uniqueNames = newCounter("Unique names")
	local uniqueLines = newCounter("Unique mod lines (selected variant)")
	for _, list in pairs(data.uniques) do
		for _, raw in ipairs(list) do
			local item = new("Item"):Item(raw, "UNIQUE", true)
			if item.title then
				count(uniqueNames, hasCyrillic(L.uniqueName(item.title)), item.title)
			end
			for _, group in ipairs({ item.enchantModLines, item.implicitModLines, item.explicitModLines }) do
				local lines, modLines = visibleLines(item, group)
				countModLines(uniqueLines, lines, function(index)
					return L.itemContext(item, modLines[index])
				end)
			end
		end
	end

	local affixNames = newCounter("Affix names (prefixes and suffixes)")
	local affixLines = newCounter("Affix mod lines")
	for _, category in ipairs(sortedKeys(data.itemMods)) do
		for _, id in ipairs(sortedKeys(data.itemMods[category])) do
			local mod = data.itemMods[category][id]
			if type(mod) == "table" and (mod.type == "Prefix" or mod.type == "Suffix") then
				if mod.affix and mod.affix ~= "" then
					count(affixNames, L.affix(id) ~= nil, category .. ":" .. id .. " (" .. mod.affix .. ")")
				end
				local lines = { }
				for _, line in ipairs(mod) do
					t_insert(lines, line)
				end
				countModLines(affixLines, lines, function(index)
					return { order = mod.statOrder and mod.statOrder[index] }
				end)
			end
		end
	end

	local gemNames = newCounter("Gem names")
	for _, gem in pairs(data.gems) do
		count(gemNames, hasCyrillic(L.gemName(gem)), gem.name)
	end

	-- Passive tree of the latest version, as the tree tab shows it
	local nodeNames = newCounter("Passive tree node names")
	local nodeLines = newCounter("Passive tree stat lines")
	local tree = main and main.tree and main.tree[latestTreeVersion]
	if tree then
		for _, id in ipairs(sortedKeys(tree.nodes)) do
			local node = tree.nodes[id]
			if node.dn and node.type ~= "ClassStart" and node.type ~= "OnlyImage" then
				count(nodeNames, hasCyrillic(L.nodeName(node)), node.dn)
				for _, group in ipairs(L.nodeLineGroups(node.sd or { })) do
					count(nodeLines, group.translated, not group.translated and node.sd[group.first] or nil, group.count)
				end
			end
		end
	end

	return { bases, uniqueNames, uniqueLines, affixNames, affixLines, gemNames, nodeNames, nodeLines }
end

function report.format(counters)
	local out = { "Russian translation coverage", "" }
	for _, counter in ipairs(counters) do
		local share = counter.total > 0 and counter.translated / counter.total * 100 or 100
		t_insert(out, string.format("%-40s %6d of %6d  %5.1f%%", counter.title, counter.translated, counter.total, share))
	end
	for _, counter in ipairs(counters) do
		if #counter.missedOrder > 0 then
			t_insert(out, "")
			t_insert(out, string.format("== %s: not translated (%d distinct)", counter.title, #counter.missedOrder))
			-- Most frequent first
			t_sort(counter.missedOrder, function(a, b)
				if counter.missed[a] ~= counter.missed[b] then
					return counter.missed[a] > counter.missed[b]
				end
				return a < b
			end)
			for _, text in ipairs(counter.missedOrder) do
				local times = counter.missed[text]
				t_insert(out, times > 1 and string.format("%s  [x%d]", text, times) or text)
			end
		end
	end
	local missing = sortedKeys(L.missing)
	if #missing > 0 then
		t_insert(out, "")
		t_insert(out, string.format("== Lookups without a translation in this session (L.missing, %d)", #missing))
		for _, key in ipairs(missing) do
			t_insert(out, key)
		end
	end
	return table.concat(out, "\n") .. "\n"
end

-- Builds the report and writes it to path; returns the summary lines
function report.write(path)
	local counters = report.build()
	local text = report.format(counters)
	local file, err = io.open(path, "wb")
	if not file then
		ConPrintf("Lang report: cannot write %s: %s", path, tostring(err))
		return
	end
	file:write(text)
	file:close()
	ConPrintf("Lang report written to %s", path)
	return text:match("^(.-)\n\n==") or text
end

return report
