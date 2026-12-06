-- Path of Building
--
-- Class: Search Host
-- Search host
--

---@class SearchHost
local SearchHostClass = newClass("SearchHost")
local utf8 = require("lua-utf8")

-- altValueAccessor (optional): another text of an entry (the English one of a translated
-- label) that is searched when the shown value does not match
function SearchHostClass:SearchHost(listAccessor, valueAccessor, ignoreOrder, altValueAccessor)
	self.searchListAccessor = listAccessor
	self.valueAccessor = valueAccessor
	self.altValueAccessor = altValueAccessor
	self.searchTerm = ""
	self.searchInfos = {}
	self.ignoreOrder = ignoreOrder or false
	return self
end

local function splitWords(s)
	local words = {}
	for word in s:gmatch("%S+") do
		table.insert(words, word)
	end
	return words
end

-- Lower case for Latin and Cyrillic letters. The match ranges are byte positions in the
-- original text, so a text whose length would change is lowered in ASCII only.
local function lowerCase(text)
	local lowered = utf8.lower(text)
	if #lowered ~= #text then
		return string.lower(text)
	end
	return lowered
end

local function wordsToCaselessPatterns(words)
	local patterns = {}
	for idx = 1, #words do
		-- escape all non alphanumeric chars; the searched text is lowered as well
		patterns[idx] = string.gsub(lowerCase(words[idx]), "%W", "%%%1")
	end
	return patterns
end

local function matchWords(searchWords, entry, valueAccessor, ignoreOrder)
	local value = lowerCase(valueAccessor and valueAccessor(entry) or entry)
	local searchInfo = { ranges = {}, matches = true }
	local lastMatchEnd = 0
	for _, word in ipairs(searchWords) do
		local from, to = string.find(value, word, lastMatchEnd + 1)
		if (from) then
			local range = { from = from, to = to }
			table.insert(searchInfo.ranges, range)
			if not ignoreOrder then
				lastMatchEnd = to
			end
		else
			-- at least one search word did not match at least once (respecting order)
			searchInfo.matches = false
		end
	end
	if ignoreOrder then
		-- sort to be in left to right order
		table.sort(searchInfo.ranges, function(a, b)
			return a.from < b.from
		end)
		-- merge overlapping ranges
		local i = 1
		while searchInfo.ranges[i] do
			local this = searchInfo.ranges[i]
			local next = searchInfo.ranges[i + 1]
			if next and next.from <= this.to then
				this.to = math.max(this.to, next.to)
				table.remove(searchInfo.ranges, i + 1)
				-- Check this range again because another range may overlap it.
			else
				i = i + 1
			end
		end
	end
	return searchInfo
end

local function matchTerm(searchTerm, list, valueAccessor, ignoreOrder, altValueAccessor)
	if not searchTerm or searchTerm == "" or not list then
		return {}
	end

	local searchInfos = {}
	local searchPatterns = wordsToCaselessPatterns(splitWords(searchTerm))
	for idx, entry in ipairs(list) do
		searchInfos[idx] = matchWords(searchPatterns, entry, valueAccessor, ignoreOrder)
		if not searchInfos[idx].matches and altValueAccessor then
			local altValue = altValueAccessor(entry)
			if altValue and matchWords(searchPatterns, altValue, nil, ignoreOrder).matches then
				-- Nothing to highlight in the shown text
				searchInfos[idx] = { ranges = {}, matches = true }
			end
		end
	end
	return searchInfos
end

function SearchHostClass:IsSearchActive()
	return self.searchTerm and self.searchTerm ~= ""
end

function SearchHostClass:OnSearchChar(char)
	if char:match("%s") then
		-- don't allow space char if search is empty or last character is already a space char
		if self.searchTerm == "" or self.searchTerm:sub(-1):match("%s") then
			return self
		end
	end
	if not char:match("%c") then
		self.searchTerm = self.searchTerm .. char
		self:UpdateSearch()
	end
	return self
end

function SearchHostClass:OnSearchKeyDown(key)
	if self:IsSearchActive() and key == "ESCAPE" then
		self:ResetSearch()
		return self
	elseif self:IsSearchActive() and key == "BACK" then
		self.searchTerm = utf8.sub(self.searchTerm, 1, -2)
		self:UpdateSearch()
		return self
	end
end

function SearchHostClass:UpdateMatchCount()
		local matchCount = 0
		for _, info in ipairs(self.searchInfos) do
			if (info and info.matches) then
				matchCount = matchCount + 1
			end
		end
		self.matchCount = matchCount
end

function SearchHostClass:GetMatchCount()
	return self.matchCount
end

function SearchHostClass:UpdateSearch()
	if self.searchListAccessor then
		self.searchInfos = matchTerm(self.searchTerm, self.searchListAccessor(), self.valueAccessor, self.ignoreOrder, self.altValueAccessor)
		self:UpdateMatchCount()
	end
end

function SearchHostClass:ResetSearch()
	self.searchTerm = ""
	self.matchCount = 0
	self.searchInfos = {}
end

function SearchHostClass:GetSearchTermPretty()
	local color = self:IsSearchActive() and self.matchCount > 0 and "^xFFFFFF" or "^xFF0000"
	return color .. self.searchTerm
end
