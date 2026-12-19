local FakeWoW = require("tests.helpers.fakewow")

local function LoadCountdown()
	local ns = {}
	assert(loadfile(FakeWoW.ROOT .. "Countdown.lua"))(FakeWoW.NAME, ns)
	return ns.Countdown
end

describe("Countdown.Seconds", function()
	local Countdown = LoadCountdown()

	-- Real client texts: each promises Well Fed after 10 seconds of eating or drinking.
	local TEN = {
		{ "Well Fed", "Restores 72 health over 18 sec.  Must remain seated while eating.  If you spend at least 10 seconds eating you will become well fed and gain 2 Stamina and Spirit for 15 min." },
		{ "Well Fed", "Restores 294 health over 21 sec.  Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 3 Strength for 15 min. Additionally, experience gained from kills is increased by 5%. (1 |4Sec:Sec; Cooldown)" },
		{ "Satt", "Stellt im Verlauf von 18 Sek. 72 Punkt(e) Gesundheit wieder her. Ihr müsst beim Essen sitzen bleiben. Wenn Ihr mindestens 10 Sekunden lang mit Essen verbringt, werdet Ihr satt und erhaltet 15 Min. lang 2 Punkt(e) Ausdauer und Willenskraft." },
		{ "Satt", "Stellt im Verlauf von 27 Sek. insgesamt 1.679 Mana wieder her. Ihr müsst beim Trinken sitzen bleiben. Wenn Ihr mindestens 10 Sek. mit Trinken verbringt, werdet Ihr satt und erhaltet 15 Min. lang 15 Kräuterkundefertigkeit.  Außerdem wird die durch Siege erhaltene Erfahrung um 5% erhöht. (1 |4Sek.:Sek.; Abklingzeit)" },
	}

	it("reads the time to Well Fed from buff food texts in each client language", function()
		for _, case in ipairs(TEN) do
			assert.equals(10, Countdown.Seconds(case[2], case[1]))
		end
	end)

	it("follows the time the text gives", function()
		assert.equals(15, Countdown.Seconds("If you spend at least 15 seconds eating you will become well fed.", "Well Fed"))
	end)

	it("finds nothing in food that gives no Well Fed", function()
		assert.is_nil(Countdown.Seconds("Restores 72 health over 18 sec.  Must remain seated while eating.", "Well Fed"))
		assert.is_nil(Countdown.Seconds(nil, "Well Fed"))
		assert.is_nil(Countdown.Seconds(TEN[1][2], nil))
	end)
end)

describe("Countdown.Find", function()
	local Countdown = LoadCountdown()
	-- Eating casts the food's spell (1248377) and the plain eating spell (433) at the same moment.
	local CAST = { at = 5, spells = { [1248377] = true, [433] = true } }
	local EATING = { spellID = 433, name = "Food", start = 5 }

	it("finds the buff of a spell cast with the food", function()
		assert.equals(EATING, Countdown.Find({ { spellID = 1126, start = 1 }, EATING }, CAST))
	end)

	it("does not take another buff that began at the same moment", function()
		local worldBuff = { spellID = 460939, name = "Might of Stormwind", start = 5.7 }
		assert.equals(EATING, Countdown.Find({ worldBuff, EATING }, CAST))
		assert.is_nil(Countdown.Find({ worldBuff }, CAST))
	end)

	it("does not take a buff without a duration, or one from long before the cast", function()
		assert.is_nil(Countdown.Find({ { spellID = 433 } }, CAST))
		assert.is_nil(Countdown.Find({ { spellID = 433, start = CAST.at - 2 * Countdown.MATCH } }, CAST))
	end)
end)

describe("Countdown.State", function()
	local Countdown = LoadCountdown()

	it("runs down from full to empty while eating", function()
		local phase, _, first = Countdown.State(100, 10, 100)
		local _, remaining, later = Countdown.State(100, 10, 104)
		assert.equals("counting", phase)
		assert.equals(1, first)
		assert.near(6, remaining, 1e-9)
		assert.truthy(later < first)
	end)

	it("shows Well Fed for a moment, then ends", function()
		assert.equals("done", (Countdown.State(100, 10, 110)))
		assert.is_nil(Countdown.State(100, 10, 110 + Countdown.LINGER))
	end)
end)
