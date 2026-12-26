-- The one file that knows Cashel: it reads a game's crowds, people, roads
-- and ground into the plain data of the `core` folder, and writes that
-- data back as edits of the game. Another engine needs only its own copy
-- of this file.
--
-- Everything outside it is in metres over the ground: across, up and
-- towards the viewer, turned left from facing away. A flat game's tiles are
-- made that on the way in and back into tiles on the way out: up the
-- picture is away over the ground in one seen from above, and up in one
-- seen from the side. A metre is a tile there.

local days = require("../core/days")
local kinds = require("../core/kinds")
local paint = require("../core/paint")
local people_sheet = require("./people_sheet")
local say = require("../core/say")
local town = require("../core/town")

local game = {}

-- The popup panel the tools keep the chosen crowd in.
game.PANEL = "crowds"

-- How the ids of the people this plugin makes start.
game.PERSON = "crowd-person-"

-- A game part of this plugin as a game names it.
local function part_of(name)
	return "cashel.living_crowds." .. name
end

-- What a crowd's plain data is called in a game's settings, and the kind
-- of value each is. `size`, `looks` and the rest that are more than one
-- word or number are written and read below.
local SETTINGS = {
	place = { "crowd", "text" },
	people = { "crowd_people", "int" },
	pace = { "crowd_pace", "number" },
	together = { "crowd_together", "number" },
	standing = { "crowd_standing", "number" },
	busy = { "crowd_busy", "number" },
	sizes = { "crowd_sizes", "number" },
	act = { "crowd_act", "text" },
	seat = { "crowd_seat", "number" },
	row = { "crowd_row", "number" },
	loose = { "crowd_loose", "number" },
	width = { "crowd_width", "number" },
	round = { "crowd_loop", "bool" },
	share = { "crowd_share", "number" },
	noise = { "crowd_on_noise", "text" },
	watches = { "crowd_watches", "object" },
	gives_way = { "crowd_gives_way", "bool" },
}

-- What an unset setting means, as the engine takes it.
local UNLESS_SET = {
	people = 100,
	pace = 1.4,
	together = 0.3,
	standing = 0.3,
	busy = 0.5,
	sizes = 0.08,
	seat = 0.6,
	row = 0.9,
	loose = 0,
	width = 3,
	round = false,
	share = 0.3,
	noise = "none",
	gives_way = true,
}

-- Which fields each of the two readings asks for: a row holds sixteen, and
-- the painted dabs, which can be long, are read one crowd at a time.
local FIELDS = {
	{ "crowd", "crowd_people", "crowd_size", "crowd_looks", "crowd_tints", "crowd_hours", "crowd_width", "crowd_loop", "crowd_seat", "crowd_row", "crowd_loose", "crowd_act", "crowd_on_noise", "crowd_watches" },
	{ "crowd_pace", "crowd_together", "crowd_standing", "crowd_busy", "crowd_sizes", "crowd_clips", "crowd_share", "crowd_gives_way" },
}

-- A setting's value without the word that says its kind.
local function bare(value)
	if type(value) ~= "table" then
		return value
	end
	for _, kind in ipairs({ "text", "int", "number", "bool", "vector3", "vector", "object", "colour", "asset", "material" }) do
		if value[kind] ~= nil then
			return value[kind]
		end
	end
	return value
end

-- How the game is seen once that is asked: "above", "side", or false for a
-- 3D one.
local seen

-- How a flat game is seen, "above" or "side", or nil in a 3D one. It is seen
-- from above when nothing falls in it or it has roads, as the engine says.
function game.flat()
	if seen == nil then
		seen = false
		local file = studio.read_game_file({ path = "game.json", limit = 40 })
		-- A game that says nothing is flat.
		if (string.match(file.content or "", '"space"%s*:%s*"(%w+)"') or "2d") ~= "3d" then
			local function first(condition, fields)
				return studio.query_objects({ settings = { condition }, fields = fields, limit = 1 }).objects[1]
			end
			local world = first("world = true", { "gravity" })
			local pull = world and world.fields and bare(world.fields.gravity)
			local floats = type(pull) == "table" and pull[1] == 0 and pull[2] == 0
			seen = if floats or first("road", {}) then "above" else "side"
		end
	end
	return seen or nil
end

-- What the game counts its distances in.
function game.unit()
	return if game.flat() then "tiles" else "metres"
end

-- A place of a flat game as one over the ground, and one over the ground as
-- the game has it: [x, y] in a flat one.
local function to_ground(at)
	local how = game.flat()
	if how == "above" then
		return { at[1], 0, 0 - at[2] }
	elseif how == "side" then
		return { at[1], at[2], 0 }
	end
	return at
end

function game.told(at)
	local how = game.flat()
	if how == "above" then
		return { at[1], 0 - at[3] }
	elseif how == "side" then
		return { at[1], at[2] }
	end
	return at
end

-- Where a place lies in the picture, as ground for a view to look down on.
-- It is the same place but in a game seen from the side, whose picture
-- stands up: there up the picture is away over the ground.
function game.laid(at)
	return if game.flat() == "side" then { at[1], 0, 0 - at[2] } else at
end

-- The place that lies at `at` in the picture: the other way round.
function game.stood(at)
	return if game.flat() == "side" then { at[1], 0 - at[3], 0 } else at
end

-- A crowd as its place lies in the picture.
function game.pictured(crowd)
	if game.flat() ~= "side" then
		return crowd
	end
	local seen_so = table.clone(crowd)
	seen_so.at = game.laid(crowd.at)
	if crowd.place == "area" then
		-- Its people stand along the foot of it.
		seen_so.at[3] -= crowd.size[3] / 2
	end
	seen_so.points = {}
	for i, point in ipairs(crowd.points) do
		seen_so.points[i] = game.laid(point)
	end
	return seen_so
end

-- How far round what it shows a view of the game goes, where one of a 3D
-- game goes `metres`: a flat game's places are about half as big, for people
-- `unit` times as tall as real ones.
function game.view_reach(metres, unit)
	return if game.flat() then metres / 2 * (unit or 1) else metres
end

