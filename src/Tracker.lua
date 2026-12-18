local _, ns = ...

-- Turns what the game reports into calls on the run model (src/Run.lua).
--
-- This client blocks the combat log, so nothing here reads it:
--   * boss kills come from ENCOUNTER_END, which real runs showed to be prompt
--     and reliable for Gizlock, Rotgrip and Theradras. Looting a boss's corpse
--     is the fallback (Meshlok has no encounter events);
--   * "mobs dragged along" is the number of non-boss corpses looted, each
--     counted once. Three real runs showed that inside the instance the client
--     gives nil for the GUID and name of nameplate and mouseover units, so a
--     dead mob cannot be recognised by looking at it, and its name cannot be
--     learned: /mf mobs lists creature ids;
--   * gold is the change in the player's money, sorted by where it happened.
--   * entries into other dungeons, other dungeons' resets and the game's "too many
--     instances" message feed src/Lockout.lua (the hourly entry cap).
-- None of this has been confirmed against a real run yet; /mf debug prints each
-- event as it is handled.

local Run, Data = ns.Run, ns.Data

local Tracker = {}
ns.Tracker = Tracker

local lastMoney      -- nil until there is a baseline, so logging in is not a gain
local pool = ns.Source.New() -- what recent loot windows showed (src/Source.lua)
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

