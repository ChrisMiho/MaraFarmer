describe("Sound", function()
	local Sound
	local cfg = { good = 10000, great = 30000 }

	before_each(function()
		local ns = LoadModel()
		Sound = LoadAddonFile("src/Sound.lua", ns).Sound
	end)

	it("picks by what the drop sells for", function()
		assert.is_nil(Sound.Pick(3, 9999, cfg))
		assert.equal("coin", Sound.Pick(3, 10000, cfg))
		assert.equal("coin", Sound.Pick(1, 29999, cfg))
		assert.equal("chaching", Sound.Pick(3, 30000, cfg))
	end)

	it("gives an epic its own sound whatever it sells for", function()
		assert.equal("epic", Sound.Pick(4, 0, cfg))
		assert.equal("epic", Sound.Pick(5, 999999, cfg))
	end)

	it("is heard only for boss loot, not mobs, chests or gathering", function()
		assert.is_true(Sound.Heard("boss", nil))
		assert.is_false(Sound.Heard("mob", nil))
		assert.is_false(Sound.Heard("other", nil))
		assert.is_false(Sound.Heard(nil, nil))
		assert.is_false(Sound.Heard("boss", "skin"))
		assert.is_false(Sound.Heard("mob", "mine"))
	end)

	it("plays only the best sound of drops that arrive together", function()
		-- Gizlock: a 40s pattern then a 2g rifle in the same instant
		local state = {}
		assert.is_true(Sound.Queue(state, 100, "coin"))
		assert.is_false(Sound.Queue(state, 100, "chaching"))
		assert.equal("chaching", Sound.Take(state, 100.3))
		assert.is_nil(Sound.Take(state, 100.4))
	end)

	it("skips a lesser sound just after a better one played", function()
		local state = {}
		Sound.Queue(state, 100, "chaching")
		Sound.Take(state, 100.3)
		assert.is_false(Sound.Queue(state, 101, "coin"))
		assert.is_true(Sound.Queue(state, 101, "epic"))
		assert.equal("epic", Sound.Take(state, 101.3))
		assert.is_true(Sound.Queue(state, 110, "coin"))
	end)

	it("stays quiet when the value is unknown", function()
		assert.is_nil(Sound.Pick(3, nil, cfg))
		assert.is_nil(Sound.Pick(nil, nil, cfg))
	end)
end)
