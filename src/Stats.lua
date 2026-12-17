local _, ns = ...

-- Totals and averages over the saved runs. No game calls (spec/Stats_spec.lua).

local Stats = {}
ns.Stats = Stats

local Run = ns.Run

local function RunEnd(run, now)
	return run.startAt + Run.Duration(run, now)
end

-- Every run in `db`, the open one included, oldest first. With `sessionID`,
-- only that session's runs.
function Stats.Runs(db, sessionID)
	local list = {}
	for _, run in ipairs(db.runs) do
		if not sessionID or run.session == sessionID then
			list[#list + 1] = run
		end
	end
	local open = db.open
	if open and (not sessionID or open.session == sessionID) then
		list[#list + 1] = open
	end
	return list
end

-- Returns a table of totals:
--   runs, clears, gold, coin, itemValue, vendored, spent, itemCount
--   inside (seconds spent in the instance), elapsed (seconds of the sessions,
--   vendor trips and resets included), perHour (gold over elapsed), insidePerHour
--   bestClear / bestClearRun, avgClear, lastClear, avgDuration, avgCycle
--   trashTotal, pulls, combat, deaths
--   bosses[id] = { name, kills, sumAt, bestAt, fights, sumFight, bestFight }
--   trash[npcID] = corpses looted, items[itemID] = { name, quality, count, value }
function Stats.Compute(db, now, sessionID)
	local s = {
		runs = 0, clears = 0,
		gold = 0, coin = 0, itemValue = 0, vendored = 0, spent = 0, itemCount = 0,
		inside = 0, elapsed = 0,
		trashTotal = 0, pulls = 0, combat = 0, deaths = 0,
		bosses = {}, trash = {}, items = {}, quality = {},
	}
	local sumClear, cycles, sumCycle = 0, 0, 0
	local spans, previous = {}, nil

	for _, run in ipairs(Stats.Runs(db, sessionID)) do
		s.runs = s.runs + 1
		s.gold = s.gold + Run.Gold(run)
		s.coin = s.coin + run.coin
		s.itemValue = s.itemValue + run.itemValue
		s.vendored = s.vendored + run.vendored
		s.spent = s.spent + run.spent
		s.itemCount = s.itemCount + run.itemCount
		s.inside = s.inside + Run.Duration(run, now)
		s.trashTotal = s.trashTotal + run.trashTotal
		s.pulls = s.pulls + run.pulls
		s.combat = s.combat + run.combat
		s.deaths = s.deaths + run.deaths

		if run.clearAt then
			s.clears = s.clears + 1
			sumClear = sumClear + run.clearAt
			s.lastClear = run.clearAt
			if not s.bestClear or run.clearAt < s.bestClear then
				s.bestClear, s.bestClearRun = run.clearAt, run.id
			end
		end

		if previous and previous.session == run.session then
			cycles = cycles + 1
			sumCycle = sumCycle + (run.startAt - previous.startAt)
		end
		previous = run

		local span = spans[run.session]
		local stop = RunEnd(run, now)
		if not span then
			spans[run.session] = { from = run.startAt, to = stop }
		else
			span.from = math.min(span.from, run.startAt)
			span.to = math.max(span.to, stop)
		end

		for _, kill in ipairs(run.kills) do
			local boss = s.bosses[kill.id]
			if not boss then
				boss = { name = kill.name, kills = 0, sumAt = 0, fights = 0, sumFight = 0 }
				s.bosses[kill.id] = boss
			end
			boss.kills = boss.kills + 1
			boss.sumAt = boss.sumAt + kill.at
			if not boss.bestAt or kill.at < boss.bestAt then
				boss.bestAt = kill.at
			end
			if kill.fight then
				boss.fights = boss.fights + 1
				boss.sumFight = boss.sumFight + kill.fight
				if not boss.bestFight or kill.fight < boss.bestFight then
					boss.bestFight = kill.fight
				end
			end
		end

		for npc, count in pairs(run.trash) do
			s.trash[npc] = (s.trash[npc] or 0) + count
		end
		for quality, count in pairs(run.quality) do
			s.quality[quality] = (s.quality[quality] or 0) + count
		end
		for _, item in ipairs(run.items) do
			local key = item.id or item.name
			local entry = s.items[key]
			if not entry then
				entry = { name = item.name, quality = item.quality, count = 0, value = item.value }
				s.items[key] = entry
			end
			entry.count = entry.count + item.count
		end
	end

	-- The session being played keeps running until its next run starts: the
	-- vendor trip and the reset are part of what an hour of farming costs.
	local live = db.session and db.lastAt and now - db.lastAt <= Run.SESSION_GAP and spans[db.session.id]
	if live then
		live.to = math.max(live.to, now)
	end
	for _, span in pairs(spans) do
		s.elapsed = s.elapsed + (span.to - span.from)
	end

	if s.clears > 0 then
		s.avgClear = sumClear / s.clears
	end
	if s.runs > 0 then
		s.avgDuration = s.inside / s.runs
		s.avgGold = s.gold / s.runs
		s.avgTrash = s.trashTotal / s.runs
	end
	if cycles > 0 then
		s.avgCycle = sumCycle / cycles
	end
	if s.elapsed > 0 then
		s.perHour = s.gold / s.elapsed * 3600
	end
	if s.inside > 0 then
		s.insidePerHour = s.gold / s.inside * 3600
	end
	return s
end
