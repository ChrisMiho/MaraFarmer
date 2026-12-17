local _, ns = ...

-- The on-screen tracker: a small draggable panel with the current run's timer,
-- boss splits and gold, the session's gold per hour, and a row of buttons.
-- Drawn from plain textures and stock fonts; no frame templates.

local Run, Stats, Data = ns.Run, ns.Stats, ns.Data

local UI = {}
ns.UI = UI

local WIDTH, PAD, LINE = 340, 8, 14
local COMPACT_WIDTH = 230
-- How far each of the three value columns' right edge sits from the panel's.
local COLUMNS = { 140, 66, 0 }
local MAX_LINES = 30
local BUTTON_HEIGHT = 18

local frame, lines, buttonRow, fullButtons, sizeButton

-- A flat text button. `tip` is shown on hover.
function UI.Button(parent, label, width, onClick, tip)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, BUTTON_HEIGHT)
	local bg = button:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 1, 1, 0.08)
	local hover = button:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	hover:SetColorTexture(1, 0.82, 0, 0.25)
	local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("CENTER")
	text:SetText(label)
	button.text = text
	button:SetScript("OnClick", function()
		ns.Protect(onClick)
	end)
	if tip and GameTooltip then
		button:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		button:SetScript("OnLeave", function()
			GameTooltip:Hide()
		end)
	end
	return button
end

local function Place()
	frame:ClearAllPoints()
	frame:SetPoint("TOPRIGHT", UIParent, "CENTER", ns.db.hud.rx, ns.db.hud.ry)
end

local function Build()
	frame = CreateFrame("Frame", "MaraFarmerHUD", UIParent)
	frame:SetSize(WIDTH, 100)
	frame:SetFrameStrata("MEDIUM")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local right, top = self:GetRight(), self:GetTop()
		local px, py = UIParent:GetCenter()
		if right and top and px then
			ns.db.hud.rx = math.floor(right - px + 0.5)
			ns.db.hud.ry = math.floor(top - py + 0.5)
		end
		Place() -- dragging re-anchors the frame; pin it by its corner again
	end)

	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.6)

	lines = {}
	for i = 1, MAX_LINES do
		local left = frame:CreateFontString(nil, "OVERLAY", i == 1 and "GameFontNormal" or "GameFontHighlightSmall")
		left:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -PAD - (i - 1) * LINE)
		left:SetJustifyH("LEFT")
		local cells = {}
		for column = 1, 3 do
			local cell = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			cell:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD - COLUMNS[column], -PAD - (i - 1) * LINE)
			cell:SetJustifyH("RIGHT")
			cells[column] = cell
		end
		lines[i] = { left = left, cells = cells }
	end

	buttonRow = CreateFrame("Frame", nil, frame)
	buttonRow:SetSize(WIDTH - PAD * 2, BUTTON_HEIGHT)
	buttonRow:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD, PAD)
	local history = UI.Button(buttonRow, "History", 64, function()
		ns.History.Toggle()
	end, "Earlier farming sessions and their runs.")
	history:SetPoint("LEFT", buttonRow, "LEFT", 0, 0)
	local new = UI.Button(buttonRow, "New session", 84, function()
		ns.Tracker.NewSession()
	end, "End this session and its run now. Your next run starts a fresh session; nothing is deleted.")
	new:SetPoint("LEFT", history, "RIGHT", 4, 0)
	local reset = UI.Button(buttonRow, "Reset instance", 84, function()
		ns.Tracker.ResetInstance()
	end, "Reset your dungeons, the same as the portrait menu. Needs you outside, and party leader if grouped.")
	reset:SetPoint("LEFT", new, "RIGHT", 4, 0)
	fullButtons = { history, new, reset }

	-- Switches between the small view and the detailed one.
	sizeButton = UI.Button(buttonRow, "More", 44, function()
		UI.SetCompact(not ns.db.hud.compact)
	end, "Switch between the small view and the full breakdown.")

	-- The cog: the game's own options-button art, with a plain fallback label
	-- behind it in case this client lacks the texture.
	local cog = UI.Button(buttonRow, "", BUTTON_HEIGHT, function()
		ns.Settings.Toggle()
	end, "Settings: sounds, drop values, which bosses make a clear.")
	cog:SetPoint("RIGHT", buttonRow, "RIGHT", 0, 0)
	sizeButton:SetPoint("RIGHT", cog, "LEFT", -4, 0)
	cog.text:SetText("*")
	local icon = cog:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("TOPLEFT", 1, -1)
	icon:SetPoint("BOTTOMRIGHT", -1, 1)
	icon:SetTexture("Interface\\Buttons\\UI-OptionsButton")
	if icon:GetTexture() then
		cog.text:SetText("")
	end

	-- The timer ticks once a second while the panel is up.
	local since = 0
	frame:SetScript("OnUpdate", function(_, dt)
		since = since + dt
		if since >= 1 then
			since = 0
			Run.CloseStale(ns.db, ns.Now())
			UI.Refresh()
		end
	end)

	Place()
