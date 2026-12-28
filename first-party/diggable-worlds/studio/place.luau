-- Where digging goes in the game that is there already: under its player's
-- feet, in place of a plain floor, with room for falls and cameras to reach
-- the bottom. Changes nothing by itself: it adds edits.
local Core = require("game/core")
local Kit = require("./kit")
local World = require("./world")

local Place = {}

-- Everything here reads the game as the run found it, so it is read once.
local cache = {}

-- `n` to the millimetre, as a person would have typed it.
local function tidy(n: number): number
	return math.floor(n * 1000 + 0.5) / 1000
end

local function footing()
	local player = World.players()[1]
	if player == nil then
		return nil
	end
	local flat = World.flat()
	local x, y, z = player.position[1], player.position[2], player.position[3] or 0
	local size, scale = player.fields.size, player.scale or {}
	local tall = math.abs(if type(size) == "table" then size[2] or 1 else scale[2] or 1)
	-- A capsule is twice as tall as it is wide, and what has no shape of
	-- its own, such as a character's model, stands on its own place.
	local half = tall / 2
	if not flat then
		local shape = player.fields.shape or "none"
		half = if shape == "capsule" then tall elseif shape == "none" then 0 else tall / 2
		tall = if half > 0 then half * 2 else 1.8
	end
	local out = { x = x, y = y, z = z, tall = tall, feet = y - half }
	local met = World.below(player.id, x, y + tall * 0.1, z)
	-- Seen from above, what a flat game's player meets first going down is
	-- the wall of the room they are in: that is where their mine goes.
	if met and (not flat or out.feet - met.y < tall * 40) then
		out.feet, out.stands = tidy(met.y), met.object
		out.floor = World.floor(met.object, met.y)
	end
	return out
end

--- Where the game's first player stands, or nil with no player: {x, y, z,
--- tall, feet, floor}. `feet` is how high what's under them is, and `floor`
--- what that is, when it is a plain level floor that ground could replace.
function Place.footing()
	if cache.footing == nil then
		cache.footing = footing() or false
	end
	return cache.footing or nil
end

--- Takes the plain floor `floor` away where ground comes: from `x0` to `x1`
--- and `z0` to `z1`, or down to `low` in a flat game. What sticks out past
--- the ground stays. Answers what to say.
function Place.clear(edits: { any }, floor, x0: number, x1: number, z0: number, z1: number, low: number?): string
	if floor.tiles then
		return Place.clear_tiles(edits, floor, x0, x1, low or -math.huge)
	end
	local flat = World.flat()
	local pieces = {}
	local function piece(a, b, c, d)
		if b - a > 0.01 and d - c > 0.01 then
			table.insert(pieces, { a, b, c, d })
		end
	end
	piece(floor.x0, math.min(x0, floor.x1), floor.z0, floor.z1)
	piece(math.max(x1, floor.x0), floor.x1, floor.z0, floor.z1)
	if not flat then
		local from, to = math.max(x0, floor.x0), math.min(x1, floor.x1)
		piece(from, to, floor.z0, math.min(z0, floor.z1))
		piece(from, to, math.max(z1, floor.z0), floor.z1)
	end
	for n, at in pieces do
		local x, z = (at[1] + at[2]) / 2, (at[3] + at[4]) / 2
		local where = if flat then { vector = { x, floor.y } } else { vector3 = { x, floor.y, z } }
		local big = if flat
			then { vector = { at[2] - at[1], floor.high } }
			else { vector3 = { at[2] - at[1], floor.high, at[4] - at[3] } }
		local id = floor.id
		if n > 1 then
			id = World.new_id(floor.id)
			table.insert(edits, { edit = "create_object", object = id, name = floor.name, parent = { scene = World.scene() } })
			for key, value in floor.keeps do
				table.insert(edits, Kit.set(id, key, value))
			end
		end
		table.insert(edits, Kit.set(id, "position", where))
		table.insert(edits, Kit.set(id, if flat then "size" else "scale", big))
	end
	if #pieces > 0 then
		return `{floor.name}, the floor, now stops where the ground players dig begins.`
	end
	if floor.alone then
		table.insert(edits, { edit = "delete_objects", objects = { floor.id } })
		return `{floor.name}, the flat floor, made way for it.`
	end
	-- Something else the game needs is on it, such as a script, so it stays
	-- without its shape.
	table.insert(edits, Kit.clear(floor.id, "shape"))
	table.insert(edits, Kit.clear(floor.id, "body"))
	return `{floor.name}, the flat floor, made way for it: what it carries stays.`
end

--- Clears the tiles of the floor `floor` from `x0` to `x1` under its top
--- and above `low`.
function Place.clear_tiles(edits: { any }, floor, x0: number, x1: number, low: number): string
	local rows, size = string.split(floor.tiles, "/"), floor.tile
	for r, row in rows do
		local y = floor.top - (r - 0.5) * size
		if y < floor.y and y > low then
			local cells = {}
			for c = 1, #row do
				local x = floor.x0 + (c - 0.5) * size
				local keep = x < x0 or x > x1
				table.insert(cells, if keep then string.sub(row, c, c) else ".")
			end
			rows[r] = table.concat(cells)
		end
	end
	table.insert(edits, Kit.set(floor.id, "tiles", { text = table.concat(rows, "/") }))
	return `Made room for it in {floor.name}.`
end

--- Where new land goes: {x, top, z, floor, on}, `on` being what the player
--- stands on now.
function Place.land()
	local on = Place.footing()
	if on == nil then
		return { x = 0, top = 0, z = 0 }
	end
	local floor = on.floor
	return {
		x = math.floor(on.x + 0.5),
		-- In place of the floor, or else just under what the player stands
		-- on, so nobody starts inside the ground.
		top = math.floor((if floor then on.feet else on.feet - 0.1) * 100 + 0.5) / 100,
		z = math.floor(on.z + 0.5),
		floor = floor,
		on = on.stands,
	}
