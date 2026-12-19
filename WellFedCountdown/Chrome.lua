-- Drawing helpers: a rounded rectangle that can be see-through, and a bar down its left edge. No
-- colours of their own.
local addon, ns = ...

local Chrome = {}
ns.Chrome = Chrome

-- Rounded rectangle that can be see-through: three bands (middle, top and bottom between the
-- corners) and four corners cut from a smooth circle, none overlapping. Colour it with
-- Chrome.SetFade. Cover only part of the width with Chrome.SetSpan.
-- Our own circle (scripts/make_circle.lua): its edge is anti-aliased in the image, so it stays smooth
-- at the few pixels a corner or dot takes, where the game's circle art turns to stairs.
local CIRCLE = "Interface\\AddOns\\" .. addon .. "\\media\\circle"
-- Corner pieces: anchor point and the quarter of the circle it shows (texture coordinates).
local CORNERS = {
	{ point = "TOPLEFT", side = "left", coords = { 0, 0.5, 0, 0.5 } },
	{ point = "TOPRIGHT", side = "right", coords = { 0.5, 1, 0, 0.5 } },
	{ point = "BOTTOMLEFT", side = "left", coords = { 0, 0.5, 0.5, 1 } },
	{ point = "BOTTOMRIGHT", side = "right", coords = { 0.5, 1, 0.5, 1 } },
}

function Chrome.SoftRect(frame, radius, sublevel)
	local rects = { radius = radius, corners = {} }
	for i = 1, 3 + #CORNERS do
		rects[i] = Chrome.Smooth(frame:CreateTexture(nil, "BACKGROUND", nil, sublevel))
	end
	for i = 1, 3 do rects[i]:SetColorTexture(1, 1, 1, 1) end
	for i, corner in ipairs(CORNERS) do
		rects[3 + i].corner = corner
		rects.corners[i] = rects[3 + i]
	end
	Chrome.SetSpan(rects, 0, 0)
	return rects
end

-- Show `share` (0..1) of a corner's quarter circle, from its inner side (1 = the whole quarter).
local function CornerCoords(corner, share)
	local l, r, t, b = unpack(corner.coords)
	if corner.side == "left" then l = r - (r - l) * share else r = l + (r - l) * share end
	return l, r, t, b
end

-- A corner piece `inset` px in from its side: the part of the quarter circle that lies inside the
-- shape while the inset is under the radius, else a full square (a straight edge).
local function PlaceCorner(t, r, inset)
	local c = t.corner
	t:ClearAllPoints()
	t:SetPoint(c.point, c.side == "left" and inset or -inset, 0)
	if inset < r then
		if t.round ~= true then Chrome.Circle(t) end
		t.round = true
		t:SetSize(r - inset, r)
		t:SetTexCoord(CornerCoords(c, (r - inset) / r))
	else
		if t.round ~= false then t:SetColorTexture(1, 1, 1, 1) end
		t.round = false
		t:SetSize(r, r)
		t:SetTexCoord(0, 1, 0, 1)
	end
end

-- Place a SoftRect `left` px in from the frame's left edge and `right` px in from its right edge.
-- An inset under the radius cuts into the round corner (its outline stays the shape's outline);
-- a larger one gives a straight edge.
function Chrome.SetSpan(rects, left, right)
	local r = rects.radius
	local function Band(t, p1, x1, y1, p2, x2, y2, height)
		t:ClearAllPoints()
		t:SetPoint(p1, x1, y1)
		t:SetPoint(p2, x2, y2)
		if height then t:SetHeight(height) end
	end
	local bandLeft = left < r and r or left + r -- where the top and bottom bands start and end
	local bandRight = right < r and r or right + r
	Band(rects[1], "TOPLEFT", left, -r, "BOTTOMRIGHT", -right, r) -- middle, full height minus corners
	Band(rects[2], "TOPLEFT", bandLeft, 0, "TOPRIGHT", -bandRight, 0, r) -- between the top corners
	Band(rects[3], "BOTTOMLEFT", bandLeft, 0, "BOTTOMRIGHT", -bandRight, 0, r)
	for _, t in ipairs(rects.corners) do PlaceCorner(t, r, t.corner.side == "left" and left or right) end
	if rects.fade then Chrome.SetFade(rects, unpack(rects.fade)) end
end

-- A bar `width` px wide down the left edge, full height: the left `width` px of a SoftRect with
-- this `radius`, so it follows its round corners exactly. Colour it with Chrome.SetTint.
function Chrome.LeftBar(frame, radius, width, layer, sublevel)
	local middle = Chrome.Smooth(frame:CreateTexture(nil, layer, nil, sublevel))
	middle:SetColorTexture(1, 1, 1, 1)
	middle:SetPoint("TOPLEFT", 0, -radius)
	middle:SetPoint("BOTTOMLEFT", 0, radius)
	middle:SetWidth(width)
	local bar = { middle }
	for _, corner in ipairs({ CORNERS[1], CORNERS[3] }) do
		local t = Chrome.Smooth(frame:CreateTexture(nil, layer, nil, sublevel))
		Chrome.Circle(t)
		local l, _, top, bottom = unpack(corner.coords)
		t:SetTexCoord(l, l + 0.5 * width / radius, top, bottom) -- the outer `width` px of the quarter
		t:SetSize(width, radius)
		t:SetPoint(corner.point, 0, 0)
		bar[#bar + 1] = t
	end
	return bar
end

-- Colour every texture of `textures` with `color` ({ r, g, b }), opaque.
function Chrome.SetTint(textures, color)
	for _, t in ipairs(textures) do t:SetVertexColor(color[1], color[2], color[3], 1) end
end

-- Colour a SoftRect with `color` ({ r, g, b }), fading from alpha `left` to `right`. The bands
-- fade; each corner takes the alpha of its side.
function Chrome.SetFade(rects, color, left, right)
	rects.fade = { color, left, right }
	-- Two colour objects per shape, reused on each call.
	rects.from = rects.from or CreateColor(0, 0, 0, 0)
	rects.to = rects.to or CreateColor(0, 0, 0, 0)
	local from, to = rects.from, rects.to
	from:SetRGBA(color[1], color[2], color[3], left)
	to:SetRGBA(color[1], color[2], color[3], right)
	for i = 1, 3 do rects[i]:SetGradient("HORIZONTAL", from, to) end
	for _, t in ipairs(rects.corners) do
		local c = t.corner.side == "left" and from or to
		t:SetGradient("HORIZONTAL", c, c)
	end
end


-- Show or hide every piece of a SoftRect.
function Chrome.SetShown(rects, shown)
	for _, t in ipairs(rects) do t:SetShown(shown) end
end

-- Draw `t` without snapping it to the screen's pixel grid: the client snaps by default, which turns
-- a circle drawn a few pixels wide into stairs. Every piece of one shape gets it, so they still meet.
function Chrome.Smooth(t)
	if t.SetSnapToPixelGrid then
		t:SetSnapToPixelGrid(false)
		t:SetTexelSnappingBias(0)
	end
	return t
end

-- Show the circle on `t`.
Chrome.CIRCLE = CIRCLE
function Chrome.Circle(t)
	t:SetTexture(CIRCLE)
	return t
end
