describe("SearchHost", function()
	local function typeText(searchHost, text)
		for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
			searchHost:OnSearchChar(char)
		end
	end

	it("merges all overlapping ranges when word order is ignored", function()
		local searchHost = new("SearchHost"):SearchHost(function()
			return { "caster" }
		end, nil, true)

		typeText(searchHost, "caster ast ste")

		assert.same({ { from = 1, to = 6 } }, searchHost.searchInfos[1].ranges)
	end)

	it("removes a whole Cyrillic letter on Backspace", function()
		local searchHost = new("SearchHost"):SearchHost(function()
			return { "Меч", "Мясо" }
		end)
		typeText(searchHost, "ме")
		searchHost:OnSearchKeyDown("BACK")
		assert.are.equal("м", searchHost.searchTerm)
		assert.are.equal(2, searchHost:GetMatchCount())
	end)

	it("ignores the case of Cyrillic letters", function()
		local searchHost = new("SearchHost"):SearchHost(function()
			return { "Огненный шар", "Ледяное копьё", "ЁЖ" }
		end)
		typeText(searchHost, "огн")
		assert.is_true(searchHost.searchInfos[1].matches)
		assert.is_false(searchHost.searchInfos[2].matches)
		-- Ranges are byte positions in the shown text
		assert.same({ { from = 1, to = 6 } }, searchHost.searchInfos[1].ranges)
		searchHost:ResetSearch()
		typeText(searchHost, "ЛЕДЯНОЕ")
		assert.is_true(searchHost.searchInfos[2].matches)
		searchHost:ResetSearch()
		typeText(searchHost, "ёж")
		assert.is_true(searchHost.searchInfos[3].matches)
	end)

	it("also finds entries by their other (English) text", function()
		local searchHost = new("SearchHost"):SearchHost(function()
			return { { ru = "Огненный шар", en = "Fireball" }, { ru = "Ледяное копьё", en = "Ice Spear" } }
		end, function(entry) return entry.ru end, false, function(entry) return entry.en end)
		typeText(searchHost, "fire")
		assert.is_true(searchHost.searchInfos[1].matches)
		assert.is_false(searchHost.searchInfos[2].matches)
		-- No highlight: the shown text does not contain the search
		assert.same({ }, searchHost.searchInfos[1].ranges)
		assert.are.equal(1, searchHost:GetMatchCount())
	end)
end)
