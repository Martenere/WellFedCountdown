-- WoW wiring: events, the eating countdown and /wfc.
-- dev/SelfTest.lua (ns.SelfTest) is not in the release zip: everything here works without it.
local _, ns = ...

local Countdown = ns.Countdown

ns.TITLE = "WellFedCountdown"
ns.WELL_FED_SPELL = 19705 -- a Well Fed buff: its name is the client's word for Well Fed
ns.TEST_ICON = "Interface\\Icons\\INV_Misc_Fork&Knife"
ns.TEST_SECONDS = 5 -- the countdown of /wfc test and the settings preview

local function Report(err)
	print("|cffff5555" .. ns.TITLE .. " error:|r " .. tostring(err))
	if ns.SelfTest then ns.SelfTest.LogError(err) end
end

-- An error prints one line instead of breaking the addon; onError (optional) runs after it.
local function Guarded(fn, onError)
	return function(...)
		local ok, err = pcall(fn, ...)
		if not ok then
			Report(err)
			if onError then onError() end
		end
	end
end

local wellFedName
function ns.WellFedName()
	if not wellFedName then
		if C_Spell and C_Spell.GetSpellName then
			wellFedName = C_Spell.GetSpellName(ns.WELL_FED_SPELL)
		elseif GetSpellInfo then
			wellFedName = (GetSpellInfo(ns.WELL_FED_SPELL))
		end
	end
	return wellFedName
end

local events = CreateFrame("Frame")
local function Register(event, unit)
	if unit and events.RegisterUnitEvent then
		events:RegisterUnitEvent(event, unit)
	else
		events:RegisterEvent(event)
	end
end

-- Buffs --------------------------------------------------------------------------------------------

-- One buff as a plain table. Errors on the client's secret values (combat): the caller skips it.
local function ReadBuff(aura)
	return {
		name = aura.name, icon = aura.icon, spellID = aura.spellId, id = aura.auraInstanceID,
		start = aura.duration > 0 and aura.expirationTime - aura.duration or nil,
	}
end

