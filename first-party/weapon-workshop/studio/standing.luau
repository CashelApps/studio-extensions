-- The weapon on its stand: a still copy of one build in the open game, with
-- its parts where they go and its finish on, for the pages' pictures and as a
-- showpiece the game can keep. Its parts are objects of their own inside the
-- weapon, so the Studio's own handles can move one, and where it is put is
-- its slot's new place.

local Rules = require("game/rules")
local Mounts = require("game/mounts")
local common = require("./common")
local game = require("./game")
local night = require("./night")
local placing = require("./placing")
local sizes = require("./sizes")
local standing_flat = require("./standing_flat")
local target = require("./target")
local util = require("./util")

local standing = {
	--- The stand's group, and what every object on it starts with.
	ID = "weapon_stand",
}

-- How high the weapon's own place is over the ground, and how many objects
-- one look may be made of.
local HIGH, MOST = 0.36, 60

-- What the weapon stands on: a low plate, and a stem behind the weapon's
-- middle that holds it up. It is kept close to the weapon, so the pages'
-- pictures, which frame everything on the stand, come in close too.
local BASE = {
	{ id = "base", name = "Plate", colour = "#1f2428", position = { 0, 0.01, 0 }, scale = { 0.42, 0.02, 0.2 } },
	{ id = "base_stem", name = "Stem", colour = "#3b434a", position = { 0, 0.22, 0.05 }, scale = { 0.03, 0.4, 0.014 } },
}

-- The settings that say how an object looks.
local LOOKS = {
	"shape", "colour", "color", "material", "material_tint", "material_slots", "glow_strength", "glow_colour",
	"visible", "cast_shadow", "receive_shadow", "animation", "text",
}

local rad = math.pi / 180

--------------------------------------------------------------------------------
-- Turns, as a scene writes them
--------------------------------------------------------------------------------

-- A scene's turn is about y, then x, then z, each about the object's own
-- axes as the ones before left them; the kit's is about x, then y, then z.

--- The turn `{ x, y, z, w }` of a scene's three angles.
function standing.turn(degrees)
	local function about(axis, angle)
		local out = { 0, 0, 0, math.cos(angle * rad / 2) }
		out[axis] = math.sin(angle * rad / 2)
		return out
	end
	return Mounts.both(about(2, degrees[2]), Mounts.both(about(1, degrees[1]), about(3, degrees[3])))
end

--- The three angles a scene writes a turn as.
function standing.degrees(turn)
	local x, y, z, w = turn[1], turn[2], turn[3], turn[4]
	local up = math.clamp(2 * (x * w - y * z), -1, 1)
	local about_x, about_y, about_z = math.asin(up), 0, 0
	if math.abs(up) < 0.999999 then
		about_y = math.atan2(2 * (x * z + y * w), 1 - 2 * (x * x + y * y))
		about_z = math.atan2(2 * (x * y + z * w), 1 - 2 * (x * x + z * z))
	else
		about_y = math.atan2(-2 * (x * z - y * w), 1 - 2 * (y * y + z * z))
	end
	return { about_x / rad, about_y / rad, about_z / rad }
end

local function short(value: number): number
	local out = math.floor(value * 10000 + 0.5) / 10000
	return if out == 0 then 0 else out
end

local function shorts(list)
	return { short(list[1]), short(list[2]), short(list[3]) }
end

-- The edits that put `object` at a place in its parent's space.
local function settle(object: string, place)
	local size = short(place.size)
	return {
		common.set(object, "position", shorts(place.at)),
		common.set(object, "rotation", shorts(standing.degrees(place.turn))),
		common.set(object, "scale", { size, size, size }),
	}
end

--------------------------------------------------------------------------------
-- Copies of looks
--------------------------------------------------------------------------------

-- What a finish paints an object with.
local function painted(finish, which: string?)
	local out = {}
	if not finish or not which or which == "none" then
		return out
	end
	local colours = finish.colours or {}
	out.material_tint = colours[which] or colours.main
	out.material = finish.material
	if colours.glow then
		out.glow_strength = finish.glow or 1
		out.glow_colour = colours.glow
	end
	return out
end

