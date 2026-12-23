-- Draws a cut-away of a world's ground: its layers in the colours the game
-- draws them, its ore, its tunnels and a ruler that says how deep. The
-- answer is a drawing a panel or a board shows.
local Core = require("game/core")
local Grounds = require("./grounds")

local Strata = {}

-- A drawing holds at most this many points, with room kept for the last
-- few pieces.
local MOST_POINTS = 960
-- The sun over the hills, and a digger's lamp under them.
local LIGHT = "#f2b632"

local function round(n)
	return math.floor(n * 10 + 0.5) / 10
end

-- A number from 0 to 1, always the same for the same `seed` and place.
local function chance(seed, a, b)
	local h = (seed * 374761 + a * 668265 + b * 982451 + 12345) % 2147483647
	h = (h * 48271) % 2147483647
	h = (h * 48271) % 2147483647
	return h / 2147483647
end

-- How far down a picture of these layers and ore goes, in metres.
function Strata.deepest(bands, veins)
	local deep = 8
	local last = bands[#bands]
	if last then
		deep = math.max(deep, last.from * 1.45 + 2)
	end
	for _, vein in veins do
		deep = math.max(deep, vein.from * 1.5 + 2, math.min(vein.to or 0, vein.from * 2 + 10))
	end
	return math.min(deep, 400)
end

-- A smooth line through `points`, added to the path `d` it carries on.
local function smooth(d, points)
	for i = 2, #points - 1 do
		local at, after = points[i], points[i + 1]
		if i == #points - 1 then
			table.insert(d, { "Q", round(at[1]), round(at[2]), round(after[1]), round(after[2]) })
		else
			table.insert(d, {
				"Q",
				round(at[1]),
				round(at[2]),
				round((at[1] + after[1]) / 2),
				round((at[2] + after[2]) / 2),
			})
		end
	end
end

--- Adds a key under a picture `w` wide and `h` high, for what is drawn in it
--- with no name beside it: each of `list`, {name, hex}, is a square of its
--- colour and its name. Answers how high the picture is with it.
function Strata.key(add, list, w: number, h: number): number
	if #list == 0 then
		return h
	end
	local placed, x, y = {}, 14, h + 9
	for _, entry in list do
		local wide = 40 + (utf8.len(entry.name) or #entry.name) * 7.4
		if x + wide > w and x > 14 then
			x, y = 14, y + 24
		end
		table.insert(placed, { x, y, entry })
		x += wide
	end
	local high = y + 25
	add({ step = "rect", x = 0, y = h, w = w, h = high - h, r = 0, fill = "surface" })
	add({ step = "line", x1 = 0, y1 = h, x2 = w, y2 = h, stroke = "border" })
	for _, at in placed do
		add({ step = "rect", x = round(at[1]), y = at[2], w = 15, h = 15, r = 3, fill = at[3].hex, stroke = "border", width = 1 })
		add({ step = "text", x = round(at[1] + 22), y = at[2] + 12, text = string.sub(at[3].name, 1, 60), size = "body", align = "start", fill = "text" })
	end
	return high
end

-- Draws `world`: `{bands, veins, colours, label (ground -> what players
-- see it called), caves}`. `how` is `{w, h, words, seed, deep, person}`,
-- where `words` adds the ruler and the names of the layers. Answers the
-- drawing, and the colours it uses as `{name, hex}`.
function Strata.draw(world, how)
	local w, h, seed = how.w, how.h, how.seed or 7
	local bands, veins, colours = {}, world.veins, world.colours
	-- Two layers of the same ground, one on the other, are drawn as one.
	for _, band in world.bands do
		local above = bands[#bands]
		if above and above.ground == band.ground then
			bands[#bands] = { ground = above.ground, from = above.from, to = band.to }
		else
			table.insert(bands, band)
		end
	end
	local deep = how.deep or Strata.deepest(bands, veins)
	local top = math.floor(h * (if how.words then 0.17 else 0.26))
	local left = if how.words then 52 else 0
	local steps, points = {}, 0
	local used, swatches = {}, {}

	local function say(ground)
		return if world.label then world.label(ground) else Core.said(ground)
	end
	local function colour(ground)
		local name = Grounds.named(ground) or "Rock"
		local hex = colours[name]
		if not used[hex] then
			used[hex] = true
			table.insert(swatches, { name = say(name), hex = hex })
		end
		return hex
	end
	local function dark()
		if not used[Grounds.CAVE] then
			used[Grounds.CAVE] = true
			table.insert(swatches, { name = "Open tunnel", hex = Grounds.CAVE })
		end
		return Grounds.CAVE
	end
	local function white()
		if not used["#ffffff"] then
			used["#ffffff"] = true
			table.insert(swatches, { name = "Shine", hex = "#ffffff" })
		end
		return "#ffffff"
	end
	local function add(step, count)
		points += count or 0
		table.insert(steps, step)
	end

	-- Shallow ground gets more of the picture than deep ground, so thin
	-- layers near the top can be seen beside a bottom far below.
	local function down(depth)
		return top + (h - top) * (math.clamp(depth / deep, 0, 1) ^ 0.62)
	end
	local function up(y)
		return deep * math.clamp((y - top) / (h - top), 0, 1) ^ (1 / 0.62)
	end
	local hills = h * (if how.words then 0.035 else 0.06)
	local function hill(x)
		local t = x / w
		return hills * (math.sin(t * 5.1 + seed) + 0.55 * math.sin(t * 11.3 + seed * 1.7))
	end
	-- Where the line at `depth` runs, following the hills less and less.
	local function line_y(depth, x, salt)
		local t = x / w
		local gone = math.clamp(depth / deep, 0, 1) ^ 0.62
		local wave = if depth <= 0 then 0 else math.sin(t * 7 + salt * 2.3) * 2.2 + math.sin(t * 15 + salt * 4.1) * 1.3
		return down(depth) + hill(x) * (1 - 0.85 * gone) + wave * h / 420
	end

	-- The sky, with a low sun behind the hills.
	add({ step = "rect", x = 0, y = 0, w = w, h = h, r = 0, fill = "blue-soft" })
	add({ step = "circle", x = round(w * 0.8), y = round(top * 0.52), r = round(top * 0.26), fill = LIGHT, opacity = 0.55 })

	-- Each layer covers everything below its top, so the next lies over it.
	local across = if how.words then 9 else 7
	for i, band in bands do
		if band.from >= deep then
			break
		end
		if band.to == nil or band.to > band.from then
			local at = {}
			for n = 0, across do
				local x = w * n / across
				table.insert(at, { x, line_y(band.from, x, i) })
			end
			local d = { { "M", 0, h }, { "L", 0, round(at[1][2]) } }
			smooth(d, at)
			table.insert(d, { "L", w, h })
			table.insert(d, { "Z" })
			add({ step = "path", d = d, fill = colour(band.ground) }, 2 * across + 2)
		end
	end
	-- The deeper it is, the darker.
	for n = 1, 12 do
		local y = round(top + (h - top) * (0.28 + 0.06 * n))
		add({ step = "rect", x = 0, y = y, w = w, h = h - y, r = 0, fill = dark(), opacity = 0.03 })
	end

	-- Turf on the first layer, when it grows.
	local first = bands[1] and Grounds.named(bands[1].ground)
	if first == "Grass" or first == "LeafyGrass" then
		local d = {}
		local tufts = if how.words then 22 else 12
		for n = 1, tufts do
			local x = w * (n - 0.5 + (chance(seed, n, 3) - 0.5) * 0.8) / tufts
			local y = line_y(0, x, 1) + 1.5
			local tall = 4 + 4 * chance(seed, n, 5)
			table.insert(d, { "M", round(x), round(y) })
			table.insert(d, { "L", round(x - 2.5), round(y - tall) })
			table.insert(d, { "M", round(x), round(y) })
			table.insert(d, { "L", round(x + 2), round(y - tall * 1.15) })
		end
		add({ step = "path", d = d, stroke = colour(first), width = 1.8 }, 4 * tufts)
	end

	-- Where a tunnel runs: a shaft from the top, then a gallery off it.
	local shaft = { x = left + (w - left) * 0.28, wide = math.max(17, w * 0.036) }
	shaft.bottom = down(0) + (h - top) * 0.56
	shaft.ends = shaft.x + (w - left) * 0.3
	-- Whether something `long` and `tall` around `x`, `y` would lie over the
	-- tunnel, a layer's name or ore that is drawn already.
	local taken = {}
	local function open(x, y, long, tall)
		if how.person ~= false then
			local half = shaft.wide / 2 + 3
			if math.abs(x - shaft.x) < half + long and y < shaft.bottom + half + tall then
				return true
			end
			if x > shaft.x and x < shaft.ends + long + half and math.abs(y - shaft.bottom) < half + tall then
				return true
			end
		end
		for _, other in taken do
			if math.abs(x - other[1]) < long + other[3] and math.abs(y - other[2]) < tall + other[4] then
				return true
			end
		end
		return false
	end

	-- Where each layer's name goes: at the right, where it is thick enough.
	local names = {}
	if how.words then
		local last_y = -100
		for i, band in bands do
			local from, to = band.from, math.min(band.to or deep, deep)
			if to > from then
				local x = w - 14
				local y = (line_y(from, x, i) + line_y(to, x, i + 1)) / 2 + 5
				if band.to == nil then
					y = math.min(h - 14, line_y(from, x, i) + 28)
				end
				if y - last_y >= 17 and y < h - 4 then
					last_y = y
					local name = say(band.ground)
					table.insert(names, { x = x, y = y, text = name, ground = band.ground })
					table.insert(taken, { x - #name * 4, y - 5, #name * 4 + 4, 10 })
				end
			end
		end
	end

	-- The ore. A seam lies along its layer, a thread leans down through it,
	-- and a pocket is a lump of its own.
	local room = math.max(0, MOST_POINTS - points - 100)
	local each = if #veins > 0 then math.min(150, math.floor(room / #veins)) else 0
	local size = math.max(h / 420, 0.5)
	for i, vein in veins do
		local hex = colour(vein.ground)
		local d, glints, left_over = {}, {}, each
		local ink = Grounds.bright(hex) < 0.3
		-- More ore for a bigger share, but always enough to be seen.
		local most = math.max(vein.share[1], vein.share[2])
		local wanted = math.clamp(math.floor((3 + 120 * most) * (if how.words then 1.25 else 0.7) + 0.5), 3, 16)
		local ends = math.min(vein.to or deep, deep)
		local y0, y1 = down(math.min(vein.from, deep)) + 5 * size, down(ends) - 3 * size
		local placed, tries = 0, 0
		while placed < wanted and tries < wanted * 14 and y1 > y0 do
			tries += 1
			local x = left + (w - left) * (0.03 + 0.94 * ((tries * 0.618034 + chance(seed, i, 1)) % 1))
			local y = y0 + (y1 - y0) * chance(seed, i * 31 + tries, 2)
			local r = math.clamp(3.2 + vein.size * 1.5, 4, 10) * size * (0.8 + 0.45 * chance(seed, tries, i + 9))
			local reach = if vein.shape == "seams" then { 6.5 * r, 0.8 * r } elseif vein.shape == "threads" then { 1.7 * r, 3 * r } else { r, r }
			local shares = Core.shares_at({ vein }, bands, up(y - hill(x) * 0.5))
			if shares[1] <= 0 or open(x, y, reach[1], reach[2]) then
				continue
			end
			table.insert(taken, { x, y, reach[1] + 2, reach[2] + 2 })
			local points_in
			if vein.shape == "seams" then
				local long = r * (5 + 3 * chance(seed, tries, i + 4))
				local thick = r * 0.62
				local lean = (hill(x + 8) - hill(x - 8)) / 16 * 0.5
				points_in = {}
				for _, corner in { { -1, 0 }, { -0.5, -1 }, { 0.15, -0.85 }, { 0.6, -1 }, { 1, 0.1 }, { 0.45, 0.9 }, { -0.2, 0.75 }, { -0.7, 0.9 } } do
					table.insert(points_in, { x + corner[1] * long, y + corner[2] * thick + corner[1] * long * lean })
				end
			elseif vein.shape == "threads" then
				local way = if chance(seed, tries, i + 6) < 0.5 then 1 else -1
				local tall = r * 3.1
				local thin = math.max(1.6, r * 0.36)
				points_in = {}
				local spine = { { 0.9, -1 }, { 0.2, -0.45 }, { 0.35, 0.1 }, { -0.35, 0.5 }, { -0.6, 1 } }
				for _, p in spine do
					table.insert(points_in, { x + p[1] * r * 1.5 * way, y + p[2] * tall })
				end
				for n = #spine - 1, 2, -1 do
					table.insert(points_in, { x + spine[n][1] * r * 1.5 * way + thin * 1.7, y + spine[n][2] * tall + thin * 0.6 })
				end
			else
				points_in = {}
				local turn = chance(seed, tries, i + 2) * 6.28
				for n = 1, 6 do
					local far = r * (0.78 + 0.4 * chance(seed, tries * 7 + n, i))
					local a = turn + n * math.pi / 3
					table.insert(points_in, { x + math.cos(a) * far, y + math.sin(a) * far * 0.86 })
				end
			end
			if #points_in + 3 > left_over then
				break
			end
			left_over -= #points_in + 3
			points += #points_in + 3
			for n, p in points_in do
				table.insert(d, { if n == 1 then "M" else "L", round(math.clamp(p[1], left, w)), round(math.min(p[2], h)) })
			end
			table.insert(d, { "Z" })
			-- A bright facet at the top left, so ore reads as something to
			-- want.
			local long = if vein.shape == "seams" then r * 2 else r * 0.42
			table.insert(glints, { "M", round(x - long), round(y - r * 0.12) })
			table.insert(glints, { "L", round(x - long * 0.1), round(y - r * 0.5) })
			table.insert(glints, { "L", round(x + long * 0.25), round(y - r * 0.18) })
			table.insert(glints, { "Z" })
			placed += 1
		end
		if #d > 0 then
			add({ step = "path", d = d, fill = hex, stroke = if ink then "grey" else dark(), width = round(math.max(0.8, 1.1 * size)) })
			if vein.shape ~= "threads" then
				add({ step = "path", d = glints, fill = white(), opacity = if ink then 0.3 else 0.5 })
			end
		end
	end

	-- The tunnel, with someone in it by lamp light.
	if how.person ~= false then
		local x, half, y = shaft.x, shaft.wide / 2, shaft.bottom
		local mouth = line_y(0, x, 1) - 1
		add({
			step = "path",
			fill = dark(),
			d = {
				{ "M", round(x - half), round(mouth) },
				{ "L", round(x + half), round(mouth) },
				{ "L", round(x + half), round(y - half) },
				{ "L", round(shaft.ends - half), round(y - half) },
				{ "Q", round(shaft.ends + half * 0.6), round(y - half), round(shaft.ends + half * 0.6), round(y) },
				{ "Q", round(shaft.ends + half * 0.5), round(y + half), round(shaft.ends - half), round(y + half) },
				{ "L", round(x), round(y + half) },
				{ "Q", round(x - half), round(y + half), round(x - half), round(y) },
				{ "Z" },
			},
		}, 14)
		-- A ladder down the shaft.
		local rails = {}
		for _, side in { -0.42, 0.42 } do
			table.insert(rails, { "M", round(x + half * side), round(mouth + 2) })
			table.insert(rails, { "L", round(x + half * side), round(y + half - 1) })
		end
		local rungs = math.clamp(math.floor((y - mouth) / (shaft.wide * 0.45)), 3, 14)
		for n = 1, rungs do
			local rung = round(mouth + (y + half - mouth) * n / (rungs + 1))
			table.insert(rails, { "M", round(x - half * 0.42), rung })
			table.insert(rails, { "L", round(x + half * 0.42), rung })
		end
		add({ step = "path", d = rails, stroke = LIGHT, width = round(math.max(1, shaft.wide * 0.055)), opacity = 0.55 }, #rails)
		local px, tall = shaft.ends - half * 1.6, shaft.wide * 0.78
		local feet = y + half - 1
		add({ step = "circle", x = round(px + tall * 0.3), y = round(y), r = round(half * 1.5), fill = LIGHT, opacity = 0.22 })
		add({ step = "circle", x = round(px + tall * 0.3), y = round(y), r = round(half * 0.8), fill = LIGHT, opacity = 0.3 })
		add({
			step = "rect",
			x = round(px - tall * 0.17),
			y = round(feet - tall * 0.72),
			w = round(tall * 0.34),
			h = round(tall * 0.72),
			r = round(tall * 0.15),
			fill = "accent",
		})
		add({ step = "circle", x = round(px), y = round(feet - tall * 0.84), r = round(tall * 0.17), fill = LIGHT })
	end

	if how.words then
		-- The ruler down the left.
		add({ step = "rect", x = 0, y = 0, w = left, h = h, r = 0, fill = "surface" })
		add({ step = "line", x1 = left, y1 = 0, x2 = left, y2 = h, stroke = "border" })
		local last_y = -100
		for _, depth in { 0, 1, 2, 5, 10, 20, 30, 50, 75, 100, 150, 200, 300, 400 } do
			local y = down(depth)
			if depth < deep * 0.985 and y - last_y >= 24 then
				last_y = y
				add({ step = "line", x1 = left - 7, y1 = round(y), x2 = left, y2 = round(y), stroke = "muted" })
				add({ step = "text", x = left - 11, y = round(y + 4), text = `{Core.short(depth)} m`, size = "label", align = "end", fill = "muted" })
			end
		end
		for _, name in names do
			local pale = Grounds.bright(colour(name.ground)) > 0.64
			add({
				step = "text",
				x = name.x,
				y = round(name.y),
				text = name.text,
				size = "body",
				align = "end",
				fill = if pale then dark() else white(),
			})
		end
		local ores, seen = {}, {}
		for _, vein in veins do
			local hex = colour(vein.ground)
			if not seen[hex] then
				seen[hex] = true
				table.insert(ores, { name = say(vein.ground), hex = hex })
			end
		end
		h = Strata.key(add, ores, w, h)
	end
	if not used[LIGHT] then
		table.insert(swatches, { name = "Sun and lamps", hex = LIGHT })
	end
	return { w = w, h = h, steps = steps }, swatches
end

--- The blocks a world is made of, each as a cube in its own colour with its
--- number and what its ground is called. `blocks` are {number, ground,
--- colour, own}, and only the game's own are drawn.
function Strata.blocks(blocks, label, how)
	local w, h = how.w, how.h
	local steps, shown = {}, {}
	-- The light on a block's top and the shade down its far side.
	local swatches = { { name = "Light", hex = "#ffffff" }, { name = "Shade", hex = "#000000" } }
	table.insert(steps, { step = "rect", x = 0, y = 0, w = w, h = h, r = 14, fill = "surface" })
	for _, block in blocks do
		if block.own and #shown < 16 then
			table.insert(shown, block)
		end
	end
	local across = math.max(1, math.ceil(math.sqrt(#shown)))
	local rows = math.max(1, math.ceil(#shown / across))
	local wide, high = w / across, h / rows
	-- Half a cube's width: its height is twice that, with its name under it.
	local half = math.min(wide * 0.3, (high - 46) / 2.3)
	local function face(points, fill, opacity)
		local d = {}
		for n, point in points do
			table.insert(d, { if n == 1 then "M" else "L", round(point[1]), round(point[2]) })
		end
		table.insert(d, { "Z" })
		table.insert(steps, { step = "path", d = d, fill = fill, opacity = opacity })
	end
	for n, block in shown do
		local x = ((n - 1) % across + 0.5) * wide
		local y = ((n - 1) // across + 0.5) * high - 14
		local flat = half * 0.5
		local top, middle, low = y - half, y - half + flat, y - half + flat * 2
		local left = { { x - half, middle }, { x, low }, { x, low + half }, { x - half, middle + half } }
		local right = { { x + half, middle }, { x, low }, { x, low + half }, { x + half, middle + half } }
		face({ { x, top }, { x + half, middle }, { x, low }, { x - half, middle } }, block.colour)
		face({ { x, top }, { x + half, middle }, { x, low }, { x - half, middle } }, "#ffffff", 0.16)
		face(left, block.colour)
		face(right, block.colour)
		face(right, "#000000", 0.22)
		local name = label(block.ground)
		table.insert(steps, {
			step = "text",
			x = round(x),
			y = round(low + half + 24),
			text = `{block.number}  {name}`,
			size = "body",
			align = "middle",
			fill = "text",
		})
		table.insert(swatches, { name = `{block.number} {name}`, hex = block.colour })
	end
	return { w = w, h = h, steps = steps }, swatches
end

return Strata
