describe("TestModLineTranslator", function()
	local translator = LoadModule("Modules/ModLineTranslator")

	it("translates a line with a value", function()
		assert.are.equal("+15 к максимуму здоровья", translator.translateLine("+15 to maximum Life"))
	end)

	it("translates a line with a range", function()
		assert.are.equal("+(10-19) к максимуму здоровья", translator.translateLine("+(10-19) to maximum Life"))
	end)

	it("translates a negated variant back to the right Russian variant", function()
		assert.are.equal("10% снижение скорости передвижения", translator.translateLine("10% reduced Movement Speed"))
		assert.are.equal("10% повышение скорости передвижения", translator.translateLine("10% increased Movement Speed"))
	end)

	it("reverses milliseconds_to_seconds", function()
		assert.are.equal("Ваша базовая задержка перезарядки энергетического щита - 10 секунд(-ы)",
			translator.translateLine("Your base Energy Shield Recharge Delay is 10 seconds"))
	end)

	it("returns nil for a line without a stat description", function()
		assert.is_nil(translator.translateLine("Cannot use Life Flasks"))
		assert.is_nil(translator.translateLine("Some text that is not a modifier at all"))
	end)

	it("translates a modifier that spans two lines", function()
		local lines = {
			"Enemies take (5-10)% increased Damage for each Elemental Ailment type among",
			"your Ailments on them",
			"+15 to maximum Life",
		}
		local ruLines, consumed = translator.translate(lines, 1)
		assert.are.equal(2, consumed)
		assert.are.equal("Враги получают увеличенный на (5-10)% урон за каждый тип вашего стихийного состояния на них", table.concat(ruLines, "\n"))
		ruLines, consumed = translator.translate(lines, 3)
		assert.are.equal(1, consumed)
		assert.are.equal("+15 к максимуму здоровья", ruLines[1])
	end)

	it("picks the local or the global stat by the item", function()
		local line = "(80-120)% increased Armour, Evasion and Energy Shield"
		assert.are.equal("(80-120)% повышение брони, уклонения и энергетического щита", translator.translateLine(line, { isLocalCapable = true }))
		assert.are.equal("(80-120)% увеличение брони, уклонения и энергетического щита", translator.translateLine(line, { isLocalCapable = false }))
	end)

	it("picks the description through mod data when the text is shared", function()
		-- Also matches sacrifice_minion_life_granted_+%, but only minion_maximum_life_+% is an item mod
		local ru = translator.translateLine("Minions have (20-30)% increased maximum Life")
		assert.is_truthy(ru and ru:find("^Приспешники имеют"), ru)
	end)

	it("prefers the statOrder the mod line already knows", function()
		-- The local stat's order wins over "not a weapon or armour, so global"
		local order = translator.descriptionOrder("local_armour_and_evasion_and_energy_shield_+%")
		assert.is_truthy(order)
		local ru = translator.translateLine("(80-120)% increased Armour, Evasion and Energy Shield", { order = order, isLocalCapable = false })
		assert.are.equal("(80-120)% повышение брони, уклонения и энергетического щита", ru)
	end)

	it("translates granted skills", function()
		local ru = translator.translateLine("Grants Skill: Level (1-20) Herald of Ash")
		assert.is_truthy(ru, "no translation")
		assert.is_truthy(ru:find("^Дарует умение: "), ru)
		assert.is_truthy(ru:find("(1-20)", 1, true), ru)
		assert.is_falsy(ru:find("Herald of Ash", 1, true), ru)
		assert.is_truthy(translator.translateLine("Grants Skill: Herald of Ash"):find("^Дарует умение: "))
	end)

	it("translates at least 97% of unique item mod lines", function()
		local total, translated, missed = 0, 0, { }
		for _, list in pairs(data.uniques) do
			for _, raw in ipairs(list) do
				local item = new("Item"):Item(raw)
				for _, group in ipairs({ item.implicitModLines, item.explicitModLines }) do
					-- Only the lines of the selected variant, as the tooltip shows them
					local lines = { }
					for _, modLine in ipairs(group) do
						if item:GetModLineVariantCount(modLine) > 0 then
							table.insert(lines, modLine.line)
						end
					end
					local i = 1
					while i <= #lines do
						local _, consumed = translator.translate(lines, i, { isLocalCapable = item.base and (item.base.weapon or item.base.armour) and true or false })
						consumed = consumed or 1
						total = total + consumed
						if _ then
							translated = translated + consumed
						else
							table.insert(missed, lines[i])
						end
						i = i + consumed
					end
				end
			end
		end
		local share = translated / total
		if share < 0.97 then
			print(table.concat(missed, "\n"))
		end
		print(string.format("unique mod lines translated: %d of %d (%.1f%%)", translated, total, share * 100))
		assert.is_true(share >= 0.97)
	end)

	it("keeps decimal and signed values", function()
		local ru = translator.translateLine("Skills have -(4-2) seconds to Cooldown")
		assert.is_truthy(ru, "no translation")
		assert.is_truthy(ru:find("[\208\209]"))
		assert.is_truthy(ru:find("4", 1, true) and ru:find("2", 1, true))
	end)

	it("translates mod texts taken from gem_quality variants", function()
		local ru = translator.translateLine("(4-8)% increased Spirit Reservation Efficiency")
		assert.is_truthy(ru and ru:find("[\208\209]"), tostring(ru))
		assert.is_truthy(ru:find("(4-8)", 1, true))
	end)

	it("translates radius jewel lines written by PoB in two parts", function()
		local small = translator.translateLine("Small Passive Skills in Radius also grant (1-2)% increased Armour")
		local notable = translator.translateLine("Notable Passive Skills in Radius also grant (1-3)% increased Block chance")
		assert.is_truthy(small and small:find("[\208\209]") and small:find("(1-2)", 1, true), tostring(small))
		assert.is_truthy(notable and notable:find("[\208\209]") and notable:find("(1-3)", 1, true), tostring(notable))
		assert.is_falsy(small:find("Passive", 1, true))
	end)

	it("translates Bonded lines of shaman runes", function()
		-- ClientStrings ItemDisplayShamanOnly (run langRu in Dat View after adding it to UI.lua)
		assert.are.equal("Связаны: +15 к максимуму здоровья", translator.translateLine("Bonded: +15 to maximum Life"))
		assert.are.equal("+15 к максимуму здоровья", translator.translateLine("+15 to maximum Life"))
		local reverse = LoadModule("Modules/ModLineTranslator").reverseForScope()
		local english = reverse.translate({ "Связаны: +15 к максимуму здоровья" }, 1)
		assert.are.same({ "Bonded: +15 to maximum Life" }, english)
	end)

	it("translates ranges that start at 0", function()
		assert.are.equal("(0-20)% повышение редкости найденных предметов", translator.translateLine("(0-20)% increased Rarity of Items found"))
		local crit = translator.translateLine("(0-30)% increased Critical Hit Chance")
		assert.is_truthy(crit and crit:find("[\208\209]") and crit:find("(0-30)", 1, true), tostring(crit))
		-- The variant is still picked by the low end when it fits
		assert.are.equal("(10-20)% снижение шанса критического удара", translator.translateLine("(10-20)% reduced Critical Hit Chance"))
	end)
end)
