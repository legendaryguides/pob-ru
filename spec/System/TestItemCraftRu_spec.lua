describe("TestItemCraftRu", function()
	local function hasCyrillic(s) return s and s:find("[\208\209]") ~= nil end

	before_each(function()
		newBuild()
	end)

	it("shows Russian base names in the base list and keeps English keys", function()
		for typeName, list in pairs(data.itemBaseLists) do
			for _, entry in ipairs(list) do
				if entry.name == "Gold Ring" then
					assert.are.equal("Золотое кольцо", entry.label)
					return
				end
			end
		end
		error("Gold Ring not found in data.itemBaseLists")
	end)

	it("shows Russian affix labels in the crafting lists", function()
		local item = new("Item"):Item("Rarity: RARE\nNew Item\nGold Ring\nCrafted: true\nPrefix: None\nPrefix: None\nPrefix: None\nSuffix: None\nSuffix: None\nSuffix: None")
		build.itemsTab:SetDisplayItem(item)
		local drop = build.itemsTab.controls.displayItemAffix1
		assert.is_true(#drop.list > 1)
		local translated = 0
		for index = 2, #drop.list do
			local entry = drop.list[index]
			assert.is_truthy(entry.modList and entry.modList[1], "affix entry without mods")
			if hasCyrillic(entry.label) then
				translated = translated + 1
			end
		end
		assert.is_true(translated / (#drop.list - 1) > 0.8, translated .. " of " .. (#drop.list - 1))
	end)

	it("keeps crafted item text English", function()
		local item = new("Item"):Item("Rarity: RARE\nNew Item\nGold Ring\nCrafted: true\nPrefix: {range:0.5}IncreasedLife1\nSuffix: None")
		build.itemsTab:SetDisplayItem(item)
		build.itemsTab:AddDisplayItem()
		local added = build.itemsTab.items[#build.itemsTab.itemOrderList > 0 and build.itemsTab.itemOrderList[#build.itemsTab.itemOrderList] or 1]
		assert.is_not_nil(added)
		assert.are.equal("Gold Ring", added.baseName)
		assert.is_falsy(hasCyrillic(added:BuildRaw()))
	end)

	it("shows Russian names in the build's item list", function()
		local item = new("Item"):Item("Rarity: UNIQUE\nAndvarius\nGold Ring\nImplicits: 0\n10% increased Rarity of Items found")
		build.itemsTab:AddItem(item, true)
		local row = build.itemsTab.controls.itemList:GetRowValue(1, 1, item.id)
		assert.is_truthy(row:find("Андвариус, Золотое кольцо", 1, true), row)
	end)

	it("shows Russian rare template titles and game rare names", function()
		local template = new("Item"):Item("Rarity: RARE\nArmour Helmet\nRuneforged Imperial Greathelm\nCrafted: true\nPrefix: IncreasedLife7")
		assert.are.equal("Шлем: броня", L.itemTitle(template))
		assert.are.equal("Armour Helmet", template.title)
		local rare = new("Item"):Item("Rarity: RARE\nDoom Grip\nGold Ring\nImplicits: 0\n+10 to maximum Life")
		-- Game rare names are translated (L.rareName), names the player gave stay as they are
		assert.are.equal("Роковая цепкость, Золотое кольцо", L.itemName(rare))
		local own = new("Item"):Item("Rarity: RARE\nMy Ring\nGold Ring\nImplicits: 0\n+10 to maximum Life")
		assert.are.equal("My Ring, Золотое кольцо", L.itemName(own))
	end)

	it("shows Russian names in the equipment slot list", function()
		local item = new("Item"):Item("Rarity: UNIQUE\nAndvarius\nGold Ring\nImplicits: 0\n10% increased Rarity of Items found")
		build.itemsTab:AddItem(item, true)
		local slot = build.itemsTab.slots["Ring 1"]
		slot:Populate()
		local found = false
		for _, label in ipairs(slot.list) do
			found = found or label:find("Андвариус, Золотое кольцо", 1, true) ~= nil
		end
		assert.is_true(found)
	end)

	it("shows Russian magic item names with the prefix agreeing with the base", function()
		local flask = new("Item"):Item("Rarity: MAGIC\nSeething Ultimate Life Flask of the Verdant")
		assert.are.equal("Бурлящий совершенный флакон жизни зелени", L.itemName(flask))
		assert.are.equal("Seething Ultimate Life Flask of the Verdant", flask.name)
		local ring = new("Item"):Item("Rarity: MAGIC\nGold Ring of the Bear")
		assert.are.equal("Золотое кольцо медведя", L.itemName(ring))
	end)

	it("translates decimal mod values", function()
		assert.are.equal("+(1.1-1.5)% к шансу критического удара", L.modLine("+(1.1-1.5)% to Critical Hit Chance", { isLocalCapable = true }))
		assert.is_truthy(L.modLine("Gains 0.20 Charges per Second"):find("[\208\209]"))
	end)
end)
