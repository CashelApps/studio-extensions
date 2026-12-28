-- What the kit's tools put into a game: land, a digger, a depot, charges,
-- ore rocks and a flat mine. Each function adds its edits to the list it is
-- given and says what it did, so one tool can make one thing or all of
-- them in one change.
local Core = require("game/core")
local Defaults = require("./defaults")
local Grounds = require("./grounds")
local Kit = require("./kit")
local Place = require("./place")
local World = require("./world")

local Build = {}

--- Adds an object called `name` with `settings`, and answers its id.
--- `parent` is the object it is part of; without one it stands in the
--- scene the game starts in.
function Build.object(edits: { any }, stem: string, name: string, settings: { [string]: any }, parent: string?): string
	local id = World.new_id(stem)
	table.insert(edits, {
		edit = "create_object",
		object = id,
		name = name,
		parent = if parent then { object = parent } else { scene = World.scene() },
	})
	local keys = {}
	for key in settings do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		table.insert(edits, Kit.set(id, key, settings[key]))
	end
	return id
end

-- Where a thing stands and how big it is, as a flat game or another keeps it.
local function at(x: number, y: number, z: number)
	return if World.flat() then { vector = { x, y } } else { vector3 = { x, y, z } }
end
Build.at = at

--- How big a thing `wide` by `high` metres is in a flat game.
local function across(wide: number, high: number)
	local metre = Place.metre()
	return { vector = { wide * metre, high * metre } }
end
Build.across = across

local function box(x, y, z, wide, high, deep, colour, more)
	local out = {
		shape = { text = "box" },
		position = { vector3 = { x, y, z } },
		scale = { vector3 = { wide, high, deep } },
		colour = { colour = colour .. "ff" },
		body = { text = "none" },
	}
	for key, value in more or {} do
		out[key] = value
	end
	return out
end

-- The same for something round that stands upright: `across` and `high` are
-- its size in metres, and a capsule is twice as tall as it is wide.
local function round(x, y, z, across, high, colour)
	return box(x, y, z, across, high / 2, across, colour, { shape = { text = "capsule" } })
end

---------------------------------------------------------------------------
-- The rules
---------------------------------------------------------------------------

-- The most characters the words of one setting take in a game, and what a
-- game's rules take in all: the grounds have two settings.
local HOLDS = 1024
Build.MOST = { ground = 1900, tools = 800, bags = 400, blocks = 400 }

