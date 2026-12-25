-- The look of a boat, made from its design (hulls.luau): its hull, deck,
-- cabin and rig as corners and faces, the sails and spars that move, and
-- the lines of its blueprint.
--
-- Plain numbers in metres, touching no game: a shape here is a list of
-- corners and coloured triangles any engine can turn into a mesh. Faces
-- turn anticlockwise seen from outside. The boat's own space is
-- hulls.luau's: x to starboard, y up from the middle of the hull, z astern.

local Shapes = {}

local function clamp(x: number, low: number, high: number): number
	return math.max(low, math.min(high, x))
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

export type Mesh = {
	x: { number },
	y: { number },
	z: { number },
	faces: { number }, -- three corners a face
	colours: { string }, -- one a face
}

-- Making shapes -----------------------------------------------------------

local function new(): Mesh
	return { x = {}, y = {}, z = {}, faces = {}, colours = {} }
end

local function corner(m: Mesh, x: number, y: number, z: number): number
	local i = #m.x + 1
	m.x[i], m.y[i], m.z[i] = x, y, z
	return i
end

local function face(m: Mesh, a: number, b: number, c: number, colour: string)
	-- Corners on top of each other make no face.
	local ux, uy, uz = m.x[b] - m.x[a], m.y[b] - m.y[a], m.z[b] - m.z[a]
	local vx, vy, vz = m.x[c] - m.x[a], m.y[c] - m.y[a], m.z[c] - m.z[a]
	local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
	if nx * nx + ny * ny + nz * nz < 1e-12 then
		return
	end
	local n = #m.faces
	m.faces[n + 1], m.faces[n + 2], m.faces[n + 3] = a, b, c
	table.insert(m.colours, colour)
end

-- Four corners round, anticlockwise from outside.
local function quad(m: Mesh, a: number, b: number, c: number, d: number, colour: string)
	face(m, a, b, c, colour)
	face(m, a, c, d, colour)
end

type Point = { number }

local function flat_quad(m: Mesh, a: Point, b: Point, c: Point, d: Point, colour: string)
	quad(m, corner(m, a[1], a[2], a[3]), corner(m, b[1], b[2], b[3]), corner(m, c[1], c[2], c[3]), corner(m, d[1], d[2], d[3]), colour)
end

-- A box from its middle and size, its top drawn in by `taper` (0 none) and
-- its front leaning back by `rake` metres.
local function block(m: Mesh, x: number, y: number, z: number, w: number, h: number, d: number, colour: string, taper: number?, rake: number?, lid: string?)
	local k = 1 - (taper or 0)
	local r = rake or 0
	local hw, hh, hd = w / 2, h / 2, d / 2
	local function p(sx: number, sy: number, sz: number): Point
		local shrink = if sy > 0 then k else 1
		local lean = if sy > 0 and sz < 0 then r else 0
		return { x + sx * hw * shrink, y + sy * hh, z + sz * hd * (if sy > 0 then mix(1, k, 0.5) else 1) + lean }
	end
	flat_quad(m, p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1), colour)
	flat_quad(m, p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1), colour)
	flat_quad(m, p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1), colour)
	flat_quad(m, p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1), colour)
	flat_quad(m, p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1), lid or colour)
	flat_quad(m, p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1), colour)
end

-- A round bar through points, its radius at each end, closed at both.
local function bar(m: Mesh, points: { Point }, from: number, to: number, sides: number, colour: string)
	local count = #points
	local rings = {}
	for i, p in points do
		local a = points[math.max(i - 1, 1)]
		local b = points[math.min(i + 1, count)]
		local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
		local long = math.max(math.sqrt(dx * dx + dy * dy + dz * dz), 1e-9)
		dx, dy, dz = dx / long, dy / long, dz / long
		-- Two ways across the bar.
		local ux, uy, uz
		if math.abs(dy) < 0.9 then
			ux, uy, uz = -dz, 0, dx
		else
			ux, uy, uz = 1 - dx * dx, -dx * dy, -dx * dz
		end
		local ul = math.sqrt(ux * ux + uy * uy + uz * uz)
		ux, uy, uz = ux / ul, uy / ul, uz / ul
		local vx, vy, vz = dy * uz - dz * uy, dz * ux - dx * uz, dx * uy - dy * ux
		local r = mix(from, to, (i - 1) / math.max(count - 1, 1))
		local ring = {}
		for s = 1, sides do
			local t = (s - 1) / sides * math.pi * 2
			local c, k = math.cos(t) * r, math.sin(t) * r
			ring[s] = corner(m, p[1] + ux * c + vx * k, p[2] + uy * c + vy * k, p[3] + uz * c + vz * k)
		end
		rings[i] = ring
	end
	for i = 1, count - 1 do
		for s = 1, sides do
			local n = s % sides + 1
			quad(m, rings[i][s], rings[i][n], rings[i + 1][n], rings[i + 1][s], colour)
		end
	end
	for _, e in { 1, count } do
		local p = points[e]
		local mid = corner(m, p[1], p[2], p[3])
		for s = 1, sides do
			local n = s % sides + 1
			if e == 1 then
				face(m, mid, rings[e][n], rings[e][s], colour)
			else
				face(m, mid, rings[e][s], rings[e][n], colour)
			end
		end
	end
end

-- A colour made darker (below 1) or paler (above 1).
local function shade(colour: string, by: number): string
	local out = "#"
	for i = 2, 6, 2 do
		local v = tonumber(string.sub(colour, i, i + 1), 16) or 128
		v = if by <= 1 then v * by else v + (255 - v) * (by - 1)
		out ..= string.format("%02x", clamp(math.floor(v + 0.5), 0, 255))
	end
	return out
end
Shapes.shade = shade

local GLASS = "#22323c"
local SPAR = "#a8793f"
local METAL = "#8f979c"
local ROPE = "#cbb992"
local DARK = "#2b2d30"

-- The hull's lines --------------------------------------------------------

