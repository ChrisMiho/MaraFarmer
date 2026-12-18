-- Runs in any dungeon, and farms with no bosses (pickpocket, trash, boxes).
describe("Runs in any dungeon", function()
	local ns, Run, Stats, View, db
	local T = 1000000
	local GORDOK = 11501

	before_each(function()
		ns = LoadModel()
		Run, Stats, View = ns.Run, ns.Stats, ns.View
		db = { runs = {} }
	end)

	it("keeps the dungeon on the run, and Maraudon for runs saved without one", function()
		local run = Run.Enter(db, T, "Me", false, "brd")
		assert.equal("brd", run.dungeon)
		assert.equal("maraudon", Run.Dungeon({}))
		assert.equal("brd", Run.Focus(db))
	end)

	it("starts a new run on walking into a different dungeon", function()
		Run.Enter(db, T, "Me", false, "brd")
		Run.Money(db, T + 10, 500, false)
		Run.Leave(db, T + 20)
		local run, what, closed = Run.Enter(db, T + 60, "Me", false, "strat")
		assert.equal("new", what)
		assert.equal("brd", closed.dungeon)
		assert.equal("strat", run.dungeon)
	end)

	it("ends the open run even when the player was still inside the other dungeon", function()
		Run.Enter(db, T, "Me", false, "brd")
		Run.Money(db, T + 10, 500, false)
		local _, what, closed = Run.Enter(db, T + 60, "Me", false, "strat")
		assert.equal("new", what)
		assert.equal(T + 60, closed.endAt)
		assert.equal(60, Run.Duration(closed))
	end)

	it("lets the monastery stand-in become the wing once the map says which", function()
		local run = Run.Enter(db, T, "Me", false, "sm")
		local again, what = Run.Enter(db, T + 2, "Me", false, "sm_arm")
		assert.equal("same", what)
		assert.equal(run, again)
		assert.equal("sm_arm", run.dungeon)
		-- and a wing never falls back to the stand-in
		Run.Enter(db, T + 3, "Me", false, "sm")
		assert.equal("sm_arm", run.dungeon)
	end)

	it("resumes a farm with no bosses when walking back into the same copy", function()
		Run.Enter(db, T, "Me", false, "brd")
		Run.Copy(db, T + 5, "1234")
		Run.Money(db, T + 10, 500, false)
		Run.Leave(db, T + 300) -- vendor trip
		local run, what = Run.Enter(db, T + 400, "Me", false, "brd")
		assert.equal("resume", what)
		local same, closed = Run.Copy(db, T + 410, "1234")
		assert.equal(run, same)
		assert.is_nil(closed)
		assert.equal(1, #db.runs + (db.open and 1 or 0))
	end)

	it("splits a farm with no bosses when a creature comes from a new copy after re-entry", function()
		Run.Enter(db, T, "Me", false, "brd")
		Run.Copy(db, T + 5, "1234")
		Run.Money(db, T + 10, 500, false)
		Run.Leave(db, T + 300)
		Run.Enter(db, T + 400, "Me", false, "brd") -- reset missed: resumes for now
		local run, closed = Run.Copy(db, T + 410, "5678")
		assert.equal(T + 300, closed.endAt)
		assert.equal(500, closed.coin)
		assert.equal(T + 400, run.startAt)
		assert.equal("brd", run.dungeon)
		assert.equal("5678", run.copy)
	end)

	it("never splits on a different copy without a re-entry", function()
		Run.Enter(db, T, "Me", false, "brd")
		Run.Copy(db, T + 5, "1234")
		local run, closed = Run.Copy(db, T + 6, "9999")
		assert.is_nil(closed)
		assert.equal("1234", run.copy)
	end)

	it("times a run with no route to the exit and never calls it cleared", function()
		local route = ns.Data.Route(db, "brd")
		Run.Enter(db, T, "Me", false, "brd")
		Run.BossKill(db, T + 100, 9019, "Emperor Dagran Thaurissan", route)
		Run.Leave(db, T + 500)
		assert.is_nil(db.open.clearAt)
		assert.equal(500, Run.Time(db.open, T + 900))
	end)

	it("clears a chest run on its one boss", function()
		local route = ns.Data.Route(db, "dire")
		route[GORDOK] = true
		Run.Enter(db, T, "Me", false, "dire")
		Run.BossKill(db, T + 400, GORDOK, "King Gordok (North)", route)
		assert.equal(400, db.open.clearAt)
	end)

	it("credits a box opened after walking out, and only its coin", function()
		Run.Enter(db, T, "Me", false, "brd")
		Run.Leave(db, T + 100)
		Run.Boxed(db, T + 120)
		assert.is_truthy(Run.Loot(db, T + 121, { id = 7909, name = "Aquamarine", quality = 2, value = 400, source = "box" }))
		assert.is_nil(Run.Loot(db, T + 121, { id = 1, name = "Mob drop", quality = 1, value = 10, source = "mob" }))
		local split = { boss = 0, mob = 0, pick = 0, box = 900, other = 0 }
		assert.is_truthy(Run.Money(db, T + 122, 900, false, split))
		assert.is_nil(Run.Money(db, T + 130, 5000, false, { other = 5000 })) -- mail
		local run = db.open
		assert.equal(900, run.coin)
		assert.equal(1, run.boxes)
		local buckets = Stats.RunBuckets(run)
		assert.equal(1300, buckets.box.market)
		assert.equal(0, buckets.coin.market)
		assert.equal(1, buckets.box.count)
	end)

	it("puts pickpocket coin and items in their own bucket, still adding up to the run's gold", function()
		Run.Enter(db, T, "Me", false, "brd")
		Run.Picked(db, T + 1)
		Run.Picked(db, T + 2)
		Run.Money(db, T + 3, 300, false, { boss = 0, mob = 0, pick = 250, box = 0, other = 50 })
		Run.Loot(db, T + 3, { id = 16885, name = "Heavy Junkbox", quality = 1, value = 0, source = "pick" })
		Run.Loot(db, T + 4, { id = 2, name = "Cloth", quality = 1, value = 100, source = "mob" })
		local buckets = Stats.RunBuckets(db.open)
		assert.equal(250, buckets.pick.market)
		assert.equal(2, buckets.pick.count)
		assert.equal(50, buckets.coin.market)
		local sum = 0
		for _, key in ipairs(Stats.BUCKETS) do
			sum = sum + buckets[key].market
		end
		assert.equal(Run.Market(db.open), sum)
	end)

	it("shows pickpocket and box rows only for a farm that uses them", function()
		local keys = function(rows)
			local list = {}
			for _, row in ipairs(rows) do
				list[row.key] = true
			end
			return list
		end
		local none = keys(Stats.Rows(Stats.NewBuckets(), 0))
		assert.is_nil(none.pick)
		assert.is_nil(none.box)
		local buckets = Stats.NewBuckets()
		buckets.pick.count = 3
		assert.is_true(keys(Stats.Rows(buckets, 0)).pick)
	end)

	it("labels dropped runs and lockout entries with the run's dungeon", function()
		Run.Enter(db, T, "Me", false, "strat")
		Run.Leave(db, T + 30)
		Run.Enter(db, T + 60, "Me", false, "brd")
		assert.equal("Stratholme", db.instances[1].name)
		local state = ns.Lockout.State(db, T + 61, "Me")
		local names = {}
		for _, slot in ipairs(state.slots) do
			names[#names + 1] = slot.name
		end
		assert.same({ "Stratholme", "Blackrock Depths" }, names)
	end)

	it("compares clears only within one dungeon, with the focus dungeon's route as columns", function()
		local mara = ns.Data.Route(db, "maraudon")
		Run.Enter(db, T, "Me", false, "maraudon")
		Run.BossKill(db, T + 60, 13601, "Tinkerer Gizlock", mara)
		Run.BossKill(db, T + 150, 13596, "Rotgrip", mara)
		Run.BossKill(db, T + 240, 12201, "Princess Theradras", mara)
		Run.Leave(db, T + 300)
		local dire = ns.Data.Route(db, "dire")
		dire[GORDOK] = true
		Run.Enter(db, T + 1000, "Me", false, "dire")
		Run.BossKill(db, T + 1100, GORDOK, "King Gordok (North)", dire)
		local v = View.Runs(db, T + 1200, "all")
		assert.same({ "King Gordok (North)" }, v.columns)
		assert.is_true(v.rows[1].elsewhere)
		assert.equal("Maraudon", v.rows[1].dungeon)
		assert.equal("-", v.rows[1].splits[1])
		assert.is_true(v.rows[2].best)
		assert.is_falsy(v.rows[1].best)
		local r = Stats.Records(db, T + 1200, "dire")
		assert.equal(100, r.fastestClear.time)
	end)

	it("brings an older save up to date, keeping its route as the player left it", function()
		local old = {
			runs = { { id = 1, kills = {} } },
			open = { id = 2, kills = {} },
			route = { [12201] = true },
			instanceName = "Maraudon",
		}
		Run.Migrate(old)
		assert.equal("maraudon", old.runs[1].dungeon)
		assert.equal("maraudon", old.open.dungeon)
		assert.equal("Maraudon", old.open.instanceName)
		assert.same({ [12201] = true }, ns.Data.Route(old, "maraudon"))
		assert.is_nil(old.route)
		assert.is_nil(old.instanceName)
		-- An emptied route stays empty, and running it again changes nothing.
		local emptied = { runs = {}, route = {} }
		Run.Migrate(emptied)
		Run.Migrate(emptied)
		assert.same({}, ns.Data.Route(emptied, "maraudon"))
	end)

	it("ignores a stray wing map id mid-clear, but lets a run with no kill take the wing it is in", function()
		local run = Run.Enter(db, T, "Me", false, "sm_gy")
		Run.Enter(db, T + 5, "Me", false, "sm_lib")
		assert.equal("sm_lib", run.dungeon)
		Run.BossKill(db, T + 60, 3974, "Houndmaster Loksey", {})
		local same, what = Run.Enter(db, T + 70, "Me", false, "sm_gy")
		assert.equal("same", what)
		assert.equal(run, same)
		assert.equal("sm_lib", run.dungeon)
	end)

	it("never relabels a run that is being closed", function()
		local run = Run.Enter(db, T, "Me", false, "sm")
		Run.BossKill(db, T + 60, 3983, "Interrogator Vishas", {})
		Run.Leave(db, T + 100)
		local _, what, closed = Run.Enter(db, T + 200, "Me", false, "sm_cath")
		assert.equal("new", what)
		assert.equal(run, closed)
		assert.equal("sm", closed.dungeon)
	end)

	it("does not credit a box opened long after walking out", function()
		Run.Enter(db, T, "Me", false, "brd")
		Run.Leave(db, T + 100)
		local late = T + 100 + Run.BOX_AFTER + 1
		assert.is_nil(Run.Boxed(db, late))
		assert.is_nil(Run.Loot(db, late, { id = 7909, name = "Aquamarine", quality = 2, value = 400, source = "box" }))
		assert.is_nil(Run.Money(db, late, 900, false, { box = 900 }))
		assert.equal(0, db.open.coin)
	end)

	it("takes a destroyed grey off the share it was looted into", function()
		Run.Enter(db, T, "Me", false, "brd")
		Run.Loot(db, T + 1, { id = 9, name = "Junk", quality = 0, count = 2, value = 7, source = "pick" })
		Run.Destroyed(db, T + 2, 2, 7, 7, 9)
		local buckets = Stats.RunBuckets(db.open)
		local sum = 0
		for _, key in ipairs(Stats.BUCKETS) do
			sum = sum + buckets[key].market
		end
		assert.equal(0, buckets.pick.market)
		assert.equal(Run.Market(db.open), sum)
	end)
end)
