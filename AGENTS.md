# AGENTS.md

WoW addon for the WoW Forever client: a bar that counts down to Well Fed while the player eats buff
food. The addon lives in `WellFedBar/`; the repo root is tooling only. It is meant to stay small:
add a file or a setting only when a player would miss it.

- `Countdown.lua` is pure Lua (no WoW API): which buff is buff food, the seconds to Well Fed, what the
  bar shows at a time. `Bar.lua` draws. `Main.lua` reads the WoW API and wires events and `/wfb`.
  `dev/SelfTest.lua` is the in-game self-test (development only, left out of the release zip).
- Buff food is found by the spell the player casts to eat: its text names Well Fed (the name of
  spell 19705), with the seconds just before that word. No word lists per language. Eating casts
  that spell and a plain "Food" spell at once, and gives a plain "Food" buff for every food (seen
  in the client). The eating buff is the buff of a spell cast at that moment, beginning with it
  (time alone is not enough: a world buff can begin then too); it gives the start and
  ends when the player stands up.
- Cost matters: idle, nothing may run per frame, and the addon hears only the player's own casts
  (a cached lookup per spell). Buffs are watched only from a buff food cast until the countdown
  ends. The "cost" specs in `tests/main_spec.lua` pin this; keep them passing.
- A handler never starts the action that fires its own event (the client may answer at once,
  from inside the call): note it and act on the next frame. The fake client answers at once too.
- Run `scripts/test.sh` before you commit. Do not change existing tests unless the user asks.
- After changing `WellFedBar/`, run `scripts/sync.sh` so the user can test it in game.
- To see a change in the real client, use the self-test loop (`.claude/skills/wow-selftest/SKILL.md`):
  the user types `/wfb selftest` and you read the report with `scripts/selftest.sh`. Don't ask the
  user to copy output back.
- Machine paths live in `.env` (see `.env.example`), never in scripts.
- README.md and CHANGELOG.md are for players: only what they notice, plain and short. CHANGELOG.md is
  written by hand for each release (`scripts/check_release_notes.sh` guards it).

## How we write tests

Tests pin behaviour, not implementation. A test fails only when something a player or a caller
would notice breaks. A change to internal code, a label, a colour or a size does not break it.

- Test through the public entry points: `Countdown.*` for the logic, and the whole addon through
  the fake client (`tests/helpers/fakewow.lua`: eat, let time pass, type a slash command, drag).
- Do not repeat values from the code (pixels, colours, durations). Take them from the code
  (`Countdown.LINGER`) or from the input (the 10 in a real food text), or assert a relation.
- Real client texts are the best fixtures: copy them from a self-test report (`foods`, `buffs`).
- Restore the fake client in `after_each`, so one failing test does not break the tests after it.
