-- Pure Lua (no WoW API): the seconds a buff food promises, which buff is its eating, and what the
-- bar shows at a given time.
local _, ns = ...

local Countdown = {}
ns.Countdown = Countdown

Countdown.DEFAULT_SECONDS = 10 -- when the text names Well Fed but gives no time
Countdown.LINGER = 1.5 -- seconds the bar stays after Well Fed, so the player sees it happen
Countdown.WINDOW = 80 -- how far before the Well Fed word the time may stand
Countdown.MATCH = 1.5 -- most seconds between a buff food cast and the start of its eating buff

-- Seconds of eating before Well Fed, read from a food spell's text, or nil when the text does not
-- promise Well Fed. wellFed is the client's name for the buff ("Well Fed", "Satt"); the time is
-- the last number shortly before it:
--   "If you spend at least 10 sec eating, you will become well fed and gain ..."
--   "Wenn Ihr mindestens 10 Sek. mit Essen verbringt, werdet Ihr satt und ..."
function Countdown.Seconds(text, wellFed)
	if type(text) ~= "string" or type(wellFed) ~= "string" or wellFed == "" then return nil end
	local at = text:lower():find(wellFed:lower(), 1, true)
	if not at then return nil end
	local last
	for number in text:sub(math.max(1, at - Countdown.WINDOW), at - 1):gmatch("%d+") do
		last = number
	end
	return tonumber(last) or Countdown.DEFAULT_SECONDS
end

-- The eating buff of a buff food cast, or nil. Eating casts the food's spell and the plain "Food"
-- (or "Drink") spell at the same moment, and the eating buff is that plain spell's buff. So the buff
-- must come from one of the spells cast then, and begin with them: another buff that happens to
-- begin at the same moment (a world buff, a buff from a group member) is not taken.
-- cast = { at, spells = { [spellID] = true } }; buffs: { { spellID, start } } (start nil: no duration).
function Countdown.Find(buffs, cast)
	for _, buff in ipairs(buffs) do
		if buff.start and cast.spells[buff.spellID] and math.abs(buff.start - cast.at) <= Countdown.MATCH then
			return buff
		end
	end
end

-- What the bar shows `now` for eating that began at `start`: "counting", remaining, fraction
-- (fraction: 1 at the start, 0 at Well Fed); "done" for a moment after Well Fed; nil when over.
function Countdown.State(start, seconds, now)
	local elapsed = math.max(0, now - start)
	if elapsed < seconds then
		local remaining = seconds - elapsed
		return "counting", remaining, remaining / seconds
	elseif elapsed < seconds + Countdown.LINGER then
		return "done", 0, 0
	end
end
