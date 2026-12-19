# AGENTS.md

WoW addon for the WoW Forever client: a bar that counts down to Well Fed while the player eats buff
food. The addon lives in `WellFedCountdown/`; the repo root is tooling only. Keep it small: add a
file or a setting only when a player would miss it.

- Files: `Countdown.lua` is pure Lua (no WoW API), `Chrome.lua` and `Bar.lua` draw, `Options.lua` is
  the settings page, `Main.lua` wires WoW and `/wfc`, `dev/` holds the in-game self-test
  (development only, not in the release zip).
- Run `scripts/test.sh` before you commit. Do not change existing tests unless the user asks.
- After changing `WellFedCountdown/`, run `scripts/sync.sh` so the user can test it in game.
- To see a change in the real client, use the self-test loop (`.claude/skills/wow-selftest/SKILL.md`):
  the user types `/wfc selftest` and you read the report with `scripts/selftest.sh`. Don't ask the
  user to copy output back.
- Machine paths live in `.env` (see `.env.example`), never in scripts.
- README.md and CHANGELOG.md are for players: only what they notice, plain and short.
- Where knowledge goes: a client or game rule goes into the fake client or a spec first, so breaking
  it fails a test. Only what can't be tested goes into a comment: a contract, or why something
  non-obvious is right. Change history and rejected ideas go in the commit message. Delete a
  comment that a spec covers, that explains a change, or that names its callers.

## How we write tests

Tests pin behaviour, not implementation. A test fails only when something a player or a caller
would notice breaks. A change to internal code, a label, a colour or a size does not break it. If
every implementation change needs test changes, a failing test says nothing, and "do not change
existing tests" has no use.

- Test through the public entry points: `Countdown.*` for the logic, and the whole addon through
  the fake client (`tests/helpers/fakewow.lua`: eat, let time pass, open settings, type `/wfc`).
- Do not repeat values from the code (pixels, colours, durations, labels). Take them from the code
  (`Countdown.LINGER`, `Options.DEFAULTS`) or the input, or assert a relation.
- Check only the fields the test is about. When a style or setting is added, existing tests must
  still pass unchanged: loop over the registry (`Bar.ORDER`) instead of counting or naming its items.
- Find things by key, not by position (`FakeWoW.SettingsRow("style")`).
- Real client texts are the best fixtures: copy them from a self-test report (`foods`, `buffs`).
- Restore the fake client in `after_each`, so one failing test does not break the tests after it.
