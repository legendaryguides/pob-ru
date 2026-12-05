describe("TestItemDBRu", function()
	local control, andvarius

	before_each(function()
		newBuild()
		-- The unique database loads in the background
		for _ = 1, 200 do
			if not main.uniqueDB.loading then
				break
			end
			runCallback("OnFrame")
		end
		control = build.itemsTab.controls.uniqueDB
		for _, item in pairs(main.uniqueDB.list) do
			if item.title == "Andvarius" then
				andvarius = item
			end
		end
		control.controls.searchMode:SetSel(1)
	end)

	local function matches(search, mode)
		control.controls.search:SetText(search)
		control.controls.searchMode:SetSel(mode or 1)
		return control:DoesItemMatchFilters(andvarius)
	end

	it("loads Andvarius", function()
		assert.is_not_nil(andvarius)
	end)

	it("shows Russian names in the list", function()
		assert.is_truthy(control:GetRowValue(1, 1, andvarius):find("Андвариус, Золотое кольцо", 1, true))
	end)

	it("finds an item by its Russian or English name, in any case", function()
		assert.is_true(matches("андв"))
		assert.is_true(matches("АНДВ"))
		assert.is_true(matches("Andvarius"))
		assert.is_true(matches("золотое кольцо", 2))
		assert.is_false(matches("совсем не то", 2))
	end)

	it("finds an item by Russian or English modifier text", function()
		assert.is_true(matches("редкости", 3))
		assert.is_true(matches("Rarity of Items", 3))
		assert.is_false(matches("андв", 3))
	end)

	it("sorts by the shown name", function()
		control.controls.search:SetText("")
		control:ListBuilder()
		local previous
		for _, item in ipairs(control.list) do
			local shown = L.itemName(item)
			if previous then
				assert.is_true(previous <= shown or previous:gsub("^The ", "") <= shown:gsub("^The ", ""), previous .. " > " .. shown)
			end
			previous = shown
		end
	end)
end)
