local _, ns = ...

-- Turns what the game reports into calls on the run model (src/Run.lua).
--
-- This client blocks the combat log, so nothing here reads it:
--   * boss kills come from ENCOUNTER_END / BOSS_KILL, with looting the boss's
--     corpse as a fallback (Meshlok has no encounter events);
--   * "mobs dragged along" is the number of non-boss corpses looted. A mob that
--     dropped nothing, or was never looted, is not counted;
--   * gold is the change in the player's money, sorted by where it happened.
-- None of this has been confirmed against a real run yet; /mf debug prints each
-- event as it is handled.

local Run, Data = ns.Run, ns.Data

local Tracker = {}
ns.Tracker = Tracker

local lastMoney      -- nil until there is a baseline, so logging in is not a gain
local atMerchant = false

local function Char()
	return ns.Call(UnitName, "player")
end

local function Changed()
	if ns.UI then
		ns.UI.Refresh()
	end
end

--------------------------------------------------------------------------
-- Where the player is
--------------------------------------------------------------------------

local function InMaraudon()
	local ok, name, kind, _, _, _, _, _, instanceID = pcall(GetInstanceInfo)
	if not ok then
		return false
	end
	instanceID, kind, name = ns.Plain(instanceID), ns.Plain(kind), ns.Plain(name)
	if instanceID == Data.instanceID and kind ~= "none" then
		if type(name) == "string" and name ~= "" then
			ns.db.instanceName = name
		end
		return true
	end
	return false
end

local function Announce(closed)
	if not closed then
		return
	end
	local line = string.format("Run #%d: %s in %s", closed.id, ns.Money(Run.Gold(closed)),
		ns.Duration(Run.Duration(closed, closed.endAt)))
	if closed.clearAt then
		line = line .. ", cleared at " .. ns.Duration(closed.clearAt)
	end
	ns.Print(line .. ".")
end

function Tracker.CheckZone()
	local db = ns.db
	local now = ns.Now()
	if InMaraudon() then
		local ghost = ns.Call(UnitIsDeadOrGhost, "player") == true
		local run, what, closed = Run.Enter(db, now, Char(), ghost)
		if what ~= "same" then
			ns.Debug("enter", what, "run", run.id)
			Announce(closed)
			if what == "new" then
				ns.Print("Run #" .. run.id .. " started.")
				if ns.UI and db.hud.auto then
					ns.UI.Show()
				end
			end
		end
	elseif Run.Leave(db, now) then
		ns.Debug("left the instance")
	end
	Changed()
end

--------------------------------------------------------------------------
-- Bosses
--------------------------------------------------------------------------

local function BossKilled(bossID, name, soft)
	local db = ns.db
	local run, kill, closed = Run.BossKill(db, ns.Now(), bossID, name, db.route, soft)
	Announce(closed)
	if not kill then
		return
	end
	ns.Debug("boss kill", name, ns.Duration(kill.at), soft and "(from loot)" or "")
	if run.clearAt == kill.at then
		local best
		for _, other in ipairs(db.runs) do
			if other.clearAt and (not best or other.clearAt < best) then
				best = other.clearAt
			end
		end
		local line = "Run #" .. run.id .. " cleared in " .. ns.Duration(run.clearAt)
		if best and run.clearAt < best then
			line = line .. " - new best (was " .. ns.Duration(best) .. ")"
		elseif best then
			line = line .. " (best " .. ns.Duration(best) .. ")"
		end
		ns.Print(line .. ".")
	end
	Changed()
end

local function OnEncounterStart(encounterID, name)
	encounterID, name = ns.Plain(encounterID), ns.Plain(name)
	local bossID = Data.Boss(encounterID, name)
	if not bossID then
		return
	end
	local _, closed = Run.BossStart(ns.db, ns.Now(), bossID)
	Announce(closed)
	ns.Debug("encounter start", name)
	Changed()
end

local function OnEncounterEnd(encounterID, name, _, _, success)
	encounterID, name, success = ns.Plain(encounterID), ns.Plain(name), ns.Plain(success)
	if success ~= 1 and success ~= true then
		return
	end
	local bossID = Data.Boss(encounterID, name)
	if bossID then
		BossKilled(bossID, Data.bosses[bossID])
	end
end

local function OnBossKill(encounterID, name)
	encounterID, name = ns.Plain(encounterID), ns.Plain(name)
	local bossID = Data.Boss(encounterID, name)
	if bossID then
		BossKilled(bossID, Data.bosses[bossID])
	end
end

--------------------------------------------------------------------------
-- Loot
--------------------------------------------------------------------------

