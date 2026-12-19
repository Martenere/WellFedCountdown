local FakeWoW = require("tests.helpers.fakewow")

describe("the settings page", function()
	local ns, bar

	before_each(function()
		FakeWoW.Install()
		ns = FakeWoW.LoadAddon()
		bar = WellFedCountdownFrame
	end)

	after_each(function()
		local overflow = FakeWoW.overflow
		FakeWoW.Uninstall()
		assert(not overflow, "events fire inside each other without end: " .. tostring(overflow))
	end)

	-- What the player sees of the bar's look.
	local function Look()
		return table.concat({ tostring(bar:GetWidth()), tostring(bar:GetHeight()), tostring(bar.barTexture),
			table.concat(bar.color or {}, ",") }, "|")
	end

	it("is registered in the game's AddOns settings, and /wfc opens it", function()
		assert.equals(ns.TITLE, FakeWoW.pages[1].name)
		FakeWoW.Slash("")
		assert.is_true(SettingsPanel:IsShown())
		assert.equals(FakeWoW.pages[1], SettingsPanel:GetCurrentCategory())
	end)

	it("offers every style, and the pick is saved", function()
		local row = FakeWoW.SettingsRow("style")
		local offered = {}
		for _, option in ipairs(row.options()) do offered[option.value] = true end
		for _, key in ipairs(ns.Bar.ORDER) do
			assert(offered[key], "style not offered: " .. key)
			row.setting:SetValue(key)
			assert.equals(key, WellFedCountdownDB.style)
		end
	end)

	it("plays the preview while the page is open, in a loop, and stops when it closes", function()
		FakeWoW.OpenSettings()
		FakeWoW.Advance(0.1)
		assert.is_true(bar:IsShown())
		FakeWoW.Advance(ns.TEST_SECONDS + ns.Countdown.LINGER + 1)
		assert.is_true(bar:IsShown())

		FakeWoW.CloseSettings()
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
		assert.equals(0, #FakeWoW.Running())
	end)

	-- Whether frame `a` draws over frame `b`: a higher strata, or the same strata and a higher level.
	-- A click on the settings window raises its level, so only a higher strata stays above it.
	local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
	local function Rank(frame)
		for i, strata in ipairs(STRATA) do
			if strata == frame:GetFrameStrata() then return i end
		end
	end

	it("draws the preview over the settings window even when it is clicked, and goes back after", function()
		local strata, level = bar:GetFrameStrata(), bar:GetFrameLevel()
		FakeWoW.OpenSettings()
		FakeWoW.Advance(0.1)
		SettingsPanel:SetFrameLevel(SettingsPanel:GetFrameLevel() + 500) -- a click raises the window
		assert.truthy(Rank(bar) > Rank(SettingsPanel))
		FakeWoW.CloseSettings()
		assert.equals(strata, bar:GetFrameStrata())
		assert.equals(level, bar:GetFrameLevel())
	end)

	-- Whether any frame of the addon gets the player's buff changes.
	local function ListensToBuffs()
		for _, frame in ipairs(FakeWoW.frames) do
			if frame.events.UNIT_AURA then return true end
		end
		return false
	end

	it("stops listening to buffs during the preview once a food cast brought no eating buff", function()
		FakeWoW.OpenSettings()
		FakeWoW.Cast(FakeWoW.BUFF_FOOD) -- interrupted before the eating buff
		FakeWoW.Advance(ns.Countdown.MATCH + 0.1)
		assert.is_true(bar:IsShown())
		assert.is_false(ListensToBuffs())
	end)

	it("plays no preview on another settings page", function()
		FakeWoW.OpenSettings(FakeWoW.OTHER_PAGE)
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
		FakeWoW.OpenSettings()
		FakeWoW.Advance(0.1)
		assert.is_true(bar:IsShown())
		FakeWoW.OpenSettings(FakeWoW.OTHER_PAGE)
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
	end)

	it("shows a new style on the preview at once, and each style looks different", function()
		local row = FakeWoW.SettingsRow("style")
		FakeWoW.OpenSettings()
		local looks = {}
		for _, key in ipairs(ns.Bar.ORDER) do
			row.setting:SetValue(key)
			FakeWoW.Advance(0.1)
			local look = Look()
			assert(not looks[look], key .. " looks like " .. tostring(looks[look]))
			looks[look] = key
		end
	end)

	it("plays the preview in each newly picked style without an error, the first time too", function()
		local row = FakeWoW.SettingsRow("style")
		FakeWoW.OpenSettings()
		FakeWoW.Advance(1)
		for _, key in ipairs(ns.Bar.ORDER) do
			row.setting:SetValue(key)
			FakeWoW.Advance(1)
		end
		assert.same({}, FakeWoW.printed)
		assert.is_true(bar:IsVisible())
	end)

	it("keeps a meal on the bar when the page closes", function()
		FakeWoW.OpenSettings()
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(1)
		FakeWoW.CloseSettings()
		FakeWoW.Advance(1)
		assert.is_true(bar:IsShown())
		FakeWoW.StopEating()
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
	end)

	-- The icon on the bar: the meal's eating buff, or the preview's.
	local function IconShown()
		for _, frame in ipairs(FakeWoW.frames) do
			if frame.texture == FakeWoW.SPELLS[FakeWoW.EATING].icon then return "meal" end
			if frame.texture == ns.TEST_ICON then return "preview" end
		end
	end

	it("keeps a meal on the bar when the page opens, and plays the preview after it", function()
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(1)
		FakeWoW.OpenSettings()
		FakeWoW.Advance(1)
		assert.equals("meal", IconShown())
		FakeWoW.StopEating()
		FakeWoW.Advance(0.1)
		assert.is_true(bar:IsShown())
		assert.equals("preview", IconShown())
	end)

	it("puts the bar back in place with Reset position", function()
		local home = { bar:GetPoint() }
		FakeWoW.Drag(bar, 40, 30, true)
		FakeWoW.SettingsRow("Position").onClick()
		assert.same(home, { bar:GetPoint() })
	end)

	it("/wfc selftest shots photographs the bar in each style and the settings page, then puts all back", function()
		WellFedCountdownDB.style = ns.Bar.ORDER[#ns.Bar.ORDER]
		FakeWoW.Slash("selftest shots")
		local saved = WellFedCountdownSelfTest
		FakeWoW.Uninstall()
		FakeWoW.Install()
		WellFedCountdownSelfTest, WellFedCountdownDB = saved, { style = ns.Bar.ORDER[#ns.Bar.ORDER] }
		FakeWoW.LoadAddon()
		for _ = 1, 40 do FakeWoW.Advance(0.5) end
		local last = ns.Bar.ORDER[#ns.Bar.ORDER]
		local expected = { last, unpack(ns.Bar.ORDER) } -- first the settings page, in the player's style
		assert.same(expected, FakeWoW.screenshots)
		assert.equals(#expected, #WellFedCountdownSelfTest.last.shots)
		assert.equals(last, WellFedCountdownDB.style)
		assert.is_false(SettingsPanel:IsShown())
	end)

	it("starts with the default style when the saved one no longer exists", function()
		FakeWoW.Uninstall()
		FakeWoW.Install()
		WellFedCountdownDB = { style = "gone" }
		FakeWoW.LoadAddon()
		assert.equals(ns.Options.DEFAULTS.style, WellFedCountdownDB.style)
	end)
end)
