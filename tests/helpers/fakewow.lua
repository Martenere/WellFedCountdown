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

FakeWoW.ROOT = "WellFedCountdown/"
FakeWoW.NAME = "WellFedCountdown"

-- As the Forever client has them (self-test report): every food gives the same plain eating buff;
-- only the food's own spell says it makes you Well Fed.
FakeWoW.WELL_FED = 19705
FakeWoW.EATING = 433 -- the eating buff, for every food
FakeWoW.BUFF_FOOD = 1248378 -- Spiced Wolf Meat's spell
FakeWoW.PLAIN_FOOD = 1000001 -- bread's spell (made-up ID)
FakeWoW.NO_TEXT = 1229741 -- a spell with no text (Camp Benefits)
FakeWoW.WORLD_BUFF = 460939 -- Might of Stormwind: a buff that can begin at any moment

-- The casting bar atlases the client has (self-test "castbar"), with made-up texture coordinates.
FakeWoW.ATLASES = {}
for _, name in ipairs({ "ui-castingbar-frame", "ui-castingbar-background", "ui-castingbar-filling-standard",
	"ui-castingbar-filling-channel", "ui-castingbar-textbox", "ui-castingbar-pip", "ui-castingbar-full-glow-standard" }) do
	FakeWoW.ATLASES[name] = { width = 208, height = 11, leftTexCoord = 0.1, rightTexCoord = 0.9, topTexCoord = 0.2,
		bottomTexCoord = 0.3 }
end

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

local function NewFrame(name, parent)
	local frame = setmetatable({ name = name, parent = parent, shown = true, scripts = {}, events = {}, points = {} },
		FrameMeta)
	table.insert(FakeWoW.frames, frame)
	if name then _G[name] = frame end
	return frame
end

-- Like the client: a frame is visible when it and all its parents are shown; only a visible frame
-- runs OnUpdate, and showing or hiding a parent fires OnShow or OnHide on its visible children.
function Frame:IsVisible()
	return self.shown and (self.parent == nil or self.parent:IsVisible())
end
local function RunHooks(frame, script)
	if frame.scripts[script] then frame.scripts[script](frame) end
	for _, fn in ipairs(frame.hooks and frame.hooks[script] or {}) do fn(frame) end
end
local function Descends(frame, ancestor)
	local parent = frame.parent
	while parent do
		if parent == ancestor then return true end
		parent = parent.parent
	end
end
local function Toggle(self, shown, script)
	if self.shown == shown then return end
	local before = {}
	for _, frame in ipairs(FakeWoW.frames) do
		if Descends(frame, self) then before[frame] = frame:IsVisible() end
	end
	self.shown = shown
	if self.parent == nil or self.parent:IsVisible() then RunHooks(self, script) end
	for frame, was in pairs(before) do
		if frame:IsVisible() ~= was then RunHooks(frame, script) end
	end
end
function Frame:Show() Toggle(self, true, "OnShow") end
function Frame:Hide() Toggle(self, false, "OnHide") end
function Frame:SetShown(shown) if shown then self:Show() else self:Hide() end end
function Frame:HookScript(script, fn)
	self.hooks = self.hooks or {}
	self.hooks[script] = self.hooks[script] or {}
	table.insert(self.hooks[script], fn)
end
function Frame:SetFrameStrata(strata) self.strata = strata end
function Frame:GetFrameStrata() return self.strata or "MEDIUM" end
function Frame:SetFrameLevel(level) self.level = level end
function Frame:GetFrameLevel() return self.level or 1 end
function Frame:SetSize(width, height) self.width, self.height = width, height end
-- Like the client: a status bar takes a texture file (a path or a file ID), not an atlas name, and
-- nothing can anchor to its fill texture.
function Frame:SetStatusBarTexture(texture)
	assert(type(texture) ~= "string" or texture:find("\\", 1, true), "not a texture file: " .. tostring(texture))
	self.barTexture = texture
end
function Frame:GetStatusBarTexture()
	self.fill = self.fill or NewFrame()
	self.fill.isStatusBarFill = true
	return self.fill
