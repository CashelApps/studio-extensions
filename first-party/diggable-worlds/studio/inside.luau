-- Draws a cut through the open game's own land: every layer, ore and cave
-- where a player who digs there will find it.
local Core = require("game/core")
local Grounds = require("./grounds")
local Strata = require("./strata")

local Inside = {}

-- The drawing's width, and the least and most it is high.
local WIDE, LOW, HIGH = 720, 300, 620
-- How many places are read along the cut and down it.
Inside.ACROSS, Inside.DOWN = 96, 72
-- A drawing holds 1,000 points and 200 steps. These leave room for the
-- surface, the ruler and the names.
local MOST_POINTS, MOST_SHAPES = 780, 120

local function round(n)
	return math.floor(n * 10 + 0.5) / 10
end

-- The outline of the cells around `start` marked `mark` in `marks`, walked
-- with them on the right, as corners of the grid.
local function outline(marks, across, down, mark, column, row)
	local function inside(c, r)
		return c >= 1 and c <= across and r >= 1 and r <= down and marks[(r - 1) * across + c] == mark
	end
	local points = {}
	local x, y, dx, dy = column - 1, row - 1, 1, 0
	local first_x, first_y = x, y
	for _ = 1, 4 * across * down do
		-- The cells ahead on the left and on the right of the way it goes.
		local ahead_left, ahead_right
		if dx == 1 then
			ahead_left, ahead_right = inside(x + 1, y), inside(x + 1, y + 1)
		elseif dx == -1 then
			ahead_left, ahead_right = inside(x, y + 1), inside(x, y)
		elseif dy == 1 then
			ahead_left, ahead_right = inside(x + 1, y + 1), inside(x, y + 1)
		else
			ahead_left, ahead_right = inside(x, y), inside(x + 1, y)
		end
		if #points == 0 then
			table.insert(points, { x, y })
		elseif not ahead_right then
			table.insert(points, { x, y })
			dx, dy = -dy, dx
		elseif ahead_left then
			table.insert(points, { x, y })
			dx, dy = dy, -dx
		end
		x += dx
		y += dy
		if x == first_x and y == first_y then
			break
		end
	end
	return points
end

-- `points`, a closed line, with the ones that lie within `slack` of the
-- line through the rest left out.
local function simple(points, slack)
	local count = #points
	if count <= 4 then
		return points
	end
	local keep, far, at = { [1] = true }, 0, 1
	for i, p in points do
		local d = (p[1] - points[1][1]) ^ 2 + (p[2] - points[1][2]) ^ 2
		if d > far then
			far, at = d, i
		end
	end
	keep[at] = true
	local todo = { { 1, at }, { at, count + 1 } }
	while #todo > 0 do
		local span = table.remove(todo) :: any
		local a, b = points[span[1]], points[(span[2] - 1) % count + 1]
		local lx, ly = b[1] - a[1], b[2] - a[2]
		local long = math.sqrt(lx * lx + ly * ly)
		local worst, where = slack, nil
		for i = span[1] + 1, span[2] - 1 do
			local p = points[i]
			local off = if long > 0
				then math.abs((p[1] - a[1]) * ly - (p[2] - a[2]) * lx) / long
				else math.sqrt((p[1] - a[1]) ^ 2 + (p[2] - a[2]) ^ 2)
			if off > worst then
				worst, where = off, i
			end
		end
		if where then
			keep[where] = true
			table.insert(todo, { span[1], where })
			table.insert(todo, { where, span[2] })
		end
	end
	local out = {}
	for i, p in points do
		if keep[i] then
			table.insert(out, p)
		end
	end
	return out
end

