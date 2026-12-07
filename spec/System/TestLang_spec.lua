describe("TestLang", function()
	local function hasCyrillic(s) return s and s:find("[\208\209]") ~= nil end

	it("translates gems and keeps the English data intact", function()
		local gem = data.gems["Metadata/Items/Gems/SkillGemFireball"]
		assert.is_true(hasCyrillic(L.gemName(gem)))
		assert.are.equal("Fireball", gem.name)
		assert.are.equal("No Such Gem", L.gemName({ id = "Metadata/Items/Gems/NoSuchGem", name = "No Such Gem" }))
		assert.is_true(L.missing["gem:Metadata/Items/Gems/NoSuchGem:name"])
	end)

	it("translates bases, item classes and unique names", function()
		assert.are.equal("Золотое кольцо", L.base("Gold Ring"))
		assert.are.equal("Кольца", L.itemClass("Ring"))
		assert.are.equal("Андвариус", L.uniqueName("Andvarius"))
		assert.are.equal("No Such Base", L.base("No Such Base"))
		assert.is_true(L.missing["base:No Such Base"])
	end)

	it("picks the affix form that agrees with the base", function()
		-- Gold Ring is neuter (NS), Iron Ring too; a masculine base gets the MS form
		assert.are.equal("Крепкое", L.affix("IncreasedLife1", "Gold Ring"))
		assert.are.equal("силача", L.affix("Strength1", "Gold Ring"))
		assert.is_truthy(L.affix("IncreasedLife1"))
	end)

	it("names unique and rare items", function()
		local unique = new("Item"):Item("Rarity: UNIQUE\nAndvarius\nGold Ring\nImplicits: 0\n10% increased Rarity of Items found")
		assert.are.equal("Андвариус", L.itemTitle(unique))
		assert.are.equal("Андвариус, Золотое кольцо", L.itemName(unique))
		local rare = new("Item"):Item("Rarity: RARE\nDoom Loop\nGold Ring\nImplicits: 0\n+15 to maximum Life")
		-- Words list 1 + list 2; the adjective agrees with the noun (ClientStrings RareNameFormat2Words)
		assert.are.equal("Роковая петля", L.itemTitle(rare))
		assert.are.equal("Роковая петля, Золотое кольцо", L.itemName(rare))
		assert.are.equal("Doom Loop", rare.title)
		-- A name the player gave stays as it is
		local own = new("Item"):Item("Rarity: RARE\nMy Precious\nGold Ring\nImplicits: 0\n+15 to maximum Life")
		assert.are.equal("My Precious", L.itemTitle(own))
		local normal = new("Item"):Item("Rarity: NORMAL\nGold Ring\nImplicits: 0")
		assert.are.equal("Золотое кольцо", L.itemName(normal))
	end)

	it("translates mod lines and falls back to English", function()
		assert.are.equal("+15 к максимуму здоровья", L.modLine("+15 to maximum Life"))
		assert.are.equal("Cannot use Life Flasks", L.modLine("Cannot use Life Flasks"))
		assert.is_true(L.missing["mod:Cannot use Life Flasks"])
	end)

	it("groups mod lines that form one modifier", function()
		local groups = L.modLineGroups({
			"Enemies take (5-10)% increased Damage for each Elemental Ailment type among",
			"your Ailments on them",
			"+15 to maximum Life",
		})
		assert.are.equal(2, #groups)
		assert.are.same({ 1, 2 }, { groups[1].first, groups[1].count })
		assert.is_true(hasCyrillic(groups[1].lines[1]))
		assert.are.same({ 3, 1 }, { groups[2].first, groups[2].count })
	end)

	it("returns Russian flavour text by id", function()
		local lines = L.flavourText("FourUniqueBodyStr1", { "English" })
		assert.is_true(hasCyrillic(lines[1]))
		assert.are.same({ "English" }, L.flavourText("NoSuchFlavour", { "English" }))
	end)

	it("translates UI strings and records missing ones", function()
		assert.are.equal("Zzz Untranslated", T("Zzz Untranslated"))
		assert.is_true(L.missing["ui:Zzz Untranslated"])
		assert.are.equal("Дарует умение: Огненный шар", Tf("Grants Skill: {0}", "Огненный шар"))
	end)

	it("reports translation coverage", function()
		local report = LoadModule("Modules/LangReport")
		local text = report.format(report.build())
		assert.is_truthy(text:find("Unique mod lines", 1, true))
		local translated, total = text:match("Unique mod lines %(selected variant%)%s+(%d+) of%s+(%d+)")
		assert.is_true(tonumber(translated) / tonumber(total) >= 0.97, text:match("^(.-)\n\n"))
	end)

	it("translates control texts when drawn, keeping colour codes and a trailing colon", function()
		assert.are.equal("Дерево", L.ui("Tree"))
		assert.are.equal("^7Сохранить", L.ui("^7Save"))
		assert.are.equal("Оружие 1:", L.ui("Weapon 1:"))
		assert.are.equal("Zzz Unknown", L.ui("Zzz Unknown"))
		assert.is_true(L.uiMissing["Zzz Unknown"])
		assert.are.equal(12, L.ui(12))
	end)

	it("translates breakdown lines with numbers through templates", function()
		assert.are.equal("x 1.20 ^8(повышение/снижение)", L.uiLine("x 1.20 ^8(increased/reduced)"))
		assert.are.equal("    979.5 входящего урона", L.uiLine("    979.5 incoming damage"))
		-- colour codes with digits stay as they are
		assert.are.equal("^x33FF7712 Zzz", L.uiLine("^x33FF7712 Zzz"))
	end)

	it("writes interface texts shown without a translation", function()
		L.ui("Zzz Missing Caption")
		local path = os.tmpname()
		L.writeUiMissing(path)
		local file = io.open(path, "rb")
		local text = file:read("*a")
		file:close()
		os.remove(path)
		assert.is_truthy(text:find("Zzz Missing Caption", 1, true))
		assert.is_falsy(text:find("[\208\209]"))
	end)

	it("replaces characters the fonts lack in game texts", function()
		local glyphs = LoadModule("Modules/LangGlyphs")
		assert.are.equal("\"Мы - солдаты...\" N1 a b", glyphs.text("«Мы — солдаты…» №1\194\160a\226\128\142 b"))
		assert.are.equal("Ёлка ёж", glyphs.text("Ёлка ёж"))
		assert.is_nil(glyphs.undrawable("Ёлка ёж, +15% к (A-z)"))
		assert.are.equal("«", glyphs.undrawable("x «y»"))
		-- Generated files keep the client's typography, the loaded texts do not
		assert.are.equal("\"Путешествие\"", L.areaName("The Voyage"))
		-- PoB keeps some ids with a trailing underscore (Astramentis)
		assert.is_truthy(L.flavourText("FourUniqueAmulet15_", { "English" })[1]:find("[\208\209]"))
		local flavour = L.flavourText("Amulet13")
		assert.is_truthy(flavour[1]:find("^\"Руки"))
		for _, line in ipairs(flavour) do
			assert.is_nil(glyphs.undrawable(line))
		end
	end)

	it("uses the short prompt of the character level box", function()
		local edit = new("EditControl"):EditControl(nil, { 0, 0, 106, 20 }, "", "Level", "%D", 3)
		assert.are.equal(T("Level"), edit:PromptText())
		edit.shortPrompt = true
		assert.are.equal("Ур.", edit:PromptText())
		assert.is_true(build.controls.characterLevel.shortPrompt)
	end)

	it("translates variant names of unique items", function()
		assert.are.equal("Текущий", L.variantName("Current"))
		assert.are.equal("До 0.4.0", L.variantName("Pre 0.4.0"))
		assert.are.equal(L.ui("Spirit") .. " (до 0.4.0)", L.variantName("Spirit (Pre 0.4.0)"))
		-- The Calcs caption keeps its own translation
		assert.are.equal("Текущие", L.ui("Current"))
		local drop = new("DropDownControl"):DropDownControl(nil, { 0, 0, 100, 20 }, { "Current", "Pre 0.1.1" })
		drop.labelTranslator = L.variantName
		assert.are.equal("До 0.1.1", drop:Label("Pre 0.1.1"))
		assert.are.equal(L.variantName, build.itemsTab.controls.displayItemVariant.labelTranslator)
	end)

	it("translates the trade window", function()
		-- Trade site stats: "#" stays, (Local) picks the local stat, the kind keeps its colour
		local localAccuracy = L.tradeStat("#% increased Accuracy Rating (Local)")
		local globalAccuracy = L.tradeStat("#% increased Accuracy Rating")
		assert.is_true(hasCyrillic(localAccuracy) and hasCyrillic(globalAccuracy))
		assert.is_truthy(localAccuracy:find("#", 1, true))
		assert.are_not.equal(localAccuracy, globalAccuracy)
		local implicit = L.tradeStat("^x8888FF+#% to Fire Resistance ^x989654(Implicit)")
		assert.is_truthy(implicit:find("^%^x8888FF%+#%% к"), implicit)
		assert.is_truthy(implicit:find("^x989654(собственный)", 1, true), implicit)
		assert.is_true(hasCyrillic(L.tradeStat("^x8888FFNotable: #% increased Armour")))
		assert.are.equal("Zzz # Unknown", L.tradeStat("Zzz # Unknown"))
		-- Captions the code builds; prices keep the trade site's short ids
		assert.are.equal("^7Общая цена: 5 divine", L.ui("^7Total Price: 5 divine"))
		assert.are.equal("^71.00: Полный DPS", L.ui("^71.00: Full DPS"))
		assert.are.equal("Ошибка: Ничего не найдено", L.ui("Error: No Matching Results Found"))
		assert.are.equal("^2Режим со входом^7", L.uiLine("^2Session Mode^7"))
		assert.are.equal("Написать: 5 divine", Tf("Whisper for {0}", "5 divine"))
		assert.are.equal("Определённая база: Золотое кольцо", L.ui("^7Use specific base: Gold Ring"):gsub("^%^7", ""))
		-- Currency names from the game (Lang/ru/Currency.lua, written by langRu)
		assert.is_true(hasCyrillic(L.currency("Divine Orb")))
		assert.are.equal(T("Exalted Orb Equivalent"), L.currency("Exalted Orb Equivalent"))
	end)

	it("translates character import statuses and the character list", function()
		assert.are.equal("Импорт персонажа: список персонажей получен.",
			T("Character import status: ") .. L.ui("Character list successfully retrieved."))
		assert.are.equal("слишком частые запросы, повторите через 30 с.",
			Tf("Requests are being sent too fast, try again in {0} seconds.", 30))
		local importTab = build.importTab
		importTab.lastCharList = {
			{ name = "Hero", class = "Ranger", level = 90, league = "Standard" },
			{ name = "Other", class = "Deadeye", level = 12, league = "Standard" },
		}
		importTab:BuildCharacterList(nil)
		local list = importTab.controls.charSelect.list
		-- Detail without the class colour in front
		local detail = list[1].detail:gsub("^%^x%x%x%x%x%x%x", ""):gsub("^%^%d", "")
		assert.are.equal(L.className("Ranger") .. " ^x808080ур. 90, Standard", detail)
		assert.is_true(hasCyrillic(L.className("Ranger")) and hasCyrillic(L.ascendancyName("Deadeye")))
		assert.is_truthy(list[2].detail:find(L.ascendancyName("Deadeye"), 1, true))
		assert.is_truthy(list[2].searchFilter:find("Deadeye", 1, true))
		assert.is_truthy(list[2].searchFilter:find(L.ascendancyName("Deadeye"), 1, true))
		-- Build code checks and message popup lines
		assert.are.equal("^xFF0000Ссылка верна (pobb.in)", L.ui("^xFF0000URL is valid (pobb.in)"))
		assert.are.equal("Записано файлов (3):", L.ui("Wrote 3 file(s):"))
		assert.are.equal("^xFFAA00Внимание:^7 импорт в текущий билд сотрёт ВСЕ его данные.",
			L.ui("^xFFAA00Warning:^7 Importing to the current build will erase ALL existing data for this build."))
		importTab:BuildCharacterList("Standard")
		assert.is_truthy(list[1].detail:find("ур. 90", 1, true) and not list[1].detail:find("Standard", 1, true))
	end)

	it("shows Russian minion and spectre names, keeping nameSpec English", function()
		-- Lang/ru/Minions.lua (langRu, MonsterVarieties)
		local zombie = L.minionName("RaisedZombie")
		assert.is_true(hasCyrillic(zombie), zombie)
		local spectreId = "Metadata/Monsters/LeagueAbyss/Lightless/MorayClanCasterSpectre"
		local moray = data.minions[spectreId]
		assert.is_true(hasCyrillic(L.minionName(spectreId)))
		assert.are.equal(L.minionName(spectreId), L.minionNameByEnglish(moray.name))
		-- "Spectre: <name>" with the game's gem template "Призрак: {0}"
		assert.are.equal("Призрак: " .. L.minionName(spectreId), L.minionSkillLabel("Spectre: " .. moray.name))
		assert.is_nil(L.minionSkillLabel("Fireball"))
		-- The minion list shows the name through labelTranslator; its label stays English
		build:RefreshSkillSelectControls(build.controls, 1, "")
		assert.are.equal(L.minionNameByEnglish, build.controls.mainSkillMinion.labelTranslator)
		-- Minion library: rows and search in Russian
		local list = new("MinionListControl"):MinionListControl(nil, { 0, 0, 100, 100 }, data, { spectreId }, nil)
		assert.are.equal(L.minionName(spectreId), list:GetRowValue(1, 1, spectreId))
	end)

	it("translates toast messages line by line", function()
		-- Main draws each line through L.uiLine; the message itself stays English
		assert.are.equal("Обновлений нет", L.uiLine("No update available"))
		assert.are.equal("У вас последняя версия.", L.uiLine("You are running the latest version."))
		assert.are.equal("Расчёт отчёта о силе... (45%)", L.uiLine("Building Power Report... (45%)"))
	end)

	it("translates build warnings with names and numbers", function()
		-- The warnings tooltip passes each line through L.uiLine
		assert.are.equal("Распределено слишком много очков пассивных умений", L.uiLine("You have too many passive points allocated"))
		assert.are.equal("Пассивных умений набора оружия 1 распределено больше доступного на 3",
			L.uiLine("You have allocated 3 too many weapon set 1 passives"))
		local fireball = L.gemName(data.gems["Metadata/Items/Gems/SkillGemFireball"])
		assert.are.equal("Недостаточно маны для: " .. fireball .. ", " .. fireball,
			L.uiLine("You do not have enough Mana to use: Fireball, Fireball"))
		assert.are.equal("Недостаточно силы для: Роковая петля, Золотое кольцо",
			L.uiLine("You do not meet the Strength requirement of Doom Loop, Gold Ring"))
		assert.are.equal("Слишком много групп камней: можно 5, у вас 7 (не считая групп от предметов и дарованных умений).",
			L.uiLine("You have too many gem groups allocated. Max allowed is 5. You have 7 non-item/non-granted gem groups allocated."))
		assert.are.equal("Превышен лимит самоцветов: Андвариус, Золотое кольцо",
			L.uiLine("You are exceeding jewel limit with the jewel Andvarius, Gold Ring"))
	end)

	it("translates unique variant names and Calcs breakdown lines", function()
		assert.are.equal("Воин", L.variantName("Warrior"))
		assert.are.equal("Путы времени", L.variantName("Temporal Chains"))
		assert.are.equal("Среднее кольцо", L.variantName("Medium Ring"))
		assert.are.equal("Уламан", L.variantName("Ulaman"))
		assert.are.equal("Холод (до 0.2.1)", L.variantName("Cold (Pre 0.2.1 )"))
		assert.are.equal("Гнездо #3", L.ui("Socket #3"))
		assert.are.equal("Средний DPS всех поджогов:", L.uiLine("Average DPS for all Ignites:"))
		assert.are.equal("^8Восстановление маны: ^780 ^8за ^72.00 с", L.uiLine("^8Mana recovered: ^780 ^8over ^72.00s"))
	end)

	it("lets a button grow for a longer translation and fits a text into a width", function()
		local saved = _G.DrawStringWidth
		-- Every character half the font size wide
		_G.DrawStringWidth = function(height, font, text)
			return utf8.len(text) * height / 2
		end
		-- "Переименовать": 13 characters at 16 = 104, + 8; not more than 84
		local rename = new("ButtonControl"):ButtonControl(nil, { 0, 0, 60, 20 }, "Rename"):GrowForTranslation(84)
		assert.are.equal(84, rename:GetProperty("width"))
		-- "Удалить": 7 * 8 + 8 = 64
		local delete = new("ButtonControl"):ButtonControl(nil, { 0, 0, 60, 20 }, "Delete"):GrowForTranslation()
		assert.are.equal(64, delete:GetProperty("width"))
		-- Not translated: the English width
		local plain = new("ButtonControl"):ButtonControl(nil, { 0, 0, 60, 20 }, "x"):GrowForTranslation()
		assert.are.equal(60, plain:GetProperty("width"))
		-- 10 characters into 50 px: size 10; the smallest size given wins over the default
		assert.are.equal(10, (L.fitWidth("абвгдежзик", 16, 50)))
		assert.are.equal(12, (L.fitWidth("абвгдежзик", 16, 50, nil, 12)))
		_G.DrawStringWidth = saved
	end)
end)
