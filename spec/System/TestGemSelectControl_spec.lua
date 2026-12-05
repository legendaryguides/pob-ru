local utf8 = require('lua-utf8')

describe("TestGemSelectControl", function()
	local fireballId = "Metadata/Items/Gems/SkillGemFireball"
	-- The slot shows the Russian name; nameSpec (saved in the build) stays English
	local function ruFireball()
		return L.gemName(data.gems[fireballId])
	end

	before_each(function()
		newBuild()
		build.skillsTab:PasteSocketGroup("Fireball 20/0  1")
		runCallback("OnFrame")
	end)

	local function getGemSelect()
		return build.skillsTab.gemSlots[1].nameSpec
	end

	local function listHas(control, gemId)
		for _, id in ipairs(control.list) do
			if id == "Default:" .. gemId then
				return true
			end
		end
		return false
	end

	it("has a Russian name for Fireball", function()
		assert.are_not.equal("Fireball", ruFireball())
		assert.is_truthy(ruFireball():find("[\208\209]"))
	end)

	it("finds a gem by a Russian prefix, by its English name and by upper-case Russian", function()
		local control = getGemSelect()
		control:OnFocusGained()
		control:BuildList(utf8.sub(utf8.lower(ruFireball()), 1, 3))
		assert.is_true(listHas(control, fireballId))
		control:BuildList("Fireball")
		assert.is_true(listHas(control, fireballId))
		control:BuildList(utf8.upper(ruFireball()))
		assert.is_true(listHas(control, fireballId))
	end)

	it("lets Russian text through the input filter", function()
		local control = getGemSelect()
		control:SetText("")
		control:Insert(ruFireball())
		assert.are.equal(ruFireball(), control.buf)
	end)

	it("shows the Russian name in the slot but stores the English nameSpec", function()
		local control = getGemSelect()
		assert.are.equal(ruFireball(), control.buf)
		control:OnFocusGained()
		control.buf = utf8.upper(ruFireball())
		control:BuildList(control.buf)
		control.selIndex = 1
		control:UpdateGem(true, true, true)
		assert.are.equal(ruFireball(), control.buf)
		assert.are.equal("Fireball", build.skillsTab.displayGroup.gemList[1].nameSpec)
	end)

	it("accepts an exact English name in a different case", function()
		local control = getGemSelect()
		control:OnFocusGained()
		control.buf = "SPARK"
		control:BuildList(control.buf)
		control.selIndex = 1
		control:UpdateGem(true, true, true)
		assert.are.equal("Spark", build.skillsTab.displayGroup.gemList[1].nameSpec)
		assert.are.equal(L.gemName(build.skillsTab.displayGroup.gemList[1].gemData), control.buf)
	end)

	it("pastes a socket group with a Russian gem name", function()
		newBuild()
		build.skillsTab:PasteSocketGroup(ruFireball() .. " 20/0  1")
		runCallback("OnFrame")
		assert.are.equal("Fireball", build.skillsTab.socketGroupList[1].gemList[1].nameSpec)
	end)

	it("keeps build XML and copied socket group text free of Russian", function()
		local xml = build:SaveDB("test")
		for nameSpec in xml:gmatch('nameSpec="([^"]*)"') do
			assert.is_falsy(nameSpec:find("[\128-\255]"), nameSpec)
		end
		assert.is_truthy(xml:find('nameSpec="Fireball"', 1, true))

		local copied
		-- _G: busted runs a spec file in its own environment
		local savedCopy = _G.Copy
		_G.Copy = function(text) copied = text end
		build.skillsTab:CopySocketGroup(build.skillsTab.socketGroupList[1])
		_G.Copy = savedCopy
		assert.is_truthy(copied:find("Fireball", 1, true))
		assert.is_falsy(copied:find("[\128-\255]"))
	end)

	it("reloads a saved build with English nameSpec and shows Russian in the slot", function()
		loadBuildFromXML(build:SaveDB("test"))
		build.skillsTab:SetDisplayGroup(build.skillsTab.socketGroupList[1])
		assert.are.equal("Fireball", build.skillsTab.socketGroupList[1].gemList[1].nameSpec)
		assert.are.equal(ruFireball(), build.skillsTab.gemSlots[1].nameSpec.buf)
	end)

	local function selectTemporaryGem(control, gemName)
		control:OnFocusGained()
		control.buf = gemName
		control:BuildList(control.buf)
		control.selIndex = 1
		control:UpdateGem(false, false, false)
		assert.are.equal(gemName, build.skillsTab.displayGroup.gemList[1].nameSpec)
	end

	it("queues DPS sorting with PoE2's fast calculation options", function()
		local control = getGemSelect()
		assert.is_false(control.dpsBuildFlag)

		control:OnFocusGained()

		assert.is_true(control.dpsBuildFlag)
		assert.is_table(control.sortCache.pendingGems)
		assert.same({
			nodeAlloc = true,
			requirementsItems = true,
			requirementsGems = true,
			skipEHP = true,
			fullDPSOnly = false,
		}, control.sortCache.fastCalcOptions)
	end)

	it("keeps the current gem selected when the DPS list is resorted", function()
		local control = getGemSelect()
		control:OnFocusGained()
		control.buf = control.buf:lower()
		control.selIndex = 0

		control:SortCurrentList()

		local selectedGem = control.gems[control.list[control.selIndex]]
		assert.is_not_nil(selectedGem)
		assert.are.equal("fireball", selectedGem.name:lower())
	end)

	it("waits for the hover selection to settle before calculating its tooltip", function()
		local control = getGemSelect()
		control.hoverSel = 2

		assert.is_false(control:IsHoverSelectionReady())
		assert.is_false(control:IsHoverSelectionReady())
		assert.is_true(control:IsHoverSelectionReady())

		control.hoverSel = 3
		assert.is_false(control:IsHoverSelectionReady())
		control.hoverSel = nil
		assert.is_false(control:IsHoverSelectionReady())
		assert.is_nil(control.lastHoverSel)
		assert.are.equal(0, control.hoverFrameCount)
	end)

	it("restores the existing gem when selection is cancelled with Escape", function()
		local control = getGemSelect()
		selectTemporaryGem(control, "Spark")

		control:OnKeyDown("ESCAPE")

		assert.are.equal(ruFireball(), control.buf)
		assert.are.equal("Fireball", build.skillsTab.displayGroup.gemList[1].nameSpec)
	end)

	it("restores the existing gem when the control loses focus", function()
		local control = getGemSelect()
		selectTemporaryGem(control, "Spark")

		control:OnFocusLost()

		assert.are.equal(ruFireball(), control.buf)
		assert.are.equal("Fireball", build.skillsTab.displayGroup.gemList[1].nameSpec)
	end)

	it("restores the existing gem when clicking outside the dropdown", function()
		local control = getGemSelect()
		selectTemporaryGem(control, "Spark")
		control.IsMouseOver = function()
			return false
		end

		control:OnKeyDown("LEFTBUTTON")

		assert.are.equal(ruFireball(), control.buf)
		assert.are.equal("Fireball", build.skillsTab.displayGroup.gemList[1].nameSpec)
	end)
end)