-- How far up a street seen from the side `look` goes: people stand on the
-- ground there, so what is over it is worth more of the picture than what
-- is under it. As much as leaves all it looks at in the picture, about 16
-- wide to 9 high.
local function raised(look)
	if game.flat() ~= "side" then
		return 0
	elseif look.radius then
		return look.radius * 0.4
	end
	local wide, high = look.max[1] - look.min[1], look.max[3] - look.min[3]
	return math.max(wide * 9 / 16 - high, 0) * 0.3
end

-- What a view shows (see core/view) as this game's stage takes it. A flat
-- one's points are `[x, y, 0]`: only names float, over what they name.
function game.staged(seen)
	if seen == nil or not game.flat() then
		return seen
	end
	local function flat(at, up)
		return at and { at[1], (up or 0) - at[3], 0 }
	end
	local look, drawings, up = seen.look, {}, raised(seen.look)
	for _, drawing in ipairs(seen.drawings or {}) do
		local own = table.clone(drawing)
		own.at = flat(drawing.at, if drawing.kind == "label" then drawing.at[2] else 0)
		own.from, own.to = flat(drawing.from), flat(drawing.to)
		table.insert(drawings, own)
	end
	return {
		look = {
			at = flat(look.at, up),
			radius = look.radius,
			-- Up the picture is the other way round.
			min = look.min and { look.min[1], up - look.max[3], 0 },
			max = look.max and { look.max[1], up - look.min[3], 0 },
		},
		drawings = drawings,
		unnamed = seen.unnamed,
	}
end

-- Every object that matches, or about `query.most` of them, with `fields`'
-- values bare. What the game was when the first page was read is what
-- every page is.
local function objects(query, fields)
	local found = {}
	local cursor
	local flat = game.flat()
	if flat then
		fields = table.clone(fields)
		table.insert(fields, "size")
	end
	for _ = 1, 200 do
		local page = studio.query_objects({
			settings = query.settings,
			under = query.under,
			name = query.name,
			fields = fields,
			limit = query.limit or 40,
			cursor = cursor,
		})
		for _, row in ipairs(page.objects) do
			local values = {}
			for key, value in pairs(row.fields or {}) do
				values[key] = bare(value)
			end
			row.values = values
			if flat then
				local size = values.size or { 1, 1 }
				row.position = to_ground(row.position)
				row.rotation = { 0, row.rotation[3] or 0, 0 }
				-- How wide and how high its picture is, laid on the ground.
				row.scale = { size[1], 0, size[2] }
			end
			table.insert(found, row)
		end
		cursor = page.next
		if cursor == nil or query.limit or #found >= (query.most or math.huge) then
			break
		end
	end
	return found
end

local function split(text)
	local parts = {}
	for entry in string.gmatch(text or "", "[^,]+") do
		entry = string.match(entry, "^%s*(.-)%s*$")
		if entry ~= "" then
			table.insert(parts, entry)
		end
	end
	return parts
end

local function read_looks(text)
	local looks = {}
	for _, entry in ipairs(split(text)) do
		local id, share = string.match(entry, "^(%S+)%s*(%S*)$")
		if id then
			table.insert(looks, { id = id, share = tonumber(share) or 1 })
		end
	end
	return looks
end

local function write_looks(looks)
	local parts = {}
	for _, look in ipairs(looks) do
		table.insert(parts, look.id .. " " .. days.short(look.share or 1, 2))
	end
	return table.concat(parts, ", ")
end

-- Degrees turned left from -z, whichever way three turns say it.
local function heading(rotation)
	local x, y, z = rotation[1] or 0, rotation[2] or 0, rotation[3] or 0
	if math.abs(math.abs(x) - 180) < 1 and math.abs(math.abs(z) - 180) < 1 then
		return 180 - y
	end
	return y
end

game.heading = heading

