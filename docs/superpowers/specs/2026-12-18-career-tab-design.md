# Career tab

Date: 2026-12-18. Status: approved by the user ("Looks good, build it"). The approved
mockup is `.superpowers/mockups/career-v1.html` (local only, git-ignored).

## Intent

The player asked for "a career tab to track all lifetime kills from farming ... and maybe
even a total session time too somewhere, like a career tab for all lifetime stats". The
addon exists to make the farm fun to look at and to celebrate luck (big drops, the hunt
for the Blade of Eternal Darkness). It must not push the player to chase a best run or
tell them they are slow.

## Decisions the user made

1. **A separate fifth tab, Career, after Records.** Career holds totals ("how much I've
   done"), Records keeps the peaks. The Lifetime card leaves Records.
2. **Kills are boss kills.** Extra mobs show as "extra mob corpses looted", never as kills
   (CLAUDE.md).
3. **Time** shows as one bar that adds up to the farming time (all sessions, the same
   clock as Overview's "played"): clearing (`Run.Time`), inside after the last boss, and
   outside (vendor, reset, travel). Under it: in combat, longest session, average session.
4. **Optional extras kept:** the hunt card, the milestones row, and "Luckiest run" on
   Records in the Lifetime card's place.

## What Career shows (top to bottom)

- Hero: "Maraudon career", all-time gold (best of vendor / auction, `Run.Market`, with
  "est" when auction prices raised it), "Farming since <date>", runs, sessions and
  characters.
- Four tiles: boss kills (sub: how many bosses), farming time, items looted (sub: blues),
  deaths (sub: "never died" at 0).
- Kills: a card per boss ever killed, in `Data.order`, with its kill count and a thin bar
  to the next round number ("7 to 25"). Tooltip: kills, first kill, average fight, time
  spent fighting. Under the cards: extra mob corpses looted, gathering casts per
  profession used ("17 skins"), pulls.
- Time: the three-part bar with its legend, then in combat, longest and average session.
- Loot and luck: the quality bar and legend (epic always listed, even at 0), best drop;
  beside it the hunt card.
- Next milestones: runs, hours, gold, blues, each the next round number with a progress bar.

No "best", no "vs avg", no pace. The session dropdown and the played line dim on Records
and Career, which always cover all time.

## The hunt

`Data.hunt = { id = 17780, name = "Blade of Eternal Darkness", boss = 12201 }` (Princess
Theradras; id and boss from the installed AtlasLoot and ForeverDungeonJournal data). Not
found: "Not yet. N Theradras kills and counting." Found (an item with that id in any
run's `items`): "Found!" with the date, which run (its number counted from the first
saved run) and the boss kills it took. The card glows epic purple once found.

## Milestones and the cheer

Round numbers are 1, 2.5 and 5 times a power of ten. Ladders start at: runs 10, hours 1,
gold 100g, blues 25, boss kills 10 (bosses' cards only). Progress is value / next.

Passing a milestone (runs, hours, gold, blues) prints "Milestone: 25 runs in Maraudon!"
and plays the game's level-up sound (SOUNDKIT.LEVEL_UP, 888) when sounds are on. The last
level celebrated per milestone is saved in `db.career.milestones`; a missing entry (older
saves, first load) is filled silently, so nothing cheers on upgrade. Checked every 30
seconds from the panel's tick.

## Records

"Luckiest run" replaces Lifetime: the run with the most items of rare quality or better
(`run.quality[3..]`), "6 blues", sub the character.

## Later: more dungeons (not built)

Every Career figure is a total over runs, and `Data.dungeons` already lists dungeons, so
a dungeon switch in the hero only has to filter the runs. Keep Career's computation taking
a run list.

## Approaches considered

- **Separate tab (chosen):** each page stays short; matches overall-plus-per-dungeon.
- **Merge into Records:** four tabs, but one long page that mixes peaks and totals.

## Left to the builder

Exact spacing and colours (from the theme, as the mockup); whether the panel button's
tooltip names the new tab (it does).
