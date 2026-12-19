---
name: wow-selftest
description: Check WellFedCountdown in the real WoW Forever client without the player copying output back. Use after changing WellFedCountdown/ when a change must be seen in game (real API, real food texts, Well Fed timing, Lua errors), after a new client build, or when asked to "test in game", "run the selftest" or "check it in the client".
---

# In-game self-test loop

`/wfc selftest` runs checks inside the real client and saves the report in the addon's saved
variables. `scripts/selftest.sh` reads that file. The player only types one command.

How it works: an addon cannot write files, and the client writes saved variables only on a reload
or logout. So `/wfc selftest` reloads (the newest synced code loads), runs every check 3 s after
entering the world, then shows a popup: the player clicks Reload (or presses Enter) and the report
is written. A timer cannot reload by itself: the client allows `ReloadUI` only from a click or key.
Code: `WellFedCountdown/dev/SelfTest.lua`.

## Setup (once per machine)

1. `.env` in the repo root, from `.env.example`: `WOW_DIR` (the folder that holds `_forever_`), and
   `LUA` if `lua5.1` is not on PATH.
2. `scripts/sync.sh`. The first install, and any change to `WellFedCountdown.toc`, needs a full client
   restart; `/reload` is not enough. Ask the player for that restart once.

## The loop

1. Change the code and run `scripts/test.sh` until it passes.
2. Run `scripts/sync.sh`.
3. Start the watcher with a background shell: `scripts/selftest.sh --wait 900`.
4. Ask the player to type `/wfc selftest`, then click Reload in the popup a few seconds later. Say
   why in one short sentence. To see the bar, ask for `/wfc selftest shots`: one screenshot per
   style, listed at the end of the report. Open them with your file reader: they are images. To check the timing, ask them to eat a buff food first and stay
   seated until Well Fed (the `eats` check).
5. When the watcher returns: exit 0 all passed, 1 a check failed, 2 no report.
   `scripts/selftest.sh --check NAME` prints one check's data in full, `--full` all of it.
6. Fix and repeat. Once the cause is clear, turn it into a spec so the fake client catches it.

## What the checks save

| Check  | Data                                                         | Fails when                                     |
|--------|--------------------------------------------------------------|------------------------------------------------|
| client | version, build, interface, TOC interface, locale             | the TOC `Interface` differs from the client's  |
| api    | —                                                            | an API the addon calls is missing              |
| foods  | the Well Fed name; a few buff foods' texts and seconds read  | no name, or a loaded text gives no seconds     |
| buffs  | the player's buffs now, and what the addon is doing (status)  | never                                          |
| casts  | buff food casts: spell, text, seconds read                   | never                                          |
| eats   | meals: seconds counted, `gap` (buff - cast), `wellFedAfter`   | Well Fed came more than 1 s off the count      |
| bar    | the bar's position and size                                  | it is partly off screen                        |
| settings | the page is registered; what the settings window offers      | not registered, or the preview cannot tell pages apart |
| styles | each style's size                                            | a style raises an error                        |
| errors | errors the addon reported this session                       | any error                                      |

`casts`, `eats` and `errors` are kept on every reload, not only by a self-test run: a plain
`scripts/selftest.sh` after the player has been playing shows the last session's eating and errors.

## Limits

- The game must be running with the player logged in. Never send keystrokes or clicks to the client
  (AutoHotkey, computer use): automating input breaks Blizzard's terms. Reading files is fine.
- If the player closed the popup with Later, the report waits in memory until any reload or logout.
- Do not edit the saved variables file while the game runs: the client overwrites it.
- `WOW_ACCOUNT` in `.env` picks the account folder; by default the one changed last.
