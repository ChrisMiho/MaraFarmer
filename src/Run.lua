local _, ns = ...

-- The run model. No game calls in this file: every function takes the saved
-- table (`db`) and the time, so it can be unit-tested (spec/Run_spec.lua).
--
-- A run starts when the player walks into Maraudon and stays "open" after they
-- walk out, so the vendor trip afterwards is still credited to it. It is closed
-- when the next run starts. Nothing tells a party member that the instance was
-- reset, so a new run is recognised by any of:
--   * the "<instance> has been reset" message, when the client shows it;
--   * walking back in alive after at least one boss kill (walking in as a ghost
--     is a corpse run, and resumes the same run);
--   * a boss dying that this run has already killed (the run is split at the
--     last time the player entered).
--
-- db.open      the open run, or nil
-- db.runs      closed runs, oldest first
-- db.session   { id, startAt }: runs less than SESSION_GAP apart share a session
-- db.lastAt    when anything was last recorded
--
-- A run: id, session, char, startAt, endAt, exitAt, lastEntryAt, lastAt, inside,
-- entries, kills = { { id, name, at, fight } } (at = seconds after startAt),
-- clearAt (seconds to the last route boss), coin (looted money), itemValue
-- (vendor price of looted items), vendored / spent (real money at a merchant),
-- itemCount, quality = { [quality] = count }, items = { blue-or-better drops },
-- trash = { [npcID] = corpses looted }, trashTotal, pulls, combat, deaths.

local Run = {}
ns.Run = Run

Run.SESSION_GAP = 30 * 60 -- a longer pause than this starts a new session
Run.STALE = 30 * 60       -- an open run untouched for this long is closed
Run.DUPLICATE = 20        -- two kill reports for one boss inside this are one kill
Run.KEEP_QUALITY = 3      -- item quality (rare) from which single drops are listed

local function Touch(db, now)
	db.lastAt = now
	if db.open then
		db.open.lastAt = now
	end
end

function Run.Gold(run)
	return (run.coin or 0) + (run.itemValue or 0)
end

-- Seconds from walking in to walking out (or to `now` while still inside).
function Run.Duration(run, now)
	local stop = run.endAt or (run.inside and now) or run.exitAt or run.lastAt or run.startAt
	return math.max(0, stop - run.startAt)
end

function Run.Killed(run, bossID)
	for i = #run.kills, 1, -1 do
		if run.kills[i].id == bossID then
			return run.kills[i]
		end
	end
	return nil
end

local function Start(db, now, char)
	if not db.session or not db.lastAt or now - db.lastAt > Run.SESSION_GAP then
		db.sessionSeq = (db.sessionSeq or 0) + 1
		db.session = { id = db.sessionSeq, startAt = now }
	end
	db.runSeq = (db.runSeq or 0) + 1
	db.resetSeen = nil
	db.open = {
		id = db.runSeq,
		session = db.session.id,
		char = char,
		startAt = now,
		lastEntryAt = now,
		lastAt = now,
		inside = true,
		entries = 1,
		kills = {},
		coin = 0,
		itemValue = 0,
		vendored = 0,
		spent = 0,
		itemCount = 0,
		quality = {},
		items = {},
		trash = {},
		trashTotal = 0,
		pulls = 0,
		combat = 0,
		deaths = 0,
	}
	return db.open
end

