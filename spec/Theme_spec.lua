describe("Theme", function()
	local ns, Theme

	before_each(function()
		ns = LoadModel()
		Theme = ns.Theme
	end)

	it("follows the faction until a theme is chosen", function()
		assert.equal("horde", Theme.Key({ hud = {} }, "Horde"))
		assert.equal("alliance", Theme.Key({ hud = {} }, "Alliance"))
		assert.equal("neutral", Theme.Key({ hud = {} }, nil))
		assert.equal("neutral", Theme.Key({ hud = { theme = "neutral" } }, "Horde"))
		assert.equal("horde", Theme.Key({ hud = { theme = "bogus" } }, "Horde"))
		assert.equal("neutral", Theme.Key({}, nil))
	end)

	it("has every colour in every theme", function()
		for _, key in ipairs(Theme.ORDER) do
			local t = Theme.Get(key)
			for _, k in ipairs({ "bg", "panel", "accent", "accent2", "text", "muted", "pos", "neg", "hdr1", "hdr2" }) do
				assert.is_number(t[k][1], key .. "." .. k)
			end
			for _, k in ipairs(ns.Stats.BUCKETS) do assert.is_table(t.bar[k], key .. ".bar." .. k) end
			assert.is_string(t.crest.texture)
			assert.equal(4, #t.crest.coords)
			assert.is_string(Theme.LABELS[key])
		end
	end)

	it("converts hex to 0..1 colour", function()
		local r, g, b = Theme.Hex("FFD100")
		assert.equal(1, r)
		assert.near(0.819, g, 0.001)
		assert.equal(0, b)
	end)

	it("takes its values from the spec, other in the muted colour", function()
		local t = Theme.Get("horde")
		assert.same({ Theme.Hex("B3261E") }, t.accent)
		assert.same({ Theme.Hex("A8A29A") }, t.bar.mine)
		assert.same(t.muted, t.bar.other)
		assert.same({ Theme.Hex("FFD100") }, t.money.gold)
	end)
end)
