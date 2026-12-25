-- Reads the open game for the kit's tools: its land, what lies under it,
-- and which of the kit's parts it has. Each is read once a run and kept,
-- so a tool that asks twice pays once. Reads see the game as the run
-- started.
local Core = require("game/core")
local Defaults = require("./defaults")
local Grounds = require("./grounds")
local Kit = require("./kit")
local json = require("./json")

local World = {}

local cache = {}

-- What a setting's value holds, from the form the game keeps it in:
-- `{number = 4}` is 4.
local function plain(value)
	if type(value) ~= "table" then
		return value
	end
	local _, inner = next(value)
	return inner
end

local function plain_all(fields)
	local out = {}
	for key, value in fields or {} do
		out[key] = plain(value)
	end
	return out
end

--- Every object the question `ask` finds.
local function every(ask)
	local found = {}
	for _ = 1, 40 do
		local answer = studio.query_objects(ask)
		for _, row in answer.objects do
			row.given = row.fields
			row.fields = plain_all(row.fields)
			table.insert(found, row)
		end
		if answer.next == nil then
			break
		end
		ask.cursor = answer.next
	end
	return found
end

-- The whole of one of the game's files.
local function file(path: string): string
	local text, offset = {}, nil
	for _ = 1, 64 do
		local page = studio.read_game_file({ path = path, offset = offset })
		table.insert(text, page.content)
		offset = page.next_offset
		if not page.cut or offset == nil then
			break
		end
	end
	return table.concat(text)
end

--- The game's HUD, or nil when it has none.
function World.hud(): string?
	if cache.hud == nil then
		local ok, source = pcall(file, "screens/hud.html")
		cache.hud = ok and source or false
	end
	return cache.hud or nil
end

--- Whether the game has no font, so its screens draw no words.
function World.wordless(): boolean
	if cache.wordless == nil then
		local ok, answer = pcall(studio.query_game, { ask = "overview" })
		local counts = ok and type(answer) == "table" and answer.counts
		local assets = type(counts) == "table" and counts.assets
		cache.wordless = type(assets) == "table" and (tonumber(assets.font) or 0) == 0
	end
	return cache.wordless
end

--- game.json, read as JSON.
function World.main()
	if not cache.main then
		local ok, main = pcall(json.decode, file("game.json"))
		cache.main = if ok and type(main) == "table" and main ~= json.null then main else {}
	end
	return cache.main
end

--- Whether the game is flat (2D).
function World.flat(): boolean
	return World.main().space == "2d"
end

--- Whether things fall in the game, as they do seen from the side: a flat
--- game seen from above has no pull.
function World.pulls(): boolean
	local world = World.object()
	local pull = world and world.fields.gravity
	if type(pull) == "table" then
		return pull[1] ~= 0 or pull[2] ~= 0
	end
	return pull ~= 0
end

--- The id of the scene the game starts in.
function World.scene(): string
	if not cache.scene then
		local start = World.main().start_scene
		if type(start) ~= "string" then
			local scenes = studio.read_game(studio.object()).scenes
			start = scenes and scenes[1] and scenes[1].id
		end
		if type(start) ~= "string" then
			Kit.stop("The game has no scene yet. Make one first.")
		end
		cache.scene = start
	end
	return cache.scene
end

local made = {}

--- Whether the game has an object with the id `id`, or this run makes one.
function World.has(id: string): boolean
	return made[id] == true or (pcall(studio.query_objects, { under = id, limit = 1 }))
end

--- An object id no object of the game has, made from the word `stem`.
function World.new_id(stem: string): string
	local id, n = stem, 1
	while World.has(id) do
		n += 1
		id = `{stem}-{n}`
	end
	made[id] = true
	return id
end

