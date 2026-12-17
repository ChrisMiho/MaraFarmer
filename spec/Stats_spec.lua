describe("Stats", function()
	local ns, Run, Stats, db
	local GIZLOCK, ROTGRIP, PRINCESS = 13601, 13596, 12201
	local route = { [GIZLOCK] = true, [ROTGRIP] = true, [PRINCESS] = true }
	local T = 1000000

	before_each(function()
		ns = LoadModel()
		Run, Stats = ns.Run, ns.Stats
		db = { runs = {} }
	end)

	-- One full run: `clearAt` seconds to the last boss, out 30 seconds later.
	local function clear(startAt, clearAt, coin)
		Run.Enter(db, startAt, "Me", false)
		Run.BossStart(db, startAt + 20, GIZLOCK)
		Run.BossKill(db, startAt + 50, GIZLOCK, "Tinkerer Gizlock", route)
		Run.BossKill(db, startAt + 100, ROTGRIP, "Rotgrip", route)
		Run.BossKill(db, startAt + clearAt, PRINCESS, "Princess Theradras", route)
		Run.Money(db, startAt + clearAt, coin, false)
		Run.Loot(db, startAt + clearAt, { id = 20, name = "Blue Sword", quality = 3, count = 1, value = 10000 })
		Run.Corpses(db, startAt + clearAt, { { guid = "g" .. startAt, npc = 13323 } }, ns.Data.bosses)
		Run.Leave(db, startAt + clearAt + 30)
	end

	it("is empty with no runs", function()
		local s = Stats.Compute(db, T)
		assert.equal(0, s.runs)
		assert.is_nil(s.perHour)
		assert.is_nil(s.bestClear)
	end)

	it("totals runs, the open one included", function()
		clear(T, 240, 5000)
		clear(T + 600, 200, 7000)
		local s = Stats.Compute(db, T + 830)
		assert.equal(2, s.runs)
		assert.equal(2, s.clears)
		assert.equal(32000, s.gold)
		assert.equal(12000, s.coin)
		assert.equal(20000, s.itemValue)
		assert.equal(200, s.bestClear)
		assert.equal(2, s.bestClearRun)
		assert.equal(220, s.avgClear)
		assert.equal(200, s.lastClear)
		assert.equal(600, s.avgCycle)
		assert.equal(2, s.trashTotal)
		assert.equal(2, s.items[20].count)
	end)

	it("works out gold per hour over the whole session, vendor trips included", function()
		clear(T, 240, 5000)
		clear(T + 600, 200, 7000)
		-- 900 seconds after the first entry, still inside the session.
		local s = Stats.Compute(db, T + 900)
		assert.equal(900, s.elapsed)
		assert.equal(32000 / 900 * 3600, s.perHour)
		assert.equal(270 + 230, s.inside)
		assert.equal(32000 / 500 * 3600, s.insidePerHour)
	end)

	it("stops the clock at the last run once the session has gone quiet", function()
		clear(T, 240, 5000)
		local s = Stats.Compute(db, T + 270 + Run.SESSION_GAP + 100)
		assert.equal(270, s.elapsed)
	end)

	it("keeps per-boss splits and fight times", function()
		clear(T, 240, 0)
		clear(T + 600, 200, 0)
		local s = Stats.Compute(db, T + 900)
		local princess = s.bosses[PRINCESS]
		assert.equal(2, princess.kills)
		assert.equal(200, princess.bestAt)
		assert.equal(440, princess.sumAt)
		assert.equal(0, princess.fights)
		local gizlock = s.bosses[GIZLOCK]
		assert.equal(2, gizlock.fights)
		assert.equal(30, gizlock.bestFight)
	end)

	it("can be limited to one session", function()
		clear(T, 240, 5000)
		clear(T + 270 + Run.SESSION_GAP + 100, 200, 7000)
		local now = T + 270 + Run.SESSION_GAP + 400
		assert.equal(2, Stats.Compute(db, now).runs)
		local s = Stats.Compute(db, now, db.session.id)
		assert.equal(1, s.runs)
		assert.equal(17000, s.gold)
	end)
end)
