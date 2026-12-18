local _, ns = ...

-- Where loot came from: a boss, a mob, a pickpocketed mob, a box opened from the
-- bags, or something else (a chest, a node). No game calls (spec/Source_spec.lua).
--
-- The loot window names the source behind every slot, and how much of the slot
-- each source gave (one window can cover a boss and the mobs that died with
-- it). But the window is not the loot: the items and the money arrive a moment
-- later as separate events that say nothing about sources. So what the window
-- showed is kept in a short-lived pool, and each item or coin that arrives
-- claims its share from it. Anything that arrives with nothing to claim is
-- "other".
--
-- A source's kind comes from its GUID: a creature is a boss or a mob, an item
-- (Item-...) is a box, anything else (GameObject-...: chests, nodes) is other.
-- A pickpocket window is a living creature, so the caller says so (`kind`).

local Source = {}
ns.Source = Source

Source.WINDOW = 10 -- seconds a loot window's contents wait to be claimed
Source.KINDS = { "boss", "mob", "pick", "box", "other" }

local function Zero()
	local t = {}
	for _, kind in ipairs(Source.KINDS) do
		t[kind] = 0
	end
	return t
end

local function Total(t)
	local sum = 0
	for _, kind in ipairs(Source.KINDS) do
		sum = sum + (t[kind] or 0)
	end
	return sum
end

function Source.New()
	return { items = {}, coin = Zero(), seen = {} }
end

local function Expire(pool, now)
	for key, at in pairs(pool.seen) do
		if now - at > Source.WINDOW then
			pool.seen[key] = nil
		end
	end
	for itemID, entry in pairs(pool.items) do
		if now - entry.at > Source.WINDOW then
			pool.items[itemID] = nil
		end
	end
	if pool.coin.at and now - pool.coin.at > Source.WINDOW then
		pool.coin = Zero()
	end
end

-- The kind of one source: `kind` when the caller knows it (a pickpocket window),
-- else from its GUID and creature id.
function Source.Kind(guid, npc, bosses, kind)
	if kind then
		return kind
	end
	if npc then
		return (bosses and bosses[npc]) and "boss" or "mob"
	end
	if type(guid) == "string" and guid:find("^Item%-") then
		return "box"
	end
	return "other"
end

-- Adds what a loot window shows. slots = { { item = itemID or nil for money,
-- sources = { { guid, npc, quantity } } } }; `bosses` is keyed by creature id;
-- `kind`, when given, is the kind of every source in the window.
-- The same window is reported more than once (LOOT_READY, then LOOT_OPENED),
-- so each source's share of each slot is only taken the first time. `window`
-- (optional) names the window: a stack of boxes shares one GUID, so the next box
-- opened from it is a new window, not the same one reported again.
function Source.Add(pool, now, slots, bosses, kind, window)
	Expire(pool, now)
	for _, slot in ipairs(slots) do
		for _, from in ipairs(slot.sources) do
			local key = tostring(window or "") .. ":" .. tostring(from.guid) .. ":" .. tostring(slot.item or "coin")
			if from.guid and not pool.seen[key] then
				pool.seen[key] = now
				local which = Source.Kind(from.guid, from.npc, bosses, kind)
				local quantity = (type(from.quantity) == "number" and from.quantity > 0) and from.quantity or 1
				if slot.item then
					local entry = pool.items[slot.item] or Zero()
					entry[which] = entry[which] + quantity
					entry.at = now
					pool.items[slot.item] = entry
				else
					pool.coin[which] = pool.coin[which] + quantity
					pool.coin.at = now
				end
			end
		end
	end
end

-- Which kind of source `count` of an item just looted came from.
function Source.ClaimItem(pool, now, itemID, count)
	Expire(pool, now)
	local entry = itemID and pool.items[itemID]
	if not entry then
		return "other"
	end
	for _, kind in ipairs(Source.KINDS) do
		if entry[kind] > 0 then
			entry[kind] = math.max(0, entry[kind] - (count or 1))
			if Total(entry) <= 0 then
				pool.items[itemID] = nil
			end
			return kind
		end
	end
	return "other"
end

-- How much money loot windows of this kind showed that is waiting to be
-- claimed (0 when none).
function Source.Pending(pool, now, kind)
	Expire(pool, now)
	return pool.coin[kind] or 0
end

-- Splits `amount` copper just looted between the kinds, in the proportions the
-- loot windows showed. Returns a table keyed by every kind, adding up to `amount`
-- (all of it "other" when no window showed money).
function Source.ClaimCoin(pool, now, amount)
	Expire(pool, now)
	local coin = pool.coin
	local total = Total(coin)
	local split = Zero()
	if total <= 0 then
		split.other = amount
		return split
	end
	local left = amount
	for _, kind in ipairs(Source.KINDS) do
		if kind ~= "other" then
			local share = math.min(left, math.floor(amount * coin[kind] / total + 0.5))
			split[kind] = share
			left = left - share
		end
	end
	split.other = left
	pool.coin = Zero()
	return split
end
