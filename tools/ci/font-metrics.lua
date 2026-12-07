-- Text widths as the engine measures them (SimpleGraphic r_font.cpp StringWidth, with our
-- ru-unicode.patch), from the font files in runtime/SimpleGraphic/Fonts. Headless runs have no
-- engine: _SimpleGraphic.def.lua's DrawStringWidth returns 1. Used by tools/ci/ru-layout.lua.
--   local metrics = dofile("../tools/ci/font-metrics.lua")("../runtime/SimpleGraphic/Fonts")
--   metrics.width(16, "VAR", "Текст")
return function(fontDir)
	local utf8 = require("lua-utf8")
	local fontFiles = {
		["FIXED"] = "Bitstream Vera Sans Mono",
		["VAR"] = "Liberation Sans",
		["VAR BOLD"] = "Liberation Sans Bold",
		["FONTIN SC"] = "Fontin SmallCaps",
		["FONTIN SC ITALIC"] = "Fontin SmallCaps Italic",
		["FONTIN"] = "Fontin",
		["FONTIN ITALIC"] = "Fontin Italic",
	}
	local fonts = { }

	-- A font: list of { height, advance = { [codepoint] = xadvance } }, smallest height first
	local function loadFont(name)
		local fileName = fontFiles[name] or fontFiles["VAR"]
		if fonts[fileName] then
			return fonts[fileName]
		end
		local file = assert(io.open(fontDir .. "/" .. fileName .. ".tgf", "rb"))
		local heights, current = { }, nil
		for line in file:lines() do
			local height = line:match("^HEIGHT%s+(%d+)")
			if height then
				current = { height = tonumber(height), advance = { } }
				table.insert(heights, current)
			elseif current then
				-- The engine: width + spLeft + spRight, spLeft = xoffset, spRight = xadvance - xoffset - width
				local id = line:match("char id=(%d+)")
				local xa = line:match("xadvance=(%-?%d+)")
				if id and xa then
					current.advance[tonumber(id)] = tonumber(xa)
				end
			end
		end
		file:close()
		table.sort(heights, function(a, b) return a.height < b.height end)
		fonts[fileName] = heights
		return heights
	end

	-- The font height the engine draws a text of the given height with (fontHeightMap): sizes
	-- from a font height up to the next one use it, except those within half the gap below the
	-- next one, which use the next one; sizes below the smallest use the smallest
	local function pickHeight(heights, height)
		height = math.floor(height)
		local chosen = heights[1]
		for i, fh in ipairs(heights) do
			if height >= fh.height then
				chosen = fh
			else
				local below = heights[i - 1] and heights[i - 1].height or 0
				local lim = math.floor((fh.height - below - 1) / 2)
				if i > 1 and height >= fh.height - lim then
					chosen = fh
				end
				break
			end
		end
		return chosen
	end

	local metrics = { }

	-- Width of one line in pixels; colour codes (^x123456, ^1) take no room, a tab is 4 spaces.
	-- Characters the font does not have are drawn as "[U+XXXX]" in a smaller font: counted at
	-- the same size here (a few pixels more than the engine, enough to see the problem)
	local function lineWidth(heights, height, line)
		local fh = pickHeight(heights, height)
		local scale = height / fh.height
		local width = 0
		local pos, len = 1, #line
		while pos <= len do
			local escape = line:match("^%^x%x%x%x%x%x%x", pos) or line:match("^%^%d", pos)
			if escape then
				pos = pos + #escape
			else
				local char = line:match("^[%z\1-\127\194-\244][\128-\191]*", pos)
				if not char then
					char = line:sub(pos, pos)
				end
				pos = pos + #char
				local cp = utf8.byte(char) or char:byte()
				if cp == 9 then
					width = math.ceil(width + 4 * (fh.advance[32] or 0) * scale)
				elseif fh.advance[cp] then
					width = math.ceil(width + fh.advance[cp] * scale)
				else
					for _ in string.format("[U+%04X]", cp):gmatch(".") do
						width = math.ceil(width + (fh.advance[63] or 0) * scale)
					end
				end
			end
		end
		return width
	end

	function metrics.width(height, font, text)
		if type(text) ~= "string" then
			return 0
		end
		local heights = loadFont(font)
		local width = 0
		for line in (text .. "\n"):gmatch("([^\n]*)\n") do
			width = math.max(width, lineWidth(heights, height, line))
		end
		return width
	end

	-- Does the font draw every character of the text (not as "[U+XXXX]")
	function metrics.missingChar(font, text)
		local heights = loadFont(font)
		for _, cp in utf8.codes(text) do
			if cp >= 32 and not heights[1].advance[cp] then
				return cp
			end
		end
	end

	return metrics
end
