-- Minimal stand-in for busted: describe / it / before_each / after_each / teardown and the
-- assert forms used in spec/System (assert.are.equals, assert.is_not_nil, assert.has_no.errors...).
-- Tests are collected while the spec file loads and run afterwards, in order.

local tests = { }
local stack = { { name = "", before = { }, after = { }, teardown = { } } }

local function current()
	return stack[#stack]
end

function describe(name, body)
	local block = { name = name, before = { }, after = { }, teardown = { }, parent = current() }
	table.insert(stack, block)
	body()
	table.remove(stack)
	table.insert(tests, { teardownOf = block })
end

function it(name, body)
	-- busted treats it() without a function as pending
	if body == nil then
		table.insert(tests, { name = name, pending = true })
		return
	end
	local names = { }
	for i = 2, #stack do
		table.insert(names, stack[i].name)
	end
	table.insert(names, name)
	table.insert(tests, { name = table.concat(names, " "), body = body, block = current() })
end

function pending(name)
	table.insert(tests, { name = name, pending = true })
end

function before_each(fn) table.insert(current().before, fn) end
function after_each(fn) table.insert(current().after, fn) end
function teardown(fn) table.insert(current().teardown, fn) end
-- stub(object, key): replaces a method with a no-op that records its calls
function stub(object, key)
	local original = object[key]
	local s = { calls = { } }
	object[key] = function(...)
		table.insert(s.calls, { ... })
	end
	function s:revert()
		object[key] = original
	end
	return s
end

setup = function(fn) fn() end
lazy_setup = setup
lazy_teardown = teardown

-- assert ---------------------------------------------------------------------

local function deepEqual(a, b, seen)
	if a == b then return true end
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	seen = seen or { }
	if seen[a] == b then return true end
	seen[a] = b
	for k, v in pairs(a) do
		if not deepEqual(v, b[k], seen) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

local function show(v)
	if type(v) == "string" then return string.format("%q", v) end
	return tostring(v)
end

-- name -> function(...) returning ok, failure message
local predicates = {
	equal = function(expected, actual) return expected == actual, "expected " .. show(expected) .. ", got " .. show(actual) end,
	same = function(expected, actual) return deepEqual(expected, actual), "tables/values are not the same: expected " .. show(expected) .. ", got " .. show(actual) end,
	near = function(expected, actual, tolerance) return math.abs(expected - actual) <= tolerance, "expected " .. show(expected) .. " +/- " .. show(tolerance) .. ", got " .. show(actual) end,
	matches = function(pattern, str, init, plain) return type(str) == "string" and str:find(pattern, init, plain) ~= nil, show(str) .. " does not match " .. show(pattern) end,
	["true"] = function(v) return v == true, "expected true, got " .. show(v) end,
	["false"] = function(v) return v == false, "expected false, got " .. show(v) end,
	["nil"] = function(v) return v == nil, "expected nil, got " .. show(v) end,
	truthy = function(v) return not not v, "expected truthy, got " .. show(v) end,
	falsy = function(v) return not v, "expected falsy, got " .. show(v) end,
	table = function(v) return type(v) == "table", "expected a table, got " .. type(v) end,
	string = function(v) return type(v) == "string", "expected a string, got " .. type(v) end,
	["function"] = function(v) return type(v) == "function", "expected a function, got " .. type(v) end,
	number = function(v) return type(v) == "number", "expected a number, got " .. type(v) end,
	error = function(fn) local ok, err = pcall(fn); return not ok, "expected an error, got none" end,
}
predicates.equals = predicates.equal
predicates.errors = predicates.error
predicates.match = predicates.matches

-- Number of value arguments; an argument after them is the failure message
local arity = { equal = 2, equals = 2, same = 2, near = 3, matches = 4, match = 4 }

local modifiers = { are = true, is = true, has = true, does = true, was = true, be = true, to = true, a = true }
local negations = { ["not"] = true, no = true }

local function makeProxy(negated)
	return setmetatable({ }, {
		__index = function(_, key)
			local neg = negated
			local name
			for word in key:lower():gmatch("[^_]+") do
				if negations[word] then
					neg = not neg
				elseif not modifiers[word] then
					name = (name and name .. "_" or "") .. word
				end
			end
			if not name then
				return makeProxy(neg)
			end
			local predicate = predicates[name]
			if not predicate then
				error("busted-lite: unsupported assert '" .. key .. "'", 2)
			end
			return function(...)
				-- luassert requires the value arguments: a call returning nothing is an error there
				-- (e.g. assert.is_falsy(f()) where f ends without return); is_nil accepts no arguments
				local minArgs = (name == "matches" or name == "match") and 2 or name == "nil" and 0 or arity[name] or 1
				if select("#", ...) < minArgs then
					error(string.format("the '%s' function requires a minimum of %d arguments, got: %d", name, minArgs, select("#", ...)), 2)
				end
				local ok, message = predicate(...)
				local args = { ... }
				local userMessage = args[(arity[name] or 1) + 1]
				-- matches(pattern, str, msg): a string in the init position is the message
				if (name == "matches" or name == "match") and type(args[3]) == "string" then
					userMessage = args[3]
				end
				if neg then ok = not ok; message = "negated: " .. message end
				if not ok then
					error((type(userMessage) == "string" and (userMessage .. ": ") or "") .. message, 2)
				end
			end
		end,
	})
end

-- spy.on(object, methodName): wraps the method and counts calls; :revert() puts it back
local function spyCheck(s, neg, count)
	local ok = count and #s.calls == count or not count and #s.calls > 0
	if neg then ok = not ok end
	if not ok then
		error(string.format("spy was called %d time(s), expected %s%s", #s.calls, neg and "not " or "", count and tostring(count) or "at least once"), 3)
	end
end
spy = {
	on = function(object, methodName)
		local original = object[methodName]
		local s = { calls = { } }
		object[methodName] = function(...)
			table.insert(s.calls, { ... })
			return original(...)
		end
		function s:revert()
			object[methodName] = original
		end
		return s
	end,
}
local function spyAssert(s)
	local was = {
		called = function(count) spyCheck(s, false, count) end,
		not_called = function() spyCheck(s, true) end,
	}
	return {
		was = was,
		was_called = was.called,
		was_not_called = was.not_called,
		called = was.called,
	}
end

assert = setmetatable({ }, {
	__index = function(_, key)
		if key == "fail" then
			return function(msg) error(msg or "assert.fail", 2) end
		end
		if key == "spy" then
			return spyAssert
		end
		return makeProxy(false)[key]
	end,
	__call = function(_, v, msg, ...)
		if not v then error(msg or "assertion failed!", 2) end
		return v, msg, ...
	end,
})

-- run ------------------------------------------------------------------------

local function collect(block, field, list)
	if block.parent then collect(block.parent, field, list) end
	for _, fn in ipairs(block[field]) do table.insert(list, fn) end
	return list
end

function runBustedLite()
	local passed, failed, skipped = 0, 0, 0
	for _, test in ipairs(tests) do
		if test.teardownOf then
			for _, fn in ipairs(test.teardownOf.teardown) do pcall(fn) end
		elseif test.pending then
			skipped = skipped + 1
			print("PENDING " .. test.name)
		else
			-- finally(fn) inside a test runs fn after the body, even when it fails
			local finalizers = { }
			finally = function(fn) table.insert(finalizers, fn) end
			local ok, err = xpcall(function()
				for _, fn in ipairs(collect(test.block, "before", { })) do fn() end
				test.body()
			end, debug.traceback)
			finally = nil
			for i = #finalizers, 1, -1 do
				local okFinal, errFinal = xpcall(finalizers[i], debug.traceback)
				if ok and not okFinal then ok, err = okFinal, errFinal end
			end
			local afters = collect(test.block, "after", { })
			for i = #afters, 1, -1 do
				local okAfter, errAfter = xpcall(afters[i], debug.traceback)
				if ok and not okAfter then ok, err = okAfter, errAfter end
			end
			if ok then
				passed = passed + 1
				print("PASS " .. test.name)
			else
				failed = failed + 1
				print("FAIL " .. test.name .. "\n    " .. tostring(err):gsub("\n", "\n    "))
			end
		end
	end
	print(string.format("%d passed, %d failed, %d pending", passed, failed, skipped))
	return failed
end