-- The player's buffs: { name, icon, spellID, id, start }.
function ns.PlayerBuffs()
	local buffs = {}
	for i = 1, 40 do
		local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
		if not aura then break end
		local ok, buff = pcall(ReadBuff, aura)
		if ok then buffs[#buffs + 1] = buff end
	end
	return buffs
end

local watching = false
local function WatchBuffs(on)
	if on == watching then return end
	watching = on
	if on then Register("UNIT_AURA", "player") else events:UnregisterEvent("UNIT_AURA") end
end

-- Countdown ----------------------------------------------------------------------------------------

local bar
local pending -- { at, seconds, spellID }: a buff food cast whose eating buff is not found yet
local eating -- { start, seconds, icon, id, name, test }: the countdown on the bar

local previewing = false -- the settings page is open: the bar plays a preview when not in use

local function Begin(countdown)
	eating = countdown
	bar:Begin(countdown.icon)
end

local function BeginPreview()
	Begin({ start = GetTime(), seconds = ns.TEST_SECONDS, icon = ns.TEST_ICON, test = true, loop = true })
end

local function Stop(reason)
	if not eating then return end
	if ns.SelfTest and not eating.test then ns.SelfTest.OnEatEnd(reason, GetTime()) end
	local wasPreview = eating.loop
	eating = nil
	bar:Hide()
	if not pending then WatchBuffs(false) end
	if previewing and not wasPreview then BeginPreview() end -- a meal ended on the open settings page
end

local function Tick()
	local now = GetTime()
	local phase, remaining, fraction = Countdown.State(eating.start, eating.seconds, now)
	if not phase then
		if not eating.loop then return Stop("done") end
		eating.start = now -- the settings preview plays again
		phase, remaining, fraction = Countdown.State(eating.start, eating.seconds, now)
	end
	bar:Update(phase, remaining, fraction, wellFedName)
end

-- Look for the eating buff of the pending cast.
local function Match()
	local cast = pending
	local buff = Countdown.Find(ns.PlayerBuffs(), cast)
	if not buff then return end
	pending = nil
	Begin({ start = buff.start, seconds = cast.seconds, icon = buff.icon, id = buff.id, name = buff.name })
	if ns.SelfTest then ns.SelfTest.OnEatStart(cast, eating) end
end

-- The player's last casts, in a small ring (no table per cast).
local RECENT = 4
local recentSpell, recentAt, recentNext = {}, {}, 1

local function OnFoodCast(at, seconds, spellID)
	local cast = { at = at, seconds = seconds, spellID = spellID, spells = { [spellID] = true } }
	for i = 1, RECENT do
		if recentAt[i] and math.abs(recentAt[i] - at) <= Countdown.MATCH then cast.spells[recentSpell[i]] = true end
	end
	pending = cast
	if ns.SelfTest then ns.SelfTest.OnFoodCast(cast) end
	WatchBuffs(true)
	Match()
	-- No eating buff began with the cast: stop listening.
	C_Timer.After(Countdown.MATCH, function()
		if pending ~= cast then return end
		pending = nil
		if not eating or eating.test then WatchBuffs(false) end -- the preview and /wfc test need no buffs
	end)
end

-- Whether the eating buff is gone, from a UNIT_AURA update (removed instance IDs), else by a look.
local function EatingBuffGone(info)
	if info and not info.isFullUpdate and eating.id then
		for _, id in ipairs(info.removedAuraInstanceIDs or {}) do
			if id == eating.id then return true end
		end
		return false
	end
	for _, buff in ipairs(ns.PlayerBuffs()) do
		if buff.start == eating.start and buff.name == eating.name then return false end
	end
	return true
end

-- Food spells ---------------------------------------------------------------------------------------

local foodSeconds = {} -- spellID -> seconds until Well Fed, or false: not buff food
local loading = {} -- spellID -> time of the cast that waits for the spell's text
local loadingCount = 0

local function SpellText(spellID)
	local text = C_Spell.GetSpellDescription(spellID)
	if text ~= nil and text ~= "" then return text end
end

-- Seconds for a spell from its loaded text (nil: it has none), false when it is not buff food. Kept
-- only once the name of Well Fed is known: nil (decide again on the next cast) before.
local function Decide(spellID, text)
	local wellFed = ns.WellFedName()
	if not wellFed then return nil end
	foodSeconds[spellID] = text and Countdown.Seconds(text, wellFed) or false
	return foodSeconds[spellID]
end

-- Seconds for a spell, false when it is not buff food, nil while its text loads.
local function FoodSeconds(spellID, at)
	local known = foodSeconds[spellID]
	if known ~= nil then return known end
	local text = SpellText(spellID)
	if text then return Decide(spellID, text) end
	if not loading[spellID] then
		loading[spellID] = at
		loadingCount = loadingCount + 1
		if loadingCount == 1 then events:RegisterEvent("SPELL_DATA_LOAD_RESULT") end
		C_Spell.RequestLoadSpellData(spellID)
	end
end

-- The settings page's preview: a countdown in a loop, over the settings window.
local function Preview(on)
	previewing = on
	if on then
		ns.WellFedName()
		if not eating then BeginPreview() end
		bar:RaiseAbove(SettingsPanel)
	else
		if eating and eating.loop then Stop("preview") end
		bar:RaiseAbove(nil)
	end
end

-- Events -------------------------------------------------------------------------------------------

local handlers = {}

function handlers.PLAYER_LOGIN()
	events:UnregisterEvent("PLAYER_LOGIN")
	WellFedCountdownDB = ns.Options.Init(WellFedCountdownDB)
	bar = ns.Bar.New(WellFedCountdownDB, Guarded(Tick, function() Stop("error") end))
	ns.bar = bar
	ns.Options.Register(WellFedCountdownDB, Guarded(Preview), Guarded(function() bar:ResetPosition() end))
	if ns.SelfTest then
		WellFedCountdownSelfTest = ns.SelfTest.Init(WellFedCountdownSelfTest)
		Register("PLAYER_ENTERING_WORLD")
	end
	Register("PLAYER_REGEN_DISABLED")
	Register("PLAYER_REGEN_ENABLED")
	if not InCombatLockdown() then Register("UNIT_SPELLCAST_SUCCEEDED", "player") end
end

-- No food can be eaten in combat: no casts are heard there. A meal already running goes on (it
-- follows the buffs, not the casts).
function handlers.PLAYER_REGEN_DISABLED()
	events:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
end

function handlers.PLAYER_REGEN_ENABLED()
	Register("UNIT_SPELLCAST_SUCCEEDED", "player")
end

function handlers.PLAYER_ENTERING_WORLD()
	ns.SelfTest.OnEnteringWorld()
end

function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
	if unit ~= "player" or (issecretvalue and issecretvalue(spellID)) then return end
	local at = GetTime()
	recentSpell[recentNext], recentAt[recentNext] = spellID, at
	recentNext = recentNext % RECENT + 1
	if pending and at - pending.at <= Countdown.MATCH and not pending.spells[spellID] then
		pending.spells[spellID] = true -- the plain eating spell, cast after the food's
		Match()
	end
	local seconds = FoodSeconds(spellID, at)
	if seconds then OnFoodCast(at, seconds, spellID) end
end

function handlers.UNIT_AURA(unit, info)
	if unit ~= "player" then return end
	if pending then Match() end
	if eating and not eating.test then
		local ok, gone = pcall(EatingBuffGone, info)
		if not ok or gone then return Stop("stopped") end
		if ns.SelfTest then ns.SelfTest.OnBuffs(info) end
	end
end

-- A requested spell text. Decided on the next frame, not here: this event can fire from inside the
-- request, while the cast handler is still running.
function handlers.SPELL_DATA_LOAD_RESULT(spellID, success)
	local at = loading[spellID]
	if not at then return end
	loading[spellID] = nil
	loadingCount = loadingCount - 1
	if loadingCount == 0 then events:UnregisterEvent("SPELL_DATA_LOAD_RESULT") end
	C_Timer.After(0, Guarded(function()
		local seconds = success and Decide(spellID, SpellText(spellID))
		if seconds then OnFoodCast(at, seconds, spellID) end
	end))
end

for event, handler in pairs(handlers) do handlers[event] = Guarded(handler) end
events:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
events:RegisterEvent("PLAYER_LOGIN")

-- What the addon is doing now.
function ns.Status()
	return { pending = pending, eating = eating, watching = watching }
end

-- /wfc test: the bar for one countdown, to see it and place it.
function ns.TestBar()
	ns.WellFedName()
	Begin({ start = GetTime(), seconds = ns.TEST_SECONDS, icon = ns.TEST_ICON, test = true })
end

SLASH_WELLFEDCOUNTDOWN1 = "/wfc"
SlashCmdList.WELLFEDCOUNTDOWN = Guarded(function(msg)
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	if msg == "test" and bar then
		ns.TestBar()
	elseif msg == "reset" and bar then
		bar:ResetPosition()
	elseif ns.SelfTest and (msg == "selftest" or msg == "selftest shots" or msg == "selftest cutouts") then
		ns.SelfTest.Request(msg:match("^selftest (%a+)$")) -- for development: see scripts/selftest.sh
	elseif msg == "" and ns.Options.category then
		ns.Options.Open()
	else
		print(ns.TITLE .. ": counts down to Well Fed while you eat buff food. /wfc opens the settings (style,"
			.. " position). Shift-drag the bar to move it. /wfc test shows the bar, /wfc reset puts it back in place.")
	end
end)
