describe("Junk", function()
	local Junk
	local known = { [100] = true }
	local KEEP = 3000

	before_each(function()
		local ns = LoadModel()
		Junk = LoadAddonFile("src/Junk.lua", ns).Junk
	end)

	it("allows a grey that was looted in the instance", function()
		assert.is_true(Junk.Allowed({ itemID = 100, quality = 0, stackCount = 3 }, nil, known, KEEP))
	end)

	it("never allows anything that is not grey", function()
		for quality = 1, 5 do
			assert.is_false(Junk.Allowed({ itemID = 100, quality = quality, stackCount = 1 }, nil, known, KEEP))
		end
		assert.is_false(Junk.Allowed({ itemID = 100, stackCount = 1 }, nil, known, KEEP))
	end)

	it("never allows a grey it did not see looted", function()
		assert.is_false(Junk.Allowed({ itemID = 200, quality = 0, stackCount = 1 }, nil, known, KEEP))
	end)

	it("keeps a grey the auction house values", function()
		assert.is_false(Junk.Allowed({ itemID = 100, quality = 0, stackCount = 2 }, 1500, known, KEEP))
		assert.is_true(Junk.Allowed({ itemID = 100, quality = 0, stackCount = 1 }, 1500, known, KEEP))
	end)

	it("leaves a locked or empty slot alone", function()
		assert.is_false(Junk.Allowed({ itemID = 100, quality = 0, stackCount = 1, isLocked = true }, nil, known, KEEP))
		assert.is_false(Junk.Allowed(nil, nil, known, KEEP))
		assert.is_false(Junk.Allowed({ quality = 0 }, nil, known, KEEP))
	end)
end)
