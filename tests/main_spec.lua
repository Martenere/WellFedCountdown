local FakeWoW = require("tests.helpers.fakewow")

describe("the bar in game", function()
	local ns, bar

	before_each(function()
		FakeWoW.Install()
		ns = FakeWoW.LoadAddon()
		bar = WellFedCountdownFrame
	end)

	after_each(function()
		local printed, overflow = FakeWoW.printed, FakeWoW.overflow
		FakeWoW.Uninstall()
		assert(not overflow, "events fire inside each other without end (crashes the client): " .. tostring(overflow))
		-- An error the addon reports shows in the player's chat.
		for _, line in ipairs(printed) do assert(not line:find("error"), line) end
	end)

	it("stays hidden until the player eats", function()
		FakeWoW.Advance(1)
		assert.is_false(bar:IsShown())
	end)

	-- The texts on the bar (its font string).
	local function Texts()
		local texts = {}
		for _, frame in ipairs(FakeWoW.frames) do
			if frame.text then texts[frame.text] = true end
		end
		return texts
	end

	it("counts down while eating buff food, shows Well Fed, then hides", function()
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(0.1)
		assert.is_true(bar:IsShown())
		local before, beforeTexts = bar:GetValue(), Texts()
		FakeWoW.Advance(3)
		assert.truthy(bar:GetValue() < before)
		local changed = false
		for text in pairs(Texts()) do changed = changed or not beforeTexts[text] end
		assert.is_true(changed)

		FakeWoW.Advance(7)
		assert.is_true(bar:IsShown())
		assert.truthy(Texts()[FakeWoW.SPELLS[FakeWoW.WELL_FED].name])

		FakeWoW.Advance(ns.Countdown.LINGER)
		assert.is_false(bar:IsShown())
	end)

	it("shows whatever order the client reports the casts and the eating buff in", function()
		for _, order in ipairs({ "foodFirst", "buffFirst" }) do
			FakeWoW.Eat(FakeWoW.BUFF_FOOD, order)
			FakeWoW.Advance(0.1)
			assert(bar:IsShown(), order)
			FakeWoW.StopEating()
			FakeWoW.Advance(0.1)
			assert(not bar:IsShown(), order)
		end
	end)

	it("works after a spell or buff that has no text", function()
		FakeWoW.Cast(FakeWoW.NO_TEXT)
		FakeWoW.AddBuff(FakeWoW.NO_TEXT)
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(0.1)
		assert.is_true(bar:IsShown())
	end)

	it("follows the eating buff, not another buff that began at the same moment", function()
		FakeWoW.AddBuff(FakeWoW.WORLD_BUFF) -- begins at the same moment, listed before the eating buff
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(2)
		FakeWoW.StopEating()
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
	end)

	it("does not count a buff that was already there when eating began", function()
		FakeWoW.AddBuff(FakeWoW.EATING)
		FakeWoW.Advance(5)
		FakeWoW.Cast(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
	end)

	it("never shows for food that gives no Well Fed", function()
		FakeWoW.Eat(FakeWoW.PLAIN_FOOD)
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
	end)

	it("hides when the player stops eating early", function()
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(4)
		FakeWoW.StopEating()
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
	end)

	it("shows for a moment with /wfc test", function()
		FakeWoW.Slash("test")
		FakeWoW.Advance(0.1)
		assert.is_true(bar:IsShown())
		FakeWoW.Advance(ns.TEST_SECONDS + ns.Countdown.LINGER)
		assert.is_false(bar:IsShown())
	end)

	it("moves only with shift held, keeps the place after a reload, and /wfc reset puts it back", function()
		local home = { bar:GetPoint() }
		FakeWoW.Drag(bar, 50, 20, false)
		assert.same(home, { bar:GetPoint() })

		FakeWoW.Drag(bar, 50, 20, true)
		local moved = { bar:GetPoint() }
		assert.truthy(moved[4] ~= home[4] or moved[5] ~= home[5])

		local db = WellFedCountdownDB
		FakeWoW.Uninstall()
		FakeWoW.Install()
		WellFedCountdownDB = db
		FakeWoW.LoadAddon()
		bar = WellFedCountdownFrame
		assert.same({ moved[4], moved[5] }, { select(4, bar:GetPoint()) })

		FakeWoW.Slash("reset")
		assert.same(home, { bar:GetPoint() })
	end)

	it("logs the eating time in the self-test, and /wfc selftest gives a report", function()
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(10)
		FakeWoW.AddBuff(FakeWoW.WELL_FED)
		FakeWoW.Advance(2)
		FakeWoW.StopEating()
		local eat = WellFedCountdownSelfTest.eats[1]
		assert.near(10, eat.wellFedAfter, 1e-9)

		FakeWoW.Slash("selftest")
		assert.equals(1, FakeWoW.reloads)
		-- the reload: the same saved variables, the addon loads again and runs the checks
		local saved = WellFedCountdownSelfTest
		FakeWoW.Uninstall()
		FakeWoW.Install()
		WellFedCountdownSelfTest = saved
		FakeWoW.LoadAddon()
		FakeWoW.Advance(5)
		local last = WellFedCountdownSelfTest.last
		assert.truthy(last)
		for _, result in ipairs(last.results) do
			assert(result.ok, result.name .. ": " .. table.concat(result.problems, "; "))
		end
	end)

	it("hides when the player stops eating, also when the client sends a full buff update", function()
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(4)
		FakeWoW.RemoveBuff(FakeWoW.EATING, true)
		FakeWoW.FullUpdate()
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
	end)

	it("keeps counting through buff changes that do not end the eating", function()
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(2)
		FakeWoW.AddBuff(FakeWoW.NO_TEXT)
		FakeWoW.FullUpdate()
		FakeWoW.Advance(2)
		assert.is_true(bar:IsShown())
	end)

	-- Cost: the addon must not use CPU when the player is not eating buff food.
	-- The client may not have a spell's data yet: the first cast then shows no bar, but the next does.
	it("shows the bar on a later meal when the client had not loaded the spells at first", function()
		for _, spellID in ipairs({ FakeWoW.WELL_FED, FakeWoW.BUFF_FOOD }) do
			FakeWoW.Uninstall()
			FakeWoW.Install()
			FakeWoW.notLoaded[spellID] = true
			FakeWoW.LoadAddon()
			bar = WellFedCountdownFrame
			FakeWoW.Eat(FakeWoW.BUFF_FOOD)
			FakeWoW.Advance(0.1)
			FakeWoW.StopEating()
			FakeWoW.Advance(ns.Countdown.MATCH)

			FakeWoW.notLoaded[spellID] = nil
			FakeWoW.Eat(FakeWoW.BUFF_FOOD)
			FakeWoW.Advance(0.1)
			assert(bar:IsShown(), "no bar once spell " .. spellID .. " loaded")
			FakeWoW.StopEating()
			FakeWoW.Advance(0.1)
		end
	end)

	it("keeps counting when combat starts during a meal", function()
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(1)
		FakeWoW.Combat(true)
		local before = bar:GetValue()
		FakeWoW.Advance(2)
		assert.is_true(bar:IsShown())
		assert.truthy(bar:GetValue() < before)
		FakeWoW.StopEating()
		FakeWoW.Advance(0.1)
		assert.is_false(bar:IsShown())
	end)

	it("works without the self-test, as the release zip has it", function()
		FakeWoW.Uninstall()
		FakeWoW.Install()
		ns = FakeWoW.LoadAddon(true)
		bar = WellFedCountdownFrame
		assert.is_nil(ns.SelfTest)
		FakeWoW.Eat(FakeWoW.BUFF_FOOD)
		FakeWoW.Advance(0.1)
		assert.is_true(bar:IsShown())
		FakeWoW.Advance(ns.Countdown.DEFAULT_SECONDS + ns.Countdown.LINGER)
		assert.is_false(bar:IsShown())
		FakeWoW.Slash("selftest")
		FakeWoW.Slash("test")
		FakeWoW.Advance(0.1)
		assert.is_true(bar:IsShown())
	end)

	describe("cost", function()
		-- Whether any frame of the addon gets the player's casts.
		local function ListensToCasts()
			for _, frame in ipairs(FakeWoW.frames) do
				if frame.events.UNIT_SPELLCAST_SUCCEEDED then return true end
			end
			return false
		end

		it("hears no casts in combat, where no food can be eaten, and shows meals again after", function()
			FakeWoW.Combat(true)
			assert.is_false(ListensToCasts())
			FakeWoW.Combat(false)
			FakeWoW.Eat(FakeWoW.BUFF_FOOD)
			FakeWoW.Advance(0.1)
			assert.is_true(bar:IsShown())
		end)

		-- A busy moment of normal play: other units' buffs, the player's own buffs and casts.
		local function Play()
			for _ = 1, 5 do
				FakeWoW.Fire("UNIT_AURA", "party1", {})
				FakeWoW.Fire("UNIT_AURA", "nameplate3", {})
				FakeWoW.Fire("UNIT_SPELLCAST_SUCCEEDED", "target", "Cast-guid", FakeWoW.PLAIN_FOOD)
				FakeWoW.AddBuff(FakeWoW.NO_TEXT)
				FakeWoW.FullUpdate()
				FakeWoW.Cast(FakeWoW.NO_TEXT)
				FakeWoW.Cast(FakeWoW.PLAIN_FOOD)
				FakeWoW.Advance(0.5)
			end
		end

		it("runs nothing per frame while idle", function()
			assert.equals(0, #FakeWoW.Running())
			Play()
			assert.equals(0, #FakeWoW.Running())
		end)

		it("reads no buffs in normal play, and each spell's text once", function()
			Play()
			assert.equals(0, FakeWoW.auraReads)
			local texts = FakeWoW.textReads
			Play()
			assert.equals(texts, FakeWoW.textReads)
		end)

		it("stops listening once a meal is over, also when no eating buff came", function()
			FakeWoW.Eat(FakeWoW.BUFF_FOOD)
			FakeWoW.Advance(ns.Countdown.DEFAULT_SECONDS)
			FakeWoW.Advance(ns.Countdown.LINGER)
			assert.equals(0, #FakeWoW.Running())

			FakeWoW.Cast(FakeWoW.BUFF_FOOD) -- interrupted before the eating buff
			FakeWoW.Advance(ns.Countdown.MATCH)

			FakeWoW.auraReads = 0
			Play()
			assert.equals(0, FakeWoW.auraReads)
			assert.equals(0, #FakeWoW.Running())
		end)
	end)
end)