-- How each kind of boat is drawn: where it is widest and how wide its
-- stern is, how far its bow and stern rise over the deck, how much the
-- bow leans forward, how far along the keel starts to rise, how high its
-- sides stand over the deck (`rail`, metres a 10 m boat) and extras.
local LINES = {
	raft = {},
	rowboat = { wide = 0.55, stern = 0.62, bow = 0.34, back = 0.16, rake = 0.09, lift = 0.3, tail = 0.35, rail = 0 },
	dinghy = { wide = 0.6, stern = 0.8, bow = 0.16, back = 0.02, rake = 0.04, lift = 0.32, tail = 0.4, rail = 0 },
	skiff = { wide = 0.55, stern = 0.92, bow = 0.3, back = 0, rake = 0.1, lift = 0.36, tail = 0.05, rail = 0, blunt = 0.32 },
	speedboat = { wide = 0.66, stern = 0.9, bow = 0.2, back = -0.02, rake = 0.16, lift = 0.42, tail = 0.02, rail = 0.06 },
	sloop = { wide = 0.58, stern = 0.72, bow = 0.24, back = 0.04, rake = 0.1, lift = 0.36, tail = 0.5, rail = 0.08, stanchions = true },
	cutter = { wide = 0.5, stern = 0.55, bow = 0.3, back = 0.1, rake = 0.02, lift = 0.16, tail = 0.4, rail = 0.35, sprit = 0.3 },
	catamaran = { wide = 0.55, stern = 0.8, bow = 0.06, back = 0, rake = 0.02, lift = 0.2, tail = 0.4, rail = 0.02, stanchions = true },
	outrigger = { wide = 0.5, stern = 0.05, bow = 0.6, back = 0.5, rake = 0.08, aft = 0.08, lift = 0.3, tail = 0.8, rail = 0.05 },
	longship = { wide = 0.5, stern = 0.02, bow = 1.5, back = 1.2, rake = 0.05, aft = 0.05, lift = 0.2, tail = 0.95, rail = 0.42, shields = true, posts = true },
	brig = { wide = 0.42, stern = 0.7, bow = 0.32, back = 0.36, rake = 0.05, lift = 0.14, tail = 0.4, rail = 0.42, sprit = 0.24, ports = true },
	trawler = { wide = 0.45, stern = 0.78, bow = 0.62, back = 0.1, rake = 0.09, lift = 0.16, tail = 0.45, rail = 0.4, gantry = true, tyres = true },
	tug = { wide = 0.45, stern = 0.85, bow = 0.42, back = 0.06, rake = 0.05, lift = 0.14, tail = 0.42, rail = 0.32, aft = 0.02, funnel = true, tyres = true },
	lifeboat = { wide = 0.55, stern = 0.88, bow = 0.34, back = 0, rake = 0.12, lift = 0.36, tail = 0.05, rail = 0.05, stanchions = true },
	patrol = { wide = 0.55, stern = 0.88, bow = 0.34, back = 0, rake = 0.14, lift = 0.36, tail = 0.05, rail = 0.05, stanchions = true, gun = true },
	barge = { wide = 0.5, stern = 0.95, bow = 0.1, back = 0, rake = 0.05, lift = 0.12, tail = 0.12, rail = 0.12, blunt = 0.82, hatches = true },
}
Shapes.LINES = LINES

-- One hull's lines: `beam` wide and `depth` deep, `length` long.
type Hull = { form: string, length: number, beam: number, depth: number, lines: any, rail: number }

-- Its half breadth at the rail, `t` along from bow (0) to stern (1).
local function breadth(h: Hull, t: number): number
	local l = h.lines
	local blunt = l.blunt or 0
	if t < l.wide then
		local k = 1 - t / l.wide
		local full = (1 - k ^ 2.3) ^ 0.82
		return h.beam / 2 * mix(blunt, 1, full)
	end
	return h.beam / 2 * mix(1, l.stern, ((t - l.wide) / (1 - l.wide)) ^ 1.9)
end

-- The height of its rail and of its keel line there.
local function rail_at(h: Hull, t: number): number
	local l = h.lines
	local rise = if t < 0.6 then l.bow * (1 - t / 0.6) ^ 2 else l.back * ((t - 0.6) / 0.4) ^ 2
	return h.depth / 2 + h.rail + rise * h.depth * 0.8
end

local function keel_at(h: Hull, t: number): number
	local l = h.lines
	local low = -h.depth / 2
	if t < l.lift then
		local k = 1 - t / l.lift
		return low + (h.depth * 0.92) * k ^ 2.4
	elseif t > 0.62 then
		return low + h.depth * l.tail * ((t - 0.62) / 0.38) ^ 1.7
	end
	return low
end

-- How far out a section reaches at a height, for a share of its breadth.
local function reach(h: Hull, t: number, y: number): number
	local wide = breadth(h, t)
	local low, high = keel_at(h, t), rail_at(h, t)
	if high - low < 1e-4 then
		return wide
	end
	local up = clamp((y - low) / (high - low), 0, 1)
	-- Towards the bow every section sharpens to a V.
	local sharp = clamp(1 - t / 0.45, 0, 1) * (1 - (h.lines.blunt or 0))
	local full
	if h.form == "vee" then
		local chine = 0.36
		full = if up < chine then 0.84 * up / chine else mix(0.84, 1, ((up - chine) / (1 - chine)) ^ 0.8)
	elseif h.form == "flat" then
		local chine = 0.07
		full = if up < chine then 0.9 * up / chine else mix(0.9, 1, (up - chine) / (1 - chine))
	else
		full = (1 - (1 - up) ^ 2.6) ^ 0.62
	end
	local vee = up ^ 0.95
	return wide * mix(full, vee, sharp * 0.75)
end

-- Where a place on the hull is along the boat: the bow leans forward with
-- height, and a pointed stern leans aft the same way.
local function along(h: Hull, t: number, y: number): number
	local lean = h.lines.rake * clamp(1 - t / 0.35, 0, 1) - (h.lines.aft or 0) * clamp(1 - (1 - t) / 0.35, 0, 1)
	local up = clamp((y + h.depth / 2) / h.depth, 0, 1.6)
	return h.length * (t - 0.5 - lean * (up - 1))
end

-- Where a bowsprit ends: what a headsail and the stay from the masthead are
-- made fast to.
local function sprit_end(h: Hull): Point
	local y = rail_at(h, 0.02)
	local long = h.length * h.lines.sprit
	return { 0, y + long * 0.24, along(h, 0, y) - long * 0.72 }
end

