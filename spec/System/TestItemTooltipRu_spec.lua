describe("TestItemTooltipRu", function()
	local function hasCyrillic(s) return s and s:find("[\208\209]") ~= nil end

	local function tooltipLines(raw)
		local item = new("Item"):Item(raw)
		build.itemsTab:AddItem(item, true)
		local tooltip = new("Tooltip"):Tooltip()
		build.itemsTab:AddItemTooltip(tooltip, item)
		local lines = { }
		for _, line in ipairs(tooltip.lines) do
			if line.text then
				table.insert(lines, StripEscapes(line.text))
			end
		end
		return lines, item
	end

	local function find(lines, text)
		for _, line in ipairs(lines) do
			if line:find(text, 1, true) then
				return line
			end
		end
		-- false, not nothing: busted needs an argument for is_falsy
		return false
	end

	before_each(function()
		newBuild()
	end)

	it("shows a unique item in Russian", function()
		local lines = tooltipLines("Rarity: UNIQUE\nAndvarius\nGold Ring\nImplicits: 1\n(6-15)% increased Rarity of Items found\n+10 to Dexterity\n-20% to all Elemental Resistances")
		assert.are.equal("Андвариус", lines[1])
		assert.are.equal("Золотое кольцо", lines[2])
		assert.is_falsy(find(lines, "increased Rarity"))
		assert.is_falsy(find(lines, "to Dexterity"))
		assert.is_truthy(find(lines, "ловкости") or find(lines, "Ловкост"))
	end)

	it("translates mods of a rare item but keeps its name", function()
		local lines = tooltipLines("Rarity: RARE\nDoom Loop\nGold Ring\nImplicits: 0\n+15 to maximum Life\n+20% to Fire Resistance")
		assert.are.equal("Doom Loop", lines[1])
		assert.is_truthy(find(lines, "+15 к максимуму здоровья"))
		assert.is_falsy(find(lines, "maximum Life"))
	end)

	it("translates armour captions and local mods", function()
		local lines = tooltipLines("Rarity: RARE\nDoom Shell\nLeather Vest\nImplicits: 0\n50% increased Armour, Evasion and Energy Shield")
		assert.is_falsy(find(lines, "Evasion Rating:"))
		assert.is_truthy(find(lines, "Уклонение:"))
		-- A local mod on body armour: "повышение"
		assert.is_truthy(find(lines, "повышение"))
	end)

	it("translates a modifier spanning two lines into the Russian text", function()
		local lines = tooltipLines("Rarity: UNIQUE\nBerek's Grip\nTwo-Stone Ring\nImplicits: 0\nWind Skills which can be boosted by Elemental Ground Surfaces count\nas being boosted by Shocked Ground")
		assert.is_falsy(find(lines, "Wind Skills"))
		assert.is_falsy(find(lines, "as being boosted"))
	end)

	it("keeps the item text, copy text and build XML English", function()
		local _, item = tooltipLines("Rarity: UNIQUE\nAndvarius\nGold Ring\nImplicits: 1\n(6-15)% increased Rarity of Items found\n+10 to Dexterity")
		assert.is_falsy(hasCyrillic(item:BuildRaw()))
		assert.are.equal("Andvarius", item.title)
		local xml = build:SaveDB("test")
		assert.is_truthy(xml:find("Andvarius", 1, true))
		assert.is_falsy(xml:find("Андвариус", 1, true))
	end)
end)
