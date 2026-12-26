-- Putting a weapon of the kit in the game's players' hands: in a 3D game the
-- thing their pack holds, in a flat one what their character fires.

local Rules = require("game/rules")
local common = require("./common")
local game = require("./game")
local shapes = require("./shapes")
local util = require("./util")

local holding = {}

-- The three things a pack can start with.
local HOLDS = { "holds_1", "holds_2", "holds_3" }

--- Edits that give `player` the workshop's own behaviour, with `settings`
--- where they have none yet.
function holding.player(player, settings)
	return common.behave(player, common.KINDS.player, "workshop", settings)
end

-- The nearest a first-person view draws, in metres: a stock held against the
-- cheek while aiming is closer than a camera's usual tenth of a metre.
local NEAR = 0.02

--- Edits that let each first-person camera see a weapon right up to the eye.
--- One that says how near it draws is left as it is.
function holding.eyes(edits)
	for _, object in game.objects() do
		if object.settings.camera == true and object.settings.near == nil and game.behaviour_of(object, "camera.first_person") then
			table.insert(edits, common.set(object.id, "near", NEAR))
		end
	end
end

--- The gun built into `player`'s body: its behaviour's id and itself. It
--- fires for the same press as one in their hand, so both would go off at
--- once. A swing, a throw and one that is the workshop's already don't count.
function holding.built_in(player)
	local on, weapon = game.behaviour_of(player, "weapon")
	if not on or game.behaviour_of(player, common.KINDS.gun) then
		return nil, nil
	end
	local settings = weapon.settings
	local kind = settings.kind or "hitscan"
	if (kind ~= "hitscan" and kind ~= "projectile") or settings.by_itself or (settings.fire or "fire") ~= "fire" then
		return nil, nil
	end
	return on, weapon
end

-- Whether `object` is a weapon a player holds or fires, so set-up can take it
-- without being asked: not a fist, a turret or a thing that is thrown.
local function held(object, held_ids, flat): boolean
	if game.behaviour_of(object, common.KINDS.gun) then
		return false
	end
	if flat then
		return object.player and game.behaviour_of(object, "shooter") ~= nil
	end
	local on, weapon = game.behaviour_of(object, "weapon")
	if not on then
		return false
	end
	local kind = weapon.settings.kind or "hitscan"
	if kind ~= "hitscan" and kind ~= "projectile" then
		return false
	end
	return held_ids[object.id] or object.player or game.behaviour_of(object, "holdable") ~= nil
end

--- The game's own weapons that aren't the workshop's yet: what players hold,
--- carry or fire.
function holding.guns(flat: boolean)
	local held_ids, out = {}, {}
	for _, object in game.objects() do
		local _, pack = game.behaviour_of(object, "pack")
		for _, name in HOLDS do
			if pack and type(pack.settings[name]) == "string" then
				held_ids[pack.settings[name]] = true
			end
		end
	end
	for _, object in game.objects() do
		if held(object, held_ids, flat) then
			table.insert(out, object)
		end
	end
	return out
end

--- Takes the gun `on` off `player`'s body.
function holding.put_away(edits, player, on)
	table.insert(edits, { edit = "detach_behaviour", object = player.id, behaviour = on })
	player.behaviours[on] = nil
end

--- The kind of weapon that suits one with these stats.
function holding.kind_for(stats): string
	local rate = stats.fire_rate or Rules.STAT.fire_rate.default
	if (stats.pellets or 1) > 1 then
		return "shotgun"
	elseif stats.automatic == false and (stats.magazine or Rules.STAT.magazine.default) <= 20 then
		return if rate <= 75 then "marksman" else "pistol"
	end
	return if rate >= 420 then "compact" elseif rate >= 150 then "rifle" else "pistol"
end

-- A small round shot for a flat weapon, kept out of play until it is fired.
local function shot(edits, taken)
	local id = "workshop_shot"
	if game.object(id) or taken[id] then
		return id
	end
	taken[id] = true
	common.join(edits, common.create({
		id = id,
		name = "Workshop shot",
		settings = {
			template = true,
			shape = "ball",
			size = { 0.28, 0.28 },
			colour = "#ffd86b",
			body = "dynamic",
			gravity_scale = 0,
			sensor = true,
			layer = 6,
		},
	}))
	local object = { id = id, behaviours = {} }
	common.join(edits, common.behave(object, "projectile", "fly", nil))
	common.join(edits, common.behave(object, "damage", "hurt", { hurts = "others" }))
	return id
end