end
function Frame:CreateMaskTexture() return NewFrame() end
function Frame:IsShown() return self.shown end
function Frame:SetScript(event, fn) self.scripts[event] = fn end
function Frame:GetScript(event) return self.scripts[event] end
function Frame:RegisterEvent(event) self.events[event] = true end
function Frame:RegisterUnitEvent(event, unit) self.events[event] = unit end
function Frame:UnregisterEvent(event) self.events[event] = nil end
function Frame:SetPoint(point, relativeTo, relativePoint, x, y)
	assert(not (type(relativeTo) == "table" and relativeTo.isStatusBarFill), "anchored to a status bar's fill")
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

local GLOBALS = { "CreateFrame", "UIParent", "GetTime", "C_UnitAuras", "C_Spell", "C_Item", "C_Timer", "C_AddOns", "C_Texture",
	"IsShiftKeyDown", "SlashCmdList", "print", "ReloadUI", "GetBuildInfo", "GetLocale", "StaticPopupDialogs",
	"StaticPopup_Show", "date", "time", "Screenshot", "HideUIPanel", "InCombatLockdown", "Settings", "SettingsPanel", "hooksecurefunc", "CreateSettingsButtonInitializer",
	"CreateSettingsListSectionHeaderInitializer", "WellFedCountdownDB", "WellFedCountdownSelfTest", "WellFedCountdownFrame", "SLASH_WELLFEDCOUNTDOWN1" }

function FakeWoW.Install()
	FakeWoW.saved = {}
	for _, name in ipairs(GLOBALS) do FakeWoW.saved[name] = _G[name] end
	FakeWoW.frames, FakeWoW.buffs, FakeWoW.printed, FakeWoW.timers = {}, {}, {}, {}
	FakeWoW.now, FakeWoW.shift, FakeWoW.reloads = 1000, false, 0
	FakeWoW.overflow, FakeWoW.lastAuraID = nil, 0
	FakeWoW.auraReads, FakeWoW.textReads = 0, 0 -- how often the addon read buffs and spell texts
	FakeWoW.notLoaded = {} -- spell IDs the client has no data for yet: no name, no text, loading fails
	FakeWoW.inCombat = false
	InCombatLockdown = function() return FakeWoW.inCombat end

	CreateFrame = function(_, name, parent) return NewFrame(name, parent) end
	CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a, SetRGBA = function() end } end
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
	date, time = os.date, os.time
	FakeWoW.screenshots = {} -- the style of the bar at each Screenshot()
	Screenshot = function() table.insert(FakeWoW.screenshots, WellFedCountdownDB and WellFedCountdownDB.style or "?") end
	HideUIPanel = function(frame) frame:Hide() end

	C_UnitAuras = {
		GetAuraDataByIndex = function(unit, index)
			assert(unit == "player")
			FakeWoW.auraReads = FakeWoW.auraReads + 1
			return FakeWoW.buffs[index]
		end,
	}
	C_Spell = {
		GetSpellName = function(id) return not FakeWoW.notLoaded[id] and FakeWoW.SPELLS[id] and FakeWoW.SPELLS[id].name or nil end,
		GetSpellDescription = function(id)
			FakeWoW.textReads = FakeWoW.textReads + 1
			if FakeWoW.notLoaded[id] then return nil end
			return FakeWoW.SPELLS[id] and FakeWoW.SPELLS[id].description or ""
		end,
		-- Like the client: data that is already there is reported at once, inside the call.
		RequestLoadSpellData = function(id) FakeWoW.Fire("SPELL_DATA_LOAD_RESULT", id, not FakeWoW.notLoaded[id]) end,
	}
	C_Item = {
		GetItemSpell = function() return "Food", FakeWoW.BUFF_FOOD end,
		RequestLoadItemDataByID = function() end,
	}
	C_Timer = { After = function(seconds, fn) table.insert(FakeWoW.timers, { at = FakeWoW.now + seconds, fn = fn }) end }
	C_AddOns = { GetAddOnMetadata = function() return "16001" end }
	C_Texture = { GetAtlasInfo = function(name) return FakeWoW.ATLASES[name] end }
	FakeWoW.InstallSettings()
end