-- The rows of a hull's skin, bottom to top: the bottom paint to the
-- waterline, the sides, and the stripe under the rail.
local function skin(m: Mesh, h: Hull, at_x: number, water: number, paint: string, stripe: string, stations: number)
	local boot = shade(paint, 0.45)
	local rows = { { 0, 0.34, 0.62, 0.84, 1 }, { 0.3, 0.65, 1 }, { 1 } }
	local rings = {}
	for i = 0, stations do
		local t = i / stations
		-- Closer together at the bow, where the lines bend most.
		t = mix(t, t * t, 0.45)
		local low, high = keel_at(h, t), rail_at(h, t)
		local band = high - h.depth * 0.13
		local edges = { math.max(low, math.min(water, high)), math.max(low, band), high }
		edges[2] = math.max(edges[1], edges[2])
		local ring = { left = {}, right = {}, colour = {} }
		local from = low
		for r, shares in rows do
			for _, share in shares do
				local y = mix(from, edges[r], share)
				local x = reach(h, t, y)
				local z = along(h, t, y)
				table.insert(ring.right, corner(m, at_x + x, y, z))
				table.insert(ring.left, corner(m, at_x - x, y, z))
				table.insert(ring.colour, if r == 1 then boot elseif r == 2 then paint else stripe)
			end
			from = edges[r]
		end
		table.insert(rings, ring)
	end
	for i = 1, #rings - 1 do
		local a, b = rings[i], rings[i + 1]
		for r = 1, #a.right - 1 do
			local colour = a.colour[r + 1]
			quad(m, a.right[r], a.right[r + 1], b.right[r + 1], b.right[r], colour)
			quad(m, a.left[r + 1], a.left[r], b.left[r], b.left[r + 1], colour)
		end
	end
	-- The flat stern.
	local last = rings[#rings]
	for r = 1, #last.right - 1 do
		local colour = last.colour[r + 1]
		local function again(i: number): number
			return corner(m, m.x[i], m.y[i], m.z[i])
		end
		quad(m, again(last.left[r]), again(last.right[r]), again(last.right[r + 1]), again(last.left[r + 1]), colour)
	end
	-- A blunt bow closes the same way.
	local first = rings[1]
	if h.lines.blunt then
		for r = 1, #first.right - 1 do
			quad(m, first.right[r], first.left[r], first.left[r + 1], first.right[r + 1], first.colour[r + 1])
		end
	end
end

-- The deck or floor inside a hull at height `y`, the sides' inner faces
-- and the cap along the rail.
local function inside(m: Mesh, h: Hull, at_x: number, y: number, deck: string, cap: string, inner: string, stations: number)
	local thick = clamp(h.beam * 0.025, 0.03, 0.16)
	local before: any = nil
	for i = 0, stations do
		local t = i / stations
		t = mix(0.002, 0.985, mix(t, t * t, 0.45))
		local top = rail_at(h, t)
		local out = reach(h, t, top)
		local z_top = along(h, t, top)
		local in_top = math.max(out - thick, 0.004)
		local floor = math.max(y, keel_at(h, t) + 0.02)
		local in_low = math.max(math.min(reach(h, t, floor) - thick * 0.6, in_top), 0.004)
		local z_low = along(h, t, floor)
		local now = { out = out, top = top, z_top = z_top, in_top = in_top, floor = floor, in_low = in_low, z_low = z_low }
		if before then
			local a = before
			for side = -1, 1, 2 do
				local function p(x: number, height: number, z: number): Point
					return { at_x + side * x, height, z }
				end
				local up1, up2 = p(a.in_top, a.top + 0.012, a.z_top), p(now.in_top, now.top + 0.012, now.z_top)
				local out1, out2 = p(a.out + 0.008, a.top + 0.012, a.z_top), p(now.out + 0.008, now.top + 0.012, now.z_top)
				local low1, low2 = p(a.in_low, a.floor, a.z_low), p(now.in_low, now.floor, now.z_low)
				local mid1, mid2 = { at_x, a.floor, a.z_low }, { at_x, now.floor, now.z_low }
				if side > 0 then
					flat_quad(m, up1, up2, out2, out1, cap)
					flat_quad(m, low1, low2, up2, up1, inner)
					flat_quad(m, mid1, mid2, low2, low1, deck)
				else
					flat_quad(m, up2, up1, out1, out2, cap)
					flat_quad(m, low2, low1, up1, up2, inner)
					flat_quad(m, mid2, mid1, low1, low2, deck)
				end
			end
		end
		before = now
	end
	-- The inside of the stern, and its cap.
	local e = before
	flat_quad(m, { at_x + e.in_low, e.floor, e.z_low }, { at_x - e.in_low, e.floor, e.z_low }, { at_x - e.in_top, e.top, e.z_top }, { at_x + e.in_top, e.top, e.z_top }, inner)
	local back = along(h, 1, e.top)
	flat_quad(m, { at_x + e.in_top, e.top + 0.012, e.z_top }, { at_x - e.in_top, e.top + 0.012, e.z_top }, { at_x - e.in_top, e.top + 0.012, back + 0.01 }, { at_x + e.in_top, e.top + 0.012, back + 0.01 }, cap)
end

-- Rows of windows round a cabin: dark panes a little proud of its walls.
local function panes(m: Mesh, x: number, y: number, z: number, w: number, h: number, d: number, count: number, front: boolean)
	local gap = d / count
	for side = -1, 1, 2 do
		for i = 1, count do
			local zc = z - d / 2 + gap * (i - 0.5)
			block(m, x + side * w / 2, y, zc, 0.03, h, gap * 0.68, GLASS)
		end
	end
	if front then
		local across = math.max(2, math.floor(w / math.max(h * 1.4, 0.3) + 0.5))
		local each = w * 0.92 / across
		for i = 1, across do
			block(m, x - w * 0.46 + each * (i - 0.5), y, z - d / 2, each * 0.8, h, 0.03, GLASS)
		end
	end
end

-- What stands on the deck, in the same place and size as the solid box the
-- game gives it (hulls.luau's `top`).
local function top(m: Mesh, d: any, box: any, water_deck: number)
	local x, z = box.x, box.z
	local w, h, long = box.w, box.h, box.d
	local base = water_deck
	local white = shade(d.stripe, 1.35)
	local wall = if d.top == "castle" then d.paint elseif d.top == "sealed" then d.paint else white
	if d.top == "cuddy" then
		block(m, x, base + h * 0.4, z, w, h * 0.8, long, wall, 0.18, long * 0.3, shade(wall, 0.94))
		-- A raked windscreen behind it.
		block(m, x, base + h * 1.02, z + long * 0.46, w * 0.86, h * 0.62, 0.04, GLASS, 0.12, 0)
		if d.power > 15 then
			for side = -1, 1, 2 do
				block(m, x + side * w * 0.24, base + 0.2, z + long * 0.5 + 0.75, 0.5, 0.4, 0.5, shade(d.stripe, 0.9))
				block(m, x + side * w * 0.24, base + 0.6, z + long * 0.5 + 1, 0.5, 0.5, 0.1, shade(d.stripe, 0.9), 0.1)
			end
		end
	elseif d.top == "cabin" then
		block(m, x, base + h * 0.42, z, w, h * 0.84, long, wall, 0.14, long * 0.14, shade(wall, 0.96))
		panes(m, x, base + h * 0.5, z + long * 0.04, w * 0.945, h * 0.3, long * 0.7, 4, false)
		block(m, x, base + h * 0.88, z + long * 0.3, w * 0.5, h * 0.1, long * 0.34, shade(d.deck, 0.8))
	elseif d.top == "sealed" then
		block(m, x, base + h * 0.3, z, w, h * 0.6, long, wall, 0.08, long * 0.08)
		block(m, x, base + h * 0.76, z + long * 0.02, w * 0.86, h * 0.36, long * 0.72, wall, 0.2, long * 0.1, shade(wall, 0.92))
		panes(m, x, base + h * 0.72, z + long * 0.02, w * 0.82, h * 0.16, long * 0.6, 4, true)
		bar(m, { { x, base + h * 0.9, z + long * 0.2 }, { x, base + h * 1.7, z + long * 0.24 } }, 0.05, 0.03, 5, METAL)
	elseif d.top == "castle" then
		block(m, x, base + h * 0.5, z, w, h, long, shade(d.paint, 1.12), 0.02, 0, d.deck)
		panes(m, x, base + h * 0.55, z, w * 0.99, h * 0.32, long * 0.8, 3, false)
		-- A rail round the top.
		for side = -1, 1, 2 do
			block(m, x + side * w * 0.48, base + h * 1.35, z, 0.08, 0.07, long * 0.96, d.stripe)
			for i = 0, 5 do
				block(m, x + side * w * 0.48, base + h * 1.17, z - long * 0.46 + long * 0.92 * i / 5, 0.05, h * 0.34, 0.05, d.stripe)
			end
		end
		block(m, x, base + h * 1.35, z - long * 0.48, w * 0.96, 0.07, 0.08, d.stripe)
	else
		-- A wheelhouse: walls, a band of windows, a roof that overhangs.
		local low = if d.top == "bridge" then h * 0.52 else 0
		if low > 0 then
			block(m, x, base + low / 2, z, w, low, long, white, 0.04, long * 0.06, shade(white, 0.92))
			panes(m, x, base + low * 0.58, z, w * 0.985, low * 0.3, long * 0.8, 5, false)
		end
		local rw, rl = if low > 0 then w * 0.78 else w, if low > 0 then long * 0.5 else long
		local rz = if low > 0 then z - long * 0.1 else z
		local rh = h - low
		block(m, x, base + low + rh * 0.47, rz, rw, rh * 0.94, rl, white, 0.05, rl * 0.05)
		panes(m, x, base + low + rh * 0.64, rz, rw * 0.965, rh * 0.32, rl * 0.86, 3, true)
		block(m, x, base + h * 0.97, rz, rw * 1.1, rh * 0.06, rl * 1.12, shade(d.stripe, 0.9))
		bar(m, { { x, base + h, rz + rl * 0.2 }, { x, base + h * 1.6, rz + rl * 0.24 } }, 0.06, 0.03, 5, METAL)
		block(m, x, base + h * 1.35, rz + rl * 0.22, rw * 0.4, 0.05, 0.05, METAL)
	end
end

-- What marks each kind of boat out: posts and wires, shields, tyres, a
-- funnel, a net gallows, hatches.
local function extras(m: Mesh, d: any, h: Hull, house: any)
	local l = h.lines
	local deck = d.depth / 2
	if l.stanchions then
		-- Posts and two wires round the rail.
		local high = clamp(d.length * 0.02, 0.45, 0.8)
		for side = -1, 1, 2 do
			local tops, mids = {}, {}
			for i = 0, 7 do
				local t = mix(0.06, 0.94, i / 7)
				local y = rail_at(h, t)
				local x = side * (reach(h, t, y) - 0.06)
				local z = along(h, t, y)
				bar(m, { { x, y, z }, { x, y + high, z } }, 0.014, 0.012, 3, METAL)
				table.insert(tops, { x, y + high, z })
				table.insert(mids, { x, y + high * 0.55, z })
			end
			if d.shape ~= "twin" then
				bar(m, tops, 0.01, 0.01, 3, METAL)
				bar(m, mids, 0.008, 0.008, 3, METAL)
			end
		end
	end
	if l.shields then
		for side = -1, 1, 2 do
			for i = 1, 11 do
				local t = mix(0.17, 0.83, (i - 1) / 10)
				local y = rail_at(h, t) - 0.16
				local x = side * (reach(h, t, y) + 0.03)
				local z = along(h, t, y)
				local colour = if i % 2 == 0 then d.stripe else shade(d.cloth, 0.9)
				local rim = {}
				local r = d.length * 0.021
				local mid = corner(m, x + side * 0.08, y, z)
				for s = 1, 10 do
					local a = s / 10 * math.pi * 2
					rim[s] = corner(m, x, y + math.sin(a) * r, z + math.cos(a) * r)
				end
				for s = 1, 10 do
					local n = s % 10 + 1
					if side > 0 then
						face(m, mid, rim[n], rim[s], colour)
					else
						face(m, mid, rim[s], rim[n], colour)
					end
				end
			end
		end
	end
	if l.posts then
		-- The curled stem and stern posts.
		for _, e in { { t = 0, way = -1 }, { t = 1, way = 1 } } do
			local y = rail_at(h, e.t)
			local z = along(h, e.t, y)
			local s = d.length * 0.05
			local points = {}
			for i = 0, 8 do
				local a = i / 8 * math.pi * 1.45
				local r = s * mix(1, 0.42, i / 8)
				table.insert(points, { 0, y - s * 0.1 + s * 0.9 * i / 8 + math.sin(a) * r * 0.7, z + e.way * (1 - math.cos(a)) * r * 0.5 })
			end
			bar(m, points, s * 0.17, s * 0.07, 6, d.paint)
		end
	end
	if l.sprit then
		local y = rail_at(h, 0.02)
		local z = along(h, 0, y)
		local long = d.length * l.sprit
		bar(m, { { 0, y - 0.05, z + long * 0.28 }, sprit_end(h) }, d.length * 0.011, d.length * 0.006, 6, SPAR)
	end
	if l.ports then
		for side = -1, 1, 2 do
			for i = 1, 7 do
				local t = mix(0.24, 0.8, (i - 1) / 6)
				local y = mix(d.depth / 2, rail_at(h, t), 0) - d.depth * 0.13
				block(m, side * (reach(h, t, y) - 0.01), y, along(h, t, y), 0.12, d.depth * 0.09, d.depth * 0.11, DARK)
			end
		end
	end
	if l.ports then
		-- The captain's windows across the stern.
		local y = deck + (rail_at(h, 1) - deck) * 0.36
		local wide = reach(h, 1, y) * 1.7
		for i = 1, 5 do
			block(m, wide * ((i - 0.5) / 5 - 0.5), y, along(h, 1, y), wide * 0.13, d.depth * 0.17, 0.09, "#d9a441")
		end
		block(m, 0, y - d.depth * 0.14, along(h, 1, y) + 0.06, wide * 1.06, 0.09, 0.2, d.stripe)
		block(m, 0, y + d.depth * 0.14, along(h, 1, y) + 0.06, wide * 1.06, 0.09, 0.2, d.stripe)
	end
	if l.gantry then
		-- The net gallows over the stern, and a winch.
		local z = d.length * 0.4
		local high = d.length * 0.17
		for side = -1, 1, 2 do
			bar(m, { { side * d.beam * 0.34, deck, z }, { side * d.beam * 0.26, deck + high, z + 0.1 } }, 0.11, 0.09, 6, d.stripe)
		end
		bar(m, { { -d.beam * 0.28, deck + high, z + 0.1 }, { d.beam * 0.28, deck + high, z + 0.1 } }, 0.1, 0.1, 6, d.stripe)
		bar(m, { { -d.beam * 0.2, deck + 0.4, d.length * 0.24 }, { d.beam * 0.2, deck + 0.4, d.length * 0.24 } }, 0.34, 0.34, 9, "#4b6a5c")
	end
	if l.funnel then
		local z = d.length * 0.2
		bar(m, { { 0, deck, z }, { 0, deck + d.length * 0.17, z + 0.25 } }, d.beam * 0.09, d.beam * 0.08, 10, d.stripe)
		bar(m, { { 0, deck + d.length * 0.17, z + 0.25 }, { 0, deck + d.length * 0.19, z + 0.28 } }, d.beam * 0.083, d.beam * 0.083, 10, DARK)
		block(m, 0, deck + 0.4, d.length * 0.36, 0.5, 0.8, 0.5, DARK)
	end
	if l.tyres then
		for side = -1, 1, 2 do
			for i = 1, 5 do
				local t = mix(0.22, 0.86, (i - 1) / 4)
				local y = rail_at(h, t) - d.depth * 0.2
				local r = clamp(d.depth * 0.09, 0.2, 0.42)
				local x = side * (reach(h, t, y) + r * 0.36)
				local z = along(h, t, y)
				local points = {}
				for s = 0, 10 do
					local a = s / 10 * math.pi * 2
					points[s + 1] = { x, y + math.sin(a) * r, z + math.cos(a) * r }
				end
				bar(m, points, r * 0.32, r * 0.32, 5, DARK)
			end
		end
	end
	if l.hatches then
		local aft = 0.42 * d.length
		if house then
			aft = house.z - house.d / 2 - d.length * 0.03
		end
		local each = (aft + d.length * 0.4) / 3
		for i = 1, 3 do
			block(m, 0, deck + 0.3, each * (i - 0.5) - d.length * 0.4, d.beam * 0.7, 0.6, each * 0.86, shade(d.stripe, 0.9), 0.02, 0, shade(d.paint, 1.3))
		end
	end
	if l.gun then
		local z = -d.length * 0.3
		bar(m, { { 0, deck, z }, { 0, deck + 0.5, z } }, 0.6, 0.45, 9, shade(d.paint, 0.9))
		block(m, 0, deck + 0.75, z, 0.8, 0.55, 1, d.paint, 0.2, 0.2)
		bar(m, { { 0, deck + 0.8, z - 0.4 }, { 0, deck + 0.95, z - 2 } }, 0.06, 0.05, 6, DARK)
	end
end

-- The rig -----------------------------------------------------------------

-- Where each mast stands and how tall it is, its foot on the deck.
function Shapes.masts(d: any): { { z: number, high: number } }
	if d.rig == "none" or d.mast <= 0 then
		return {}
	end
	local masts = {}
	if d.masts == 1 then
		local at = if d.rig == "cat" then -0.24 elseif d.rig == "square" or d.rig == "lug" then -0.04 elseif d.rig == "lateen" then -0.1 else -0.11
		table.insert(masts, { z = at * d.length, high = d.mast })
	elseif d.masts == 2 then
		table.insert(masts, { z = -0.21 * d.length, high = d.mast * 0.93 })
		table.insert(masts, { z = 0.13 * d.length, high = d.mast })
	else
		table.insert(masts, { z = -0.27 * d.length, high = d.mast * 0.9 })
		table.insert(masts, { z = 0.02 * d.length, high = d.mast })
		table.insert(masts, { z = 0.28 * d.length, high = d.mast * 0.8 })
	end
	return masts
end

-- A piece of the rig that moves, in its own space: y up its front edge
-- from the point it swings about, z back along its foot (x across, for a
-- sail hung from a yard).
--
-- `turn` is how it is worked: `boom` swings by the sheet, `jib` the same
-- about its stay, `yard` is braced round. `lean` is how far its y leans
-- aft, in degrees. `drops` marks a spar that comes down as the sail under
-- it is reefed, by the sail's height, and `peak` how many degrees it slopes
-- up while there is sail under it.
--
-- A sail's mesh is flat; the game bends it (shaders/sail.glsl) from its
-- `edge`, {front at the foot, front at the head, back at the foot, back at
-- the head}, and its `cut`, {height, how much higher the back of the foot
-- is, and of the head, and its belly as a share of its width, below 0 for
-- a sail hung across the boat}.
export type Piece = {
	name: string,
	mesh: Mesh,
	at: Point,
	lean: number,
	turn: string,
	sail: boolean,
	drops: number,
	peak: number,
	edge: { number },
	cut: { number },
}

-- Where a sail's cloth is, a share `u` back and `v` up.
local function cloth_at(edge: { number }, cut: { number }, u: number, v: number): (number, number)
	return mix(mix(edge[1], edge[2], v), mix(edge[3], edge[4], v), u), v * cut[1] + u * mix(cut[2], cut[3], v)
end
Shapes.cloth_at = cloth_at

-- The flat cloth, a face each side, its panels sewn in two shades.
local function cloth(edge: { number }, cut: { number }, colour: string): Mesh
	local m = new()
	local rows, cols = 8, 7
	local across = cut[4] < 0
	local seam = shade(colour, 0.965)
	for layer = -1, 1, 2 do
		local grid = {}
		for r = 0, rows do
			grid[r] = {}
			for c = 0, cols do
				local along, up = cloth_at(edge, cut, c / cols, r / rows)
				grid[r][c] = if across then corner(m, along, up, layer * 0.01) else corner(m, layer * 0.01, up, along)
			end
		end
		for r = 0, rows - 1 do
			local shown = if r % 2 == 0 then colour else seam
			for c = 0, cols - 1 do
				local p, q, t, w = grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]
				if (layer > 0) == (across == (cut[1] > 0)) then
					quad(m, p, q, t, w, shown)
				else
					quad(m, p, w, t, q, shown)
				end
			end
		end
	end
	return m
end

-- The lines a boat of design `d` is drawn by.
local function hull_of(d: any): Hull
	local lines = LINES[d.kind]
	if lines.wide == nil or (d.shape == "raft") then
		lines = LINES.rowboat
	end
	local form = if d.shape == "vee" then "vee" elseif d.shape == "flat" then "flat" else "round"
	return { form = form, length = d.length, beam = d.beam, depth = d.depth, lines = lines, rail = (lines.rail or 0) * clamp(d.length / 10, 0.4, 2.2) }
end

-- Each hull a boat of design `d` floats on, where its middle is, and whether
-- it has holds: one, or the two or three of a catamaran or an outrigger.
local function floats_of(d: any, h: Hull, boxes: { any }): { { hull: Hull, x: number, y: number, main: boolean } }
	if d.shape ~= "twin" and d.shape ~= "tri" then
		return { { hull = h, x = 0, y = 0, main = true } }
	end
	local out = {}
	for _, box in boxes do
		if box.hull and box.name ~= "deck" then
			local main = box.name == "hull" or d.shape == "twin"
			local one: Hull = { form = "round", length = d.length, beam = box.w / 0.86, depth = if main then d.depth else box.h * 1.1, lines = h.lines, rail = 0 }
			table.insert(out, { hull = one, x = box.x, y = if main then 0 else box.y, main = main })
		end
	end
	return out
end

-- Every moving piece of a boat's rig.
function Shapes.rig(d: any): { Piece }
	local pieces: { Piece } = {}
	local masts = Shapes.masts(d)
	if #masts == 0 or d.sail <= 0 then
		return pieces
	end
	local deck = d.depth / 2
	local h = hull_of(d)
	local function sail(name: string, at: Point, turn: string, lean: number, edge: { number }, cut: { number })
		table.insert(pieces, { name = name, mesh = cloth(edge, cut, d.cloth), at = at, lean = lean, turn = turn, sail = true, drops = 0, peak = 0, edge = edge, cut = cut })
	end
	local function spar(name: string, at: Point, turn: string, points: { Point }, from: number, to: number, colour: string, drops: number?, peak: number?)
		local m = new()
		bar(m, points, from, to, 6, colour)
		table.insert(pieces, { name = name, mesh = m, at = at, lean = 0, turn = turn, sail = false, drops = drops or 0, peak = peak or 0, edge = {}, cut = {} })
	end
	-- A three-cornered sail set on a stay from the bow, `area` of it.
	local function jib(mast: any, stem: Point, tall: number, area: number)
		local run = mast.z - stem[3]
		local stay = math.sqrt(tall * tall + run * run)
		local width = clamp(area * 2 / (stay * 0.95), 0.4, run * 1.15)
		-- Its foot rises a little as it goes aft, however far its stay leans.
		sail("jib", stem, "jib", math.deg(math.atan2(run, tall)), { 0, 0, width, 0.04 }, { stay * 0.95, width * (run / tall + 0.12), 0, 0.11 })
	end
	local thick = clamp(d.length * 0.006, 0.025, 0.2)
	local each = d.sail / #masts
	for i, mast in masts do
		local id = tostring(i)
		if d.rig == "square" then
			-- One or three sails a mast, each on its own yard, the widest low.
			local count = if mast.high > 18 then 3 else 1
			local shares = if count == 3 then { 0.42, 0.36, 0.22 } else { 1 }
			local y = deck + mast.high * (if count == 3 then 0.12 else 0.2)
			local room = mast.high * 0.86 - (y - deck)
			for n = 1, count do
				local high = room * (if count == 3 then ({ 0.38, 0.35, 0.27 })[n] else 1)
				local wide = math.min(each * shares[n] / (high * 0.92), d.beam * 2.4)
				local head = wide * (if count == 3 then 0.88 else 0.96)
				y += high
				local at = { 0, y - 0.04, mast.z - thick * 3.2 }
				sail("sail" .. id .. n, at, "yard", 0, { -head / 2, -wide / 2, head / 2, wide / 2 }, { -high * 0.94, 0, 0, -0.16 })
				spar("yard" .. id .. n, at, "yard", { { -head * 0.54, 0.04, thick * 1.6 }, { 0, 0.04, thick * 1.6 }, { head * 0.54, 0.04, thick * 1.6 } }, thick, thick, SPAR)
			end
		elseif d.rig == "lateen" then
			-- A three-cornered sail under a long yard slung from the mast, its
			-- low end forward.
			local at = { 0, deck + 0.35, mast.z }
			local long = math.sqrt(each * 2 / 0.62) * 1.1
			local tall = math.min(mast.high * 1.2, long * 0.84)
			local fore, aft = -long * 0.34, long * 0.26
			local foot = each * 2 / tall
			sail("sail" .. id, at, "boom", 0, { fore, aft, fore + foot, aft + 0.05 }, { tall, 0.25, 0, 0.12 })
			spar("yard" .. id, at, "boom", { { 0, -0.12, fore - 0.16 }, { 0, tall / 2, (fore + aft) / 2 - 0.02 }, { 0, tall + 0.2, aft + 0.12 } }, thick * 0.9, thick * 0.6, SPAR)
		elseif d.rig == "gaff" or d.rig == "lug" then
			-- Four-cornered, a boom at its foot and a spar along its head.
			local staysail = d.rig == "gaff" and i == 1
			local main = each * (if staysail then 0.7 else 1)
			local at = { 0, deck + clamp(mast.high * 0.13, 0.35, 2.4), mast.z }
			local luff = mast.high * (if d.rig == "gaff" then 0.55 else 0.62)
			local foot = main / (luff * 0.95)
			local fore = if d.rig == "lug" then -foot * 0.22 else thick * 1.4
			local peak = foot * (if d.rig == "gaff" then 0.5 else 0.16)
			local head = foot * (if d.rig == "gaff" then 0.7 else 0.96)
			sail("sail" .. id, at, "boom", 0, { fore, fore, fore + foot, fore + head }, { luff, 0, peak, 0.1 })
			spar("boom" .. id, at, "boom", { { 0, -0.05, fore }, { 0, -0.05, fore + foot * 1.04 } }, thick, thick * 0.8, SPAR)
			spar("gaff" .. id, at, "boom", { { 0, luff + 0.04, fore - 0.05 }, { 0, luff + peak + 0.05, fore + head + 0.05 } }, thick * 0.9, thick * 0.6, SPAR, luff, math.deg(math.atan2(peak, head)))
			if staysail then
				local bow = if h.lines.sprit then sprit_end(h) else { 0, rail_at(h, 0.04) + 0.1, -d.length * 0.47 }
				jib(mast, { 0, bow[2] + 0.05, bow[3] + d.length * 0.02 }, deck + mast.high * 0.86 - bow[2], main * 0.43)
			end
		else
			-- A three-cornered mainsail on a boom, and a jib on a sloop.
			local main = each * (if d.rig == "sloop" then 0.58 else 1)
			local at = { 0, deck + clamp(mast.high * 0.09, 0.3, 2.2), mast.z }
			local luff = mast.high * 0.9 - (at[2] - deck)
			local foot = main * 2 / (luff * 1.05)
			sail("sail" .. id, at, "boom", 0, { thick * 1.6, thick * 1.6, foot, foot * 0.07 }, { luff, 0, 0, 0.1 })
			spar("boom" .. id, at, "boom", { { 0, -0.05, 0.04 }, { 0, -0.05, foot * 1.05 } }, thick * 0.9, thick * 0.8, METAL)
			if d.rig == "sloop" and i == 1 then
				local low = if d.shape == "twin" or d.shape == "raft" then deck else rail_at(h, 0.04)
				jib(mast, { 0, low + 0.1, -d.length * 0.455 }, mast.high * 0.88, each * 0.42)
			end
		end
	end
	return pieces
end

-- The whole boat ----------------------------------------------------------

-- Everything that doesn't move, as one shape: `boxes` is hulls.luau's and
-- `water` the waterline over the middle of the hull, where the bottom
-- paint ends.
function Shapes.boat(d: any, boxes: { any }, water: number): Mesh
	local m = new()
	local deck = d.depth / 2
	local h = hull_of(d)
	local paint_at = clamp(water + d.depth * 0.04, -d.depth * 0.45, d.depth * 0.4)
	local cap = shade(d.stripe, 0.92)
	if d.shape == "raft" then
		local count = math.max(5, math.floor(d.beam / (d.depth * 0.95) + 0.5))
		local each = d.beam / count
		for i = 1, count do
			local x = -d.beam / 2 + each * (i - 0.5)
			local long = d.length / 2 * (1 - 0.03 * (i % 3))
			bar(m, { { x, 0, -long }, { x, 0, 0 }, { x, 0, long } }, each * 0.5, each * 0.47, 9, shade(d.paint, 0.86 + 0.08 * (i % 3)))
		end
		for i = 1, 4 do
			local z = d.length * (-0.42 + 0.28 * (i - 1))
			bar(m, { { -d.beam * 0.5, deck + 0.03, z }, { d.beam * 0.5, deck + 0.03, z } }, 0.06, 0.06, 6, d.stripe)
		end
		local planks = 7
		for i = 1, planks do
			block(m, 0, deck + 0.1, d.length * (-0.3 + 0.62 * (i - 0.5) / planks), d.beam * 0.72, 0.05, d.length * 0.62 / planks * 0.88, shade(d.deck, 0.92 + 0.05 * (i % 3)))
		end
	elseif d.shape == "twin" then
		for _, box in boxes do
			if box.hull and box.name ~= "deck" then
				local one: Hull = { form = "round", length = d.length, beam = box.w / 0.86, depth = d.depth, lines = h.lines, rail = 0 }
				skin(m, one, box.x, paint_at, d.paint, d.stripe, 14)
				inside(m, one, box.x, deck - 0.02, d.deck, cap, d.paint, 10)
			end
		end
		local bridge = boxes[1]
		block(m, 0, deck - d.depth * 0.08, bridge.z, bridge.w * 1.04, d.depth * 0.16, bridge.d, d.paint, 0, 0, d.deck)
		-- The net between the bows, and the beam that holds it.
		local front = bridge.z - bridge.d / 2
		local bow = -d.length * 0.44
		flat_quad(m, { -bridge.w / 2, deck - 0.06, front }, { bridge.w / 2, deck - 0.06, front }, { bridge.w / 2, deck - 0.06, bow }, { -bridge.w / 2, deck - 0.06, bow }, "#5b656b")
		flat_quad(m, { bridge.w / 2, deck - 0.08, front }, { -bridge.w / 2, deck - 0.08, front }, { -bridge.w / 2, deck - 0.08, bow }, { bridge.w / 2, deck - 0.08, bow }, "#5b656b")
		bar(m, { { -d.beam * 0.42, deck, bow }, { d.beam * 0.42, deck, bow } }, 0.09, 0.09, 8, METAL)
	elseif d.shape == "tri" then
		for _, box in boxes do
			if box.hull then
				local main = box.name == "hull"
				local one: Hull = { form = "round", length = box.d / (if main then 0.92 else 0.96), beam = box.w / (if main then 0.84 else 0.9), depth = if main then d.depth else box.h * 1.1, lines = h.lines, rail = 0 }
				local part = new()
				skin(part, one, 0, paint_at - (if main then 0 else box.y), d.paint, d.stripe, if main then 16 else 12)
				if main then
					inside(part, one, 0, d.depth * 0.12, d.deck, cap, shade(d.paint, 0.8), 14)
				else
					inside(part, one, 0, one.depth * 0.42, d.deck, cap, d.paint, 10)
				end
				-- Set each hull in its place.
				local first = #m.x
				for i = 1, #part.x do
					corner(m, part.x[i] + box.x, part.y[i] + (if main then 0 else box.y), part.z[i])
				end
				for i = 1, #part.faces, 3 do
					local n = #m.faces
					m.faces[n + 1], m.faces[n + 2], m.faces[n + 3] = part.faces[i] + first, part.faces[i + 1] + first, part.faces[i + 2] + first
				end
				table.move(part.colours, 1, #part.colours, #m.colours + 1, m.colours)
			end
		end
		local float = boxes[3]
		for _, z in { -d.length * 0.16, d.length * 0.14 } do
			local points = {}
			for i = 0, 10 do
				local x = mix(float.x, -float.x, i / 10)
				local over = 1 - (x / float.x) ^ 2
				table.insert(points, { x, mix(float.y + float.h / 2, deck + 0.16, over ^ 0.7), z })
			end
			bar(m, points, 0.055, 0.055, 6, SPAR)
		end
		block(m, 0, deck + 0.2, 0, d.beam * 0.5, 0.05, d.length * 0.26, d.deck)
	else
		skin(m, h, 0, paint_at, d.paint, d.stripe, 18)
		local open = d.top == "open" and d.length < 9
		local floor = if open then deck - math.min(d.depth * 0.5, 0.42) else deck
		inside(m, h, 0, floor, d.deck, cap, if open then shade(d.deck, 0.86) else d.paint, 16)
		if open then
			local benches = math.max(2, math.floor(d.length / 1.6))
			for i = 1, benches do
				local t = mix(0.3, 0.88, (i - 1) / math.max(benches - 1, 1))
				local y = mix(floor, rail_at(h, t), 0.62)
				block(m, 0, y, along(h, t, y), reach(h, t, y) * 1.8, 0.04, clamp(d.length * 0.055, 0.18, 0.34), shade(d.deck, 1.12))
			end
		elseif d.top == "open" then
			for i = 1, 8 do
				local t = mix(0.22, 0.8, (i - 1) / 7)
				block(m, 0, deck + 0.3, along(h, t, deck), reach(h, t, deck) * 1.7, 0.06, 0.26, shade(d.deck, 1.12))
			end
		end
		local house = nil
		for _, box in boxes do
			if box.name == "top" then
				house = box
			end
		end
		extras(m, d, h, house)
	end
	if d.shape == "twin" and h.lines.stanchions then
		for side = -1, 1, 2 do
			for i = 0, 4 do
				local z = mix(-d.length * 0.36, d.length * 0.4, i / 4)
				bar(m, { { side * d.beam * 0.47, deck, z }, { side * d.beam * 0.47, deck + 0.62, z } }, 0.014, 0.012, 3, METAL)
			end
			bar(m, { { side * d.beam * 0.47, deck + 0.62, -d.length * 0.36 }, { side * d.beam * 0.47, deck + 0.62, d.length * 0.4 } }, 0.01, 0.01, 3, METAL)
		end
	end
	-- A keel: a deep fin with a bulb when it is weighted, a long one else.
	if d.keel > 0.02 and d.shape ~= "raft" then
		local low = -d.depth / 2
		local deep = d.keel
		local fin = shade(d.paint, 0.45)
		local spots = { 0 }
		if d.shape == "twin" then
			spots = { boxes[2].x, boxes[3].x }
		end
		for _, x in spots do
			if deep > d.depth * 0.35 and d.length < 20 then
				local long = d.length * 0.17
				block(m, x, low - deep / 2 + 0.1, -d.length * 0.02, 0.1, deep + 0.2, long, fin, -0.2, 0)
				if d.ballast > 10 then
					bar(m, { { x, low - deep, -long * 0.75 }, { x, low - deep, -long * 0.3 }, { x, low - deep, long * 0.6 } }, 0.16, 0.1, 8, fin)
				end
			else
				-- A long keel under the hull, straight along its foot, its top
				-- following the hull up at each end.
				local thick = clamp(d.beam * 0.02, 0.03, 0.2)
				local foot = low - deep
				local last: any = nil
				for i = 0, 10 do
					local t = mix(0.2, 0.93, i / 10)
					local up = keel_at(h, t) + d.depth * 0.05
					local down = if i == 0 then up - 0.02 else foot
					local z = along(h, t, up)
					local now = { up = up, down = down, z = z }
					if last then
						local l = last
						flat_quad(m, { x + thick, l.down, l.z }, { x + thick, l.up, l.z }, { x + thick, up, z }, { x + thick, down, z }, fin)
						flat_quad(m, { x - thick, l.up, l.z }, { x - thick, l.down, l.z }, { x - thick, down, z }, { x - thick, up, z }, fin)
						flat_quad(m, { x - thick, l.down, l.z }, { x + thick, l.down, l.z }, { x + thick, down, z }, { x - thick, down, z }, fin)
						if i == 10 then
							flat_quad(m, { x - thick, down, z }, { x + thick, down, z }, { x + thick, up, z }, { x - thick, up, z }, fin)
						end
					end
					last = now
				end
			end
		end
	end
	if d.motor == "outboard" and d.shape ~= "raft" then
		-- An outboard motor hung on the stern.
		local size = clamp(d.length * 0.06, 0.28, 0.6)
		local spots = if d.beam > 2.6 and d.power > 120 then { -d.beam * 0.14, d.beam * 0.14 } else { 0 }
		for _, x in spots do
			local z = d.length / 2 + size * 0.5
			block(m, x, deck + size * 0.75, z, size * 0.85, size * 1.1, size * 1.25, DARK, 0.18, size * 0.2, "#d8dadc")
			block(m, x, -d.depth * 0.18, z + size * 0.05, size * 0.3, d.depth * 1.25, size * 0.5, DARK)
			block(m, x, -d.depth * 0.72, z + size * 0.1, size * 0.34, size * 0.3, size * 0.95, DARK)
		end
	end
	for _, box in boxes do
		if box.name == "top" then
			top(m, d, box, deck)
		end
	end
	-- Masts and the ropes that hold them.
	for i, mast in Shapes.masts(d) do
		local r = clamp(mast.high * 0.0085, 0.03, 0.34)
		bar(m, { { 0, deck - d.depth * 0.3, mast.z }, { 0, deck + mast.high * 0.55, mast.z }, { 0, deck + mast.high, mast.z } }, r, r * 0.55, 7, if d.rig == "sloop" or d.rig == "cat" then "#c9ced1" else SPAR)
		local wire = clamp(d.length * 0.0011, 0.007, 0.03)
		local rope = if d.rig == "sloop" or d.rig == "cat" then METAL else ROPE
		local foot = d.beam * (if d.shape == "twin" or d.shape == "tri" then 0.44 else 0.45)
		local high = deck + mast.high * 0.9
		for side = -1, 1, 2 do
			local spots = if d.length > 16 then { 0.02, 0.05, 0.08 } else { 0.03 }
			for _, back in spots do
				bar(m, { { side * foot, deck + h.rail * 0.6, mast.z + d.length * back }, { 0, high, mast.z } }, wire, wire, 3, rope)
			end
		end
		if i == 1 and d.shape ~= "raft" then
			local stem: Point = if h.lines.sprit then sprit_end(h) else { 0, deck + d.depth * 0.3, -d.length * 0.47 }
			bar(m, { stem, { 0, high, mast.z } }, wire, wire, 3, rope)
		end
		if i == #Shapes.masts(d) and d.rig ~= "square" then
			bar(m, { { 0, deck + h.rail, d.length * 0.48 }, { 0, deck + mast.high * 0.98, mast.z } }, wire, wire, 3, rope)
		end
		if d.rig == "square" and mast.high > 18 then
			-- A top for the lookout, aft of the mast so it stays clear of the sails.
			bar(m, { { 0, deck + mast.high * 0.45, mast.z + 0.6 }, { 0, deck + mast.high * 0.462, mast.z + 0.6 } }, 0.85, 0.9, 10, SPAR)
		end
	end
	return m
end

-- A pennant for the masthead, a metre long, flying to +z.
function Shapes.pennant(colour: string): Mesh
	local m = new()
	for layer = 0, 1 do
		local a = corner(m, layer * 0.01, 0.16, 0)
		local b = corner(m, layer * 0.01, -0.16, 0)
		local c = corner(m, layer * 0.01, 0, 1)
		if layer == 1 then
			face(m, a, c, b, colour)
		else
			face(m, a, b, c, colour)
		end
	end
	return m
end

-- The box round a shape: its lowest and highest corners.
function Shapes.bounds(m: Mesh): (Point, Point)
	local low, high = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for i = 1, #m.x do
		for k, v in { m.x[i], m.y[i], m.z[i] } do
			low[k], high[k] = math.min(low[k], v), math.max(high[k], v)
		end
	end
	return low, high
end

-- The blueprint -----------------------------------------------------------

-- The lines of the boat's drawing, in metres of its own space: its side
-- (z along, y up), its stern half and its deck from above, each a list of
-- points to join.
function Shapes.blueprint(d: any, boxes: { any }): { side: { { Point } }, end_on: { { Point } }, sails: { { Point } } }
	local side, end_on, sails = {}, {}, {}
	local h = hull_of(d)
	local deck = d.depth / 2
	if d.shape == "raft" then
		side[1] = { { -d.length / 2, -deck }, { d.length / 2, -deck }, { d.length / 2, deck }, { -d.length / 2, deck }, { -d.length / 2, -deck } }
		local count = math.max(5, math.floor(d.beam / (d.depth * 0.95) + 0.5))
		local each = d.beam / count
		for i = 1, count do
			local ring = {}
			for s = 0, 12 do
				local a = s / 12 * math.pi * 2
				table.insert(ring, { -d.beam / 2 + each * (i - 0.5) + math.cos(a) * each / 2, math.sin(a) * each / 2 })
			end
			table.insert(end_on, ring)
		end
	else
		local low, high = {}, {}
		for i = 0, 24 do
			local t = i / 24
			local k, r = keel_at(h, t), rail_at(h, t)
			table.insert(low, { along(h, t, k), k })
			table.insert(high, { along(h, t, r), r })
		end
		local outline = {}
		for _, p in low do
			table.insert(outline, p)
		end
		for i = #high, 1, -1 do
			table.insert(outline, high[i])
		end
		table.insert(outline, low[1])
		side[1] = outline
		local function section(one: Hull, x0: number, y0: number, t: number)
			local ring = {}
			local bottom, rail = keel_at(one, t), rail_at(one, t)
			for i = 0, 10 do
				local y = mix(rail, bottom, i / 10)
				table.insert(ring, { x0 - reach(one, t, y), y0 + y })
			end
			for i = 10, 0, -1 do
				local y = mix(rail, bottom, i / 10)
				table.insert(ring, { x0 + reach(one, t, y), y0 + y })
			end
			table.insert(end_on, ring)
		end
		for _, one in floats_of(d, h, boxes) do
			section(one.hull, one.x, one.y, h.lines.wide)
		end
		if d.shape == "twin" or d.shape == "tri" then
			table.insert(end_on, { { -d.beam * 0.42, deck }, { d.beam * 0.42, deck } })
		end
	end
	for _, box in boxes do
		if box.name == "top" then
			local a, b, y1, y2 = box.z - box.d / 2, box.z + box.d / 2, deck, box.y + box.h / 2
			table.insert(side, { { a, y1 }, { a + box.d * 0.1, y2 }, { b, y2 }, { b, y1 } })
			table.insert(end_on, { { -box.w / 2, y1 }, { -box.w * 0.46, y2 }, { box.w * 0.46, y2 }, { box.w / 2, y1 } })
		end
	end
	if d.keel > 0.02 and d.shape ~= "raft" then
		local low = -d.depth / 2
		local fin = d.keel > d.depth * 0.35 and d.length < 20
		local a = if fin then -d.length * 0.105 else -d.length * 0.23
		local b = if fin then d.length * 0.065 else d.length * 0.39
		table.insert(side, { { a, low }, { a + d.keel * 0.12, low - d.keel }, { b, low - d.keel }, { b, low } })
		table.insert(end_on, { { 0, low }, { 0, low - d.keel } })
	end
	for _, mast in Shapes.masts(d) do
		table.insert(side, { { mast.z, deck }, { mast.z, deck + mast.high } })
		table.insert(end_on, { { 0, deck }, { 0, deck + mast.high } })
	end
	for _, piece in Shapes.rig(d) do
		if piece.sail then
			local ring = {}
			local lean = math.rad(piece.lean)
			for _, uv in { { 0, 0 }, { 0, 1 }, { 1, 1 }, { 1, 0 }, { 0, 0 } } do
				local along_it, up = cloth_at(piece.edge, piece.cut, uv[1], uv[2])
				local across = if piece.turn == "yard" then along_it * 0.35 else along_it
				table.insert(ring, { piece.at[3] + across * math.cos(lean) + up * math.sin(lean), piece.at[2] + up * math.cos(lean) - across * math.sin(lean) })
			end
			table.insert(sails, ring)
		end
	end
	return { side = side, end_on = end_on, sails = sails }
end

-- Where her port side is at a place along her and a height, as x and y, the
-- height kept off the bottom edge where she has no side.
function Shapes.port(d: any, boxes: { any }, z: number, y: number): (number, number)
	if d.shape == "raft" then
		return -d.beam / 2, y
	end
	local t = clamp(z / d.length + 0.5, 0, 1)
	local side, at = 0, y
	for _, one in floats_of(d, hull_of(d), boxes) do
		local low = keel_at(one.hull, t)
		local high = math.max(y - one.y, low + (rail_at(one.hull, t) - low) * 0.12)
		local x = one.x - reach(one.hull, t, high)
		if one.main and x < side then
			side, at = x, one.y + high
		end
	end
	return side, at
end

-- The room inside her hull from `from` to `to` along it, filled with water
-- to a height of `level`: blocks that keep within her sides, cut fine enough
-- to follow her bow and her stern.
function Shapes.flooded(d: any, boxes: { any }, from: number, to: number, level: number): { { x: number, y: number, z: number, w: number, h: number, d: number } }
	local out = {}
	local cuts = math.max(math.ceil((to - from) / (d.length / 12)), 1)
	local each = (to - from) / cuts
	for _, one in floats_of(d, hull_of(d), boxes) do
		for i = 1, if one.main then cuts else 0 do
			local z = from + each * (i - 0.5)
			local t = clamp(z / d.length + 0.5, 0, 1)
			local low = keel_at(one.hull, t)
			local high = level - low
			if high > 0.02 then
				local wide = if d.shape == "raft" then d.beam / 2 else reach(one.hull, t, low + high * 0.55)
				table.insert(out, { x = one.x, y = one.y + low + high * 0.53, z = z, w = wide * 1.8, h = high * 0.94, d = each })
			end
		end
	end
	return out
end

return Shapes
