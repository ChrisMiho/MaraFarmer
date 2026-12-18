local _, ns = ...

-- The settings window, opened from the panel's cog, the window's Settings button or
-- /mf config. Four small tabs (layout A of the settings mockup, chosen by the user):
--   Look    theme swatches; the panel's lock, click-through and animations; under
--           "More" the rarely used: show on run start, crest shimmer, reset position.
--   Sounds  on / off, the coin and cha-ching thresholds as chips, a test, pop-ups.
--   Loot    auction prices, and the grey-item options (src/Junk.lua keeps its rules).
--   Route   which bosses make a clear; under "Troubleshooting" the tracking notes.
-- Every control writes the same saved field, with the same side effect, as the one
-- column it replaced; the only new field is db.hud.settingsTab, the tab last open.
--
-- The window has one fixed size, tall enough for the fullest tab with its fold
-- open, so opening a fold moves nothing and nothing scrolls. A fold is always the
-- last thing on its tab. Folds start closed each time the window opens.
--
-- Drawing: each control registers a drawer that inks it from the theme and shows
-- its saved state, so a repaint (UI.ApplyTheme) and a change are the same Draw.
-- The chips come from View.Choices (tested); the rest is proven in game only.

local Data, Theme, Anim, View = ns.Data, ns.Theme, ns.Anim, ns.View
local Kit = ns.UI.Kit
local Text, Solid, Ink, Fill, FillAll, Code = Kit.Text, Kit.Solid, Kit.Ink, Kit.Fill, Kit.FillAll, Kit.Code

local Settings = {}
ns.Settings = Settings

local WIDTH, PAD = 330, 12
local INNER = WIDTH - PAD * 2
local HEADER, TABS, FOOTER = 28, 24, 30
local TOP, BOTTOM = 10, 10                -- the body's margins
local ROW, ROW_SUB = 24, 30               -- a row, and one with a line under its label
local SECTION, SWATCH_H, CHIP_H, BOX_ROW = 20, 36, 16, 18
local SWITCH_W, SWITCH_H, KNOB = 30, 16, 12
local SLIDE, FADE, THEME_FADE = 0.15, 0.2, 0.3
local WHITE = { 1, 1, 1 }

local COIN = { 100, 1000, 5000, 10000 }
local CHACHING = { 10000, 20000, 50000, 100000 }

local TAB_LIST = {
	{ key = "look", label = "Look" },
	{ key = "sound", label = "Sounds" },
	{ key = "loot", label = "Loot" },
	{ key = "route", label = "Route" },
}

-- Short names for the swatches; Theme.LABELS has the long ones for tooltips.
local SWATCH_LABEL = { neutral = "Crystal", horde = "Horde", alliance = "Alliance" }

local frame, theme
local w = {}           -- the frame's fixed regions
local panes = {}       -- by tab key
local folds = {}       -- every collapsible, to close them on opening
local drawers = {}     -- function(t, animate) for every control
local current          -- the tab in front

--------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------

-- Inks every control from the theme and its saved state. `animate` is true after
-- a click, so a switch slides instead of jumping.
local function Draw(animate)
	if not frame then
		return
	end
	for _, fn in ipairs(drawers) do
		fn(theme, animate)
	end
end

-- After a setting changed: redraw here, and let the panel and window catch up.
local function Changed()
	Draw(true)
	ns.UI.Refresh()
end

