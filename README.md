# WellFedBar

A tiny addon for the WoW Forever client. When you start eating buff food, a bar counts down the
seconds until you are Well Fed. Stand up too early and the bar goes away, so you know the buff
did not come.

## How it works

- The bar shows up only for food and drink that gives Well Fed.
- Three styles: Blizzlike, Neutral and Hypermodern. Pick one in Options > AddOns > WellFedBar
  (or type `/wfb`). While that page is open, the bar plays a preview so you see your choice.
- Shift-drag the bar to move it, also during the preview. `/wfb test` shows it for a moment.
  `/wfb reset` puts it back in the middle.
- Works with English and German game clients.

## Install

Unzip `WellFedBar-<version>.zip` into `World of Warcraft/_forever_/Interface/AddOns/`. You should
get `AddOns/WellFedBar/WellFedBar.toc`. Restart the game.

## Development

The addon is in `WellFedBar/`. The repo root holds the tooling. The tests need Lua 5.1.

```sh
scripts/test.sh                          # run the tests
git config core.hooksPath scripts/hooks  # run the tests on every commit
scripts/sync.sh                          # copy the addon into the game (set WOW_DIR in .env)
```