-- Closes the open run and files it. A run in which nothing happened (walked in
-- and out) is dropped. Returns the filed run, or nil.
function Run.Finish(db, endAt)
	local run = db.open
	if not run then
		return nil
	end
	db.open = nil
	run.endAt = endAt or (not run.inside and run.exitAt) or run.lastAt
	if run.combatSince then
		run.combat = run.combat + math.max(0, run.endAt - run.combatSince)
	end
	run.inside, run.seen, run.combatSince, run.fight = nil, nil, nil, nil
	if #run.kills == 0 and Run.Gold(run) == 0 then
		return nil
	end
	db.runs[#db.runs + 1] = run
	return run
end

-- Closes an open run nobody has touched for a long time (logged out mid-run).
function Run.CloseStale(db, now)
	local run = db.open
	if run and now - (run.lastAt or run.startAt) > Run.STALE then
		return Run.Finish(db)
	end
	return nil
end

-- The player is inside Maraudon. Returns the run, what happened ("same",
-- "resume" or "new") and the run that was closed to make room, if any.
function Run.Enter(db, now, char, ghost)
	local run = db.open
	if run and run.inside then
		Touch(db, now)
		return run, "same"
	end
	local closed
	if run then
		local fresh = db.resetSeen
			or (#run.kills > 0 and not ghost)
			or now - (run.lastAt or run.startAt) > Run.STALE
		if not fresh then
			run.inside = true
			run.lastEntryAt = now
			run.entries = run.entries + 1
			Touch(db, now)
			return run, "resume"
		end
		closed = Run.Finish(db)
	end
	run = Start(db, now, char)
	Touch(db, now)
	return run, "new", closed
end

function Run.Leave(db, now)
	local run = db.open
	if not run or not run.inside then
		return nil
	end
	if run.combatSince then
		run.combat = run.combat + math.max(0, now - run.combatSince)
		run.combatSince = nil
	end
	run.inside = false
	run.exitAt = now
	run.fight = nil
	Touch(db, now)
	return run
end

-- The instance was reset: the next time the player walks in is a new run.
function Run.Reset(db)
	if db.open and not db.open.inside then
		db.resetSeen = true
	end
end

-- A boss this run already killed is up again: the instance was reset without
-- us noticing. Close the run and start the next one from the last entry.
local function Split(db, now)
	local old = db.open
	local last = old.kills[#old.kills]
	local startAt = old.lastEntryAt
	if startAt <= old.startAt + last.at then
		startAt = now -- never left since that kill; best guess is "just now"
	end
	local endAt = (old.exitAt and old.exitAt <= startAt) and old.exitAt or startAt
	local closed = Run.Finish(db, endAt)
	local run = Start(db, startAt, old.char)
	Touch(db, now)
	return run, closed
end

function Run.BossStart(db, now, bossID)
	local run = db.open
	if not run or not run.inside then
		return nil
	end
	local closed
	local kill = Run.Killed(run, bossID)
	if kill and now - (run.startAt + kill.at) > Run.DUPLICATE then
		run, closed = Split(db, now)
	end
	run.fight = { id = bossID, at = now }
	Touch(db, now)
	return run, closed
end

-- Records a boss kill. `soft` kills come from looting the corpse, which can be
-- long after the kill, so they never count as a second kill. Returns the run,
-- the kill (nil when it was a repeat report), and a run closed by a split.
function Run.BossKill(db, now, bossID, name, route, soft)
	local run = db.open
	if not run or not run.inside then
		return nil
	end
	local closed
	local kill = Run.Killed(run, bossID)
	if kill then
		if soft or now - (run.startAt + kill.at) <= Run.DUPLICATE then
			return run, nil
		end
		run, closed = Split(db, now)
	end
	kill = { id = bossID, name = name, at = now - run.startAt }
	if run.fight and run.fight.id == bossID then
		kill.fight = now - run.fight.at
	end
	run.fight = nil
	run.kills[#run.kills + 1] = kill
	if not run.clearAt and route and next(route) then
		local cleared = true
		for id in pairs(route) do
			if not Run.Killed(run, id) then
				cleared = false
				break
			end
		end
		if cleared then
			run.clearAt = kill.at
		end
	end
	Touch(db, now)
	return run, kill, closed
end

-- item = { id, name, quality, count, value } with value = vendor price of one.
function Run.Loot(db, now, item)
	local run = db.open
	if not run or not run.inside then
		return nil
	end
	local count = item.count or 1
	local quality = item.quality or 1
	run.itemCount = run.itemCount + count
	run.itemValue = run.itemValue + (item.value or 0) * count
	run.quality[quality] = (run.quality[quality] or 0) + count
	if quality >= Run.KEEP_QUALITY then
		run.items[#run.items + 1] = {
			id = item.id, name = item.name, quality = quality, count = count, value = item.value or 0,
		}
	end
	Touch(db, now)
	return run
end

-- The player's money changed by `delta` copper. At a merchant it is a sale
-- (or a repair bill); inside the instance a gain is looted coin. Anything else
-- (mail, trades, the auction house) is not the farm's doing and is ignored.
function Run.Money(db, now, delta, atMerchant)
	local run = db.open
	if not run or delta == 0 then
		return nil
	end
	if atMerchant then
		if delta > 0 then
			run.vendored = run.vendored + delta
		else
			run.spent = run.spent - delta
		end
	elseif run.inside and delta > 0 then
		run.coin = run.coin + delta
	else
		return nil
	end
	Touch(db, now)
	return run
end

-- corpses = { { guid, npc } }: the creatures a loot window was opened on. Each
-- corpse counts once. Returns how many were new trash and a list of boss ids
-- among the new ones.
function Run.Corpses(db, now, corpses, bosses)
	local run = db.open
	if not run or not run.inside then
		return 0, {}
	end
	run.seen = run.seen or {}
	local added, bossIDs = 0, {}
	for _, corpse in ipairs(corpses) do
		if corpse.guid and corpse.npc and not run.seen[corpse.guid] then
			run.seen[corpse.guid] = true
			if bosses and bosses[corpse.npc] then
				bossIDs[#bossIDs + 1] = corpse.npc
			else
				run.trash[corpse.npc] = (run.trash[corpse.npc] or 0) + 1
				run.trashTotal = run.trashTotal + 1
				added = added + 1
			end
		end
	end
	if added > 0 then
		Touch(db, now)
	end
	return added, bossIDs
end

function Run.CombatStart(db, now)
	local run = db.open
	if run and run.inside and not run.combatSince then
		run.combatSince = now
		run.pulls = run.pulls + 1
		Touch(db, now)
	end
end

function Run.CombatEnd(db, now)
	local run = db.open
	if run and run.combatSince then
		run.combat = run.combat + math.max(0, now - run.combatSince)
		run.combatSince = nil
		Touch(db, now)
	end
end

function Run.Death(db, now)
	local run = db.open
	if run and run.inside then
		run.deaths = run.deaths + 1
		Touch(db, now)
	end
end