--- Makes `object`, a character or a turret of a flat game, fire `weapon`. A
--- `shooter` it had is replaced, and its shot, its control and how it aims
--- are kept.
function holding.flat(edits, taken, object, weapon)
	local settings = {}
	local on, shooter = game.behaviour_of(object, "shooter")
	if on then
		local fires = shooter.settings.object
		settings.shot = if type(fires) == "string" then { object = fires } else nil
		settings.by_itself = shooter.settings.by_itself
		settings.fire_control = shooter.settings.fire
		if shooter.settings.aim == "nearest_player" or shooter.settings.aim == "among" then
			settings.aims = "at_nearest_player"
		end
		table.insert(edits, { edit = "detach_behaviour", object = object.id, behaviour = on })
		object.behaviours[on] = nil
	end
	if not game.behaviour_of(object, common.KINDS.blaster) then
		settings.shot = settings.shot or { object = shot(edits, taken) }
		common.join(edits, common.behave(object, common.KINDS.blaster, "blaster", settings))
	end
	common.join(edits, common.behave(object, common.KINDS.gun, "weapon", { weapon = weapon.id }))
end

--- Puts `weapon` in every player's hands, and says what came of it.
function holding.give(edits, weapon, flat: boolean, taken): { string }
	local players = game.players()
	if #players == 0 then
		return { "The game has no player yet, so nobody holds it" }
	end
	taken = taken or {}
	if flat then
		local had = {}
		for _, player in players do
			if game.behaviour_of(player, common.KINDS.gun) then
				table.insert(had, player.name)
			else
				holding.flat(edits, taken, player, weapon)
			end
			common.join(edits, holding.player(player, nil))
		end
		common.join(edits, common.controls({ "workshop", "workshop_here", "fire", "reload" }))
		if #had == #players then
			return { `{util.join(had)} already fires a workshop weapon and keeps it` }
		end
		return { "The player fires it" }
	end
	local full, away = {}, {}
	for _, player in players do
		local gun = holding.built_in(player)
		if gun then
			holding.put_away(edits, player, gun)
			table.insert(away, player.name)
		end
		local on, pack = game.behaviour_of(player, "pack")
		local free
		for _, name in HOLDS do
			local now = pack and pack.settings[name]
			if now == weapon.look.object then
				free = nil
				break
			end
			if not free and (now == nil or now == "") then
				free = name
			end
		end
		if free then
			common.join(edits, common.behave(player, "pack", "pack", { [free] = weapon.look.object }))
		elseif on then
			table.insert(full, player.name)
		end
		common.join(edits, holding.player(player, nil))
	end
	common.join(edits, common.controls({ "workshop", "workshop_here", "aim", "fire", "reload" }))
	local said = { if #full > 0
		then `{util.join(full)} already carries three things, so put it in their pack yourself`
		else "The player carries it" }
	if #away > 0 then
		table.insert(said, `The gun built into {util.join(away)} is gone, as both would fire at once`)
	end
	return said
end

--- A weapon of the kit made from `object`, which the game has: its own stats
--- kept, and places for parts worked out from where its muzzle is.
function holding.from_object(kit, object)
	local on, weapon = game.behaviour_of(object, "weapon")
	local shooter_on, shooter = game.behaviour_of(object, "shooter")
	local stats
	if on then
		stats = common.stats_of(weapon.settings)
	elseif shooter_on then
		local settings = shooter.settings
		stats = {
			fire_rate = math.clamp(math.floor(60 / math.max(tonumber(settings.reload) or 0.4, 0.04) + 0.5), Rules.STAT.fire_rate.min, Rules.STAT.fire_rate.max),
			range = tonumber(settings.range) or 12,
			shot_speed = tonumber(settings.speed) or 12,
			damage = 1,
			automatic = true,
		}
	else
		stats = {}
	end
	local name = object.name
	local entry = {
		id = common.new_id(kit, "weapons", name),
		number = common.next_number(kit, "weapons"),
		name = name,
		stats = stats,
		starts = {},
	}
	if shooter_on and not on then
		entry.slots = { "sight", "barrel", "magazine" }
		return entry
	end
	entry.look = { object = object.id }

	-- Where its parts go is a guess from its muzzle and its hand, to be put
	-- right on the stage.
	local muzzle = util.three(weapon and weapon.settings.muzzle)
	local ahead = if muzzle and muzzle[3] < -0.05 then -muzzle[3] else 0.45
	local high = if muzzle and muzzle[3] < -0.05 then muzzle[2] else 0.07
	local kind = if ahead < 0.28 then "pistol" else "rifle"
	local _, places = shapes.weapon({ kind = kind })
	local scale = ahead / -places.muzzle[3]
	local lift = high - places.muzzle[2]
	entry.class = shapes.weapon_kind(kind).class
	entry.slots = shapes.slots(kind)
	entry.mounts = {}
	for slot, place in places.mounts do
		local at = place.at
		local function short(value)
			return math.floor(value * 1000 + 0.5) / 1000
		end
		entry.mounts[slot] = {
			at = { short(at[1]), short(at[2] + lift), short(at[3] * scale) },
			turn = place.turn,
			size = place.size,
		}
	end
	entry.look.eye = { places.eye[1], places.eye[2] + lift, places.eye[3] }
	return entry
end

return holding
