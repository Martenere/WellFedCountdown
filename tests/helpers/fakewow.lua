-- A small fake of the WoW client for specs: frames, time, the player's buffs and spell data.
--
-- FakeWoW.Install()            set the globals (call in before_each, Uninstall in after_each)
-- FakeWoW.LoadAddon()          load the TOC files like the client, then log in
-- FakeWoW.Eat(spellID, order)  eat: the plain eating spell and the food's spell are cast, and the
--                              plain eating buff appears (order: see Eat)
-- FakeWoW.StopEating()         the eating buff goes (the player stood up)
-- FakeWoW.Cast(spellID)        any spell is cast
-- FakeWoW.AddBuff(spellID) / RemoveBuff(spellID) / FullUpdate()   UNIT_AURA for the player
-- FakeWoW.Fire(event, ...)     any event (UNIT_AURA for another unit, ...)
-- FakeWoW.auraReads, textReads  how often the addon read buffs and spell texts
-- FakeWoW.Running()            frames whose OnUpdate runs now
-- FakeWoW.Advance(seconds)     time passes; OnUpdate runs
-- FakeWoW.Slash(text)          type a slash command
-- FakeWoW.Drag(frame, dx, dy, shift)
local FakeWoW = {}

FakeWoW.ROOT = "WellFedBar/"
FakeWoW.NAME = "WellFedBar"

-- As the Forever client has them (self-test report): every food gives the same plain eating buff;
-- only the food's own spell says it makes you Well Fed.
FakeWoW.WELL_FED = 19705
FakeWoW.EATING = 433 -- the eating buff, for every food
FakeWoW.BUFF_FOOD = 1248378 -- Spiced Wolf Meat's spell
FakeWoW.PLAIN_FOOD = 1000001 -- bread's spell (made-up ID)
FakeWoW.NO_TEXT = 1229741 -- a spell with no text (Camp Benefits)
FakeWoW.WORLD_BUFF = 460939 -- Might of Stormwind: a buff that can begin at any moment

FakeWoW.SPELLS = {
	[FakeWoW.NO_TEXT] = { name = "Camp Benefits", icon = 7808144, duration = 3600, description = "" },
	[FakeWoW.WORLD_BUFF] = { name = "Might of Stormwind", icon = 135763, duration = 3600,
		description = "Increases hitpoints by 300. 15% haste to all spells and attacks. 10 mana regen every 5 seconds." },
	[FakeWoW.WELL_FED] = { name = "Well Fed", icon = 133943, duration = 900,
		description = "A nutritious meal has made you Well Fed, increasing your Stamina." },
	[FakeWoW.EATING] = { name = "Food", icon = 134062, duration = 18,
		description = "Restores 72 health over 18 sec.  Must remain seated while eating." },
	[FakeWoW.BUFF_FOOD] = { name = "Food",
		description = "Restores 72 health over 18 sec.  Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 1 Agility for 15 min. Additionally, experience gained from kills is increased by 5%." },
	[FakeWoW.PLAIN_FOOD] = { name = "Food", description = "Restores 72 health over 18 sec.  Must remain seated while eating." },
}

-- Frames -------------------------------------------------------------------------------------------

local Frame = {}
local FrameMeta = {
	-- Widget methods (capitalised) the specs do not care about do nothing; fields are nil until set.
	__index = function(_, key)
		if Frame[key] then return Frame[key] end
		if type(key) == "string" and key:match("^%u") then return function() end end
	end,
}

local function NewFrame(name)
	local frame = setmetatable({ name = name, shown = true, scripts = {}, events = {}, points = {} }, FrameMeta)
	table.insert(FakeWoW.frames, frame)
	if name then _G[name] = frame end
	return frame
end

function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false end
function Frame:IsShown() return self.shown end
function Frame:SetScript(event, fn) self.scripts[event] = fn end
function Frame:GetScript(event) return self.scripts[event] end
function Frame:RegisterEvent(event) self.events[event] = true end
function Frame:RegisterUnitEvent(event, unit) self.events[event] = unit end
function Frame:UnregisterEvent(event) self.events[event] = nil end
function Frame:SetPoint(point, relativeTo, relativePoint, x, y)
	self.points = { { point, relativeTo, relativePoint, x or 0, y or 0 } }
