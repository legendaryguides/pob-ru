-- Entry point for luarun: loads PoB headless (HeadlessWrapper.lua, as busted's helper does),
-- then busted-lite and the given spec files, and exits with the number of failed tests.
-- The working directory is src/; LUARUN_* globals are set by Program.cs.

package.path = LUARUN_RUNTIME .. "/lua/?.lua;" .. LUARUN_RUNTIME .. "/lua/?/init.lua;" .. package.path
package.cpath = LUARUN_RUNTIME .. "/?.dll;" .. package.cpath

local files = { }
for file in LUARUN_FILES:gmatch("[^\n]+") do
	table.insert(files, file)
end

-- busted provides the command line as the global arg; Modules/Main.lua reads it
arg = arg or { }

-- A plain Lua file (not a spec) is just run after PoB has loaded
dofile("HeadlessWrapper.lua")
if __mainObject__ and __mainObject__.promptMsg then
	-- HeadlessWrapper would wait for Enter here; fail instead
	print("ERROR during startup: " .. tostring(__mainObject__.promptMsg))
	os.exit(1)
end
dofile(LUARUN_DIR .. "/busted-lite.lua")

for _, file in ipairs(files) do
	local chunk, err = loadfile(file)
	if not chunk then
		print("ERROR loading " .. file .. ": " .. err)
		os.exit(1)
	end
	-- busted runs each spec file in its own environment: globals it assigns (Copy = ...)
	-- stay in the file and do not replace PoB's functions
	setfenv(chunk, setmetatable({ }, { __index = _G }))
	local ok, loadErr = xpcall(chunk, debug.traceback)
	if not ok then
		print("ERROR running " .. file .. ": " .. loadErr)
		os.exit(1)
	end
end

os.exit(runBustedLite() > 0 and 1 or 0)
