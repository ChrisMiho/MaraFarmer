local _, ns = ...

-- The on-screen tracker: a small draggable panel with the current run's timer,
-- boss splits and gold, and the session's gold per hour. Drawn from plain
-- textures and stock fonts; no frame templates.

local Run, Stats, Data = ns.Run, ns.Stats, ns.Data

local UI = {}
ns.UI = UI

local WIDTH, PAD, LINE = 230, 8, 14
local MAX_LINES = 16

local frame, lines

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
		local x, y = self:GetCenter()
		local px, py = UIParent:GetCenter()
		if x and px then
			ns.db.hud.x = math.floor(x - px + 0.5)
			ns.db.hud.y = math.floor(y - py + 0.5)
		end
	end)

	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.6)

	lines = {}
	for i = 1, MAX_LINES do
		local left = frame:CreateFontString(nil, "OVERLAY", i == 1 and "GameFontNormal" or "GameFontHighlightSmall")
		left:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -PAD - (i - 1) * LINE)
		left:SetJustifyH("LEFT")
		local right = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, -PAD - (i - 1) * LINE)
		right:SetJustifyH("RIGHT")
		lines[i] = { left = left, right = right }
	end

	-- The timer ticks once a second while the panel is up.
	local since = 0
	frame:SetScript("OnUpdate", function(_, dt)
		since = since + dt
		if since >= 1 then
			since = 0
			UI.Refresh()
		end
	end)

	local hud = ns.db.hud
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "CENTER", hud.x, hud.y)
end

local GREY, GREEN = "|cff888888", "|cff40d040"

-- What the panel says, as { { left, right } }. Split out so it can be tested.
function UI.Lines(db, now)
	local out = {}
	local function add(left, right)
		out[#out + 1] = { left or "", right or "" }
	end

	local run = db.open
	local all = Stats.Compute(db, now)
	local session = db.session and Stats.Compute(db, now, db.session.id)

	if run then
		local state = run.inside and "" or (GREY .. " (out)|r")
		add("MaraFarmer", "Run #" .. run.id .. state)
		local best = all.bestClear and ("best " .. ns.Duration(all.bestClear)) or ""
		add(ns.Duration(Run.Duration(run, now)), GREY .. best .. "|r")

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

		add("This run", ns.Money(Run.Gold(run)))
		add(GREY .. "  coin / items|r", ns.Money(run.coin) .. GREY .. " / |r" .. ns.Money(run.itemValue))
		add(GREY .. "  extra mobs looted|r", tostring(run.trashTotal))
	else
		add("MaraFarmer", GREY .. "waiting for a run|r")
	end

	if session and session.runs > 0 then
		add("Session", session.runs .. (session.runs == 1 and " run" or " runs"))
		add(GREY .. "  gold|r", ns.Money(session.gold))
		add(GREY .. "  per hour|r", session.perHour and ns.Money(session.perHour) or "-")
		if session.avgClear then
			add(GREY .. "  avg clear|r", ns.Duration(session.avgClear))
		end
	end
	return out
end

function UI.Refresh()
	if not frame or not frame:IsShown() then
		return
	end
	local content = UI.Lines(ns.db, ns.Now())
	for i = 1, MAX_LINES do
		local row = content[i]
		lines[i].left:SetText(row and row[1] or "")
		lines[i].right:SetText(row and row[2] or "")
	end
	frame:SetHeight(PAD * 2 + math.min(#content, MAX_LINES) * LINE)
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

function UI.Toggle()
	if frame and frame:IsShown() then
		UI.Hide()
	else
		UI.Show()
	end
end

function UI.ResetPosition()
	ns.db.hud.x, ns.db.hud.y = ns.defaults.hud.x, ns.defaults.hud.y
	if frame then
		frame:ClearAllPoints()
		frame:SetPoint("CENTER", UIParent, "CENTER", ns.db.hud.x, ns.db.hud.y)
	end
end