end

--- How long a metre is in a flat game: its digging rules say, or its tiles,
--- or its player's height in one measured in pixels. 1 in a 3D game.
function Place.metre(): number
	if not World.flat() then
		return 1
	end
	local site = World.site()
	if site then
		return site.settings.metre or 1
	end
	local on = Place.footing()
	local tile = on and on.floor and on.floor.tile
	if tile and on.tall / tile > 0.4 and on.tall / tile < 6 then
		return tile
	elseif on and (on.tall > 6 or on.tall < 0.3) then
		return math.max(math.floor(on.tall / 1.5 * 10 + 0.5) / 10, 0.01)
	end
	return 1
end

--- Whether a thing `wide` by `deep` metres can stand at `x, y, z`: nothing
--- is over it, and what is under it is about as high.
function Place.clear_at(x: number, y: number, z: number, wide: number, deep: number): boolean
	local player = World.players()[1]
	for _, corner in { { 0, 0 }, { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local met = World.below(player and player.id, x + corner[1] * wide / 2, y + 4, z + corner[2] * deep / 2)
		if met and math.abs(met.y - y) > 0.4 and met.y > y - 4 then
			return false
		end
	end
	return true
end

--- Where a new flat mine goes: {x, top, wide, cell, floor}. `wide` is how
--- many cells across were asked for, or nil; `cell` how big one is.
function Place.mine(wide: number?, cell: number?)
	local on = Place.footing()
	cell = cell or Place.metre()
	if on == nil then
		return { x = 0, top = 0, wide = wide or 40, cell = cell }
	end
	local floor = on.floor
	local x = on.x
	if floor then
		-- Inside the floor's own ends, on its own tiles.
		local across = math.floor((floor.x1 - floor.x0) / cell + 0.5)
		wide = wide or (if across >= 14 then math.min(40, across - 2) else 40)
		local half = (wide / 2 + 1) * cell
		if floor.x1 - floor.x0 >= half * 2 - 0.01 then
			local start = math.clamp(x - half, floor.x0, floor.x1 - half * 2)
			x = floor.x0 + math.floor((start - floor.x0) / cell + 0.5) * cell + half
		end
	end
	return { x = tidy(x), top = tidy(on.feet), wide = wide or 40, cell = cell, floor = floor }
end

--- How low players may dig: under the deepest ore and layer of `read`, or
--- its mine's last row. Nil with nothing to dig.
function Place.bottom(read): number?
	if read.flat then
		local mine = read.mine
		if mine == nil or mine.position == nil then
			return nil
		end
		return mine.position[2] - ((mine.settings.deep or 100) + 1) * (mine.settings.cell_size or 1)
	end
	local land = read.land
	if land == nil or land.endless then
		return nil
	end
	local deep = 20
	for _, vein in (Core.read_veins(read.veins, nil)) do
		deep = math.max(deep, (vein.to or vein.from or 0) + 20)
	end
	for _, stack in (Core.read_layers(read.layers, nil)) do
		local under = stack.top.thick or 0
		for _, layer in stack.layers do
			under += layer.thick or 0
		end
		deep = math.max(deep, under + 10)
	end
	return land.position[2] - math.max(deep, -(land.low or 0))
end

-- The parts of the game that stop short of `bottom`: {object, name, id,
-- kind, settings}.
local function stops(bottom: number)
	local out = {}
	for _, has in World.with("lives") do
		if (has.settings.fall_limit or -30) > bottom - 10 then
			has.fix = { fall_limit = { number = math.floor(bottom - 30) } }
			has.says = `{has.name} loses a life on falling below {Kit.figure(has.settings.fall_limit or -30)} m`
			table.insert(out, has)
		end
	end
	if World.flat() then
		for _, has in World.with("camera") do
			local lowest = has.settings.lowest
			if type(lowest) == "table" and lowest[2] > bottom + (has.high or 14) / 2 then
				has.fix = { lowest = { vector = { lowest[1], math.floor(bottom) } } }
				has.says = `{has.name} stops following at {Kit.figure(lowest[2])}`
				table.insert(out, has)
			end
		end
	end
	return out
end

--- Lets falls and cameras go down to `bottom`, where the ground ends.
--- Answers what to say, or nil when they do already.
function Place.reach_down(edits: { any }, bottom: number?): string?
	local names, seen = { lives = {}, camera = {} }, {}
	for _, has in if bottom then stops(bottom) else {} do
		local settings = studio.object()
		for key, value in has.fix do
			settings[key] = value
		end
		table.insert(edits, { edit = "configure_behaviour", object = has.object, behaviour = has.id, settings = settings })
		-- A row of dummies of one name is said once.
		if not seen[has.name] then
			seen[has.name] = true
			table.insert(names[has.kind], has.name)
		end
	end
	local says = {}
	if #names.lives > 0 then
		table.insert(says, `{Kit.join(names.lives)} can go down to the bottom of it without losing a life.`)
	end
	if #names.camera > 0 then
		table.insert(says, `{Kit.join(names.camera)} follows players down to the bottom of it.`)
	end
	return if #says > 0 then table.concat(says, " ") else nil
end

--- What stops short of `bottom`, in words.
function Place.short(bottom: number?): { string }
	local out = {}
	for _, has in if bottom then stops(bottom) else {} do
		if not table.find(out, has.says) then
			table.insert(out, has.says)
		end
	end
	for n, says in out do
		out[n] = says .. ", which is above the bottom of the ground: put the world or its layers in again, and it reaches the bottom."
	end
	return out
end

return Place
