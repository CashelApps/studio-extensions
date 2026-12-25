-- What every part of Skills and Loot asks of the game: whether something
-- is there, who is whose friend, and which way one place is from another.
local Book = require(game.ReplicatedStorage["cashel-skills_loot-book"])

local Common = {}

-- Whether the game is played on a flat plane, from the book.
Common.FLAT = Book.given.flat == true
local FLAT = Common.FLAT

local function answered(ok, ...)
	if ok then
		return ...
	end
	return nil
end

-- What a call answers, or nil when it stops with an error: for what a game
-- may not have, such as a bar, an input or an object.
function Common.tries(call, ...)
	return answered(pcall(call, ...))
end
local tries = Common.tries

-- Whether an object carries a kind of state. False when the game has none
-- of that name.
function Common.has(object, component)
	return tries(game.has, object, component) == true
end
local has = Common.has

-- Whether an object's number, kept in a field that holds -1 for nobody, is
-- one that is still in play.
function Common.there(object)
	return object ~= nil and object >= 0 and game.exists(object)
end
local there = Common.there

-- The names of what a game need not have. A script that writes such a name
-- out whole is refused by a game without it, so each is put together here.
local function field_of(component, field)
	return `{component}.{field}`
end
Common.HEALTH = field_of("health", "points")
Common.TEAM = field_of("team", "number")
Common.FACING_X = field_of("facing", "x")
Common.FACING_Y = field_of("facing", "y")

-- The plugin's own fields, for the same reason. A game has them only once
-- an object in it carries the behaviour that keeps them, and it takes these
-- scripts before any does.
local function fields_of(component, names)
	local fields = {}
	for name in string.gmatch(names, "%S+") do
		fields[name] = field_of(component, name)
	end
	return table.freeze(fields)
end
Common.Level = fields_of(
	"rpg",
	"level xp points raises class ranks_1 ranks_2 ranks_3 ranks_4 raised_1 raised_2 seen open news rose master"
)
Common.Cast = fields_of(
	"rpg_abilities",
	"slots out wait_1 wait_2 wait_3 wait_4 casting cast aim aim_z dash way way_z next buffs_1 buffs_2"
)
Common.Strike = fields_of(
	"rpg_strike",
	"kind by side ability born ends way way_z amount left radius next last_1 last_2 last_3 seen"
)
Common.Drop = fields_of("rpg_drop", "landed level luck least count")
Common.Look = fields_of("rpg_look", "done of")
Common.Treasure = fields_of("rpg_treasure", "given")
Common.Hits = fields_of("rpg_hits", "next")
Common.Labels = fields_of("rpg_labels", "next")
local HEALTH, TEAM, MASTER = Common.HEALTH, Common.TEAM, Common.Level.master

function Common.whole(n)
	return math.floor(n + 0.5)
end

-- The tick some seconds from now, at least the next one.
function Common.tick_in(seconds)
	return game.tick() + math.max(1, game.ticks(seconds))
end

-- `#rrggbb` as three numbers from 0 to 1.
function Common.rgb(hex)
	local function part(at)
		return (tonumber(string.sub(hex, at, at + 1), 16) or 255) / 255
	end
	return part(2), part(4), part(6)
end

-- The same colour as light, which is what a shader draws with: its written
-- numbers would come out pale.
function Common.light(hex)
	local function lit(part)
		return part * (part * (part * 0.305306 + 0.682171) + 0.012523)
	end
	local r, g, b = Common.rgb(hex)
	return lit(r), lit(g), lit(b)
end

-- The way from one place to another, one long, and how far it is.
function Common.toward(ax, ay, az, bx, by, bz)
	local dx, dy, dz = bx - ax, by - ay, bz - az
	local far = math.sqrt(dx * dx + dy * dy + dz * dz)
	if far < 1e-4 then
		return 1, 0, 0, 0
	end
	return dx / far, dy / far, dz / far, far
end

-- A way turned by an angle where the game is played: round the plane of a
-- flat game, round the upright in 3D.
function Common.turned(dx, dy, dz, radians)
	local c, s = math.cos(radians), math.sin(radians)
	if FLAT then
		return dx * c - dy * s, dx * s + dy * c, 0
	end
	return dx * c + dz * s, dy, dz * c - dx * s
end

