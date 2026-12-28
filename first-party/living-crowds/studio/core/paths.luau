-- Lines people walk: a drawn stroke made into the few points that keep its
-- shape, and how long it is. Points are { x, y, z } in metres.

local paths = {}

-- The most points one route keeps.
paths.MOST = 48

local function flat(a, b)
	local dx, dz = b[1] - a[1], b[3] - a[3]
	return math.sqrt(dx * dx + dz * dz)
end

function paths.length(points, round)
	local long = 0
	for i = 2, #points do
		long += flat(points[i - 1], points[i])
	end
	if round and #points > 2 then
		long += flat(points[#points], points[1])
	end
	return long
end

-- How far a point is from the straight way between two others: over the
-- ground, or in a picture seen from the `side`, where up counts instead.
local function off(p, a, b, side)
	local up = if side then 2 else 3
	local dx, dz = b[1] - a[1], b[up] - a[up]
	local long = dx * dx + dz * dz
	local part = if long > 0 then math.clamp(((p[1] - a[1]) * dx + (p[up] - a[up]) * dz) / long, 0, 1) else 0
	local x, z = p[1] - a[1] - dx * part, p[up] - a[up] - dz * part
	return math.sqrt(x * x + z * z)
end

-- The points of a line that keep it within `far` metres of what was drawn:
-- the ends, then whichever is furthest out, over and over.
function paths.simple(points, far, side)
	if #points < 3 then
		return points
	end
	local kept = { [1] = true, [#points] = true }
	local spans = { { 1, #points } }
	while #spans > 0 do
		local span = table.remove(spans)
		local worst, at = far, nil
		for i = span[1] + 1, span[2] - 1 do
			local out = off(points[i], points[span[1]], points[span[2]], side)
			if out > worst then
				worst, at = out, i
			end
		end
		if at then
			kept[at] = true
			table.insert(spans, { span[1], at })
			table.insert(spans, { at, span[2] })
		end
	end
	local out = {}
	for i, point in ipairs(points) do
		if kept[i] then
			table.insert(out, point)
		end
	end
	return out
end

-- A drawn line as a route's points, at most `paths.MOST`, and whether it
-- comes back to where it began. `side` is for one seen from the side.
function paths.route(points, side)
	local far = 0.4
	local out = paths.simple(points, far, side)
	while #out > paths.MOST do
		far *= 1.6
		out = paths.simple(points, far, side)
	end
	local long = paths.length(out)
	local closes = #out > 3 and long > 12 and flat(out[1], out[#out]) < math.max(3, long * 0.08)
	if closes then
		out = table.clone(out)
		table.remove(out)
	end
	return out, closes
end

-- The middle of a line's points and how far they spread, across and along.
function paths.box(points)
	local low, high = { math.huge, math.huge }, { -math.huge, -math.huge }
	local up = 0
	for _, point in ipairs(points) do
		low[1], low[2] = math.min(low[1], point[1]), math.min(low[2], point[3])
		high[1], high[2] = math.max(high[1], point[1]), math.max(high[2], point[3])
		up += point[2]
	end
	return { (low[1] + high[1]) / 2, up / #points, (low[2] + high[2]) / 2 }, { high[1] - low[1], high[2] - low[2] }
end

return paths
