-- The stage: everything Boss Fights asks of the engine it plays in.
--
-- The rules next door know no engine. This file is the thin layer that
-- does: where things stand, who can be seen, how a fighter walks and turns,
-- what a hit does and how a warning looks. Carrying the plugin to another
-- engine means writing this file and the four short behaviours again, and
-- keeping the rules and the game's encounter book as they are.
--
-- Places are flat, as the rules want them: `x` and `y` are the ground of a
-- 3D game (its x and z), the plane of a game seen from above, or the screen
-- of a side-on one. The height comes third, and is 0 in a flat game.
local Rules = require(game.ReplicatedStorage["cashel-boss_fights-rules"])

local Stage = {}
Stage.Rules = Rules

local sin, cos, sqrt, abs, max, min, pi = math.sin, math.cos, math.sqrt, math.abs, math.max, math.min, math.pi
local atan2 = math.atan2

-- The behaviours' own ids, and the fields of others a game may not have.
-- A field written out in code has to be declared by the game, so these are
-- looked up by name.
Stage.FIGHTER = "cashel.boss_fights.fighter"
local OTHERS = { points = "health.points", team = "team.number", facing_x = "facing.x", facing_y = "facing.y" }

-- The shared values of this plugin's own parts. A game may have a part it
-- doesn't use, so even that part looks its fields up here.
local bf = {
	mode = "bf.mode", phase = "bf.phase", attack = "bf.attack", target = "bf.target", sheet = "bf.sheet",
	fight = "bf.fight", side = "bf.side", when = "bf.when", turns = "bf.turns", stance = "bf.stance",
	goal = "bf.goal", pace = "bf.pace", aim = "bf.aim", arena = "bf.arena", locks = "bf.locks", born = "bf.born",
}
local bf_fight = {
	on = "bf_fight.on", fight = "bf_fight.fight", wave = "bf_fight.wave", waves = "bf_fight.waves",
	left = "bf_fight.left", boss = "bf_fight.boss", since = "bf_fight.since", ask = "bf_fight.ask",
	next = "bf_fight.next", empty = "bf_fight.empty", led = "bf_fight.led", born = "bf_fight.born",
}
local bf_mark = {
	form = "bf_mark.form", size = "bf_mark.size", reach = "bf_mark.reach", width = "bf_mark.width",
	turn = "bf_mark.turn", when = "bf_mark.when", ends = "bf_mark.ends", by = "bf_mark.by", aims = "bf_mark.aims",
	hit = "bf_mark.hit", keep = "bf_mark.keep", how = "bf_mark.how", pace = "bf_mark.pace", hue = "bf_mark.hue",
	place = "bf_mark.place", team = "bf_mark.team",
}
Stage.bf, Stage.bf_fight, Stage.bf_mark = bf, bf_fight, bf_mark

-- Whether `o` has a component. A game with none of its kind at all is a no.
function Stage.has(o, component)
	local ok, yes = pcall(game.has, o, component)
	return ok and yes
end

-- Every object with a component, and those of them near a place.
function Stage.all(component)
	local ok, list = pcall(game.objects, component)
	return ok and list or {}
end

function Stage.near(x, y, z, reach, component)
	local ok, list = pcall(game.nearby_xyz, x, y, z, reach, component)
	return ok and list or {}
end

---------------------------------------------------------------------------
-- The encounter book
---------------------------------------------------------------------------

-- The game's book is a module called `encounters`. It is read once, as the
-- game loads.
local shelf = game.ReplicatedStorage:FindFirstChild("encounters")
local book, problems = Rules.read(shelf and require(shelf) or {})
Stage.book = book
Stage.problems = problems

local nobody = Rules.fighter({ name = "Fighter" }, "fighter")
local plain = Rules.plain_fight()

-- A fighter's sheet by its id, or by its own number.
function Stage.sheet(id)
	if type(id) == "number" then
		id = book.fighter_of[id]
	end
	return book.fighters[id or ""] or nobody
end

