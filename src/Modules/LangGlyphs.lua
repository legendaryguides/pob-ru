-- Path of Building
--
-- Module: Lang Glyphs
-- The fonts have ASCII and Cyrillic only. Game texts (src/Lang/ru, generated) keep the
-- typography of the client: « » — – … № and so on. These are replaced with ASCII when the
-- texts are loaded, so the generated files stay as in the game.
--
local M = { }

local replacements = {
	["\194\171"] = "\"",     -- « U+00AB
	["\194\187"] = "\"",     -- » U+00BB
	["\226\128\156"] = "\"", -- “ U+201C
	["\226\128\157"] = "\"", -- ” U+201D
	["\226\128\158"] = "\"", -- „ U+201E
	["\226\128\152"] = "'",  -- ‘ U+2018
	["\226\128\153"] = "'",  -- ’ U+2019
	["\226\128\144"] = "-",  -- ‐ U+2010
	["\226\128\145"] = "-",  -- ‑ U+2011
	["\226\128\146"] = "-",  -- ‒ U+2012
	["\226\128\147"] = "-",  -- – U+2013
	["\226\128\148"] = "-",  -- — U+2014
	["\226\128\149"] = "-",  -- ― U+2015
	["\226\136\146"] = "-",  -- − U+2212
	["\226\128\166"] = "...", -- … U+2026
	["\226\128\162"] = "-",  -- • U+2022
	["\194\183"] = "-",      -- · U+00B7
	["\226\132\150"] = "N",  -- № U+2116
	["\194\160"] = " ",      -- no-break space U+00A0
	["\226\128\175"] = " ",  -- narrow no-break space U+202F
	["\226\128\142"] = "",   -- left-to-right mark U+200E
	["\226\128\143"] = "",   -- right-to-left mark U+200F
	["\226\128\139"] = "",   -- zero width space U+200B
	["\204\129"] = "",       -- combining acute accent U+0301 (stress mark: "бо́льшим")
	["\195\164"] = "a",      -- ä
	["\195\182"] = "o",      -- ö
	["\195\188"] = "u",      -- ü
	["\195\161"] = "a",      -- á
	["\195\169"] = "e",      -- é
	["\195\173"] = "i",      -- í
	["\195\179"] = "o",      -- ó
}

-- Text with the characters above replaced; others are kept
function M.text(text)
	if type(text) ~= "string" or not text:find("[\194\195\204\226]") then
		return text
	end
	return (text:gsub("[\194-\244][\128-\191]+", function(char)
		return replacements[char]
	end))
end

-- Replaces the characters in every string value of a table (nested tables too), in place.
-- Keys are not changed: they are English texts or ids.
function M.table(tbl, seen)
	seen = seen or { }
	if seen[tbl] then
		return tbl
	end
	seen[tbl] = true
	for key, value in pairs(tbl) do
		if type(value) == "string" then
			tbl[key] = M.text(value)
		elseif type(value) == "table" then
			M.table(value, seen)
		end
	end
	return tbl
end

-- First character the fonts cannot draw (not ASCII, not А-я Ё ё), or nil
function M.undrawable(text)
	for char in text:gmatch("[\128-\255][\128-\191]*") do
		local codepoint = #char == 2 and (char:byte(1) - 192) * 64 + char:byte(2) - 128
		if not (codepoint == 1025 or codepoint == 1105 or (codepoint and codepoint >= 1040 and codepoint <= 1103)) then
			return char
		end
	end
end

return M
