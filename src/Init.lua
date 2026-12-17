local addonName, ns = ...

-- Saved data and the /mf command. Loaded last.

local Run, Stats, Data = ns.Run, ns.Stats, ns.Data

ns.defaults = {
	runs = {},
	npcNames = {},
	hud = { shown = true, auto = true, x = 380, y = 120 },
	debug = false,
	-- route is filled from Data.defaultRoute on first load; an emptied route is kept
}

local function ApplyDefaults(db, defaults)
	for key, value in pairs(defaults) do
		if type(value) == "table" then
			if type(db[key]) ~= "table" then
				db[key] = {}
			end
			ApplyDefaults(db[key], value)
		elseif db[key] == nil then
			db[key] = value
		end
	end
end

-- Until ADDON_LOADED swaps in the saved table, run on a copy of the defaults.
ns.db = {}
ApplyDefaults(ns.db, ns.defaults)

local function LoadSaved()
	if type(MaraFarmerDB) ~= "table" then
		MaraFarmerDB = {}
	end
	local db = MaraFarmerDB
	ApplyDefaults(db, ns.defaults)
	if type(db.route) ~= "table" then
		db.route = {}
		for id in pairs(Data.defaultRoute) do
			db.route[id] = true
		end
	end
	ns.db = db
	Run.CloseStale(db, ns.Now())
end

--------------------------------------------------------------------------
-- Reports
--------------------------------------------------------------------------

