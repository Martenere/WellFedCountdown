-- The bar: icon, the name of Well Fed, the seconds left and a fill that runs down, in one of the
-- styles of Bar.STYLES. Shift-drag moves it; the position is kept in the saved variables. While it
-- shows, each frame changes only what changed.
--
-- Each style builds its parts once: textures behind the fill on the bar itself, the rest in a frame
-- of its own above it. Lines and sparks that follow the fill anchor to bar.edge.
local _, ns = ...

local Chrome = ns.Chrome
local Bar = {}
Bar.__index = Bar
ns.Bar = Bar

local G = NORMAL_FONT_COLOR or { r = 1, g = 0.82, b = 0 }
local GOLD = { G.r, G.g, G.b }
local WHITE8 = "Interface\\Buttons\\WHITE8X8"
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

Bar.HOME = { "CENTER", "CENTER", 0, -150 } -- point, relative point, x, y (on UIParent)

local function HasAtlas(name)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- A texture on `parent` in `layer`, filled with a colour ({ r, g, b, a }) or a file.
local function Tex(parent, layer, sublevel, fill)
	local t = parent:CreateTexture(nil, layer, nil, sublevel)
	if type(fill) == "table" then t:SetColorTexture(fill[1], fill[2], fill[3], fill[4] or 1) elseif fill then t:SetTexture(fill) end
	return t
end

-- A line that runs from the bar's left edge to the fill's edge (so it shrinks with the fill).
local function FillLine(bar, parent, height, left, bottom, color)
	local line = Tex(parent, "ARTWORK", 2, color)
	line:SetPoint("BOTTOMLEFT", bar.frame, "BOTTOMLEFT", left, bottom)
	line:SetPoint("RIGHT", bar.edge, "RIGHT")
	line:SetHeight(height)
	return line
end

-- Each style: label and tooltip for the settings; Build(bar, own, back) once, returning its parts P
-- (own: its frame above the fill; back(texture): a texture made on the bar, hidden with the style);
-- Layout(bar, P) on every switch; Paint(bar, P, phase) on each phase.
Bar.STYLES = {}