-- Who a crowd may be made of: every template that isn't a vehicle or one
-- of its parts, the people this plugin made and characters first.
function game.templates()
	local found = {}
	for i, row in ipairs(objects({ settings = { "template = true" } }, { "character_variety", "vehicle", "animation", "sprite_frames" })) do
		local made = string.sub(row.id, 1, #game.PERSON) == game.PERSON
		if row.values.vehicle == nil or row.values.vehicle == "none" then
			table.insert(found, {
				id = row.id,
				name = row.name,
				varied = row.values.character_variety ~= nil,
				rank = (if made or row.values.character_variety or row.values.animation or row.values.sprite_frames then 0 else 1000) + i,
			})
		end
	end
	table.sort(found, function(a, b)
		return a.rank < b.rank
	end)
	return found
end

-- How big a crowd's place is when it doesn't say, as the engine takes it.
local PLACES = {
	whole = { stand = { 20, 5, 10 }, area = { 40, 0, 40 } },
	above = { stand = { 10, 0, 4 }, area = { 20, 0, 20 } },
	side = { stand = { 10, 0, 4 }, area = { 20, 0, 3 } },
}

-- How high the middle of a flat game's object is over its feet, the way
-- the engine draws a crowd: at the picture's foot from the side, and from
-- above in the middle of the lowest square of it.
function game.lift(row)
	local wide, high = math.abs(row.scale[1]), math.abs(row.scale[3])
	return if game.flat() == "side" then high / 2 else math.max(0, (high - wide) / 2)
end

-- What the animations somebody stands still in may be named for looking
-- right, up, left and down.
local STILL = {
	{ "idle_right", "idle_side" },
	{ "idle_up", "idle_back" },
	{ "idle_left" },
	{ "idle_down", "idle_front" },
}

-- The animations the pictures of the object `id` stand still in, looking
-- right, up, left and down, - for one they haven't. Nil when they have none,
-- or more of them than one answer holds.
function game.stands(id)
	local read, row = pcall(game.object, id, { "sprite_animations" })
	local said = if read and row then row.values.sprite_animations or "" else ""
	local names = {}
	for _, word in ipairs({ "key", "name" }) do
		for name in string.gmatch(said, '"' .. word .. '"%s*:%s*"([%w_]+)"') do
			names[name] = true
		end
	end
	local found, any = {}, false
	for i, ways in ipairs(STILL) do
		found[i] = "-"
		for _, name in ipairs(ways) do
			if found[i] == "-" and names[name] then
				found[i], any = name, true
			end
		end
	end
	return if any then table.concat(found, " ") else nil
end

-- How far apart people sit and stand in a flat game that doesn't say, as
-- shares of how wide and how high the biggest of them is.
local SEATED = { 0.9, 0.55 }

-- How wide and how high each look asked about is, by its id: many crowds
-- wear the same.
local sizes = {}

-- How far apart the people who look like `looks` sit and stand in a flat
-- game, and how high the highest is.
function game.apart(looks)
	local wide, high = 0, 0
	for _, look in ipairs(looks) do
		if sizes[look.id] == nil then
			local row = game.object(look.id)
			sizes[look.id] = if row then { math.abs(row.scale[1]), math.abs(row.scale[3]) } else { 0, 0 }
		end
		wide, high = math.max(wide, sizes[look.id][1]), math.max(high, sizes[look.id][2])
	end
	return math.max(wide * SEATED[1], 0.3), math.max(high * SEATED[2], 0.3), high
end

-- How many times as tall as a real person somebody `tall` is.
local function times_real(tall)
	return math.max(1, tall / people_sheet.GROWN)
end

-- Every crowd in the game as plain data with its route's points, the same
-- by id, and the things people stop at.
function game.crowds()
	local flat = game.flat()
	local rows = objects({ settings = { "crowd" } }, FIELDS[1])
	local more = {}
	for _, row in ipairs(objects({ settings = { "crowd" } }, FIELDS[2])) do
		more[row.id] = row.values
	end
	local crowds, by_id = {}, {}
	for _, row in ipairs(rows) do
		local values = row.values
		for key, value in pairs(more[row.id] or {}) do
			values[key] = value
		end
		if values.crowd == "streets" or values.crowd == "area" or values.crowd == "route" or values.crowd == "stand" then
			local size = values.crowd_size
			if flat and size then
				size = { size[1], 0, size[2] }
			end
			local crowd = {
				id = row.id,
				name = row.name,
				parent = row.parent,
				at = row.position,
				turn = heading(row.rotation) + (if flat and values.crowd == "stand" then 180 else 0),
				looks = read_looks(values.crowd_looks),
				tints = split(values.crowd_tints),
				hours = days.read(values.crowd_hours),
				clips = values.crowd_clips,
				size = size or PLACES[flat or "whole"][values.crowd],
				points = {},
				-- Where a flat picture shows people one over another, how
				-- deep they stand.
				deep = if flat == "side" then kinds.DEEP else nil,
			}
			if flat then
				local seat, back, tall = game.apart(crowd.looks)
				crowd.unit = times_real(tall)
				if values.crowd == "stand" then
					crowd.seat, crowd.row = seat, back
				end
				if values.crowd == "stand" and flat == "side" then
					crowd.turn = 180
				end
			end
			for key, setting in pairs(SETTINGS) do
				local value = values[setting[1]]
				if value == nil then
					value = if crowd[key] ~= nil then crowd[key] else UNLESS_SET[key]
				end
				crowd[key] = value
			end
			table.insert(crowds, crowd)
			by_id[row.id] = crowd
		end
	end
	local stops = {}
	for _, row in ipairs(rows) do
		local holder = row.parent and row.parent.kind == "object" and by_id[row.parent.id]
		if row.values.crowd == "point" and holder then
			table.insert(holder.points, row.position)
		elseif row.values.crowd == "stop" then
			table.insert(stops, { id = row.id, name = row.name, at = row.position })
		end
	end
	return crowds, by_id, stops
end

-- The painted dabs of one crowd.
function game.dabs(id)
	local row = game.object(id, { "crowd_paint" })
	local dabs = if row then paint.read(row.values.crowd_paint) else {}
	return if game.flat() then paint.turned_over(dabs) else dabs
end

-- One object by its id, or nil.
function game.object(id, fields)
	if id == nil then
		return nil
	end
	for _, row in ipairs(objects({ name = id }, fields or {})) do
		if row.id == id then
			return row
		end
	end
	return nil
end

-- The most people a game can be set to draw at once.
game.MOST_DRAWN = 32768

-- What the game's world says: the hour it starts at and how many people it
-- draws at most.
function game.world()
	local row = objects({ settings = { "world = true" }, limit = 1 }, { "clock_time", "day_length", "crowd_figures", "crowd_distance", "pixel_camera" })[1]
	local values = row and row.values or {}
	local flat = game.flat() == nil and #objects({ settings = { 'camera_type = "orthographic"' }, limit = 1 }, {}) > 0
	return {
		id = row and row.id,
		scene = row and row.parent and row.parent.kind == "scene" and row.parent.id,
		hour = values.clock_time or 12,
		-- Minutes of play a day takes: 0 with the clock standing still, nil
		-- in a game with no world to keep the time on.
		day = row and (values.day_length or 0) or nil,
		figures = values.crowd_figures or 10000,
		-- How many of its own pixels a tile of a pixel art game is, 0 in any
		-- other.
		dots = values.pixel_camera or 0,
		-- The most a flat camera ever shows, nil in a game with none.
		flat = if flat then 800 else nil,
		-- How far away they are drawn. A flat game draws whoever is in its
		-- picture.
		distance = if game.flat() then nil else values.crowd_distance or 400,
	}
end

-- The scene new things go in: the one `near` is in, else the world's, else
-- the first.
function game.scene(near)
	local row = near
	for _ = 1, 32 do
		if row == nil or row.parent == nil then
			break
		end
		if row.parent.kind == "scene" then
			return row.parent.id
		end
		row = game.object(row.parent.id)
	end
	local world = game.world()
	if world.scene then
		return world.scene
	end
	local scenes = studio.read_game({}).scenes
	local first = scenes and scenes[1] and scenes[1].id
	if first == nil then
		error("The game has no scene yet. Make one first, then fill it with people.", 0)
	end
	return first
end

-- Whether the game has a road object of one of these kinds.
local function has_road(kinds_of)
	for _, kind in ipairs(kinds_of) do
		if #objects({ settings = { 'road = "' .. kind .. '"' }, limit = 1 }, {}) > 0 then
			return true
		end
	end
	return false
end

-- Whether the game has roads with pavements people can walk.
function game.has_roads()
	return has_road({ "road", "network" })
end

-- Whether it has anything cars can drive: a road, or lanes laid by hand.
function game.has_lanes()
	return has_road({ "road", "network", "lane" })
end

-- Whether `name` or an id has `word` as a word of its own, one or many:
-- "house" is in "Old House", "house-3" and "Houses", not in "Lighthouse".
-- Also answers whether it stands there as many.
local function says_word(name, word)
	name = string.lower(name)
	local from = 1
	while true do
		local start, stop = string.find(name, word, from, true)
		if start == nil then
			return false, false
		end
		local before = if start == 1 then "" else string.sub(name, start - 1, start - 1)
		local after = string.match(name, "^%a*", stop + 1)
		if not string.match(before, "%a") and (after == "" or after == "s" or after == "es") then
			return true, after ~= ""
		end
		from = stop + 1
	end
end

-- What somebody typed to find places by, as lower-case words: "House, inn".
function game.words(text)
	local words = {}
	for _, word in ipairs(split(text)) do
		if not table.find(words, string.lower(word)) then
			table.insert(words, string.lower(word))
		end
	end
	return words
end

-- The things in the game whose names say one of `words`, or whose id is
-- one, except those whose ids are in `leave`, in lower case: a house counts once, not again for each
-- door and window it holds, and a holder called Houses isn't a house.
-- `known` keeps what was looked up from one call to the next.
function game.places(words, leave, known)
	local matched, order = {}, {}
	for _, word in ipairs(words) do
		for _, row in ipairs(objects({ name = word, most = 2000 }, { "template", "crowd", "road", "light" })) do
			local values = row.values
			local named, many = says_word(row.name, word)
			local by_id, many_ids = says_word(row.id, word)
			known[row.id] = row
			if string.lower(row.id) == word then
				matched[row.id] = matched[row.id] or { row = row, only = true }
			elseif (named or by_id) and (values.crowd == nil or values.crowd == "stop") and values.road == nil and values.light == nil then
				matched[row.id] = matched[row.id] or { row = row, many = if named then many else many_ids }
			else
				continue
			end
			if not table.find(order, row.id) then
				table.insert(order, row.id)
			end
		end
	end
	-- What a thing is inside of, first to last, as far as it is worth
	-- looking up.
	local lookups = 0
	local function holders(row)
		local list = {}
		for _ = 1, 8 do
			local parent = row.parent
			if parent == nil or parent.kind ~= "object" then
				break
			end
			if known[parent.id] == nil and lookups < 60 then
				lookups += 1
				known[parent.id] = game.object(parent.id, { "template" }) or false
			end
			row = known[parent.id]
			if not row then
				break
			end
			table.insert(list, row)
		end
		return list
	end
	local holds = {}
	local inside = {}
	for _, id in ipairs(order) do
		local list = holders(matched[id].row)
		inside[id] = list
		for _, holder in ipairs(list) do
			holds[holder.id] = true
		end
	end
	local places = {}
	for _, id in ipairs(order) do
		local one = matched[id]
		local ok = one.only or (not (one.many and holds[id]) and one.row.values.template ~= true)
		for _, holder in ipairs(inside[id]) do
			local above = matched[holder.id]
			if holder.values.template == true or (above and not above.many and not one.only) then
				ok = false
			end
		end
		if ok and not leave[string.lower(id)] then
			table.insert(places, { id = id, name = one.row.name, at = one.row.position })
		end
	end
	return places
end

-- The things people can eat at: those `found`, and any the game already
-- says somebody eats at. Each says whether it still `needs` a meal to
-- offer, and one that offers only something else is left out.
function game.eateries(found, leave)
	local places, has = {}, {}
	for _, row in ipairs(objects({ settings = { "offers" }, most = 2000 }, { "offers" })) do
		has[row.id] = true
		if string.find(row.values.offers or "", town.MEAL, 1, true) and not leave[string.lower(row.id)] then
			table.insert(places, { id = row.id, name = row.name, at = row.position })
		end
	end
	for _, place in ipairs(found) do
		if not has[place.id] then
			place.needs = true
			table.insert(places, place)
		end
	end
	return places
end

-- Why a game can't have traffic, in words, or nil when it can.
function game.no_traffic()
	return if game.flat() then "Cars with drivers of their own need a 3D game." else nil
end

-- Why a game can't have a town, in words, or nil when it can.
function game.no_town()
	return if game.flat() then "People with homes, jobs and names of their own live in 3D games. In a 2D one, fill the place with a crowd under Place: it keeps daily hours too." else nil
end

-- How a town's groups are named in the game.
local function group_id(n)
	return "townspeople-" .. n
end

-- What the game calls each role a place has in people's lives. They say
-- it of themselves, as in "My haunt is the tavern."
local ROLES = { home = "home", work = "work", out = "haunt" }

-- The town this plugin made, or nil: how many people and groups it has,
-- and the ids of its people's looks and places by role.
function game.town()
	local found
	for n = 1, town.MOST_GROUPS do
		local ok, file = pcall(studio.read_game_file, { path = "game.json", part = "ai_players/" .. group_id(n) })
		if not ok then
			break
		end
		found = found or { people = 0, groups = 0, places = {}, objects = {} }
		found.people += tonumber(string.match(file.content, '"count"%s*:%s*(%d+)')) or 0
		found.groups = n
		found.objects[n] = string.match(file.content, '"object"%s*:%s*"([^"]+)"')
		if n == 1 then
			local function list(key)
				local ids = {}
				local text = string.match(file.content, '"' .. key .. '"%s*:%s*(%b[])')
				for id in string.gmatch(text or "", '"([^"]+)"') do
					table.insert(ids, id)
				end
				return ids
			end
			found.looks = list("looks")
			for role, called in pairs(ROLES) do
				found.places[role] = list(called)
			end
		end
	end
	return found
end

-- Who number `n` of the town is, as { name, home, work, with, day, says },
-- or nil when it has nobody of that number.
function game.townsperson(n)
	local ok, answer = pcall(studio.read_game_ai, { person = n })
	local person = ok and answer.person
	if not person then
		return nil
	end
	local sheet = person.sheet
	local at = {}
	for _, place in ipairs(sheet.places or {}) do
		for role, called in pairs(ROLES) do
			if place.role == called then
				at[role] = place.place
			end
		end
	end
	local with = {}
	for _, mate in ipairs(sheet.household and sheet.household.named or {}) do
		table.insert(with, mate.given)
	end
	local day = {}
	for _, block in ipairs(sheet.day or {}) do
		table.insert(day, { from = block.from, doing = block.doing, at = block.at })
	end
	return {
		number = sheet.person,
		name = if sheet.name then sheet.name.given .. " " .. sheet.name.family else nil,
		places = at,
		with = with,
		more = sheet.household and sheet.household.more or 0,
		day = day,
		says = person.says or {},
	}
end

-- The game's roads as lines { points, round }.
function game.roads()
	local lines, by_id = {}, {}
	local rows = objects({ settings = { "road" }, most = 600 }, { "road", "road_loop", "lane_length" })
	for _, row in ipairs(rows) do
		if row.values.road == "road" then
			local line = { points = {}, round = row.values.road_loop == true }
			by_id[row.id] = line
			table.insert(lines, line)
		end
	end
	for _, row in ipairs(rows) do
		local line = row.parent and by_id[row.parent.id]
		if row.values.road == "point" and line then
			table.insert(line.points, row.position)
		elseif row.values.road == "lane" and line == nil then
			local turn, long = math.rad(heading(row.rotation)), row.values.lane_length or 10
			local x, y, z = row.position[1], row.position[2], row.position[3]
			table.insert(lines, { points = { { x, y, z }, { x - math.sin(turn) * long, y, z - math.cos(turn) * long } } })
		end
	end
	return lines
end

-- How high the ground is at a place, or `unless` where there is none. In a
-- game seen from the side it is the floor under the height `unless`.
function game.ground(x, z, scene, unless)
	local flat = game.flat()
	if flat == "above" then
		return 0
	end
	local ok, hit = pcall(studio.cast_ray, {
		-- A line drawn along a floor dips under it here and there.
		from = if flat then { x = x, y = (unless or 0) + 1 } else { x = x, y = 2000, z = z },
		toward = if flat then { x = 0, y = -1 } else { x = 0, y = -1, z = 0 },
		reach = if flat then 200 else 4000,
		scene = scene,
	})
	if ok and type(hit) == "table" and hit.hit then
		local at = hit.point or hit.at or hit.position
		if type(at) == "table" then
			return at.y or at[2] or unless or 0
		end
	end
	return unless or 0
end

-- A place as whoever calls a tool gives it: [x, y, z] or, for the ground's
-- height there, [x, z] in a 3D game, and [x, y] in a flat one.
function game.at(point, scene)
	if game.flat() then
		return to_ground(point)
	elseif #point == 2 then
		return { point[1], game.ground(point[1], point[2], scene, 0), point[2] }
	end
	return { point[1], point[2], point[3] }
end

-- A size the same way: metres across, up and back, or tiles across and up
-- the picture. Either may be given as only two numbers.
function game.size(size)
	if size == nil then
		return nil
	end
	local last = size[3] or 0
	if game.flat() or last == 0 then
		return { size[1], 0, if last > 0 then last else size[2] }
	end
	return { size[1], size[2], last }
end

-- How far a tool's caller turns a crowd in place, as the plan has it. A
-- stand in a flat game faces down the picture unturned.
function game.turned(degrees, place)
	if degrees and place == "stand" and game.flat() then
		return degrees + 180
	end
	return degrees
end

-- The top of an object people can be put on: its middle, and how big and
-- which way it is turned, or nil for one too small to say so.
function game.floor(row)
	local at = { row.position[1], row.position[2], row.position[3] }
	local across, up, along = math.abs(row.scale[1]), math.abs(row.scale[2]), math.abs(row.scale[3])
	local flat = game.flat()
	if flat == "side" then
		at[2] += along / 2
		return at, if across > 3 then { across, 0, 3 } else nil, 0
	elseif flat == nil and row.values.shape ~= "plane" and row.values.shape ~= "box" then
		return at, nil, nil
	elseif row.values.shape == "box" then
		at[2] += up / 2
	end
	return at, if across > 3 and along > 3 then { across, 0, along } else nil, heading(row.rotation)
end

-- Puts a planned crowd down on the floor under it in a game seen from the
-- side, where a line round a place has its middle in the air.
function game.settle(made, scene)
	if game.flat() ~= "side" then
		return
	end
	made.at[2] = game.ground(made.at[1], 0, scene, made.at[2])
	for i, point in ipairs(made.points or {}) do
		made.points[i] = { point[1], game.ground(point[1], 0, scene, point[2]), 0 }
	end
end

-- How tall people are in a flat game, in tiles, and the layer they are
-- drawn on: as whoever is played.
function game.grown()
	for _, row in ipairs(objects({ settings = { "player" }, most = 40 }, { "player", "layer" })) do
		if (row.values.player or 0) > 0 and math.abs(row.scale[3]) > 0.1 then
			return math.abs(row.scale[3]), row.values.layer or 0
		end
	end
	return 1.5, 0
end

-- For a flat game's people who look like `looks`, or like the ones this
-- plugin would draw in `style`: how many times as tall as a real person they
-- are, and how far apart they sit and stand.
function game.room(looks, style)
	local seat, row, tall
	if looks then
		seat, row, tall = game.apart(looks)
	else
		tall = game.grown()
		local size = people_sheet.size(tall, style, game.world().dots)
		seat, row = size[1] * SEATED[1], size[2] * SEATED[2]
	end
	return times_real(tall), seat, row
end

-- The style new people are made in when nobody says, or says `asked` is as
-- the game is: pixel art in a flat game drawn in it.
function game.style(asked)
	if asked and asked ~= "game" then
		return asked
	end
	return if game.flat() and game.world().dots > 0 then "blocky" else nil
end

-- The object a tool was pressed on in the Studio, or nil.
function game.handed(input)
	return input.handed and input.handed.object
end

-- Whether a tool runs on a copy of the game that only a live view shows.
function game.trying(input)
	return input.handed ~= nil and input.handed.trying == true
end

-- Where a player of the game begins, or the middle of it.
function game.start()
	for _, row in ipairs(objects({ settings = { "player" }, most = 200 }, { "player" })) do
		if (tonumber(row.values.player) or 0) > 0 then
			return row.position
		end
	end
	return { 0, 0, 0 }
end

-- The crowd a tool works on: the one it is given, the one it was pressed
-- on, or the game's only one. Stops with plain words when it can't tell.
function game.crowd(input, given)
	local crowds, by_id = game.crowds()
	if given == nil or given == "" then
		given = game.handed(input)
	end
	if given and by_id[given] then
		return by_id[given], crowds
	end
	if #crowds == 0 then
		error("This game has no crowds yet. Add one first.", 0)
	end
	local names = {}
	for i, crowd in ipairs(crowds) do
		if i <= 12 then
			table.insert(names, crowd.id)
		end
	end
	if given and input.arguments and input.arguments.crowd then
		error("`" .. tostring(given) .. "` isn't a crowd. The crowds are " .. table.concat(names, ", ") .. ".", 0)
	end
	if #crowds == 1 then
		return crowds[1], crowds
	end
	error("Say which crowd: " .. table.concat(names, ", ") .. ".", 0)
end

-- Who a new crowd is made of when nobody says: the people this plugin made
-- before, else the look of the crowd with the most kinds of person. Nil
-- when the game has neither.
function game.usual_looks(crowds)
	local made = {}
	for _, row in ipairs(objects({ settings = { "template = true" }, name = game.PERSON }, {})) do
		table.insert(made, { id = row.id, share = 1 })
	end
	if #made > 0 then
		return made
	end
	local best
	for _, crowd in ipairs(crowds) do
		if #crowd.looks > 0 and (best == nil or #crowd.looks > #best) then
			best = crowd.looks
		end
	end
	return best
end

-- Every object that carries one of this plugin's own game parts, as
-- { id, name }.
function game.carrying(part)
	local rows, cursor = {}, nil
	for _ = 1, 20 do
		local page = studio.query_game({
			ask = "objects",
			behaviour = part_of(part),
			group = false,
			limit = 200,
			cursor = cursor,
		})
		for _, line in ipairs(page.objects or {}) do
			local id = string.match(line, "^(%S+)")
			if id then
				table.insert(rows, { id = id, name = string.match(line, '^%S+ %("(.-)"%)') or id })
			end
		end
		cursor = page.next
		if cursor == nil then
			break
		end
	end
	return rows
end

-- The game's car templates, and what each still needs before it drives
-- itself: `driver` nobody at the wheel, `goes` whether it keeps going. A
-- flat game has none: a car that drives itself is a 3D game's.
function game.cars()
	local cars = {}
	if game.flat() then
		return cars
	end
	for _, row in ipairs(objects({ settings = { "template = true", 'vehicle = "car"' } }, { "vehicle", "driver", "driver_roam" })) do
		if row.values.vehicle ~= "none" then
			table.insert(cars, {
				id = row.id,
				name = row.name,
				driver = if row.values.driver == "none" then nil else row.values.driver,
				goes = row.values.driver_roam == true,
			})
		end
	end
	return cars
end

-- The object that keeps the game's traffic going, or nil.
function game.traffic()
	return game.carrying("traffic")[1]
end

-- What the popup holds now: what the person set there, by its name.
function game.shown()
	local state = studio.read_panel({ part = game.PANEL })
	return if type(state) == "table" then state else {}
end

-- Shows `values` in the popup, keeping everything else the person set
-- there: writing a panel sets all of it.
function game.show(values)
	local state = game.shown()
	for key, value in pairs(values) do
		state[key] = value
	end
	studio.write_panel({ part = game.PANEL, state = state })
end

local edits = {}
edits.__index = edits

-- A list of changes to the game, sent together as one.
function game.changes()
	return setmetatable({ list = {}, used = {}, read = {} }, edits)
end

function edits:set(object, key, kind, value)
	table.insert(self.list, {
		edit = "set_setting",
		target = { on = "object", object = object, key = key },
		value = { [kind] = value },
	})
end

-- Keeps an object with no look of its own out of a flat game's picture,
-- which draws a plain square for one. A 3D game draws nothing for it.
function edits:unseen(object)
	if game.flat() then
		self:set(object, "visible", "bool", false)
	end
end

-- Sets a crowd's plain field as the setting it is.
function edits:field(object, field, value)
	local setting = SETTINGS[field]
	self:set(object, setting[1], setting[2], value)
end

-- Reads which ids holding `base` the game has, once for each `base`.
function edits:known(base)
	for _, read in ipairs(self.read) do
		if string.sub(base, 1, #read) == read then
			return
		end
	end
	for _, row in ipairs(objects({ name = base }, {})) do
		self.used[row.id] = true
	end
	table.insert(self.read, base)
end

-- An id of its own for something called `name`: words joined by lines, and
-- a number when the game has that one.
function edits:id(name)
	local base = string.gsub(string.gsub(string.lower(name), "[^%w]+", "-"), "^%-+", "")
	base = string.gsub(string.sub(base, 1, 56), "%-+$", "")
	if base == "" then
		base = "crowd"
	end
	self:known(base)
	local id, n = base, 1
	while self.used[id] do
		n += 1
		id = base .. "-" .. n
	end
	self.used[id] = true
	return id
end

function edits:create(id, name, parent)
	table.insert(self.list, { edit = "create_object", object = id, name = name, parent = parent })
end

function edits:place(id, at, turn, scale)
	if game.flat() then
		self:set(id, "position", "vector", game.told(at))
		if turn and math.abs(turn) > 0.001 then
			self:set(id, "rotation", "number", turn)
		end
		return
	end
	self:set(id, "position", "vector3", { at[1], at[2], at[3] })
	if turn and math.abs(turn) > 0.001 then
		self:set(id, "rotation", "vector3", { 0, turn, 0 })
	end
	if scale then
		self:set(id, "scale", "vector3", scale)
	end
end

-- Writes a planned crowd as an object, with a point for each corner of its
-- route, and answers its id.
function edits:crowd(made, scene)
	local id = self:id(if string.match(made.name, "%w") then made.name else made.kind)
	self:create(id, made.name, { scene = scene })
	local flat = game.flat()
	local turn = made.turn
	if flat == "side" then
		turn = 0
	elseif flat and made.place == "stand" then
		-- Between half a turn either way.
		turn = turn % 360 - 180
	end
	self:place(id, made.at, turn)
	for _, field in ipairs({ "place", "people", "pace", "together", "noise" }) do
		if made[field] ~= nil then
			self:field(id, field, made[field])
		end
	end
	if made.size and made.place ~= "route" then
		if flat then
			self:set(id, "crowd_size", "vector", { made.size[1], made.size[3] })
		else
			self:set(id, "crowd_size", "vector3", made.size)
		end
	end
	local own = {
		area = { "standing", "act" },
		stand = { "seat", "row", "loose", "act" },
		route = { "width", "round" },
		streets = {},
	}
	for _, field in ipairs(own[made.place]) do
		if made[field] ~= nil then
			self:field(id, field, made[field])
		end
	end
	if made.watches then
		self:field(id, "watches", made.watches)
	end
	self:hours(id, made.hours)
	self:looks(id, made.looks)
	self:tints(id, made.tints)
	for i, point in ipairs(made.points or {}) do
		local corner = self:id(id .. " point " .. i)
		self:create(corner, "Point " .. i, { object = id })
		-- A flat game's objects keep their own places in the world.
		self:place(corner, if flat then point else { point[1] - made.at[1], point[2] - made.at[2], point[3] - made.at[3] })
		self:set(corner, "crowd", "text", "point")
	end
	return id
end

-- Has a crowd's people play the animation `clip` for `word`, unless they
-- have one for it already. Answers false when they know too many to learn it.
function edits:teach(crowd, word, clip)
	local clips = split(crowd.clips)
	for _, entry in ipairs(clips) do
		if string.match(entry, "^%S+") == word then
			return true
		end
	end
	table.insert(clips, word .. " " .. clip)
	local text = table.concat(clips, ", ")
	if #clips > 32 or #text > 1024 then
		return false
	end
	self:set(crowd.id, "crowd_clips", "text", text)
	return true
end

function edits:hours(id, hours)
	if hours then
		self:set(id, "crowd_hours", "text", days.text(hours))
	end
end

function edits:looks(id, looks)
	if looks and #looks > 0 then
		self:set(id, "crowd_looks", "text", write_looks(looks))
	end
end

function edits:tints(id, tints)
	if tints then
		self:set(id, "crowd_tints", "text", table.concat(tints, ", "))
	end
end

function edits:paint(id, dabs)
	self:set(id, "crowd_paint", "text", paint.text(if game.flat() then paint.turned_over(dabs) else dabs))
end

-- Writes people made of shapes, or drawn in a flat game, as templates
-- inside a holder of their own, and answers them as looks a crowd can have.
function edits:people(made, scene)
	local holder = self:id("Crowd people")
	self:create(holder, "Crowd people", { scene = scene })
	self:unseen(holder)
	if game.flat() then
		return self:drawn(made, holder), holder
	end
	local looks = {}
	for _, person in ipairs(made) do
		local id = self:id(game.PERSON .. person.name)
		self:create(id, person.name, { object = holder })
		self:set(id, "template", "bool", true)
		for _, part in ipairs(person.parts) do
			local piece = self:id(id .. " " .. part.name)
			self:create(piece, part.name, { object = id })
			self:set(piece, "shape", "text", part.shape)
			-- A capsule is a metre across and two tall before it is scaled.
			local tall = if part.shape == "capsule" then part.size[2] / 2 else part.size[2]
			self:place(piece, part.at, nil, { part.size[1], tall, part.size[3] })
			self:set(piece, "colour", "colour", part.colour)
		end
		table.insert(looks, { id = id, share = person.share })
	end
	return looks, holder
end

-- Draws people as one sheet of pictures, as tall as whoever is played, and
-- writes a template for each inside `holder`.
function edits:drawn(made, holder)
	local tall, layer = game.grown()
	local sheet = people_sheet.of(made, tall, game.world().dots)
	-- An older Studio has no drawing of its own for a plugin to use: its
	-- people are plain blocks of colour, which bob along.
	local draws = type(studio.draw_game_picture) == "function"
	if draws then
		-- Named as the holder is, which no other sheet of people shares.
		local answer = studio.draw_game_picture({ asset = holder, name = "Crowd people", recipe = sheet.recipe, seed = 1 })
		if not answer.made then
			error("The people couldn't be drawn: " .. (answer.problem or "the Studio gave no reason") .. ".", 0)
		end
		if answer.add[1] then
			table.move(answer.add, 1, #answer.add, #self.list + 1, self.list)
		else
			table.insert(self.list, answer.add)
		end
	end
	local looks = {}
	for i, person in ipairs(made) do
		local id = self:id(game.PERSON .. person.name)
		self:create(id, person.name, { object = holder })
		self:set(id, "template", "bool", true)
		self:set(id, "layer", "int", layer)
		if draws then
			table.insert(self.list, { edit = "bind_asset", object = id, slot = "sprite", asset = holder })
			self:set(id, "size", "vector", sheet.size)
			self:set(id, "sprite_animations", "text", sheet.animations(i))
			self:set(id, "sprite_animation", "text", "idle_down")
			self:set(id, "colour", "colour", "#ffffff")
		else
			self:set(id, "size", "vector", { tall * 0.4 * person.broad, tall * person.tall / people_sheet.GROWN })
			self:set(id, "colour", "colour", person.top)
		end
		table.insert(looks, { id = id, share = person.share })
	end
	return looks
end

-- Writes a town: its groups of people, each with its own hours, sharing
-- its homes, workplaces and places to go. Each group has a template of its
-- own to hold how it dresses. `was` is the town there is, if any.
function edits:town(made, scene, was)
	local had = was and was.objects or {}
	local first = had[1] and game.object(had[1])
	local holder = first and first.parent and first.parent.kind == "object" and first.parent.id
	if not holder then
		holder = self:id("Townspeople")
		self:create(holder, "Townspeople", { scene = scene })
	end
	for n, group in ipairs(made.groups) do
		local name, object = "Townspeople: " .. group.label, had[n]
		if object then
			self:rename(object, name)
		else
			object = self:id(group_id(n))
			self:create(object, name, { object = holder })
			self:set(object, "template", "bool", true)
		end
		local plan = {}
		for _, block in ipairs(group.day) do
			table.insert(plan, {
				from = town.clock(block.from),
				doing = block.doing,
				role = ROLES[block.role],
				need = if block.role == "eat" then town.MEAL else nil,
			})
		end
		local places = {}
		for role, called in pairs(ROLES) do
			if #made.places[role] > 0 then
				places[called] = {}
				for _, place in ipairs(made.places[role]) do
					table.insert(places[called], place.id)
				end
			end
		end
		local looks = {}
		for _, look in ipairs(made.looks) do
			table.insert(looks, look.id)
		end
		table.insert(self.list, {
			edit = "set_ai_player",
			player = group_id(n),
			definition = {
				name = name,
				scene = scene,
				object = object,
				life = {
					needs = if made.has.eat then { [town.MEAL] = { start = 70, per_hour = 6 } } else nil,
					day_plan = plan,
				},
				population = {
					count = group.people,
					places = places,
					looks = looks,
					names = made.names and { given = made.names.given, family = made.names.family },
				},
			},
		})
	end
	for n = #made.groups + 1, #had do
		table.insert(self.list, { edit = "remove_ai_player", player = group_id(n) })
		self:delete(had[n])
	end
end

-- The places seen whole, with everybody in view at once. A street's people
-- and a route's are spread out, so only some of them ever are.
game.SEEN_WHOLE = { stand = true, area = true }

-- Lets the places seen whole show everybody: raises the most people drawn at
-- once to hold them all. `crowds` are the game's crowds as they will be.
-- Gives the words that say so, or "" when they fit already.
function edits:show_whole(crowds)
	local people = 0
	for _, crowd in ipairs(crowds) do
		if game.SEEN_WHOLE[crowd.place] then
			people += crowd.people
		end
	end
	local world = game.world()
	local most = math.min(math.ceil(people / 1000) * 1000, game.MOST_DRAWN)
	if world.id == nil or world.flat or most <= world.figures then
		return ""
	end
	self:set(world.id, "crowd_figures", "int", most)
	return string.format(" So that everyone shows, the game now draws up to %s people at once: lower it under Speed if it runs slowly.", say.count(most))
end

-- Has somewhere serve meals, to `room` people at once, each taking
-- `seconds` of play over theirs.
function edits:serve(id, room, seconds)
	self:set(id, "offers", "text", town.MEAL .. " 100")
	self:set(id, "offer_steps", "text", string.format("queue, eat %d", seconds))
	self:set(id, "offer_room", "int", room)
end

-- Takes a town's people out of the game, and leaves its places as they are.
function edits:forget_town(was)
	local first = game.object(was.objects[1])
	for n = 1, was.groups do
		table.insert(self.list, { edit = "remove_ai_player", player = group_id(n) })
	end
	if first and first.parent and first.parent.kind == "object" then
		self:delete(first.parent.id)
	else
		for _, object in ipairs(was.objects) do
			self:delete(object)
		end
	end
end

-- Sets the hour the game starts at.
function edits:hour(world, hour)
	self:set(world, "clock_time", "number", hour % 24)
end

-- Sets how many minutes of play the world's day takes.
function edits:day_length(world, minutes)
	self:set(world, "day_length", "number", minutes)
end

function edits:rename(id, name)
	table.insert(self.list, { edit = "rename_object", object = id, name = name })
end

-- Takes an object out of the game, with everything it holds.
function edits:delete(id)
	table.insert(self.list, { edit = "delete_objects", objects = { id } })
end

-- Puts one of this plugin's game parts on an object, or, where the object
-- `has` it already, only changes its settings. Each setting is given as
-- { kind, value }.
function edits:behave(object, part, settings, has)
	studio.take_own_parts({ parts = { part } })
	if not has then
		table.insert(self.list, { edit = "attach_behaviour", object = object, behaviour = part, kind = part_of(part) })
	end
	self:configure(object, part, settings)
end

-- Changes the settings of a game part an object has.
function edits:configure(object, part, settings)
	local values = {}
	for key, value in pairs(settings) do
		values[key] = { [value[1]] = value[2] }
	end
	table.insert(self.list, { edit = "configure_behaviour", object = object, behaviour = part, settings = values })
end

-- What a rehearsal runs: a crowd told the same thing every so often.
local REHEARSAL = [[
function on_tick(self, dt)
	if game.tick() %% game.ticks(%g) == game.ticks(1) then
		game.crowd_tell(%s)
	end
end
]]

-- Has a crowd do `cue` (see core/cues) again and again, measured from `at`,
-- to see how it looks. Only for a copy of the game: it adds a script.
function edits:rehearse(crowd, cue, at, scene)
	local id = self:id("crowd rehearsal")
	self:create(id, "Rehearsal", { scene = scene })
	self:place(id, at)
	self:unseen(id)
	local tells = string.format("%q, game.find(%q), ", cue.does, crowd.id)
	if cue.reach > 0 or cue.spreads > 0 then
		local reach = if cue.reach > 0 then cue.reach else 2000
		if game.flat() then
			local told = game.told(at)
			at = { told[1], told[2], 0 }
		end
		tells ..= string.format("%g, %g, %g, %g, %g, %g", at[1], at[2], at[3], reach, cue.seconds, cue.spreads)
	else
		tells ..= string.format("nil, nil, nil, nil, %g", cue.seconds)
	end
	local source = string.format(REHEARSAL, cue.seconds + 5, tells)
	table.insert(self.list, { edit = "replace_script", script = id, source = source, language = "luau" })
	table.insert(self.list, { edit = "use_script", object = id, script = id })
end

function edits:apply(reason)
	if #self.list > 0 then
		studio.apply_game_edits({ edits = self.list, reason = reason })
	end
	return #self.list
end

return game