end
function Frame:ClearAllPoints() self.points = {} end
function Frame:GetPoint() return unpack(self.points[1]) end
function Frame:SetValue(v) self.value = v end
function Frame:GetValue() return self.value end
function Frame:SetText(text) self.text = text end
function Frame:GetText() return self.text end
function Frame:SetTexture(texture) self.texture = texture end
function Frame:GetTexture() return self.texture end
function Frame:SetStatusBarColor(r, g, b) self.color = { r, g, b } end
function Frame:GetStatusBarColor() return unpack(self.color) end
function Frame:CreateTexture() return NewFrame() end
function Frame:CreateFontString() return NewFrame() end
function Frame:StartMoving() self.moving = true end
function Frame:StopMovingOrSizing() self.moving = false end
function Frame:GetLeft() return 100 end
function Frame:GetTop() return 300 end
function Frame:GetWidth() return self.width or 180 end
function Frame:GetHeight() return self.height or 18 end

-- Install ------------------------------------------------------------------------------------------

local GLOBALS = { "CreateFrame", "UIParent", "GetTime", "C_UnitAuras", "C_Spell", "C_Item", "C_Timer", "C_AddOns",
	"IsShiftKeyDown", "SlashCmdList", "print", "ReloadUI", "GetBuildInfo", "GetLocale", "StaticPopupDialogs",
	"StaticPopup_Show", "date", "WellFedBarDB", "WellFedBarSelfTest", "WellFedBarFrame", "SLASH_WELLFEDBAR1" }

function FakeWoW.Install()
	FakeWoW.saved = {}
	for _, name in ipairs(GLOBALS) do FakeWoW.saved[name] = _G[name] end
	FakeWoW.frames, FakeWoW.buffs, FakeWoW.printed, FakeWoW.timers = {}, {}, {}, {}
	FakeWoW.now, FakeWoW.shift, FakeWoW.reloads = 1000, false, 0
	FakeWoW.overflow, FakeWoW.lastAuraID = nil, 0
	FakeWoW.auraReads, FakeWoW.textReads = 0, 0 -- how often the addon read buffs and spell texts

	CreateFrame = function(_, name) return NewFrame(name) end
	UIParent = NewFrame("UIParent")
	UIParent.width, UIParent.height = 1920, 1080
	GetTime = function() return FakeWoW.now end
	IsShiftKeyDown = function() return FakeWoW.shift end
	SlashCmdList = {}
	print = function(...) table.insert(FakeWoW.printed, table.concat({ ... }, " ")) end
	ReloadUI = function() FakeWoW.reloads = FakeWoW.reloads + 1 end
	GetBuildInfo = function() return "1.15.0", "1", "date", 16001 end
	GetLocale = function() return "enUS" end
	StaticPopupDialogs = {}
	StaticPopup_Show = function() end
	date = os.date

	C_UnitAuras = {
		GetAuraDataByIndex = function(unit, index)
			assert(unit == "player")
			FakeWoW.auraReads = FakeWoW.auraReads + 1
			return FakeWoW.buffs[index]
		end,
	}
	C_Spell = {
		GetSpellName = function(id) return FakeWoW.SPELLS[id] and FakeWoW.SPELLS[id].name end,
		GetSpellDescription = function(id)
			FakeWoW.textReads = FakeWoW.textReads + 1
			return FakeWoW.SPELLS[id] and FakeWoW.SPELLS[id].description or ""
		end,
		-- Like the client: data that is already there is reported at once, inside the call.
		RequestLoadSpellData = function(id) FakeWoW.Fire("SPELL_DATA_LOAD_RESULT", id, true) end,
	}
	C_Item = {
		GetItemSpell = function() return "Food", FakeWoW.BUFF_FOOD end,
		RequestLoadItemDataByID = function() end,
	}
	C_Timer = { After = function(seconds, fn) table.insert(FakeWoW.timers, { at = FakeWoW.now + seconds, fn = fn }) end }
	C_AddOns = { GetAddOnMetadata = function() return "16001" end }
end

function FakeWoW.Uninstall()
	for _, name in ipairs(GLOBALS) do _G[name] = FakeWoW.saved[name] end
end

-- Events and time ----------------------------------------------------------------------------------

-- Events that fire inside each other without end overflow the real client's C stack and crash it.
-- The fake stops at MAX_NESTING and sets FakeWoW.overflow, so a spec can fail on it.
FakeWoW.MAX_NESTING = 10
local nesting = 0

function FakeWoW.Fire(event, ...)
	if nesting >= FakeWoW.MAX_NESTING then
		FakeWoW.overflow = event
		return
	end
	nesting = nesting + 1
	local ok, err = pcall(function(...)
		for _, frame in ipairs(FakeWoW.frames) do
			-- A unit event registered for one unit (RegisterUnitEvent) reaches only that unit's events.
			local registered = frame.events[event]
			if registered and (registered == true or registered == ...) and frame.scripts.OnEvent then
				frame.scripts.OnEvent(frame, event, ...)
			end
		end
	end, ...)
	nesting = nesting - 1
	if not ok then error(err, 0) end
