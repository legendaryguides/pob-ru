describe("TestItemImportRu", function()
	local importRu = LoadModule("Modules/ItemImportRu")

	-- Item text as the Russian client copies it, with mod lines from the English ones
	local function russianItem(header, englishImplicits, englishExplicits, extra)
		local out = { }
		for _, line in ipairs(header) do
			table.insert(out, line)
		end
		table.insert(out, "--------")
		table.insert(out, "Требуется: Уровень 20")
		table.insert(out, "--------")
		table.insert(out, "Уровень предмета: 80")
		if englishImplicits[1] then
			table.insert(out, "--------")
			for _, line in ipairs(englishImplicits) do
				table.insert(out, L.modLine(line) .. " (implicit)")
			end
		end
		table.insert(out, "--------")
		for _, line in ipairs(englishExplicits) do
			table.insert(out, L.modLine(line))
		end
		for _, line in ipairs(extra or { }) do
			table.insert(out, line)
		end
		return table.concat(out, "\n")
	end

	local function lineTexts(modLines)
		local out = { }
		for _, modLine in ipairs(modLines) do
			table.insert(out, modLine.line)
		end
		return out
	end

	it("recognises Russian item text and leaves English text alone", function()
		assert.is_true(importRu.isRussianItem("Класс предмета: Кольца\nРедкость: Редкий\nX\nЗолотое кольцо"))
		assert.is_false(importRu.isRussianItem("Rarity: RARE\nГибельная петля\nGold Ring"))
		assert.are.equal("Rarity: RARE\nX", (importRu.toEnglish("Rarity: RARE\nX")))
	end)

	it("imports a unique item copied in the Russian client", function()
		local raw = russianItem({ "Класс предмета: Кольца", "Редкость: Уникальный", "Андвариус", "Золотое кольцо" },
			{ "+10 to Dexterity" }, { "+20% to Fire Resistance", "+15 to maximum Life" })
		local item = new("Item"):Item(raw)
		assert.are.equal("UNIQUE", item.rarity)
		assert.are.equal("Andvarius", item.title)
		assert.are.equal("Gold Ring", item.baseName)
		assert.are.same({ "+10 to Dexterity" }, lineTexts(item.implicitModLines))
		assert.are.same({ "+20% to Fire Resistance", "+15 to maximum Life" }, lineTexts(item.explicitModLines))
	end)

	it("keeps the Russian name of a rare item and translates the rest", function()
		local raw = russianItem({ "Класс предмета: Кольца", "Редкость: Редкий", "Гибельная петля", "Золотое кольцо" },
			{ }, { "+15 to maximum Life", "+30% to Cold Resistance" })
		local item = new("Item"):Item(raw)
		assert.are.equal("RARE", item.rarity)
		assert.are.equal("Гибельная петля", item.title)
		assert.are.equal("Gold Ring", item.baseName)
		assert.are.same({ "+15 to maximum Life", "+30% to Cold Resistance" }, lineTexts(item.explicitModLines))
		-- The item text stays English apart from the rare name
		assert.is_falsy(item:BuildRaw():gsub("Гибельная петля", ""):find("[\208\209]"))
	end)

	it("replaces characters the fonts lack in the pasted text", function()
		local raw = russianItem({ "Класс предмета: Кольца", "Редкость: Редкий", "Гибельная — петля «А»", "Золотое кольцо" },
			{ }, { "+15 to maximum Life" })
		local item = new("Item"):Item(raw)
		assert.are.equal("Гибельная - петля \"А\"", item.title)
		assert.are.same({ "+15 to maximum Life" }, lineTexts(item.explicitModLines))
	end)

	it("finds the base in a magic item name", function()
		local raw = russianItem({ "Класс предмета: Флаконы жизни", "Редкость: Волшебный", "Бурлящий совершенный флакон жизни зелени" },
			{ }, { })
		local item = new("Item"):Item(raw)
		assert.are.equal("MAGIC", item.rarity)
		assert.are.equal("Ultimate Life Flask", item.baseName)
	end)

	it("drops lines it cannot translate", function()
		local _, dropped = importRu.toEnglish("Редкость: Редкий\nX\nЗолотое кольцо\n--------\nНепонятная строка без перевода")
		assert.are.same({ "Непонятная строка без перевода" }, dropped)
	end)
end)
