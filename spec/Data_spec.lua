describe("Data", function()
	local ns, Data

	before_each(function()
		ns = LoadModel()
		Data = ns.Data
	end)

	it("finds a dungeon by instance id", function()
		assert.equal("maraudon", Data.Resolve(349))
		assert.equal("brd", Data.Resolve(230))
		assert.equal("dire", Data.Resolve(429))
	end)

	it("tells the Scarlet Monastery wings apart by map, and falls back to the whole monastery", function()
		assert.equal("sm_gy", Data.Resolve(189, 302))
		assert.equal("sm_cath", Data.Resolve(189, 305))
		assert.equal("sm", Data.Resolve(189, nil))
		assert.equal("sm", Data.Resolve(189, 1))
	end)

	it("keys an instance it has no entry for by its id", function()
		assert.equal("i9999", Data.Resolve(9999))
		assert.is_nil(Data.Resolve(nil))
		assert.equal("Dungeon", Data.Name("i9999"))
		local db = {}
		Data.LearnName(db, "i9999", "Secret Vault")
		assert.equal("Secret Vault", Data.Name("i9999", db))
	end)

	it("has unique keys, and every boss of a dungeon in its order", function()
		local seen = {}
		for _, d in ipairs(Data.dungeons) do
			assert.is_nil(seen[d.key], d.key)
			seen[d.key] = true
			local count = 0
			for _ in pairs(d.bosses) do
				count = count + 1
			end
			assert.equal(count, #d.order, d.key)
			for _, npc in pairs(d.encounters) do
				assert.is_string(d.bosses[npc], d.key .. " encounter " .. tostring(npc))
			end
		end
	end)

	it("does not offer the monastery stand-in on the Route tab", function()
		for _, d in ipairs(Data.List({})) do
			assert.not_equal("sm", d.key)
		end
	end)

	it("finds bosses by encounter, in the dungeon first", function()
		assert.equal(13596, Data.Boss(428))
		assert.equal(12237, Data.Boss(nil, "Meshlok the Harvester"))
		assert.is_nil(Data.Boss(9999, "Nobody"))
		assert.equal(11501, Data.Boss(368, nil, "dire"))
		assert.equal(12203, Data.Find("land"))
		assert.equal(11501, Data.Find("gordok", "dire"))
	end)

	it("learns a boss the data does not know, and lists it after the known ones", function()
		local db = {}
		assert.equal("e3315", Data.Learn(db, "blackmaw", 3315, "Warden Kragg"))
		assert.equal("e3315", Data.Learn(db, "blackmaw", 3315, "Warden Kragg"))
		assert.equal("e3315", Data.Boss(3315, nil, "blackmaw", db))
		local d = Data.Get("blackmaw", db)
		assert.same({ "e3315" }, d.order)
		assert.equal("Warden Kragg", d.bosses.e3315)
		assert.equal("Warden Kragg", Data.BossName("e3315", "blackmaw", db))
		-- The static table is untouched.
		assert.same({}, Data.byKey.blackmaw.order)
		local mara = Data.Get("maraudon", { learned = { maraudon = { bosses = { { id = "e1", name = "X" } } } } })
		assert.equal("e1", mara.order[#mara.order])
		assert.equal(10, #mara.order)
	end)

	it("lists a learned instance with no entry after the known dungeons", function()
		local db = {}
		Data.LearnName(db, "i9999", "Secret Vault")
		local list = Data.List(db)
		assert.equal("i9999", list[#list].key)
		assert.equal("i9999", Data.FindDungeon("vault", db))
		assert.equal("maraudon", Data.FindDungeon("mara", db))
	end)

	it("gives Maraudon its farm route and every other dungeon none, once", function()
		local db = {}
		assert.same({ [13601] = true, [13596] = true, [12201] = true }, Data.Route(db, "maraudon"))
		assert.same({}, Data.Route(db, "brd"))
		db.routes.brd[9019] = true
		assert.same({ [9019] = true }, Data.Route(db, "brd"))
		db.routes.maraudon = {}
		assert.same({}, Data.Route(db, "maraudon"))
	end)
end)
