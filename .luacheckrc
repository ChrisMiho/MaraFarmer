std = "lua51"
max_line_length = 120
codes = true

exclude_files = {
	"Libs/",
	".release/",
	".lua/",      -- Lua installed by CI
	".luarocks/", -- LuaRocks installed by CI
	".luacheckrc",
	".claude/worktrees/",
	".superpowers/",
}

-- Globals this addon creates
globals = {
	"MaraFarmerDB",
	"SLASH_MARAFARMER1",
	"SLASH_MARAFARMER2",
	"SlashCmdList",
}

-- WoW API this addon reads. Add each new API here as it is used, so a typo in
-- an API name fails lint instead of failing in game.
read_globals = {
	"C_AddOns",
	"C_Item",
	"C_Timer",
	"CreateFrame",
	"GetAddOnMetadata",
	"GetInstanceInfo",
	"GetItemInfo",
	"GetLootSourceInfo",
	"GetMoney",
	"GetNumLootItems",
	"GetServerTime",
	"INSTANCE_RESET_SUCCESS",
	"LOOT_ITEM_SELF",
	"LOOT_ITEM_SELF_MULTIPLE",
	"UIParent",
	"UnitGUID",
	"UnitIsDeadOrGhost",
	"UnitName",
	"date",
	"issecretvalue",
	"time",
}

files["spec/"] = {
	std = "+busted",
	read_globals = { "LoadAddonFile", "LoadModel" },
}

files["spec/helper.lua"] = {
	globals = { "LoadAddonFile", "LoadModel" },
}
