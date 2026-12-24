-- What River Tools' tools share: finding the terrain, reading where it
-- sits, turning a drawn stroke into a river's path, finding a way down
-- when no path is given, finding where the land's own rivers would run,
-- reading where one climbs, and drawing which way one runs. Everything
-- here reads the game; nothing changes it.

local river = {}

-- The most points a river's path holds (the Studio's sculpt_terrain
-- takes up to 64).
river.MOST_POINTS = 64

-- The settings the person keeps on the popup's River panel, with the
-- values a tool uses when neither they nor the caller set one.
river.DEFAULTS = {
	width = 6,
	depth = 1.5,
	banks = 15,
	follow_valleys = true,
	flow_speed = 1.2,
	shore = "Sand",
	shore_width = 4,
	foam = true,
}

-- What each number setting may be, as the tools' input schemas say.
river.RANGES = {
	width = { 1, 60 },
	depth = { 0.3, 12 },
	banks = { 5, 70 },
	flow_speed = { 0, 6 },
	shore_width = { 0, 30 },
}
river.MOUTH_RANGE = { 1, 120 }

-- The shores a river may have painted, by their ground type.
river.SHORES = { Sand = true, Mud = true, Ground = true, Rock = true, Grass = true, Snow = true, none = true }

-- The id the plugin's foam shader has once its parts are in a game: the
-- plugin's id and the part's, each `.` written `-` and each `-` inside a
-- word `_`.
river.FOAM_SHADER = "cashel-river_tools-foam"

-- Whether the game has taken the foam shader from River Tools' parts.
function river.has_foam()
	local files = studio.list_game_files()
	for _, file in ipairs(files.files or {}) do
		if file.path == "shaders/" .. river.FOAM_SHADER .. ".glsl" then
			return true
		end
	end
	return false
end

-- The values the person keeps on the panel `part`.
function river.panel(part)
	local ok, kept = pcall(studio.read_panel, { part = part })
	if ok and type(kept) == "table" then
		return kept.state or kept
	end
	return {}
end

-- Raises plain words unless `value`, the setting `key`, is a number in
-- `range`. The Studio checks only which arguments are given, so each is
-- held to the schema's range here, in words the caller can act on.
function river.in_range(key, value, range)
	if type(value) ~= "number" or value ~= value or value < range[1] or value > range[2] then
		error(string.format("`%s` is a number from %g to %g, not %s.", key, range[1], range[2], tostring(value)), 0)
	end
end

-- The tool's settings: its arguments, then the panel's kept values, then
-- the defaults.
function river.settings(input)
	local given = input.arguments or {}
	local panel = river.panel("river")
	local out = {}
	for key, default in pairs(river.DEFAULTS) do
		local value = given[key]
		if value == nil then
			value = panel[key]
		end
		if value == nil then
			value = default
		end
		out[key] = value
	end
	for key, range in pairs(river.RANGES) do
		river.in_range(key, out[key], range)
	end
	for _, key in ipairs({ "follow_valleys", "foam" }) do
		if type(out[key]) ~= "boolean" then
			error(string.format("`%s` is true or false, not %s.", key, tostring(out[key])))
		end
	end
	if type(out.shore) ~= "string" or not river.SHORES[out.shore] then
		error("`shore` is one of Sand, Mud, Ground, Rock, Grass, Snow or none, not " .. tostring(out.shore) .. ".")
	end
	out.mouth_width = given.mouth_width
	if out.mouth_width == nil then
		out.mouth_width = panel.mouth_width
	end
	if out.mouth_width == nil then
		out.mouth_width = math.min(120, out.width * 2)
	end
	river.in_range("mouth_width", out.mouth_width, river.MOUTH_RANGE)
	return out
end

-- Whether `n` is a number a place can have.
local function coordinate(n)
	return type(n) == "number" and n == n and math.abs(n) <= 3.4e38
end

