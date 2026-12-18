describe("Graph", function()
	local ns, Run, Graph, db
	local DAY = 86400
	-- A Monday at noon, local time, so the tests do not depend on the time zone.
	local MONDAY = os.time({ year = 2026, month = 1, day = 5, hour = 12 })

	before_each(function()
		ns = LoadModel()
		Run, Graph = ns.Run, ns.Graph
		db = { runs = {} }
	end)

	-- One closed run starting at `startAt`, worth `coin` copper.
	local function run(startAt, coin)
		Run.Enter(db, startAt, "Me", false)
		Run.Money(db, startAt + 60, coin, false)
		Run.Leave(db, startAt + 90)
		Run.Finish(db)
		return db.runs[#db.runs]
	end

	local function mean(list)
		local sum = 0
		for _, r in ipairs(list) do
			sum = sum + Run.Market(r)
		end
		return sum / #list
	end

	it("gives one point per run up to 20", function()
		for i = 1, 6 do
			run(MONDAY + i * 300, i * 1000)
		end
		local model = Graph.Points(db, MONDAY + 7200, { session = 1 })
		assert.equal("run", model.unit)
		assert.equal(6, #model.points)
		assert.equal(Run.Market(db.runs[3]), model.points[3].value)
		assert.equal(3, model.points[3].index)
		assert.equal(db.runs[3].id, model.points[3].key)
		assert.equal(db.runs[3].startAt, model.points[3].at)
		assert.equal(1, model.points[3].n)
		assert.is_false(model.points[3].open)
	end)

	it("groups a long session by hour", function()
		for i = 0, 24 do
			run(MONDAY + i * 600, (i + 1) * 100)
		end
		local model = Graph.Points(db, MONDAY + DAY, { session = 1 })
		assert.equal("hour", model.unit)
		local total = 0
		for _, point in ipairs(model.points) do
			total = total + point.n
			assert.equal(point.n, #point.runs)
			assert.equal(mean(point.runs), point.value)
			assert.equal(point.runs[1].startAt, point.at)
			assert.equal(os.date("%Y-%m-%d %H", point.runs[1].startAt), point.key)
		end
		assert.equal(25, total)
		assert.is_true(#model.points < 25)
	end)

	it("climbs the ladder for all time", function()
		-- 25 runs over 3 sessions, two hours apart.
		for i = 0, 24 do
			run(MONDAY + math.floor(i / 9) * 7200 + (i % 9) * 300, 500)
		end
		local model = Graph.Points(db, MONDAY + DAY, {})
		assert.equal("session", model.unit)
		assert.equal(3, #model.points)

		-- 25 sessions on 10 days, some sharing a day.
		db = { runs = {} }
		local n = 0
		for d = 0, 9 do
			for k = 0, (d < 5 and 2 or 1) do
				run(MONDAY + d * DAY + k * 3600, 500)
				n = n + 1
			end
		end
		assert.equal(25, n)
		model = Graph.Points(db, MONDAY + 20 * DAY, {})
		assert.equal("day", model.unit)
		assert.equal(10, #model.points)

		-- 25 sessions on 25 consecutive days.
		db = { runs = {} }
		for d = 0, 24 do
			run(MONDAY + d * DAY, 500)
		end
		model = Graph.Points(db, MONDAY + 30 * DAY, {})
		assert.equal("week", model.unit)
		assert.equal(4, #model.points)
		assert.equal(Graph.Monday(MONDAY), model.points[1].key)
	end)

	it("keeps months even past 20 points", function()
		for m = 1, 25 do
			run(os.time({ year = 2024, month = m, day = 15, hour = 12 }), 500)
		end
		local model = Graph.Points(db, os.time({ year = 2027, month = 1, day = 1 }), {})
		assert.equal("month", model.unit)
		assert.equal(25, #model.points)
	end)

	it("leaves the open run out of the average", function()
		for i = 1, 3 do
			run(MONDAY + i * 300, i * 1000)
		end
		Run.Enter(db, MONDAY + 2000, "Me", false)
		Run.Money(db, MONDAY + 2010, 99999, false)
		local model = Graph.Points(db, MONDAY + 2020, { session = 1 })
		assert.equal(mean(db.runs), model.avg)
		assert.equal(3, model.avgRuns)
		assert.equal(4, #model.points)
		assert.is_true(model.points[4].open)
		assert.is_false(model.points[3].open)
	end)

	it("averages the panel over its session only", function()
		run(MONDAY, 100000)
		run(MONDAY + 7200, 2000)
		run(MONDAY + 7200 + 600, 4000)
		local model = Graph.Points(db, MONDAY + DAY, { panel = true, session = 2 })
		assert.equal(3000, model.avg)
		assert.equal(2, model.avgRuns)
		assert.equal(2, #model.points)
	end)

	it("shows the last 12 runs in the panel, or all", function()
		for i = 1, 20 do
			run(MONDAY + i * 600, i * 100)
		end
		local model = Graph.Points(db, MONDAY + DAY, { panel = true, session = 1 })
		assert.equal("run", model.unit)
		assert.equal(12, #model.points)
		assert.equal(db.runs[20].id, model.points[12].key)
		assert.equal(9, model.points[1].index)
		assert.equal(20, model.points[12].index)

		model = Graph.Points(db, MONDAY + DAY, { panel = true, all = true, session = 1 })
		assert.equal("run", model.unit)
		assert.equal(20, #model.points)
	end)

	it("handles one open run and no closed runs", function()
		Run.Enter(db, MONDAY, "Me", false)
		local model = Graph.Points(db, MONDAY + 10, {})
		assert.is_nil(model.avg)
		assert.equal(0, model.avgRuns)
		assert.equal(1, #model.points)
		assert.is_true(model.points[1].open)
	end)

	it("handles no runs", function()
		local model = Graph.Points(db, MONDAY, {})
		assert.equal(0, #model.points)
		assert.is_nil(model.avg)
	end)

	describe("Monday", function()
		local function at(day, hour)
			return os.time({ year = 2026, month = 1, day = day, hour = hour, min = 30 })
		end

		it("maps a Wednesday to the Monday two days earlier", function()
			assert.equal(os.time({ year = 2026, month = 1, day = 5, hour = 0 }), Graph.Monday(at(7, 15)))
		end)

		it("maps a Monday to itself at midnight", function()
			assert.equal(os.time({ year = 2026, month = 1, day = 5, hour = 0 }), Graph.Monday(at(5, 9)))
		end)

		it("maps a Sunday to six days earlier", function()
			assert.equal(os.time({ year = 2026, month = 1, day = 5, hour = 0 }), Graph.Monday(at(11, 23)))
		end)
	end)
end)
