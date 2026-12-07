-- Layout check of the Russian captions. Run from src/ (the program is loaded, as for
-- tools/ci/ru-translation.lua):  tools/luarun/ru-layout.sh
-- Measures texts with the real fonts (tools/ci/font-metrics.lua), draws the build list and every
-- tab of a build, and lists the translated captions that the controls had to shrink a lot
-- (L.fitSize / L.fitWidth: labels, check boxes, buttons) or that do not fit even at the
-- smallest size. Popups and controls hidden on these screens are not seen.
-- A check box anchored to the right of another control draws its label in the gap (it is
-- fitted to the gap, so a crowded one shows up as shrunk). Labels drawn over other controls
-- are not detected otherwise.
-- Environment:
--   RU_LAYOUT_SHRINK  report a caption drawn at this share of its size or less (default 0.75);
--   RU_LAYOUT_STRICT=1  exit code 1 when a caption does not fit (for CI).
if not build then
	dofile("HeadlessWrapper.lua")
end
if __mainObject__.promptMsg or not build then
	print("The program did not start, the layout was not checked")
	os.exit(1)
end

local metrics = dofile("../tools/ci/font-metrics.lua")("../runtime/SimpleGraphic/Fonts")
local shrinkLimit = tonumber(os.getenv("RU_LAYOUT_SHRINK") or "") or 0.75

_G.DrawStringWidth = function(height, font, text)
	return metrics.width(height, font, text)
end
L.resetFitCache()

local screen = "?"
local found = { }

-- The control that asked for the size: the file of the first caller outside Lang.lua
local function callerName()
	for level = 3, 8 do
		local info = debug.getinfo(level, "S")
		if not info then
			break
		end
		local name = info.short_src:match("([%w_-]+)%.lua")
		if name and name ~= "Lang" and name ~= "ru-layout" then
			return name
		end
	end
	return "?"
end

local function record(shown, english, size, fitted, room, font)
	local width = metrics.width(fitted, font or "VAR", shown)
	local overflow = width > room
	local ratio = fitted / size
	if not overflow and ratio > shrinkLimit then
		return
	end
	local key = shown .. "\0" .. size .. "\0" .. math.floor(room)
	if not found[key] then
		found[key] = {
			shown = shown, english = english, size = size, fitted = fitted,
			room = math.floor(room), width = width, overflow = overflow, ratio = ratio,
			control = callerName(), screen = screen,
		}
	end
end

local fitSize, fitWidth = L.fitSize, L.fitWidth
L.fitSize = function(english, shown, size, font, extraRoom)
	local fitted, dy = fitSize(english, shown, size, font, extraRoom)
	if type(english) == "string" and type(shown) == "string" and shown ~= english then
		record(shown, english, size, fitted, metrics.width(size, font or "VAR", english) * 1.15 + 4 + (extraRoom or 0), font)
	end
	return fitted, dy
end
L.fitWidth = function(shown, size, maxWidth, font, minSize)
	local fitted, dy = fitWidth(shown, size, maxWidth, font, minSize)
	if type(shown) == "string" then
		record(shown, nil, size, fitted, maxWidth, font)
	end
	return fitted, dy
end

local main = __mainObject__.main
local function frame(name)
	screen = name
	runCallback("OnFrame")
end

main:SetMode("LIST")
frame("LIST")
screen = "BUILD"
newBuild()
local modes = { "IMPORT", "NOTES", "CONFIG", "TREE", "SKILLS", "ITEMS", "CALCS", "PARTY" }
local function drawTabs()
	for _, mode in ipairs(modes) do
		build.viewMode = mode
		frame(mode)
	end
end
drawTabs()

-- A build with items and skills: item slots, gem rows, more calculation sections and options
for _, raw in ipairs({ "New Item\nHeavy Bow\n25% increased Critical Damage Bonus", "New Item\nRazor Quarterstaff",
		"New Item\nIron Greaves\n+50 to maximum Life", "New Item\nRusted Cuirass" }) do
	build.itemsTab:CreateDisplayItemFromRaw(raw)
	build.itemsTab:AddDisplayItem()
end
build.skillsTab:PasteSocketGroup("Fireball 20/0  1\nPoison I 1/0  1\n")
build.skillsTab:PasteSocketGroup("Raise Zombie 20/0  1\n")
build.skillsTab:PasteSocketGroup("Lightning Arrow 20/0  1\n")
build.mainSocketGroup = 1
build.skillsTab:SetDisplayGroup(build.skillsTab.socketGroupList[1])
runCallback("OnFrame")
drawTabs()

-- Output: what does not fit first, then the smallest share of the size
local list = { }
for _, item in pairs(found) do
	table.insert(list, item)
end
table.sort(list, function(a, b)
	if a.overflow ~= b.overflow then
		return a.overflow
	end
	if a.ratio ~= b.ratio then
		return a.ratio < b.ratio
	end
	return a.shown < b.shown
end)
local lines = { string.format("Russian captions: %d shrunk to %d%% or less, or not fitting", #list, shrinkLimit * 100) }
local overflowCount = 0
for _, item in ipairs(list) do
	if item.overflow then
		overflowCount = overflowCount + 1
	end
	table.insert(lines, string.format("%-8s %-7s %-16s size %2d->%2d  width %4d of %4d  %s%s",
		item.overflow and "NOFIT" or "small", item.screen, item.control, item.size, item.fitted, item.width, item.room,
		item.shown:gsub("\n", " / "), item.english and ("  (" .. item.english:gsub("\n", " / ") .. ")") or ""))
end
print(table.concat(lines, "\n"))
if os.getenv("RU_LAYOUT_STRICT") == "1" and overflowCount > 0 then
	print(string.format("\n%d captions do not fit", overflowCount))
	os.exit(1)
end