-- Check caller input, drawn lines and saved paths before any sampling or
-- editing. A click in one place cannot define a direction for the current.
-- `flat` words it for a 2D game, whose points are x and y.
function river.check_path(path, flat)
	local point_words = if flat then "[x, y]" else "[x, z]"
	if type(path) ~= "table" or #path < 2 or #path > river.MOST_POINTS then
		error("Give the river 2 to 64 " .. point_words .. " points from its spring to its mouth.", 0)
	end
	local moved = false
	for i = 1, #path do
		local point = path[i]
		if type(point) ~= "table" or #point ~= 2 or not coordinate(point[1]) or not coordinate(point[2]) then
			error("River point " .. i .. " needs two finite coordinates, " .. point_words .. " in " .. (if flat then "the game's tiles" else "metres") .. ".", 0)
		end
		moved = moved or point[1] ~= path[1][1] or point[2] ~= path[1][2]
	end
	if not moved then
		error("The river's points are all in one place. Draw a line from its spring to its mouth.", 0)
	end
end

-- Both the terrain and the line come from the same stroke. Ignore clicks
-- and strokes from a different brush when the stage shares a pointer.
function river.last_stroke(pointer)
	if pointer == nil then
		return nil
	end
	if type(pointer) ~= "table" or (pointer.strokes ~= nil and type(pointer.strokes) ~= "table") then
		error("Draw the river again or give its path as points.", 0)
	end
	local strokes = pointer.strokes or {}
	for i = #strokes, 1, -1 do
		local stroke = strokes[i]
		if type(stroke) ~= "table" then
			error("The drawn line couldn't be read. Draw the river again.", 0)
		end
		local tool = stroke.tool or stroke.brush
		-- `river` is the stage's brush; the game window names a stroke
		-- after the tool that drew it.
		if not tool or tool == "river" or tool == "carve_river" then
			if type(stroke.points) == "table" and #stroke.points >= 2 then
				return stroke
			elseif type(stroke["local"]) == "table" and #stroke["local"] >= 2 then
				error("Draw the river over the ground in the live view or give its path as points.", 0)
			end
		end
	end
	return nil
end

-- The game's 3D planes, in world metres and degrees, with any parent
-- transforms already applied. A terrain lies flat, so only its yaw
-- is needed for points drawn on it.
function river.terrains()
	local out = {}
	local cursor
	repeat
		local page = studio.query_objects({
			settings = { 'shape = "plane"' },
			limit = 50,
			cursor = cursor,
		})
		for _, object in ipairs(page.objects) do
			table.insert(out, {
				id = object.id,
				x = object.position[1],
				y = object.position[2],
				z = object.position[3],
				turn = object.rotation[2],
				-- How tall the plane is, which stretches its ground's
				-- heights; check_terrain gives them already stretched.
				tall = object.scale[2],
				half_x = math.abs(object.scale[1]) / 2,
				half_z = math.abs(object.scale[3]) / 2,
			})
		end
		if page.next and page.next == cursor then
			error("The list of terrains stopped advancing. Try again after the game finishes loading.", 0)
		end
		cursor = page.next
	until not cursor
	return out
end

