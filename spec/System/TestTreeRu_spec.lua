describe("TestTreeRu", function()
	local function hasCyrillic(s) return s and s:find("[\208\209]") ~= nil end

	before_each(function()
		newBuild()
	end)

	it("shows Russian node names and keeps English ones in the data", function()
		local node = build.spec.tree.nodes[4]
		assert.are.equal("Shock Chance", node.dn)
		assert.are.equal("Шанс наложить шок", L.nodeName(node))
		assert.are.equal("Shock Chance", node.dn)
	end)

	it("names ascendancy start nodes after the ascendancy", function()
		for _, node in pairs(build.spec.tree.nodes) do
			if node.isAscendancyStart and node.dn == "Witchhunter" then
				assert.are.equal("Охотник на ведьм", L.nodeName(node))
				return
			end
		end
		error("Witchhunter start node not found")
	end)

	it("translates node stat lines with the passive tree descriptions", function()
		assert.is_true(hasCyrillic(L.nodeLine("15% increased chance to Shock")))
		local total, translated = 0, 0
		for _, node in pairs(build.spec.tree.nodes) do
			for _, group in ipairs(L.nodeLineGroups(node.sd or { })) do
				total = total + group.count
				translated = translated + (group.translated and group.count or 0)
			end
		end
		assert.is_true(translated / total >= 0.99, translated .. " of " .. total)
	end)

	it("translates Allocates lines", function()
		assert.are.equal("Активирует Порывы ветра", L.modLine("Allocates Gathering Winds"))
	end)

	it("translates passive point lines written by the PoB export", function()
		-- ClientStrings PassiveNodeGrants* (run langRu in Dat View after adding them to UI.lua)
		assert.are.equal("Дарует 1 очко пассивных умений", L.nodeLine("Grants 1 Passive Skill Point"))
		assert.are.equal("Дарует 4 очка(-ов) пассивных умений", L.nodeLine("Grants 4 Passive Skill Point"))
		assert.are.equal("Превращает очков пассивных умений в очки умений для набора оружия: 100",
			L.nodeLine("100 Passive Skill Points become Weapon Set Skill Points"))
	end)

	it("translates other descriptions whose value is a passive node", function()
		-- From Nothing: PoB writes the keystone name into one line
		assert.are.equal("Пассивные умения в радиусе Связь с предками могут быть выбраны без связи с остальным деревом",
			L.modLine("Passives in radius of Ancestral Bond can be Allocated without being connected to your tree"))
		assert.are.equal("Passives in radius of No Such Node can be Allocated without being connected to your tree",
			L.modLine("Passives in radius of No Such Node can be Allocated without being connected to your tree"))
	end)

	it("shows Russian class and ascendancy names in the dropdowns", function()
		local labels = { }
		for _, entry in ipairs(build.controls.classDrop.list) do
			labels[entry.label] = entry
		end
		assert.is_not_nil(labels["Охотница"])
		local ascendancies = { }
		for _, entry in ipairs(labels["Охотница"].ascendancies) do
			ascendancies[entry.label] = true
		end
		assert.is_true(ascendancies["Снайпер"])
		assert.is_true(ascendancies["Нет"])
	end)

	it("finds nodes by Russian and English search text", function()
		local viewer = build.treeTab.viewer
		local node = build.spec.nodes[4]
		viewer.searchParams = { "шанс наложить шок" }
		assert.is_true(viewer:DoesNodeMatchSearchParams(build, node))
		viewer.searchParams = { "shock chance" }
		assert.is_true(viewer:DoesNodeMatchSearchParams(build, node))
		viewer.searchParams = { "шанс наложить шок", "zzz" }
		assert.is_falsy((viewer:DoesNodeMatchSearchParams(build, node)))
	end)

	it("shows the Russian node tooltip", function()
		local viewer = build.treeTab.viewer
		local node = build.spec.nodes[4]
		local tooltip = new("Tooltip"):Tooltip()
		-- Stat differences need the calculator, other specs stub it; the node text is what is checked
		local showStatDifferences = viewer.showStatDifferences
		viewer.showStatDifferences = false
		viewer:AddNodeTooltip(tooltip, node, build, 0)
		viewer.showStatDifferences = showStatDifferences
		local text = { }
		for _, line in ipairs(tooltip.lines) do
			table.insert(text, line.text or "")
		end
		text = table.concat(text, "\n")
		assert.is_truthy(text:find("Шанс наложить шок", 1, true), text)
		assert.is_falsy(text:find("increased chance to Shock", 1, true), text)
	end)
	it("shows Russian names in the anoint list, sorts and searches by them", function()
		build.itemsTab:SetDisplayItem(new("Item"):Item("Rarity: RARE\nTest Amulet\nCrimson Amulet"))
		local db = new("NotableDBControl"):NotableDBControl(nil, { 0, 0, 360, 400 }, build.itemsTab, build.spec.tree.nodes, "ANOINT")
		-- Name sort only (the stat sort runs the calculations inside a coroutine)
		db.sortDetail = nil
		db.sortOrder = { db.sortControl.NAME }
		db:ListBuilder()
		local hasRecipes = false
		for _, node in pairs(build.spec.tree.nodes) do
			hasRecipes = hasRecipes or node.recipe ~= nil
		end
		if not hasRecipes then
			-- The 1.0 tree has no anoint recipes yet (upstream data), so the list is empty.
			-- Fails once recipes come back: then the checks below run again.
			assert.are.equal(0, #db.list)
			return
		end
		assert.is_true(#db.list > 100)
		local names = { }
		for i, node in ipairs(db.list) do
			names[i] = db:GetRowValue(1, i, node):gsub("^%^x%x%x%x%x%x%x", "")
		end
		local translated = 0
		for i = 1, #names do
			translated = translated + (hasCyrillic(names[i]) and 1 or 0)
			if i > 1 then
				assert.is_true(utf8.lower(names[i - 1]) <= utf8.lower(names[i]), names[i - 1] .. " / " .. names[i])
			end
		end
		assert.is_true(translated / #names > 0.95, translated .. " of " .. #names)
		-- Search by a Russian name and by Russian modifier text
		local node = db.list[1]
		db.controls.search.buf = utf8.lower(L.nodeName(node))
		db.controls.searchMode.selIndex = 2
		assert.is_true(db:DoesNotableMatchFilters(node))
		local group = L.nodeLineGroups(node.sd)[1]
		db.controls.search.buf = utf8.lower(group.lines[1])
		db.controls.searchMode.selIndex = 3
		assert.is_true(db:DoesNotableMatchFilters(node))
		-- Anoint comparison names the node in Russian
		local tooltip = new("Tooltip"):Tooltip()
		build.itemsTab:AppendAnointTooltip(tooltip, node)
		local text = { }
		for _, line in ipairs(tooltip.lines) do
			text[#text + 1] = line.text or ""
		end
		text = table.concat(text, "\n")
		assert.is_truthy(text:find("Помазание '" .. L.nodeName(node) .. "'", 1, true), text)
	end)

	it("puts the Russian class name into the window title", function()
		local setSubtext = main.SetWindowTitleSubtext
		local title
		main.SetWindowTitleSubtext = function(_, text) title = text end
		build.spec:SelectClass(build.spec.tree.classNameMap["Ranger"])
		build.spec:SetWindowTitleWithBuildClass()
		main.SetWindowTitleSubtext = setSubtext
		assert.is_truthy(title:find("(" .. L.className("Ranger") .. ")", 1, true), title)
		assert.is_true(hasCyrillic(L.className("Ranger")))
	end)
end)
