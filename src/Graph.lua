local _, ns = ...

-- The model behind the gold-per-run graph: which points to draw and the average
-- line. No game calls (spec/Graph_spec.lua).
--
-- A graph with a point per run is unreadable once there are dozens of runs, so
-- runs are grouped on a ladder of units until the group count fits MAX_POINTS:
-- a run each, then (for one session) an hour, or (for all time) a session, a day,
-- a week, a month. If even the last rung is too many it is used anyway. The mini
-- panel graph never groups: it shows single runs, the last PANEL_RUNS unless asked
-- for all of them.
--
-- The average leaves out the open run: it is unfinished, so its gold so far would
-- drag the line down and the line is what the open run is judged against.

local Graph = {}
ns.Graph = Graph

local Run, Stats = ns.Run, ns.Stats

Graph.MAX_POINTS = 20
Graph.PANEL_RUNS = 12

-- WoW has `date` and `time`; the tests run under plain Lua, which has os.*.
local D = date or os.date
local Time = time or os.time

-- 00:00 local on the Monday of `t`'s week (weeks start on Monday).
function Graph.Monday(t)
	local d = D("*t", t)
	local back = (d.wday + 5) % 7 -- wday 1 is Sunday
	return Time({ year = d.year, month = d.month, day = d.day - back, hour = 0 })
end

local KEYS = {
	run = function(run) return run.id end,
	session = function(run) return run.session end,
	hour = function(run) return D("%Y-%m-%d %H", run.startAt) end,
	day = function(run) return D("%Y-%m-%d", run.startAt) end,
	week = function(run) return Graph.Monday(run.startAt) end,
	month = function(run) return D("%Y-%m", run.startAt) end,
}

local LADDER_SESSION = { "run", "hour" }
local LADDER_ALL = { "run", "session", "day", "week", "month" }

-- `runs` (oldest first) as points of `unit`, in time order.
local function Group(runs, unit, open)
	local key = KEYS[unit]
	local points, byKey = {}, {}
	for i, run in ipairs(runs) do
		local k = key(run)
		local point = byKey[k]
		if not point then
			point = { key = k, at = run.startAt, value = 0, n = 0, open = false, runs = {} }
			byKey[k] = point
			points[#points + 1] = point
		end
		point.n = point.n + 1
		point.runs[point.n] = run
		point.value = point.value + Run.Market(run)
		if run == open then
			point.open = true
		end
		if unit == "run" then
			point.index = i
		end
	end
	for _, point in ipairs(points) do
		point.value = point.value / point.n
	end
	return points
end

-- opts: session (id, or nil for all time), panel (single runs, the last
-- PANEL_RUNS), all (the panel shows every run).
-- Returns { unit, avg (copper per closed run, or nil), avgRuns, points = { { key,
-- at, value, n, open, runs, index } } }; `index` is the run's place in the scope,
-- 1-based, and only set when the unit is "run".
function Graph.Points(db, _, opts)
	opts = opts or {}
	local runs = Stats.Runs(db, opts.session)
	local model = { unit = "run", avgRuns = 0, points = {} }

	local sum = 0
	for _, run in ipairs(runs) do
		if run ~= db.open then
			sum = sum + Run.Market(run)
			model.avgRuns = model.avgRuns + 1
		end
	end
	if model.avgRuns > 0 then
		model.avg = sum / model.avgRuns
	end

	if opts.panel then
		model.points = Group(runs, "run", db.open)
		if not opts.all and #model.points > Graph.PANEL_RUNS then
			local from = #model.points - Graph.PANEL_RUNS
			local last = {}
			for i = 1, Graph.PANEL_RUNS do
				last[i] = model.points[from + i]
			end
			model.points = last
		end
		return model
	end

	local ladder = opts.session and LADDER_SESSION or LADDER_ALL
	for i, unit in ipairs(ladder) do
		model.unit = unit
		model.points = Group(runs, unit, db.open)
		if #model.points <= Graph.MAX_POINTS or i == #ladder then
			break
		end
	end
	return model
end
