local _, ns = ...

-- The game lets a character enter 5 new instances per rolling hour, and there is
-- no daily limit. This module counts them so the panel can say how many slots are
-- used and when the next one frees. It makes no game calls, so it is tested.
--
-- Maraudon entries come from the runs themselves: a run's `startAt` is one entry,
-- and a corpse-run re-entry resumes the same run, so it never adds one. Other
-- dungeons cannot be read from runs, so Tracker reports them through Note, and
-- they are kept in db.instances (entries older than two windows are pruned).
-- Blocks (the game refusing an entry) are kept in db.blocks for good: the run
-- that follows uses them to show how long the player waited.
local Lockout = {}
ns.Lockout = Lockout

Lockout.LIMIT = 5
Lockout.WINDOW = 3600
Lockout.RHYTHM = Lockout.WINDOW / Lockout.LIMIT -- one entry every 12 minutes
Lockout.BLOCK_MERGE = 60 -- blocked messages this close are the same block

local MARAUDON = "Maraudon"

local function List(db, key)
	if type(db[key]) ~= "table" then
		db[key] = {}
	end
	return db[key]
end

-- Every entry for a character as { at, name }, oldest first.
local function Collect(db, char)
	local list = {}
	for _, run in ipairs(ns.Stats.Runs(db)) do
		if run.char == char and run.startAt then
			list[#list + 1] = { at = run.startAt, name = MARAUDON }
		end
	end
	for _, entry in ipairs(List(db, "instances")) do
		if entry.char == char then
			list[#list + 1] = { at = entry.at, name = entry.name }
		end
	end
	table.sort(list, function(a, b) return a.at < b.at end)
	return list
end

function Lockout.Entries(db, char)
	local times = {}
	for i, entry in ipairs(Collect(db, char)) do
		times[i] = entry.at
	end
	return times
end

function Lockout.State(db, now, char)
	local slots = {}
	for _, entry in ipairs(Collect(db, char)) do
		local freesAt = entry.at + Lockout.WINDOW
		if freesAt > now and entry.at <= now then
			slots[#slots + 1] = { at = entry.at, freesAt = freesAt, name = entry.name }
		end
	end
	local used = #slots
	local capped = used >= Lockout.LIMIT
	return {
		used = used,
		capped = capped,
		nextAt = capped and slots[1].freesAt or nil,
		slots = slots,
	}
end

-- An entry into another dungeon. It counts when it is not the instance the
-- character was last in, or when a reset was seen for it since.
function Lockout.Note(db, now, char, name)
	local last = List(db, "lastInstance")
	if last[char] == name then
		return false
	end
	last[char] = name
	local instances = List(db, "instances")
	instances[#instances + 1] = { at = now, char = char, name = name }
	return true
end

-- The game said "<name> has been reset": the next entry is a new one.
function Lockout.Reset(db, name)
	local last = List(db, "lastInstance")
	for char, saved in pairs(last) do
		if saved == name then
			last[char] = nil
		end
	end
end

-- The game refused an entry. Messages close together are one block.
function Lockout.Block(db, now, char)
	local blocks = List(db, "blocks")
	for i = #blocks, 1, -1 do
		local block = blocks[i]
		if block.char == char then
			if now - block.at < Lockout.BLOCK_MERGE then
				return false
			end
			break
		end
	end
	blocks[#blocks + 1] = { at = now, char = char }
	return true
end

function Lockout.Prune(db, now)
	local instances = List(db, "instances")
	local kept = {}
	for _, entry in ipairs(instances) do
		if now - entry.at <= 2 * Lockout.WINDOW then
			kept[#kept + 1] = entry
		end
	end
	for i = #instances, 1, -1 do
		instances[i] = nil
	end
	for i, entry in ipairs(kept) do
		instances[i] = entry
	end
end
