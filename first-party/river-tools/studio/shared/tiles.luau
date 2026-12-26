-- River Tools in a 2D game: the same tools, on a tile map. A river there is
-- the game's own water tiles laid along its line, its shore tiles beside
-- them, and a course its current follows, which carries whatever swims or
-- floats and which the game's scripts read with game.water_at.
--
-- A path is places in the game, x across and y up. A river's widths,
-- depth, shore and speed are in the map's own tiles, so the same numbers
-- draw the same river whatever size a game makes them.

local river = require("./river")

local tiles = {}

-- The settings the person keeps on the popup's tiles panel, with the
-- values a tool uses when neither they nor the caller set one.
tiles.DEFAULTS = {
	width = 3,
	depth = 3,
	flow_speed = 1.2,
	shore_width = 1,
}

-- How many tiles each way of joining up has: `one` is the same tile
-- everywhere, `sides` one for each way the four beside it are filled, and
-- `blob` one for each way the eight round it are.
tiles.FITS = { one = 1, sides = 16, blob = 47 }

-- The highest number a map's tile has.
local MOST_TILE = 61
-- The most points and characters the courses on one map keep, of the 256
-- points a map's current follows; a longer setting can't be read back.
local MOST_COURSE_POINTS, MOST_COURSE_TEXT = 256, 6000
-- The fastest a current runs, the game's tiles a second.
local FASTEST = 50
-- The most places a line is read at.
local MOST_SAMPLES = 1500

-- Whether the open game is a 2D one.
function tiles.flat()
	return studio.read_project({}).dimension == 2
end

-- A place in the game for the tools' words.
function tiles.place(point)
	return string.format("(%s, %s)", tiles.short(point[1]), tiles.short(point[2]))
end

-- `n` to a hundredth, with no noughts at its end.
function tiles.short(n)
	local text = string.gsub(string.gsub(string.format("%.2f", n), "0+$", ""), "%.$", "")
	return if text == "-0" then "0" else text
end

-- "1 tile" or "3 tiles".
local function count_of(n, one, many)
	return tiles.short(n) .. " " .. (if n == 1 then one else many or one .. "s")
end

-- The tool's settings in a 2D game: its arguments, then the panel's kept
-- values, then the defaults.
function tiles.settings(input)
	local given = input.arguments or {}
	local panel = river.panel("tiles")
	local function set(key)
		local value = given[key]
		if value == nil then
			value = panel[key]
		end
		return value
	end
	local out = {}
	for key, default in pairs(tiles.DEFAULTS) do
		local value = set(key)
		if value == nil then
			value = default
		end
		river.in_range(key, value, river.RANGES[key])
		out[key] = value
	end
	out.mouth_width = set("mouth_width")
	if out.mouth_width == nil or (given.width ~= nil and given.mouth_width == nil) then
		out.mouth_width = out.width
	end
	river.in_range("mouth_width", out.mouth_width, river.MOUTH_RANGE)
	out.seen_from = set("seen_from")
	if out.seen_from ~= nil and out.seen_from ~= "auto" and out.seen_from ~= "above" and out.seen_from ~= "side" then
		error("`seen_from` is above, side or auto, not " .. tostring(out.seen_from) .. ".", 0)
	end
	-- Rubbing other maps out is asked for each time: the panel's switch is
	-- for the rivers the person draws, not for those the assistant lays.
	out.clear = if given.clear ~= nil or given.pointer == nil then given.clear == true else panel.clear == true

	-- A tile and the way it joins go together, so naming the tile here
	-- leaves the panel's way of joining out.
	local function lays(what)
		local from = if given[what .. "_tile"] ~= nil or given[what .. "_tiles"] ~= nil then given else panel
		local tile, all = from[what .. "_tile"], from[what .. "_tiles"]
		if (tile == nil or tile == "") and all == nil then
			return nil
		end
		return tiles.laying(what, tile, given[what .. "_fit"] or from[what .. "_fit"], all)
	end
	out.water, out.shore = lays("water"), lays("shore")
	return out
end

-- The number of the tile `value` names: a number, or the character a map's
-- layout paints it with. Nil when it names none.
function tiles.number(value)
	local n = value
	if type(value) == "string" then
		n = tonumber(value)
		if n == nil and #value == 1 then
			local byte = string.byte(value)
			if byte >= 97 and byte <= 122 then
				n = byte - 97 + 10
			elseif byte >= 65 and byte <= 90 then
				n = byte - 65 + 36
			end
		end
	end
	if type(n) == "number" and n == math.floor(n) and n >= 0 and n <= MOST_TILE then
		return n
	end
	return nil
end

-- How a river lays its `what` (water or shore): the way its tiles join and
-- all of them, in that way's order.
function tiles.laying(what, first, fit, all)
	fit = fit or "one"
	local count = tiles.FITS[fit]
	if not count then
		error(string.format("`%s_fit` is one, sides or blob, not %s.", what, tostring(fit)), 0)
	end
	local out = {}
	if all ~= nil then
		if type(all) ~= "table" or #all ~= count then
			error(string.format("`%s_tiles` lists the %d %s of `%s_fit` %s.", what, count, if count == 1 then "tile" else "tiles", what, fit), 0)
		end
		for i, one in ipairs(all) do
			out[i] = tiles.number(one)
			if not out[i] then
				error(string.format("`%s_tiles` has %s, which isn't a tile: they are numbered 0 to %d.", what, tostring(one), MOST_TILE), 0)
			end
		end
		return { fit = fit, tiles = out }
	end
	local from = tiles.number(first)
	if not from then
		error(string.format("`%s_tile` is a tile's number, 0 to %d, or the character the map paints it with, not %s.", what, MOST_TILE, tostring(first)), 0)
	end
	if from + count - 1 > MOST_TILE then
		error(string.format("`%s_fit` %s takes %d tiles from `%s_tile`, and a map paints tiles 0 to %d, so it starts at %d or before.", what, fit, count, what, MOST_TILE, MOST_TILE + 1 - count), 0)
	end
	for i = 1, count do
		out[i] = from + i - 1
	end
	return { fit = fit, tiles = out }
end

-- The set of the numbers in `list`.
local function set_of(list)
	local out = {}
	for _, n in ipairs(list) do
		out[n] = true
	end
	return out
end

