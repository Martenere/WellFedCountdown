-- Write WellFedCountdown/media/circle.tga: a white circle filling a 32x32 image, its edge anti-aliased
-- (alpha falls off over EDGE texels), so it stays smooth when the client draws it a little smaller.
-- Usage: lua5.1 scripts/make_circle.lua
local SIZE, EDGE = 32, 1.5
local out = assert(io.open("WellFedCountdown/media/circle.tga", "wb"))
-- Uncompressed true colour, 32 bits (8 of them alpha), rows from the top.
out:write(string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, SIZE % 256, math.floor(SIZE / 256),
	SIZE % 256, math.floor(SIZE / 256), 32, 0x28))
local center, radius = SIZE / 2, SIZE / 2 - 0.5
for y = 0, SIZE - 1 do
	for x = 0, SIZE - 1 do
		local d = math.sqrt((x + 0.5 - center) ^ 2 + (y + 0.5 - center) ^ 2)
		local alpha = math.max(0, math.min(1, (radius - d) / EDGE + 0.5))
		out:write(string.char(255, 255, 255, math.floor(alpha * 255 + 0.5)))
	end
end
out:close()