--- The object `word` names, by its id or its name: {id, name, position,
--- scale, fields}, or the reason there's none.
function World.thing(word: string)
	local lower, near = string.lower(word), {}
	for _, row in every({ name = word, limit = 100, fields = { "player", "shape", "size", "body", "template" } }) do
		if row.id == word then
			return row
		elseif string.lower(row.name) == lower then
			table.insert(near, 1, row)
		else
			table.insert(near, row)
		end
	end
	if near[1] and (string.lower(near[1].name) == lower or #near == 1) then
		return near[1]
	end
	local names = {}
	for n, row in near do
		if n <= 6 then
			table.insert(names, `{row.name} ({row.id})`)
		end
	end
	Kit.stop(
		`The game has no object called {word}.`
			.. (if #names > 0 then ` Did you mean {Kit.join(names)}?` else " Give its name or its id.")
	)
end

--- The object that holds the world's own settings, or nil.
function World.object()
	if cache.world == nil then
		cache.world = every({
			settings = { "world = true" },
			fields = {
				"ground_surfaces",
				"autosave_seconds",
				"art_direction",
				"gravity",
				"block_world",
				"block_size",
				"block_origin",
				"block_palette",
				"call_share",
			},
			limit = 1,
		})[1] or false
	end
	return cache.world or nil
end

--- Says that the game now has `id` for its world object.
function World.now_has(id: string)
	cache.world = { id = id, name = "World", fields = {} }
end

-- The colours a world's blocks have until it gives them its own.
local BLOCK_COLOURS =
	"659448 996949 9295a0 d1ae68 98603f 3e734b b95943 434956 d7d1bb 5b93b3 2d655e e9a33b b45068 795994 99cada faf1d5"

-- Why the tools for land have nothing to do in such a world.
World.BLOCKS =
	"This game's world is made of blocks, and its own scripts lay them, its caves and its ore. Say which ground each block is with set_rules' blocks."

--- The blocks a 3D game's world is made of, or nil in any other game:
--- {size, origin, colours, own}. `origin` is as the digging rules write it,
--- "x y z", and `own` how many colours the game gave them itself.
function World.blocks()
	local world = World.object()
	if world == nil or World.flat() or world.fields.block_world ~= true then
		return nil
	end
	local fields = world.fields
	local origin = if type(fields.block_origin) == "table" then fields.block_origin else { 0, 0, 0 }
	local colours, own = {}, 0
	for word in string.gmatch(fields.block_palette or "", "%x%x%x%x%x%x") do
		table.insert(colours, "#" .. string.lower(word))
		own += 1
	end
	for n, word in string.split(BLOCK_COLOURS, " ") do
		colours[n] = colours[n] or "#" .. word
	end
	return {
		size = fields.block_size or 1,
		origin = table.concat({ tostring(origin[1]), tostring(origin[2]), tostring(origin[3]) }, " "),
		colours = colours,
		own = own,
	}
end

--- The kit's own parts in the game, or those of one `kind` ("digger"):
--- {object, name, position, template, id, kind, settings}.
function World.parts(kind: string?)
	if not cache.parts then
		local out = {}
		local ok, rows = pcall(every, { behaviour = Kit.PREFIX, fields = { "template", "player" } })
		for _, row in if ok then rows else {} do
			for _, has in row.behaviours or {} do
				table.insert(out, {
					object = row.id,
					name = row.name,
					position = row.position,
					template = row.fields.template == true,
					player = type(row.fields.player) == "number" and row.fields.player > 0,
					id = has.id,
					kind = string.sub(has.kind, #Kit.PREFIX + 1),
					settings = plain_all(has.settings),
				})
			end
		end
		cache.parts = out
	end
	if kind == nil then
		return cache.parts
	end
	local out = {}
	for _, part in cache.parts do
		if part.kind == kind then
			table.insert(out, part)
		end
	end
	return out
end

--- The part that holds the game's digging rules, or nil.
function World.site()
	return World.parts("dig_site")[1]
end

--- Every object with the engine's behaviour `kind`, such as `camera`:
--- {object, name, id, kind, settings, high}, `high` being how much a flat
--- camera shows from top to bottom.
function World.with(kind: string)
	local out = {}
	local ok, rows = pcall(every, { behaviour = kind, fields = { "view_height" } })
	for _, row in if ok then rows else {} do
		for _, has in row.behaviours or {} do
			if has.kind == kind then
				table.insert(out, {
					object = row.id,
					name = row.name,
					id = has.id,
					kind = has.kind,
					settings = plain_all(has.settings),
					high = row.fields.view_height,
				})
			end
		end
	end
	return out
end

--- How many degrees the game's camera sees from top to bottom, which the
--- popup's live views look through too.
function World.lens(): number
	local ok, rows = pcall(every, { settings = { "camera = true" }, fields = { "fov" }, limit = 100 })
	for _, row in if ok then rows else {} do
		if row.parent.kind ~= "scene" or row.parent.id == World.scene() then
			return tonumber(row.fields.fov) or 60
		end
	end
	return 60
end

-- The object `own` and its parts, for a ray to pass.
local function parts_of(own: string): { string }
	cache.parts_of = cache.parts_of or {}
	local skip = cache.parts_of[own]
	if skip == nil then
		skip = { own }
		for _, row in every({ under = own, limit = 40 }) do
			if row.id ~= own and #skip < 32 then
				table.insert(skip, row.id)
			end
		end
		cache.parts_of[own] = skip
	end
	return skip
end

--- What is right under `x, y, z`, past the object `own` and its parts:
--- {object, y}, or nil.
function World.below(own: string?, x: number, y: number, z: number)
	local skip = if own then parts_of(own) else {}
	local ok, met = pcall(studio.cast_ray, {
		from = if World.flat() then { x = x, y = y } else { x = x, y = y, z = z },
		toward = { x = 0, y = -1 },
		reach = 10000,
		skip = skip,
	})
	if ok and type(met) == "table" and met.hit and met.object and met.point then
		return { object = met.object, y = met.point.y }
	end
	return nil
end

-- What a floor may be, and what the pieces of a cut one keep.
local FLOOR = { "shape", "body", "size", "tiles", "tile_size", "colour", "material", "friction", "cast_shadow" }
-- A floor at least this long and with this much of it, in metres, is the
-- ground of a game; anything smaller is part of its level.
local LONG, MUCH = 20, 200

--- The object `id` as a plain level floor with its top at `top`, which
--- ground could take the place of, or nil when it is anything else: {id,
--- name, x0, x1, z0, z1, y, high, top, alone, keeps, tiles, tile}. `alone`
--- says nothing else, such as a script, is on it.
function World.floor(id: string, top: number)
	local row
	for _, one in every({ name = id, limit = 100, fields = FLOOR }) do
		row = if one.id == id then one else row
	end
	if row == nil or row.parent.kind ~= "scene" then
		return nil
	end
	for _, turn in row.rotation or {} do
		if math.abs(turn) > 0.01 then
			return nil
		end
	end
	local fields, scale, at = row.fields, row.scale or {}, row.position
	local out = { id = id, name = row.name, top = top, y = at[2], z0 = 0, z1 = 0, keeps = {} }
	if type(fields.tiles) == "string" then
		-- Tiles count from their top left corner.
		local rows, size = string.split(fields.tiles, "/"), fields.tile_size or 1
		out.tiles, out.tile, out.top, out.y = fields.tiles, size, at[2], top
		out.x0, out.x1 = at[1], at[1] + #rows[1] * size
		return out
	end
	local flat = World.flat()
	if fields.shape ~= "box" and not (flat and fields.shape == nil) then
		return nil
	end
	local size = if flat then fields.size or { 1, 1 } else scale
	local wide, high, deep = math.abs(size[1]), math.abs(size[2]), if flat then 0 else math.abs(size[3])
	if wide < LONG and deep < LONG or not flat and wide * deep < MUCH then
		return nil
	elseif math.abs(at[2] + high / 2 - top) > 0.05 * math.max(high, 1) then
		return nil
	end
	out.x0, out.x1, out.high = at[1] - wide / 2, at[1] + wide / 2, high
	if not flat then
		out.z0, out.z1 = at[3] - deep / 2, at[3] + deep / 2
	end
	for _, key in { "shape", "body", "colour", "material", "friction", "cast_shadow" } do
		out.keeps[key] = row.given[key]
	end
	out.alone = #every({ under = id, limit = 2 }) == 0
	local ok, answer = pcall(studio.query_game, {
		ask = "objects",
		name = id,
		group = false,
		limit = 100,
		fields = { "behaviours", "script", "state" },
	})
	for _, line in if ok and type(answer) == "table" then answer.objects or {} else {} do
		if string.sub(line, 1, #id + 1) == id .. " " and not string.find(line, "behaviours unset; script unset; state unset", 1, true) then
			out.alone = false
		end
	end
	return out
end

--- The objects the game's players control.
function World.players()
	if not cache.players then
		cache.players = every({ settings = { "player > 0" }, fields = { "player", "shape", "size", "scale" } })
	end
	return cache.players
end

--- What the ground on top of the land `plane` is at the place `x`, `z`
--- metres from its middle, or nil where that can't be told.
function World.ground_at(plane, x: number, z: number): string?
	local ok, answer = pcall(studio.check_terrain, {
		terrain = plane.id,
		heights_only = true,
		points = { { x, z } },
		placement = studio.object(),
	})
	local place = ok and type(answer) == "table" and (answer.placements or {})[1]
	local ground = place and place.ground
	return if ground and ground ~= "Air" then ground else nil
end

--- The closer of the two ways a land's places are apart, in metres, from
--- what the Studio's tools say of its `spacing`: along x and along z.
function World.closest(spacing): number?
	local x, z = nil, nil
	if type(spacing) == "table" then
		x, z = tonumber(spacing[1]), tonumber(spacing[2])
	end
	return x and z and x > 0 and z > 0 and math.min(x, z) or nil
end

-- Whether a flat piece of ground has land on it, and what its top is: 49
-- places across it are asked for their ground.
local function survey(plane)
	local wide, deep = math.abs(plane.scale[1]), math.abs(plane.scale[3])
	local points = {}
	for a = -3, 3 do
		for b = -3, 3 do
			table.insert(points, { a / 7 * wide, b / 7 * deep })
		end
	end
	local ok, answer = pcall(studio.check_terrain, {
		terrain = plane.id,
		heights_only = true,
		points = points,
		placement = studio.object(),
	})
	if not ok or type(answer) ~= "table" then
		return nil
	end
	local counts, kinds, low, high = {}, 0, math.huge, -math.huge
	for _, place in answer.placements or {} do
		if place.ground and place.ground ~= "Air" then
			if not counts[place.ground] then
				counts[place.ground] = 0
				kinds += 1
			end
			counts[place.ground] += 1
			low, high = math.min(low, place.height), math.max(high, place.height)
		end
	end
	local top, most = nil, 0
	for _, name in Grounds.NAMES do
		if (counts[name] or 0) > most then
			top, most = name, counts[name]
		end
	end
	return { surface = top, kinds = kinds, low = low, high = high, spacing = World.closest(answer.spacing) }
end

local LAND = {
	"land",
	"min_height",
	"max_height",
	"dig_layers",
	"dig_veins",
	"dig_sheer",
	"dig_leaves",
	"dug_ground",
	"template",
	"water",
}

--- Every flat piece of ground of the game: {id, name, position, scale,
--- size, endless, layers, veins, sheer, leaves}, the biggest first.
function World.planes()
	if not cache.planes then
		local out, bare = {}, {}
		if not World.flat() then
			for _, row in every({ settings = { 'shape = "plane"', "!height_map" } }) do
				bare[row.id] = true
			end
			for _, row in every({ settings = { 'shape = "plane"' }, fields = LAND }) do
				local fields = row.fields
				-- A lake or a sea is a plane too.
				if fields.template ~= true and (fields.water or "none") == "none" then
					table.insert(out, {
						id = row.id,
						name = row.name,
						position = row.position,
						scale = row.scale,
						size = { math.abs(row.scale[1]), math.abs(row.scale[3]) },
						-- Land nobody has shaped or laid yet: the Studio covers
						-- it in the first ground its layers name.
						bare = bare[row.id] == true,
						endless = type(fields.land) == "string" and Core.trim(fields.land) ~= "",
						layers = fields.dig_layers or "",
						veins = fields.dig_veins or "",
						sheer = fields.dig_sheer == true,
						leaves = fields.dig_leaves or "",
						low = fields.min_height,
						high = fields.max_height,
					})
				end
			end
			table.sort(out, function(a, b)
				local mine, other = a.size[1] * a.size[2], b.size[1] * b.size[2]
				if mine ~= other then
					return mine > other
				end
				return a.id < b.id
			end)
		end
		cache.planes = out
	end
	return cache.planes
end

--- How high the land `plane` is in the world at each of `points`, {x, z}
--- metres from its middle. A place off the land, or land that can't be
--- read, has none.
function World.heights(plane, points: { { number } }): { [number]: number }
	local out = {}
	local ok, answer = pcall(studio.check_terrain, { terrain = plane.id, heights_only = true, points = points })
	for i, place in if ok and type(answer) == "table" then answer.heights or {} else {} do
		if type(place) == "table" and type(place.height) == "number" then
			out[i] = plane.position[2] + place.height
		end
	end
	return out
end

--- What the land `plane` is like: {surface, kinds, low, high, spacing}, or
--- nil when it has no ground to dig yet. `spacing` is how far apart, in
--- metres, the places are that it keeps its height at.
function World.survey(plane)
	if plane.read == nil then
		plane.read = survey(plane) or false
	end
	return plane.read or nil
end

--- How far apart, in metres, the places are that the land `plane` keeps its
--- height at, or nil when it has no ground yet or nobody can tell.
function World.spacing(plane): number?
	if plane == nil or plane.endless or plane.bare then
		return nil
	end
	local read = World.survey(plane)
	return read and read.spacing
end

--- The land the kit works on: the one `asked` names, else the one with
--- layers or the game's digging rules on it, else the biggest one big
--- enough to be land. Nil when the game has none.
function World.land(asked: string?)
	local planes = World.planes()
	if asked then
		local wanted = string.lower(asked)
		for _, plane in planes do
			if plane.id == asked or string.lower(plane.name) == wanted then
				return plane
			end
		end
		local names = {}
		for n, plane in planes do
			if n <= 6 then
				table.insert(names, plane.name)
			end
		end
		Kit.stop(
			`The game has no land called {asked}. `
				.. (if #names > 0 then `It has {Kit.join(names)}.` else "It has no land yet: shape some on the Land and caves page first.")
		)
	end
	for _, plane in planes do
		if plane.layers ~= "" or plane.veins ~= "" then
			return plane
		end
	end
	local site = World.site()
	for _, plane in planes do
		if site and site.object == plane.id then
			return plane
		end
	end
	for _, plane in planes do
		if not plane.endless and plane.size[1] >= 8 and plane.size[2] >= 8 then
			return plane
		end
	end
	return planes[1]
end

-- What to do about endless land where players would dig.
World.ENDLESS = "Swap it for an ordinary piece of land where players dig: take its endless land away and give it a size, then try again."

--- The land to change: `World.land(asked)`, or the reason there's none a
--- player could dig.
function World.need_land(asked: string?)
	if World.flat() then
		Kit.stop("This is a flat (2D) game, so it has no land. Make a flat mine instead, on the Land and caves page: it has the same layers and ore.")
	end
	local land = World.land(asked)
	if (land == nil or land.endless) and World.blocks() then
		Kit.stop(World.BLOCKS)
	elseif land == nil then
		Kit.stop("The game has no land yet. Shape some on the Land and caves page, then try again.")
	end
	if land.endless then
		Kit.stop(
			`{land.name} is endless land, which can't be dug. {World.ENDLESS}`
		)
	end
	return land
end

--- The ground new land with these `layers` is covered in, or nil when they
--- lie under any ground.
function World.covering(layers: string): string?
	return Core.covering((Core.read_layers(layers, Grounds.KNOWN)))
end

--- What is dug, in one place: the game's rules, tools and bags, and the
--- layers and ore under its land or its flat mine.
function World.read(asked: string?)
	local out = { problems = {}, flat = World.flat() }
	local site = World.site()
	local settings = site and site.settings or {}
	out.site = site
	out.ground = settings.ground or Defaults.ground
	if (settings.more_ground or "") ~= "" then
		out.ground = `{out.ground}; {settings.more_ground}`
	end
	out.tools = settings.tools or Defaults.tools
	out.bags = settings.bags or Defaults.bags
	if out.flat then
		local mine = World.parts("flat_mine")[1]
		out.mine = mine
		out.layers = mine and (mine.settings.layers or Defaults.mine_layers) or ""
		out.veins = mine and (mine.settings.veins or Defaults.mine_veins) or ""
		-- The ground on top is the one its layers are written for.
		out.surface = World.covering(out.layers) or "Grass"
		out.sheer = true
		out.leaves = ""
	else
		local land = World.land(asked)
		-- What the game's own scripts lay, where there is no land to dig.
		out.blocks = (land == nil or land.endless) and World.blocks() or nil
		if out.blocks then
			land = nil
			out.blocks.which = settings.blocks or ""
		end
		out.land = land
		out.layers = land and land.layers or ""
		out.veins = land and land.veins or ""
		out.sheer = land ~= nil and land.sheer
		out.leaves = land and land.leaves or ""
		local read = land and not land.endless and World.survey(land)
		out.bare = land ~= nil and land.bare
		out.surface = out.bare and World.covering(out.layers) or read and read.surface or "Grass"
		out.shaped = read ~= nil and read ~= false
		out.surveyed = read or nil
		out.spacing = World.spacing(land)
	end
	local world = World.object()
	out.surfaces = world and world.fields.ground_surfaces or ""
	return out
end

--- The controls the game has, by id: {label, bindings}.
function World.controls()
	if not cache.controls then
		local out = {}
		local inputs = World.main().inputs
		for id, input in if type(inputs) == "table" then inputs else {} do
			if type(input) == "table" and input ~= json.null then
				out[if type(id) == "string" then id else input.id or tostring(id)] = input
			end
		end
		cache.controls = out
	end
	return cache.controls
end

-- Every control's keys and buttons that are taken, by name.
local function taken()
	if not cache.taken then
		local out = {}
		for _, control in World.controls() do
			for _, binding in if type(control.bindings) == "table" then control.bindings else {} do
				out[if type(binding) == "string" then binding else tostring(binding.input or "")] = true
			end
		end
		cache.taken = out
	end
	return cache.taken
end

--- The edits that give the game the control `id`, called `label`, on the
--- first of `keys` and the first of `pads` that no other control uses.
--- None when the game has it already.
function World.control(id: string, label: string, keys: { string }, pads: { string }): { any }
	if World.controls()[id] then
		return {}
	end
	local used, bindings = taken(), {}
	for _, choices in { keys, pads } do
		for _, binding in choices do
			if not used[binding] then
				used[binding] = true
				table.insert(bindings, binding)
				break
			end
		end
	end
	if #bindings == 0 then
		bindings = { keys[1] }
	end
	World.controls()[id] = { label = label, bindings = bindings }
	return { { edit = "set_input", action = id, definition = { label = label, bindings = bindings } } }
end

-- Whether two values are the same, in the form the game keeps them in.
local function alike(a, b): boolean
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) <= 1e-6 * math.max(1, math.abs(a))
	elseif type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not alike(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- What the objects of the game hold in each setting that `edits` set.
local function held(edits: { any })
	local keys, out = {}, {}
	for _, edit in edits do
		local on = edit.target
		if edit.edit == "set_setting" and on.on == "object" and not made[on.object] then
			keys[on.object] = keys[on.object] or {}
			table.insert(keys[on.object], on.key)
		end
	end
	for object, fields in keys do
		for _, row in every({ name = object, limit = 100, fields = fields }) do
			if row.id == object then
				out[object] = row.given or {}
			end
		end
	end
	return out
end

-- Whether the game is as `edit` would make it.
local function done(edit, now): boolean
	local on = edit.target
	if edit.edit == "replace_screen" then
		return edit.screen == "hud" and edit.source == World.hud()
	elseif edit.edit ~= "set_setting" or made[on.object] then
		return false
	elseif on.on == "object" then
		return now[on.object] ~= nil and alike(now[on.object][on.key], edit.value)
	end
	local _, value = next(edit.value)
	local ok, rows = pcall(every, { name = on.object, limit = 100, settings = { `{on.component}.{on.field} = {value}` } })
	for _, row in if ok then rows else {} do
		if row.id == on.object then
			return true
		end
	end
	return false
end

World.every = every

--- Takes the kit's own parts into the game and makes `edits`, as one
--- change with `reason`, but for those the game needs no more. False when
--- it needs none, as when a button is pressed twice.
function World.apply(edits: { any }, reason: string): boolean
	if type(studio.take_own_parts) == "function" then
		studio.take_own_parts(studio.object())
	end
	local now, needed = held(edits), {}
	for _, edit in edits do
		if not done(edit, now) then
			table.insert(needed, edit)
		end
	end
	if #needed > 0 then
		studio.apply_game_edits({ edits = needed, reason = reason })
	end
	return #needed > 0
end

return World