end

local GREY, GREEN = "|cff888888", "|cff40d040"

-- What the panel says, as { { left, right } }. Split out so it can be tested.
-- The small view: which run this is, and time and gold for the run and for
-- the session. Rows are { label, "", time, gold }.
function UI.CompactLines(db, now)
	local out = {}
	local run = db.open
	local session = db.session and Stats.Compute(db, now, db.session.id)
	local count = session and session.runs or 0
	if run then
		local state = run.inside and "" or (GREY .. " (out)|r")
		out[#out + 1] = { "MaraFarmer", "", "", "Run #" .. run.id .. state }
		local time = run.clearAt and (GREEN .. ns.Duration(run.clearAt) .. "|r") or ns.Duration(Run.Time(run, now))
		out[#out + 1] = { "This run", "", time, ns.Money(Run.Gold(run)) }
	else
		out[#out + 1] = { "MaraFarmer", "", "", GREY .. "waiting for a run|r" }
	end
	if session and count > 0 then
		out[#out + 1] = { "Session" .. GREY .. " (" .. ns.Count(count, "run") .. ")|r", "",
			ns.Duration(session.elapsed), ns.Money(session.gold) }
	end
	return out
end

function UI.Lines(db, now)
	if db.hud and db.hud.compact then
		return UI.CompactLines(db, now)
	end
	local out = {}
	-- A row is a label and up to three right-aligned columns. With one value
	-- it sits in the last column.
	local function add(left, a, b, c)
		if b == nil and c == nil then
			out[#out + 1] = { left or "", "", "", a or "" }
		else
			out[#out + 1] = { left or "", a or "", b or "", c or "" }
		end
	end

	local run = db.open
	local all = Stats.Compute(db, now)
	local session = db.session and Stats.Compute(db, now, db.session.id)

	if run then
		local state = run.inside and "" or (GREY .. " (out)|r")
		add("MaraFarmer", "Run #" .. run.id .. state)
		-- The run's timer stops when the last route boss dies; the session's
		-- clock below keeps going.
		local best = all.bestClear and (GREY .. "best " .. ns.Duration(all.bestClear) .. "|r") or ""
		if run.clearAt then
			add(GREEN .. ns.Duration(run.clearAt) .. "  cleared|r", best)
		else
			add(ns.Duration(Run.Time(run, now)), best)
		end

		local shown = {}
		for _, id in ipairs(Data.order) do
			local kill = Run.Killed(run, id)
			if kill or db.route[id] then
				shown[id] = true
				if kill then
					local fight = kill.fight and (GREY .. "  " .. ns.Duration(kill.fight) .. " fight|r") or ""
					add(GREEN .. Data.bosses[id] .. "|r", ns.Duration(kill.at) .. fight)
				else
					add(GREY .. Data.bosses[id] .. "|r", GREY .. "-|r")
				end
			end
		end
		for _, kill in ipairs(run.kills) do
			if not shown[kill.id] then
				add(GREEN .. tostring(kill.name) .. "|r", ns.Duration(kill.at))
			end
		end

		-- Where the run's gold came from: vendor value, value at auction
		-- prices where better, and each bucket's share of the vendor gold.
		local known = db.profs and db.profs[run.char]
		local gold = Run.Gold(run)
		add("This run", GREY .. "vendor|r", GREY .. "auction|r", GREY .. "share|r")
		for _, row in ipairs(Stats.Rows(Stats.RunBuckets(run), Run.Market(run), known)) do
			local label = GREY .. "  " .. row.label .. "|r"
			if row.key ~= "coin" and row.key ~= "other" then
				label = label .. GREY .. " (" .. row.count .. ")|r"
			end
			add(label, ns.Money(row.vendor), ns.Money(row.market), string.format("%d%%", row.share * 100 + 0.5))
		end
		add("  Total", ns.Money(gold), ns.Money(Run.Market(run)), "")
		if run.clearAt then
			add(GREY .. "  since the clear|r", ns.Duration(now - run.startAt - run.clearAt))
		end
	else
		add("MaraFarmer", GREY .. "waiting for a run|r")
	end

	if session and session.runs > 0 then
		local known = db.profs and run and db.profs[run.char]
		local hours = session.elapsed / 3600
		add("Session", ns.Count(session.runs, "run") .. ", " .. ns.Duration(session.elapsed))
		if session.avgClear then
			add(GREY .. "  average clear|r", ns.Duration(session.avgClear))
		end
		-- Per bucket: the average a run, and what it adds to the hourly rate
		-- at vendor and at auction prices.
		add("", GREY .. "a run|r", GREY .. "an hour|r", GREY .. "auction|r")
		for _, row in ipairs(Stats.Rows(session.buckets, session.market, known)) do
			add(GREY .. "  " .. row.label .. "|r", ns.Money(row.vendor / session.runs),
				hours > 0 and ns.Money(row.vendor / hours) or "-",
				hours > 0 and ns.Money(row.market / hours) or "-")
		end
		add("  Total", ns.Money(session.gold / session.runs),
			session.perHour and ns.Money(session.perHour) or "-",
			session.marketPerHour and ns.Money(session.marketPerHour) or "-")
	end
	return out
end

function UI.Refresh()
	if ns.History then
		ns.History.Refresh()
	end
	if not frame or not frame:IsShown() then
		return
	end
	local compact = ns.db.hud.compact
	local width = compact and COMPACT_WIDTH or WIDTH
	frame:SetWidth(width)
	buttonRow:SetWidth(width - PAD * 2)
	for _, button in ipairs(fullButtons) do
		button:SetShown(not compact)
	end
	sizeButton.text:SetText(compact and "More" or "Less")
	local content = UI.Lines(ns.db, ns.Now())
	for i = 1, MAX_LINES do
		local row = content[i]
		lines[i].left:SetText(row and row[1] or "")
		for column = 1, 3 do
			lines[i].cells[column]:SetText(row and row[column + 1] or "")
		end
	end
	frame:SetHeight(PAD * 3 + math.min(#content, MAX_LINES) * LINE + BUTTON_HEIGHT)
end

function UI.Show()
	if not frame then
		Build()
	end
	ns.db.hud.shown = true
	frame:Show()
	UI.Refresh()
end

function UI.Hide()
	ns.db.hud.shown = false
	if frame then
		frame:Hide()
	end
end

function UI.SetCompact(compact)
	ns.db.hud.compact = compact and true or false
	UI.Show()
end

function UI.Toggle()
	if frame and frame:IsShown() then
		UI.Hide()
	else
		UI.Show()
	end
end

function UI.ResetPosition()
	ns.db.hud.rx, ns.db.hud.ry = ns.defaults.hud.rx, ns.defaults.hud.ry
	if frame then
		Place()
	end
end
