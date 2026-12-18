describe("Lockout", function()
	local ns, Run, Lockout, db
	local T = os.time({ year = 2026, month = 1, day = 5, hour = 20 })
	local TONIGHT = { 0, 907, 1728, 2554, 3330 }

	before_each(function()
		ns = LoadModel()
		Run, Lockout = ns.Run, ns.Lockout
		db = { runs = {}, instances = {}, blocks = {}, lastInstance = {} }
	end)

	local function run(startAt, char)
		Run.Enter(db, startAt, char or "Me", false)
		Run.Money(db, startAt + 60, 1000, false) -- a run with no loot is not saved
		Run.Leave(db, startAt + 90)
		Run.Finish(db)
	end

	local function tonight(char)
		for _, offset in ipairs(TONIGHT) do
			run(T + offset, char)
		end
	end

	it("tonight caps", function()
		tonight()
		local state = Lockout.State(db, T + 3400, "Me")
		assert.equal(5, state.used)
		assert.is_true(state.capped)
		assert.equal(T + 3600, state.nextAt)
		assert.equal(5, #state.slots)
		assert.equal("Maraudon", state.slots[1].name)
	end)

	it("frees after an hour", function()
		tonight()
		local state = Lockout.State(db, T + 3601, "Me")
		assert.equal(4, state.used)
		assert.is_false(state.capped)
		assert.is_nil(state.nextAt)
		assert.equal(0, Lockout.State(db, T + 20000, "Me").used)
	end)

	it("counts per character", function()
		run(T, "Me")
		run(T + 100, "Alt")
		run(T + 200, "Me")
		run(T + 300, "Alt")
		run(T + 400, "Alt")
		assert.equal(2, Lockout.State(db, T + 500, "Me").used)
		assert.equal(3, Lockout.State(db, T + 500, "Alt").used)
	end)

	it("does not count a re-entry", function()
		Run.Enter(db, T, "Me", false)
		Run.Leave(db, T + 60)
		Run.Enter(db, T + 120, "Me", true)
		assert.equal(1, Lockout.State(db, T + 200, "Me").used)
	end)

	it("counts other dungeons once", function()
		assert.is_true(Lockout.Note(db, T, "Me", "Scarlet Monastery"))
		assert.is_false(Lockout.Note(db, T + 60, "Me", "Scarlet Monastery"))
		Lockout.Reset(db, "Scarlet Monastery")
		assert.is_true(Lockout.Note(db, T + 120, "Me", "Scarlet Monastery"))
		assert.is_true(Lockout.Note(db, T + 180, "Me", "Uldaman"))
		local state = Lockout.State(db, T + 200, "Me")
		assert.equal(3, state.used)
		assert.equal("Scarlet Monastery", state.slots[1].name)
		assert.equal("Uldaman", state.slots[3].name)
	end)

	it("merges blocks close together", function()
		assert.is_true(Lockout.Block(db, T, "Me"))
		assert.is_false(Lockout.Block(db, T + 30, "Me"))
		assert.equal(1, #db.blocks)
		assert.is_true(Lockout.Block(db, T + 150, "Me"))
		assert.equal(2, #db.blocks)
	end)

	it("prunes old instance entries and keeps blocks", function()
		Lockout.Note(db, T, "Me", "Scarlet Monastery")
		Lockout.Block(db, T, "Me")
		Lockout.Prune(db, T + 7201)
		assert.equal(0, #db.instances)
		assert.equal(1, #db.blocks)
	end)

	it("copes with a save that has no lists", function()
		db.instances, db.blocks, db.lastInstance = nil, nil, nil
		assert.equal(0, Lockout.State(db, T, "Me").used)
		assert.is_true(Lockout.Note(db, T, "Me", "Uldaman"))
	end)
end)