end

-- Frames whose OnUpdate runs now (shown, with an OnUpdate script): what costs CPU every frame.
function FakeWoW.Running()
	local running = {}
	for _, frame in ipairs(FakeWoW.frames) do
		if frame.shown and frame.scripts.OnUpdate then running[#running + 1] = frame end
	end
	return running
end

function FakeWoW.Advance(seconds)
	FakeWoW.now = FakeWoW.now + seconds
	for i = #FakeWoW.timers, 1, -1 do
		local timer = FakeWoW.timers[i]
		if timer.at <= FakeWoW.now then
			table.remove(FakeWoW.timers, i)
			timer.fn()
		end
	end
	for _, frame in ipairs(FakeWoW.frames) do
		if frame.shown and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, seconds) end
	end
end

-- Load the addon's TOC files in order, each with (addonName, ns), then log in. Saved variables set
-- before the call (WellFedBarDB) are what the last session kept.
function FakeWoW.LoadAddon()
	local ns = {}
	for line in io.lines(FakeWoW.ROOT .. FakeWoW.NAME .. ".toc") do
		line = line:gsub("%s+$", "")
		if line ~= "" and not line:match("^#") then
			assert(loadfile(FakeWoW.ROOT .. line:gsub("\\", "/")))(FakeWoW.NAME, ns)
		end
	end
	FakeWoW.Fire("PLAYER_LOGIN")
	FakeWoW.Fire("PLAYER_ENTERING_WORLD")
	FakeWoW.Advance(0)
	return ns
end

-- Buffs --------------------------------------------------------------------------------------------

-- A UNIT_AURA for the player with the client's update info: the buffs added and the instance IDs
-- removed. FakeWoW.FullUpdate() sends one without the details, as the client sometimes does.
function FakeWoW.AddBuff(spellID)
	local spell = FakeWoW.SPELLS[spellID]
	local removed = FakeWoW.RemoveBuff(spellID, true)
	FakeWoW.lastAuraID = FakeWoW.lastAuraID + 1
	local aura = { name = spell.name, icon = spell.icon, spellId = spellID, auraInstanceID = FakeWoW.lastAuraID,
		duration = spell.duration, expirationTime = FakeWoW.now + spell.duration }
	table.insert(FakeWoW.buffs, aura)
	FakeWoW.Fire("UNIT_AURA", "player", { addedAuras = { aura }, removedAuraInstanceIDs = removed })
end

function FakeWoW.RemoveBuff(spellID, quiet)
	local removed = {}
	for i = #FakeWoW.buffs, 1, -1 do
		if FakeWoW.buffs[i].spellId == spellID then
			removed[#removed + 1] = FakeWoW.buffs[i].auraInstanceID
			table.remove(FakeWoW.buffs, i)
		end
	end
	if not quiet then FakeWoW.Fire("UNIT_AURA", "player", { removedAuraInstanceIDs = removed }) end
	return removed
end

function FakeWoW.FullUpdate()
	FakeWoW.Fire("UNIT_AURA", "player", { isFullUpdate = true })
end

function FakeWoW.Cast(spellID)
	FakeWoW.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-guid", spellID)
end

-- Eating, as the client reports it (self-test): two casts at the same moment, the plain eating
-- spell first and then the food's own spell, and the eating buff. order changes that:
-- "foodFirst" swaps the two casts, "buffFirst" sends the buff's UNIT_AURA before the casts.
function FakeWoW.Eat(spellID, order)
	if order == "buffFirst" then FakeWoW.AddBuff(FakeWoW.EATING) end
	if order == "foodFirst" then
		FakeWoW.Cast(spellID)
		FakeWoW.Cast(FakeWoW.EATING)
	else
		FakeWoW.Cast(FakeWoW.EATING)
		FakeWoW.Cast(spellID)
	end
	if order ~= "buffFirst" then FakeWoW.AddBuff(FakeWoW.EATING) end
end

function FakeWoW.StopEating()
	FakeWoW.RemoveBuff(FakeWoW.EATING)
end

-- Input --------------------------------------------------------------------------------------------

function FakeWoW.Slash(text)
	SlashCmdList.WELLFEDBAR(text)
end

function FakeWoW.Drag(frame, dx, dy, shift)
	FakeWoW.shift = shift
	frame.scripts.OnDragStart(frame, "LeftButton")
	if frame.moving then
		local p = frame.points[1]
		frame:SetPoint(p[1], p[2], p[3], p[4] + dx, p[5] + dy)
	end
	frame.scripts.OnDragStop(frame)
	FakeWoW.shift = false
end

return FakeWoW
