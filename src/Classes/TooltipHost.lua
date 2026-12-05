-- Path of Building
--
-- Class: Tooltip Host
-- Tooltip host
--
-- Russian text of a label when it is drawn (Modules/Lang.lua; L is not there before Data.lua is loaded)
local function ui(text)
	return L and L.ui(text) or text
end
---@class TooltipHost
local TooltipHostClass = newClass("TooltipHost")

function TooltipHostClass:TooltipHost(tooltipText)
	self.tooltip = new("Tooltip"):Tooltip()
	self.tooltipText = tooltipText
	return self
end

function TooltipHostClass:DrawTooltip(x, y, width, height, viewPort, ...)
	if self.tooltipFunc then
		self.tooltipFunc(self.tooltip, ...)
		self.tooltip:Draw(x, y, width, height, viewPort)
	else
		local tooltipText = self.Object:GetProperty("tooltipText")
		if tooltipText then
			self.tooltip:Clear()
			self.tooltip:AddLine(14, ui(tooltipText))
			self.tooltip:Draw(x, y, width, height, viewPort)
		end
	end
end
