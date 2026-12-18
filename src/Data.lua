local _, ns = ...

-- What MaraFarmer knows about Maraudon. Bosses are keyed by creature (NPC) id
-- everywhere; `encounters` maps the id the encounter events give to that key.
-- Ids are the ones DBM-Party-Vanilla uses for this client.

local Data = {
	instanceID = 349,

	bosses = {
		[13282] = "Noxxion",
		[12258] = "Razorlash",
		[12236] = "Lord Vyletongue",
		[12237] = "Meshlok the Harvester", -- rare spawn, no encounter events
		[12225] = "Celebras the Cursed",
		[12203] = "Landslide",
		[13601] = "Tinkerer Gizlock",
		[13596] = "Rotgrip",
		[12201] = "Princess Theradras",
	},

	encounters = {
		[422] = 13282,
		[423] = 12258,
		[424] = 12236,
		[425] = 12225,
		[426] = 12203,
		[427] = 13601,
		[428] = 13596,
		[429] = 12201,
	},

	-- Display order (the order a full clear meets them).
	order = { 13282, 12258, 12236, 12237, 12225, 12203, 13601, 13596, 12201 },

	-- The bosses a farm run must kill to count as a clear. Changed with /mf route.
	defaultRoute = { [13601] = true, [13596] = true, [12201] = true },
}
ns.Data = Data

-- The drop the player farms for, shown on the Career tab: the Blade of Eternal
-- Darkness, from Princess Theradras (id and boss as in the installed AtlasLoot
-- and ForeverDungeonJournal data).
Data.hunt = { id = 17780, name = "Blade of Eternal Darkness", boss = 12201 }

-- The dungeons the settings' Route tab offers, in list order. Only dungeons the
-- tracker supports belong here; today that is Maraudon alone. Each names its
-- instance id, its bosses and the order a full clear meets them.
Data.dungeons = {
	{
		key = "maraudon", name = "Maraudon", instanceID = Data.instanceID, bosses = Data.bosses, order = Data.order,
		hunt = Data.hunt,
	},
}

-- The gathering professions, in display order. `spell` is the cast the client
-- reports (any rank has the same name), `unit` what one cast yields a count of.
-- Everything that tracks gathering loops over this list, so a new profession is
-- one more row here.
Data.gathering = {
	{ key = "skin", spell = 8613, label = "Skinning", unit = "skin" },
	{ key = "herb", spell = 2366, label = "Herbalism", unit = "herb" },
	{ key = "mine", spell = 2575, label = "Mining", unit = "node" },
}

-- Names for the Maraudon trash a corpse can be looted from, by npc id, for the
-- Sources tab. Only ids known for certain; any other id shows as "Mob #<id>".
-- The client hides names in the instance, so these cannot be read from the game.
Data.mobs = {
	[11783] = "Theradrim Shardling",
	[11784] = "Theradrim Guardian",
	[12206] = "Primordial Behemoth",
	[12207] = "Thessala Hydra",
	[13141] = "Deeprot Stomper",
	[13142] = "Deeprot Tangler",
	[13323] = "Subterranean Diemetradon",
}

-- The gathering entry for a key ("skin", "herb", "mine"), or nil.
function Data.Gathering(key)
	for _, entry in ipairs(Data.gathering) do
		if entry.key == key then
			return entry
		end
	end
	return nil
end

-- The boss key for an encounter id and/or boss name, or nil.
function Data.Boss(encounterID, name)
	local npc = Data.encounters[encounterID]
	if npc then
		return npc
	end
	if type(name) == "string" then
		for id, bossName in pairs(Data.bosses) do
			if bossName == name then
				return id
			end
		end
	end
	return nil
end

-- The first boss whose name contains `text` (case-insensitive), or nil.
function Data.Find(text)
	if type(text) ~= "string" or text == "" then
		return nil
	end
	text = text:lower()
	for _, id in ipairs(Data.order) do
		if Data.bosses[id]:lower():find(text, 1, true) then
			return id
		end
	end
	return nil
end