--- Draws `section`, a cut as `look_at_terrain` answers it, in the game's
--- `colours` with each ground called what `label` answers. Answers the
--- drawing and the colours it uses as `{name, hex}`.
function Inside.draw(section, colours, label)
	local columns, across = section.columns, #section.columns
	local top, bottom = section.top, section.bottom
	local tall = math.max(top - bottom, 0.1)
	local left = 58
	local w = WIDE
	local h = math.clamp(math.floor((w - left) * tall / math.max(section.length, 0.1) + 0.5), LOW, HIGH)
	local down = Inside.DOWN
	local function x_of(column)
		return left + (w - left) * column / across
	end
	local function y_of(height)
		return h * (top - height) / tall
	end

	-- What each place of the cut is: 0 for the open air above ground, -1
	-- for a cave, else the ground's number.
	local cells = table.create(across * down, 0)
	local amounts = {}
	for c, runs in columns do
		local surface, run = section.surface[c], 1
		for r = 1, down do
			local height = top - (r - 0.5) * tall / down
			while runs[run + 1] and height < runs[run][2] do
				run += 1
			end
			local kind = if runs[run] then runs[run][1] else 0
			if kind == 0 and height < surface then
				kind = -1
			end
			cells[(r - 1) * across + c] = kind
			if kind > 0 then
				amounts[kind] = (amounts[kind] or 0) + 1
			end
		end
	end

	-- Every piece of one ground, found by spreading out from each place not
	-- yet in one.
	local marks, pieces = table.create(across * down, 0), {}
	for start = 1, across * down do
		if marks[start] ~= 0 or cells[start] == 0 then
			continue
		end
		local kind, mark = cells[start], #pieces + 1
		local todo, size = { start }, 0
		marks[start] = mark
		while #todo > 0 do
			local cell = table.remove(todo) :: number
			size += 1
			local c = (cell - 1) % across
			for _, near in {
				if c > 0 then cell - 1 else 0,
				if c < across - 1 then cell + 1 else 0,
				cell - across,
				cell + across,
			} do
				if near >= 1 and near <= across * down and marks[near] == 0 and cells[near] == kind then
					marks[near] = mark
					table.insert(todo, near)
				end
			end
		end
		pieces[mark] = { kind = kind, mark = mark, size = size, c = (start - 1) % across + 1, r = (start - 1) // across + 1 }
	end
	table.sort(pieces, function(a, b)
		if a.size ~= b.size then
			return a.size > b.size
		end
		return a.mark < b.mark
	end)
	while #pieces > MOST_SHAPES do
		table.remove(pieces)
	end
	for _, piece in pieces do
		piece.line = outline(marks, across, down, piece.mark, piece.c, piece.r)
	end
	-- As fine as the points allow.
	local slack, lines = 0.55, {}
	for _ = 1, 12 do
		local points = 0
		for i, piece in pieces do
			lines[i] = simple(piece.line, slack)
			points += #lines[i]
		end
		if points * 1.05 <= MOST_POINTS then
			break
		end
		slack *= 1.35
	end

	local used, swatches = {}, {}
	local function paint(name, hex)
		if not used[hex] then
			used[hex] = true
			table.insert(swatches, { name = name, hex = hex })
		end
		return hex
	end
	local function ground(kind)
		local name = Grounds.named(section.materials[kind + 1]) or "Rock"
		return paint(label(name), colours[name])
	end
	local steps = {}
	local function add(step)
		table.insert(steps, step)
	end
	add({ step = "rect", x = 0, y = 0, w = w, h = h, r = 0, fill = "blue-soft" })

	-- The ground whole, so nothing shows between one piece and the next.
	local base, most = 0, 0
	for kind, amount in amounts do
		if amount > most or amount == most and kind < base then
			base, most = kind, amount
		end
	end
	local surface = {}
	for c = 1, across do
		table.insert(surface, { x_of(c - 0.5), y_of(section.surface[c]) })
	end
	surface[1][1], surface[across][1] = left, w
	table.insert(surface, { w, h })
	table.insert(surface, { left, h })
	surface = simple(surface, 0.8)
	while #surface > 60 do
		table.remove(surface, #surface // 2)
	end
	for _, p in surface do
		p[1], p[2] = round(p[1]), round(p[2])
	end
	if base > 0 then
		add({ step = "polyline", points = surface, closed = true, fill = ground(base) })
	end

	local cell_wide, cell_tall = (w - left) / across, h / down
	for i, piece in pieces do
		if piece.kind == base and piece.size > across * down / 5 then
			continue
		end
		local points = {}
		for _, p in lines[i] do
			table.insert(points, { round(left + p[1] * cell_wide), round(p[2] * cell_tall) })
		end
		if #points >= 3 then
			local colour = if piece.kind < 0 then paint("Open cave", Grounds.CAVE) else ground(piece.kind)
			local ore = piece.kind > 0 and piece.size < across * down / 12
			add({
				step = "polyline",
				points = points,
				closed = true,
				fill = colour,
				stroke = colour,
				width = if ore then 1.2 else 2.4,
			})
		end
	end

	-- The sky again, over what the pieces' edges put above the surface.
	local sky = {}
	for _, p in surface do
		if p[2] < h or p[1] > left and p[1] < w then
			table.insert(sky, { p[1], p[2] })
		end
	end
	table.insert(sky, { w, 0 })
	table.insert(sky, { left, 0 })
	if #sky >= 4 then
		add({ step = "polyline", points = sky, closed = true, fill = "blue-soft" })
	end

	-- The ruler, from the highest ground on the cut.
	local highest = -math.huge
	for _, height in section.surface do
		highest = math.max(highest, height)
	end
	add({ step = "rect", x = 0, y = 0, w = left, h = h, r = 0, fill = "surface" })
	add({ step = "line", x1 = left, y1 = 0, x2 = left, y2 = h, stroke = "border" })
	local apart = tall / 7
	local step = 1
	for _, each in { 1, 2, 5, 10, 20, 25, 50, 100, 200 } do
		step = each
		if each >= apart then
			break
		end
	end
	for n = 0, 12 do
		local y = y_of(highest - n * step)
		if y > 8 and y < h - 6 then
			add({ step = "line", x1 = left - 7, y1 = round(y), x2 = left, y2 = round(y), stroke = "muted" })
			add({ step = "text", x = left - 11, y = round(y + 4), text = `{Core.short(n * step)} m`, size = "label", align = "end", fill = "muted" })
		end
	end
	-- How far it is along the cut, on a bar at the bottom.
	local bar = 1
	for _, each in { 2, 5, 10, 20, 50, 100, 200, 500 } do
		if each <= section.length / 3 then
			bar = each
		end
	end
	local long = (w - left) * bar / math.max(section.length, 0.1)
	add({ step = "rect", x = left + 10, y = h - 34, w = round(long + 16), h = 26, r = 5, fill = "surface", opacity = 0.85 })
	add({ step = "line", x1 = left + 18, y1 = h - 14, x2 = round(left + 18 + long), y2 = h - 14, stroke = "text", width = 2 })
	add({ step = "text", x = left + 18, y = h - 19, text = `{Core.short(bar)} m`, size = "label", align = "start", fill = "text" })

	-- Each layer's name at the right, where it is thick enough to hold it.
	local last_y = -100
	local runs, from, named = columns[across], top, {}
	local beside = {}
	for _, run in runs do
		local y0, y1 = y_of(from), y_of(run[2])
		local kind = run[1]
		from = run[2]
		local y = (y0 + y1) / 2 + 5
		if kind > 0 and y1 - y0 >= 18 and y - last_y >= 18 and not named[kind] then
			named[kind], last_y = true, y
			local colour = ground(kind)
			beside[colour] = true
			add({
				step = "text",
				x = w - 14,
				y = round(math.min(y, h - 10)),
				text = string.sub(label(section.materials[kind + 1]), 1, 40),
				size = "body",
				align = "end",
				fill = if Grounds.bright(colour) > 0.64 then paint("Open cave", Grounds.CAVE) else paint("Light", "#ffffff"),
			})
		end
	end
	-- Everything else in it, ore most of all, has its name underneath.
	local rest = {}
	for _, swatch in swatches do
		if not beside[swatch.hex] and swatch.hex ~= "#ffffff" then
			table.insert(rest, swatch)
		end
	end
	h = Strata.key(add, rest, w, h)
	return { w = w, h = h, steps = steps }, swatches
end

return Inside
