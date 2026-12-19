# WellFedCountdown

A tiny addon for the WoW Forever client. When you start eating buff food, a bar counts down the
seconds until you are Well Fed. Stand up too early and the bar goes away, so you know the buff
did not come.

![The bar counting down to Well Fed](screens/countdown.gif)

## How it works

- The bar shows up only for food and drink that gives Well Fed.
- Three styles to pick from; see below.
- Shift-drag the bar to move it, also during the preview. `/wfc test` shows it for a moment.
  `/wfc reset` puts it back in its first place, a little below the middle of the screen.
- Works with English and German game clients.

## Styles

Pick one in Options > AddOns > WellFedCountdown, or type `/wfc`. While that page is open, the bar
plays a preview so you see your choice.

![WellFedCountdown in the Blizzlike, Neutral and Hypermodern styles](screens/summary.png)

- **Blizzlike**: like the game's own casting bar.
- **Neutral**: dark brown with Blizzard gold.
- **Hypermodern**: rounded and dark, with a cyan accent.

## Install

Download the newest `WellFedCountdown-<version>.zip` from
[Releases](https://github.com/Martenere/WellFedCountdown/releases) and unzip it into
`World of Warcraft/_forever_/Interface/AddOns/`. You should get
`AddOns/WellFedCountdown/WellFedCountdown.toc`. Restart the game.

## Development

The addon is in `WellFedCountdown/`. The repo root holds the tooling. The tests need Lua 5.1.

```sh
scripts/test.sh                          # run the tests
git config core.hooksPath scripts/hooks  # run the tests on every commit
scripts/sync.sh                          # copy the addon into the game (set WOW_DIR in .env)
scripts/package.sh                       # build the release zip into .release/
scripts/screens.sh                       # the README pictures, from /wfc selftest cutouts
```
