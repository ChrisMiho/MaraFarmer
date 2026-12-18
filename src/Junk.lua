local _, ns = ...

-- Destroying grey items to keep bags clear during a farm. Destroying cannot be
-- undone, so it is narrow on purpose:
--   * off unless the player turns it on (or presses the button);
--   * only grey (poor) items, and only ones this addon saw looted in Maraudon
--     (db.junk), so a grey the player was carrying for a reason is never touched;
--   * never a stack Auctionator prices at db.junkKeep (1g) or more;
--   * never while something is already on the cursor.
-- Whether this client lets an addon destroy items without a click is not
-- known. Every sweep checks afterwards what is still in the bags; if the items
-- survived, automatic sweeps stop for the session and the player is told to use
-- the button, which runs the same sweep from a real click.

local Run = ns.Run

local Junk = {}
ns.Junk = Junk

local GetItem = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local autoBlocked = false
local pending = false

-- Remembers that a grey item was looted in the instance.
function Junk.Note(itemID)
	if itemID then
		ns.db.junk[itemID] = true
	end
end

-- Whether a bag slot's contents may be destroyed. No game calls: `info` is the
-- slot ({ itemID, quality, stackCount, isLocked }), `ah` the auction price of
-- one, `known` the looted-grey list, `keep` the copper a stack must not reach.
function Junk.Allowed(info, ah, known, keep)
	if type(info) ~= "table" or not info.itemID then
		return false
	end
	if info.quality ~= 0 or info.isLocked or not known[info.itemID] then
		return false
	end
	if type(ah) == "number" and ah * (info.stackCount or 1) >= keep then
		return false
	end
	return true
end

local function SlotInfo(bag, slot)
	local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
	if not ok or type(info) ~= "table" then
		return nil
	end
	return {
		itemID = ns.Plain(info.itemID),
		quality = ns.Plain(info.quality),
		stackCount = ns.Plain(info.stackCount) or 1,
		isLocked = ns.Plain(info.isLocked),
		link = ns.Plain(info.hyperlink),
	}
end

-- Every grey in the bags that may go: { bag, slot, itemID, count, value, worth, link }.
local function Candidates()
	local db = ns.db
	local list = {}
	for bag = 0, 4 do
		local slots = ns.Call(C_Container.GetContainerNumSlots, bag) or 0
		for slot = 1, slots do
			local info = SlotInfo(bag, slot)
			if info and info.quality == 0 and db.junk[info.itemID] then
				local ah = info.link and ns.Tracker.AuctionPrice(info.link, nil)
				if Junk.Allowed(info, ah, db.junk, db.junkKeep) then
					local ok, _, _, _, _, _, _, _, _, _, _, price = pcall(GetItem, info.itemID)
					price = ok and ns.Plain(price) or 0
					price = type(price) == "number" and price or 0
					list[#list + 1] = {
						bag = bag, slot = slot, itemID = info.itemID, count = info.stackCount,
						value = price, worth = Run.Worth({ value = price, ah = ah }), link = info.link,
					}
				end
			end
		end
	end
	return list
end

-- Destroys every allowed grey now. `clicked` is true when a button press
-- started it. Returns how many stacks it tried.
function Junk.Sweep(clicked)
	if not C_Container or not C_Container.PickupContainerItem or not DeleteCursorItem then
		if clicked then
			ns.Print("This client does not offer what is needed to destroy items from an addon.")
		end
		return 0
	end
	if ns.Call(GetCursorInfo) ~= nil then
		return 0 -- the player is holding something; never touch the cursor then
	end
	local list = Candidates()
	local tried = {}
	for _, item in ipairs(list) do
		pcall(C_Container.PickupContainerItem, item.bag, item.slot)
		local kind, id = ns.Call(GetCursorInfo)
		if kind == "item" and id == item.itemID then
			pcall(DeleteCursorItem)
			tried[#tried + 1] = item
		end
		-- Whatever happened, leave the cursor empty before going on.
		if ns.Call(GetCursorInfo) ~= nil then
			pcall(ClearCursor)
		end
	end
	if #tried == 0 then
		if clicked then
			ns.Print("No grey items from Maraudon in your bags.")
		end
		return 0
	end

	-- The bags catch up a moment later: only then is it known what really went.
	ns.After(0.8, function()
		local gone, names = 0, {}
		for _, item in ipairs(tried) do
			local now = SlotInfo(item.bag, item.slot)
			if not now or now.itemID ~= item.itemID then
				gone = gone + 1
				names[#names + 1] = tostring(item.link) .. (item.count > 1 and ("x" .. item.count) or "")
				Run.Destroyed(ns.db, ns.Now(), item.count, item.value, item.worth, item.itemID)
			end
		end
		ns.Debug("junk sweep", clicked and "(click)" or "(auto)", "tried", #tried, "destroyed", gone)
		if gone > 0 then
			ns.Print("Destroyed " .. table.concat(names, ", ") .. ".")
			ns.UI.Refresh()
		end
		if gone < #tried then
			if clicked then
				ns.Print("The game refused to destroy " .. (#tried - gone) .. " of them.")
			elseif not autoBlocked then
				autoBlocked = true
				ns.Print("The game will not let an addon destroy items by itself here."
					.. " Use Destroy greys in the settings (the cog, Loot tab), or /mf junk.")
			end
		end
	end)
	return #tried
end

-- Called after loot and when a fight ends: sweeps a moment later if the
-- setting is on, the player is in a run inside the instance, and out of combat.
function Junk.Auto()
	local db = ns.db
	if not db.junkAuto or autoBlocked or pending then
		return
	end
	if not (db.open and db.open.inside) then
		return
	end
	pending = true
	ns.After(1.5, function()
		pending = false
		if db.junkAuto and db.open and db.open.inside and ns.Call(InCombatLockdown) ~= true then
			Junk.Sweep(false)
		end
	end)
end
