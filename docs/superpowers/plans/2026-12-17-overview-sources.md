# Overview Shows Where the Gold Comes From: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the window's first tab answer "where did my gold come from".
- Labelled source bars lead the tab.
- The Sources tab is folded into it, leaving four tabs: Overview, Loot, Runs, Records.
- The two unlabelled charts move to Runs, with labels.

**Architecture:** this is a change on top of the UI redesign
(`docs/superpowers/specs/2026-12-17-ui-redesign-design.md`). Pure view models
(`src/View.lua`) change first, with tests. The drawing code (`src/Window.lua`) then
only draws what View hands it.

**Tech Stack:** Lua 5.1, WoW: Forever (Interface 16001), busted, luacheck.

**Spec:** The user approved this sketch on 2026-12-17, after saying the window's job is "where
gold comes from" and that the Overview bars were unclear:

```
GOLD PER HOUR 142g  ^ +6%      SESSION 318g - 7 runs - 2:14
------------------------------------------------------------
WHERE IT CAME FROM
Skinning   ████████████████████  33%   104g   47g/hr
Bosses     ███████████████       26%    81g   36g/hr
Mobs       ███████████           19%    60g   27g/hr
Herbalism  ████████              14%    46g   20g/hr
Coin       ████                   8%    26g   12g/hr
------------------------------------------------------------
TOP ITEMS   Thick Leather x118 59g - Blackstone Ring 39g - Purple Lotus x21 23g
```

- **Each bar** is that source's share of the selected session's best-of gold. It
  shows its percentage, total and gold per hour as text, and uses the panel's source
  colour (`Theme.bar[key]`).
- **Clicking a source** opens it in place: Skinning to its materials, Mobs to corpses
  per mob, Bosses to kills and fight times (the old Sources expansion).
- **Top items** is one line: the three items worth the most this session, each with
  its count when more than one.
- **The run-vs-best timeline moves to Runs**, titled "Kill times". Its two tracks are
  labelled "Fastest clear" and "This run", and each boss mark shows its name.
- **The gold-per-run bars move to Runs** as a labelled strip, "Gold per run". Each
  bar's gold is printed above it when there is room; otherwise only the richest and
  the current run are labelled.
- **The Sources tab is removed.** A saved `db.hud.tab` of `"sources"` opens Overview.

## Global Constraints

- Everything in `docs/superpowers/plans/2026-12-17-ui-redesign.md` "Global
  Constraints" still applies: ASCII-only in-game text, `ns` sharing, tabs, pure View,
  `.luacheckrc` declarations, installed-addon proof for any new API, no new globals,
  old saves load.
- No new saved fields.
- No change to Stats or Run, unless a test shows the figure is missing.
- `luacheck . -q` and `busted` stay clean. Commits use the `feat:`/`fix:`/`test:`
  prefixes and the attribution line.

## Review Focus

1. **An old save whose `hud.tab` is `"sources"`.** It opens Overview, never an
   error. Test it in Task 2's ValidTab, or note it as in-game only.
2. **A session with no gathering at all** (bosses and coin only). Overview shows only
   the rows `Stats.Rows` returns, with no empty profession rows. Test it in Task 1.
3. **Fewer than three items looted.** Top items shows what there is, or nothing.
   Test it in Task 1.
4. **The All time selection.** Overview and Runs both work with `sessionID == "all"`.
   Test it in Task 1.
5. **A run with no route kills yet.** Kill times still draws its labels with empty
   tracks. Covered by the existing View test.

---

### Task 1: View models: Overview leads with sources, Runs gets the charts

**Files:**
- Modify: `src/View.lua` (`View.Overview`, `View.Runs`; remove `View.Sources`, or keep
  it as a thin wrapper only if something still calls it)
- Test: `spec/View_spec.lua`

**Interfaces:**
- Produces: `View.Overview(db, now, sessionID, bestPerHour)` returns:
  - `{ header = { perHour, delta, gold, est, runs, length }, sources = rows, total,
    topItems = { { id, name, q, n, gold } } }`;
  - `sources` rows have the shape `View.Sources` rows had (key, label, colourKey,
    share, pct, gold, perHour, perRun, count, each, eachLabel, expand);
  - `topItems` holds at most 3 entries, by `wt`, skipping count-only entries;
  - `{ empty = true }` with no runs.
- Produces: `View.Runs(db, now, sessionID)` gains:
  - `killTimes` (what `vsBest` was, with labels `"Fastest clear"` / `"This run"`);
  - `chart = { runs = { label, value, gold, height, best, open } }`, as before.

- [ ] **Step 1: Write the failing tests.**
  - Overview: `sources` keys equal the `Stats.Rows` keys for the session, with no
    empty profession row when the character has never gathered.
  - Overview: `topItems` holds 2 entries when only 2 priced items were looted, and
    leaves out count-only entries.
  - Overview: works with `"all"`.
  - Runs: has `killTimes.rows` and `chart.runs`.
  - Overview: no longer has `vsBest` or `chart`.
- [ ] **Step 2:** Run `busted.bat spec/View_spec.lua`. Expected: FAIL.
- [ ] **Step 3:** Implement. Reuse the existing `Expand`, `VsBest` and chart code by
  moving it, not copying it. Update View.lua's header comment.
- [ ] **Step 4:** Run `busted.bat` and `luacheck.bat . -q`. Expected: clean.
- [ ] **Step 5:** Commit: `feat: overview leads with where the gold came from`.

### Task 2: Window draws the new Overview and labelled Runs charts

**Files:**
- Modify: `src/Window.lua` (tab list, `Draw.overview`, `Draw.runs`, remove
  `Draw.sources`, `ValidTab`)

**Interfaces:**
- Consumes: Task 1's `View.Overview` and `View.Runs` shapes.

This task has no unit tests; it is proven in game.

- [ ] **Step 1:** Drop the Sources tab and make `ValidTab` map `"sources"` (and any
  unknown key) to `"overview"`.
- [ ] **Step 2:** Draw Overview as in the sketch:
  - **Header line:** gold per hour (large), delta arrow (no arrow when `flat`),
    session gold with "est" when `est` is set, run count and session length.
  - **"Where it came from":** one row per source. Each row shows the label, a bar in
    `theme.bar[key]` whose width is its share, then pct, gold and per hour as text.
    Click a row to expand or collapse it, reusing the old Sources expand drawing.
    Each expanded child row shows its own figures.
  - **"Top items":** one line, each name in its quality colour.
- [ ] **Step 3:** In Runs, above the runs table, draw:
  - **"Kill times":** the timeline, with each track's label at its left and boss
    names under the marks.
  - **"Gold per run":** the bars, with gold printed above each bar that has room.
    Otherwise label the richest and the open run only.
  - Keep the existing Runs table below them.
- [ ] **Step 4:** Run `luacheck.bat . -q` and `busted.bat`. Expected: clean.
- [ ] **Step 5:** Commit: `feat: four-tab window, labelled kill times and gold per run`.
  Add a CHANGELOG line under Unreleased ("The window opens on where your gold came
  from; kill times and gold per run moved to Runs").
