# MaraFarmer

A World of Warcraft: Forever addon that answers one question: is my Maraudon gold farm
actually worth the time?

Walk into Maraudon and it starts a run. It records how long the run took, when each boss
died, what you looted and what that is worth at a vendor, and works out your gold per
hour across the whole session, vendor trips and resets included.

**Status: proof of concept.** It has not been through enough real runs to trust every
number yet.

## What it tracks

| | |
|---|---|
| Run time | From walking in to walking out, and the time to your last route boss ("clear time") |
| Boss splits | When each boss died in the run, and how long the fight lasted |
| Gold | Looted coin plus the vendor price of every item you looted; real vendor sales are kept alongside |
| Gold per hour | Over the whole session, and counting only time inside the instance |
| Extra mobs | Non-boss corpses you looted (the hydras that came along with Rotgrip) |
| Also | Pulls, time in combat, deaths, and every blue-or-better drop |

## Commands

| Command | |
|---|---|
| `/mf` | Show or hide the tracker panel (drag it to move it) |
| `/mf stats`, `/mf session` | All-time numbers, or this session's |
| `/mf runs [n]` | The last n runs |
| `/mf bosses`, `/mf mobs`, `/mf loot` | The breakdowns |
| `/mf route [boss]` | List, or add / remove, the bosses that make a full clear |
| `/mf end` | Close the current run now |
| `/mf pos` | Put the panel back where it started |
| `/mf debug` | Print each tracked event as it happens |
| `/mf wipe confirm` | Delete all saved runs |

## Good to know

- The client hides the combat log from addons, so mobs are counted when you loot them,
  not when they die. A mob you never loot is not counted.
- Item value is the vendor price. Anything you would sell on the auction house is
  undervalued.
- A new run starts when you walk back in alive after killing a boss. Walking in as a
  ghost continues the run you died in.

## Development

`luacheck .` and `busted` must pass; `powershell -File scripts/install.ps1` runs both and
copies the addon into the game. See `CLAUDE.md`.
