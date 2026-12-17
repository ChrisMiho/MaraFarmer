describe("Util", function()
	local ns

	before_each(function()
		ns = LoadModel()
	end)

	it("formats durations", function()
		assert.equal("0:05", ns.Duration(5))
		assert.equal("4:32", ns.Duration(272))
		assert.equal("1:02:03", ns.Duration(3723))
		assert.equal("-", ns.Duration(nil))
	end)

	it("formats money", function()
		assert.equal("56c", ns.Coins(56))
		assert.equal("34s 56c", ns.Coins(3456))
		assert.equal("12g 34s", ns.Coins(123456))
		assert.equal("-1g 00s", ns.Coins(-10000))
		assert.equal("-", ns.Coins(nil))
	end)

	it("colours money without breaking the colour codes", function()
		assert.equal("|cffffd10012g|r |cffc7c7cf34s|r", ns.Money(123456))
		assert.equal("|cffc7c7cf34s|r |cffeda55f56c|r", ns.Money(3456))
		assert.equal("|cffeda55f7c|r", ns.Money(7))
	end)

	it("reads the player's own loot lines", function()
		local multiple, single = "You receive loot: %sx%d.", "You receive loot: %s."
		local link = "|cff0070dd|Hitem:17717::::::::60:::::|h[Megashot Rifle]|h|r"
		local got, count = ns.ParseLoot("You receive loot: " .. link .. ".", multiple, single)
		assert.equal(link, got)
		assert.equal(1, count)
		got, count = ns.ParseLoot("You receive loot: " .. link .. "x3.", multiple, single)
		assert.equal(link, got)
		assert.equal(3, count)
		assert.equal(17717, ns.ItemID(link))
	end)

	it("ignores other players' loot lines", function()
		local multiple, single = "You receive loot: %sx%d.", "You receive loot: %s."
		assert.is_nil(ns.ParseLoot("Alt receives loot: [Thing].", multiple, single))
	end)

	it("reads the creature id out of a GUID", function()
		assert.equal(13596, ns.NpcID("Creature-0-4372-349-1234-13596-00004A2B3C"))
		assert.is_nil(ns.NpcID("Player-4372-00ABCDEF"))
		assert.is_nil(ns.NpcID(nil))
	end)

	it("finds bosses by encounter id, name and fragment", function()
		assert.equal(13596, ns.Data.Boss(428))
		assert.equal(12237, ns.Data.Boss(nil, "Meshlok the Harvester"))
		assert.is_nil(ns.Data.Boss(9999, "Nobody"))
		assert.equal(12203, ns.Data.Find("land"))
	end)
end)
