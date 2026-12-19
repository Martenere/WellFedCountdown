-- Options > AddOns > WellFedBar: the style, and the bar's position. While this page is open, the
-- bar plays a preview countdown in a loop, over the settings window.
local _, ns = ...

local Options = {}
ns.Options = Options

Options.DEFAULTS = { style = "neutral" }

-- db: the saved table (nil on first run). Fills in defaults; a style that no longer exists goes
-- back to the default.
function Options.Init(db)
	db = db or {}
	if not ns.Bar.STYLES[db.style] then db.style = Options.DEFAULTS.style end
	return db
end

-- Whether this addon's page is the one showing. When the client cannot say which page shows, any
-- open settings window counts.
local function PageShown()
	local panel = SettingsPanel
	if not (panel and panel:IsShown() and Options.category) then return false end
	if not panel.GetCurrentCategory then return true end
	local current = panel:GetCurrentCategory()
	return current == Options.category
		or (current and current.GetID and current:GetID() == Options.category:GetID())
end

-- preview(on): start or stop the preview countdown.
function Options.Register(db, preview, resetPosition)
	if not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
	local category, layout = Settings.RegisterVerticalLayoutCategory(ns.TITLE)
	Options.category = category

	if CreateSettingsListSectionHeaderInitializer then
		layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Look",
			"The bar plays a preview while this page is open."))
	end
	local setting = Settings.RegisterAddOnSetting(category, "WellFedBar_Style", "style", db,
		Settings.VarType.String, "Style", Options.DEFAULTS.style)
	local function Styles()
		local container = Settings.CreateControlTextContainer()
		for _, key in ipairs(ns.Bar.ORDER) do
			local style = ns.Bar.STYLES[key]
			container:Add(key, style.label, style.tooltip)
		end
		return container:GetData()
	end
	Settings.CreateDropdown(category, setting, Styles,
		"Blizzlike: like the game's casting bar.\n\nNeutral: dark brown with Blizzard gold.\n\nHypermodern: a slim cyan line with a round icon.\n\nThe bar shows the style while this page is open.")
	if CreateSettingsButtonInitializer then
		layout:AddInitializer(CreateSettingsButtonInitializer("Position", "Reset position", resetPosition,
			"Puts the bar back below the middle of the screen. To move it, hold Shift and drag the bar.", false))
	end
	Settings.RegisterAddOnCategory(category)

	-- The preview follows the settings window: opened, closed, or another page picked.
	local panel = SettingsPanel
	if not panel then return end
	local previewing = false
	local function Update()
		local on = PageShown()
		if on == previewing then return end
		previewing = on
		preview(on)
	end
	panel:HookScript("OnShow", Update)
	panel:HookScript("OnHide", Update)
	if panel.SelectCategory and hooksecurefunc then hooksecurefunc(panel, "SelectCategory", Update) end
	Options.UpdatePreview = Update
end

-- Open this addon's page.
function Options.Open()
	if Options.category then Settings.OpenToCategory(Options.category:GetID()) end
end