-- The terrain a tool works on: the one it is given, the object handed to
-- it or drawn on when that is a terrain, or the game's only terrain.
-- Raises plain words when there is none or more than one to choose from.
function river.terrain(input)
	local all = river.terrains()
	local by_id = {}
	local ids = {}
	for _, terrain in ipairs(all) do
		by_id[terrain.id] = terrain
		table.insert(ids, terrain.id)
	end
	local args = input.arguments or {}
	local given = args.terrain
	local stroke = args.path == nil and river.last_stroke(args.pointer)
	if stroke and stroke.object and (not by_id[stroke.object] or (given and given ~= stroke.object)) then
		error("The last line is on a different object. Choose the terrain and draw the river on it again.", 0)
	end
	if given ~= nil then
		if type(given) ~= "string" then
			error("Give the terrain's object id as text.", 0)
		end
		if by_id[given] then
			return by_id[given]
		end
		error("`" .. given .. "` isn't a terrain: give a 3D plane object's id, or leave `terrain` out to use the game's only terrain.")
	end
	if stroke and stroke.object then
		return by_id[stroke.object]
	end
	local handed = input.handed or {}
	if handed.object and by_id[handed.object] then
		return by_id[handed.object]
	end
	if #all == 1 then
		return all[1]
	end
	if #all == 0 then
		error("This game has no terrain to carve a river into: add one first (a 3D plane object), then draw the river over it.")
	end
	error("This game has " .. #all .. " terrains (" .. table.concat(ids, ", ") .. "): choose the one the river runs over, or give its id as `terrain`.")
end

local function far(a, b, gap)
	local dx, dz = a[1] - b[1], a[2] - b[2]
	return dx * dx + dz * dz >= gap * gap
end

-- Where a point in the world (x, z) lies on `terrain`, in metres from its
-- middle along its own sides: the offset from its middle turned back by
-- its turn, as the engine reads ground under a world point.
function river.on_terrain(terrain, x, z)
	local dx, dz = x - terrain.x, z - terrain.z
	if terrain.turn == 0 then
		return { dx, dz }
	end
	local a = math.rad(terrain.turn)
	local c, s = math.cos(a), math.sin(a)
	return { c * dx - s * dz, s * dx + c * dz }
end

-- Where a point on `terrain`, `height` metres up its ground, lies in the
-- world: `on_terrain` the other way round.
function river.in_world(terrain, point, height)
	local x, z = point[1], point[2]
	if terrain.turn ~= 0 then
		local a = math.rad(terrain.turn)
		local c, s = math.cos(a), math.sin(a)
		x, z = c * x + s * z, c * z - s * x
	end
	return { terrain.x + x, terrain.y + height, terrain.z + z }
end

-- A drawn line's `drawn` points kept `gap` apart, its last one always, and
-- at most 64, evenly spread, when there are more.
function river.thinned(drawn, gap)
	local points = {}
	for _, point in ipairs(drawn) do
		if #points == 0 or far(points[#points], point, gap) then
			table.insert(points, point)
		end
	end
	local final = drawn[#drawn]
	if #points < 2 or far(points[#points], final, 0.01) then
		table.insert(points, final)
	end
	if #points <= river.MOST_POINTS then
		return points
	end
	local spread = {}
	for i = 1, river.MOST_POINTS do
		local at = 1 + math.floor((i - 1) * (#points - 1) / (river.MOST_POINTS - 1) + 0.5)
		table.insert(spread, points[at])
	end
	return spread
end

-- The path the person drew on the preview: the last stroke of its river
-- brush, in metres from the terrain's middle, its points kept `gap`
-- metres apart and at most 64. Nil when nothing was drawn; a stroke with
-- only the model's own points, which the quick model view gives, raises
-- plain words, since a terrain is drawn on in the live view.
function river.drawn(pointer, terrain, gap)
	local stroke = river.last_stroke(pointer)
	if not stroke then
		return nil
	end
	local points = {}
	for _, at in ipairs(stroke.points) do
		if type(at) ~= "table" or not coordinate(at[1]) or not coordinate(at[3]) then
			error("The line needs points on the ground. Draw the river again in the live view.", 0)
		end
		table.insert(points, river.on_terrain(terrain, at[1], at[3]))
	end
	return river.thinned(points, gap)
end

-- The most drawings one preview answers (the Studio shows at most 256).
river.MOST_PREVIEW_LINES = 64

-- What the River brush shows while the person drags: the river's middle
-- in blue, its banks in sand, widening from its width at the spring to
-- its width at the mouth, an arrow the way it runs and its widths. The
-- points are the stroke so far, in the world, so it needs no terrain.
function river.preview_drawings(pointer, set)
	local stroke = nil
	for _, one in ipairs(pointer.strokes or {}) do
		if one.points and #one.points >= 2 then
			stroke = one
		end
	end
	if not stroke then
		return {}
	end
	local points = {}
	local count = #stroke.points
	local keep = math.min(count, river.MOST_PREVIEW_LINES + 1)
	for i = 1, keep do
		local at = 1 + math.floor((i - 1) * (count - 1) / math.max(1, keep - 1) + 0.5)
		table.insert(points, stroke.points[at])
	end
	local drawings = {}
	local lift = 0.2
	local function half(i)
		local along = (i - 1) / math.max(1, #points - 1)
		return (set.width + (set.mouth_width - set.width) * along) / 2
	end
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local dx, dz = b[1] - a[1], b[3] - a[3]
		local long = math.sqrt(dx * dx + dz * dz)
		table.insert(drawings, {
			kind = "line",
			from = { a[1], a[2] + lift, a[3] },
			to = { b[1], b[2] + lift, b[3] },
			colour = "#3fa7ffff",
		})
		if long > 0.001 then
			local sx, sz = -dz / long, dx / long
			local ha, hb = half(i), half(i + 1)
			for _, side in ipairs({ -1, 1 }) do
				table.insert(drawings, {
					kind = "line",
					from = { a[1] + side * sx * ha, a[2] + lift, a[3] + side * sz * ha },
					to = { b[1] + side * sx * hb, b[2] + lift, b[3] + side * sz * hb },
					colour = "#e8c98acc",
				})
			end
		end
	end
	local last, before = points[#points], points[#points - 1]
	table.insert(drawings, {
		kind = "arrow",
		from = { before[1], before[2] + lift, before[3] },
		to = { last[1], last[2] + lift, last[3] },
		colour = "#3fa7ffff",
	})
	local first = points[1]
	table.insert(drawings, {
		kind = "label",
		at = { first[1], first[2] + 2, first[3] },
		text = string.format("River %.0f to %.0f m wide", set.width, set.mouth_width),
		colour = "#ffffffff",
	})
	return drawings
end

-- The ground's height at each of `points`, from check_terrain; with
-- `for_water`, as water finds it, lower where a road's culvert lets it
-- through.
function river.heights(terrain, points, for_water)
	local out = {}
	for first = 1, #points, 64 do
		local some = {}
		for i = first, math.min(first + 63, #points) do
			table.insert(some, points[i])
		end
		local checked = studio.check_terrain({ terrain = terrain.id, points = some, heights_only = true })
		-- Each is `{at = {x, z}, height = metres}`, with no height off the
		-- terrain, which stays nil here rather than reading as 0 m.
		for i, height in ipairs(checked.heights or {}) do
			out[first + i - 1] = for_water and height.for_water or height.height
		end
	end
	return out
end

-- A way down when no path is given: from the terrain's highest ground,
-- away from its edges, to the lowest point on its edge, winding through
-- the low ground between them. The ground is read in one grid of lanes
-- across the straight line, and the path is the one through the lowest
-- ground that moves at most one lane a step, found by a running best
-- (dynamic programming), so it bends the way water would.
function river.way_down(terrain)
	local spring_ring, edge_ring = {}, {}
	local steps = 6
	for i = 0, steps do
		for j = 0, steps do
			local u, v = i / steps * 2 - 1, j / steps * 2 - 1
			local point = { u * terrain.half_x * 0.92, v * terrain.half_z * 0.92 }
			if i == 0 or j == 0 or i == steps or j == steps then
				table.insert(edge_ring, point)
			elseif math.abs(u) <= 0.7 and math.abs(v) <= 0.7 then
				table.insert(spring_ring, point)
			end
		end
	end
	local inner = river.heights(terrain, spring_ring)
	local edge = river.heights(terrain, edge_ring)
	local spring, high = spring_ring[1], -math.huge
	for i = 1, #spring_ring do
		local height = inner[i]
		if height and height > high then
			spring, high = spring_ring[i], height
		end
	end
	local mouth, low = edge_ring[1], math.huge
	for i = 1, #edge_ring do
		local height = edge[i]
		if height and height < low then
			mouth, low = edge_ring[i], height
		end
	end
	if high == -math.huge or low == math.huge then
		error("The terrain's ground couldn't be read to find a way down: give the river's `path`.")
	end
	return river.wind(terrain, spring, mouth), high, low
end

-- The path from `spring` to `mouth` through the lowest ground between
-- them, in lanes across the straight line between them.
function river.wind(terrain, spring, mouth)
	local STEPS, LANES = 14, 7
	local dx, dz = mouth[1] - spring[1], mouth[2] - spring[2]
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 1 then
		return { spring, mouth }
	end
	-- Across the line, lanes six tenths of a step apart each way.
	local ax, az = -dz / length, dx / length
	local gap = length / STEPS * 0.6
	local middle = (LANES + 1) / 2
	local grid = {}
	for k = 1, STEPS - 1 do
		local t = k / STEPS
		for lane = 1, LANES do
			local off = (lane - middle) * gap
			local x = spring[1] + dx * t + ax * off
			local z = spring[2] + dz * t + az * off
			x = math.max(-terrain.half_x * 0.95, math.min(terrain.half_x * 0.95, x))
			z = math.max(-terrain.half_z * 0.95, math.min(terrain.half_z * 0.95, z))
			table.insert(grid, { x, z })
		end
	end
	local heights = river.heights(terrain, grid)
	local function at(k, lane)
		return (k - 1) * LANES + lane
	end
	-- best[k][lane]: the lowest sum of heights reaching that lane at step
	-- k, starting from the spring's middle lane; a lane away from the
	-- middle costs a little, so flat ground keeps the line.
	local best, from = {}, {}
	for k = 1, STEPS - 1 do
		best[k], from[k] = {}, {}
		for lane = 1, LANES do
			-- Ground that couldn't be read is never chosen over ground
			-- that could.
			local own = (heights[at(k, lane)] or 1e9) + math.abs(lane - middle) * 0.05
			local pick, value = nil, math.huge
			if k == 1 then
				if math.abs(lane - middle) <= 1 then
					pick, value = middle, 0
				end
			else
				for before = math.max(1, lane - 1), math.min(LANES, lane + 1) do
					if best[k - 1][before] < value then
						pick, value = before, best[k - 1][before]
					end
				end
			end
			best[k][lane] = value + own
			from[k][lane] = pick
		end
	end
	-- End next to the mouth's middle lane.
	local last, value = middle, math.huge
	for lane = math.max(1, middle - 1), math.min(LANES, middle + 1) do
		if best[STEPS - 1][lane] < value then
			last, value = lane, best[STEPS - 1][lane]
		end
	end
	local lanes = {}
	local lane = last
	for k = STEPS - 1, 1, -1 do
		lanes[k] = lane
		lane = from[k][lane] or middle
	end
	local path = { spring }
	for k = 1, STEPS - 1 do
		table.insert(path, grid[at(k, lanes[k])])
	end
	table.insert(path, mouth)
	return path
end

-- How far it is between two points on the ground.
function river.apart(a, b)
	local dx, dz = b[1] - a[1], b[2] - a[2]
	return math.sqrt(dx * dx + dz * dz)
end

-- How long `path` is, in metres.
function river.length(path)
	local total = 0
	for i = 2, #path do
		total = total + river.apart(path[i - 1], path[i])
	end
	return total
end

-- `path` with a point at least every `step` metres along it.
function river.along(path, step)
	local out = { path[1] }
	for i = 2, #path do
		local a, b = path[i - 1], path[i]
		local pieces = math.max(1, math.ceil(river.apart(a, b) / step))
		for k = 1, pieces do
			local t = k / pieces
			table.insert(out, { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t })
		end
	end
	return out
end

-- A rise along a river smaller than this, metres, is the ground's own
-- unevenness.
river.RISE = 0.5

-- Each stretch where water following `heights`, spring first, would have
-- to climb more than `least` metres (river.RISE when left out): the places
-- it starts at (`from`) and is low enough again (`to`, nil when it never
-- is), and how far up it goes (`rise`).
function river.climbs(heights, least)
	local most = least or river.RISE
	local found = {}
	local lowest, open = heights[1], nil
	for i = 2, #heights do
		local rise = heights[i] - lowest
		if rise > most then
			if open then
				open.rise = math.max(open.rise, rise)
			else
				open = { from = i, rise = rise }
				table.insert(found, open)
			end
		else
			if open then
				open.to = i
				open = nil
			end
			lowest = math.min(lowest, heights[i])
		end
	end
	return found
end

-- The colours a river's arrows are drawn in: where it runs, and where it
-- drops steeply enough to be white water.
local RUNS, RUSHES = "#3fa7ffff", "#ffffffff"

-- The way the river Carve river kept in `last` runs on `terrain` as it is
-- now: the ground stretches with its plane, and the river in it.
function river.last_course(terrain, last)
	local half = last.half or { terrain.half_x, terrain.half_z }
	local wide, long = terrain.half_x / half[1], terrain.half_z / half[2]
	local out = {}
	for i, at in ipairs(last.course or last.path) do
		out[i] = { at[1] * wide, at[2] * long }
	end
	return out
end

-- Which way a river along `path` runs, drawn over the world: an arrow
-- every little way down the middle of its water, white where it rushes,
-- and how high its spring and its mouth are; `name` heads the river in
-- place of its spring when several are shown. The ground is read as it is
-- before the river is carved, and the water lies no higher than the
-- lowest ground above it, as the carve cuts it.
function river.flow_drawings(terrain, path, width, name)
	local step = math.max(2, width, river.length(path) / 40)
	local points, levels = {}, {}
	local all = river.along(path, step)
	local heights = river.heights(terrain, all, true)
	for i = 1, #all do
		if heights[i] then
			table.insert(points, all[i])
			table.insert(levels, math.min(heights[i], levels[#levels] or math.huge))
		end
	end
	if #points < 2 then
		return {}
	end
	local lift = 1
	local at = {}
	for i, point in ipairs(points) do
		at[i] = river.in_world(terrain, point, levels[i] + lift)
	end
	local drawings = {}
	-- Every arrow stops short of the next, so each is seen on its own.
	for i = 1, #at - 1 do
		local a, b = at[i], at[i + 1]
		local along = river.apart(points[i], points[i + 1])
		if along > 0.01 then
			table.insert(drawings, {
				kind = "arrow",
				from = a,
				to = { a[1] + (b[1] - a[1]) * 0.75, a[2] + (b[2] - a[2]) * 0.75, a[3] + (b[3] - a[3]) * 0.75 },
				colour = if (levels[i] - levels[i + 1]) / along > 0.2 then RUSHES else RUNS,
			})
		end
	end
	local function label(where, words, level)
		table.insert(drawings, {
			kind = "label",
			at = { where[1], where[2] + 3, where[3] },
			text = string.format("%s %.0f m", words, level),
			colour = "#ffffffff",
		})
	end
	label(at[1], name or "Spring", levels[1])
	label(at[#at], "Mouth", levels[#levels])
	return drawings
end

-- How many samples a side the land is read in to find its rivers.
local SIDE = 24

-- The most rivers river.courses finds.
river.MOST_COURSES = 3

-- Where the land's own rivers would run: the biggest first, each with its
-- `path` from its spring to the terrain's edge, how much of the land's
-- rain it carries (`drains`, 0 to 1), how far it runs (`length`) and how
-- far down it goes (`drop`), in metres. Rain is followed from a grid of
-- heights the way a map-maker does it: water leaves over the terrain's
-- edge, each place drains to the neighbour the water reaches it from as
-- it fills the land from the edge up, lowest first (Barnes, Lehman and
-- Mulla's priority flood, 2014), so a hollow fills and spills at its
-- lowest rim, and a river is where the most rain comes together.
function river.courses(terrain)
	local points = {}
	for j = 0, SIDE - 1 do
		for i = 0, SIDE - 1 do
			table.insert(points, {
				(i / (SIDE - 1) * 2 - 1) * terrain.half_x * 0.96,
				(j / (SIDE - 1) * 2 - 1) * terrain.half_z * 0.96,
			})
		end
	end
	local heights = river.heights(terrain, points, true)
	local low, high = math.huge, -math.huge
	for i = 1, #points do
		if not heights[i] then
			error("The terrain's ground couldn't be read to find its rivers.", 0)
		end
		low, high = math.min(low, heights[i]), math.max(high, heights[i])
	end
	if high - low < 1 then
		return {}
	end

	-- The land fills from its edge: `waiting` is the places the water has
	-- reached, the highest first, so the lowest is taken off its end.
	local waiting, into, order = {}, {}, {}
	local reached = {}
	local function reach(cell, level, from)
		reached[cell] = true
		into[cell] = from
		local first, last = 1, #waiting + 1
		while first < last do
			local middle = (first + last) // 2
			if waiting[middle].level > level then
				first = middle + 1
			else
				last = middle
			end
		end
		table.insert(waiting, first, { cell = cell, level = level })
	end
	for cell = 1, #points do
		local i, j = (cell - 1) % SIDE, (cell - 1) // SIDE
		if i == 0 or j == 0 or i == SIDE - 1 or j == SIDE - 1 then
			reach(cell, heights[cell], 0)
		end
	end
	while #waiting > 0 do
		local lowest = table.remove(waiting)
		table.insert(order, lowest.cell)
		local i, j = (lowest.cell - 1) % SIDE, (lowest.cell - 1) // SIDE
		for dj = -1, 1 do
			for di = -1, 1 do
				local ni, nj = i + di, j + dj
				local cell = nj * SIDE + ni + 1
				if ni >= 0 and nj >= 0 and ni < SIDE and nj < SIDE and not reached[cell] then
					reach(cell, math.max(heights[cell], lowest.level), lowest.cell)
				end
			end
		end
	end

	-- The rain each place carries, from the highest ground down, and the
	-- place above it that brings the most.
	local rain, above = {}, {}
	for k = #order, 1, -1 do
		local cell = order[k]
		rain[cell] = (rain[cell] or 0) + 1
		local down = into[cell]
		if down ~= 0 then
			rain[down] = (rain[down] or 0) + rain[cell]
			if not above[down] or rain[cell] > rain[above[down]] then
				above[down] = cell
			end
		end
	end
	local mouths = {}
	for cell, down in pairs(into) do
		if down == 0 then
			table.insert(mouths, cell)
		end
	end
	table.sort(mouths, function(a, b)
		return if rain[a] ~= rain[b] then rain[a] > rain[b] else a < b
	end)

	local found = {}
	local shortest = math.min(terrain.half_x, terrain.half_z) / 2
	for _, mouth in ipairs(mouths) do
		if #found == river.MOST_COURSES then
			break
		end
		-- Up from the mouth, always the way that brings the most rain, to
		-- where too little comes together to be a stream.
		local cells = { mouth }
		while above[cells[#cells]] and rain[above[cells[#cells]]] >= 3 do
			table.insert(cells, above[cells[#cells]])
		end
		local path = {}
		for k = #cells, 1, -1 do
			table.insert(path, points[cells[k]])
		end
		-- The grid's corners rounded off, its ends where they are.
		local smooth = { path[1] }
		for k = 2, #path - 1 do
			local a, b, c = path[k - 1], path[k], path[k + 1]
			smooth[k] = { (a[1] + 2 * b[1] + c[1]) / 4, (a[2] + 2 * b[2] + c[2]) / 4 }
		end
		if #path > 1 then
			smooth[#path] = path[#path]
		end
		local length = river.length(smooth)
		local drop = heights[cells[#cells]] - heights[mouth]
		if #smooth <= river.MOST_POINTS and length >= shortest and drop >= 1 then
			table.insert(found, {
				path = smooth,
				drains = rain[mouth] / #points,
				length = length,
				drop = drop,
			})
		end
	end
	return found
end

-- Where `points` come from, for the tool's words.
function river.place(point)
	return string.format("(%.0f, %.0f)", point[1], point[2])
end

-- `words` cut to at most `most` characters, whole characters only.
local function clip(words: string, most: number): string
	local cut = utf8.offset(words, most + 1)
	if cut == nil or cut > #words then
		return words
	end
	return string.sub(words, 1, cut - 1)
end

-- What each finding's rule is called in the popup's tables.
local RULE_WORDS = {
	runs_uphill = "Runs uphill",
	falls = "Falls",
	off_map = "Off the map",
	blocked = "Blocked",
	hidden = "Hidden",
	dry = "Dry",
	spills = "Spills",
}

-- Shows a check on the popup's panel `part`: a banner and a row for each
-- finding. The panel's whole state is written at once, so the person's
-- settings are read first and kept.
function river.show_check(part: string, status: string, title: string, more: string, findings)
	local state = {}
	for key, value in pairs(river.panel(part)) do
		state[key] = value
	end
	local rows = {}
	for i, finding in ipairs(findings) do
		if i > 64 then
			break
		end
		table.insert(rows, {
			what = RULE_WORDS[finding.rule] or finding.rule,
			at = finding.place or river.place(finding.at),
			message = clip(finding.message, 400),
		})
	end
	state.check_status = status
	state.check_title = clip(title, 200)
	-- Past 64 findings the table says how many it leaves out.
	local left = #findings > 64 and (" The table shows the first 64 of " .. #findings .. ".") or ""
	state.check_more = clip(more, 300 - #left) .. left
	state.check_rows = rows
	state.check_count = math.min(#findings, 9999)
	pcall(studio.write_panel, { part = part, state = state })
end

return river
