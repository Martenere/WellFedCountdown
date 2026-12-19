-- Self-test in the real client, for development (not in the release zip). "/wfc selftest" reloads
-- (so the newest synced code runs), runs every check a moment after login, keeps the report and asks
-- for a second reload: the client writes saved variables to disk only on a reload or logout, and
-- allows ReloadUI only from a click. scripts/selftest.sh then reads the report.
--
-- WellFedCountdownSelfTest (saved variables): {
--   pending = true while a run waits for its reload, run = finished runs, last = the newest report,
--   errors = errors this session, eats = the last eating sessions (how long Well Fed really took),
-- }
local addonName, ns = ...

local SelfTest = {}
ns.SelfTest = SelfTest

SelfTest.DELAY = 3 -- seconds after entering the world, so item and spell data have loaded
SelfTest.MAX_ERRORS = 50
SelfTest.MAX_EATS = 10
SelfTest.MAX_DEPTH = 6

-- Buff foods to read in the client's language: Spiced Wolf Meat, Roasted Boar Meat, Westfall Stew.
SelfTest.FOODS = { 2680, 2681, 733 }

SelfTest.checks = {} -- { name, run }, in run order

local saved = {}
local errors = {} -- errors before login wait here

function SelfTest.Add(name, run)
	SelfTest.checks[#SelfTest.checks + 1] = { name = name, run = run }
end

function SelfTest.LogError(err)
	if #errors >= SelfTest.MAX_ERRORS then return end
	errors[#errors + 1] = { message = tostring(err), stack = debugstack and debugstack(3) or nil }
end

-- PLAYER_LOGIN: returns the table to keep in WellFedCountdownSelfTest.
function SelfTest.Init(db)
	saved = db or {}
	saved.errors = errors
	saved.eats = saved.eats or {}
	saved.casts = saved.casts or {}
	return saved
end

-- mode: nil for the checks only; "shots" also takes a screenshot of the bar in each style;
-- "cutouts" takes the README pictures instead (scripts/screens.sh).
function SelfTest.Request(mode)
	saved.pending = { shots = mode == "shots", cutouts = mode == "cutouts" }
	print(ns.TITLE .. ": reloading to run the self-test.")
	ReloadUI()
end

-- Eating log --------------------------------------------------------------------------------------
-- Only around buff food: the development build costs no more than the release when not eating.
--   casts: buff food casts, newest first: spell, text, seconds read.
--   eats: buff food meals, newest first: gap (eating buff start - cast), wellFedAfter (seconds from
--   the start until the client gave Well Fed), endedAfter and why (done, stopped).

SelfTest.MAX_CASTS = 15
local session

function SelfTest.OnFoodCast(cast)
	local ok, name = pcall(C_Spell.GetSpellName, cast.spellID)
	local text = C_Spell.GetSpellDescription(cast.spellID)
	table.insert(saved.casts, 1, { at = cast.at, spellID = cast.spellID, name = ok and name or nil,
		description = text, seconds = cast.seconds })
	saved.casts[SelfTest.MAX_CASTS + 1] = nil
end

function SelfTest.OnEatStart(cast, eating)
	if session then SelfTest.OnEatEnd("replaced", eating.start) end
	session = { start = eating.start, name = eating.name, spellID = cast.spellID, seconds = cast.seconds,
		gap = eating.start - cast.at }
	table.insert(saved.eats, 1, session)
	saved.eats[SelfTest.MAX_EATS + 1] = nil
end

-- A buff change during a meal: note when Well Fed arrives.
function SelfTest.OnBuffs(info)
	if not session or session.wellFedAfter then return end
	local wellFed = ns.WellFedName()
	local added = info and not info.isFullUpdate and info.addedAuras
	local buffs = added and {} or ns.PlayerBuffs()
	for _, aura in ipairs(added or {}) do
		buffs[#buffs + 1] = { name = aura.name, start = aura.duration > 0 and aura.expirationTime - aura.duration or nil }
	end
	for _, buff in ipairs(buffs) do
		if buff.name == wellFed and buff.start and buff.start >= session.start - 0.5 then
			session.wellFedAfter = buff.start - session.start
		end
	end
end

function SelfTest.OnEatEnd(reason, now)
	if not session then return end
	session.endedAfter, session.reason = now - session.start, reason
	session = nil
end

-- Running ------------------------------------------------------------------------------------------

-- A copy that the client can save: no functions, frames or secret values, no loops.
local function Plain(value, depth)
	if issecretvalue and issecretvalue(value) then return "<secret>" end
	local kind = type(value)
	if kind == "string" or kind == "number" or kind == "boolean" or kind == "nil" then return value end
	if kind ~= "table" then return "<" .. kind .. ">" end
	depth = depth or 1
	if depth > SelfTest.MAX_DEPTH then return "<deep>" end
	local copy = {}
	for k, v in pairs(value) do
		if type(k) == "string" or type(k) == "number" then copy[k] = Plain(v, depth + 1) end
	end
	return copy
end

function SelfTest.Run(shots)
	local results, failed, names = {}, 0, {}
	for _, check in ipairs(SelfTest.checks) do
		local t = { data = {}, problems = {} }
		function t:Expect(ok, message)
			if not ok then self.problems[#self.problems + 1] = tostring(message) end
			return ok
		end
		local ok, err = xpcall(function() check.run(t) end, function(e) return debug.traceback(tostring(e), 2) end)
		if not ok then t.problems[#t.problems + 1] = "error: " .. tostring(err) end
		local passed = #t.problems == 0
		if not passed then
			failed = failed + 1
			names[#names + 1] = check.name
		end
		results[#results + 1] = { name = check.name, ok = passed, problems = t.problems, data = Plain(t.data) }
	end
	local summary = (#results - failed) .. " passed, " .. failed .. " failed"
	if failed > 0 then summary = summary .. ": " .. table.concat(names, ", ") end
	local version, build, _, interface = GetBuildInfo()
	saved.run = (saved.run or 0) + 1
	saved.last = {
		run = saved.run, date = date("%Y-%m-%d %H:%M:%S"), summary = summary, failed = failed, results = results,
		client = { version = version, build = build, interface = interface }, shots = shots,
	}
	local text = ns.TITLE .. " self-test " .. saved.run .. ": " .. summary .. "."
	print(text .. " Reload to save it (/reload).")
	StaticPopupDialogs.WELLFEDCOUNTDOWN_SAVE = {
		text = "%s\n\nReload to save it?", button1 = "Reload", button2 = "Later",
		OnAccept = function() ReloadUI() end,
		timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
	}
	StaticPopup_Show("WELLFEDCOUNTDOWN_SAVE", text)
end

-- PLAYER_ENTERING_WORLD: run a requested self-test. The request is cleared first, so a broken run
-- never reloads again and again.
function SelfTest.OnEnteringWorld()
	local pending = saved.pending
	if not pending then return end
	saved.pending = nil
	for _, id in ipairs(SelfTest.FOODS) do
		C_Item.RequestLoadItemDataByID(id)
		local _, spellID = C_Item.GetItemSpell(id)
		if spellID then C_Spell.RequestLoadSpellData(spellID) end
	end
	C_Timer.After(SelfTest.DELAY, function()
		local function Run(shots)
			local ok, err = pcall(SelfTest.Run, shots)
			if not ok then SelfTest.LogError(err) end
		end
		if type(pending) ~= "table" then return Run(nil) end
		if pending.shots then return SelfTest.Shots(Run) end
		if pending.cutouts then return SelfTest.Cutouts(Run) end
		Run(nil)
	end)
end

-- Screenshots: the settings page, then the test bar in each style, then done(shots). Each shot is
-- { style, note, at }; scripts/selftest.sh lists the newest screenshot files.
SelfTest.SHOT_WAIT = 0.8 -- seconds between showing the bar and the screenshot

function SelfTest.Shots(done)
	local db, shots, i = WellFedCountdownDB, {}, 0
	local before = db.style
	local function Shot(style, note)
		Screenshot()
		shots[#shots + 1] = { style = style, note = note, at = time() }
	end
	local function Next()
		i = i + 1
		local style = ns.Bar.ORDER[i]
		if not style then
			db.style = before
			return done(shots)
		end
		db.style = style
		ns.TestBar()
		C_Timer.After(SelfTest.SHOT_WAIT, function()
			Shot(style)
			C_Timer.After(0.5, Next)
		end)
	end
	-- First, while nothing else is on the bar: the settings page and its preview.
	ns.Options.Open()
	C_Timer.After(SelfTest.SHOT_WAIT, function()
		local eating, frame = ns.Status().eating, WellFedCountdownFrame
		Shot("settings page", "preview " .. tostring(eating ~= nil and eating.loop == true)
			.. ", bar visible " .. tostring(frame:IsVisible()) .. ", strata " .. frame:GetFrameStrata()
			.. " over " .. SettingsPanel:GetFrameStrata())
		C_Timer.After(0.5, function()
			HideUIPanel(SettingsPanel)
			Next()
		end)
	end)
end

-- README pictures: first the game without its UI, as the background; then per style the bar stopped
-- mid-countdown, over black and then over white, so scripts/screens.sh can cut it out with real
-- transparency. A bar shot's note is "rect x,y,w,h": the bar and its texts in screen pixels, from
-- the top left.
SelfTest.CUTOUT_AT = 1.7 -- seconds into the test countdown
SelfTest.CUTOUT_PAD = { left = 50, right = 50, top = 20, bottom = 26 } -- UI units around the bar

function SelfTest.Cutouts(done)
	local db, shots, frame = WellFedCountdownDB, {}, WellFedCountdownFrame
	local style, format, quality = db.style, GetCVar("screenshotFormat"), GetCVar("screenshotQuality")
	SetCVar("screenshotFormat", "png")
	SetCVar("screenshotQuality", "10")
	local backdrop = CreateFrame("Frame", nil, UIParent)
	backdrop:SetFrameStrata("BACKGROUND")
	backdrop:SetAllPoints(UIParent)
	backdrop:Hide()
	local colour = backdrop:CreateTexture(nil, "BACKGROUND")
	colour:SetAllPoints()

	local function Rect()
		local _, height = GetPhysicalScreenSize()
		local scale = frame:GetEffectiveScale() * height / (UIParent:GetHeight() * UIParent:GetEffectiveScale())
		local pad = SelfTest.CUTOUT_PAD
		local left, top = frame:GetLeft() - pad.left, frame:GetTop() + pad.top
		local w, h = frame:GetWidth() + pad.left + pad.right, frame:GetHeight() + pad.top + pad.bottom
		return string.format("rect %d,%d,%d,%d", left * scale, height - top * scale, w * scale, h * scale)
	end
	local function Shot(name, note)
		Screenshot()
		shots[#shots + 1] = { style = name, note = note, at = time() }
	end

	local steps = {}
	local function Then(wait, step) steps[#steps + 1] = { wait = wait, run = step } end
	local hidden = not InCombatLockdown()
	Then(0, function() if hidden then UIParent:Hide() end end)
	Then(SelfTest.SHOT_WAIT, function() Shot("background") end)
	Then(0.5, function() if hidden then UIParent:Show() end end)
	local update
	for _, name in ipairs(ns.Bar.ORDER) do
		Then(0.5, function()
			db.style = name
			ns.TestBar()
		end)
		Then(SelfTest.CUTOUT_AT, function()
			update = frame:GetScript("OnUpdate")
			frame:SetScript("OnUpdate", nil)
			colour:SetColorTexture(0, 0, 0, 1)
			backdrop:Show()
		end)
		Then(SelfTest.SHOT_WAIT, function() Shot(name .. " black", Rect()) end)
		Then(0.5, function() colour:SetColorTexture(1, 1, 1, 1) end)
		Then(SelfTest.SHOT_WAIT, function() Shot(name .. " white", Rect()) end)
		Then(0.5, function()
			backdrop:Hide()
			frame:SetScript("OnUpdate", update)
		end)
	end
	local i = 0
	local function Next()
		i = i + 1
		local step = steps[i]
		if step then return C_Timer.After(step.wait, function()
			step.run()
			Next()
		end) end
		db.style = style
		SetCVar("screenshotFormat", format)
		SetCVar("screenshotQuality", quality)
		done(shots)
	end
	Next()
end

-- Checks -------------------------------------------------------------------------------------------

SelfTest.Add("client", function(t)
	local version, build, _, interface = GetBuildInfo()
	local toc = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Interface")
	t.data = { version = version, build = build, interface = interface, toc = toc, locale = GetLocale() }
	if toc then t:Expect(tonumber(toc) == interface, "TOC Interface " .. toc .. " but the client is " .. tostring(interface)) end
end)

SelfTest.API = {
	"C_UnitAuras.GetAuraDataByIndex", "C_Spell.GetSpellName", "C_Spell.GetSpellDescription",
	"C_Spell.RequestLoadSpellData", "C_Item.GetItemSpell", "C_Item.RequestLoadItemDataByID", "C_Timer.After",
	"GetTime", "IsShiftKeyDown", "ReloadUI", "Settings.RegisterVerticalLayoutCategory",
	"Settings.RegisterAddOnSetting", "Settings.CreateDropdown", "Settings.CreateControlTextContainer",
	"Settings.RegisterAddOnCategory", "Settings.OpenToCategory", "CreateSettingsButtonInitializer", "Screenshot",
}

SelfTest.Add("api", function(t)
	for _, path in ipairs(SelfTest.API) do
		local value = _G
		for part in path:gmatch("[^.]+") do value = type(value) == "table" and value[part] or nil end
		t:Expect(value ~= nil, "missing " .. path)
	end
end)

-- The client's name for Well Fed, and that it finds the time in real buff-food texts.
SelfTest.Add("foods", function(t)
	local wellFed = ns.WellFedName()
	t.data = { wellFed = wellFed, foods = {} }
	t:Expect(wellFed ~= nil, "no name for spell " .. ns.WELL_FED_SPELL)
	for _, id in ipairs(SelfTest.FOODS) do
		local _, spellID = C_Item.GetItemSpell(id)
		local text = spellID and C_Spell.GetSpellDescription(spellID)
		local seconds = ns.Countdown.Seconds(text, wellFed)
		t.data.foods[#t.data.foods + 1] = { itemID = id, spellID = spellID, text = text, seconds = seconds }
		if text and text ~= "" then
			t:Expect(seconds ~= nil, id .. ": no Well Fed time found in \"" .. text .. "\"")
		end
	end
end)

-- The player's buffs right now, and what the addon is doing (eat buff food during the run to see it).
SelfTest.Add("buffs", function(t)
	t.data = { buffs = ns.PlayerBuffs(), status = ns.Status() }
end)

-- Past eating sessions: seconds is what the bar counted, wellFedAfter what the client took.
SelfTest.Add("eats", function(t)
	t.data = saved.eats
	for _, eat in ipairs(saved.eats or {}) do
		if eat.wellFedAfter and eat.seconds then
			t:Expect(math.abs(eat.wellFedAfter - eat.seconds) < 1,
				tostring(eat.name) .. ": Well Fed after " .. eat.wellFedAfter .. " s, the bar counted " .. eat.seconds)
		end
	end
end)

SelfTest.Add("bar", function(t)
	local frame = WellFedCountdownFrame
	t:Expect(frame ~= nil, "no bar frame")
	if not frame then return end
	local left, top = frame:GetLeft(), frame:GetTop()
	t.data = { left = left, top = top, width = frame:GetWidth(), height = frame:GetHeight() }
	if left and top then
		local inside = left >= 0 and top <= UIParent:GetHeight() and left + frame:GetWidth() <= UIParent:GetWidth()
			and top - frame:GetHeight() >= 0
		t:Expect(inside, "the bar is partly off screen")
	end
end)

-- The settings page, and what the preview needs from the settings window.
SelfTest.Add("settings", function(t)
	local panel = SettingsPanel
	t.data = {
		registered = ns.Options.category ~= nil, style = WellFedCountdownDB and WellFedCountdownDB.style,
		panel = panel ~= nil, getCurrentCategory = panel and panel.GetCurrentCategory ~= nil,
		selectCategory = panel and panel.SelectCategory ~= nil, hooksecurefunc = hooksecurefunc ~= nil,
		strata = panel and panel:GetFrameStrata(), level = panel and panel:GetFrameLevel(),
	}
	t:Expect(t.data.registered, "the settings page is not registered")
	t:Expect(t.data.panel, "no SettingsPanel: no preview")
	t:Expect(t.data.getCurrentCategory and t.data.selectCategory,
		"the settings window cannot say which page shows: the preview plays on every page")
end)

-- Every style applies to the bar without an error; its size in each.
SelfTest.Add("styles", function(t)
	local bar = ns.bar
	if not bar then return t:Expect(false, "no bar") end
	local before = bar.style
	for _, key in ipairs(ns.Bar.ORDER) do
		local ok, err = pcall(bar.ApplyStyle, bar, key)
		t.data[key] = { ok = ok, width = bar.frame:GetWidth(), height = bar.frame:GetHeight() }
		t:Expect(ok, key .. ": " .. tostring(err))
	end
	bar:ApplyStyle(before)
end)

-- How the client draws its own casting bar (what Blizzlike copies): the atlases it has, and the
-- frame, size and art of each texture of the player's casting bar.
SelfTest.Add("castbar", function(t)
	local atlases = {}
	for _, name in ipairs({ "ui-castingbar-frame", "ui-castingbar-background", "ui-castingbar-filling-standard",
		"ui-castingbar-filling-channel", "ui-castingbar-textbox", "ui-castingbar-pip",
		"ui-castingbar-full-glow-standard" }) do
		local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)
		atlases[name] = info and (info.width .. "x" .. info.height) or false
	end
	t.data.atlases = atlases
	local frame = PlayerCastingBarFrame or CastingBarFrame
	t.data.frame = frame and frame:GetName() or false
	if not frame then return end
	t.data.size = math.floor(frame:GetWidth() + 0.5) .. "x" .. math.floor(frame:GetHeight() + 0.5)
	t.data.fill = frame.GetStatusBarTexture and frame:GetStatusBarTexture()
		and (frame:GetStatusBarTexture():GetAtlas() or tostring(frame:GetStatusBarTexture():GetTexture())) or false
	local regions = {}
	for _, r in ipairs({ frame:GetRegions() }) do
		if r.GetAtlas then
			local point, rel, relPoint, x, y = r:GetPoint(1)
			regions[#regions + 1] = table.concat({ tostring(r:GetDebugName()), tostring(r:GetAtlas() or r:GetTexture()),
				math.floor(r:GetWidth() + 0.5) .. "x" .. math.floor(r:GetHeight() + 0.5),
				tostring(point) .. ">" .. tostring(relPoint) .. " " .. tostring(x) .. "," .. tostring(y),
				tostring(r:GetDrawLayer()), r:IsShown() and "shown" or "hidden" }, " | ")
		elseif r.GetFontObject then
			local point, _, relPoint, x, y = r:GetPoint(1)
			regions[#regions + 1] = table.concat({ "text " .. tostring(r:GetDebugName()),
				tostring(r:GetFontObject() and r:GetFontObject():GetName()),
				tostring(point) .. ">" .. tostring(relPoint) .. " " .. tostring(x) .. "," .. tostring(y) }, " | ")
		end
	end
	t.data.regions = regions
end)

SelfTest.Add("errors", function(t)
	t.data = { count = #errors }
	for _, e in ipairs(errors) do t:Expect(false, e.message) end
end)

-- The newest buff food casts (see OnFoodCast), also from before the reload that started this run.
SelfTest.Add("casts", function(t)
	t.data = saved.casts or {}
end)