local GetItem = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local function RecordItem(link, count, retried)
	local ok, name, _, quality, _, _, _, _, _, _, _, price = pcall(GetItem, link)
	name, quality, price = ns.Plain(name), ns.Plain(quality), ns.Plain(price)
	if (not ok or not name) and not retried then
		-- Not in the client's item cache yet; it will be a moment after looting.
		ns.After(1, function()
			RecordItem(link, count, true)
		end)
		return
	end
	Run.Loot(ns.db, ns.Now(), {
		id = ns.ItemID(link),
		name = name or link:match("%[(.-)%]") or "?",
		quality = type(quality) == "number" and quality or 1,
		count = count,
		value = type(price) == "number" and price or 0,
	})
	ns.Debug("loot", name, "x" .. count, ns.Coins((price or 0) * count))
	Changed()
end

local function OnLootMessage(text)
	text = ns.Plain(text)
	if type(text) ~= "string" or not (ns.db.open and ns.db.open.inside) then
		return
	end
	local link, count = ns.ParseLoot(text, LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_SELF)
	if link and link:find("item:", 1, true) then
		RecordItem(link, count)
	end
end

-- The corpses the open loot window is for. One loot window covers every corpse
-- in reach, and one slot can come from several of them.
local function OnLootOpened()
	local db = ns.db
	if not (db.open and db.open.inside) or not GetLootSourceInfo then
		return
	end
	local corpses = {}
	local slots = ns.Call(GetNumLootItems) or 0
	for slot = 1, slots do
		local sources = { pcall(GetLootSourceInfo, slot) }
		if sources[1] then
			for i = 2, #sources, 2 do
				local guid = ns.Plain(sources[i])
				local npc = ns.NpcID(guid)
				if npc then
					corpses[#corpses + 1] = { guid = guid, npc = npc }
				end
			end
		end
	end
	local added, bossIDs = Run.Corpses(db, ns.Now(), corpses, Data.bosses)
	for _, bossID in ipairs(bossIDs) do
		BossKilled(bossID, Data.bosses[bossID], true)
	end
	if added > 0 then
		ns.Debug("looted", added, "trash corpse(s)")
		Changed()
	end
end

-- Remember what the trash is called, so /mf mobs can show names. Only a unit
-- the player points at tells us; a corpse GUID alone has no name.
local function LearnName(unit)
	local db = ns.db
	if not (db.open and db.open.inside) then
		return
	end
	local npc = ns.NpcID(ns.Call(UnitGUID, unit))
	local name = ns.Call(UnitName, unit)
	if npc and type(name) == "string" and name ~= "" then
		db.npcNames[npc] = name
	end
end

--------------------------------------------------------------------------
-- Money
--------------------------------------------------------------------------

local function OnMoney()
	local money = ns.Call(GetMoney)
	if type(money) ~= "number" then
		return
	end
	if lastMoney then
		local delta = money - lastMoney
		if Run.Money(ns.db, ns.Now(), delta, atMerchant) then
			ns.Debug(atMerchant and "merchant" or "coin", ns.Coins(delta))
			Changed()
		end
	end
	lastMoney = money
end

--------------------------------------------------------------------------
-- Wiring
--------------------------------------------------------------------------

function Tracker.Start()
	ns.On("PLAYER_ENTERING_WORLD", function()
		lastMoney = ns.Call(GetMoney) or lastMoney
		Tracker.CheckZone()
		-- The instance id is not always ready on the first frame of a load screen.
		ns.After(2, Tracker.CheckZone)
	end)
	ns.On("ZONE_CHANGED_NEW_AREA", Tracker.CheckZone)

	ns.On("CHAT_MSG_SYSTEM", function(text)
		text = ns.Plain(text)
		local instance = ns.MatchFormat(text, INSTANCE_RESET_SUCCESS)
		if instance and (not ns.db.instanceName or instance == ns.db.instanceName) then
			Run.Reset(ns.db)
			ns.Debug("reset seen:", instance)
		end
	end)

	ns.On("ENCOUNTER_START", OnEncounterStart)
	ns.On("ENCOUNTER_END", OnEncounterEnd)
	ns.On("BOSS_KILL", OnBossKill)

	ns.On("CHAT_MSG_LOOT", OnLootMessage)
	ns.On("LOOT_OPENED", OnLootOpened)
	ns.On("UPDATE_MOUSEOVER_UNIT", function()
		LearnName("mouseover")
	end)
	ns.On("PLAYER_TARGET_CHANGED", function()
		LearnName("target")
	end)

	ns.On("PLAYER_MONEY", OnMoney)
	local visits = 0
	ns.On("MERCHANT_SHOW", function()
		visits = visits + 1
		atMerchant = true
	end)
	ns.On("MERCHANT_CLOSED", function()
		-- The money for the last sale can land just after the window closes.
		local visit = visits
		ns.After(0.5, function()
			if visit == visits then
				atMerchant = false
			end
		end)
	end)

	ns.On("PLAYER_REGEN_DISABLED", function()
		Run.CombatStart(ns.db, ns.Now())
	end)
	ns.On("PLAYER_REGEN_ENABLED", function()
		Run.CombatEnd(ns.db, ns.Now())
		Changed()
	end)
	ns.On("PLAYER_DEAD", function()
		Run.Death(ns.db, ns.Now())
		Changed()
	end)
end