-- Blizzard's casting bar, as the client's own PlayerCastingBarFrame draws it (self-test "castbar"):
-- its atlases when this client has them, else the classic casting bar textures.
Bar.STYLES.blizzlike = {
	label = "Blizzlike",
	tooltip = "The game's own casting bar.",
	Build = function(bar, own, back)
		local frame = bar.frame
		local modern = HasAtlas("ui-castingbar-frame") and HasAtlas("ui-castingbar-filling-standard")
		local P = { modern = modern }
		if modern then
			P.width, P.height = 208, 11
			P.fill = "ui-castingbar-filling-standard"
			P.done = HasAtlas("ui-castingbar-filling-channel") and "ui-castingbar-filling-channel" or P.fill
			if HasAtlas("ui-castingbar-textbox") then
				local box = back(Tex(frame, "BACKGROUND", -1))
				box:SetAtlas("ui-castingbar-textbox")
				box:SetPoint("TOPLEFT")
				box:SetSize(208, 23)
			end
			local bg = back(Tex(frame, "BACKGROUND", 0))
			bg:SetAtlas(HasAtlas("ui-castingbar-background") and "ui-castingbar-background" or "ui-castingbar-frame")
			bg:SetPoint("TOPLEFT", -1, 1)
			bg:SetPoint("BOTTOMRIGHT", 1, -1)
			-- The fill: the atlas cut at the fill's edge (Bar:SetFill crops it), not stretched.
			P.crop = back(Tex(frame, "ARTWORK", 0))
			P.crop:SetPoint("TOPLEFT")
			P.crop:SetPoint("BOTTOMRIGHT", bar.edge, "BOTTOMRIGHT")
			local border = Tex(own, "OVERLAY", 0)
			border:SetAtlas("ui-castingbar-frame")
			border:SetPoint("TOPLEFT", frame, "TOPLEFT", -2, 2)
			border:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 2, -2)
			if HasAtlas("ui-castingbar-full-glow-standard") then
				P.flash = Tex(own, "OVERLAY", 2)
				P.flash:SetAtlas("ui-castingbar-full-glow-standard")
				P.flash:SetPoint("TOPLEFT", frame, "TOPLEFT", -1, 1)
				P.flash:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 1, -1)
			end
			P.spark = Tex(own, "OVERLAY", 1)
			P.spark:SetAtlas(HasAtlas("ui-castingbar-pip") and "ui-castingbar-pip" or "ui-castingbar-frame")
			P.spark:SetSize(8, 20)
		else
			P.width, P.height = 195, 13
			P.fill = "Interface\\TargetingFrame\\UI-StatusBar"
			local bg = back(Tex(frame, "BACKGROUND", 0, { 0, 0, 0, 0.5 }))
			bg:SetAllPoints()
			local border = Tex(own, "OVERLAY", 0, "Interface\\CastingBar\\UI-CastingBar-Border")
			border:SetSize(256, 64)
			border:SetPoint("TOP", frame, "TOP", 0, 28)
			P.spark = Tex(own, "OVERLAY", 1, "Interface\\CastingBar\\UI-CastingBar-Spark")
			P.spark:SetBlendMode("ADD")
			P.spark:SetSize(32, 32)
		end
		P.spark:SetPoint("CENTER", bar.edge, "RIGHT", 0, modern and 0 or 2)
		return P
	end,
	Layout = function(bar, P)
		local frame = bar.frame
		frame:SetSize(P.width, P.height)
		bar:SetIcon(16, "edge")
		bar.icon:SetPoint("RIGHT", frame, "LEFT", -5, 0)
		if P.modern then
			frame:SetStatusBarTexture(WHITE8)
			frame:SetStatusBarColor(0, 0, 0, 0) -- the cropped atlas shows the fill
			bar:SetText("GameFontHighlightSmall", { 1, 1, 1 }, "GameFontHighlightLarge", { 1, 1, 1 })
			bar.title:SetPoint("TOP", frame, "TOP", 0, -10)
			bar.value:SetPoint("LEFT", frame, "RIGHT", 10, 0)
			bar.crop = P.crop
		else
			frame:SetStatusBarTexture(P.fill)
			bar:SetText("GameFontHighlight", { 1, 1, 1 }, "GameFontHighlightSmall", { 1, 1, 1 })
			bar.title:SetPoint("CENTER", frame, "CENTER", 0, 1)
			bar.value:SetPoint("RIGHT", frame, "RIGHT", -4, 1)
		end
		bar.check:ClearAllPoints()
		bar.check:SetPoint("LEFT", frame, "RIGHT", P.modern and 8 or 4, 0)
	end,
	Paint = function(bar, P, phase)
		local done = phase == "done"
		if P.modern then
			bar:CropAtlas(done and P.done or P.fill)
			if P.flash then P.flash:SetShown(done) end
		elseif done then
			bar.frame:SetStatusBarColor(0, 1, 0)
		else
			bar.frame:SetStatusBarColor(1, 0.7, 0)
		end
		P.spark:SetShown(not done)
	end,
}

-- Like QuickFoodBar's Neutral rows: dark brown and Blizzard gold.
Bar.STYLES.neutral = {
	label = "Neutral",
	tooltip = "Dark brown with Blizzard gold, like a lit row of QuickFoodBar.",
	Build = function(bar, own, back)
		local frame = bar.frame
		local P = {}
		back(Tex(frame, "BACKGROUND", 0, { 0.08, 0.06, 0.04, 0.82 })):SetAllPoints()
		local accent = Tex(own, "ARTWORK", 0, { GOLD[1], GOLD[2], GOLD[3], 1 })
		accent:SetPoint("TOPLEFT")
		accent:SetPoint("BOTTOMLEFT")
		accent:SetWidth(2)
		for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" } }) do
			local t = Tex(own, "BORDER", 0, { 0, 0, 0, 0.7 })
			t:SetPoint(edge[1])
			t:SetPoint(edge[2])
			t:SetHeight(1)
		end
		P.line = FillLine(bar, own, 2, 0, 0, { 1, 1, 1, 1 })
		return P
	end,
	Layout = function(bar)
		local frame = bar.frame
		frame:SetSize(200, 26)
		frame:SetStatusBarTexture(WHITE8)
		bar:SetIcon(20, "edge")
		bar.icon:SetPoint("LEFT", frame, "LEFT", 7, 1)
		bar:SetText("GameFontNormal", GOLD, "GameFontHighlight", { 1, 1, 1 })
		bar.title:SetPoint("LEFT", bar.icon, "RIGHT", 7, 0)
		bar.value:SetPoint("RIGHT", frame, "RIGHT", -8, 1)
	end,
	Paint = function(bar, P, phase)
		local c = phase == "done" and { 0.45, 0.8, 0.3 } or GOLD
		bar.frame:SetStatusBarColor(c[1], c[2], c[3], 0.22)
		P.line:SetVertexColor(c[1], c[2], c[3], 1)
	end,
}

