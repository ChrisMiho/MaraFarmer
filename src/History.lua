local _, ns = ...

-- The history window: every farming session, newest first; click one for its
-- runs. Plain textures and stock fonts, paged instead of scrolled, so it needs
-- no frame templates.

local Run, Stats = ns.Run, ns.Stats

local History = {}
ns.History = History

local WIDTH, HEIGHT, PAD = 620, 330, 10
local ROW, ROWS = 18, 12

-- Column left edges and headings for the two views.
local SESSIONS = {
	{ 0, "Session" }, { 120, "Length" }, { 185, "Runs" }, { 230, "Clears" }, { 285, "Gold" },
	{ 370, "Per hour" }, { 455, "Avg clear" }, { 530, "Best clear" },
}
local RUNS = {
	{ 0, "Run" }, { 50, "Started" }, { 120, "Run time" }, { 185, "Inside" }, { 250, "To next" },
	{ 315, "Gold" }, { 400, "Bosses" }, { 455, "Mobs" }, { 500, "Deaths" },
}

local view = { session = nil, page = 1 }
local frame, title, footer, headers, rows, back, prev, next, pageText

-- What the window shows: { title, columns, rows = { { cells, session } }, footer }.
-- Split out so it can be tested.
function History.Content(db, now, sessionID)
	if not sessionID then
		local content = { title = "Farming sessions", columns = SESSIONS, rows = {} }
		for _, session in ipairs(Stats.Sessions(db, now)) do
			local s = session.stats
			content.rows[#content.rows + 1] = {
				session = session.id,
				cells = {
					date("%b %d %H:%M", session.startAt) .. (session.live and " |cff40d040*|r" or ""),
					ns.Duration(s.elapsed),
					tostring(s.runs),
					tostring(s.clears),
					ns.Money(s.gold),
					s.perHour and ns.Money(s.perHour) or "-",
					s.avgClear and ns.Duration(s.avgClear) or "-",
					s.bestClear and ns.Duration(s.bestClear) or "-",
				},
			}
		end
		local all = Stats.Compute(db, now)
		if all.runs == 0 then
			content.footer = "No runs recorded yet. Walk into Maraudon to start one."
		else
			content.footer = string.format("All time: %s, %s, %s an hour. Click a session for its runs.  * = current",
				ns.Count(all.runs, "run"), ns.Money(all.gold), all.perHour and ns.Money(all.perHour) or "-")
		end
		return content
	end

	local runs = Stats.Runs(db, sessionID)
	local s = Stats.Compute(db, now, sessionID)
	local first = runs[1]
	local content = {
		title = "Session of " .. (first and date("%b %d %H:%M", first.startAt) or "?"),
		columns = RUNS,
		rows = {},
	}
	local sessionEnd = first and (first.startAt + s.elapsed) or now
	for i, run in ipairs(runs) do
		-- To next: from walking in to the next run's start, so the vendor and bank
		-- trip counts; the last run goes on to the end of the session.
		local stop = runs[i + 1] and runs[i + 1].startAt or sessionEnd
		content.rows[#content.rows + 1] = {
			cells = {
				"#" .. run.id,
				date("%H:%M", run.startAt),
				run.clearAt and ns.Duration(run.clearAt)
					or ("|cff888888" .. ns.Duration(Run.Time(run, now)) .. " (no clear)|r"),
				ns.Duration(Run.Duration(run, now)),
				ns.Duration(math.max(stop - run.startAt, Run.Duration(run, now))),
				ns.Money(Run.Gold(run)),
				tostring(#run.kills),
				tostring(run.trashTotal),
				tostring(run.deaths),
			},
		}
	end
	content.footer = string.format("%s in %s: %s, %s an hour. Sold to vendors: %s.",
		ns.Count(s.runs, "run"), ns.Duration(s.elapsed), ns.Money(s.gold), s.perHour and ns.Money(s.perHour) or "-",
		ns.Money(s.vendored))
	return content
end

local function Build()
	frame = CreateFrame("Frame", "MaraFarmerHistory", UIParent)
	frame:SetSize(WIDTH, HEIGHT)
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
		tinsert(UISpecialFrames, "MaraFarmerHistory") -- Escape closes it
	end

	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.85)

	title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", PAD, -PAD)

	local close = ns.UI.Button(frame, "Close", 50, function()
		frame:Hide()
	end)
	close:SetPoint("TOPRIGHT", -PAD, -PAD)
	back = ns.UI.Button(frame, "< Sessions", 80, function()
		view.session, view.page = nil, 1
		History.Refresh()
	end)
	back:SetPoint("RIGHT", close, "LEFT", -6, 0)

	local top = -PAD - 30
	headers = {}
	for i = 1, 9 do
		headers[i] = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	end

	rows = {}
	for r = 1, ROWS do
		local row = CreateFrame("Button", nil, frame)
		row:SetSize(WIDTH - PAD * 2, ROW)
		row:SetPoint("TOPLEFT", PAD, top - r * ROW)
		local hover = row:CreateTexture(nil, "HIGHLIGHT")
		hover:SetAllPoints()
		hover:SetColorTexture(1, 0.82, 0, 0.15)
		row.cells = {}
		for i = 1, 9 do
			row.cells[i] = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		end
		row:SetScript("OnClick", function(self)
			if self.session then
				view.session, view.page = self.session, 1
				History.Refresh()
			end
		end)
		rows[r] = row
	end

	footer = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	footer:SetPoint("BOTTOMLEFT", PAD, PAD + 4)
	footer:SetJustifyH("LEFT")

	next = ns.UI.Button(frame, ">", 24, function()
		view.page = view.page + 1
		History.Refresh()
	end)
	next:SetPoint("BOTTOMRIGHT", -PAD, PAD)
	pageText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	pageText:SetPoint("RIGHT", next, "LEFT", -6, 0)
	prev = ns.UI.Button(frame, "<", 24, function()
		view.page = view.page - 1
		History.Refresh()
	end)
	prev:SetPoint("RIGHT", pageText, "LEFT", -6, 0)

	frame.top = top
end

function History.Refresh()
	if not frame or not frame:IsShown() then
		return
	end
	local content = History.Content(ns.db, ns.Now(), view.session)
	local pages = math.max(1, math.ceil(#content.rows / ROWS))
	view.page = math.min(math.max(view.page, 1), pages)

	title:SetText(content.title)
	footer:SetText(content.footer or "")
	back:SetShown(view.session ~= nil)
	prev:SetShown(pages > 1)
	next:SetShown(pages > 1)
	pageText:SetText(pages > 1 and (view.page .. " / " .. pages) or "")

	for i = 1, 9 do
		local column = content.columns[i]
		headers[i]:ClearAllPoints()
		headers[i]:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + (column and column[1] or 0), frame.top + 2)
		headers[i]:SetText(column and column[2] or "")
	end
	for r = 1, ROWS do
		local row = rows[r]
		local data = content.rows[(view.page - 1) * ROWS + r]
		row.session = data and data.session or nil
		row:SetShown(data ~= nil)
		for i = 1, 9 do
			local column = content.columns[i]
			row.cells[i]:ClearAllPoints()
			row.cells[i]:SetPoint("LEFT", row, "LEFT", column and column[1] or 0, 0)
			row.cells[i]:SetText(data and data.cells[i] or "")
		end
	end
end

function History.Toggle()
	if not frame then
		Build()
	end
	if frame:IsShown() then
		frame:Hide()
	else
		view.session, view.page = nil, 1
		frame:Show()
		History.Refresh()
	end
end
