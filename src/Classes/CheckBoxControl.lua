-- Path of Building
--
-- Class: Check Box Control
-- Basic check box control.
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

---@class CheckBoxControl: Control, TooltipHost
local CheckBoxClass = newClass("CheckBoxControl", "Control", "TooltipHost")

function CheckBoxClass:CheckBoxControl(anchor, rect, label, changeFunc, tooltipText, initialState)
	rect[4] = rect[3] or 0
	self:Control(anchor, rect)
	self:TooltipHost(tooltipText)
	self.label = label
	self.labelWidth = DrawStringWidth(self.width - 4, "VAR", type(label) == "string" and label or "") + 5
	self.changeFunc = changeFunc
	self.state = initialState
	self.checkImage = nil
	return self
end

-- For a box with its label on the left, in its x offset (a gap after the control before it):
-- a translation longer than the offset moves the box, and the row after it, to the right
-- instead of being made smaller
function CheckBoxClass:GrowForTranslation()
	local baseX = self.x
	self.x = function()
		local base = type(baseX) == "function" and baseX(self) or baseX
		local english = self:GetProperty("label")
		if not L or type(english) ~= "string" then
			return base
		end
		return math.max(base, DrawStringWidth(self:GetProperty("height") - 4, "VAR", L.ui(english)) + 5)
	end
	self.maxTextWidth = function()
		return self:GetProperty("x") - 5
	end
	return self
end

function CheckBoxClass:IsMouseOver()
	if not self:IsShown() then
		return false
	end
	local x, y = self:GetPos()
	local width, height = self:GetSize()
	local cursorX, cursorY = GetCursorPos()

	-- move x left by label width, increase width by label width
	local label = self:GetProperty("label")
	if label then
		width = width + self.labelWidth
		if not self.labelRight then
			x = x - self.labelWidth
		end
	end
	return cursorX >= x and cursorY >= y and cursorX < x + width and cursorY < y + height
end

function CheckBoxClass:Draw(viewPort, noTooltip)
	local x, y = self:GetPos()
	local size = self.width
	local enabled = self:IsEnabled()
	local mOver = self:IsMouseOver()
	if not enabled then
		SetDrawColor(0.33, 0.33, 0.33)
	elseif mOver then
		SetDrawColor(1, 1, 1)
	elseif self.borderFunc then
		local r, g, b = self.borderFunc()
		SetDrawColor(r, g, b)
	elseif self.checkImage and self.state then
		SetDrawColor(0.75, 0.75, 0.75)
	else
		SetDrawColor(0.5, 0.5, 0.5)
	end
	DrawImage(nil, x, y, size, size)
	if not enabled then
		SetDrawColor(0, 0, 0)
	elseif self.clicked and mOver then
		SetDrawColor(0.5, 0.5, 0.5)
	elseif mOver then
		SetDrawColor(0.33, 0.33, 0.33)
	else
		SetDrawColor(0, 0, 0)
	end
	DrawImage(nil, x + 1, y + 1, size - 2, size - 2)
	if self.checkImage then
		if self.state then
			if not enabled then
				SetDrawColor(0.33, 0.33, 0.33)
			elseif mOver then
				SetDrawColor(2, 2, 2)
			else
				SetDrawColor(1, 1, 1)
			end
		else
			SetDrawColor(0.5, 0.5, 0.5)
		end
		DrawImage(self.checkImage.handle, x + 1, y + 1, size - 2, size - 2, unpack(self.checkImage))
	else
		if self.state then
			if not enabled then
				SetDrawColor(0.33, 0.33, 0.33)
			elseif mOver then
				SetDrawColor(1, 1, 1)
			else
				SetDrawColor(0.75, 0.75, 0.75)
			end
			main:DrawCheckMark(x + size/2, y + size/2, size * 0.8)
		end
	end
	if enabled then
		SetDrawColor(1, 1, 1)
	else
		SetDrawColor(0.33, 0.33, 0.33)
	end
	local english = self:GetProperty("label")
	local label = ui(english)
	if label then
		local textSize, dy
		local maxTextWidth = self:GetProperty("maxTextWidth")
		local anchor = self.anchor
		if maxTextWidth and L and label ~= english then
			-- A caption in a column of fixed width (e.g. Configuration tab)
			textSize, dy = L.fitWidth(label, size - 4, maxTextWidth)
		elseif L and label ~= english and not self.labelRight and anchor.point == "LEFT" and anchor.otherPoint == "RIGHT" and type(self:GetProperty("x")) == "number" then
			-- The label is in the gap after the control before it: not wider than the gap (or
			-- than the English label, where that already took more)
			local gap = math.max(self:GetProperty("x") - 5, DrawStringWidth(size - 4, "VAR", english))
			textSize, dy = L.fitWidth(label, size - 4, gap)
		else
			textSize, dy = fit(english, label, size - 4)
		end
		if self.labelRight then
			DrawString(x + size + 5, y + 2 + dy, "LEFT", textSize, "VAR", label)
		else
			DrawString(x - 5, y + 2 + dy, "RIGHT_X", textSize, "VAR", label)
		end
	end
	if mOver and not noTooltip then
		SetDrawLayer(nil, 100)
		self:DrawTooltip(x, y, size, size, viewPort, self.state)
		SetDrawLayer(nil, 0)
	end
end

function CheckBoxClass:OnKeyDown(key)
	if not self:IsShown() or not self:IsEnabled() then
		return
	end
	if key == "LEFTBUTTON" then
		self.clicked = true
	end
	return self
end

function CheckBoxClass:OnKeyUp(key)
	if not self:IsShown() or not self:IsEnabled() then
		return
	end
	if key == "LEFTBUTTON" then
		if self:IsMouseOver() then
			self.state = not self.state
			if self.changeFunc then
				self.changeFunc(self.state)
			end
		end
	end
	self.clicked = false
end

---@param image table @The image to display instead of a check.  Expects a `handle` field with an image handle, and the sprite position at index `1`.  All other fields are ignored.  Set to `nil` to draw a normal check.
function CheckBoxClass:SetCheckImage(image)
	self.checkImage = image
end