function Stage.fight(id)
	if type(id) == "number" then
		id = book.fight_of[id]
	end
	return book.fights[id or ""] or plain
end

---------------------------------------------------------------------------
-- What a fighter remembers
---------------------------------------------------------------------------

-- The numbers a fighter keeps from one thought to the next, in the order they
-- are written. They are kept as one line of text, with `-` for one it doesn't
-- have, since a line is far quicker to read back than a table: a crowd thinks
-- hundreds of times a second.
local KEEPS = {
	"mode", "from", "till", "attack", "last", "phase", "asked", "began", "turn", "stance", "hurt",
	"seen", "seed", "locks", "came", "health", "struck", "by", "rested", "called",
}

local function record(o)
	return "bf." .. o
end

function Stage.remember(o, s)
	local line = {}
	for i, name in ipairs(KEEPS) do
		line[i] = s[name] or "-"
	end
	local at = #KEEPS
	line[at + 1], line[at + 2], line[at + 3] = s.home[1], s.home[2], s.home[3]
	for i, tick in ipairs(s.ready) do
		line[at + 3 + i] = tick
	end
	game.keep(record(o), table.concat(line, " "))
end

function Stage.recall(o)
	local text = game.kept(record(o))
	if not text then
		return nil
	end
	local line, s, at = string.split(text, " "), { ready = {} }, #KEEPS
	for i, name in ipairs(KEEPS) do
		s[name] = tonumber(line[i])
	end
	s.home = { tonumber(line[at + 1]), tonumber(line[at + 2]), tonumber(line[at + 3]) }
	for i = at + 4, #line do
		s.ready[i - at - 3] = tonumber(line[i])
	end
	return s
end

function Stage.forget(o)
	game.keep(record(o), nil)
end

