describe("View", function()
	local ns, Run, View, db
	local GIZLOCK, ROTGRIP, PRINCESS = 13601, 13596, 12201
	local route = { [GIZLOCK] = true, [ROTGRIP] = true, [PRINCESS] = true }
	local T = 1000000

	before_each(function()
		ns = LoadModel()
		Run, View = ns.Run, ns.View
		db = { runs = {} }
	end)

	-- One full run: `clearAt` seconds to the last boss, out 30 seconds later.
	local function clear(startAt, clearAt, coin, drop)
		Run.Enter(db, startAt, "Me", false)
		Run.BossStart(db, startAt + 20, GIZLOCK)
		Run.BossKill(db, startAt + 50, GIZLOCK, "Tinkerer Gizlock", route)
		Run.BossKill(db, startAt + 100, ROTGRIP, "Rotgrip", route)
		Run.BossKill(db, startAt + clearAt, PRINCESS, "Princess Theradras", route)
		Run.Money(db, startAt + clearAt, coin, false)
		Run.Loot(db, startAt + clearAt, drop or { id = 20, name = "Blue Sword", quality = 3, count = 1, value = 10000 })
		Run.Corpses(db, startAt + clearAt, { { guid = "g" .. startAt, npc = 13323 } }, ns.Data.bosses)
		Run.Leave(db, startAt + clearAt + 30)
	end

	it("is an empty state with no runs", function()
		db = { runs = {} }
		assert.is_true(View.Panel(db, T).empty)
		assert.equal("all", View.DefaultSession(db, T))
		assert.has_no.errors(function()
			View.Overview(db, T, "all", {}); View.Loot(db, T, "all")
			View.Runs(db, T, "all"); View.Records(db, T); View.Header(db, T, "all")
			View.Career(db, T)
		end)
		assert.is_true(View.Overview(db, T, "all").empty)
		assert.equal("all", View.SessionInfo(db, T).list[1].id)
	end)

	it("shows the open run's split against the previous best", function()
		clear(T, 240, 0)
		Run.Enter(db, T + 600, "Me", false)
		Run.BossKill(db, T + 640, GIZLOCK, "Tinkerer Gizlock", route)
		local p = View.Panel(db, T + 650)
		assert.equal("Gizlock", p.split.name)
		assert.equal("0:40", p.split.at)
		assert.equal("-0:10", p.split.delta)
		assert.is_true(p.split.ahead)
		assert.equal(db.open.id, p.runID)
		assert.is_false(p.cleared)
	end)

	it("shows the next route boss's best before any kill", function()
		clear(T, 240, 0)
		Run.Enter(db, T + 600, "Me", false)
		local p = View.Panel(db, T + 610)
		assert.equal("Gizlock", p.split.name)
		assert.equal("0:50", p.split.at)
		assert.is_nil(p.split.delta)
		assert.equal("0:10", p.timer)
	end)

	it("puts the run's gold in the bar, adding up to the run", function()
		clear(T, 240, 5000)
		local p, sum = View.Panel(db, T + 250), 0
		for _, seg in ipairs(p.bar) do
			sum = sum + seg.value
			assert.is_string(seg.colourKey)
		end
		assert.equal(ns.Run.Market(db.open), sum)
		assert.is_true(p.cleared)
		assert.equal("4:00", p.timer)
	end)

	it("marks the run's gold as an estimate when auction prices raise it", function()
		Run.Enter(db, T, "Me", false)
		assert.is_false(View.Panel(db, T + 10).est)
		Run.Loot(db, T + 10, { id = 5, name = "Ore", quality = 1, count = 2, value = 100, ah = 1000, kind = "mine" })
		local p = View.Panel(db, T + 20)
		assert.is_true(p.est)
		assert.equal(ns.Gold(1900, { colour = true }), p.runGold)
		assert.equal(1900, p.runValue)
		assert.equal(ns.Gold(200, { colour = true }), p.vendorOnly)
	end)

	it("compares the session's rate with all time", function()
		clear(T, 240, 5000)
		clear(T + 270 + Run.SESSION_GAP + 100, 200, 50000)
		local p = View.Panel(db, T + 270 + Run.SESSION_GAP + 400)
		assert.is_table(p.delta)
		assert.is_true(p.delta.up)
		assert.equal("+", p.delta.pct:sub(1, 1))
	end)

	it("has no comparison while there is only one session", function()
		clear(T, 240, 5000)
		clear(T + 400, 240, 7000)
		assert.is_nil(View.Panel(db, T + 700).delta)
		assert.is_nil(View.Overview(db, T + 700, View.DefaultSession(db)).header.delta)
	end)

	it("shows a change that rounds to 0% as flat, with no direction", function()
		clear(T, 240, 5000)
		local later = T + 270 + Run.SESSION_GAP + 100
		clear(later, 240, 5000)
		-- The live session runs 2 s past the first one's length: -0.4%, shown as 0%.
		local d = View.Panel(db, later + 272).delta
		assert.is_table(d)
		assert.is_true(d.flat)
		assert.is_falsy(d.up)
		assert.equal("0%", d.pct)
	end)

	it("titles the panel with the run number alone", function()
		clear(T, 240, 5000)
		Run.Enter(db, T + 600, "Me", false)
		assert.equal("RUN 2", View.Panel(db, T + 610).title)
	end)

	it("shows only the session line outside the instance with no open run", function()
		clear(T, 240, 5000)
		Run.Finish(db, T + 300)
		local p = View.Panel(db, T + 400)
		assert.is_nil(p.runID)
		assert.is_nil(p.empty)
		assert.is_string(p.perHour)
		assert.is_number(p.perHourValue)
		assert.is_nil(p.bar)
	end)

	it("lists sessions newest first, then all time", function()
		clear(T, 240, 5000)
		clear(T + 270 + Run.SESSION_GAP + 100, 200, 7000)
		local list = View.SessionInfo(db, T + 270 + Run.SESSION_GAP + 400).list
		assert.equal(3, #list)
		assert.is_true(list[1].id > list[2].id)
		assert.equal("all", list[3].id)
		assert.equal(list[1].id, View.DefaultSession(db, T + 270 + Run.SESSION_GAP + 400))
	end)

	it("lists the sources with a total that adds up", function()
		Run.Enter(db, T, "Me", false)
		Run.BossKill(db, T + 50, GIZLOCK, "Tinkerer Gizlock", route)
		Run.Gathered(db, T + 60, "skin")
		Run.Loot(db, T + 60, { id = 7, name = "Thick Leather", quality = 1, count = 3, value = 50, kind = "skin" })
		Run.Corpses(db, T + 70, { { guid = "a", npc = 11783 }, { guid = "b", npc = 999999 } }, ns.Data.bosses)
		Run.Money(db, T + 70, 1000, false)
		local v = View.Overview(db, T + 100, View.DefaultSession(db, T + 100), {})
		local byKey = {}
		for _, row in ipairs(v.sources) do byKey[row.key] = row end
		assert.equal("Tinkerer Gizlock", byKey.boss.expand[1].name)
		assert.equal("1", byKey.boss.expand[1].kills)
		local names = {}
		for _, m in ipairs(byKey.mob.expand) do names[m.name] = m.count end
		assert.equal("1", names["Theradrim Shardling"])
		assert.equal("1", names["Mob #999999"])
		assert.equal("Thick Leather", byKey.skin.expand[1].name)
		assert.equal("3", byKey.skin.expand[1].n)
		assert.equal("per skin", byKey.skin.eachLabel)
		assert.is_nil(byKey.herb)
		assert.equal(ns.Gold(ns.Run.Market(db.open), { colour = true }), v.total.gold)
	end)

	it("says how each item was priced", function()
		Run.Enter(db, T, "Me", false)
		Run.Loot(db, T + 1, { id = 1, name = "Ore", quality = 1, count = 1, value = 100, ah = 1000 })
		Run.Loot(db, T + 2, { id = 2, name = "Ring", quality = 3, count = 1, value = 5000, ah = 90000, bind = 1 })
		Run.Loot(db, T + 3, { id = 3, name = "Rag", quality = 0, count = 2, value = 20 })
		local v = View.Loot(db, T + 10, View.DefaultSession(db, T + 10))
		local by = {}
		for _, item in ipairs(v.items) do by[item.name] = item end
		assert.equal("auction", by.Ore.priced)
		assert.equal("vendor (soulbound)", by.Ring.priced)
		assert.equal("vendor", by.Rag.priced)
		assert.equal("Ring", v.items[1].name)
		assert.equal(3, v.items[1].q)
		local counts = {}
		for _, q in ipairs(v.quality) do counts[q.q] = q.count end
		assert.equal(2, counts[0])
	end)

	it("lists what older runs gathered, count only", function()
		Run.Enter(db, T, "Me", false)
		db.open.gather = { skin = { ["Thick Leather"] = 4 } }
		db.open.loot = nil
		local session = View.DefaultSession(db, T + 10)
		local v = View.Loot(db, T + 10, session)
		assert.equal("Thick Leather", v.items[1].name)
		assert.equal("4", v.items[1].n)
		assert.equal("-", v.items[1].total)
		assert.equal("-", v.items[1].each)
		local skin
		for _, row in ipairs(View.Overview(db, T + 10, session, { skin = true }).sources) do
			if row.key == "skin" then skin = row end
		end
		assert.equal("4", skin.expand[1].n)
		assert.equal("-", skin.expand[1].gold)
	end)

	it("lists the session's runs with a split per route boss", function()
		clear(T, 240, 5000)
		clear(T + 600, 200, 7000)
		local v = View.Runs(db, T + 900, View.DefaultSession(db, T + 900))
		assert.equal(3, #v.columns)
		assert.equal(2, #v.rows)
		assert.equal("0:50", v.rows[1].splits[1])
		assert.is_true(v.rows[2].best)
		assert.is_true(v.rows[2].open)
		assert.is_false(v.rows[1].open)
	end)

	it("leads the overview with the sources, as the Stats rows have them", function()
		Run.Enter(db, T, "Me", false)
		Run.BossKill(db, T + 50, GIZLOCK, "Tinkerer Gizlock", route)
		Run.Money(db, T + 70, 1000, false)
		local session = View.DefaultSession(db, T + 100)
		local v = View.Overview(db, T + 100, session)
		local s = ns.Stats.Compute(db, T + 100, session)
		local want = {}
		for _, row in ipairs(ns.Stats.Rows(s.buckets, s.market, nil)) do want[#want + 1] = row.key end
		local got = {}
		for _, row in ipairs(v.sources) do got[#got + 1] = row.key end
		assert.same(want, got)
		for _, key in ipairs(got) do assert.is_not.equal("skin", key) end
		assert.is_string(v.header.perHour)
		assert.equal("1 run", v.header.runs)
		assert.is_string(v.header.length)
		assert.is_nil(v.vsBest)
		assert.is_nil(v.chart)
		assert.is_nil(v.tiles)
		assert.equal(v.total.gold, v.header.gold)
	end)

	it("lists at most the top priced items on the overview, leaving out count-only ones", function()
		Run.Enter(db, T, "Me", false)
		Run.Loot(db, T + 1, { id = 1, name = "Ore", quality = 1, count = 1, value = 100 })
		Run.Loot(db, T + 2, { id = 2, name = "Ring", quality = 3, count = 1, value = 5000 })
		db.open.gather = { skin = { ["Thick Leather"] = 4 } }
		local v = View.Overview(db, T + 10, View.DefaultSession(db, T + 10))
		assert.equal(2, #v.topItems)
		assert.equal("Ring", v.topItems[1].name)
		assert.equal(3, v.topItems[1].q)
		assert.equal("1", v.topItems[1].n)
		for i = 3, 6 do
			Run.Loot(db, T + 10 + i, { id = 10 + i, name = "Gem" .. i, quality = 2, count = 1, value = 200 * i })
		end
		v = View.Overview(db, T + 30, View.DefaultSession(db, T + 30))
		assert.equal(3, #v.topItems)
		assert.equal("Ring", v.topItems[1].name)
	end)

	it("builds the overview for all time", function()
		clear(T, 240, 5000)
		clear(T + 600, 200, 70000)
		local v = View.Overview(db, T + 900, "all")
		assert.is_nil(v.empty)
		assert.is_true(#v.sources > 0)
		assert.is_nil(v.header.delta)
	end)

	it("puts the kill times and the gold-per-run chart on Runs", function()
		clear(T, 240, 5000)
		clear(T + 600, 200, 70000)
		local v = View.Runs(db, T + 900, View.DefaultSession(db, T + 900))
		assert.is_table(v.killTimes.rows)
		assert.equal("Fastest clear", v.killTimes.bestLabel)
		assert.equal("This run", v.killTimes.thisLabel)
		assert.equal(2, #v.chart.runs)
		assert.is_true(v.chart.runs[2].best)
		assert.is_true(v.chart.runs[2].open)
		assert.equal(1, v.chart.runs[2].height)
	end)

	it("gives the split timeline each kill's time in seconds", function()
		clear(T, 240, 5000)
		clear(T + 600, 200, 7000)
		local rows = View.Runs(db, T + 900, View.DefaultSession(db, T + 900)).killTimes.rows
		assert.equal(3, #rows)
		assert.equal(50, rows[1].thisValue)
		assert.equal(50, rows[1].bestValue)
		assert.equal(200, rows[3].thisValue)
		assert.equal(240, rows[3].bestValue)
		assert.equal("-0:40", rows[3].delta)
	end)

	it("has no best times on the timeline before a first clear", function()
		Run.Enter(db, T, "Me", false)
		Run.BossKill(db, T + 50, GIZLOCK, "Tinkerer Gizlock", route)
		local rows = View.Runs(db, T + 60, View.DefaultSession(db, T + 60)).killTimes.rows
		assert.equal(50, rows[1].thisValue)
		assert.is_nil(rows[1].bestValue)
		assert.is_nil(rows[2].thisValue)
	end)

	it("shows records, with a placeholder until a session qualifies", function()
		clear(T, 240, 5000)
		local v = View.Records(db, T + 300)
		assert.is_nil(v.empty)
		assert.equal("-", v.rows[1].value)
		assert.equal("4:00", v.rows[2].value)
	end)

	it("shows the luckiest run on Records in place of lifetime", function()
		clear(T, 240, 5000)
		local rows = View.Records(db, T + 300).rows
		assert.equal("luckiest", rows[6].key)
		assert.equal("1 blue", rows[6].value)
		assert.equal("Me", rows[6].sub)
	end)

	describe("Career", function()
		it("is the empty state with no runs", function()
			assert.is_true(View.Career(db, T).empty)
		end)

		it("totals boss kills, time and loot, with the hunt still on", function()
			clear(T, 240, 5000)
			clear(T + 600, 300, 0)
			local v = View.Career(db, T + 1000)
			assert.is_nil(v.empty)
			assert.equal("Maraudon career", v.title)
			assert.equal("2 runs - 1 session - 1 character", v.sub)
			assert.equal("Boss kills", v.tiles[1].label)
			assert.equal("6", v.tiles[1].value)
			assert.equal("3 bosses", v.tiles[1].sub)
			assert.equal("16m", v.tiles[2].value)
			assert.equal("never died", v.tiles[4].sub)
			assert.equal(3, #v.bosses)
			assert.equal("Tinkerer Gizlock", v.bosses[1].name)
			assert.equal("2", v.bosses[3].value)
			assert.equal("8 to 10", v.bosses[3].sub)
			assert.equal(0.2, v.bosses[3].share)
			assert.equal("2 extra mob corpses looted", v.extras[1])
			local total = 0
			for _, seg in ipairs(v.time.segments) do
				total = total + seg.share
			end
			assert.near(1, total, 1e-9)
			assert.equal("9m", v.time.segments[1].value)
			assert.equal("Epic", v.quality[#v.quality].label)
			assert.equal("0", v.quality[#v.quality].n)
			assert.equal("Blade of Eternal Darkness", v.hunt.name)
			assert.is_nil(v.hunt.found)
			assert.equal("Not yet. 2 Theradras kills and counting.", v.hunt.sub)
			assert.equal("10 runs", v.milestones[1].label)
			assert.equal("1 hour", v.milestones[2].label)
			assert.equal("100g", v.milestones[3].label)
			assert.equal("25 blues", v.milestones[4].label)
		end)

		it("celebrates the Blade once it drops", function()
			clear(T, 240, 0, { id = 17780, name = "Blade of Eternal Darkness", quality = 4, count = 1, value = 50000 })
			local v = View.Career(db, T + 300)
			assert.is_true(v.hunt.found)
			assert.truthy(v.hunt.sub:find("on run 1, after 1 Theradras kill", 1, true))
			assert.equal("1", v.quality[#v.quality].n)
		end)
	end)

	it("keeps the share line to one chat message", function()
		clear(T, 240, 5000)
		local line = View.ShareLine(db, T + 300, View.DefaultSession(db, T + 300))
		assert.is_true(#line <= 255)
		assert.is_nil(line:find("|c", 1, true))
		assert.truthy(line:find("best clear 4:00", 1, true))
	end)

	it("keeps the coin at or under the cha-ching when either is typed", function()
		assert.same({ 500, 20000 }, { View.Thresholds(100, 20000, "good", 500) })
		assert.same({ 30000, 30000 }, { View.Thresholds(100, 20000, "good", 30000) })
		assert.same({ 1000, 1000 }, { View.Thresholds(5000, 20000, "great", 1000) })
		assert.same({ 5000, 50000 }, { View.Thresholds(5000, 20000, "great", 50000) })
		assert.same({ 0, 0 }, { View.Thresholds(5000, 20000, "great", 0) })
	end)
end)