-- The numbers of `set`, lowest first.
local function sorted(set)
	local out = {}
	for n in pairs(set) do
		table.insert(out, n)
	end
	table.sort(out)
	return out
end

-- A setting's value out of the box its kind is in.
local function plain(value)
	if type(value) ~= "table" then
		return value
	end
	if value.bool ~= nil then
		return value.bool
	end
	return value.text or value.number or value.int or value.vector
end

-- Every object whose settings match, each page of them, in the scene
-- `under` when it is given.
local function objects(settings, fields, name, under)
	local out, cursor = {}, nil
	repeat
		local page = studio.query_objects({ settings = settings, fields = fields, name = name, under = under, limit = 50, cursor = cursor })
		for _, object in ipairs(page.objects) do
			local set = {}
			for key, value in pairs(object.fields or {}) do
				set[key] = plain(value)
			end
			object.set = set
			table.insert(out, object)
		end
		if page.next and page.next == cursor then
			error("The list of tile maps stopped advancing. Try again after the game finishes loading.", 0)
		end
		cursor = page.next
	until not cursor
	return out
end

-- The scene an object held by `parent` is in, up through what holds it.
-- `known` keeps what each holder is held by, so many maps ask once.
local function scene_of(parent, known)
	while parent and parent.kind ~= "scene" do
		local id = parent.id
		if known[id] == nil then
			known[id] = false
			for _, object in ipairs(objects({}, {}, id)) do
				if object.id == id then
					known[id] = object.parent
				end
			end
		end
		parent = known[id]
	end
	return if parent then parent.id else nil
end

-- The game's tile maps: the scene each is in, where it lies, whether it is
-- turned, how large its tiles are, whether it is solid, and what says which
-- of its tiles are water.
function tiles.maps()
	local out, known = {}, {}
	for _, object in ipairs(objects({ "tiles" }, { "tile_size", "water", "water_tiles", "shallow_tiles", "body", "sensor", "layer", "flow_speed" })) do
		local set = object.set
		table.insert(out, {
			id = object.id,
			parent = object.parent,
			scene = scene_of(object.parent, known),
			corner = { object.position[1], object.position[2] },
			-- A turned map's tiles don't lie along x and y, so no line can
			-- be read over them.
			turned = (object.rotation[3] or 0) % 360 ~= 0,
			size = set.tile_size or 1,
			layer = set.layer or 0,
			solid = set.body ~= nil and set.body ~= "none" and set.sensor ~= true,
			water = set.water,
			water_tiles = set.water_tiles,
			shallow_tiles = set.shallow_tiles,
			flow_speed = set.flow_speed,
		})
	end
	return out
end

-- Those of `maps` in the same scene as `map`: only they lie over it.
local function beside(maps, map)
	local out = {}
	for _, one in ipairs(maps) do
		if one.scene == map.scene then
			table.insert(out, one)
		end
	end
	return out
end

local function by_id(maps, id)
	for _, map in ipairs(maps) do
		if map.id == id then
			return map
		end
	end
	return nil
end

-- The tiles a setting lists, such as "7, 8", in its order.
local function listed(words)
	local out = {}
	for word in string.gmatch(words or "", "[^,%s]+") do
		table.insert(out, tiles.number(word))
	end
	return out
end

-- The tiles of `map` its settings say are water, its shallow ones too: a
-- set of them, or nil when every tile it paints is. A map with no water has
-- none.
function tiles.water_of(map)
	if map.water == nil then
		return {}
	end
	local named = set_of(listed(map.water_tiles))
	if next(named) == nil then
		return nil
	end
	for _, n in ipairs(listed(map.shallow_tiles)) do
		named[n] = true
	end
	return named
end

-- What `map` holds at each of `points`: `cells`, each its column, row and
-- tile, nil for an empty one. The map reads as this run has painted it.
function tiles.read(map, points)
	return studio.read_tiles({ map = map.id, points = points })
end

local function on_map(read, cell)
	return cell.column >= 0 and cell.row >= 0 and cell.column < read.columns and cell.row < read.rows
end

