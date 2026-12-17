# MaraFarmer

World of Warcraft: Forever addon (Lua 5.1, Interface 16001) that tracks a Maraudon gold
farm: run times, boss splits, gold per hour, loot, and the extra mobs dragged along.
Saved account-wide in `MaraFarmerDB`. The comment block at the top of each `src/` file
holds the "why" for that module.

This file follows https://code.claude.com/docs/en/best-practices: it lists only what
cannot be read from the code. Keep it short; a rule with no exceptions belongs in a hook
(`.claude/settings.json`), not here.

## Commands

Run from the repo root.

| Task | Command |
|------|---------|
| Lint | `luacheck .` |
| Unit tests | `busted` |
| One test file | `busted spec/Run_spec.lua` |
| Lint, test and install into the game | `powershell -File scripts/install.ps1` |

Lint and tests must pass before work is done; the Stop hook (`.claude/hooks/check.sh`)
runs both. When reporting work as done, show the command you ran and its result.

## Verifying in game

Agents cannot run the game. Lint and tests cover `src/Run.lua`, `src/Stats.lua` and the
parsing in `src/Util.lua`; everything in `src/Tracker.lua` and `src/UI.lua` is only proven
by a real run. After installing, tell the user what to do in game and what they should
see (`/mf debug` prints each tracked event), and say plainly when a change is installed
but not yet played.

## Conventions

- Every file starts with `local addonName, ns = ...` (or `local _, ns = ...`); share
  through `ns`, never new globals.
- Run and stats logic takes `db` and `now` as arguments and makes no game calls, so it
  stays testable. Game calls live in `src/Tracker.lua`, `src/UI.lua` and `src/Init.lua`.
- Declare every WoW API used in `.luacheckrc` `read_globals`, every global created in
  `globals`. New `src/` files go in `MaraFarmer.toc` above `src\Init.lua`.
- A change to the shape of `MaraFarmerDB` must still load runs an older version saved
  (`src/Run.lua` describes the shape).
- Player messages go through `ns.Print`; tracking notes through `ns.Debug`.
- Tabs for Lua indentation (`.editorconfig`).
- Each player-facing change gets a line under `## [Unreleased]` in `CHANGELOG.md`.

## Gotchas

- The client blocks the combat log: never register `COMBAT_LOG_EVENT_UNFILTERED`. Boss
  kills come from encounter events, mob counts from looted corpses.
- Values from the game can be "secret" and throw when compared, indexed or concatenated.
  Pass them through `ns.Plain` / `ns.Call` first.
- Forever's API is not documented anywhere reliable. Before using an API or event, grep
  the installed addons (`Interface/AddOns`, e.g. NovaInstanceTracker, DBM) for a working
  example, and register events only through `ns.On`, which survives an unknown event.
  Never edit those addons or copy their code in.
- "Extra mobs" counts corpses looted, not kills. Do not describe it as a kill count.
- How a new run is told from a corpse run (top of `src/Run.lua`) is a set of heuristics
  chosen without a combat log. Change them only with a test for the case.
- `@project-version@` in the `.toc` is filled in by the packager; the git tag is the
  version. Never hand-edit a version number, and keep the token out of `src/`.

## Git and releases

- Work on a branch and open a pull request into `main`; do not push to `main` directly.
- Commit messages: `feat:`, `fix:`, `docs:`, `chore:`, `test:`, then what changed.
- Do not tag or push tags unless asked. Steps and conditions are in the `/release`
  skill. Nothing is called a beta or a release that the user has not played.
- Every published file is named with the addon and the version, e.g.
  `MaraFarmer-v0.1.0`, on GitHub and as the CurseForge display name, never the bare
  version. That is the packager's `-n "<zip name>:<CurseForge name>"` argument in
  `.github/workflows/release.yml`; keep both halves when editing it.
- CurseForge is not set up yet; the header of `release.yml` lists what turning it on
  needs.
- Commit with the GitHub no-reply address; write no local paths or emails into the repo
  (the default path in `scripts/install.ps1` is the one exception).
