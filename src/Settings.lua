local _, ns = ...

-- The settings window, opened from the panel's cog or /mf config. Plain
-- textures and stock fonts, like the rest of the UI.

local Data = ns.Data

local Settings = {}
ns.Settings = Settings

local WIDTH, PAD, ROW = 380, 12, 22
local MIN_VALUE = 0

local frame
local refreshers = {}

local function Refresh()
	for _, fn in ipairs(refreshers) do
		fn()
	end
	ns.UI.Refresh()
end

-- A tick box: a small square and a label, both clickable.
local function Check(parent, x, y, width, label, get, set)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, ROW - 4)
	button:SetPoint("TOPLEFT", x, y)
	local box = button:CreateTexture(nil, "BACKGROUND")
	box:SetSize(14, 14)
	box:SetPoint("LEFT")
	box:SetColorTexture(1, 1, 1, 0.12)
	local tick = button:CreateTexture(nil, "ARTWORK")
	tick:SetSize(8, 8)
	tick:SetPoint("CENTER", box, "CENTER")
	tick:SetColorTexture(1, 0.82, 0, 1)
	local hover = button:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	hover:SetColorTexture(1, 0.82, 0, 0.12)
	local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("LEFT", box, "RIGHT", 6, 0)
	text:SetText(label)
	button:SetScript("OnClick", function()
		ns.Protect(function()
			set(not get())
			Refresh()
		end)
	end)
	refreshers[#refreshers + 1] = function()
		tick:SetShown(get() and true or false)
	end
	return button
end

-- A money amount with - and + beside it.
local function Stepper(parent, y, label, step, get, set)
	local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("TOPLEFT", PAD + 20, y - 3)
	text:SetText(label)
	local plus = ns.UI.Button(parent, "+", 20, function()
		set(get() + step)
		Refresh()
	end)
	plus:SetPoint("TOPRIGHT", -PAD, y)
	local value = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	value:SetPoint("RIGHT", plus, "LEFT", -8, 0)
	value:SetWidth(64)
	value:SetJustifyH("RIGHT")
	local minus = ns.UI.Button(parent, "-", 20, function()
		set(math.max(MIN_VALUE, get() - step))
		Refresh()
	end)
	minus:SetPoint("RIGHT", value, "LEFT", -8, 0)
	refreshers[#refreshers + 1] = function()
		value:SetText(ns.Money(get()))
	end
end

local function Heading(parent, y, label)
	local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	text:SetPoint("TOPLEFT", PAD, y)
	text:SetText(label)
end

local function Build()
	frame = CreateFrame("Frame", "MaraFarmerSettings", UIParent)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()
	if UISpecialFrames then
		tinsert(UISpecialFrames, "MaraFarmerSettings") -- Escape closes it
	end

	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.88)

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", PAD, -PAD)
	title:SetText("MaraFarmer settings")
	local close = ns.UI.Button(frame, "Close", 50, function()
		frame:Hide()
	end)
	close:SetPoint("TOPRIGHT", -PAD, -PAD)

	local db = ns.db
	local y = -PAD - 32
	local full = WIDTH - PAD * 2

	Heading(frame, y, "Sounds")
	y = y - ROW
	Check(frame, PAD, y, full, "Play sounds", function()
		return db.sounds.on
	end, function(on)
		db.sounds.on = on
	end)
	y = y - ROW
	Stepper(frame, y, "Coin for a drop worth", 500, function()
		return db.sounds.good
	end, function(value)
		db.sounds.good = math.min(value, db.sounds.great)
	end)
	y = y - ROW
	Stepper(frame, y, "Cha-ching for a drop worth", 5000, function()
		return db.sounds.great
	end, function(value)
		db.sounds.great = math.max(value, db.sounds.good)
	end)
	y = y - ROW
	local note = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	note:SetPoint("TOPLEFT", PAD + 20, y - 3)
	note:SetText("An epic always plays its own sound, a choir.")
	local test = ns.UI.Button(frame, "Test sounds", 84, function()
		ns.Sound.Test()
	end)
	test:SetPoint("TOPRIGHT", -PAD, y)

	y = y - ROW
	Check(frame, PAD, y, full, "Value drops at Auctionator's price when it beats the vendor", function()
		return db.useAuction
	end, function(on)
		db.useAuction = on
	end)

	y = y - ROW - 8
	Heading(frame, y, "Grey items")
	y = y - ROW
	Check(frame, PAD, y, full, "Destroy greys looted in Maraudon as I go (cannot be undone)", function()
		return db.junkAuto
	end, function(on)
		db.junkAuto = on
		if on then
			ns.Junk.Auto()
		end
	end)
	y = y - ROW
	local sweep = ns.UI.Button(frame, "Destroy greys now", 120, function()
		ns.Junk.Sweep(true)
	end, "Destroys the grey items in your bags that you looted in Maraudon. Other greys are left alone.")
	sweep:SetPoint("TOPLEFT", PAD + 20, y)

	y = y - ROW - 8
	Heading(frame, y, "A run is cleared when these are dead")
	y = y - ROW
	local half = full / 2
	for i, id in ipairs(Data.order) do
		local column = (i - 1) % 2
		Check(frame, PAD + column * half, y, half, Data.bosses[id], function()
			return db.route[id]
		end, function(on)
			db.route[id] = on or nil
		end)
		if column == 1 or i == #Data.order then
			y = y - ROW
		end
	end

	y = y - 8
	Heading(frame, y, "Look and motion")
	y = y - ROW
	-- Four ticks that act as radio buttons: a click always picks that one.
	local choices = { { nil, "Auto (your faction)" } }
	for _, key in ipairs(ns.Theme.ORDER) do
		choices[#choices + 1] = { key, ns.Theme.LABELS[key] }
	end
	for i, choice in ipairs(choices) do
		local column = (i - 1) % 2
		Check(frame, PAD + column * half, y, half, choice[2], function()
			return db.hud.theme == choice[1]
		end, function()
			db.hud.theme = choice[1]
			ns.UI.ApplyTheme()
		end)
		if column == 1 or i == #choices then
			y = y - ROW
		end
	end
	Check(frame, PAD, y, full, "Reduce motion (no count-up, fades or chips)", function()
		return db.hud.reduceMotion
	end, function(on)
		db.hud.reduceMotion = on
	end)
	y = y - ROW
	Check(frame, PAD, y, full, "Pop up good drops under the panel", function()
		return db.hud.toasts ~= false
	end, function(on)
		db.hud.toasts = on
	end)
	y = y - ROW
	Check(frame, PAD, y, full, "Shimmer on the panel's crest", function()
		return db.hud.shimmer
	end, function(on)
		db.hud.shimmer = on
	end)

	y = y - ROW - 8
	Heading(frame, y, "Panel")
	y = y - ROW
	Check(frame, PAD, y, full, "Lock the panel in place", function()
		return db.hud.locked
	end, function(on)
		ns.UI.SetLocked(on)
	end)
	y = y - ROW
	Check(frame, PAD, y, full, "Click-through (the panel ignores the mouse)", function()
		return db.hud.clickThrough
	end, function(on)
		ns.UI.SetClickThrough(on)
	end)
	y = y - ROW
	Check(frame, PAD, y, full, "Show the panel when a run starts", function()
		return db.hud.auto
	end, function(on)
		db.hud.auto = on
	end)
	y = y - ROW
	Check(frame, PAD, y, full, "Print tracking notes in chat (for troubleshooting)", function()
		return db.debug
	end, function(on)
		db.debug = on
	end)
	y = y - ROW - 4
	local position = ns.UI.Button(frame, "Reset panel position", 140, function()
		ns.UI.ResetPosition()
		ns.UI.Show()
	end)
	position:SetPoint("TOPLEFT", PAD, y)

	frame:SetSize(WIDTH, -y + ROW + PAD)
end

function Settings.Toggle()
	if not frame then
		Build()
	end
	if frame:IsShown() then
		frame:Hide()
	else
		Refresh()
		frame:Show()
	end
end
