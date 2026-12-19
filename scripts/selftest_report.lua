-- Print the self-test report from the addon's saved variables file (see WellFedCountdown/dev/SelfTest.lua).
-- Usage: lua5.1 scripts/selftest_report.lua <SavedVariables/WellFedCountdown.lua> [mode]
--   (no mode)    the summary: every check, the problems, and short data
--   full         every check with all its data
--   check NAME   one check's data in full
--   run          only the run number (0 when there is no report yet)
--   shots        only how many screenshots the newest run took
-- Exit code: 0 all checks passed, 1 a check failed, 2 no report.

local file, mode, name = arg[1], arg[2] or "summary", arg[3]

-- The file is Lua that sets globals: run it with no access to anything else.
local env = {}
local chunk = assert(loadfile(file))
setfenv(chunk, env)
assert(pcall(chunk))
local saved = env.WellFedCountdownSelfTest or {}
local last = saved.last

if mode == "run" then
	print(saved.run or 0)
	os.exit(0)
elseif mode == "shots" then
	print(last and last.shots and #last.shots or 0)
	os.exit(0)
end

local function SortedKeys(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b)
		if type(a) == type(b) then return a < b end
		return type(a) == "number"
	end)
	return keys
end

local function IsList(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n == #t
end

-- One line: {a = 1, b = {"x", "y"}}
local function Show(v)
	if type(v) == "string" then return string.format("%q", v) end
	if type(v) ~= "table" then return tostring(v) end
	local parts = {}
	if IsList(v) then
		for _, item in ipairs(v) do parts[#parts + 1] = Show(item) end
	else
		for _, k in ipairs(SortedKeys(v)) do parts[#parts + 1] = tostring(k) .. " = " .. Show(v[k]) end
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

-- Indented, one value per line once a table does not fit on one line.
local WIDTH = 100
local function Dump(v, indent, out)
	local line = Show(v)
	if type(v) ~= "table" or #line + #indent <= WIDTH then
		out[#out] = out[#out] .. line
		return
	end
	out[#out] = out[#out] .. "{"
	local list = IsList(v)
	for _, k in ipairs(SortedKeys(v)) do
		out[#out + 1] = indent .. "  " .. (list and "" or tostring(k) .. " = ")
		Dump(v[k], indent .. "  ", out)
	end
	out[#out + 1] = indent .. "}"
end

local function Print(prefix, v, indent)
	local out = { prefix }
	Dump(v, indent or "", out)
	print(table.concat(out, "\n"))
end

if not last then
	print("No self-test report yet. In game, type: /wfc selftest")
	os.exit(2)
end

if mode == "check" then
	for _, result in ipairs(last.results) do
		if result.name == name then
			Print("", result.data)
			os.exit(result.ok and 0 or 1)
		end
	end
	print("No check named " .. tostring(name))
	os.exit(2)
end

local client = last.client or {}
print(string.format("Self-test run %s, %s. Client %s build %s, interface %s.", tostring(last.run), tostring(last.date),
	tostring(client.version), tostring(client.build), tostring(client.interface)))
print(last.summary)
local SHORT = 160
for _, result in ipairs(last.results) do
	print("")
	local data = Show(result.data)
	local inline = mode ~= "full" and #data <= SHORT
	print((result.ok and "PASS " or "FAIL ") .. result.name .. (inline and data ~= "{}" and ("  " .. data) or ""))
	for _, problem in ipairs(result.problems) do print("  - " .. (problem:gsub("\n", "\n    "))) end
	if not inline then
		if mode == "full" or not result.ok then
			Print("  data: ", result.data, "  ")
		else
			print("  data: " .. #data .. " characters (scripts/selftest.sh --check " .. result.name .. ")")
		end
	end
end
if last.shots then
	print("")
	if last.shots.skipped then print("Screenshots skipped: " .. last.shots.skipped) end
	for i, shot in ipairs(last.shots) do
		print("Screenshot " .. i .. ": " .. shot.style .. (shot.note and (" (" .. shot.note .. ")") or ""))
	end
end
os.exit(last.failed == 0 and 0 or 1)
