# Changelog

All notable changes to this addon are listed here.
Versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

- A new glance panel in four lines: the run's number and timer (with a tick once
  cleared), your gold per hour this session against your average, the run's gold and
  your last boss split against your best, and a bar of where the run's gold came from
  (hover it for each source and the vendor-only total). Icon buttons reset the
  instance, open the window and open settings. It takes your faction's colours, counts
  gold up as it lands, floats a "+12g" chip in the source's colour, flashes a new split
  green or red, and pops up good drops under the panel. `/mf mini` is gone; `/mf full`
  opens the window.
- A new window in your theme's colours replaces History (`/mf full`, `/mf history` or
  the panel's window button). Pick a session, or all time, at the top; five tabs show
  it: Overview (gold per hour, gold, clears, time inside and gathering as tiles, this
  run against your fastest, and a bar per run with the richest marked), Sources (each
  source's share, gold per run and per hour, and what each is worth; click a row for
  its bosses, mobs or materials), Loot (the most valuable items and how each was
  priced, the quality of everything looted, and cash in hand), Runs (each run's splits,
  gold and deaths, the fastest marked) and Records (your all-time bests). Share to chat
  puts a summary in the chat box for you to send; Start new session ends this one.
  Escape closes it.
- First proof of concept: a run starts when you walk into Maraudon. Tracks the run timer,
  boss kill splits and fight lengths, looted coin, the vendor value of looted items, real
  vendor sales, extra mobs looted, pulls, time in combat and deaths.
- Settings gain a theme choice (Auto follows your faction, or Maraudon Crystal, Horde,
  Alliance), reduce motion, lock the panel, click-through, drop pop-ups and a crest
  shimmer. `/mf reset` resets the instance, like the panel's reset button.
- Mining is tracked as its own income source, next to Skinning and Herbalism (the herb row is now named Herbalism).
- On-screen tracker panel (`/mf`) with the current run and the session's gold per hour.
- Reports in chat: `/mf stats`, `/mf session`, `/mf runs`, `/mf bosses`, `/mf mobs`,
  `/mf loot`.
- `/mf route` sets which bosses make a full clear (Gizlock, Rotgrip and Princess
  Theradras by default).
- A run's timer stops when the last boss on your route dies. What you do afterwards
  (herbing, looting, vendoring, the bank alt) counts towards the session and your gold
  per hour, not the run time.
- Each boss's fight is timed on its own, so pulling Rotgrip into Gizlock times both.
- Panel buttons: History (every session, click one for its runs), New session, and
  Reset instance.
- Sounds: a soft ping when party lead lands on you outside the instance (time to
  reset), a coin dropping for a drop worth 1s or more, a cash-register cha-ching for
  2g or more, and a choir for an epic. `/mf sound` turns them off, `/mf sound test`
  plays them.
- With Auctionator installed, a drop you can sell is valued at its auction price when
  that beats the vendor, so a valuable green or recipe gets the cha-ching too. Vendor
  gold and auction-price gold are shown side by side.
- Auction prices are valued after the 5% auction house cut, and soulbound or quest items
  always count at their vendor price.
- Skins and herbs are tallied by name, per run and in `/mf loot`.
- Optional: destroy the grey items you loot in Maraudon as you go, or with the Destroy
  greys now button (`/mf junk`). Off by default; only greys looted there are touched.
- Settings window (the cog on the panel, or `/mf config`): sounds and their gold
  cut-offs, which bosses make a full clear, and the panel options.
- Gold is broken down into Bosses, Mobs, your professions (Skinning, Herbs) and raw
  gold picked up. Each shows its vendor and auction value, its share of the run, and
  for the session its average per run and what it adds to your gold per hour. On the
  panel and in `/mf stats`. Only professions you use are listed.
- The panel has a small view (run number, run time and gold, session runs, time and
  gold) and a detailed one. The More / Less button on the panel switches between them
  (`/mf mini`, `/mf full`). It starts small.
