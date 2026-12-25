-- Painted density: strokes of a brush over a place become dabs, each
-- { right, back, reach, adds } from the crowd's own middle and turned with
-- it, where `adds` runs from -1 (nobody) to 1 (as many as it holds) and
-- fades to nothing at its reach. Dabs that nearly cover one another become
-- one, so an afternoon's painting stays short.

local paint = {}

-- The most dabs one crowd keeps.
paint.MOST = 360

local short = require("./days").short

-- Points every `step` metres along a stroke, its ends among them.
local function spaced(points, step)
	local out = { points[1] }
	local since = 0
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local long = math.sqrt(dx * dx + dz * dz)
		local gone = 0
		while long > 0 and since + (long - gone) >= step do
			gone += step - since
			since = 0
			local part = gone / long
			table.insert(out, { a[1] + dx * part, a[2] + dz * part })
		end
		since += long - gone
	end
	local last = points[#points]
	if since > step * 0.35 then
		table.insert(out, last)
	end
	return out
end

-- A point of the world as the crowd at `at`, turned `turn` degrees to the
-- left, has it: metres to its right and metres behind it.
function paint.to_crowd(x, z, at, turn)
	local dx, dz = x - at[1], z - at[3]
	local angle = math.rad(turn)
	local c, s = math.cos(angle), math.sin(angle)
	return dx * c - dz * s, dx * s + dz * c
end

-- The same point back in the world.
function paint.to_world(right, back, at, turn)
	local angle = math.rad(turn)
	local c, s = math.cos(angle), math.sin(angle)
	return at[1] + right * c + back * s, at[3] - right * s + back * c
end

local function add(dabs, x, z, reach, adds)
	for _, dab in ipairs(dabs) do
		local dx, dz = dab[1] - x, dab[2] - z
		local near = 0.35 * math.min(dab[3], reach)
		if dx * dx + dz * dz < near * near and math.abs(dab[3] - reach) < 0.35 * reach then
			dab[4] = math.clamp(dab[4] + adds, -1, 1)
			return
		end
	end
	table.insert(dabs, { x, z, reach, math.clamp(adds, -1, 1) })
end

-- Takes paint off along a stroke: a dab whose middle the brush covers goes.
local function wipe(dabs, x, z, reach)
	for i = #dabs, 1, -1 do
		local dx, dz = dabs[i][1] - x, dabs[i][2] - z
		if dx * dx + dz * dz < reach * reach then
			table.remove(dabs, i)
		end
	end
end

-- Drops the faintest dabs until the rest fit, and says how many went.
local function keep_strongest(dabs)
	local left_out = 0
	while #dabs > paint.MOST do
		local faintest, at = math.huge, 1
		for i, dab in ipairs(dabs) do
			local weight = math.abs(dab[4]) * dab[3]
			if weight < faintest then
				faintest, at = weight, i
			end
		end
		table.remove(dabs, at)
		left_out += 1
	end
	return left_out
end

-- Adds `strokes` to a copy of `dabs`. Each stroke is { does = "more",
-- "fewer" or "wipe", points = { { right, back }, ... }, reach, strength }.
-- Answers the new dabs and how many of the faintest there was no room for.
function paint.stroke(dabs, strokes)
	local out = {}
	for _, dab in ipairs(dabs) do
		table.insert(out, table.clone(dab))
	end
	for _, stroke in ipairs(strokes) do
		local reach = math.clamp(stroke.reach, 0.5, 500)
		local dotted = spaced(stroke.points, reach * 0.6)
		local adds = math.clamp(stroke.strength or 1, 0.05, 1)
		if #dotted > 1 then
			-- Three dabs reach any place along it, so each adds less.
			adds /= 2.7
		end
		for _, point in ipairs(dotted) do
			if stroke.does == "wipe" then
				wipe(out, point[1], point[2], reach)
			elseif stroke.does == "fewer" then
				add(out, point[1], point[2], reach, -adds)
			else
				add(out, point[1], point[2], reach, adds)
			end
		end
	end
	for i = #out, 1, -1 do
		if math.abs(out[i][4]) < 0.02 then
			table.remove(out, i)
		end
	end
	return out, keep_strongest(out)
end

-- How busy the place is at a point, from 0 to 1, where `busy` is what it is
-- unpainted. Each dab lies over those before it, and the whole is held to 0
-- to 1 after every one, so clearing a full patch once clears it.
function paint.at(dabs, busy, right, back)
	for _, dab in ipairs(dabs) do
		local dx, dz = right - dab[1], back - dab[2]
		local far = (dx * dx + dz * dz) / (dab[3] * dab[3])
		if far < 1 then
			busy = math.clamp(busy + dab[4] * (1 - far * far), 0, 1)
		end
	end
	return busy
end

-- The same dabs with what is behind the crowd's middle before it, as a
-- picture that counts up the other way has them.
function paint.turned_over(dabs)
	local over = {}
	for _, dab in ipairs(dabs) do
		table.insert(over, { dab[1], 0 - dab[2], dab[3], dab[4] })
	end
	return over
end

-- The dabs as "12 -4 8 0.7; 30 10 5 -1", and back.
function paint.text(dabs)
	local parts = {}
	for _, dab in ipairs(dabs) do
		table.insert(parts, short(dab[1], 1) .. " " .. short(dab[2], 1) .. " " .. short(dab[3], 1) .. " " .. short(dab[4], 2))
	end
	return table.concat(parts, "; ")
end

function paint.read(text)
	local dabs = {}
	for entry in string.gmatch(text or "", "[^;]+") do
		local x, z, reach, adds = string.match(entry, "^%s*(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s*$")
		x, z, reach, adds = tonumber(x), tonumber(z), tonumber(reach), tonumber(adds)
		if x and z and reach and adds and reach > 0 then
			table.insert(dabs, { x, z, reach, adds })
		end
	end
	return dabs
end

return paint