-- Like QuickFoodBar's Hypermodern rows: rounded and dark, with a cyan accent.
local CYAN, MINT = { 0.3, 0.8, 1 }, { 0.35, 0.95, 0.6 }
Bar.STYLES.hypermodern = {
	label = "Hypermodern",
	tooltip = "Rounded and dark with a cyan accent, like QuickFoodBar's modern rows.",
	Build = function(bar, own, back)
		local frame = bar.frame
		local P = {}
		local panel = Chrome.SoftRect(frame, 8, 0)
		for _, t in ipairs(panel) do back(t) end
		Chrome.SetFade(panel, { 0.04, 0.04, 0.05 }, 0.92, 0.6)
		Chrome.SetTint(Chrome.LeftBar(own, 8, 3, "ARTWORK", 0), CYAN)
		P.chip = CreateFrame("Frame", nil, own)
		P.chip:SetSize(40, 18)
		P.chip:SetPoint("RIGHT", frame, "RIGHT", -6, 1)
		P.chipBack = Chrome.SoftRect(P.chip, 7, 0)
		P.line = FillLine(bar, own, 2, 8, 2, { 1, 1, 1, 1 })
		P.lineFrom = 8 -- the line starts here: hide it once the fill is shorter
		return P
	end,
	Layout = function(bar, P)
		local frame = bar.frame
		frame:SetSize(210, 30)
		frame:SetStatusBarTexture(WHITE8)
		frame:SetStatusBarColor(0, 0, 0, 0) -- the line shows the progress
		bar:SetIcon(22, "round")
		bar.icon:SetPoint("LEFT", frame, "LEFT", 9, 1)
		bar:SetText("GameFontHighlight", { 1, 1, 1 }, "GameFontHighlightSmall", { 0.85, 0.95, 1 })
		bar.title:SetPoint("LEFT", bar.icon, "RIGHT", 8, 0)
		bar.value:SetPoint("CENTER", P.chip, "CENTER", 0, 0)
		bar.check:ClearAllPoints()
		bar.check:SetPoint("CENTER", P.chip, "CENTER", 0, 0)
	end,
	Paint = function(bar, P, phase)
		local c = phase == "done" and MINT or CYAN
		Chrome.SetFade(P.chipBack, c, 0.22, 0.22)
		P.line:SetVertexColor(c[1], c[2], c[3], 1)
	end,
}

Bar.ORDER = { "blizzlike", "neutral", "hypermodern" }
Bar.DEFAULT = "neutral"