-- `path` as places along it, half one of `size`'s tiles apart and no more
-- than can be read at once.
local function along(path, size)
	return river.along(path, math.max(size / 2, river.length(path) / (MOST_SAMPLES - #path)))
end

-- The line as it is or, seen from the side, `down` below it.
local function lowered(points, view, down)
	if view ~= "side" then
		return points
	end
	local out = {}
	for i, at in ipairs(points) do
		out[i] = { at[1], at[2] - down }
	end
	return out
end

-- Whether the scene is seen from above or from the side: as told, else by
-- how its characters move, else by its gravity. Nil when nothing says.
local function told_view(set, scene)
	if set.seen_from == "above" or set.seen_from == "side" then
		return set.seen_from
	end
	for _, moves in ipairs({ { "topdown.move", "above" }, { "platformer.move", "side" } }) do
		local ok, found = pcall(studio.query_game, { ask = "objects", behaviour = moves[1], under = scene, limit = 1 })
		if ok and (found.matched or 0) > 0 then
			return moves[2]
		end
	end
	for _, world in ipairs(objects({ "world", "gravity" }, { "gravity" }, nil, scene)) do
		local pull = world.set.gravity
		if type(pull) == "table" then
			return if pull[1] == 0 and pull[2] == 0 then "above" else "side"
		end
	end
	return nil
end

-- The same, and where nothing says, by whether the ground is solid.
function tiles.view(set, ground)
	return told_view(set, ground.scene) or (if ground.solid then "side" else "above")
end

-- The line a tool works on: the path it is given or the one drawn, which
-- the brush and the stage give as places on the picture. Nil when neither.
function tiles.path(args, gap)
	if args.path ~= nil then
		river.check_path(args.path, true)
		return args.path, "along the path given"
	end
	local stroke = river.last_stroke(args.pointer)
	if not stroke then
		return nil
	end
	local points = {}
	for _, at in ipairs(stroke.points) do
		if type(at) ~= "table" or type(at[1]) ~= "number" or type(at[2]) ~= "number" then
			error("The line couldn't be read. Draw the river again.", 0)
		end
		table.insert(points, { at[1], at[2] })
	end
	local path = river.thinned(points, gap)
	river.check_path(path, true)
	return path, "along the line drawn"
end

-- Which of two maps under a line, by their scores, is likelier its ground.
local function better(one, other)
	for i = 1, #one do
		if one[i] ~= other[i] then
			return one[i] > other[i]
		end
	end
	return false
end

-- How well `map` fits as the ground of a river along `path`, first things
-- first, or nil when most of the line is off it. Seen from above, water
-- already on a layer of its own is where more of it goes; from the side,
-- the ground that is dug comes before the picture behind it. Then the one
-- with the most tiles under the line, then the lowest.
local function fits_under(map, path, view)
	if map.turned then
		return nil
	end
	local points = along(path, map.size)
	-- A map that can't be read, such as one laid out too large to draw, is
	-- no reason to leave the others.
	local ok, read = pcall(tiles.read, map, points)
	if not ok then
		return nil
	end
	local on, painted = 0, 0
	for _, cell in ipairs(read.cells) do
		on += if on_map(read, cell) then 1 else 0
		painted += if cell.tile then 1 else 0
	end
	if on < #points / 2 then
		return nil
	end
	local pool = if map.water ~= nil and not map.solid then 1 else 0
	local dug = if view == "side" and map.solid then 1 else 0
	return { dug, pool, painted / #points, -map.layer }
end

-- Asks the person which of `maps`, one in each scene a drawn line runs
-- over, it is on. Nil when they can't be asked or answer something else.
local function asked(maps)
	local called, count = {}, {}
	for _, scene in ipairs(studio.read_scene({ limit = 1 }).scenes) do
		called[scene.id] = scene.name
		count[scene.name] = (count[scene.name] or 0) + 1
	end
	local choices = {}
	for i, map in ipairs(maps) do
		local name = called[map.scene]
		choices[i] = if name and count[name] == 1 and #name <= 100 then name else map.scene or map.id
	end
	if #choices > 20 then
		return nil
	end
	local answer = studio.ask_person({
		key = "river_scene",
		question = "Which scene is this river in? Each of these has a tile map under the line you drew.",
		choices = choices,
	})
	for i, choice in ipairs(choices) do
		if choice == answer then
			return maps[i]
		end
	end
	return nil
end

-- Which tile map the line at `path` runs over: the one named, drawn on or
-- handed, else the one that fits best under it (`fits_under`) of those in
-- the scene of what was drawn on or handed. Where the line runs over maps
-- in more than one scene, the person who drew it is asked which it is and
-- any other caller is told to say, unless `showing`, which takes the best.
function tiles.ground(input, maps, path, set, showing)
	local args = input.arguments or {}
	if #maps == 0 then
		error("This game has no tile map to lay a river in: paint its ground with tiles first, then draw the river over it.", 0)
	end
	if args.terrain ~= nil then
		local named = by_id(maps, args.terrain)
		if not named then
			error("`" .. tostring(args.terrain) .. "` isn't a tile map: give the id of an object with `tiles`, or leave `terrain` out.", 0)
		end
		return named
	end
	local stroke = args.path == nil and river.last_stroke(args.pointer) or nil
	local near = {}
	for _, id in ipairs({ stroke and stroke.object or "", input.handed and input.handed.object or "" }) do
		local held = by_id(maps, id)
		if held then
			return held
		end
		if id ~= "" and #near == 0 then
			near = beside(maps, { scene = scene_of({ kind = "object", id = id }, {}) })
		end
	end
	near = if #near > 0 then near else maps
	if #near == 1 then
		return near[1]
	end

	local best, scenes, views = {}, {}, {}
	for _, map in ipairs(near) do
		local scene = map.scene or ""
		views[scene] = views[scene] or told_view(set, map.scene) or "unknown"
		local score = fits_under(map, path, views[scene])
		if score then
			if not best[scene] then
				table.insert(scenes, scene)
			end
			if not best[scene] or better(score, best[scene].score) then
				best[scene] = { map = map, score = score }
			end
		end
	end
	if #scenes == 0 then
		local ids = {}
		for _, map in ipairs(near) do
			table.insert(ids, map.id)
		end
		error("The river's line lies off every tile map in the game (" .. table.concat(ids, ", ") .. "). Draw it over the ground, or give its path as x and y places on it.", 0)
	end
	if #scenes == 1 then
		return best[scenes[1]].map
	end
	local found, words = {}, {}
	local top
	for _, scene in ipairs(scenes) do
		local one = best[scene]
		table.insert(found, one.map)
		table.insert(words, string.format("`%s` in the scene `%s`", one.map.id, scene))
		top = if top == nil or better(one.score, top.score) then one else top
	end
	if showing then
		return top.map
	end
	local picked = if stroke then asked(found) else nil
	if picked then
		return picked
	end
	error("The river's line runs over tile maps in " .. #scenes .. " scenes: " .. table.concat(words, ", ") .. ". Give the one it is in as `terrain`.", 0)
end

-- The places on `path` a straight line between the others would miss by
-- more than `off`, its ends among them.
local function simplified(path, off)
	local keep = { [1] = true, [#path] = true }
	local spans = { { 1, #path } }
	while #spans > 0 do
		local span = table.remove(spans)
		local a, b = path[span[1]], path[span[2]]
		local ax, ay = b[1] - a[1], b[2] - a[2]
		local long = ax * ax + ay * ay
		local worst, far = nil, off
		for i = span[1] + 1, span[2] - 1 do
			local px, py = path[i][1] - a[1], path[i][2] - a[2]
			local t = if long > 0 then math.clamp((px * ax + py * ay) / long, 0, 1) else 0
			local apart = river.apart({ ax * t, ay * t }, { px, py })
			if apart > far then
				worst, far = i, apart
			end
		end
		if worst then
			keep[worst] = true
			table.insert(spans, { span[1], worst })
			table.insert(spans, { worst, span[2] })
		end
	end
	local out = {}
	for i, point in ipairs(path) do
		if keep[i] then
			table.insert(out, point)
		end
	end
	return out
end

-- The points of one course of a `flow_path`, without its width and speed.
local function course_points(course)
	local out = {}
	for word in string.gmatch(course, "[^,]+") do
		word = string.match(word, "^%s*(.-)%s*$")
		if word ~= "" and not string.find(word, "^%a") then
			table.insert(out, word)
		end
	end
	return out
end

-- `map`'s flow_path with this river's course added, in place of one along
-- the same line, and whether it had one before.
local function with_course(map, path, reach, speed)
	local before = ""
	for _, object in ipairs(objects({ "flow_path" }, { "flow_path" }, map.id)) do
		if object.id == map.id then
			before = object.set.flow_path or ""
		end
	end
	local own = {}
	for _, at in ipairs(simplified(path, 0.2 * map.size)) do
		table.insert(own, tiles.short(at[1] - map.corner[1]) .. " " .. tiles.short(at[2] - map.corner[2]))
	end
	local line = table.concat(own, ", ")
	local courses, points = {}, #own
	for course in string.gmatch(before, "[^;]+") do
		local kept = course_points(course)
		if #kept > 0 and table.concat(kept, ", ") ~= line then
			table.insert(courses, (string.match(course, "^%s*(.-)%s*$")))
			points += #kept
		end
	end
	table.insert(courses, string.format("wide %s, speed %s, %s", tiles.short(reach), tiles.short(speed), line))
	local text = table.concat(courses, "; ")
	if points > MOST_COURSE_POINTS or #text > MOST_COURSE_TEXT then
		error("`" .. map.id .. "` has as many rivers as its current can follow. Lay this one with `flow_speed` 0, as still water, or on a tile map of its own.", 0)
	end
	return text, before ~= ""
end

-- An id for a new object that no object has.
local function free_id(name)
	local taken = {}
	for _, object in ipairs(objects({}, {}, name)) do
		taken[object.id] = true
	end
	local id, n = name, 2
	while taken[id] do
		id = name .. "-" .. n
		n += 1
	end
	return id
end

-- Every tile but those in `out`, and with `empty` the empty cell too, for a
-- stroke's `over`: nil when that is all of them.
local function all_but(out, empty)
	if empty and next(out) == nil then
		return nil
	end
	local over = if empty then { "." } else {}
	for n = 0, MOST_TILE do
		if not out[n] then
			table.insert(over, n)
		end
	end
	return over
end

-- What a paint_tiles stroke lays, for `lays` and the other tiles it joins.
local function laid(lays, joins)
	if lays.fit == "one" then
		return { tile = lays.tiles[1] }
	end
	local own, others = set_of(lays.tiles), {}
	for _, n in ipairs(sorted(joins)) do
		if not own[n] then
			table.insert(others, n)
		end
	end
	return { fit = lays.fit, tiles = lays.tiles, joins = if #others > 0 then others else nil }
end

local function together(...)
	local out = {}
	for _, part in ipairs({ ... }) do
		for key, value in pairs(part) do
			out[key] = value
		end
	end
	return out
end

-- The river's own line as a stroke: seen from above, as wide as the river;
-- from the side, its surface, filled down to its bed.
local function line(path, set, view, size)
	if view == "side" then
		return { path = path, depth = set.depth * size }
	end
	return { path = path, width = set.width * size, end_width = set.mouth_width * size }
end

-- A surface that only falls, as water's does, and how many of its points
-- had to come down for it.
local function falling(path)
	local out, lowered_points = {}, 0
	for i, at in ipairs(path) do
		local y = if i > 1 then math.min(out[i - 1][2], at[2]) else at[2]
		lowered_points += if y < at[2] then 1 else 0
		out[i] = { at[1], y }
	end
	return out, lowered_points
end

-- The tiles the river lays: those named, else those the last river on this
-- map was laid with, else the one tile the map has for water, of those it
-- names or, when all it paints is water, of `wet`.
local function what_it_lays(set, map, last, wet)
	if set.water then
		return set.water, set.shore
	end
	if last and last.lays then
		return last.lays.water, set.shore or last.lays.shore
	end
	local named = if map.water ~= nil then listed(map.water_tiles) else {}
	if #named == 0 and map.water ~= nil then
		named = sorted(wet)
	end
	if #named == 1 then
		return { fit = "one", tiles = named }, set.shore
	end
	local says = "Which of `" .. map.id .. "`'s tiles is water?"
	if #named > 1 then
		says = string.format("`%s` has %d tiles for water (%s), so which does the river lay?", map.id, #named, table.concat(named, ", ", 1, math.min(#named, 8)) .. (if #named > 8 then " and more" else ""))
	end
	error(says .. " Give its number as `water_tile`, and `water_fit` when its water joins up: `sides` for 16 tiles, `blob` for 47. River Tools lays the game's own tiles and brings none.", 0)
end

-- Lays a river in a 2D game: the water tiles along its line, its shore, and
-- the current its course gives it, as one change.
function tiles.carve(input)
	local args = input.arguments or {}
	local set = tiles.settings(input)
	if args.pointer and args.pointer.preview then
		return { drawings = tiles.preview_drawings(args.pointer, set) }
	end
	if args.river ~= nil then
		error("A tile map has no hills for rain to run down, so there is no river " .. tostring(args.river) .. " to carve. Draw it, or give its `path`.", 0)
	end
	local maps = tiles.maps()
	local smallest = math.huge
	for _, map in ipairs(maps) do
		smallest = math.min(smallest, map.size)
	end
	local path, how = tiles.path(args, if #maps > 0 then smallest / 2 else 0.5)
	if path == nil then
		if args.pointer then
			-- On the stage before anything is drawn.
			return { says = "Drag over the map from where the river rises to where it ends, and the preview shows the river." }
		end
		error("Draw the river, or give its `path` from where it rises to where it ends, as x and y places in the game. A tile map has no high ground to find a way down from.", 0)
	end
	local ground = tiles.ground(input, maps, path, set)
	maps = beside(maps, ground)
	local view = tiles.view(set, ground)
	local size = ground.size
	local land = studio.read_tiles({ map = ground.id })
	if land.columns == 0 or land.rows == 0 then
		error("`" .. ground.id .. "` has nothing painted on it yet: paint its ground with tiles first, then draw the river over it.", 0)
	end
	if ground.solid and land.caves then
		error("`" .. ground.id .. "` is solid and makes its own caves as the game starts, which would fill a bed dug in it again. Paint the ground there on a map with no `caves`, then lay the river in that.", 0)
	end
	local dropped = 0
	if view == "side" then
		path, dropped = falling(path)
	end

	-- Water in a map that is solid would be solid too: there the ground is
	-- dug out and the water laid on a map of its own that lines up with it,
	-- one the game has or a new one.
	local bed, new = ground, false
	if ground.solid then
		bed = nil
		for _, map in ipairs(maps) do
			local lines_up = map.size == size and map.corner[1] == ground.corner[1] and map.corner[2] == ground.corner[2]
			if map.water ~= nil and not map.solid and not map.turned and lines_up then
				bed = map
				break
			end
		end
		if not bed then
			new = true
			bed = {
				id = free_id("river"),
				parent = ground.parent,
				corner = ground.corner,
				size = size,
				layer = ground.layer,
				solid = false,
			}
		end
	end

	-- Every tile that is water on the bed: what its settings say, or all it
	-- has when they name none, and the river's own.
	local wet, all_wet = {}, false
	if not new then
		local named = tiles.water_of(bed)
		if named then
			wet = named
		else
			all_wet = true
			for tile in string.gmatch(studio.read_tiles({ map = bed.id }).tiles, "%w") do
				wet[tiles.number(tile)] = true
			end
		end
	end
	local last = studio.read_store({ key = "last_river" })
	last = if type(last) == "table" and (last.map == bed.id or last.ground == ground.id) then last else nil
	local water, shore = what_it_lays(set, if new then ground else bed, last, wet)
	if set.shore_width <= 0 then
		shore = nil
	end
	local others = table.clone(wet)
	local named_water = set_of(listed(bed.water_tiles))
	for _, n in ipairs(water.tiles) do
		wet[n] = true
		others[n] = nil
		named_water[n] = nil
	end
	local around = math.max(1, math.floor(set.shore_width + 0.5))
	if shore then
		for _, n in ipairs(shore.tiles) do
			if wet[n] then
				error(string.format("Tile %d can't be both the water and its shore on `%s`: name another `shore_tile`.", n, bed.id), 0)
			end
		end
	end

	local own = line(path, set, view, size)
	if new then
		studio.apply_game_edits({
			edits = {
				{
					edit = "create_object",
					object = bed.id,
					name = "River",
					parent = { [ground.parent.kind] = ground.parent.id },
				},
				{
					edit = "set_setting",
					target = { on = "object", object = bed.id, key = "layer" },
					value = { int = ground.layer },
				},
			},
		})
	end
	-- Other water the river runs into keeps its tiles, and the river's join
	-- up with it.
	local strokes = { together(own, laid(water, wet), { over = all_but(others, true) }) }
	if shore and bed == ground then
		table.insert(strokes, together({ beside = around, over = all_but(wet, true) }, laid(shore, wet)))
	end
	local painted = studio.paint_tiles({
		map = bed.id,
		like = if new then ground.id else nil,
		-- Water on a map smaller than the ground it is dug in would stop at
		-- that map's edge and leave the rest of the bed dry.
		size = if bed ~= ground and not new then { land.columns, land.rows } else nil,
		strokes = strokes,
	})
	local river_cells = painted.strokes[1]
	if river_cells.cells == 0 then
		error("The river's line lies off `" .. ground.id .. "`. Draw it over the map, or give its path as x and y places on it.", 0)
	end
	local shores = painted.strokes[2]
	if bed ~= ground then
		local dig = { together(own, { tile = "." }) }
		if shore then
			-- Only the ground round it is shore, never the air above.
			table.insert(dig, together({ beside = around, over = all_but(wet, false) }, laid(shore, {})))
		end
		shores = studio.paint_tiles({ map = ground.id, strokes = dig }).strokes[2]
	end

	-- What else lies over the river, such as a map of trees or walls.
	local over, unread = tiles.over(maps, bed, ground, path, set, view)
	local cleared = {}
	if set.clear then
		for _, one in ipairs(over) do
			studio.paint_tiles({ map = one.map.id, strokes = { together(own, { tile = "." }) } })
			table.insert(cleared, "`" .. one.map.id .. "`")
		end
	end

	local edits = {}
	local function setting(key, value)
		table.insert(edits, {
			edit = "set_setting",
			target = { on = "object", object = bed.id, key = key },
			value = { text = value },
		})
	end
	if bed.water == nil then
		setting("water", "river")
	end
	if not all_wet or shore then
		-- The river's own first, in the order they join, so another river
		-- here can be laid the same way with no tile named.
		-- Its shallow tiles are named apart and stay so.
		local list = table.clone(water.tiles)
		for _, n in ipairs(sorted(if all_wet then others else named_water)) do
			table.insert(list, n)
		end
		setting("water_tiles", table.concat(list, ", "))
	end
	local speed = math.min(FASTEST, set.flow_speed * size)
	local had_course, current = true, speed > 0
	if current then
		-- The current reaches the whole of every tile the line touches.
		local reach = if view == "side" then set.depth * 2 + 4 else math.max(set.width, set.mouth_width) + 3
		local text
		text, had_course = with_course(bed, path, reach * size, speed)
		setting("flow_path", text)
	end
	studio.apply_game_edits({ edits = edits })

	local kept = {}
	for i, at in ipairs(path) do
		kept[i] = { at[1] - bed.corner[1], at[2] - bed.corner[2] }
	end
	studio.write_store({
		key = "last_river",
		value = {
			map = bed.id,
			ground = ground.id,
			path = kept,
			view = view,
			width = set.width,
			mouth_width = set.mouth_width,
			depth = set.depth,
			lays = { water = water, shore = shore },
		},
	})

	local words = string.format("Carved a river %s in `%s`, ", how, ground.id)
	if view == "side" then
		words ..= count_of(set.depth, "tile") .. " deep"
	elseif set.width == set.mouth_width then
		words ..= count_of(set.width, "tile") .. " wide"
	else
		words ..= string.format("%s to %s wide", tiles.short(set.width), count_of(set.mouth_width, "tile"))
	end
	words ..= if current then string.format(", running at %s a second", count_of(set.flow_speed, "tile")) else ", as still water"
	if shore and shores then
		words ..= string.format(", with a shore %s wide", count_of(around, "tile"))
	end
	words ..= "."
	if new then
		words ..= string.format(" `%s` is solid, so its ground is dug out there and the water is on a map of its own, `%s`.", ground.id, bed.id)
	end
	if dropped > 0 then
		words ..= " Where the line climbed, the water stays level."
	end
	-- Its round end past an edge the line stops at is no news.
	local off_at = if river_cells.off_map > 0 then tiles.wetness(bed, path, view).off_at else nil
	if off_at then
		words ..= string.format(" The line leaves the map at %s, and nothing is laid past its edge.", tiles.place(off_at))
	end
	if #cleared > 0 then
		words ..= " Rubbed out what lay over it on " .. table.concat(cleared, ", ") .. "."
	elseif #over > 0 then
		words ..= " " .. tiles.over_words(over) .. " Set `clear` to rub that out."
	end
	words ..= tiles.unread_words(unread)
	if current and not had_course and not new and (bed.water == "river" and bed.flow_speed ~= 0 or (bed.flow_speed or 0) > 0) then
		words ..= " The current now follows this river, so the map's other water is still until it has a course of its own."
	end
	return {
		says = words,
		terrain = ground.id,
		map = bed.id,
		seen_from = view,
		path = path,
		cells = river_cells.cells,
		shores = shores ~= nil,
		over = if #over > 0 and not set.clear then tiles.over_list(over) else nil,
		unread = if #unread > 0 then tiles.unread_list(unread) else nil,
		drawings = if args.arrows then tiles.flow_drawings(path, set, view, size) else nil,
	}
end

-- Calls `visit` with places half a `step` apart over the whole river along
-- `path`: across its width from above, down to its bed from the side. Each
-- comes with a test of whether another place is in the river there.
local function over_river(path, set, view, size, step, visit)
	local points = river.along(path, math.max(step / 2, river.length(path) / MOST_SAMPLES))
	local total = river.length(path)
	local run = 0
	for i, at in ipairs(points) do
		local a, b = points[math.max(1, i - 1)], points[math.min(#points, i + 1)]
		run += if i > 1 then river.apart(a, at) else 0
		-- Across the line, the way it is measured: from its middle to each
		-- bank, or from its surface to its bed.
		local x, y, from, to = 0, -1, 0, set.depth * size
		if view ~= "side" then
			local long = math.max(river.apart(a, b), 1e-9)
			local far = if total > 0 then run / total else 0
			x, y = (b[2] - a[2]) / long, (a[1] - b[1]) / long
			to = (set.width + (set.mouth_width - set.width) * far) / 2 * size
			from = -to
		end
		local function inside(place)
			local across = (place[1] - at[1]) * x + (place[2] - at[2]) * y
			return across >= from and across <= to
		end
		local pieces = math.max(1, math.ceil((to - from) / (step / 2)))
		for piece = 0, pieces do
			local across = from + (to - from) * piece / pieces
			visit({ at[1] + x * across, at[2] + y * across }, inside)
		end
	end
end

-- The other maps with tiles on the river that hide it or stand in its way:
-- solid ones, and those on a higher layer. Each with where it first does and
-- at how many of its tiles. Then those that may but can't be read: turned
-- ones, and where the river runs over one that makes its own caves.
function tiles.over(maps, bed, ground, path, set, view)
	local out, unread = {}, {}
	for _, map in ipairs(maps) do
		if map.id ~= bed.id and map.id ~= ground.id and (map.solid or map.layer > bed.layer) then
			local ok, read = false, nil
			if not map.turned then
				ok, read = pcall(studio.read_tiles, { map = map.id })
			end
			if not ok then
				table.insert(unread, { map = map, why = if map.turned then "is turned" else "can't be read" })
				continue
			end
			local lines = string.split(read.tiles, "/")
			local first, seen, count, on = nil, {}, 0, false
			over_river(path, set, view, bed.size, math.min(bed.size, map.size), function(place, inside)
				local column = math.floor((place[1] - map.corner[1]) / map.size)
				local row = math.floor((map.corner[2] - place[2]) / map.size)
				if column < 0 or row < 0 or column >= read.columns or row >= read.rows then
					return
				end
				on = true
				local name = row * read.columns + column
				local tile = string.sub(lines[row + 1] or "", column + 1, column + 1)
				if seen[name] or tile == "" or tile == "." then
					return
				end
				-- The tile's middle is in the river, as a painted one's is.
				local middle = { map.corner[1] + (column + 0.5) * map.size, map.corner[2] - (row + 0.5) * map.size }
				if inside(middle) then
					seen[name] = true
					count += 1
					first = first or middle
				end
			end)
			if first then
				table.insert(out, { map = map, at = first, count = count })
			end
			if read.caves and on then
				table.insert(unread, { map = map, why = "makes its own caves as the game starts" })
			end
		end
	end
	return out, unread
end

-- The ids of the maps that couldn't be looked at.
function tiles.unread_list(unread)
	local out = {}
	for i, one in ipairs(unread) do
		out[i] = one.map.id
	end
	return out
end

-- The same in a sentence, or nothing.
function tiles.unread_words(unread)
	local parts = {}
	for _, one in ipairs(unread) do
		table.insert(parts, string.format("`%s` %s", one.map.id, one.why))
	end
	if #parts == 0 then
		return ""
	end
	return " " .. table.concat(parts, " and ") .. ", so look in the game that nothing there is in the river's way."
end

-- What lies over a river, in a sentence.
function tiles.over_words(over)
	local parts = {}
	for _, one in ipairs(over) do
		table.insert(parts, string.format("`%s` has %s", one.map.id, count_of(one.count, "tile")))
	end
	return table.concat(parts, " and ") .. " over it, first at " .. tiles.place(over[1].at) .. "."
end

-- The same as data.
function tiles.over_list(over)
	local out = {}
	for _, one in ipairs(over) do
		table.insert(out, { map = one.map.id, at = one.at, tiles = one.count, solid = one.map.solid })
	end
	return out
end

-- The river River Tools laid last, where its map lies now: its map, its
-- path and what it was laid with. Nil when there is none, or its map went.
function tiles.last(maps)
	local last = studio.read_store({ key = "last_river" })
	if type(last) ~= "table" or type(last.path) ~= "table" or last.map == nil then
		return nil
	end
	local map = by_id(maps, last.map)
	if not map then
		return nil
	end
	local path = {}
	for i, at in ipairs(last.path) do
		path[i] = { at[1] + map.corner[1], at[2] + map.corner[2] }
	end
	return { map = map, ground = by_id(maps, last.ground) or map, path = path, set = last, view = last.view }
end

-- Where the middle of the river along `path` is water in `map`: `points`
-- along it, how many are water (`count`) and on the map (`on`), the first
-- place off it (`off_at`), and each dry stretch (`gaps`): where it starts
-- and ends and how many tiles long it is.
function tiles.wetness(map, path, view)
	local points = lowered(along(path, map.size), view, map.size / 2)
	local named = tiles.water_of(map)
	-- A place on the edge between two tiles is wet when either is, so each
	-- is read a hair either side.
	local hair = map.size / 100
	local both = {}
	for _, at in ipairs(points) do
		table.insert(both, { at[1] + hair, at[2] + hair })
	end
	for _, at in ipairs(points) do
		table.insert(both, { at[1] - hair, at[2] - hair })
	end
	local read = tiles.read(map, both)
	local function is_wet(cell)
		return cell.tile ~= nil and (named == nil or named[cell.tile] == true)
	end
	local wet, count, on = {}, 0, 0
	local gaps, open = {}, nil
	local before
	local off_at
	for i = 1, #points do
		local cell, other = read.cells[i], read.cells[#points + i]
		local here = on_map(read, cell) or on_map(read, other)
		wet[i] = is_wet(cell) or is_wet(other)
		count += if wet[i] then 1 else 0
		on += if here then 1 else 0
		off_at = off_at or (if here then nil else points[i])
		if wet[i] or not here then
			open = nil
		else
			local name = cell.column .. " " .. cell.row
			if not open then
				open = { from = points[i], cells = 0 }
				table.insert(gaps, open)
				before = nil
			end
			open.to = points[i]
			open.cells += if name ~= before then 1 else 0
			before = name
		end
	end
	return { points = points, count = count, on = on, off_at = off_at, gaps = gaps }
end

-- Checks a river's line in a 2D game: the one given, drawn or laid last.
-- Answers its words and findings, and where it lies.
function tiles.check(input)
	local args = input.arguments or {}
	local set = tiles.settings(input)
	local maps = tiles.maps()
	local last = tiles.last(maps)
	local smallest = math.huge
	for _, map in ipairs(maps) do
		smallest = math.min(smallest, map.size)
	end
	local path, from = tiles.path(args, if #maps > 0 then smallest / 2 else 0.5)
	from = if from == "along the path given" then "the path given" else "the line drawn"
	local laid_before = path == nil and last ~= nil
	if laid_before then
		path = last.path
		from = "the river last carved"
	end
	if path == nil then
		return {
			status = "info",
			title = "No river to check yet",
			more = "Draw one on the preview, or carve a river first.",
			answer = { says = "Give a path, draw one, or carve a river first: there is no river to check yet.", findings = {} },
		}
	end
	local ground = if laid_before then last.ground else tiles.ground(input, maps, path, set)
	maps = beside(maps, ground)
	local view = if laid_before then last.view else tiles.view(set, ground)
	local bed = if laid_before then last.map else ground
	local size = bed.size
	-- As wide and as deep as it was laid.
	set = if laid_before then last.set else set
	local depth = set.depth
	local total = river.length(path)
	local findings = {}
	local function finding(rule, at, message)
		table.insert(findings, { rule = rule, at = at, place = tiles.place(at), message = message })
	end

	local wetness = tiles.wetness(bed, path, view)
	if wetness.on == 0 then
		local says = "The river's line lies off `" .. bed.id .. "`: give it as x and y places on the map."
		return { status = "warning", title = "The river lies off the map", more = says, answer = { says = says, findings = {}, path = path } }
	end
	if wetness.off_at then
		finding("off_map", wetness.off_at, string.format("The line leaves `%s` at %s, and nothing is laid past its edge.", bed.id, tiles.place(wetness.off_at)))
	end
	if laid_before then
		for _, gap in ipairs(wetness.gaps) do
			finding("dry", gap.from, string.format("It is dry for %s from %s to %s.", count_of(gap.cells, "tile"), tiles.place(gap.from), tiles.place(gap.to)))
		end
	end
	local over, unread = tiles.over(maps, bed, ground, path, set, view)
	for _, one in ipairs(over) do
		local message = if one.map.solid
			then "`%s` is solid and has %s in its way, first at %s."
			else "`%s` hides it with %s, first at %s."
		finding(if one.map.solid then "blocked" else "hidden", one.at, string.format(message, one.map.id, count_of(one.count, "tile"), tiles.place(one.at)))
	end
	if view == "side" then
		tiles.check_side(path, ground, depth, finding)
	end

	local title = "Nothing is in its way"
	if #findings > 0 then
		title = string.format("%d %s to look at", #findings, if #findings == 1 then "place" else "places")
	end
	local summary = string.format("Checked %s on `%s`, seen from %s: %s long.", from, bed.id, if view == "side" then "the side" else "above", count_of(math.floor(total / size + 0.5), "tile"))
	local words = summary
	if #findings == 0 then
		words ..= " Nothing is in its way."
	end
	summary ..= tiles.unread_words(unread)
	for i, one in ipairs(findings) do
		if i > 4 then
			words ..= string.format(" And %d more.", #findings - 4)
			break
		end
		words ..= " " .. one.message
	end
	words ..= tiles.unread_words(unread)
	return {
		status = if #findings == 0 then "success" else "warning",
		title = title,
		more = summary,
		findings = findings,
		answer = {
			says = words,
			summary = title .. ". " .. summary,
			findings = findings,
			path = path,
			length = total,
			map = bed.id,
			seen_from = view,
			unread = if #unread > 0 then tiles.unread_list(unread) else nil,
		},
	}
end

-- What only water seen from the side can get wrong: a line that climbs, and
-- ground that doesn't hold the water at its ends or under it.
function tiles.check_side(path, ground, depth, finding)
	local size = ground.size
	local heights = {}
	for i, at in ipairs(path) do
		heights[i] = at[2]
	end
	for _, climb in ipairs(river.climbs(heights, size * 0.5)) do
		finding("runs_uphill", path[climb.from], string.format("It climbs %s from %s. Water stays level, so the ground there is dug as deep as the lowest place before it.", count_of(climb.rise / size, "tile"), tiles.place(path[climb.from])))
	end
	local surface = falling(path)
	local first, last_point = surface[1], surface[#surface]
	local way = if last_point[1] >= first[1] then 1 else -1
	-- Just past each end, just under the surface, and one tile under the bed.
	local ends = {
		{ first[1] - way * size, first[2] - size / 2 },
		{ last_point[1] + way * size, last_point[2] - size / 2 },
	}
	local read = tiles.read(ground, ends)
	for i, cell in ipairs(read.cells) do
		if on_map(read, cell) and not cell.tile then
			finding("spills", if i == 1 then first else last_point, string.format("Nothing holds its water in at %s: put ground beside it, or run it on to a bank.", tiles.place(if i == 1 then first else last_point)))
		end
	end
	local under = {}
	for i, at in ipairs(along(surface, size)) do
		under[i] = { at[1], at[2] - (depth + 0.5) * size }
	end
	read = tiles.read(ground, under)
	local start, count, before = nil, 0, nil
	for i, cell in ipairs(read.cells) do
		if on_map(read, cell) and not cell.tile then
			start = start or under[i]
			count += if cell.column ~= before then 1 else 0
			before = cell.column
		end
	end
	if start then
		finding("spills", start, string.format("Its bed has no ground under it for %s, first at %s.", count_of(count, "tile"), tiles.place(start)))
	end
end

-- A dry stretch this many tiles long or shorter is taken for a bridge, a
-- ford or stepping stones.
local CROSSING = 4

-- The most places the check after a change names, as many as it may.
local MOST_FINDINGS = 8

-- After a change to a 2D game: where the river laid last no longer runs.
-- One mostly gone was taken back, so there is nothing to say of it.
function tiles.still_runs()
	local last = tiles.last(tiles.maps())
	if not last or last.map.turned then
		return {}
	end
	local wetness = tiles.wetness(last.map, last.path, last.view)
	if wetness.count < #wetness.points / 3 then
		return {}
	end
	local findings = {}
	for _, gap in ipairs(wetness.gaps) do
		if gap.cells > CROSSING and #findings < MOST_FINDINGS then
			table.insert(findings, {
				rule = "river_runs_dry",
				cause = string.format("The river laid in %s now has no water for %s, from %s to %s.", last.map.id, count_of(gap.cells, "tile"), tiles.place(gap.from), tiles.place(gap.to)),
				suggestion = "Undo what painted over it, put a bridge on a tile map of its own above the water, or lay the river again round it.",
			})
		end
	end
	return findings
end

-- The colours of a river's line, its banks and its words.
local WATER, BANK, WORDS = "#3fa7ffff", "#e8c98acc", "#ffffffff"

-- The river's middle, its banks or its bed, and the way it runs, over the
-- picture: `points` with `half(i)` the river's half width at each.
local function outline(points, half, view, depth)
	local drawings = {}
	local function draw(kind, a, b, colour)
		table.insert(drawings, { kind = kind, from = { a[1], a[2], 0 }, to = { b[1], b[2], 0 }, colour = colour })
	end
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local dx, dy = b[1] - a[1], b[2] - a[2]
		local long = math.sqrt(dx * dx + dy * dy)
		if long > 0 then
			draw(if i == #points - 1 then "arrow" else "line", a, b, WATER)
			if view == "side" then
				draw("line", { a[1], a[2] - depth }, { b[1], b[2] - depth }, BANK)
			else
				local sx, sy = -dy / long, dx / long
				for _, side in ipairs({ -1, 1 }) do
					draw(
						"line",
						{ a[1] + side * sx * half(i), a[2] + side * sy * half(i) },
						{ b[1] + side * sx * half(i + 1), b[2] + side * sy * half(i + 1) },
						BANK
					)
				end
			end
		end
	end
	return drawings
end

-- What the River brush shows while the person drags over a 2D game: the
-- river's middle, its banks or its bed, the way it runs and its size.
function tiles.preview_drawings(pointer, set)
	local stroke = river.last_stroke(pointer)
	if not stroke then
		return {}
	end
	local points = {}
	local count = #stroke.points
	local keep = math.min(count, river.MOST_PREVIEW_LINES + 1)
	for i = 1, keep do
		local at = stroke.points[1 + math.floor((i - 1) * (count - 1) / math.max(1, keep - 1) + 0.5)]
		points[i] = { at[1], at[2] }
	end
	local maps = tiles.maps()
	local ok, ground = pcall(tiles.ground, { arguments = { pointer = pointer } }, maps, points, set, true)
	if not ok then
		return outline(points, function()
			return 0
		end, "above", 0)
	end
	local view, size = tiles.view(set, ground), ground.size
	if view == "side" then
		points = falling(points)
	end
	local drawings = outline(points, function(i)
		local far = (i - 1) / math.max(1, #points - 1)
		return (set.width + (set.mouth_width - set.width) * far) / 2 * size
	end, view, set.depth * size)
	local words = if view == "side"
		then "River " .. count_of(set.depth, "tile") .. " deep"
		elseif set.width == set.mouth_width then "River " .. count_of(set.width, "tile") .. " wide"
		else string.format("River %s to %s wide", tiles.short(set.width), count_of(set.mouth_width, "tile"))
	table.insert(drawings, { kind = "label", at = { points[1][1], points[1][2] + size, 0 }, text = words, colour = WORDS })
	return drawings
end

-- Which way a river along `path` runs: an arrow every little way down its
-- middle, and where it rises and ends.
function tiles.flow_drawings(path, set, view, size)
	local step = math.max(size * 1.5, river.length(path) / 40)
	local points = lowered(river.along(path, step), view, size / 2)
	local drawings = {}
	-- Every arrow stops short of the next, so each is seen on its own.
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		if river.apart(a, b) > 0.01 * size then
			table.insert(drawings, {
				kind = "arrow",
				from = { a[1], a[2], 0 },
				to = { a[1] + (b[1] - a[1]) * 0.75, a[2] + (b[2] - a[2]) * 0.75, 0 },
				colour = WATER,
			})
		end
	end
	for _, ending in ipairs({ { "Spring", points[1] }, { "Mouth", points[#points] } }) do
		local at = ending[2]
		table.insert(drawings, { kind = "label", at = { at[1], at[2] + size, 0 }, text = ending[1], colour = WORDS })
	end
	return drawings
end

return tiles