-- The way something faces, one long.
function Common.facing(object)
	if FLAT then
		if has(object, "facing") then
			local x, y = game.get(object, Common.FACING_X), game.get(object, Common.FACING_Y)
			local far = math.sqrt(x * x + y * y)
			if far > 0 then
				return x / far, y / far, 0
			end
		end
		return 1, 0, 0
	end
	local x, y, z, w = game.world_rotation(object)
	local dx, dz = -2 * (x * z + w * y), -(1 - 2 * (x * x + y * y))
	local far = math.sqrt(dx * dx + dz * dz)
	if far < 1e-4 then
		return 0, 0, -1
	end
	return dx / far, 0, dz / far
end

-- Whether something's model has a clip of that name. Asking the game to play
-- one it lacks is a fault, so its `abilities` behaviour lists what it has.
function Common.moves(object, name)
	local clips = tries(game.setting, object, "clips", "cashel.skills_loot.abilities")
	if type(clips) ~= "string" then
		return false
	end
	for _, clip in ipairs(string.split(clips, ",")) do
		if string.match(clip, "^%s*(.-)%s*$") == name then
			return true
		end
	end
	return false
end

-- Plays one of something's clips once, over whatever else it plays, and holds
-- its last pose when `stays`.
function Common.play(object, clip: string, stays: boolean?)
	if FLAT then
		tries(game.play_animation, object, clip)
		return
	end
	tries(game.animate, object, clip, 1, 0.1)
	if stays then
		tries(game.animate, object, clip, 5, 0)
	end
end

function Common.alive(object)
	return game.exists(object) and has(object, "health") and game.get(object, HEALTH) > 0
end
local alive = Common.alive

-- Whether something can still act: it is alive, or it has no health to lose,
-- as a farmer or a shopkeeper may not.
function Common.up(object)
	return game.exists(object) and (not has(object, "health") or game.get(object, HEALTH) > 0)
end

-- Whether an ability for friends (`with`) or foes may reach something. A
-- hero with no health can be helped, but never hurt.
local function reachable(object, with)
	return alive(object) or with and has(object, "rpg") and Common.up(object)
end
Common.reachable = reachable

-- Whose side something is on, in one number: its team, and whether a
-- player or a player's summoner stands behind it. What an ability puts
-- down keeps this, so a shot still knows its foes once its shooter is gone.
function Common.side(object)
	local team = if has(object, "team") then game.get(object, TEAM) else 0
	local player = game.player(object) ~= nil
	if not player and has(object, "rpg") then
		local master = game.get(object, MASTER)
		player = there(master) and game.player(master) ~= nil
	end
	return team * 2 + (if player then 1 else 0)
end
local side = Common.side

-- Whether two sides are friends: the same team when both have one, else
-- players with players and the rest with the rest.
function Common.same_side(a, b)
	local ours, theirs = a // 2, b // 2
	if ours > 0 and theirs > 0 then
		return ours == theirs
	end
	return a % 2 == b % 2
end
local same_side = Common.same_side

function Common.friends(a, b)
	return a == b or same_side(side(a), side(b))
end

-- Everyone within `radius` of a place that is a friend of a side (`with`)
-- or its foe, nearest first. What is big counts from its edge, not
-- only its middle.
function Common.reached(ours, x, y, z, radius, with)
	local found, seen = {}, {}
	local function look(objects)
		for _, one in objects or {} do
			if not seen[one] and reachable(one, with) and same_side(ours, side(one)) == with then
				seen[one] = true
				table.insert(found, one)
			end
		end
	end
	look(tries(game.nearby_xyz, x, y, z, radius + 0.5, "health"))
	if with then
		look(tries(game.nearby_xyz, x, y, z, radius + 0.5, "rpg"))
	end
	look(tries(game.overlap, 2, nil, x, y, z, nil, nil, nil, nil, radius))
	return found
end

-- The nearest foe (or friend, `with`) of a side within `radius`, but none
-- of `but`, and how far off it is.
function Common.nearest(ours, x, y, z, radius, with, but)
	local best, best_far
	for _, kind in ipairs(if with then { "health", "rpg" } else { "health" }) do
		for _, one in tries(game.nearby_xyz, x, y, z, radius, kind) or {} do
			if not (but and but[one]) and reachable(one, with) and same_side(ours, side(one)) == with then
				local _, _, _, far = Common.toward(x, y, z, game.position_xyz(one))
				if not best or far < best_far then
					best, best_far = one, far
				end
				break
			end
		end
	end
	return best, best_far
end

return Common
