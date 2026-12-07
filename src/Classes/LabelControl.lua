-- Path of Building
--
-- Class: Label Control
-- Simple text label.
--
-- Russian text of a label when it is drawn (Modules/Lang.lua; L is not there before Data.lua is loaded)
local function ui(text)
	return L and L.ui(text) or text
end
-- Font size that keeps a translated label within the room of the English one
local function fit(english, shown, size, extraRoom)
	if L then
		return L.fitSize(english, shown, size, nil, extraRoom)
	end
	return size, 0
end

---@class LabelControl: Control
local LabelClass = newClass("LabelControl", "Control")

---@param anchor? Anchor
---@param rect? Rect
---@param label? Prop<string>
function LabelClass:LabelControl(anchor, rect, label)
	self:Control(anchor, rect)
	self.label = label
	self.width = function()
		-- The English width: other controls are placed next to it
		return DrawStringWidth(self:GetProperty("height"), "VAR", self:GetProperty("label"))
	end
	return self
end

-- The label takes the width of its translation (controls after it move) and is drawn at
-- full size. Only for labels with room after them.
function LabelClass:GrowForTranslation()
	self.width = function()
		local label = self:GetProperty("label")
		return DrawStringWidth(self:GetProperty("height"), "VAR", L and L.ui(label) or label)
	end
	self.maxTextWidth = function()
		return self:GetProperty("width")
	end
	return self
end

function LabelClass:Draw()
	local x, y = self:GetPos()
	local label = self:GetProperty("label")
	local shown = ui(label)
	local height = self:GetProperty("height")
	local maxTextWidth = self:GetProperty("maxTextWidth")
	if shown ~= label and maxTextWidth and L then
		-- A caption in a column of fixed width (e.g. Configuration tab, a column header)
		local size, dy = L.fitWidth(shown, height, maxTextWidth)
		if self.anchor.point and self.anchor.point:find("RIGHT") then
			DrawString(x + self:GetSize(), y + dy, "RIGHT_X", size, "VAR", shown)
		else
			DrawString(x, y + dy, "LEFT", size, "VAR", shown)
		end
		return
	end
	if shown ~= label and self.anchor.point and self.anchor.point:find("RIGHT") then
		-- Anchored by its right side (a caption before a control): a longer text grows to the
		-- left, where there is usually free room, instead of over the control
		local size, dy = fit(label, shown, height, height * 3)
		DrawString(x + self:GetSize(), y + dy, "RIGHT_X", size, "VAR", shown)
		return
	end
	local size, dy = fit(label, shown, height)
	DrawString(x, y + dy, "LEFT", size, "VAR", shown)
end