-- Settings ------------------------------------------------------------------------------------------
-- Blizzard's Settings API as the addon uses it, and the settings window (SettingsPanel): it shows one
-- page (category) at a time. FakeWoW.pages: the registered pages, each with its rows.

FakeWoW.OTHER_PAGE = { name = "Interface", GetID = function() return 1 end, rows = {} }

function FakeWoW.InstallSettings()
	FakeWoW.pages = {}
	local nextID = 100
	Settings = {
		VarType = { Boolean = "Boolean", String = "String", Number = "Number" },
		RegisterVerticalLayoutCategory = function(name)
			nextID = nextID + 1
			local id = nextID
			local page = { name = name, rows = {}, GetID = function() return id end }
			return page, { AddInitializer = function(_, row) table.insert(page.rows, row) end }
		end,
		RegisterAddOnCategory = function(page) table.insert(FakeWoW.pages, page) end,
		-- A setting writes the saved table, as the client's does.
		RegisterAddOnSetting = function(_, variable, key, tbl, varType, label, default)
			return { variable = variable, key = key, label = label, default = default,
				SetValue = function(_, value) tbl[key] = value end, GetValue = function() return tbl[key] end }
		end,
		CreateControlTextContainer = function()
			local data = {}
			return { Add = function(_, value, label) table.insert(data, { value = value, label = label }) end,
				GetData = function() return data end }
		end,
		CreateDropdown = function(page, setting, options)
			local row = { kind = "dropdown", setting = setting, options = options }
			table.insert(page.rows, row)
			return row
		end,
		OpenToCategory = function(id)
			for _, page in ipairs(FakeWoW.pages) do
				if page:GetID() == id then FakeWoW.OpenSettings(page) end
			end
		end,
	}
	CreateSettingsButtonInitializer = function(label, text, onClick)
		return { kind = "button", label = label, text = text, onClick = onClick }
	end
	CreateSettingsListSectionHeaderInitializer = function(name) return { kind = "header", label = name } end
	hooksecurefunc = function(tbl, name, hook)
		local original = tbl[name]
		tbl[name] = function(...)
			local result = original(...)
			hook(...)
			return result
		end
	end

	SettingsPanel = NewFrame("SettingsPanel")
	SettingsPanel.shown = false
	SettingsPanel.strata, SettingsPanel.level = "HIGH", 500
	function SettingsPanel:SelectCategory(page) self.current = page end
	function SettingsPanel:GetCurrentCategory() return self.current end
end

-- Open the settings window at `page` (default: the addon's page), or go to `page` while it is open.
-- Like the client, the window picks the page without calling SettingsPanel:SelectCategory, so a
-- hook on that method sees nothing.
function FakeWoW.OpenSettings(page)
	SettingsPanel:Show()
	SettingsPanel.current = page or FakeWoW.pages[1]
end

function FakeWoW.CloseSettings()
	SettingsPanel:Hide()
end

-- A row of the addon's page, by its setting's key or its label.
function FakeWoW.SettingsRow(key)
	for _, row in ipairs(FakeWoW.pages[1].rows) do
		if (row.setting and row.setting.key == key) or row.label == key then return row end
	end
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
		if frame:IsVisible() and frame.scripts.OnUpdate then running[#running + 1] = frame end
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
		if frame:IsVisible() and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, seconds) end
	end
end

-- Load the addon's TOC files in order, each with (addonName, ns), then log in. Saved variables set
-- before the call (WellFedCountdownDB) are what the last session kept. release: load it as the
-- release zip has it, without the TOC's @debug@ blocks (the self-test).
function FakeWoW.LoadAddon(release)
	local ns, debug = {}, false
	for line in io.lines(FakeWoW.ROOT .. FakeWoW.NAME .. ".toc") do
		line = line:gsub("%s+$", "")
		if line == "#@debug@" then debug = true elseif line == "#@end-debug@" then debug = false end
		if line ~= "" and not line:match("^#") and not (release and debug) then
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
	SlashCmdList.WELLFEDCOUNTDOWN(text)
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

-- Combat starts or ends, as the client reports it. Food cannot be used in combat.
function FakeWoW.Combat(on)
	FakeWoW.inCombat = on
	FakeWoW.Fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

return FakeWoW