-- Adds a fighter to those in play and forgets what those that left it
-- remembered. It answers how many are in play now.
function Stage.enrol(me)
	local still = {}
	for o in string.gmatch(game.kept("bf.all") or "", "%d+") do
		o = tonumber(o)
		if o ~= me then
			if game.exists(o) then
				still[#still + 1] = o
			else
				Stage.forget(o)
			end
		end
	end
	still[#still + 1] = me
	game.keep("bf.all", table.concat(still, " "))
	return #still
end

---------------------------------------------------------------------------
-- The world
---------------------------------------------------------------------------

local GROUND, TOP, SIDE = "ground", "top", "side"
Stage.GROUND, Stage.TOP, Stage.SIDE = GROUND, TOP, SIDE

-- How the game lies: `ground` in 3D, `top` seen from above, or `side` with
-- a floor to stand on. It is worked out once and kept.
function Stage.world()
	local known = game.kept("bf.world")
	if known then
		return known
	end
	local way = GROUND
	-- Only a 3D game has cameras of its own to set, and no game has this seat.
	if not pcall(game.set_camera_type, 1008, "Custom") then
		local _, down = game.gravity()
		way = abs(down or 0) > 0.01 and SIDE or TOP
	end
	game.keep("bf.world", way)
	return way
end

-- Where a thing stands: its flat place, and its height in a 3D game.
function Stage.place(o, world)
	local x, y, z = game.position_xyz(o)
	if world == GROUND then
		return x, z, y
	end
	return x, y, 0
end

-- A flat place as the engine's own three numbers.
function Stage.point(x, y, height, world)
	if world == GROUND then
		return x, height, y
	end
	return x, y, 0
end

-- How far a thing's lowest and highest points are below and above its place.
function Stage.body(o, world)
	local _, tall = game.size(o)
	if world == GROUND then
		local ok, under = pcall(game.underside, o)
		under = ok and under or 0
		-- A body whose place is its middle reaches as far up as down. One
		-- made standing on its place is taken to be as tall as a person.
		return under, under > 0.3 and under or 1.8 * tall
	end
	return tall / 2, tall / 2
end

function Stage.points(o)
	if not Stage.has(o, "health") then
		return nil
	end
	return game.get(o, OTHERS.points)
end

-- In play, and not out of health.
function Stage.alive(o)
	if o == 0 or not game.exists(o) then
		return false
	end
	local points = Stage.points(o)
	return points == nil or points > 0
end

-- The team it is on, or 0 for none.
function Stage.team(o)
	return Stage.has(o, "team") and game.get(o, OTHERS.team) or 0
end

-- What a fighter of the scene holds that leaves with it, by id. A copy
-- brought in takes what it holds along by itself, and one copied by hand in
-- the scene still names the parts of the one it was copied from, so the list
-- says whose it is. `left` is for one that has just left play, which nothing
-- finds by its id any more.
function Stage.parts(o, left)
	local kind, list = game.kind(o), {}
	local whose, rest = string.match(game.setting(o, "parts", "cashel.boss_fights.fighter") or "", "^([^%s:]+):(.*)$")
	if kind and whose == kind and (left or game.find(kind) == o) then
		for word in string.gmatch(rest, "%S+") do
			list[#list + 1] = string.sub(word, 1, 1) == "-" and kind .. word or word
		end
	end
	return list
end

-- Whom a fighter or a trap fights, by number and by name.
Stage.WHO = { [0] = "players", "other_teams", "everyone" }
Stage.WHOM = { players = 0, other_teams = 1, everyone = 2 }

-- Whether `who`, one of those names, takes in `o` as somebody `me` fights.
-- `mine` is its team where that is known better than from `me`: a shot
-- still in the air after its shooter left play.
function Stage.foe(me, who, o, mine)
	if o == me then
		return false
	elseif who == "everyone" then
		return true
	elseif who == "other_teams" then
		return Stage.team(o) ~= (mine or Stage.team(me))
	end
	return game.player(o) ~= nil
end

-- Everybody with health left that `me` fights within `reach`, nearest first.
function Stage.foes(me, who, x, y, height, reach, world, mine)
	local px, py, pz = Stage.point(x, y, height, world)
	local found = {}
	for _, o in ipairs(Stage.near(px, py, pz, reach, "health")) do
		if Stage.foe(me, who, o, mine) and Stage.alive(o) then
			found[#found + 1] = o
		end
	end
	return found
end

-- What stands between two points, leaving out those who fight.
local function wall_between(x, y, z, tx, ty, tz, leave)
	for _ = 1, 4 do
		local ok, met, hx, hy, hz = pcall(game.cast_ray, x, y, z, tx - x, ty - y, tz - z, leave)
		if not ok or met == nil then
			return nil
		elseif not (Stage.has(met, "health") or Stage.has(met, "bf")) then
			return met, hx, hy, hz
		end
		leave[#leave + 1] = met
	end
	return nil
end

-- Whether `me` can see `o`: nothing solid between them in 3D. A flat game
-- has no walls to look through.
function Stage.sees(me, o, world)
	if world ~= GROUND then
		return true
	end
	local x, y, z = game.position_xyz(me)
	local tx, ty, tz = game.position_xyz(o)
	return wall_between(x, y + 0.4, z, tx, ty + 0.4, tz, { me, o }) == nil
end

-- The height of the ground under a flat place, near `height`, and the way
-- it faces. A place with none under it answers `height` itself and false.
function Stage.floor(x, y, height, world, leave)
	if world ~= GROUND then
		return 0, 0, 1, 0, true
	end
	leave = leave or {}
	for _ = 1, 4 do
		local ok, met, _, hy, _, nx, ny, nz = pcall(game.cast_ray, x, height + 1.6, y, 0, -9, 0, leave)
		if not ok or met == nil then
			break
		elseif not (Stage.has(met, "health") or Stage.has(met, "bf")) then
			return hy, nx, ny, nz, true
		end
		leave[#leave + 1] = met
	end
	return height, 0, 1, 0, false
end

-- Puts a body's feet on the ground under it, `most` metres down at the
-- furthest, and answers its height there. One placed higher than that, or
-- over nothing, stays where it is.
function Stage.stand(o, x, y, height, most, world)
	if world ~= GROUND then
		return height
	end
	local under = Stage.body(o, world)
	local floor, _, _, _, held = Stage.floor(x, y, height - under, world, { o })
	local rest = floor + under + 0.01
	if not held or height - rest > most or abs(height - rest) < 0.03 then
		return height
	end
	game.set_position_xyz(o, x, rest, y)
	return rest
end

-- How far above a mark's plane a thing may rise and still lift it: paving, a
-- kerb or a bump, but not a crate that stands on the ground.
local BUMP = 0.3

-- The ground a mark that reaches `reach` lies on: its height at the middle
-- and the way it faces, fitted to the slope under it and lifted clear of the
-- paving and the bumps round it. With no reach it is the one spot under its
-- middle.
function Stage.lay(x, y, height, reach, world)
	local middle, nx, ny, nz, held = Stage.floor(x, y, height, world)
	if reach <= 0 or not held or world ~= GROUND then
		return middle, nx, ny, nz
	end
	local function at(dx, dy, far)
		local floor, _, _, _, on = Stage.floor(x + dx * far, y + dy * far, middle, world)
		-- Past an edge, or on top of a crate, it keeps to the middle's own.
		if on and abs(floor - middle) < far * 0.9 then
			return floor
		end
		return nil
	end
	local far = min(reach * 0.7, 6)
	local east, west, south, north = at(1, 0, far), at(-1, 0, far), at(0, 1, far), at(0, -1, far)
	local function slope(ahead, behind)
		if ahead and behind then
			return (ahead - behind) / (2 * far)
		end
		return ahead and (ahead - middle) / far or behind and (middle - behind) / far or 0
	end
	local sx, sy = slope(east, west), slope(south, north)
	-- How rough the ground is about that slope: the most it rises over it and
	-- sinks under it, close in, half-way and at the edge. A bump between the
	-- spots looked at may be higher still, so rough ground gets a little more.
	local high, low = 0, 0
	local function see(floor, dx, dy, off)
		if floor then
			local rise = floor - (middle + (sx * dx + sy * dy) * off)
			if abs(rise) <= BUMP then
				high, low = max(high, rise), min(low, rise)
			end
		end
	end
	see(east, 1, 0, far)
	see(west, -1, 0, far)
	see(south, 0, 1, far)
	see(north, 0, -1, far)
	-- Three rings of four, each turned from the one inside it.
	for ring, angle in ipairs({ 0.4, pi / 4, 1.1 }) do
		local off = min(reach, 8) * (0.05 + ring * 0.3)
		for quarter = 0, 3 do
			local dx, dy = cos(angle + quarter * pi / 2), sin(angle + quarter * pi / 2)
			see(at(dx, dy, off), dx, dy, off)
		end
	end
	local long = sqrt(sx * sx + sy * sy + 1)
	return middle + min(high + min((high - low) * 0.5, 0.06), BUMP), -sx / long, 1 / long, -sy / long
end

-- The turn, as a quaternion, of a plane that lies on ground facing `nx`,
-- `ny`, `nz` and points along a flat angle.
function Stage.lying(nx, ny, nz, angle)
	local tx, tz, tw = nz, -nx, 1 + ny
	local long = sqrt(tx * tx + tz * tz + tw * tw)
	if long < 0.001 then
		tx, tz, tw, long = 0, 0, 1, 1
	end
	tx, tz, tw = tx / long, tz / long, tw / long
	local s, c = sin(-angle / 2), cos(-angle / 2)
	return tx * c - tz * s, tw * s, tx * s + tz * c, tw * c
end

-- Whether something solid stands between two places, leaving out who fights.
function Stage.blocked(me, x, y, height, tx, ty, theight, world)
	if world ~= GROUND then
		return false
	end
	return wall_between(x, height, y, tx, theight, ty, { me }) ~= nil
end

---------------------------------------------------------------------------
-- Walking and turning
---------------------------------------------------------------------------

local function turned(a)
	a = a % (2 * pi)
	return a > pi and a - 2 * pi or a
end
Stage.turned = turned

-- `from` turned towards `to`, no further than `most`.
function Stage.turn(from, to, most)
	local off = turned(to - from)
	if abs(off) <= most then
		return turned(to)
	end
	return turned(from + (off > 0 and most or -most))
end

-- The flat angle an object of a 3D game faces. Forward is -z.
function Stage.facing(me)
	local qx, qy, qz, qw = game.rotation(me)
	return atan2(-(1 - 2 * (qx * qx + qy * qy)), -(2 * (qx * qz + qw * qy)))
end

-- Turns a fighter to face a flat angle, a 3D one by no more than `most`. A
-- character stands still on every tick something else turns it, and turns
-- itself as it walks, so this is for one that stands.
function Stage.face(me, angle, world, most)
	if world == GROUND then
		angle = most and Stage.turn(Stage.facing(me), angle, most) or angle
		local yaw = atan2(-cos(angle), -sin(angle))
		game.set_rotation(me, 0, sin(yaw / 2), 0, cos(yaw / 2))
	elseif Stage.has(me, "facing") then
		local dx, dy = cos(angle), sin(angle)
		if abs(dx) > 0.2 or world == SIDE then
			game.set(me, OTHERS.facing_x, dx < 0 and -1 or 1)
		end
		if world == TOP then
			game.set(me, OTHERS.facing_y, abs(dy) > 0.5 and (dy < 0 and -1 or 1) or 0)
		end
	end
end

-- Whether something of the engine's walks this body for us: a 3D character.
function Stage.walks(me, world)
	return world == GROUND and Stage.has(me, "character")
end

-- One tick of going towards a flat place at `speed`, stopping on it.
function Stage.go(me, x, y, tx, ty, speed, dt, world)
	local dx, dy = tx - x, ty - y
	if world == SIDE then
		dy = 0
	end
	local far = sqrt(dx * dx + dy * dy)
	local vx, vy = 0, 0
	if far > 0.05 then
		-- It slows over the last step, so it doesn't run past.
		local pace = min(speed, far / max(dt, 0.001))
		vx, vy = dx / far * pace, dy / far * pace
	end
	Stage.push_along(me, vx, vy, world)
end

-- One tick of a lunge along a flat angle, faster than it walks. An engine
-- character still walks it, so it slides along walls and climbs steps.
function Stage.dash(me, x, y, angle, speed, world)
	local vx, vy = cos(angle) * speed, sin(angle) * speed
	if Stage.walks(me, world) then
		game.walk_toward(me, x + vx, y + vy, speed)
		local _, fall = game.velocity_xyz(me)
		game.set_velocity_xyz(me, vx, min(fall, 0), vy)
	else
		Stage.push_along(me, vx, vy, world)
	end
end

-- Stands still from here on.
function Stage.halt(me, x, y, world)
	if Stage.walks(me, world) then
		game.walk_toward(me, x, y)
		local vx, fall, vy = game.velocity_xyz(me)
		if vx * vx + vy * vy > 25 then
			-- Out of a lunge it digs its feet in.
			game.set_velocity_xyz(me, vx * 0.25, fall, vy * 0.25)
		end
	else
		Stage.push_along(me, 0, 0, world)
	end
end

-- One tick of standing still for an engine character. A hit throws it back
-- only while it walks, so what still moves is asked to walk where it is: its
-- own feet slow it, and it keeps no more than `keep` of its speed.
function Stage.brace(me, x, y, keep)
	local vx, fall, vy = game.velocity_xyz(me)
	if vx * vx + vy * vy > 0.01 then
		game.walk_toward(me, x, y)
		if keep < 1 then
			game.set_velocity_xyz(me, vx * keep, fall, vy * keep)
		end
	end
end

-- Sets how fast a body moves over the ground, keeping its fall.
function Stage.push_along(me, vx, vy, world)
	local ox, oy, oz = game.velocity_xyz(me)
	local wx, wy, wz = vx, vy, 0
	if world == GROUND then
		wx, wy, wz = vx, oy, vy
	elseif world == SIDE then
		wx, wy = vx, oy
	end
	if ox == wx and oy == wy and oz == wz then
		return
	end
	if not pcall(game.set_velocity_xyz, me, wx, wy, wz) then
		-- It has no moving body: it steps itself.
		local dt = 1 / game.tick_rate()
		local x, y, z = game.position_xyz(me)
		game.set_position_xyz(me, x + (world == GROUND and vx or wx) * dt, y + (world == TOP and wy or 0) * dt,
			z + (world == GROUND and vy or 0) * dt)
	end
end

-- Where to put its feet next on the way to a flat place: the place itself
-- when the way is clear, a corner on the way round when the game has a
-- walking map, or a step to one side. Nil when every way is a drop.
function Stage.way(me, x, y, height, tx, ty, world)
	if world ~= GROUND then
		return tx, ty
	end
	local dx, dy = tx - x, ty - y
	local far = sqrt(dx * dx + dy * dy)
	if far < 0.3 then
		return tx, ty
	end
	local under = Stage.body(me, world)
	local knee = height - under + 0.45
	local ux, uy = dx / far, dy / far
	local look = min(far, 7)
	if wall_between(x, knee, y, x + ux * look, knee, y + uy * look, { me }) then
		local ok, found, corners = pcall(game.find_path, x, height - under, y, tx, height - under, ty, 0.4)
		if ok and found ~= "no_map" and found ~= "none" then
			for _, corner in ipairs(corners) do
				local cx, cy = corner.X - x, corner.Z - y
				if cx * cx + cy * cy > 0.35 then
					return corner.X, corner.Z
				end
			end
		end
	end
	-- Feelers: the first way near the one it wants that has no wall and no
	-- drop in front of it.
	local step = min(far, 1.3)
	for _, off in ipairs({ 0, 0.7, -0.7, 1.3, -1.3 }) do
		local c, s = cos(off), sin(off)
		local ax, ay = ux * c - uy * s, ux * s + uy * c
		local nx, ny = x + ax * step, y + ay * step
		if not wall_between(x, knee, y, nx, knee, ny, { me }) then
			local floor, _, _, _, held = Stage.floor(nx, ny, height - under, world, { me })
			if held and floor > height - under - 1.4 then
				if off == 0 then
					return tx, ty
				end
				return x + ax * 2, y + ay * 2
			end
		end
	end
	return nil
end

-- Whether the next `far` metres along a flat angle hold neither a wall nor
-- a drop.
function Stage.clear(me, x, y, ground, angle, far, world)
	if world ~= GROUND then
		return true
	end
	local tx, ty = x + cos(angle) * far, y + sin(angle) * far
	if wall_between(x, ground + 0.45, y, tx, ground + 0.45, ty, { me }) then
		return false
	end
	local floor, _, _, _, held = Stage.floor(tx, ty, ground, world, { me })
	return held and floor > ground - 1.4
end

-- Brings a copy of a fighter's object into play, standing on the ground, or
-- answers nil where the scene has no such object: a fight goes on without a
-- helper that was taken out of the scene. `called` says that another
-- fighter's phase called it in.
function Stage.bring(x, y, ground, sheet, fight, arena, world, called)
	local kind = sheet.object
	local px, py, pz = Stage.point(x, y, ground + 1, world)
	if world ~= GROUND then
		px, py, pz = x, y, 0
	end
	local ok, copy = pcall(game.spawn_xyz, kind, px, py, pz)
	if not ok or not copy then
		-- Said once a game, however many of them were wanted.
		local said = "bf.lost." .. kind
		if not game.kept(said) then
			game.keep(said, true)
			game.log("Boss Fights: the scene has no " .. sheet.name .. " to copy, so nobody came. The Check page of the plugin's window makes one.")
		end
		return nil
	end
	if game.kind_carries(kind, bf.sheet) then
		game.set_copy(copy, bf.sheet, sheet.number or 0)
		game.set_copy(copy, bf.fight, fight)
		game.set_copy(copy, bf.arena, arena)
		-- It is told so in the turn it hasn't been given yet.
		game.set_copy(copy, bf.born, called and -1 or 0, 0)
		-- Its health is right from the start, so a hit on its very first tick
		-- counts.
		pcall(game.set_copy, copy, OTHERS.points, sheet.health)
	end
	return copy
end

---------------------------------------------------------------------------
-- Hits
---------------------------------------------------------------------------

-- Takes health from `o`, pushes it away from a flat place and tells the
-- game. It answers what the hit took.
function Stage.hit(o, amount, by, push, x, y, world)
	local took = 0
	if amount > 0 and Stage.has(o, "health") then
		took = game.damage(o, amount, by ~= 0 and game.exists(by) and by or nil)
	end
	-- Somebody still safe after the last hit is not pushed either.
	if push > 0 and (took > 0 or amount <= 0) and game.exists(o) then
		local ox, oy = Stage.place(o, world)
		local dx, dy = ox - x, oy - y
		local far = sqrt(dx * dx + dy * dy)
		if far < 0.5 and by ~= 0 and game.exists(by) then
			-- Caught right in the middle, they go away from who struck.
			x, y = Stage.place(by, world)
			dx, dy = ox - x, oy - y
			far = sqrt(dx * dx + dy * dy)
		end
		if far < 0.01 then
			dx, dy, far = 1, 0, 1
		end
		local vx, vy, vz = game.velocity_xyz(o)
		local ux, uy = dx / far * push, dy / far * push
		if world == GROUND then
			pcall(game.set_velocity_xyz, o, vx + ux, max(vy, push * 0.35), vz + uy)
		elseif world == SIDE then
			pcall(game.set_velocity_xyz, o, vx + (dx < 0 and -push or push), max(vy, push * 0.5), 0)
		else
			pcall(game.set_velocity_xyz, o, vx + ux, vy + uy, 0)
		end
	end
	return took
end

-- Shakes the view of the players near a place.
function Stage.shake(x, y, height, reach, strength, seconds, world)
	local px, py, pz = Stage.point(x, y, height, world)
	for _, o in ipairs(Stage.near(px, py, pz, reach, "health")) do
		local seat = game.player(o)
		if seat then
			pcall(game.shake_camera, seat, strength, seconds)
		end
	end
end

function Stage.sound(name)
	if name ~= "" then
		pcall(game.play, name)
	end
end

-- Lets go of every other move of a fighter's book that it is still playing, so
-- two attacks are never shown half and half.
local function let_go(me, sheet, name)
	local function stop(other)
		if other ~= "" and other ~= name and select(2, pcall(game.track, me, other)) == true then
			pcall(game.animate, me, other, 2, 0.15)
		end
	end
	for _, attack in ipairs(sheet.attacks) do
		stop(attack.play)
		stop(attack.play_strike)
	end
	for _, phase in ipairs(sheet.phases) do
		stop(phase.play)
	end
end

-- Plays an animation the fighter has once, by name, in place of whatever other
-- move of its book it was in; a word the engine's own body language knows; or
-- nothing, when it has neither.
function Stage.act(me, sheet, name, word, at, world)
	if world == GROUND then
		let_go(me, sheet, name)
	end
	if name ~= "" then
		if world == GROUND then
			pcall(game.animate, me, name, 1, 0.12)
			pcall(game.animate, me, name, 5, 0)
			pcall(game.animate, me, name, 7, 4)
		else
			pcall(game.play_animation, me, name)
		end
	elseif word and world == GROUND and Stage.has(me, "character") then
		pcall(game.react, me, word, at ~= 0 and at or nil, 60)
	end
end

-- A colour written `#rrggbb` as three numbers from 0 to 1, or nil.
function Stage.colour(text)
	local r, g, b = string.match(text or "", "^#(%x%x)(%x%x)(%x%x)")
	if not r then
		return nil
	end
	return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end

---------------------------------------------------------------------------
-- Warnings
---------------------------------------------------------------------------

-- The forms a mark takes, by number: the rules' shapes, and a ball in flight.
Stage.FORM = { circle = 1, ring = 2, cone = 3, line = 4, cross = 5, shot = 6, ball = 7 }
Stage.SHAPE = { "circle", "ring", "cone", "line", "cross", "shot", "ball" }

-- The object a mark is a copy of: the fighter's own, or the plugin's.
Stage.MARK, Stage.BALL = "boss-mark", "boss-shot"

-- Puts one mark in play. `mark` has:
--   form, outer, inner, angle, length, width, tall   its shape
--   x, y, height, turn   where it lies (its near end, for one that reaches)
--   show, strike, lock, over   the ticks it shows, strikes, stops following
--     and is gone
--   by, aims, side, began   whose it is, who it follows, who it hurts, and
--     when the attack began
--   follow, ox, oy   what it keeps to until it locks: 0 nothing, 1 who it
--     aims at (`ox`, `oy` from them), 2 its fighter (`ox` ahead, turned `oy`)
--   damage, push, speed, attack (0 for one no fighter's attack laid), hue
--   team   whose side it is on, when that isn't the team of `by` now
function Stage.mark(kind, mark, world)
	local x, y, z = Stage.point(mark.x, mark.y, mark.height, world)
	local ok, copy = pcall(game.spawn_xyz, kind, x, y, z)
	if not ok or not copy then
		if not game.kept("bf.bare") then
			game.keep("bf.bare", true)
			game.log("Boss Fights: the game has no '" .. kind .. "' to draw a warning with, so no attack can land. Making a boss or a trap in the plugin's window adds it.")
		end
		return nil
	end
	game.set_copy(copy, bf_mark.form, mark.form)
	game.set_copy(copy, bf_mark.size, mark.outer, mark.inner)
	game.set_copy(copy, bf_mark.reach, mark.angle, mark.length)
	game.set_copy(copy, bf_mark.width, mark.width, mark.tall)
	game.set_copy(copy, bf_mark.turn, mark.turn)
	game.set_copy(copy, bf_mark.when, mark.show, mark.strike)
	game.set_copy(copy, bf_mark.ends, mark.lock, mark.over)
	game.set_copy(copy, bf_mark.by, mark.by)
	game.set_copy(copy, bf_mark.aims, mark.aims)
	game.set_copy(copy, bf_mark.hit, mark.damage, mark.push)
	game.set_copy(copy, bf_mark.keep, mark.ox, mark.oy)
	-- Four small numbers share a field: who it hurts, what it follows, which
	-- attack it is of and whether the game is flat.
	game.set_copy(copy, bf_mark.how, mark.side + mark.follow * 4 + mark.attack * 16 + Stage.flat(world))
	game.set_copy(copy, bf_mark.pace, mark.speed, mark.began)
	game.set_copy(copy, bf_mark.hue, mark.hue)
	game.set_copy(copy, bf_mark.team, mark.team or mark.by ~= 0 and Stage.team(mark.by) or 0)
	-- A mark takes its size and its look as it shows, and a flat game draws
	-- both kinds itself. Only a ball in 3D is seen as its own object.
	local across = world == GROUND and mark.form == 7 and mark.outer * 2 or 0.001
	game.set_copy_size(copy, across, across, across)
	return copy
end

-- What a mark's shared field gains in a flat game. A picture is drawn from
-- what an object holds, never from what the game keeps, so a mark says itself
-- that it has to be drawn.
Stage.FLAT = 1024

function Stage.flat(world)
	return world == GROUND and 0 or Stage.FLAT
end

-- Three colours from 0 to 1 as one whole number, and back. 0 is "its own".
function Stage.hue(r, g, b)
	if not r then
		return 0
	end
	return 1 + math.floor(r * 255 + 0.5) * 65536 + math.floor(g * 255 + 0.5) * 256 + math.floor(b * 255 + 0.5)
end

function Stage.unhue(hue)
	if hue <= 0 then
		return nil
	end
	hue = hue - 1
	return math.floor(hue / 65536) / 255, math.floor(hue / 256) % 256 / 255, hue % 256 / 255
end

return Stage