-- Adds a still copy of `from`, an object of the game, as `id` inside
-- `parent`, with everything inside it. `count` is how many were made so far.
local function copy(edits, from, id: string, name: string, parent: string, place, finish, which: string?, count: number): number
	common.join(edits, common.create({ id = id, name = name, parent = parent }))
	if place then
		common.join(edits, settle(id, place))
	else
		for _, key in { "position", "rotation", "scale" } do
			local value = util.three(from.settings[key])
			if value then
				table.insert(edits, common.set(id, key, value))
			end
		end
	end
	local paint = painted(finish, which)
	for _, key in LOOKS do
		local value = paint[key]
		if value == nil then
			value = from.settings[key]
		end
		if value ~= nil then
			table.insert(edits, common.set(id, key, value))
		end
	end
	local slots = {}
	for slot in from.bind do
		table.insert(slots, slot)
	end
	table.sort(slots)
	for _, slot in slots do
		if type(from.bind[slot]) == "string" and slot ~= "script" then
			table.insert(edits, { edit = "bind_asset", object = id, slot = slot, asset = from.bind[slot] })
		end
	end
	count += 1
	for _, child in game.objects() do
		if child.parent == from.id and count < MOST then
			local _, part = game.behaviour_of(child, common.KINDS.part)
			local paints = part and part.settings.paints
			count = copy(edits, child, `{id}_{count}`, child.name, id, nil, finish, if paints and paints ~= "none" then paints else which, count)
		end
	end
	return count
end

--------------------------------------------------------------------------------
-- The stand
--------------------------------------------------------------------------------

--- The object that shows the part in `slot` on the stand.
function standing.part_id(slot: string): string
	return `{standing.ID}_{slot}`
end

--- The stand in the game now, or nil.
function standing.find()
	return game.object(standing.ID)
end

--- Edits that take the stand out, and the moves its target plays.
function standing.remove()
	local edits = if standing.find() then { { edit = "delete_objects", objects = { standing.ID } } } else {}
	return common.join(edits, target.quiet(standing.ID))
end

-- Where a flat game's stand has its middle: where it was put, or a new place.
local function flat_middle(group)
	local at = group and util.three(group.settings.position)
	return if at then { at[1], at[2] } else standing_flat.spot()
end

--- `show` for a flat game, whose weapons are pictures.
function standing.show_flat(book, build, shot)
	local group = standing.find()
	local middle = flat_middle(group)
	local shown, why, says, landed = standing_flat.show(book, build, standing.ID, middle, shot)
	if not shown then
		return nil, why
	end
	local edits = standing.remove()
	common.join(edits, shown)
	return edits, nil, says, landed
end

-- How far in front of the weapon's own place its middle is, by the places its
-- slots have on it.
local function middle_of(weapon): number
	local front, back = 0, 0
	for _, mount in weapon.mounts or {} do
		local along = type(mount) == "table" and type(mount.at) == "table" and tonumber(mount.at[3]) or 0
		front, back = math.min(front, along), math.max(back, along)
	end
	return -(front + back) / 2
end

-- Where the target goes beside the weapon `held` holds, and what `edits`, which
-- stand the weapon up, make of it: how far it reaches, and where shots leave it.
local function beside(book, build, edits, held: string, object, along: number)
	local measure = sizes.after(edits)
	local _, gun = game.behaviour_of(object, "weapon")
	local muzzle = util.three(gun and gun.settings.muzzle)
	local box = measure(held) or { low = { 0, 0, -0.45 }, high = { 0, 0, 0.45 } }
	-- A barrel part goes on where shots left it, and carries that out to its end.
	local tip = if muzzle then muzzle[3] else box.low[3]
	local front = tip
	for _, slot in Rules.open_slots(book, build) do
		local place = build.parts[slot.id] and Mounts.part(book, build, slot.id)
		local part = place and not place.point and measure(standing.part_id(slot.id))
		if part then
			local long = part.high[3] - part.low[3]
			if muzzle and math.abs(place.at[3] - muzzle[3]) < 0.04 and math.abs(place.at[2] - muzzle[2]) < 0.03 then
				tip = math.min(tip, place.at[3] - long)
			end
			front = math.min(front, place.at[3] - long / 2)
		end
	end
	return {
		id = held,
		at = { along, HIGH, 0 },
		turn = -90,
		front = along - math.min(front, tip),
		back = along - box.high[3],
		tip = along - tip,
		muzzle = HIGH + (if muzzle then muzzle[2] else 0.05),
		moves = object.settings.animation ~= nil and object.settings.animation ~= "",
	}
end

