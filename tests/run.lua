-- Minimal busted-style runner for Lua 5.1 (the WoW Lua version).
-- Specs use describe/it/before_each and assert.* so they can move to busted later.
-- Usage: lua5.1 tests/run.lua <spec files...>

package.path = "./?.lua;" .. package.path

local failures, passed = {}, 0
local stack, hooks = {}, {}

local function deepEqual(a, b)
	if a == b then return true end
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	for k, v in pairs(a) do
		if not deepEqual(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

local function show(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
	local parts = {}
	for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. show(v[k]) end
	return "{" .. table.concat(parts, ", ") .. "}"
end

local function check(ok, message)
	if not ok then error(message, 3) end
end

local luaAssert = assert
assert = setmetatable({
	equals = function(expected, actual)
		check(expected == actual, "expected " .. show(expected) .. ", got " .. show(actual))
	end,
	same = function(expected, actual)
		check(deepEqual(expected, actual), "expected " .. show(expected) .. ", got " .. show(actual))
	end,
	is_true = function(v) check(v == true, "expected true, got " .. show(v)) end,
	is_false = function(v) check(v == false, "expected false, got " .. show(v)) end,
	is_nil = function(v) check(v == nil, "expected nil, got " .. show(v)) end,
	truthy = function(v) check(v, "expected truthy, got " .. show(v)) end,
	near = function(expected, actual, tolerance)
		check(math.abs(expected - actual) <= tolerance, "expected " .. expected .. " ± " .. tolerance .. ", got " .. actual)
	end,
}, { __call = function(_, ...) return luaAssert(...) end })

function describe(name, body)
	stack[#stack + 1] = name
	hooks[#stack] = {}
	body()
	hooks[#stack] = nil
	stack[#stack] = nil
end

function before_each(fn)
	table.insert(hooks[#stack], fn)
end

-- Runs after each test, also when the test fails.
function after_each(fn)
	hooks[#stack].after = hooks[#stack].after or {}
	table.insert(hooks[#stack].after, fn)
end

function it(name, body)
	local title = table.concat(stack, " > ") .. " > " .. name
	local ok, err = pcall(function()
		for level = 1, #stack do
			for _, fn in ipairs(hooks[level]) do fn() end
		end
		body()
	end)
	for level = #stack, 1, -1 do
		for _, fn in ipairs(hooks[level].after or {}) do
			local afterOk, afterErr = pcall(fn)
			if ok and not afterOk then ok, err = false, afterErr end
		end
	end
	if ok then
		passed = passed + 1
	else
		failures[#failures + 1] = title .. "\n    " .. tostring(err)
	end
end

for _, file in ipairs(arg) do
	local chunk, err = loadfile(file)
	if not chunk then
		failures[#failures + 1] = file .. "\n    " .. err
	else
		chunk()
	end
end

for _, f in ipairs(failures) do io.write("FAIL ", f, "\n") end
io.write(string.format("%d passed, %d failed\n", passed, #failures))
os.exit(#failures == 0 and 0 or 1)