local function Sorted(map, value)
	local keys = {}
	for key in pairs(map) do
		keys[#keys + 1] = key
	end
	table.sort(keys, function(a, b)
		local va, vb = value(map[a]), value(map[b])
		if va ~= vb then
			return va > vb
		end
		return tostring(a) < tostring(b)
	end)
	return keys
end

local function PrintStats(sessionOnly)
	local db, now = ns.db, ns.Now()
	local s = Stats.Compute(db, now, sessionOnly and db.session and db.session.id or nil)
	if s.runs == 0 then
		ns.Print("No runs recorded yet. Walk into Maraudon to start one.")
		return
	end
	ns.Print((sessionOnly and "This session" or "All time") .. ": " .. s.runs .. " runs, "
		.. s.clears .. " full clears.")
	print("  Gold: " .. ns.Money(s.gold) .. " (coin " .. ns.Money(s.coin) .. ", items at vendor price "
		.. ns.Money(s.itemValue) .. "), " .. ns.Money(s.avgGold) .. " a run.")
	print("  Per hour: " .. (s.perHour and ns.Money(s.perHour) or "-") .. " over " .. ns.Duration(s.elapsed)
		.. " played; " .. (s.insidePerHour and ns.Money(s.insidePerHour) or "-")
		.. " counting only the " .. ns.Duration(s.inside) .. " inside.")
	print("  Actually sold to vendors: " .. ns.Money(s.vendored) .. ", spent there (repairs, reagents): "
		.. ns.Money(s.spent) .. ".")
	if s.bestClear then
		print("  Clear time: best " .. ns.Duration(s.bestClear) .. " (run #" .. s.bestClearRun .. "), average "
			.. ns.Duration(s.avgClear) .. ", last " .. ns.Duration(s.lastClear) .. ".")
	end
	print("  Average run " .. ns.Duration(s.avgDuration) .. " inside"
		.. (s.avgCycle and (", " .. ns.Duration(s.avgCycle) .. " from one entry to the next") or "") .. ".")
	print(string.format("  Extra mobs looted: %d (%.1f a run). Pulls: %d, in combat %s, deaths %d.",
		s.trashTotal, s.avgTrash, s.pulls, ns.Duration(s.combat), s.deaths))
end

local function PrintRuns(count)
	local runs = Stats.Runs(ns.db)
	if #runs == 0 then
		ns.Print("No runs recorded yet.")
		return
	end
	local now = ns.Now()
	ns.Print("Last " .. math.min(count, #runs) .. " of " .. #runs .. " runs:")
	for i = math.max(1, #runs - count + 1), #runs do
		local run = runs[i]
		print(string.format("  #%d  %s  %s  %s  %d bosses, %d extra mobs%s",
			run.id, date("%m-%d %H:%M", run.startAt), ns.Duration(Run.Duration(run, now)),
			ns.Money(Run.Gold(run)), #run.kills, run.trashTotal,
			run.clearAt and (", clear " .. ns.Duration(run.clearAt)) or ""))
	end
end

local function PrintBosses()
	local s = Stats.Compute(ns.db, ns.Now())
	if not next(s.bosses) then
		ns.Print("No boss kills recorded yet.")
		return
	end
	ns.Print("Bosses (time into the run when they died):")
	for _, id in ipairs(Sorted(s.bosses, function(boss) return boss.kills end)) do
		local boss = s.bosses[id]
		local line = string.format("  %s: %d kills, average %s, fastest %s", tostring(boss.name), boss.kills,
			ns.Duration(boss.sumAt / boss.kills), ns.Duration(boss.bestAt))
		if boss.fights > 0 then
			line = line .. string.format("; fight %s average, %s best",
				ns.Duration(boss.sumFight / boss.fights), ns.Duration(boss.bestFight))
		end
		print(line)
	end
end

local function PrintMobs()
	local s = Stats.Compute(ns.db, ns.Now())
	if s.trashTotal == 0 then
		ns.Print("No extra mobs looted yet.")
		return
	end
	ns.Print(string.format("Extra mobs looted: %d over %d runs (%.1f a run).", s.trashTotal, s.runs, s.avgTrash))
	for _, npc in ipairs(Sorted(s.trash, function(count) return count end)) do
		print(string.format("  %s: %d", ns.db.npcNames[npc] or ("NPC " .. npc), s.trash[npc]))
	end
end

local QUALITY = { [0] = "grey", "white", "green", "blue", "purple", "orange" }

local function PrintLoot()
	local s = Stats.Compute(ns.db, ns.Now())
	if s.itemCount == 0 then
		ns.Print("No loot recorded yet.")
		return
	end
	local parts = {}
	for quality = 0, 5 do
		if s.quality[quality] then
			parts[#parts + 1] = s.quality[quality] .. " " .. QUALITY[quality]
		end
	end
	ns.Print(s.itemCount .. " items looted over " .. s.runs .. " runs: " .. table.concat(parts, ", ") .. ".")
	for _, key in ipairs(Sorted(s.items, function(item) return item.count end)) do
		local item = s.items[key]
		print(string.format("  %s x%d (%s each at a vendor)", tostring(item.name), item.count, ns.Money(item.value)))
	end
end

local function Route(text)
	local db = ns.db
	if text ~= "" then
		local id = Data.Find(text)
		if not id then
			ns.Print("No Maraudon boss matches \"" .. text .. "\".")
			return
		end
		db.route[id] = not db.route[id] or nil
	end
	local names = {}
	for _, id in ipairs(Data.order) do
		if db.route[id] then
			names[#names + 1] = Data.bosses[id]
		end
	end
	ns.Print("A run counts as cleared after: " .. (#names > 0 and table.concat(names, ", ") or "(nothing)")
		.. ". Change with /mf route <boss name>.")
end

--------------------------------------------------------------------------
-- Slash command
--------------------------------------------------------------------------

local function Help()
	ns.Print("version " .. ns.Version())
	print("  /mf - show or hide the tracker panel")
	print("  /mf stats - all-time numbers;  /mf session - this session's")
	print("  /mf runs [n] - the last n runs (10 by default)")
	print("  /mf bosses,  /mf mobs,  /mf loot - the breakdowns")
	print("  /mf route [boss] - list, or add / remove, the bosses that make a full clear")
	print("  /mf end - close the current run now;  /mf pos - put the panel back")
	print("  /mf debug - print each tracked event;  /mf wipe confirm - delete all saved runs")
end

SLASH_MARAFARMER1 = "/mf"
SLASH_MARAFARMER2 = "/marafarmer"
SlashCmdList["MARAFARMER"] = function(msg)
	local command, rest = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
	local db = ns.db
	if command == "" then
		ns.UI.Toggle()
	elseif command == "stats" then
		PrintStats(false)
	elseif command == "session" then
		PrintStats(true)
	elseif command == "runs" then
		PrintRuns(tonumber(rest) or 10)
	elseif command == "bosses" then
		PrintBosses()
	elseif command == "mobs" then
		PrintMobs()
	elseif command == "loot" then
		PrintLoot()
	elseif command == "route" then
		Route(rest)
	elseif command == "end" then
		local closed = Run.Finish(db)
		ns.Print(closed and ("Run #" .. closed.id .. " closed.") or "No run with anything in it to close.")
		ns.Tracker.CheckZone()
	elseif command == "pos" then
		ns.UI.ResetPosition()
		ns.UI.Show()
	elseif command == "debug" then
		db.debug = not db.debug
		ns.Print("Debug notes " .. (db.debug and "on." or "off."))
		if db.debug and ns.missingEvents then
			ns.Print("Events this client refused: " .. table.concat(ns.missingEvents, ", "))
		end
	elseif command == "wipe" then
		if rest == "confirm" then
			db.runs, db.open, db.session, db.lastAt = {}, nil, nil, nil
			db.runSeq, db.sessionSeq, db.resetSeen = nil, nil, nil
			ns.Print("All saved runs deleted.")
			ns.Tracker.CheckZone()
		else
			ns.Print("This deletes every saved run. Type /mf wipe confirm to do it.")
		end
	else
		Help()
	end
	ns.UI.Refresh()
end

--------------------------------------------------------------------------
-- Start-up
--------------------------------------------------------------------------

ns.On("ADDON_LOADED", function(name)
	if name ~= addonName then
		return
	end
	LoadSaved()
	ns.Tracker.Start()
end)

ns.On("PLAYER_LOGIN", function()
	if ns.db.hud.shown then
		ns.UI.Show()
	end
	ns.Print("loaded. /mf shows the tracker, /mf help lists the commands.")
end)