--- Edits that stand `build` near where the player starts, or where the stand
--- is now, and what couldn't be shown. Nil and why when nothing can. With `shot`
--- (its `stats`, what they were `before` and how `far` off it is shot at) the
--- target stands beside it, and what that shows comes next, in words. Last is
--- where to look at it all from, straight at its front, for a page's live view.
function standing.show(book, build, shot)
	if common.flat() then
		return standing.show_flat(book, build, shot)
	end
	local weapon = book.weapon[build.weapon]
	local object = weapon.look and weapon.look.object and game.object(weapon.look.object)
	if not object then
		return nil, `{weapon.name} has no object to show yet. Shape it a model, or choose its object on the Weapons page`
	end
	local edits, says = {}, {}
	local group = standing.find()
	local turn
	if group then
		-- Its place and its base stay as they were put.
		turn = (util.three(group.settings.rotation) or { 0, 0, 0 })[2]
		local gone, base = {}, {}
		for _, piece in BASE do
			base[`{standing.ID}_{piece.id}`] = true
		end
		for _, one in game.objects() do
			if one.parent == standing.ID and not base[one.id] then
				table.insert(gone, one.id)
			end
		end
		if #gone > 0 then
			table.insert(edits, { edit = "delete_objects", objects = gone })
		end
		common.join(edits, target.quiet(standing.ID))
	else
		local spot = placing.near(1)
		turn = spot.turn
		common.join(edits, common.create({ id = standing.ID, name = "Weapon stand", settings = { position = spot.at, rotation = { 0, spot.turn, 0 } } }))
		for _, piece in BASE do
			common.join(edits, common.create({
				id = `{standing.ID}_{piece.id}`,
				name = piece.name,
				parent = standing.ID,
				settings = { shape = "box", position = piece.position, scale = piece.scale, colour = piece.colour, body = "static", collider = "box" },
			}))
		end
	end
	-- In a game set for the dark it has a lamp, in front and above, so it can be
	-- seen as it is. Named after its base, apart from the slots.
	local lamp = { 0.2, HIGH + 0.7, -0.9 }
	local lit = night.lamp(1.15)
	if lit then
		common.join(edits, common.create({
			id = `{standing.ID}_base_lamp`,
			name = "Lamp",
			parent = standing.ID,
			settings = { light = "point", position = lamp, intensity = lit, light_colour = "#fff3e2", range = 3, cast_shadow = false },
		}))
	end
	-- From in front, a little above: its front is the side it is turned by.
	local look = { objects = { standing.ID }, yaw = (turn + 180) % 360, pitch = -6 }
	-- Its side is turned to whoever looks at the stand, muzzle to their left,
	-- its middle over the stand's.
	local finish = book.finish[build.finish or ""]
	local held = `{standing.ID}_weapon`
	local along = -middle_of(weapon)
	local count = copy(edits, object, held, weapon.name, standing.ID, { at = { along, HIGH, 0 }, turn = standing.turn({ 0, -90, 0 }), size = 1 }, finish, "main", 0)
	for _, slot in Rules.open_slots(book, build) do
		local part = book.part[build.parts[slot.id] or ""]
		if part then
			local model = part.look and part.look.object and game.object(part.look.object)
			local place = Mounts.part(book, build, slot.id)
			if not model then
				table.insert(says, `{part.name} has no object to show`)
			elseif not place or place.point then
				table.insert(says, `{part.name} goes on a point of the weapon's own model, so it shows only in play`)
			else
				count = copy(edits, model, standing.part_id(slot.id), part.name, held, place, finish, part.look.paint, count)
			end
		end
	end
	if shot then
		local more, words = target.show(standing.ID, { stats = shot.stats, before = shot.before, far = shot.far, weapon = beside(book, build, edits, held, object, along) })
		return common.join(edits, more), nil, says, words.says, look
	end
	return edits, nil, says, nil, look
end

--- Puts what a person moved on the stand into `kit`: each moved part's place
--- becomes its slot's. Gives the names of the slots that have a new one.
function standing.moved(kit, book, build, moved): { string }
	local names = {}
	local is_flat = common.flat()
	for _, move in moved or {} do
		local slot = string.match(tostring(move.object), `^{standing.ID}_(.+)$`)
		if slot and build.parts[slot] then
			local now = Mounts.part(book, build, slot)
			if now and not now.point then
				local position, rotation, scale = util.three(move.position), util.three(move.rotation), util.three(move.scale)
				if is_flat then
					-- Only its place: a flat game's pictures neither turn nor grow here.
					rotation, scale = nil, nil
					position = position and standing_flat.placed(book, build, slot, position, flat_middle(standing.find()), now)
				end
				local mount, holder = Mounts.to_be_at(book, build, slot, {
					at = position or now.at,
					turn = if rotation then standing.turn(rotation) else now.turn,
					size = if scale then (scale[1] + scale[2] + scale[3]) / 3 else now.size,
				})
				if mount then
					local list = if book.weapon[holder.id] == holder then "weapons" else "parts"
					local entry = common.need_entry(kit, list, holder.id)
					entry.mounts = entry.mounts or {}
					local turn, size = shorts(Mounts.degrees(mount.turn)), short(mount.size)
					local flat = turn[1] == 0 and turn[2] == 0 and turn[3] == 0
					entry.mounts[slot] = {
						at = shorts(mount.at),
						turn = if flat then nil else turn,
						size = if size == 1 then nil else math.clamp(size, 0.05, 20),
					}
					table.insert(names, book.slot[slot].name)
				end
			end
		end
	end
	return names
end

return standing