-- Whether the player is in Maraudon now (the settings' "you're here").
Tracker.InMaraudon = InMaraudon

local function Announce(closed)
	if not closed then
		return
	end
	local line = string.format("Run #%d: %s in %s", closed.id, ns.Money(Run.Gold(closed)),
		ns.Duration(Run.Time(closed, closed.endAt)))
	if not closed.clearAt then
		line = line .. " (not a full clear)"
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
	else
		if Run.Leave(db, now) then
			ns.Debug("left the instance")
		end
		-- Another dungeon counts against the hourly cap too (src/Lockout.lua).
		-- On the first frame of a load screen InMaraudon() can be false while the
		-- instance already reads as Maraudon: its run counts that entry, so skip it.
		local ok, name, kind, _, _, _, _, _, instanceID = pcall(GetInstanceInfo)
		if ok then
			name, kind, instanceID = ns.Plain(name), ns.Plain(kind), ns.Plain(instanceID)
			local maraudon = instanceID == Data.instanceID or name == (db.instanceName or "Maraudon")
			if (kind == "party" or kind == "raid") and not maraudon
				and type(name) == "string" and name ~= "" then
				local counted = ns.Lockout.Note(db, now, Char(), name)
				ns.Debug("instance entry", name, counted)
			end
		end
	end
	Changed()
end

--------------------------------------------------------------------------
-- Bosses
--------------------------------------------------------------------------

-- `via` is how the kill was noticed; kept on the kill so a late or missing
-- event can be told apart afterwards.
local function BossKilled(bossID, name, soft, via)
	local db = ns.db
	local run, kill, closed = Run.BossKill(db, ns.Now(), bossID, name, db.route, soft)
	Announce(closed)
	if not kill then
		return
	end
	kill.via = via
	ns.Debug("boss kill", name, ns.Duration(kill.at), "via", via)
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
	ns.Debug("ENCOUNTER_START", encounterID, name)
	local bossID = Data.Boss(encounterID, name)
	if not bossID then
		return
	end
	local _, closed = Run.BossStart(ns.db, ns.Now(), bossID)
	Announce(closed)
	Changed()
end

local function OnEncounterEnd(encounterID, name, _, _, success)
	encounterID, name, success = ns.Plain(encounterID), ns.Plain(name), ns.Plain(success)
	ns.Debug("ENCOUNTER_END", encounterID, name, "success", success)
	if success ~= 1 and success ~= true then
		return
	end
	local bossID = Data.Boss(encounterID, name)
	if bossID then
		BossKilled(bossID, Data.bosses[bossID], false, "encounter")
	end
end

local function OnBossKill(encounterID, name)
	encounterID, name = ns.Plain(encounterID), ns.Plain(name)
	ns.Debug("BOSS_KILL", encounterID, name)
	local bossID = Data.Boss(encounterID, name)
	if bossID then
		BossKilled(bossID, Data.bosses[bossID], false, "bosskill")
	end
end

--------------------------------------------------------------------------
-- Loot
--------------------------------------------------------------------------

local GetItem = (C_Item and C_Item.GetItemInfo) or GetItemInfo

-- What Auctionator last saw one of this item sell for, in copper, or nil:
-- nothing for an item that binds when picked up or belongs to a quest, when
-- the setting is off, or when Auctionator is absent or has no price.
function Tracker.AuctionPrice(link, bindType)
	if not ns.db.useAuction or bindType == 1 or bindType == 4 then
		return nil
	end
	local api = Auctionator and Auctionator.API and Auctionator.API.v1
	if type(api) ~= "table" or type(api.GetAuctionPriceByItemLink) ~= "function" then
		return nil
	end
	local ok, price = pcall(api.GetAuctionPriceByItemLink, "MaraFarmer", link)
	price = ok and ns.Plain(price)
	if type(price) == "number" and price > 0 then
		return price
	end
	return nil
end

-- Trade goods the player gathers. Ids are the item class / subclass the
-- client reports (7 = trade goods; 9 = herb, 6 = leather); the English type
-- names are a fallback in case this client numbers them differently.
-- The item's class says "leather" for more than skins: Deeprock Salt, which
-- mobs drop, is class 7 / 6 too, and was counted as a skin in a real run. So
-- gathering is recognised by the player's own cast instead: the first loot
-- window to open after a Skinning or Herb Gathering cast is that cast's, and
-- the items it shows are that kind (not whatever else is looted in the same
-- few seconds). Herbs are also taken by class, which has not been seen to
-- misfire.
local GATHER_WINDOW = 4                -- seconds after the cast its loot window opens in
local GATHER_KEEP = 10                 -- seconds that window's items wait for their loot lines
local gather = { at = 0, items = {} }

local function SpellName(spellID)
	local get = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
	local name = ns.Call(get, spellID)
	return type(name) == "string" and name or nil
end

local function OnSpellcast(unit, _, spellID)
	unit, spellID = ns.Plain(unit), ns.Plain(spellID)
	if unit ~= "player" or type(spellID) ~= "number" then
		return
	end
	local name = SpellName(spellID)
	local kind
	for _, entry in ipairs(Data.gathering) do
		if name and name == SpellName(entry.spell) then
			kind = entry.key
			break
		end
	end
	if not kind then
		return
	end
	gather.kind, gather.at, gather.waiting = kind, ns.Now(), true
	-- Remember that this character has the profession, so its row is shown
	-- even in a run where nothing has been gathered yet.
	local me = Char()
	if me then
		ns.db.profs[me] = ns.db.profs[me] or {}
		ns.db.profs[me][kind] = true
	end
	Run.Gathered(ns.db, ns.Now(), kind)
	ns.Debug("gathered", kind)
	Changed()
end

-- The loot window that just opened shows these item ids. If a gathering cast
-- is waiting for its window, this is it.
local function GatherWindow(itemIDs)
	local now = ns.Now()
	if not gather.waiting or #itemIDs == 0 then
		return
	end
	gather.waiting = false
	if now - gather.at > GATHER_WINDOW then
		return
	end
	for _, itemID in ipairs(itemIDs) do
		gather.items[itemID] = { kind = gather.kind, at = now }
	end
end

local function GatherKind(itemID, classID, subclassID, subType)
	local entry = itemID and gather.items[itemID]
	if entry then
		gather.items[itemID] = nil
		if ns.Now() - entry.at <= GATHER_KEEP then
			return entry.kind
		end
	end
	if (classID == 7 and subclassID == 9) or subType == "Herb" then
		return "herb"
	end
	return nil
end

local function RecordItem(link, count, retried, source, gathering)
	-- Claim the source now: by the time a retry runs, the loot window's
	-- contents may have expired.
	source = source or ns.Source.ClaimItem(pool, ns.Now(), ns.ItemID(link), count)
	local ok, name, _, quality, _, _, _, subType, _, _, _, price, classID, subclassID, bindType
		= pcall(GetItem, link)
	name, quality, price = ns.Plain(name), ns.Plain(quality), ns.Plain(price)
	subType = ns.Plain(subType)
	classID, subclassID, bindType = ns.Plain(classID), ns.Plain(subclassID), ns.Plain(bindType)
	-- false once decided "not gathered", so a retry does not ask again later
	if gathering == nil then
		gathering = GatherKind(ns.ItemID(link), classID, subclassID, subType) or false
	end
	if (not ok or not name) and not retried then
		-- Not in the client's item cache yet; it will be a moment after looting.
		ns.After(1, function()
			RecordItem(link, count, true, source, gathering)
		end)
		return
	end
	local item = {
		id = ns.ItemID(link),
		name = name or link:match("%[(.-)%]") or "?",
		quality = type(quality) == "number" and quality or 1,
		count = count,
		value = type(price) == "number" and price or 0,
		ah = Tracker.AuctionPrice(link, bindType),
		bind = bindType,
		kind = gathering or nil,
		source = source,
	}
	local run = Run.Loot(ns.db, ns.Now(), item)
	local worth = Run.Worth(item)
	if run and ns.UI then
		-- The bucket Run.Loot put it in: the gathering kind, else where it dropped.
		-- Protected: a drawing error must not cost the sound or the junk check below.
		ns.Protect(ns.UI.Gained, item.kind or item.source or "other", worth * count)
		if item.quality >= Run.KEEP_QUALITY or worth * count >= Run.KEEP_WORTH then
			ns.Protect(ns.UI.Drop, item, worth)
		end
	end
	ns.Debug("loot", item.name, "x" .. count, ns.Coins(item.value * count), "ah", tostring(item.ah),
		"class", tostring(classID), tostring(subclassID), "bind", tostring(bindType), tostring(item.kind), "from", source)
	local note = worth > item.value and " at auction" or nil
	if ns.Sound.Heard(item.source, item.kind) then
		ns.Sound.Drop(quality, worth * count, link, note)
	end
	if item.quality == 0 then
		ns.Junk.Note(item.id)
	end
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

-- Dead creatures, from the loot window or from a unit seen dead. Each GUID is
-- counted once per run however often it is reported.
function Tracker.Count(corpses, via)
	local added, bossIDs = Run.Corpses(ns.db, ns.Now(), corpses, Data.bosses)
	for _, bossID in ipairs(bossIDs) do
		BossKilled(bossID, Data.bosses[bossID], true, via)
	end
	if added > 0 then
		ns.Debug("counted", added, "extra mob(s) via", via)
		Changed()
	end
end

local oddGuids = 0

-- A GUID that is a string but not a creature we can read: note a few, so the
-- client's GUID format can be checked from the saved log.
local function NoteOdd(guid, where)
	if type(guid) == "string" and oddGuids < 5 and not guid:find("^Player") then
		oddGuids = oddGuids + 1
		ns.Debug("unreadable guid from", where, guid)
	end
end

-- The corpses the open loot window is for. One loot window covers every corpse
-- in reach, and one slot can come from several of them.
local function OnLootOpened()
	local db = ns.db
	if not (db.open and db.open.inside) or not GetLootSourceInfo then
		return
	end
	local corpses, shown = {}, {}
	local slots = ns.Call(GetNumLootItems) or 0
	local unread = 0
	for slot = 1, slots do
		-- A slot with no item link is the money.
		local entry = { item = ns.ItemID(ns.Call(GetLootSlotLink, slot)), sources = {} }
		local sources = { pcall(GetLootSourceInfo, slot) }
		if sources[1] then
			for i = 2, #sources, 2 do
				local guid = ns.Plain(sources[i])
				local npc = ns.NpcID(guid)
				if npc then
					corpses[#corpses + 1] = { guid = guid, npc = npc }
				else
					unread = unread + 1
					NoteOdd(guid, "loot")
				end
				if type(guid) == "string" then
					entry.sources[#entry.sources + 1] = { guid = guid, npc = npc, quantity = ns.Plain(sources[i + 1]) }
				end
			end
		else
			unread = unread + 1
		end
		shown[#shown + 1] = entry
	end
	ns.Source.Add(pool, ns.Now(), shown, Data.bosses)
	local itemIDs = {}
	for _, entry in ipairs(shown) do
		itemIDs[#itemIDs + 1] = entry.item
	end
	GatherWindow(itemIDs)
	if unread > 0 or (slots > 0 and #corpses == 0) then
		ns.Debug("loot window:", slots, "slot(s),", #corpses, "creature source(s),", unread, "unreadable")
	end
	Tracker.Count(corpses, "loot")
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
		local split
		if not atMerchant and delta > 0 and ns.db.open and ns.db.open.inside then
			split = ns.Source.ClaimCoin(pool, ns.Now(), delta)
		end
		if Run.Money(ns.db, ns.Now(), delta, atMerchant, split) then
			ns.Debug(atMerchant and "merchant" or "coin", ns.Coins(delta), split
				and ("boss " .. split.boss .. " mob " .. split.mob .. " other " .. split.other) or "")
			if not atMerchant and delta > 0 and ns.UI then
				ns.Protect(ns.UI.Gained, "coin", delta)
			end
			Changed()
		end
	end
	lastMoney = money
end

--------------------------------------------------------------------------
-- The panel's buttons
--------------------------------------------------------------------------

function Tracker.NewSession()
	local db = ns.db
	if not db.session then
		ns.Print("No session is running. One starts with your next run.")
		return
	end
	local s = ns.Stats.Compute(db, ns.Now(), db.session.id, { noLoot = true })
	Run.EndSession(db, ns.Now())
	-- Best of vendor and auction, as the screens show it; "est" when auction prices raised it.
	local est = s.market > s.gold and " est" or ""
	ns.Print(string.format("Session ended: %s in %s, %s%s, %s%s an hour. Your next run starts a new one.",
		ns.Count(s.runs, "run"), ns.Duration(s.elapsed), ns.Money(s.market), est,
		s.marketPerHour and ns.Money(s.marketPerHour) or "-", s.marketPerHour and est or ""))
	-- Still inside: the rest of this instance is the new session's first run.
	Tracker.CheckZone()
end

function Tracker.ResetInstance()
	if InMaraudon() then
		ns.Print("You are inside Maraudon. Leave first, then reset.")
		return
	end
	if type(ResetInstances) ~= "function" then
		ns.Print("This client does not let addons reset instances. Use your portrait menu.")
		return
	end
	-- The game answers in chat ("Maraudon has been reset"), which is also what
	-- tells the tracker that the next entry is a new run.
	if not pcall(ResetInstances) then
		ns.Print("The game refused the reset. Use your portrait menu.")
	end
end

--------------------------------------------------------------------------
-- Wiring
--------------------------------------------------------------------------

function Tracker.Start()
	ns.On("PLAYER_ENTERING_WORLD", function()
		lastMoney = ns.Call(GetMoney) or lastMoney
		ns.Sound.LeaderCheck(true)
		Tracker.CheckZone()
		-- The instance id is not always ready on the first frame of a load screen.
		ns.After(2, Tracker.CheckZone)
	end)
	ns.On("ZONE_CHANGED_NEW_AREA", Tracker.CheckZone)

	ns.On("CHAT_MSG_SYSTEM", function(text)
		text = ns.Plain(text)
		local instance = ns.MatchFormat(text, INSTANCE_RESET_SUCCESS)
		if instance then
			ns.Lockout.Reset(ns.db, instance)
		end
		if type(text) == "string" and type(TRANSFER_ABORT_TOO_MANY_INSTANCES) == "string"
			and TRANSFER_ABORT_TOO_MANY_INSTANCES ~= ""
			and text:find(TRANSFER_ABORT_TOO_MANY_INSTANCES, 1, true) then
			local isNew = ns.Lockout.Block(ns.db, ns.Now(), Char())
			ns.Debug("too many instances", isNew)
			Changed()
		end
		if instance and (not ns.db.instanceName or instance == ns.db.instanceName) then
			Run.Reset(ns.db)
			ns.Debug("reset seen:", instance)
		end
	end)

	ns.On("ENCOUNTER_START", OnEncounterStart)
	ns.On("ENCOUNTER_END", OnEncounterEnd)
	ns.On("BOSS_KILL", OnBossKill)

	ns.On("CHAT_MSG_LOOT", OnLootMessage)
	-- LOOT_READY as well: a fast-loot addon (Leatrix Plus) empties the window on
	-- LOOT_READY, so by LOOT_OPENED there is nothing left to read. Corpses are
	-- counted once by GUID, so hearing both is harmless.
	ns.On("LOOT_READY", OnLootOpened)
	ns.On("LOOT_OPENED", OnLootOpened)


	ns.On("UNIT_SPELLCAST_SUCCEEDED", OnSpellcast)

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

	-- Lead passing to the character that will reset. The first check only
	-- takes a baseline, so logging in as leader makes no sound.
	ns.On("PARTY_LEADER_CHANGED", function()
		ns.Sound.LeaderCheck()
	end)
	ns.On("GROUP_ROSTER_UPDATE", function()
		ns.Sound.LeaderCheck()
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
