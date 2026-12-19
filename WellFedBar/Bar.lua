-- The bar: icon, a fill that runs down to Well Fed, and the seconds left. Shift-drag moves it; the
-- position is kept in the saved variables. Its OnUpdate runs only while it is shown, and each frame
-- it changes only what changed: the fill, the text when the tenth changes, the colour once a phase.
local _, ns = ...

local Bar = {}
Bar.__index = Bar
ns.Bar = Bar

Bar.WIDTH, Bar.HEIGHT = 180, 18
Bar.HOME = { "CENTER", "CENTER", 0, -150 } -- point, relative point, x, y (on UIParent)
Bar.COUNTING_COLOR = { 1, 0.65, 0.1 }
Bar.DONE_COLOR = { 0.3, 0.85, 0.3 }

-- db: the saved variables table; db.point holds the position after a move.
-- onUpdate(): called every frame while the bar is shown.
function Bar.New(db, onUpdate)
	local self = setmetatable({ db = db }, Bar)
	local frame = CreateFrame("StatusBar", "WellFedBarFrame", UIParent)
	self.frame = frame
	frame:Hide()
	frame:SetSize(Bar.WIDTH, Bar.HEIGHT)
	frame:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	frame:SetMinMaxValues(0, 1)
	frame:SetClampedToScreen(true)

	local background = frame:CreateTexture(nil, "BACKGROUND")
	background:SetAllPoints()
	background:SetColorTexture(0, 0, 0, 0.6)

	self.icon = frame:CreateTexture(nil, "ARTWORK")
	self.icon:SetSize(Bar.HEIGHT, Bar.HEIGHT)
	self.icon:SetPoint("RIGHT", frame, "LEFT", -2, 0)

	self.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	self.text:SetPoint("CENTER")

	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function()
		if IsShiftKeyDown() then frame:StartMoving() end
	end)
	frame:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		local point, _, relativePoint, x, y = frame:GetPoint()
		db.point = { point, relativePoint, x, y }
	end)
	frame:SetScript("OnUpdate", onUpdate)

	self:Place()
	return self
end

function Bar:Place()
	local p = self.db.point or Bar.HOME
	self.frame:ClearAllPoints()
	self.frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

function Bar:ResetPosition()
	self.db.point = nil
	self:Place()
end

-- Show the bar for a new countdown.
function Bar:Begin(icon)
	self.icon:SetTexture(icon)
	self.phase, self.tenths = nil, nil
	self.frame:Show()
end

function Bar:Hide()
	self.frame:Hide()
end

-- phase, remaining, fraction: from Countdown.State. label: the text once Well Fed is reached.
function Bar:Update(phase, remaining, fraction, label)
	local frame = self.frame
	if phase ~= self.phase then
		self.phase = phase
		local color = phase == "done" and Bar.DONE_COLOR or Bar.COUNTING_COLOR
		frame:SetStatusBarColor(color[1], color[2], color[3])
		if phase == "done" then
			frame:SetValue(1)
			self.text:SetText(label)
		end
	end
	if phase == "counting" then
		frame:SetValue(fraction)
		local tenths = math.ceil(remaining * 10)
		if tenths ~= self.tenths then
			self.tenths = tenths
			self.text:SetText(string.format("%.1f", tenths / 10))
		end
	end
end