-- Rules in two parts, each short enough for one setting: the second starts
-- where an entry does, and is empty when they all fit in the first.
local function in_two(text: string): (string, string)
	if #text <= HOLDS then
		return text, ""
	end
	local first = string.match(string.sub(text, 1, HOLDS + 1), "^(.*)[;\n]") or ""
	return first, (string.gsub(string.sub(text, #first + 2), "^%s+", ""))
end

--- The object that holds the world's own settings, added to a 3D game that
--- has none; nil in a flat game with none.
function Build.world(edits: { any })
	if World.object() == nil and not World.flat() then
		World.now_has(Build.object(edits, "world", "World", { world = { bool = true } }))
	end
	return World.object()
end

--- How much of a tick's script work, in percent, one call may do in a 3D
--- game: a bite looks for ore in all the ground it cuts, and a blast in much
--- more, which an online game has the least time for.
Build.SHARE = 75

-- Gives a 3D game's scripts that share where they have less, and says so.
local function share_time(edits: { any }): string?
	if World.flat() then
		return nil
	end
	local world = Build.world(edits)
	if (world.fields.call_share or 25) >= Build.SHARE then
		return nil
	end
	table.insert(edits, Kit.set(world.id, "call_share", { int = Build.SHARE }))
	world.fields.call_share = Build.SHARE
	return `The World's call_share is now {Build.SHARE}, so a big bite or blast has the script time it needs.`
end

--- Puts what each ground gives, the tools and the bags into the game:
--- `texts` is {ground, tools, bags, blocks}, any of them left out to stay
--- as they are. They live on the land, or on an object of their own in a
--- game with none. A world made of blocks has each block's ground worked out
--- from its colour the first time; `looks` says how its grounds are drawn.
--- Answers what it wrote, and what to say about the World object, if it
--- changed that too.
function Build.rules(edits: { any }, texts: { [string]: string }, host: string?, looks: { [string]: string }?)
	local site = World.site()
	local settings = {}
	for _, key in { "ground", "tools", "bags" } do
		if texts[key] then
			settings[key] = texts[key]
		end
	end
	if site == nil and Place.metre() ~= 1 then
		settings.metre = Place.metre()
	end
	settings.detail = if World.flat() then nil else World.spacing(World.land())
	settings.blocks = texts.blocks
	local blocks = World.blocks()
	if blocks then
		settings.block_size, settings.block_origin = blocks.size, blocks.origin
		if settings.blocks == nil and (site == nil or (site.settings.blocks or "") == "") then
			local text = texts.ground or site and site.settings.ground or Defaults.ground
			settings.blocks = Grounds.for_blocks(blocks.colours, blocks.own, (Core.read_ground(text, Grounds.KNOWN)), looks)
		end
	end
	for key, most in Build.MOST do
		local text = settings[key]
		if text and #text > most then
			Kit.stop(
				`The {if key == "ground" then "grounds" else key} take {#text} characters and the game keeps at most {most}: use shorter names, or fewer of them.`
			)
		end
	end
	if settings.ground then
		settings.ground, settings.more_ground = in_two(settings.ground)
		if settings.ground == "" or #settings.more_ground > HOLDS then
			Kit.stop("One of the grounds takes too many characters: use shorter names.")
		end
	end
	local object = site and site.object or host
	if object == nil then
		object = Build.object(edits, "dig-rules", "Dig rules", { position = at(0, 0, 0) })
	end
	Kit.add(edits, Kit.give(object, "dig_site", settings, site))
	return settings, share_time(edits)
end

--- Tells the game's digging rules how far apart the places are that its
--- land keeps its height at, `spacing` metres, where they have it wrong: a
--- blast digs its hole in pieces that go by it. None when nobody can tell.
function Build.detail(edits: { any }, spacing: number?)
	local site = World.site()
	local known = site and site.settings.detail or 0
	if site and spacing and math.abs((if known > 0 then known else Core.DETAIL) - spacing) > 0.001 then
		Kit.add(edits, Kit.give(site.object, "dig_site", { detail = spacing }, site))
	end
end

--- What to say of a blast `radius` metres wide that takes a while to dig its
--- hole, as wide ones do on fine land, or nil. `read` is what `World.read`
--- answers.
function Build.slow_blast(radius: number, read): string?
	if read.flat or read.blocks then
		return nil
	end
	local seconds = Core.blast_seconds(radius, read.spacing or Core.DETAIL, 60)
	if seconds < 1.5 then
		return nil
	end
	return `A blast of {Kit.figure(radius)} m takes about {Kit.count(math.floor(seconds + 0.5), "second")} to dig its whole hole, as this land is so fine. A smaller blast is quicker, and so is land with its samples further apart.`
end

--- Gives a game with no rules yet the ones to start with, so what its
--- diggers, shops and rocks go by is there to change. `read` is what
--- `World.read` answers. Answers what to say, or nil when it has some.
function Build.first_rules(edits: { any }, read): string?
	if read.site then
		return nil
	end
	local land = read.land
	local host = if read.flat then read.mine and read.mine.object elseif land and not land.endless then land.id else nil
	local _, shared = Build.rules(edits, { ground = read.ground, tools = read.tools, bags = read.bags }, host)
	return "Your game had no digging rules, so it starts with plain ones: change what each ground gives, the tools and the bags with set_rules."
		.. (if shared then " " .. shared else "")
end

---------------------------------------------------------------------------
-- Land
---------------------------------------------------------------------------

--- Adds a piece of flat land `size` metres across that can be dug `deep`
--- metres down, where its players stand and in place of a plain floor
--- there. Answers the land, as `World.planes` lists one, and what to say
--- about the floor.
function Build.land(edits: { any }, size: number, deep: number)
	local place = Place.land()
	for _, plane in World.planes() do
		if plane.endless and place.on == plane.id then
			Kit.stop(`{plane.name}, under the player, is endless land, which can't be dug. {World.ENDLESS}`)
		end
	end
	local note
	if place.floor then
		local half = size / 2
		note = Place.clear(edits, place.floor, place.x - half, place.x + half, place.z - half, place.z + half)
	end
	local id = Build.object(edits, "digging-land", "Digging land", {
		shape = { text = "plane" },
		position = { vector3 = { place.x, place.top, place.z } },
		scale = { vector3 = { size, 1, size } },
		min_height = { number = -deep },
		max_height = { number = 100 },
	})
	return {
		id = id,
		name = "Digging land",
		position = { place.x, place.top, place.z },
		scale = { size, 1, size },
		size = { size, size },
		low = -deep,
		high = 100,
		endless = false,
		fresh = true,
	},
		note
end

--- Lays what is under the land: its layers, its ore, digs that keep their
--- own shape and the grounds nothing digs.
function Build.under(edits: { any }, land: string, layers: string?, veins: string?, never: { string }?)
	for key, text in { dig_layers = layers, dig_veins = veins } do
		if #text > 2048 then
			Kit.stop(`The {if key == "dig_layers" then "layers" else "ores"} take {#text} characters and land keeps at most 2048: take some out.`)
		end
		if text == "" then
			table.insert(edits, Kit.clear(land, key))
		else
			table.insert(edits, Kit.set(land, key, { text = text }))
		end
	end
	if (layers or "") ~= "" or (veins or "") ~= "" then
		table.insert(edits, Kit.set(land, "dig_sheer", { bool = true }))
	end
	if never then
		if #never == 0 then
			table.insert(edits, Kit.clear(land, "dig_leaves"))
		else
			table.insert(edits, Kit.set(land, "dig_leaves", { text = table.concat(never, ", ") }))
		end
	end
end

--- What the land `leaves` standing once its rules go from `before` to
--- `after`: the grounds nothing digs now, and the ones the game chose to
--- keep itself, which no rule had asked for. `before` is nil for land with
--- no rules yet.
function Build.leaves(leaves: string?, before: string?, after: string): { string }
	local out = Build.never(after)
	local asked = if before then Build.never(before) else {}
	for word in string.gmatch(leaves or "", "[^,;]+") do
		local name = Grounds.named(word)
		if name and not table.find(asked, name) and not table.find(out, name) then
			table.insert(out, name)
		end
	end
	return out
end

--- Every ground the rules `text` say nothing digs.
function Build.never(text: string): { string }
	local rules, out = (Core.read_ground(text, Grounds.KNOWN)), {}
	for _, row in rules.rows do
		if row.never then
			table.insert(out, row.name)
		end
	end
	return out
end

--- Where a thing `x`, `z` metres from the middle of the land stands: its
--- height in the world. 0 in a flat game, or with no land to ask.
function Build.height(land, x: number, z: number): number
	if land == nil or World.flat() then
		return 0
	end
	return World.heights(land, { { x, z } })[1] or land.position[2]
end

-- The ways round the player a new thing tries, as parts of how far to the
-- right and ahead of them it was asked for.
local TRIES = { { 1, 1 }, { -1, 1 }, { 1.6, 0.2 }, { -1.6, 0.2 }, { 1, 2 }, { -1, 2 }, { 1, -1 }, { -1, -1 } }

--- A place near the game's player, `right` and `ahead` metres off, on the
--- ground: x, y, z. A thing `wide` and `deep` metres across goes to
--- another side of them when something stands there.
function Build.near(land, right: number, ahead: number, wide: number?, deep: number?): (number, number, number)
	local on = Place.footing()
	if World.flat() then
		local metre = Place.metre()
		if on == nil then
			return right * metre, ahead * metre, 0
		end
		local x, floor = on.x + right * metre, on.floor
		if floor and x > floor.x1 - 2 * metre and on.x - right * metre > floor.x0 then
			x = on.x - right * metre
		end
		-- Side-on, things stand on the ground; from above, beside the player.
		return x, if World.pulls() then on.feet else on.y + ahead * metre, 0
	end
	local px, pz = 0, 0
	if on then
		px, pz = on.x, on.z
	elseif land then
		px, pz = land.position[1], land.position[3]
	end
	local usable = land ~= nil and not land.endless
	local function ground(x, z)
		if usable then
			local half = { land.size[1] / 2, land.size[2] / 2 }
			local lx = math.clamp(x - land.position[1], -half[1] + 1, half[1] - 1)
			local lz = math.clamp(z - land.position[3], -half[2] + 1, half[2] - 1)
			local height = if land.fresh then land.position[2] else World.heights(land, { { lx, lz } })[1]
			if height then
				return land.position[1] + lx, height, land.position[3] + lz
			end
		end
		return x, if on then on.feet else 0, z
	end
	local first
	for _, try in TRIES do
		local x, y, z = ground(px + right * try[1], pz - ahead * try[2])
		first = first or { x, y, z }
		if wide == nil or Place.clear_at(x, y, z, wide, deep or wide) then
			return x, y, z
		end
	end
	return first[1], first[2], first[3]
end

---------------------------------------------------------------------------
-- Things a digger needs
---------------------------------------------------------------------------

-- What flies from a bite, and from a blast.
local PUFFS = {
	dust = {
		id = "dig-dust",
		name = "Dig dust",
		definition = {
			name = "Dig dust",
			rate = 0,
			lifetime = { 0.35, 0.8 },
			speed = { 1.2, 3.2 },
			spread_angle = 75,
			acceleration = { 0, -5, 0 },
			drag = 2,
			size = { { 0, 0.1 }, { 0.3, 0.32 }, { 1, 0.5 } },
			colour = "#b59a78ff",
			transparency = { { 0, 0.25 }, { 0.5, 0.55 }, { 1, 1 } },
			light_influence = 1,
			rot_speed = { -90, 90 },
			rotation = { 0, 360 },
		},
		size = 0.4,
	},
	burst = {
		id = "dig-blast",
		name = "Blast burst",
		definition = {
			name = "Blast burst",
			rate = 0,
			lifetime = { 0.5, 1.5 },
			speed = { 4, 13 },
			spread_angle = 85,
			acceleration = { 0, -7, 0 },
			drag = 2.4,
			size = { { 0, 0.4 }, { 0.25, 1.5 }, { 1, 2.6 } },
			colour = { { 0, "#ffe2a0ff" }, { 0.12, "#ff9340ff" }, { 0.35, "#6d5c50ff" }, { 1, "#3a3431ff" } },
			brightness = 1.6,
			transparency = { { 0, 0 }, { 0.4, 0.35 }, { 1, 1 } },
			light_influence = 0.6,
			rotation = { 0, 360 },
		},
		size = 0.8,
	},
}

-- The same particles in a flat game drawn in pixels: as big and as fast
-- for its size.
local function sized(definition)
	local metre = Place.metre()
	if metre == 1 then
		return definition
	end
	local out = table.clone(definition)
	out.speed = { definition.speed[1] * metre, definition.speed[2] * metre }
	out.acceleration = { 0, definition.acceleration[2] * metre, 0 }
	out.size = {}
	for n, step in definition.size do
		out.size[n] = { step[1], step[2] * metre }
	end
	return out
end

--- The object whose particles fly from every bite (`dust`) or blast
--- (`burst`), made the first time. A game keeps one for all its diggers.
--- Answers its id.
function Build.puff(edits: { any }, kind: string): string
	local puff = PUFFS[kind]
	if not World.has(puff.id) then
		table.insert(edits, { edit = "set_particle_emitter", emitter = puff.id, definition = sized(puff.definition) })
		local settings = {
			particle_emitter = { particle_emitter = puff.id },
			position = at(0, if World.flat() then 0 else -1000, 0),
			body = { text = "none" },
		}
		if World.flat() then
			settings.size = across(puff.size, puff.size)
			settings.visible = { bool = false }
		else
			settings.scale = { vector3 = { puff.size, puff.size, puff.size } }
		end
		Build.object(edits, puff.id, puff.name, settings)
	end
	return puff.id
end

local CONTROLS = {
	dig = { "Dig", { "mouse:left", "key:e", "key:k" }, { "pad:right_trigger", "pad:west" } },
	next_tool = { "Next tool", { "key:q", "key:tab", "key:r" }, { "pad:right_bumper", "pad:up" } },
	place_ground = { "Put ground back", { "mouse:right", "key:v" }, { "pad:left_trigger", "pad:east" } },
	detect = { "Listen for ore", { "key:g", "key:h" }, { "pad:left_bumper", "pad:down" } },
	throw_charge = { "Throw a charge", { "key:f", "key:t" }, { "pad:north", "pad:left" } },
	sell = { "Sell", { "key:e", "key:x" }, { "pad:west", "pad:right" } },
	buy_tool = { "Buy the next tool", { "key:1", "key:u" }, { "pad:up", "pad:north" } },
	buy_bag = { "Buy the next bag", { "key:2", "key:i" }, { "pad:right", "pad:east" } },
	buy_charge = { "Buy a charge", { "key:3", "key:o" }, { "pad:down", "pad:left" } },
}

--- The controls `ids` in the game, on keys and buttons nothing else uses.
function Build.controls(edits: { any }, ids: { string })
	for _, id in ids do
		local control = CONTROLS[id]
		Kit.add(edits, World.control(id, control[1], control[2], control[3]))
	end
end

--- How players aim: with the pointer in a flat game and in one whose camera
--- looks on from outside, else where the camera looks.
function Build.aims(): string
	if World.flat() then
		return "pointer"
	end
	local looks = #World.with("camera.first_person") + #World.with("camera.third_person") > 0
	return if not looks and #World.with("camera.fixed") + #World.with("camera.orbit") > 0 then "pointer" else "camera"
end

--- Makes `object` dig, carry and, when `how` says so, put ground back,
--- hear ore and throw charges. What `how` leaves out stays as it is.
--- Answers all its digger's settings.
function Build.digger(edits: { any }, object: string, how: { [string]: any }): { [string]: any }
	local has, bag
	for _, part in World.parts() do
		if part.object == object then
			has = if part.kind == "digger" then part else has
			bag = if part.kind == "bag" then part else bag
		end
	end
	local settings = {
		world = if World.flat() then "two_d" else "three_d",
		aim = how.aim or (has and has.settings.aim) or Build.aims(),
		dust = if has and has.settings.dust then has.settings.dust else Build.puff(edits, "dust"),
	}
	for _, key in { "own_tool", "seat", "always", "eye_height", "power_times", "throws", "when_full", "detect_reach", "charge" } do
		if how[key] ~= nil then
			settings[key] = how[key]
		end
	end
	-- An action with no name is one it can't do.
	for key, action in { puts_back = "place_action", detects = "detect_action" } do
		local now = has and has.settings[action]
		if how[key] == false then
			settings[action] = ""
		elseif how[key] and now == "" then
			settings[action] = if key == "detects" then "detect" else "place_ground"
		end
	end
	Kit.add(edits, Kit.give(object, "digger", settings, has))
	if not bag then
		Kit.add(edits, Kit.give(object, "bag", {}, nil))
	end
	if how.player then
		local ids = { "dig", "next_tool" }
		if how.puts_back then
			table.insert(ids, "place_ground")
		end
		if how.detects then
			table.insert(ids, "detect")
		end
		if how.charge then
			table.insert(ids, "throw_charge")
		end
		if settings.aim == "steer" then
			Kit.add(edits, World.control("left", "Left", { "key:a", "key:left" }, { "pad:left" }))
			Kit.add(edits, World.control("right", "Right", { "key:d", "key:right" }, { "pad:right" }))
			Kit.add(edits, World.control("down", "Down", { "key:s", "key:down" }, { "pad:down" }))
			Kit.add(edits, World.control("up", "Up", { "key:w", "key:up" }, { "pad:up" }))
		end
		Build.controls(edits, ids)
	end
	local all = if has then table.clone(has.settings) else {}
	for key, value in settings do
		all[key] = value
	end
	return all
end

--- A charge diggers throw: a stick with a fuse, kept out of play, which
--- the game makes copies of. Answers its id, its name and the settings it
--- had before, none for a new one.
function Build.charge(edits: { any }, settings: { [string]: any }): (string, string, { [string]: any })
	local has
	for _, part in World.parts("charge") do
		has = has or (part.template and part or nil)
	end
	settings.world = if World.flat() then "two_d" else "three_d"
	settings.burst = if has and has.settings.burst then has.settings.burst else Build.puff(edits, "burst")
	if has then
		Kit.add(edits, Kit.give(has.object, "charge", settings, has))
		return has.object, has.name, has.settings
	end
	local look
	if World.flat() then
		look = { size = across(0.3, 0.55), body = { text = "dynamic" }, colour = { colour = "#d8412fff" } }
	else
		look = {
			shape = { text = "capsule" },
			scale = { vector3 = { 0.16, 0.27, 0.16 } },
			body = { text = "dynamic" },
			colour = { colour = "#d8412fff" },
		}
	end
	look.template = { bool = true }
	look.position = at(0, 0, 0)
	local id = Build.object(edits, "dig-charge", "Dig charge", look)
	if not World.flat() then
		Build.object(edits, "dig-charge-band", "Band", round(0, 0.2, 0, 1.2, 0.5, "#2b2320"), id)
		Build.object(edits, "dig-charge-fuse", "Fuse", round(0.1, 1.15, 0, 0.2, 0.6, "#e9c46a"), id)
	end
	Kit.add(edits, Kit.give(id, "charge", settings, nil))
	return id, "Dig charge", {}
end

--- A barrel that waits for another blast, or for whatever lights it,
--- standing at `x, y, z`.
function Build.barrel(edits: { any }, x: number, y: number, z: number, settings: { [string]: any }): string
	settings.waits = true
	settings.world = if World.flat() then "two_d" else "three_d"
	settings.burst = Build.puff(edits, "burst")
	local id
	if World.flat() then
		id = Build.object(edits, "blast-barrel", "Blast barrel", {
			size = across(0.8, 1.1),
			position = at(x, y + 0.55 * Place.metre(), 0),
			body = { text = "dynamic" },
			colour = { colour = "#c0392bff" },
		})
	else
		id = Build.object(edits, "blast-barrel", "Blast barrel", {
			shape = { text = "capsule" },
			scale = { vector3 = { 0.72, 0.53, 0.72 } },
			position = at(x, y + 0.54, z),
			body = { text = "dynamic" },
			colour = { colour = "#c0392bff" },
		})
		-- Two hoops round it, and a flat lid and foot it stands on.
		for _, hoop in { { "Top hoop", 0.34 }, { "Foot hoop", -0.34 } } do
			Build.object(edits, "blast-barrel-hoop", hoop[1], round(0, hoop[2], 0, 1.1, 0.36, "#3a3a40"), id)
		end
		for _, flat in { { "Lid", 0.9 }, { "Foot", -0.9 } } do
			Build.object(edits, "blast-barrel-end", flat[1], round(0, flat[2], 0, 0.8, 0.24, "#3a3a40"), id)
		end
	end
	Kit.add(edits, Kit.give(id, "charge", settings, nil))
	return id
end

local WOOD, DARK, STONE, CLOTH, PALE, GOLD = "#a8743f", "#5b3d24", "#8b8781", "#c8472f", "#f1e6cf", "#f2b632"

-- The same stall for a flat game: a counter under a striped awning, with a
-- sign, drawn behind whoever stands at it.
local function flat_stall(edits, x, y): string
	local metre = Place.metre()
	local id = Build.object(edits, "dig-depot", "Dig depot", {
		size = across(3, 0.9),
		position = at(x, y + 0.45 * metre, 0),
		body = { text = "none" },
		colour = { colour = WOOD .. "ff" },
		layer = { int = -1 },
	})
	local function part(stem, name, px, py, wide, high, colour, layer)
		Build.object(edits, `dig-depot-{stem}`, name, {
			size = across(wide, high),
			position = at(px * metre, py * metre, 0),
			body = { text = "none" },
			colour = { colour = colour .. "ff" },
			layer = { int = layer },
		}, id)
	end
	part("back", "Back", 0, 1, 2.8, 1.1, "#3f2a1a", -3)
	for n, side in { -1, 1 } do
		part(`post-{n}`, "Post", side * 1.4, 0.75, 0.14, 2.4, DARK, -2)
	end
	part("top", "Counter top", 0, 0.5, 3.2, 0.14, DARK, 0)
	for n = 1, 6 do
		part(`cloth-{n}`, "Awning", -1.5 + (n - 1) * 0.6, 1.85, 0.6, 0.5, if n % 2 == 1 then CLOTH else PALE, 0)
	end
	part("sign", "Sign", 0, 2.4, 1.3, 0.5, DARK, 0)
	part("coin", "Coin", 0, 2.4, 0.3, 0.3, GOLD, 1)
	part("ore", "Ore", 0.95, 0.72, 0.5, 0.3, GOLD, 0)
	return id
end

--- A stall that buys what players dig and sells tools and bags, standing
--- at `x, y, z`. Answers its id.
function Build.stall(edits: { any }, x: number, y: number, z: number): string
	if World.flat() then
		return flat_stall(edits, x, y)
	end
	local solid = { body = { text = "static" } }
	local id = Build.object(edits, "dig-depot", "Dig depot", box(x, y + 0.12, z, 3.6, 0.24, 2.6, STONE, solid))
	-- Its parts are placed from the slab's own middle, in the slab's own
	-- sizes, so the whole stall moves and turns as one.
	local function part(stem, name, px, py, pz, wide, high, deep, colour, more)
		local settings =
			box(px / 3.6, py / 0.24, pz / 2.6, wide / 3.6, high / 0.24, deep / 2.6, colour, more)
		Build.object(edits, `dig-depot-{stem}`, name, settings, id)
	end
	part("counter", "Counter", 0, 0.62, 0.55, 2.9, 1, 0.7, WOOD, solid)
	part("top", "Counter top", 0, 1.17, 0.55, 3.1, 0.1, 0.9, DARK, solid)
	for n, side in { -1, 1 } do
		part(`post-{n}`, "Post", side * 1.6, 1.5, 0.95, 0.16, 2.75, 0.16, DARK, solid)
		part(`back-{n}`, "Back post", side * 1.6, 1.65, -1.05, 0.16, 3.05, 0.16, DARK, solid)
	end
	for n = 1, 6 do
		part(`cloth-{n}`, "Awning", -1.5 + (n - 1) * 0.6, 2.98, 0, 0.6, 0.12, 2.7, if n % 2 == 1 then CLOTH else PALE)
	end
	part("sign", "Sign", 0, 2.45, 1.02, 1.5, 0.62, 0.1, DARK)
	part("coin", "Coin", 0, 2.45, 1.1, 0.42, 0.42, 0.08, GOLD, { shape = { text = "sphere" } })
	part("crate", "Crate", 1.15, 0.5, -0.6, 0.75, 0.75, 0.75, WOOD, solid)
	part("ore", "Ore", 1.15, 0.92, -0.6, 0.55, 0.35, 0.55, GOLD, { shape = { text = "sphere" } })
	part("scales", "Scales", -0.95, 1.36, 0.55, 0.5, 0.28, 0.4, STONE)
	return id
end

--- Makes `object` buy what players dig and sell them tools and bags.
function Build.depot(edits: { any }, object: string, how: { [string]: any })
	local has
	for _, part in World.parts("depot") do
		has = if part.object == object then part else has
	end
	local settings = { world = if World.flat() then "two_d" else "three_d" }
	for _, key in { "reach", "sells_itself", "charge_price", "price_times", "money" } do
		if how[key] ~= nil then
			settings[key] = how[key]
		end
	end
	Kit.add(edits, Kit.give(object, "depot", settings, has))
	local ids = {}
	if not (how.sells_itself or (has and has.settings.sells_itself)) then
		table.insert(ids, "sell")
	end
	table.insert(ids, "buy_tool")
	table.insert(ids, "buy_bag")
	if (how.charge_price or (has and has.settings.charge_price) or 0) > 0 then
		table.insert(ids, "buy_charge")
	end
	Build.controls(edits, ids)
end

---------------------------------------------------------------------------
-- A flat game's mine
---------------------------------------------------------------------------

-- How many cells down a mine with the ore `veins` goes, each `metres` deep:
-- past where its lowest ore starts to be common, and 100 at the least.
local function deep_enough(veins: string?, metres: number): number
	local lowest = 0
	for _, vein in (Core.read_veins(veins or "", Grounds.KNOWN)) do
		local to = if vein.to and vein.to < 1000 then vein.to else vein.from + 20
		lowest = math.max(lowest, to)
	end
	return math.clamp(math.ceil((lowest + 5) / metres), 100, 5000)
end

--- Makes or changes the mine of a flat game. `how` is {layers, veins, wide,
--- deep, cell, caves, seed}. New ore makes it deeper when it lies lower than
--- the mine goes. Answers the mine, as `World.parts` lists one,
--- and what to say about the floor it took room from.
function Build.mine(edits: { any }, how: { [string]: any })
	local mine = World.parts("flat_mine")[1]
	local settings = {}
	for _, pair in {
		{ "layers", "layers" },
		{ "veins", "veins" },
		{ "wide", "wide" },
		{ "deep", "deep" },
		{ "caves", "caves" },
		{ "seed", "seed" },
		{ "cell", "cell_size" },
		{ "cell_metres", "cell_metres" },
	} do
		if how[pair[1]] ~= nil then
			settings[pair[2]] = how[pair[1]]
		end
	end
	for _, key in { "layers", "veins" } do
		if settings[key] and #settings[key] > 1000 then
			Kit.stop(`The {if key == "layers" then "layers" else "ores"} take {#settings[key]} characters and a flat mine keeps at most 1000: take some out.`)
		end
	end
	local object, note, made_at
	local metres = settings.cell_metres or mine and mine.settings.cell_metres or 1
	local wants = deep_enough(settings.veins or mine and mine.settings.veins or Defaults.mine_veins, metres)
	if settings.deep == nil and (mine == nil or settings.veins) and wants > (mine and mine.settings.deep or 0) then
		settings.deep = wants
	end
	if mine then
		object, made_at = mine.object, mine.position
		if settings.deep and settings.deep > (mine.settings.deep or 100) and how.deep == nil then
			note = `{mine.name} goes {settings.deep} blocks down now, to where its lowest ore lies.`
		end
	else
		local place = Place.mine(settings.wide, settings.cell_size)
		settings.wide, settings.cell_size = place.wide, place.cell
		local size = place.cell
		local bottom = place.top - ((settings.deep or 100) + 1) * size
		if place.floor then
			local half = (place.wide / 2 + 1) * size
			note = Place.clear(edits, place.floor, place.x - half, place.x + half, 0, 0, bottom)
		end
		object = Build.object(edits, "flat-mine", "Mine", { position = at(place.x, place.top, 0) })
		made_at = { place.x, place.top }
		local cell = Build.object(edits, "mine-cell", "Mine cell", {
			template = { bool = true },
			body = { text = "fixed" },
			size = { vector = { size, size } },
			position = at(0, 0, 0),
			colour = { colour = "#8a8a8aff" },
		})
		Kit.add(edits, Kit.give(cell, "deposit", { ground = "Rock", bites = 1, shrinks = false }, nil))
		settings.cell = cell
	end
	Kit.add(edits, Kit.give(object, "flat_mine", settings, mine))
	local all = if mine then table.clone(mine.settings) else {}
	for key, value in settings do
		all[key] = value
	end
	return { object = object, name = if mine then mine.name else "Mine", position = made_at, settings = all }, note
end

Build.DEFAULTS = Defaults

return Build