local function Tip(owner, text)
	owner:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(text, 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	owner:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
end

--------------------------------------------------------------------------
-- Controls. Each takes the pane (or fold) and the y to place it at, and returns
-- the y below it.
--------------------------------------------------------------------------

-- A small accent-coloured heading with a rule running to the right edge.
local function Section(pane, y, label)
	local text = Text(pane, 9)
	text:SetPoint("TOPLEFT", 0, y)
	text:SetText(label:upper())
	local rule = Solid(pane, "BORDER")
	rule:SetHeight(1)
	rule:SetPoint("LEFT", text, "RIGHT", 8, 0)
	rule:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
	drawers[#drawers + 1] = function(t)
		Ink(text, t.accent2)
		Fill(rule, t.accent2, 0.25)
	end
	return y - SECTION
end

-- A row's label, with an optional smaller line under it. Returns the row's height.
local function Label(row, label, sub, warn)
	local text = Text(row, 12)
	text:SetText(label)
	local note
	if sub then
		text:SetPoint("TOPLEFT", 0, -3)
		note = Text(row, 10)
		note:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -2)
		note:SetText(sub)
	else
		text:SetPoint("LEFT", 0, 0)
	end
	drawers[#drawers + 1] = function(t)
		Ink(text, t.text)
		if note then
			Ink(note, warn and t.neg or t.muted)
		end
	end
	return sub and ROW_SUB or ROW
end

-- The switch: a 30 x 16 track with a knob that slides 0.15 s (or jumps, with
-- reduced motion) and an accent2 track when on.
local function Switch(row)
	local sw = CreateFrame("Frame", nil, row)
	sw:SetSize(SWITCH_W, SWITCH_H)
	sw:SetPoint("RIGHT", 0, 0)
	sw.track = Solid(sw, "BACKGROUND")
	sw.track:SetAllPoints()
	sw.knob = Solid(sw, "ARTWORK")
	sw.knob:SetSize(KNOB, KNOB)
	Kit.Round(sw, sw.knob)
	local OFF, ON = 2, SWITCH_W - KNOB - 2
	local function Place(x)
		sw.x = x
		sw.knob:ClearAllPoints()
		sw.knob:SetPoint("LEFT", sw, "LEFT", x, 0)
	end
	function sw.Set(on, t, animate)
		Fill(sw.track, on and t.accent2 or WHITE, on and 0.7 or 0.12)
		sw.knob:SetVertexColor(on and 1 or 0.8, on and 1 or 0.8, on and 1 or 0.8, 1)
		local to = on and ON or OFF
		if not animate or not sw.x or Anim.Reduced() or sw.x == to then
			sw:SetScript("OnUpdate", nil)
			Place(to)
			return
		end
		local from, start = sw.x, GetTime()
		sw:SetScript("OnUpdate", function()
			local p = (GetTime() - start) / SLIDE
			if p >= 1 then
				sw:SetScript("OnUpdate", nil)
				Place(to)
			else
				Place(from + (to - from) * Anim.EaseOut(p))
			end
		end)
	end
	return sw
end

-- A whole row that flips a setting; the label is part of the click.
local function SwitchRow(pane, y, label, sub, get, set, warn)
	local row = CreateFrame("Button", nil, pane)
	row:SetPoint("TOPLEFT", 0, y)
	row:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
	local height = Label(row, label, sub, warn)
	row:SetHeight(height)
	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	hover:SetColorTexture(1, 1, 1, 0.04)
	local sw = Switch(row)
	row:SetScript("OnClick", function()
		ns.Protect(function()
			set(not get())
			Changed()
		end)
	end)
	drawers[#drawers + 1] = function(t, animate)
		sw.Set(get() and true or false, t, animate)
	end
	return y - height
end

-- A label on the left and a button on the right. `danger` gives it a red edge.
local function ButtonRow(pane, y, label, text, width, onClick, tip, danger)
	local row = CreateFrame("Frame", nil, pane)
	row:SetPoint("TOPLEFT", 0, y)
	row:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
	row:SetHeight(Label(row, label))
	local button = Kit.FlatButton(row, text, width, onClick)
	button:SetPoint("RIGHT", 0, 0)
	if tip then
		Tip(button, tip)
	end
	drawers[#drawers + 1] = function(t)
		Kit.PaintButton(button, t, danger and t.neg or nil)
	end
	return y - ROW
end

-- The four theme swatches: a two-colour bar and a name. The chosen one (Auto
-- when no valid theme is saved) has an accent2 border.
local function Swatches(pane, y)
	local defs = { { key = nil, label = "Auto", tip = "Follows your faction" } }
	for _, key in ipairs(Theme.ORDER) do
		defs[#defs + 1] = { key = key, label = SWATCH_LABEL[key] or key, tip = Theme.LABELS[key] }
	end
	local gap = 6
	local width = math.floor((INNER - gap * (#defs - 1)) / #defs)
	for i, def in ipairs(defs) do
		local sw = CreateFrame("Button", nil, pane)
		sw:SetSize(width, SWATCH_H)
		sw:SetPoint("TOPLEFT", (i - 1) * (width + gap), y)
		local bar = sw:CreateTexture(nil, "ARTWORK")
		bar:SetPoint("TOPLEFT", 4, -5)
		bar:SetPoint("TOPRIGHT", -4, -5)
		bar:SetHeight(14)
		local name = Text(sw, 9, "CENTER")
		name:SetPoint("BOTTOM", 0, 4)
		name:SetText(def.label)
		local edges = Kit.Border(sw)
		local hover = sw:CreateTexture(nil, "HIGHLIGHT")
		hover:SetAllPoints()
		hover:SetColorTexture(1, 1, 1, 0.05)
		Tip(sw, def.tip)
		sw:SetScript("OnClick", function()
			ns.Protect(function()
				ns.db.hud.theme = def.key
				ns.UI.ApplyTheme()
				Changed()
			end)
		end)
		drawers[#drawers + 1] = function(t)
			-- Auto shows the faction's theme.
			local key = def.key or Theme.Key({}, ns.Call(UnitFactionGroup, "player"))
			local own = Theme.Get(key)
			Anim.Gradient(bar, "HORIZONTAL", Kit.Faded(own.accent, 1), Kit.Faded(own.accent2, 1))
			local saved = ns.db.hud.theme
			local valid = saved ~= nil and SWATCH_LABEL[saved] ~= nil
			local on = def.key == nil and not valid or def.key ~= nil and def.key == saved
			FillAll(edges, on and t.accent2 or WHITE, on and 1 or 0.12)
			Ink(name, on and t.text or t.muted)
		end
	end
	return y - SWATCH_H
end

-- Rounded-looking chips for a threshold: the presets, plus the saved value when
-- it is none of them (View.Choices). The chosen one is gold.
local function Chips(pane, y, presets, get, set)
	local pool = {}
	local function Chip(i)
		if pool[i] then
			return pool[i]
		end
		local chip = CreateFrame("Button", nil, pane)
		chip:SetHeight(CHIP_H)
		chip.text = Text(chip, 10, "CENTER")
		chip.text:SetPoint("CENTER", 0, 0)
		chip.edges = Kit.Border(chip)
		local hover = chip:CreateTexture(nil, "HIGHLIGHT")
		hover:SetAllPoints()
		hover:SetColorTexture(1, 1, 1, 0.06)
		-- Only the extra chip (a saved amount that is no preset) has a tooltip.
		chip:SetScript("OnEnter", function(self)
			if self.custom then
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText("your saved amount", 1, 1, 1, 1, true)
				GameTooltip:Show()
			end
		end)
		chip:SetScript("OnLeave", function()
			GameTooltip:Hide()
		end)
		chip:SetScript("OnClick", function(self)
			ns.Protect(function()
				set(self.value)
				Changed()
			end)
		end)
		pool[i] = chip
		return chip
	end
	drawers[#drawers + 1] = function(t)
		local x = 0
		local list = View.Choices(presets, get())
		for i, choice in ipairs(list) do
			local chip = Chip(i)
			chip.value = choice.value
			chip.custom = i > #presets
			chip.text:SetText(choice.label)
			chip:SetWidth(math.floor(chip.text:GetStringWidth() + 0.5) + 14)
			chip:ClearAllPoints()
			chip:SetPoint("TOPLEFT", x, y)
			x = x + chip:GetWidth() + 4
			FillAll(chip.edges, choice.on and t.money.gold or WHITE, choice.on and 1 or 0.14)
			Ink(chip.text, choice.on and t.money.gold or t.muted)
			chip:Show()
		end
		for i = #list + 1, #pool do
			pool[i]:Hide()
		end
	end
	return y - CHIP_H - 4
end

-- The route bosses as tick boxes in two columns. An empty route is allowed.
local function Bosses(pane, y)
	local half = INNER / 2
	for i, id in ipairs(Data.order) do
		local column = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local button = CreateFrame("Button", nil, pane)
		button:SetSize(half - 6, BOX_ROW)
		button:SetPoint("TOPLEFT", column * half, y - row * BOX_ROW)
		local box = Solid(button, "ARTWORK")
		box:SetSize(11, 11)
		box:SetPoint("LEFT", 0, 0)
		local frameBox = CreateFrame("Frame", nil, button)
		frameBox:SetAllPoints(box)
		local edges = Kit.Border(frameBox)
		local text = Text(button, 11)
		text:SetPoint("LEFT", box, "RIGHT", 6, 0)
		text:SetText(Data.bosses[id] or ("Boss #" .. tostring(id)))
		button:SetScript("OnClick", function()
			ns.Protect(function()
				ns.db.route[id] = not ns.db.route[id] or nil
				Changed()
			end)
		end)
		drawers[#drawers + 1] = function(t)
			local on = ns.db.route[id] and true or false
			Fill(box, on and t.accent2 or WHITE, on and 1 or 0)
			FillAll(edges, on and t.accent2 or WHITE, on and 1 or 0.3)
			Ink(text, on and t.text or t.muted)
		end
	end
	return y - math.ceil(#Data.order / 2) * BOX_ROW
end

-- A fold: "+ Label" that shows what follows it. Returns the frame to build its
-- rows on (the pane's size, so its y carries on from the pane's) and the y below
-- its heading. It is always the last thing on its tab.
local function Fold(pane, y, label)
	local rule = Solid(pane, "BORDER")
	rule:SetHeight(1)
	rule:SetPoint("TOPLEFT", 0, y - 6)
	rule:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
	local head = CreateFrame("Button", nil, pane)
	head:SetPoint("TOPLEFT", 0, y - 8)
	head:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
	head:SetHeight(18)
	local text = Text(head, 10)
	text:SetPoint("LEFT", 0, 0)
	local body = CreateFrame("Frame", nil, pane)
	body:SetAllPoints(pane)
	body:Hide()
	local fold = { body = body }
	function fold.Set(open)
		body:SetShown(open)
		text:SetText((open and "- " or "+ ") .. label)
	end
	fold.Set(false)
	head:SetScript("OnClick", function()
		ns.Protect(fold.Set, not body:IsShown())
	end)
	head:SetScript("OnEnter", function()
		if theme then
			Ink(text, theme.text)
		end
	end)
	head:SetScript("OnLeave", function()
		if theme then
			Ink(text, theme.muted)
		end
	end)
	drawers[#drawers + 1] = function(t)
		Fill(rule, WHITE, 0.06)
		Ink(text, t.muted)
	end
	folds[#folds + 1] = fold
	return body, y - 8 - 18 - 2
end

--------------------------------------------------------------------------
-- The tabs
--------------------------------------------------------------------------

local Contents = {} -- each tab's contents, by key: Contents[key](pane) -> its full height

function Contents.look(pane)
	local db = ns.db
	local y = Section(pane, 0, "Theme")
	y = Swatches(pane, y) - 8
	y = Section(pane, y, "Panel")
	y = SwitchRow(pane, y, "Lock in place", nil, function()
		return db.hud.locked
	end, function(on)
		ns.UI.SetLocked(on)
	end)
	y = SwitchRow(pane, y, "Click-through", "only the cog stays clickable", function()
		return db.hud.clickThrough
	end, function(on)
		ns.UI.SetClickThrough(on)
	end)
	y = SwitchRow(pane, y, "Animations", nil, function()
		return not db.hud.reduceMotion
	end, function(on)
		db.hud.reduceMotion = not on
	end)
	local more
	more, y = Fold(pane, y, "More")
	y = SwitchRow(more, y, "Show the panel when a run starts", nil, function()
		return db.hud.auto
	end, function(on)
		db.hud.auto = on
	end)
	y = SwitchRow(more, y, "Crest shimmer", nil, function()
		return db.hud.shimmer
	end, function(on)
		db.hud.shimmer = on
	end)
	y = ButtonRow(more, y, "Put the panel back", "Reset position", 96, function()
		ns.UI.ResetPosition()
		ns.UI.Show()
	end)
	return -y
end

function Contents.sound(pane)
	local db = ns.db
	local y = SwitchRow(pane, 0, "Sounds", "boss loot only, one per loot window", function()
		return db.sounds.on
	end, function(on)
		db.sounds.on = on
	end)
	y = Section(pane, y - 4, "Coin for a drop worth")
	y = Chips(pane, y, COIN, function()
		return db.sounds.good
	end, function(value)
		-- The coin never sits above the cha-ching: Sound checks the cha-ching
		-- first, so the coin could never play.
		db.sounds.good = value
		if db.sounds.great < value then
			db.sounds.great = value
		end
	end)
	y = Section(pane, y - 6, "Cha-ching for a drop worth")
	y = Chips(pane, y, CHACHING, function()
		return db.sounds.great
	end, function(value)
		db.sounds.great = value
		if db.sounds.good > value then
			db.sounds.good = value
		end
	end)
	y = ButtonRow(pane, y - 6, "Hear them", "Test sounds", 84, function()
		ns.Sound.Test()
	end, "An epic always plays its own sound, a choir.")
	y = SwitchRow(pane, y, "Pop up good drops", nil, function()
		return db.hud.toasts ~= false
	end, function(on)
		db.hud.toasts = on
	end)
	return -y
end

function Contents.loot(pane)
	local db = ns.db
	local y = SwitchRow(pane, 0, "Use auction prices", "Auctionator, after the 5% cut", function()
		return db.useAuction
	end, function(on)
		db.useAuction = on
	end)
	y = Section(pane, y - 4, "Grey items")
	y = SwitchRow(pane, y, "Destroy greys as I loot", "cannot be undone", function()
		return db.junkAuto
	end, function(on)
		db.junkAuto = on
		if on then
			ns.Junk.Auto()
		end
	end, true)
	y = ButtonRow(pane, y, "Bags full now?", "Destroy greys", 96, function()
		ns.Junk.Sweep(true)
	end, "Destroys the grey items in your bags that you looted in Maraudon. Other greys are left alone.", true)
	return -y
end

function Contents.route(pane)
	local db = ns.db
	local y = Section(pane, 0, "A run is cleared when these are dead")
	y = Bosses(pane, y)
	local trouble
	trouble, y = Fold(pane, y, "Troubleshooting")
	y = SwitchRow(trouble, y, "Print tracking notes in chat", nil, function()
		return db.debug
	end, function(on)
		db.debug = on
	end)
	return -y
end

--------------------------------------------------------------------------
-- The frame
--------------------------------------------------------------------------

local function Paint()
	local key = Theme.Key(ns.db, ns.Call(UnitFactionGroup, "player"))
	theme = Theme.Get(key)
	Anim.Gradient(w.bg, "VERTICAL", Kit.Faded(theme.bg, 0.96), Kit.Faded(theme.panel, 0.96))
	Anim.Gradient(w.header, "VERTICAL", Kit.Faded(theme.hdr2, 1), Kit.Faded(theme.hdr1, 1))
	Fill(w.rule, theme.accent2)
	FillAll(w.edges, theme.accent, 0.55)
	Fill(w.tabLine, theme.accent, 0.35)
	Fill(w.footLine, WHITE, 0.06)
	Kit.PaintCrest(w.crest, key, theme)
	Kit.PaintClose(w.close, theme)
	w.title:SetText(Code(theme.muted) .. "MARAFARMER|r " .. Code(theme.text) .. "- SETTINGS|r")
	Ink(w.footer, theme.muted)
	Kit.PaintButton(w.done, theme)
	Kit.PaintTabs(w.tabs, current, theme)
end

local function ValidTab(key)
	for _, def in ipairs(TAB_LIST) do
		if def.key == key then
			return key
		end
	end
	return TAB_LIST[1].key
end

-- Brings a tab to the front and remembers it (db.hud.settingsTab).
local function Select(key)
	key = ValidTab(key)
	local changed = key ~= current
	current = key
	ns.db.hud.settingsTab = key
	for k, pane in pairs(panes) do
		pane:SetShown(k == key)
	end
	Kit.PaintTabs(w.tabs, current, theme)
	if changed and frame:IsShown() then
		Anim.FadeIn(panes[key], FADE, 3)
	end
end

local function Build()
	frame = CreateFrame("Frame", "MaraFarmerSettings", UIParent)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	-- Always takes the mouse: click-through is for the panel, never this window.
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()
	if UISpecialFrames then
		tinsert(UISpecialFrames, "MaraFarmerSettings") -- Escape closes it
	end

	w.bg = Solid(frame, "BACKGROUND")
	w.bg:SetAllPoints()
	w.edges = Kit.Border(frame)

	-- Header: crest, title, x, and an accent2 rule under it.
	w.header = Solid(frame, "BORDER")
	w.header:SetPoint("TOPLEFT", 1, -1)
	w.header:SetPoint("TOPRIGHT", -1, -1)
	w.header:SetHeight(HEADER - 3)
	w.rule = Solid(frame, "BORDER")
	w.rule:SetPoint("TOPLEFT", w.header, "BOTTOMLEFT")
	w.rule:SetPoint("TOPRIGHT", w.header, "BOTTOMRIGHT")
	w.rule:SetHeight(2)
	w.crest = Kit.Crest(frame, 16)
	w.crest:SetPoint("LEFT", w.header, "LEFT", 8, 0)
	w.title = Text(frame, 11)
	w.title:SetPoint("LEFT", w.crest, "RIGHT", 7, 0)
	w.close = Kit.CloseButton(frame, function()
		frame:Hide()
	end)
	w.close:SetPoint("RIGHT", w.header, "RIGHT", -4, 0)

	-- The tab strip, as in the window.
	w.tabLine = Solid(frame, "BORDER")
	w.tabLine:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -(HEADER + TABS))
	w.tabLine:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -(HEADER + TABS))
	w.tabLine:SetHeight(1)
	w.tabs = Kit.Tabs(frame, w.tabLine, PAD - 4, TABS - 4, TAB_LIST, Select)

	-- Footer.
	w.footLine = Solid(frame, "BORDER")
	w.footLine:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, FOOTER)
	w.footLine:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, FOOTER)
	w.footLine:SetHeight(1)
	w.footer = Text(frame, 10)
	w.footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD, 10)
	w.footer:SetText("Changes save at once")
	w.done = Kit.FlatButton(frame, "Done", 50, function()
		frame:Hide()
	end)
	w.done:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, 6)

	-- The panes, then the one size that fits the fullest of them.
	local tallest = 0
	for _, def in ipairs(TAB_LIST) do
		local pane = CreateFrame("Frame", nil, frame)
		pane:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -(HEADER + TABS + 1 + TOP))
		pane:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, -(HEADER + TABS + 1 + TOP))
		local height = Contents[def.key](pane)
		pane:SetHeight(height)
		pane:Hide()
		panes[def.key] = pane
		tallest = math.max(tallest, height)
	end
	frame:SetSize(WIDTH, HEADER + TABS + 1 + TOP + tallest + BOTTOM + FOOTER + 1)
end

--------------------------------------------------------------------------
-- Public
--------------------------------------------------------------------------

function Settings.Toggle()
	if not frame then
		Build()
	end
	if frame:IsShown() then
		frame:Hide()
		return
	end
	for _, fold in ipairs(folds) do
		fold.Set(false)
	end
	Paint()
	current = nil
	Select(ns.db.hud.settingsTab)
	Draw(false)
	frame:Show()
end

-- Repaints in the chosen theme while open (called by UI.ApplyTheme), staying on
-- the tab in front.
function Settings.ApplyTheme()
	if not frame or not frame:IsShown() then
		return
	end
	Paint()
	Draw(false)
	Anim.FadeIn(frame, THEME_FADE, 0)
end