-- db: the saved variables (db.style, db.point after a move). onUpdate(): every frame while shown.
function Bar.New(db, onUpdate)
	local self = setmetatable({ db = db, parts = {} }, Bar)
	local frame = CreateFrame("StatusBar", "WellFedBarFrame", UIParent)
	self.frame = frame
	frame:Hide()
	frame:SetMinMaxValues(0, 1)
	frame:SetClampedToScreen(true)

	-- Icon and texts, above every style's own frame.
	local top = CreateFrame("Frame", nil, frame)
	top:SetAllPoints()
	top:SetFrameLevel(frame:GetFrameLevel() + 10)
	self.iconEdge = Tex(top, "BORDER", 0, { 0, 0, 0, 0.9 })
	self.icon = Tex(top, "ARTWORK", 0)
	if top.CreateMaskTexture then
		self.mask = top:CreateMaskTexture()
		self.mask:SetTexture(ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		self.mask:SetAllPoints(self.icon)
	end
	self.title = top:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	self.value = top:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	self.check = Tex(top, "OVERLAY", 0, CHECK)
	self.check:SetSize(16, 16)
	-- Where the fill ends: Bar:SetFill sets its width.
	self.edge = frame:CreateTexture(nil, "BACKGROUND")
	self.edge:SetPoint("TOPLEFT")
	self.edge:SetPoint("BOTTOMLEFT")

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
	self:ApplyStyle(db.style)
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

-- The icon: `size` px, with a dark edge ("edge") or round ("round"). The style anchors it.
function Bar:SetIcon(size, shape)
	local icon = self.icon
	icon:ClearAllPoints()
	icon:SetSize(size, size)
	self.iconEdge:ClearAllPoints()
	self.iconEdge:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
	self.iconEdge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
	self.iconEdge:SetShown(shape == "edge")
	if shape == "round" then
		icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
		if self.mask and not self.masked then icon:AddMaskTexture(self.mask) end
		self.masked = self.mask ~= nil
	else
		icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		if self.masked then icon:RemoveMaskTexture(self.mask) end
		self.masked = false
	end
end

-- Fonts and colours of the name and the seconds. The style anchors them; the check mark that
-- replaces the seconds at Well Fed sits where the seconds are, unless the style moves it.
function Bar:SetText(titleFont, titleColor, valueFont, valueColor)
	self.title:SetFontObject(titleFont)
	self.title:SetTextColor(titleColor[1], titleColor[2], titleColor[3])
	self.title:ClearAllPoints()
	self.value:SetFontObject(valueFont)
	self.value:SetTextColor(valueColor[1], valueColor[2], valueColor[3])
	self.value:ClearAllPoints()
	self.check:ClearAllPoints()
	self.check:SetPoint("RIGHT", self.value, "RIGHT", 2, 0)
end

-- Draw the bar in style `key` (unknown keys give the default).
function Bar:ApplyStyle(key)
	local S = Bar.STYLES[key] or Bar.STYLES[Bar.DEFAULT]
	if self.S then
		for _, t in ipairs(self.parts[self.S].back) do t:Hide() end
		self.parts[self.S].own:Hide()
	end
	local parts = self.parts[S]
	if not parts then
		parts = { back = {}, own = CreateFrame("Frame", nil, self.frame) }
		self.parts[S] = parts
		parts.own:SetAllPoints()
		parts.own:SetFrameLevel(self.frame:GetFrameLevel() + 2)
		parts.P = S.Build(self, parts.own, function(t)
			table.insert(parts.back, t)
			return t
		end)
	end
	for _, t in ipairs(parts.back) do t:Show() end
	parts.own:Show()
	self.style, self.S, self.P = key, S, parts.P
	self.crop = nil -- a style that crops an atlas for its fill sets it in Layout
	S.Layout(self, parts.P)
	self.phase, self.tenths = nil, nil -- paint the colours and text again
	if self.frame:GetValue() then self:SetFill(self.frame:GetValue()) end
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

-- Strata from low to high.
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }

-- Draw above `frame` (the settings window, for the preview): in the strata over its own. nil puts
-- the bar back in the strata and level it had.
function Bar:RaiseAbove(frame)
	local bar = self.frame
	if frame then
		self.home = self.home or { bar:GetFrameStrata(), bar:GetFrameLevel() }
		local over = frame:GetFrameStrata()
		for i, strata in ipairs(STRATA) do
			if strata == over then over = STRATA[math.min(i + 1, #STRATA)] break end
		end
		bar:SetFrameStrata(over)
	elseif self.home then
		bar:SetFrameStrata(self.home[1])
		bar:SetFrameLevel(self.home[2])
		self.home = nil
	end
end

-- phase, remaining, fraction: from Countdown.State. label: the name of Well Fed.
function Bar:Update(phase, remaining, fraction, label)
	if self.db.style ~= self.style then self:ApplyStyle(self.db.style) end
	local frame = self.frame
	if phase ~= self.phase then
		self.phase = phase
		self.title:SetText(label)
		self.S.Paint(self, self.P, phase)
		local done = phase == "done"
		self.value:SetShown(not done)
		self.check:SetShown(done)
		if done then self:SetFill(1) end
	end
	if phase == "counting" then
		self:SetFill(fraction)
		local tenths = math.ceil(remaining * 10)
		if tenths ~= self.tenths then
			self.tenths = tenths
			self.value:SetText(string.format("%.1f", tenths / 10))
		end
	end
end

-- Fill `fraction` (0..1) of the bar, and move the edge the lines and sparks follow.
function Bar:SetFill(fraction)
	self.frame:SetValue(fraction)
	local width = fraction * self.frame:GetWidth()
	self.edge:SetWidth(math.max(width, 0.01))
	local c = self.crop and self.cropCoords
	if c then self.crop:SetTexCoord(c[1], c[1] + (c[2] - c[1]) * math.max(fraction, 0.001), c[3], c[4]) end
	local P = self.P
	if P and P.lineFrom then
		local shown = width > P.lineFrom
		if shown ~= P.lineShown then
			P.lineShown = shown
			P.line:SetShown(shown)
		end
	end
end

-- Fill with atlas `name`, cut at the fill's edge (for a style that set bar.crop in Layout).
function Bar:CropAtlas(name)
	self.crop:SetAtlas(name)
	local info = C_Texture.GetAtlasInfo(name)
	self.cropCoords = { info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord }
	self:SetFill(self.frame:GetValue() or 1)
end
