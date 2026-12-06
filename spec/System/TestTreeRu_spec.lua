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
end)
