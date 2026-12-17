local _, ns = ...

-- Where loot came from: a boss, a mob, or something else (a chest, a node).
-- No game calls (spec/Source_spec.lua).
--
-- The loot window names the corpse behind every slot, and how much of the slot
-- each corpse gave (one window can cover a boss and the mobs that died with
-- it). But the window is not the loot: the items and the money arrive a moment
-- later as separate events that say nothing about corpses. So what the window
-- showed is kept in a short-lived pool, and each item or coin that arrives
-- claims its share from it. Anything that arrives with nothing to claim is
-- "other".

local Source = {}
ns.Source = Source

Source.WINDOW = 10 -- seconds a loot window's contents wait to be claimed
Source.KINDS = { "boss", "mob", "other" }

function Source.New()
	return { items = {}, coin = { boss = 0, mob = 0, other = 0 }, seen = {} }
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
		pool.coin = { boss = 0, mob = 0, other = 0 }
	end
end

-- Adds what a loot window shows. slots = { { item = itemID or nil for money,
-- sources = { { guid, npc, quantity } } } }; `bosses` is keyed by creature id.
-- The same window is reported more than once (LOOT_READY, then LOOT_OPENED),
-- so each corpse's share of each slot is only taken the first time.
function Source.Add(pool, now, slots, bosses)
	Expire(pool, now)
	for _, slot in ipairs(slots) do
		for _, from in ipairs(slot.sources) do
			local key = tostring(from.guid) .. ":" .. tostring(slot.item or "coin")
			if from.guid and not pool.seen[key] then
				pool.seen[key] = now
				local kind = (from.npc and bosses[from.npc] and "boss") or (from.npc and "mob") or "other"
				local quantity = (type(from.quantity) == "number" and from.quantity > 0) and from.quantity or 1
				if slot.item then
					local entry = pool.items[slot.item] or { boss = 0, mob = 0, other = 0 }
					entry[kind] = entry[kind] + quantity
					entry.at = now
					pool.items[slot.item] = entry
				else
					pool.coin[kind] = pool.coin[kind] + quantity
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
			if entry.boss + entry.mob + entry.other <= 0 then
				pool.items[itemID] = nil
			end
			return kind
		end
	end
	return "other"
end

-- Splits `amount` copper just looted between the kinds, in the proportions the
-- loot windows showed. Returns { boss = n, mob = n, other = n } adding up to
-- `amount`.
function Source.ClaimCoin(pool, now, amount)
	Expire(pool, now)
	local coin = pool.coin
	local total = coin.boss + coin.mob + coin.other
	if total <= 0 then
		return { boss = 0, mob = 0, other = amount }
	end
	local split = {
		boss = math.floor(amount * coin.boss / total + 0.5),
		mob = math.floor(amount * coin.mob / total + 0.5),
	}
	split.boss = math.min(split.boss, amount)
	split.mob = math.min(split.mob, amount - split.boss)
	split.other = amount - split.boss - split.mob
	pool.coin = { boss = 0, mob = 0, other = 0 }
	return split
end
