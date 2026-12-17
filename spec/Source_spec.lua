describe("Source", function()
	local Source, pool
	local bosses = { [13596] = "Rotgrip" }
	local T = 1000

	before_each(function()
		local ns = LoadModel()
		Source = LoadAddonFile("src/Source.lua", ns).Source
		pool = Source.New()
	end)

	local function window(now)
		-- Rotgrip and one hydra looted in one window.
		Source.Add(pool, now, {
			{ item = 17732, sources = { { guid = "boss1", npc = 13596, quantity = 1 } } },
			{ item = 4306, sources = {
				{ guid = "boss1", npc = 13596, quantity = 1 },
				{ guid = "mob1", npc = 13323, quantity = 2 },
			} },
			{ sources = {
				{ guid = "boss1", npc = 13596, quantity = 300 },
				{ guid = "mob1", npc = 13323, quantity = 100 },
			} },
		}, bosses)
	end

	it("gives an item to the corpse the window showed it on", function()
		window(T)
		assert.equal("boss", Source.ClaimItem(pool, T + 1, 17732, 1))
	end)

	it("splits a stack that came from a boss and a mob", function()
		window(T)
		assert.equal("boss", Source.ClaimItem(pool, T + 1, 4306, 1))
		assert.equal("mob", Source.ClaimItem(pool, T + 1, 4306, 2))
		assert.equal("other", Source.ClaimItem(pool, T + 1, 4306, 1))
	end)

	it("splits coin in the proportions the window showed", function()
		window(T)
		assert.same({ boss = 600, mob = 200, other = 0 }, Source.ClaimCoin(pool, T + 1, 800))
		-- Claimed: the next coin has nothing to go on.
		assert.same({ boss = 0, mob = 0, other = 50 }, Source.ClaimCoin(pool, T + 2, 50))
	end)

	it("always hands back exactly the amount it was given", function()
		Source.Add(pool, T, { { sources = {
			{ guid = "a", npc = 13596, quantity = 1 },
			{ guid = "b", npc = 1, quantity = 1 },
			{ guid = "c", quantity = 1 },
		} } }, bosses)
		local split = Source.ClaimCoin(pool, T, 100)
		assert.equal(100, split.boss + split.mob + split.other)
	end)

	it("counts a window once however often it is reported", function()
		window(T)
		window(T + 1)
		assert.equal("boss", Source.ClaimItem(pool, T + 2, 17732, 1))
		assert.equal("other", Source.ClaimItem(pool, T + 2, 17732, 1))
	end)

	it("calls loot it never saw in a window other", function()
		assert.equal("other", Source.ClaimItem(pool, T, 999, 1))
		assert.equal("other", Source.ClaimItem(pool, T, nil, 1))
	end)

	it("forgets a window nobody claimed from", function()
		window(T)
		local late = T + Source.WINDOW + 1
		assert.equal("other", Source.ClaimItem(pool, late, 17732, 1))
		assert.same({ boss = 0, mob = 0, other = 70 }, Source.ClaimCoin(pool, late, 70))
	end)

	it("treats a source that is not a creature as other", function()
		Source.Add(pool, T, { { item = 8153, sources = { { guid = "node1", quantity = 1 } } } }, bosses)
		assert.equal("other", Source.ClaimItem(pool, T, 8153, 1))
	end)
end)
