-- The battle rules: armies of regiments that march, charge, fight, shoot,
-- tire, lose heart, run and rally. This file is plain sums on plain tables.
-- It calls no game engine, keeps nothing of its own and draws its luck from
-- the battle's own seed, so the same battle plays the same way in a game,
-- in the Studio's planner and in a port to another engine.
--
-- Places are x (right) and z (the other way across the ground), metres; a
-- facing is a unit vector (fx, fz). A regiment is one block of soldiers,
-- so a battle costs the same with 20 or 2,000 soldiers in each.
local Battle = {}

local abs, floor, max, min, sqrt = math.abs, math.floor, math.max, math.min, math.sqrt

-- The rules a game may change: key, name, least, most, default, what it does.
Battle.rules = {
	{ "pace", "Killing pace", 0.1, 10, 1, "How fast soldiers fall. 2 makes battles half as long." },
	{ "nerve", "Loss of nerve", 0, 5, 1, "How much losses, charges and flank attacks shake morale." },
	{ "flank", "Flank attacks", 0, 3, 1, "How much a flank or rear attack counts." },
	{ "tire", "Tiredness", 0, 5, 1, "How fast running and fighting tire soldiers." },
	{ "height", "High ground", 0, 5, 1, "How much fighting downhill helps." },
	{ "rallies", "Rallies", 0, 9, 2, "How many times a broken regiment may come back." },
	{ "breaks", "Army breaks at", 0, 100, 20, "The share of an army still fighting, per cent, under which the rest run too." },
	{ "luck", "Luck", 0, 1, 0.35, "How far chance moves each exchange of blows." },
	{ "speed", "Battle speed", 0.1, 10, 1, "How fast the whole battle runs." },
}

Battle.orders = { "hold", "march", "attack", "charge", "withdraw" }
Battle.modes = { "waiting", "marching", "charging", "fighting", "shooting", "fleeing", "rallying", "gone" }
Battle.stances = { "stand", "engage" }
Battle.plans = { "none", "hold", "advance", "envelop", "rush" }

-- How far a regiment sees an enemy as near, metres past both their edges.
local NEAR = 45
-- A kind with a charge this hard is one that spears are for.
local RIDERS = 40
-- How often each regiment looks round, seconds.
local LOOK = 0.5
-- How near an enemy may be before skirmishers have slipped away far enough.
local SLIP = 32
-- How long the weight of a charge takes to die away, seconds.
local IMPACT = 1.6
-- Not every regiment steps off with the horn: for a battle's first seconds,
-- one that stands misses its general's orders this often, less where the
-- rules leave little to luck. So no two battles from the same marks are the
-- same one.
local HORN, DEAF = 6, 0.67

-- A battle with nothing in it. `rules` holds any of the rules above.
function Battle.new(rules, seed: number?)
	local kept = {}
	for _, row in Battle.rules do
		kept[row[1]] = rules and rules[row[1]] or row[5]
	end
	return {
		rules = kept,
		seed = max(1, (seed or 1) % 2147483647),
		time = 0,
		steps = 0,
		regiments = {},
		zones = {},
		events = {},
		phase = "fighting",
		winner = 0,
		armies = {},
	}
end

-- The next draw of the battle's luck, from 0 up to 1. Whole numbers under
-- 2^53, so every language works out the same one.
local function luck(b): number
	b.seed = b.seed * 48271 % 2147483647
	return b.seed / 2147483647
end

-- A regiment with room for all that is known of it. The names that start
-- with `_` are what a step works out and nobody keeps. Copying one is far
-- lighter than making one.
Battle.blank = {
	-- What it is: `k` its kind's numbers, `f` its formation's, and how many
	-- seconds in it comes to the field.
	id = 0, army = 1, side = 1, k = false, f = false, general = false, stance = "engage", arrive = 0,
	-- Where it stands, which way it faces and how it moves.
	x = 0, y = 0, z = 0, fx = 0, fz = -1, vx = 0, vz = 0, momentum = 0, going = 1,
	-- Its block: files, ranks, and half its width and depth.
	files = 0, want_files = 0, ranks = 1, hw = 1, hd = 1,
	-- How it fares.
	strength = 0, start = 0, hurt = 0, morale = 100, fortune = 1, tired = 0, shock = 0, load = 0, ammo = 0,
	stood = 0, foe = 0, foe_side = 0, impact = 0, kills = 0, routs = 0, calm = 0, mode = "waiting",
	-- What it was told.
	order = "hold", target = 0, goal_x = 0, goal_z = 0, run = 0, slip = 0, face_x = 0, face_z = -1, home_x = 0, home_z = 0,
	-- The next corner of a way round walls, when whoever runs the battle
	-- finds one; 0, 0 is straight on. `seek` is 1 while it wants one: sent
	-- somewhere new, or at the corner it was given.
	via_x = 0, via_z = 0, seek = 0,
	_gone = false, _out = 0, _near = false, _near_far = 0, _foe = false, _side = 9, _from = false, _still = false,
	_wounds = 0, _dealt = 0, _shock = 0, _fear = 0, _foes = 0, _worst = 0, _px = 0, _pz = 0,
	_half = 0, _deep = 0, _low = 0, _high = 0, _lift = 0,
} :: any

-- Adds a regiment: `k` its kind's numbers and `f` its formation's, both from
-- the army book, with where it stands and which way it faces.
function Battle.add(b, said)
	local k, f = said.k, said.f
	local soldiers = said.soldiers or k.soldiers or 100
	local fx, fz = said.fx or 0, said.fz or -1
	local long = sqrt(fx * fx + fz * fz)
	if long < 1e-6 then
		fx, fz, long = 0, -1, 1
	end
	local x, z = said.x or 0, said.z or 0
	local r = table.clone(Battle.blank)
	r.id = said.id or #b.regiments + 1
	r.army = said.army or 1
	r.side = said.side or r.army
	r.k, r.f = k, f
	r.general = said.general == true
	r.stance = said.stance or "engage"
	r.arrive = said.arrive or 0
	r.x, r.y, r.z = x, said.y or 0, z
	r.fx, r.fz = fx / long, fz / long
	r.strength, r.start = soldiers, soldiers
	r.morale, r.ammo = k.morale, k.ammo
	r.stood, r.calm = 5, 9
	r.order, r.target = said.order or "hold", said.target or 0
	r.goal_x, r.goal_z = said.goal_x or x, said.goal_z or z
	r.run = if said.run then 1 else 0
	r.face_x, r.face_z = r.fx, r.fz
	r.want_files = said.files or 0
	r.home_x, r.home_z = x, z
	table.insert(b.regiments, r)
	Battle.shape(r)
	r.load = k.reload * 0.5
	if k.morale < 100 then
		-- No two regiments start in quite the same heart.
		r.morale *= 1 + (luck(b) - 0.5) * 0.5 * b.rules.luck
	end
	return r
end

-- How many files wide a block stands.
function Battle.files_of(soldiers: number, wide: number, want: number): number
	if soldiers < 1 then
		return 1
	end
	local files = if want > 0 then want else floor(sqrt(soldiers * wide) + 0.5)
	-- Never thinner than two ranks while there are soldiers for them.
	return max(1, min(files, max(1, floor((soldiers + 1) / 2)), soldiers))
end

-- A regiment's block: how many files, and half its width and depth.
function Battle.shape(r)
	local k, f = r.k, r.f
	r.files = Battle.files_of(r.strength, f.wide, r.want_files)
	local ranks = math.ceil(max(1, r.strength) / r.files)
	r.ranks = ranks
	r.hw = max(0.5, r.files * k.file * f.spread * 0.5)
	r.hd = max(0.5, ranks * k.rank * f.spread * 0.5)
	if f.shape == "wedge" then
		r.hd *= 1.35
	elseif f.shape == "ring" or f.shape == "hollow" then
		r.hw *= 1.15
		r.hd *= 1.15
	end
end

local function say(b, name: string, r, other: number?, n: number?)
	table.insert(b.events, { name = name, id = r.id, army = r.army, other = other or 0, n = n or 0, x = r.x, z = r.z })
end

-- Half a block's size along an axis.
local function extent(r, ax: number, az: number): number
	return abs(r.fx * ax + r.fz * az) * r.hd + abs(r.fx * az - r.fz * ax) * r.hw
end

-- How far apart two blocks are, less than 0 when they overlap, and the axis
-- from the first to the second along which they are.
local function gap_between(a, c)
	local dx, dz = c.x - a.x, c.z - a.z
	-- How far each lies along the other's front and side is the same two
	-- numbers whichever way round, so both blocks' four axes share them.
	local like, askew = abs(a.fx * c.fx + a.fz * c.fz), abs(a.fx * c.fz - a.fz * c.fx)
	local ahw, ahd, chw, chd = a.hw, a.hd, c.hw, c.hd
	local ox, oz = a.fx, a.fz
	local along = dx * ox + dz * oz
	local most = abs(along) - ahd - like * chd - askew * chw
	local way = along
	along = dz * a.fx - dx * a.fz
	local gap = abs(along) - ahw - askew * chd - like * chw
	if gap > most then
		most, way, ox, oz = gap, along, -a.fz, a.fx
	end
	along = dx * c.fx + dz * c.fz
	gap = abs(along) - chd - like * ahd - askew * ahw
	if gap > most then
		most, way, ox, oz = gap, along, c.fx, c.fz
	end
	along = dz * c.fx - dx * c.fz
	gap = abs(along) - chw - askew * ahd - like * ahw
	if gap > most then
		most, way, ox, oz = gap, along, -c.fz, c.fx
	end
	if way < 0 then
		return most, -ox, -oz
	end
	return most, ox, oz
end
Battle.gap = gap_between

-- Which side of `a` the other touches, 1 front, 2 flank or 3 rear, and how
-- many of its files or ranks can reach it there.
local function touching(a, c)
	local dx, dz = c.x - a.x, c.z - a.z
	local rx, rz = -a.fz, a.fx
	local along, across = dx * a.fx + dz * a.fz, dx * rx + dz * rz
	local like, askew = abs(a.fx * c.fx + a.fz * c.fz), abs(a.fx * c.fz - a.fz * c.fx)
	local ef, er = like * c.hd + askew * c.hw, askew * c.hd + like * c.hw
	local gap_f, gap_r = abs(along) - a.hd - ef, abs(across) - a.hw - er
	if gap_f >= gap_r then
		local wide = min(a.hw, across + er) - max(-a.hw, across - er)
		local files = min(a.files, max(1, floor(wide / (a.k.file * a.f.spread) + 0.5) + 2))
		return if along >= 0 then 1 else 3, files
	end
	local deep = min(a.hd, along + ef) - max(-a.hd, along - ef)
	return 2, min(a.ranks, max(1, floor(deep / (a.k.rank * a.f.spread) + 0.5) + 1))
end

-- How much of a wound gets through armour.
local function through(k, c): number
	local armour = c.armour * (1 - k.pierce * 0.01)
	return k.damage * 60 / (60 + armour)
end

-- What `a` does to `c` hand to hand in a step, as wounds.
local function blows(b, a, c, side_a: number, engaged: number, side_c: number, dt: number): number
	local rules = b.rules
	local weak = c.f.sides * rules.flank
	local defence = c.k.defence
	local more = 1
	if side_c == 1 then
		defence += c.f.front
	elseif side_c == 2 then
		defence *= max(0, 1 - 0.5 * weak)
		more = 1 + 0.3 * weak
	else
		defence *= max(0, 1 - 0.85 * weak)
		more = 1 + 0.6 * weak
	end
	if c.stood < 0 then
		defence *= 0.7
	end
	local attack = a.k.attack * (1 - a.tired * 0.0035)
	-- Spears keep riders and beasts off, once they are at them too.
	if a.k.charge >= RIDERS and side_c == 1 then
		defence += c.k.brace * 0.3
	end
	if c.k.charge >= RIDERS and side_a == 1 then
		attack += a.k.brace * 0.3
	end
	local fighting = engaged
	if side_a == 1 then
		-- The ranks behind the first whose weapons reach past it.
		fighting *= min(a.ranks, 1 + floor(max(0, a.k.reach - 1.5) / (a.k.rank * a.f.spread)))
	else
		fighting *= if side_a == 2 then 0.6 else 0.4
	end
	fighting = min(fighting, a.strength)
	local lift = max(-3, min(3, a.y - c.y)) * 5 * rules.height
	local hit = max(6, min(95, 45 + (attack - defence) * 0.65 + lift)) * 0.01
	local wounds = fighting * 0.42 * hit * through(a.k, c.k) * more * a.fortune * dt
	if a.impact > 0 then
		-- The first moments of a charge, as its weight dies away: what is
		-- left of it on average over the step.
		local dies = dt / IMPACT
		local weight = if a.impact >= dies then a.impact - dies * 0.5 else a.impact * a.impact / (2 * dies)
		wounds += fighting * a.k.charge * a.f.press * weight * more * 2.1 * dt
	end
	if a.mode == "fleeing" then
		return 0
	end
	if c.mode == "fleeing" then
		wounds *= 2.6
	end
	return wounds * rules.pace
end

-- The two first meet: a charge lands, or breaks on the spears.
-- `speed` and `against` are how much of a run each came with.
local function meet(b, a, c, side_c: number, speed: number, against: number)
	if speed <= 0.25 or a.k.charge <= 0 or a.mode == "fleeing" then
		return
	end
	local power = speed
	if side_c == 1 and c.stood >= 0.8 and c.mode ~= "fleeing" then
		local brace = max(0, min(95, c.k.brace + c.f.hold)) * 0.01
		-- What the spears turn back on it.
		a._wounds += c.files * brace * power * a.k.charge * 1.1 * b.rules.pace
		power *= 1 - brace
		a.stood = 0
	end
	a.impact = max(a.impact, power)
	-- A few heavy ones shake off a crowd of light ones, and one that is
	-- charging itself hardly feels it.
	local weight = min(1.4, a.strength * a.k.health / max(1, c.strength * c.k.health))
	if side_c == 1 then
		weight *= 1 - 0.6 * against
	end
	local hits = power * a.k.charge * a.f.press * weight
	local side = if side_c == 1 then 1 elseif side_c == 2 then 1 + 0.7 * c.f.sides else 1 + 1.3 * c.f.sides
	c._shock += min(45, hits * 0.42 * side)
	say(b, "charge", a, c.id, floor(power * 100 + 0.5))
	a.momentum = 0
end

-- How near two enemies fight. Once they are at it a step back doesn't end
-- it, or every regiment would charge home again and again.
local function in_reach(a, c): number
	local reach = max(1, min(a.k.reach, 6) - 0.6, min(c.k.reach, 6) - 0.6)
	if a.foe_side > 0 and a.foe == c.id or c.foe_side > 0 and c.foe == a.id then
		return reach + 1.5
	end
	return reach
end

-- Counts wounds, and whose they are.
local function hurt_by(r, from, wounds: number)
	r._wounds += wounds
	local all = r._from
	if not all then
		all = {}
		r._from = all
	end
	all[from] = (all[from] or 0) + wounds
end

-- One pair of enemies in reach of each other.
local function fight(b, a, c, gap: number, ox: number, oz: number, dt: number)
	local side_a, files_a = touching(a, c)
	local side_c, files_c = touching(c, a)
	local run_a, run_c = a.momentum, c.momentum
	if a.foe ~= c.id or a.foe_side == 0 then
		meet(b, a, c, side_c, run_a, run_c)
	end
	if c.foe ~= a.id or c.foe_side == 0 then
		meet(b, c, a, side_a, run_c, run_a)
	end
	local to_c = blows(b, a, c, side_a, files_a, side_c, dt)
	local to_a = blows(b, c, a, side_c, files_c, side_a, dt)
	hurt_by(c, a, to_c)
	hurt_by(a, c, to_a)
	a._dealt += to_c / (c.k.health * c.start)
	c._dealt += to_a / (a.k.health * a.start)
	a._foes += 1
	c._foes += 1
	a._worst = max(a._worst, side_a)
	c._worst = max(c._worst, side_c)
	-- The foe it fights: the one it was ordered at, else the one in front.
	if not a._foe or c.id == a.target or (a._foe.id ~= a.target and side_a < a._side) then
		a._foe, a._side = c, side_a
	end
	if not c._foe or a.id == c.target or (c._foe.id ~= c.target and side_c < c._side) then
		c._foe, c._side = a, side_c
	end
	-- The lines meet and mix a little, and the side doing better pushes.
	local push = 0
	local together = to_c / max(1, c.k.health) - to_a / max(1, a.k.health)
	if a.mode ~= "fleeing" and c.mode ~= "fleeing" then
		push = max(-0.35, min(0.35, together / dt * 0.25))
		-- Lines that ran into each other part to where their front ranks
		-- mix, and lines that fight close up, so neither drifts out of it.
		-- It closes up only with the foe it is at, not with whoever stands
		-- behind that one.
		local press_a, press_c = 0, 0
		if gap < -0.6 then
			press_a = (gap + 0.6) * min(1.5, 0.35 / dt)
			press_c = press_a
		elseif gap > 0.4 then
			local press = (gap - 0.4) * min(0.8, 0.35 / dt)
			press_a = if a.foe == c.id then press else 0
			press_c = if c.foe == a.id then press else 0
		end
		a._px += ox * press_a
		a._pz += oz * press_a
		c._px -= ox * press_c
		c._pz -= oz * press_c
	end
	a._px += ox * push
	a._pz += oz * push
	c._px += ox * push
	c._pz += oz * push
end

-- Friends keep out of each other's ranks.
local function part(a, c, gap: number, ox: number, oz: number)
	if a.mode == "fleeing" or c.mode == "fleeing" or a._gone or c._gone then
		return
	end
	local press = min(1.6, (1.2 - gap) * 0.5)
	if press <= 0 then
		return
	end
	local still_a = a._foe or a._still
	local still_c = c._foe or c._still
	local share = if still_a and not still_c then 0 elseif still_c and not still_a then 1 else 0.5
	a._px -= ox * press * share
	a._pz -= oz * press * share
	c._px += ox * press * (1 - share)
	c._pz += oz * press * (1 - share)
end

-- What a place on the ground does: the slowest going and the best cover of
-- the zones it is in.
local function ground(b, r)
	local going, cover = 1, 1
	for _, zone in b.zones do
		local dx, dz = r.x - zone.x, r.z - zone.z
		if dx * dx + dz * dz <= zone.radius * zone.radius then
			going *= zone.going or 1
			cover *= zone.cover or 1
		end
	end
	return going, cover
end

-- How far an enemy's edge is, near enough.
local function edge(r, c): number
	local dx, dz = c.x - r.x, c.z - r.z
	local far = sqrt(dx * dx + dz * dz)
	if far < 0.01 then
		return 0
	end
	return max(0, far - extent(c, dx / far, dz / far))
end

-- Whether it can shoot that far, and that way.
local function can_shoot(r, c, far: number): boolean
	if r.k.range <= 0 or r.ammo < 1 or far > r.k.range then
		return false
	end
	local dx, dz = c.x - r.x, c.z - r.z
	local long = sqrt(dx * dx + dz * dz)
	return long < 0.01 or (dx * r.fx + dz * r.fz) / long > 0.55
end

-- It looks round: who is near, who it would shoot or fight, and how that
-- weighs on its nerve.
local function look(b, r, live, dt: number)
	local near_foe, nearest = nil, 1e9
	local mark, mark_worth = nil, -1e9
	local friends, runners, general = 0, 0, false
	local ranged = r.k.range > 0 and r.ammo >= 1
	local reach = if ranged then r.k.range else 0
	local x, z, side = r.x, r.z, r.side
	-- As far as an enemy may be and still be the closest or a mark.
	local minds = 1e9
	for _, c in live do
		local dx, dz = c.x - x, c.z - z
		local far2 = dx * dx + dz * dz
		if c.side == side then
			if far2 < 8100 and c ~= r then
				if c.mode == "fleeing" then
					runners += if far2 < 3600 then 1 else 0
				else
					friends += if far2 < 1600 then 1 else 0
					general = general or c.general
				end
			end
		else
			local most = minds + c._out
			if far2 < most * most and c.mode ~= "fleeing" then
				local far = edge(r, c)
				if far < nearest then
					near_foe, nearest = c, far
					minds = max(far, reach)
				end
				if ranged and far <= reach then
					-- Close, in front, dense, and not in a friend's arms.
					local worth = -far / reach * 60 - c.k.armour * (1 - r.k.pierce * 0.01) * 0.3
					local long = sqrt(far2)
					worth += (dx * r.fx + dz * r.fz) / max(0.01, long) * 25
					worth -= if c.foe_side > 0 then 70 else 0
					worth += if c.id == r.target then 200 elseif c.id == r.foe then 12 else 0
					if worth > mark_worth then
						mark, mark_worth = c, worth
					end
				end
			end
		end
	end
	if luck(b) < dt * 0.25 then
		-- The luck of a fight swings every few seconds, not every blow.
		r.fortune = 1 + (luck(b) * 2 - 1) * b.rules.luck
	end
	if r.foe_side == 0 then
		-- Skirmishers mind whoever is close enough to slip away from.
		local seen = if ranged and mark and not (r.k.skirmish == 1 and nearest < SLIP) then mark elseif near_foe and nearest < NEAR then near_foe else nil
		r.foe = if seen then seen.id else 0
	end
	r.calm = if near_foe and nearest < NEAR * 0.8 then 0 else r.calm + dt
	local lift = 0
	lift -= min(3, runners) * 0.8
	lift += min(3, friends) * 0.25
	if general then
		lift += 0.9
	end
	if r.foe_side > 0 then
		lift -= 0.45
		if r.foe_side == 2 then
			lift -= 2 * r.f.sides * b.rules.flank
		elseif r.foe_side == 3 then
			lift -= 3.4 * r.f.sides * b.rules.flank
		end
	end
	if r.tired > 70 and r.foe_side > 0 then
		lift -= 0.5
	end
	lift *= if lift < 0 then b.rules.nerve else 1
	if r.calm > 4 then
		lift += 1.6
	end
	r.shock *= 0.6
	if r.k.morale < 100 then
		local whole = r.k.morale * (0.5 + 0.5 * r.strength / r.start) * (if r.routs > 0 then 0.75 else 1)
		if lift > 0 then
			r.morale = max(r.morale, min(whole, r.morale + lift * dt))
		else
			r.morale += lift * dt
		end
	end
end

-- It breaks and runs.
local function break_away(b, r)
	r.mode = "fleeing"
	r.morale = 0
	r.routs += 1
	r.order = "hold"
	r.target = 0
	r.calm = 0
	r.momentum = 0
	r.impact = 0
	say(b, "broke", r, r.foe, r.strength)
end

-- Turns a facing towards another by at most `most` radians, near enough.
local function turn(r, tx: number, tz: number, most: number)
	local dot = r.fx * tx + r.fz * tz
	local cross = r.fx * tz - r.fz * tx
	if dot > 0.99999 then
		return
	end
	if dot > 0 and abs(cross) <= most then
		r.fx, r.fz = tx, tz
		return
	end
	local way = if cross >= 0 then most else -most
	local fx, fz = r.fx - r.fz * way, r.fz + r.fx * way
	local long = sqrt(fx * fx + fz * fz)
	if long < 1e-6 then
		-- It faced nowhere, so there is nothing to turn from.
		r.fx, r.fz = tx, tz
		return
	end
	r.fx, r.fz = fx / long, fz / long
end

-- Where it wants to be, which way it wants to face and whether it runs.
local function intent(b, r, by_id)
	local k = r.k
	local target = if r.target ~= 0 then by_id[r.target] else nil
	if target and (target._gone or target.side == r.side) then
		target = nil
	end
	if (r.order == "attack" or r.order == "charge") and not target then
		r.order = "hold"
		r.target = 0
		r.goal_x, r.goal_z = r.x, r.z
		r.face_x, r.face_z = r.fx, r.fz
	end
	local near, far = r._near, r._near_far or 1e9
	-- Skirmishers slip away from anyone who comes close, far enough to turn
	-- and shoot again.
	if k.skirmish == 1 then
		if near and r.ammo >= 1 and far < (if r.slip == 1 then SLIP else 15) and r.order ~= "charge" and near.k.range <= 0 and r.tired < 85 and r.foe_side == 0 then
			r.slip = 1
			local dx, dz = r.x - near.x, r.z - near.z
			local long = max(0.01, sqrt(dx * dx + dz * dz))
			return r.x + dx / long * 20, r.z + dz / long * 20, nil, nil, true, nil
		end
		r.slip = 0
	end
	-- Spears stop and set themselves for a charge that is nearly on them.
	if near and far < 26 and near.k.charge >= RIDERS and k.brace + r.f.hold >= 40 and near.momentum > 0.3 and r.order ~= "charge" and r.order ~= "withdraw" and r.stance == "engage" then
		local dx, dz = near.x - r.x, near.z - r.z
		local long = max(0.01, sqrt(dx * dx + dz * dz))
		if (near.vx * dx + near.vz * dz) < 0 then
			return r.x, r.z, dx / long, dz / long, false, nil
		end
	end
	if r.order == "march" or r.order == "withdraw" then
		return r.goal_x, r.goal_z, r.face_x, r.face_z, r.run == 1 or r.order == "withdraw", nil
	end
	if target then
		local dx, dz = target.x - r.x, target.z - r.z
		local long = max(0.01, sqrt(dx * dx + dz * dz))
		local gap = edge(r, target)
		if k.range > 0 and r.ammo >= 1 and r.order == "attack" then
			if gap <= k.range * 0.85 then
				return r.x, r.z, dx / long, dz / long, false, nil
			end
			return target.x, target.z, dx / long, dz / long, r.run == 1, nil
		end
		local sprint = if k.run > 6 then 45 else 24
		-- An attack saves its breath; a charge doesn't.
		local fresh = r.tired < 45 or gap - r.hd < 6
		return target.x, target.z, dx / long, dz / long, r.order == "charge" or fresh and (r.run == 1 or gap - r.hd < sprint), target
	end
	-- Holding: it faces what comes, and steps in when it may.
	local foe = if r.foe ~= 0 then by_id[r.foe] else nil
	if foe and not foe._gone and foe.side ~= r.side then
		local dx, dz = foe.x - r.x, foe.z - r.z
		local long = max(0.01, sqrt(dx * dx + dz * dz))
		local gap = edge(r, foe) - r.hd
		if r.stance == "engage" and (k.range <= 0 or r.ammo < 1) and gap < 14 and foe.mode ~= "fleeing" then
			return foe.x, foe.z, dx / long, dz / long, gap < 10, foe
		end
		if gap < 40 or (k.range > 0 and r.ammo >= 1) then
			return r.goal_x, r.goal_z, dx / long, dz / long, false, nil
		end
	end
	return r.goal_x, r.goal_z, r.face_x, r.face_z, false, nil
end

local function shoot(b, r, by_id, dt: number)
	local k = r.k
	if k.range <= 0 then
		return
	end
	if r.load > 0 then
		r.load -= dt
	end
	if r.load > 0 or r.foe_side > 0 or r.ammo < 1 or r.mode == "fleeing" or r.stood < 0 then
		return
	end
	if r.vx * r.vx + r.vz * r.vz > 0.6 and k.skirmish ~= 1 then
		return
	end
	local mark = if r.target ~= 0 and r.order ~= "march" then by_id[r.target] else nil
	if not mark or mark.side == r.side or edge(r, mark) > k.range then
		mark = if r.foe ~= 0 then by_id[r.foe] else nil
	end
	if not mark or mark._gone or mark.side == r.side then
		return
	end
	local far = edge(r, mark)
	if not can_shoot(r, mark, far) then
		return
	end
	-- What was left of the step counts, so they shoot as often however long
	-- a step is.
	r.load += k.reload * (0.94 + 0.12 * luck(b))
	r.ammo -= 1
	local shooters = min(r.strength, r.files * min(r.ranks, 4))
	local thick = min(1.25, max(0.35, sqrt(1.2 / (mark.k.file * mark.k.rank)) / mark.f.spread))
	local _, cover = ground(b, mark)
	local hits = shooters * k.accuracy * 0.01 * (1 - 0.55 * far / k.range) * mark.f.cover * cover
	hits *= max(0.5, 1 - r.tired * 0.003) * (1 + (luck(b) * 2 - 1) * b.rules.luck)
	if k.blast > 0 then
		-- A third of those inside the burst are hit.
		hits *= 1 + 1.05 * k.blast * k.blast / (mark.k.file * mark.k.rank * mark.f.spread * mark.f.spread)
	else
		hits *= thick
	end
	-- A shot kills whom it hits, however hard, and no one twice.
	local wounds = min(hits, mark.strength) * min(through(k, mark.k), mark.k.health) * b.rules.pace
	hurt_by(mark, r, wounds)
	mark._shock += k.fear * 0.12
	say(b, "volley", r, mark.id, shooters)
end

-- Its losses, its nerve, and whether it breaks.
local function settle(b, r, dt: number)
	local fell = 0
	if r._wounds > 0 then
		r.hurt += r._wounds
		fell = min(r.strength, floor(r.hurt / r.k.health))
		r.hurt -= fell * r.k.health
		if fell > 0 then
			r.strength -= fell
			-- Those who did it get the credit, by what each did.
			for from, share in r._from or {} do
				from.kills += fell * share / r._wounds
			end
		end
	end
	if r.k.morale < 100 and r.mode ~= "fleeing" then
		local share = fell / r.start
		r.shock += share * 100
		local worst = if r._worst >= 2 then 1 + 0.35 * r.f.sides * (r._worst - 1) else 1
		r.morale -= (share * 78 * worst + r._shock) * b.rules.nerve
		if r._foes > 0 then
			-- Doing worse than the enemy, in the share of each that falls.
			local losing = r._wounds / (r.k.health * r.start) - r._dealt
			r.morale -= max(-0.4, min(1.4, losing / dt * 90)) * dt * b.rules.nerve
			r.morale -= (r._fear * 0.014 + max(0, r._foes - 1) * 0.7) * dt * b.rules.nerve
		end
	end
	if r.strength < 1 then
		r.strength = 0
		r.mode = "gone"
		r._gone = true
		say(b, "destroyed", r, r.foe, 0)
		if r.general then
			say(b, "general_fell", r, r.foe, 0)
		end
	end
	if fell > 0 then
		Battle.shape(r)
	end
	return fell
end

-- It runs from the enemy towards where it came from.
local function flee(b, r, dt: number)
	local dx, dz = r.home_x - r.x, r.home_z - r.z
	local home = sqrt(dx * dx + dz * dz)
	if home > 1 then
		dx, dz = dx / home, dz / home
	else
		dx, dz = -r.face_x, -r.face_z
	end
	local near = r._near
	if near then
		local ax, az = r.x - near.x, r.z - near.z
		local long = max(0.01, sqrt(ax * ax + az * az))
		local weight = max(0.3, min(2.5, 40 / max(8, r._near_far or 40)))
		dx, dz = dx + ax / long * weight, dz + az / long * weight
	end
	-- Past home it keeps going the way it was.
	if home < 12 then
		dx, dz = dx - r.face_x, dz - r.face_z
	end
	local long = sqrt(dx * dx + dz * dz)
	if long < 0.2 and near then
		-- The enemy stands between it and home, so the two pulls cancel:
		-- it runs straight away from them.
		dx, dz = r.x - near.x, r.z - near.z
		long = sqrt(dx * dx + dz * dz)
	end
	if long < 0.01 then
		dx, dz, long = -r.face_x, -r.face_z, 1
	end
	turn(r, dx / long, dz / long, 2.4 * dt)
	return r.fx * r.k.run * 1.05, r.fz * r.k.run * 1.05
end

-- Slows one that runs at an enemy so that it stops at their front rank,
-- however long the step: a block that ran on into another would count as
-- being round its side.
local function meet_front(r, foe, dt: number)
	if r._near_far > r._out + (r.k.run + foe.k.run) * dt then
		return
	end
	local gap, ox, oz = gap_between(r, foe)
	local own = r.vx * ox + r.vz * oz
	local closing = (own + max(0, -(foe.vx * ox + foe.vz * oz))) * dt
	local room = max(0, gap) + 0.3
	if own > 0 and closing > room then
		local off = own * (1 - room / closing)
		r.vx -= ox * off
		r.vz -= oz * off
	end
end

-- Works out how each regiment moves until the next step.
local function move(b, r, by_id, dt: number)
	local k, f = r.k, r.f
	local going = ground(b, r) * (r.going or 1)
	local weary = 1 - r.tired * 0.004
	local wide = (0.35 + 5 / (r.hw + 3)) * f.turn
	if r.mode == "fleeing" then
		local vx, vz = flee(b, r, dt)
		r.vx, r.vz = vx * going * weary, vz * going * weary
		r.stood = 0
		if r.calm > 5 and r.routs <= b.rules.rallies and r.k.morale < 100 then
			r.morale += 4 * dt
			if r.morale > r.k.morale * 0.32 then
				r.mode = "rallying"
				r.order = "hold"
				r.goal_x, r.goal_z = r.x, r.z
				say(b, "rallied", r, 0, r.strength)
			end
		elseif r.routs > b.rules.rallies or r.strength < r.start * 0.1 then
			local dx, dz = r.x - r.home_x, r.z - r.home_z
			if r.calm > 9 or dx * dx + dz * dz > 40000 then
				r.mode = "gone"
				r._gone = true
				r.vx, r.vz = 0, 0
				say(b, "left", r, 0, r.strength)
			end
		end
		return
	end
	if r._foe then
		-- In the fight: it turns to its foe unless others hold its front.
		local dx, dz = r._foe.x - r.x, r._foe.z - r.z
		local long = max(0.01, sqrt(dx * dx + dz * dz))
		if r._side ~= 1 and r._foes == 1 then
			turn(r, dx / long, dz / long, wide * 0.5 * dt)
		end
		local pull = r.order == "withdraw" or (r.order == "march" and r.run == 1)
		if pull then
			local gx, gz = r.goal_x - r.x, r.goal_z - r.z
			local far = max(0.01, sqrt(gx * gx + gz * gz))
			r.vx, r.vz = gx / far * k.run * 0.7 * weary * going, gz / far * k.run * 0.7 * weary * going
		else
			r.vx, r.vz = r._px, r._pz
		end
		r.mode = "fighting"
		r.momentum = max(0, r.momentum - dt)
		return
	end
	local tx, tz, wx, wz, running, foe = intent(b, r, by_id)
	local dx, dz = tx - r.x, tz - r.z
	local far = sqrt(dx * dx + dz * dz)
	if r.via_x and (r.via_x ~= 0 or r.via_z ~= 0) then
		-- Something found it a way round a wall: it goes by this corner.
		local cx, cz = r.via_x - r.x, r.via_z - r.z
		local corner = sqrt(cx * cx + cz * cz)
		if corner < 3 or corner > far * 4 then
			r.via_x, r.via_z, r.seek = 0, 0, 1
		else
			tx, tz, wx, wz, foe = r.via_x, r.via_z, nil, nil, nil
			dx, dz, far = cx, cz, corner
		end
	end
	local pace = (if running then k.run else k.walk) * f.speed * weary * going
	if r.stood < 0 then
		pace *= 0.35
	end
	local vx, vz = 0, 0
	if far > 0.3 then
		dx, dz = dx / far, dz / far
		local ahead = r.fx * dx + r.fz * dz
		if not foe and far < max(5, r.hd * 1.6) and wx then
			-- A few steps: it shuffles over without turning about.
			local slow = min(pace * 0.6, far / max(dt, 0.001))
			vx, vz = dx * slow, dz * slow
			turn(r, wx, wz, wide * dt)
		else
			if ahead < -0.35 and r.foe_side == 0 then
				-- About turn: every soldier turns on the spot.
				r.fx, r.fz = -r.fx, -r.fz
				ahead = -ahead
				r.stood = min(r.stood, -0.6)
				r.momentum = 0
			end
			turn(r, dx, dz, wide * dt)
			local on = max(0, r.fx * dx + r.fz * dz)
			local speed = pace * on * on
			if not foe then
				speed = min(speed, far / max(dt, 0.001))
			end
			vx, vz = r.fx * speed, r.fz * speed
		end
	elseif wx then
		turn(r, wx, wz, wide * dt)
		if r.order == "march" or r.order == "withdraw" then
			if r.fx * wx + r.fz * wz > 0.98 then
				r.order = "hold"
				say(b, "in_place", r, 0, 0)
			end
		end
	end
	local wanted = vx * vx + vz * vz
	-- Friends' shoving is part of where it is off to, so it can't pile up
	-- step by step.
	vx += r._px
	vz += r._pz
	-- Soldiers take a moment to get going and to stop.
	local most = (if k.run > 6 then 6 else 4) * dt
	local cx, cz = vx - r.vx, vz - r.vz
	local change = sqrt(cx * cx + cz * cz)
	local fast = k.run * 0.55 * f.speed
	local ran = r.vx * r.vx + r.vz * r.vz > fast * fast
	if change > most then
		cx, cz = cx / change * most, cz / change * most
	end
	r.vx += cx
	r.vz += cz
	local speed = sqrt(r.vx * r.vx + r.vz * r.vz)
	if running and ran and speed > fast then
		r.momentum = min(1, r.momentum + dt / 3)
	else
		r.momentum = max(0, r.momentum - dt * 1.5)
	end
	if running and r._near and not r._near._gone then
		meet_front(r, r._near, dt)
	end
	-- One that is only shoved aside a little still stands.
	local moving = wanted > 0.06 or speed > 1
	if moving then
		r.stood = if r.stood < 0 then min(0, r.stood + dt) else 0
	else
		r.stood = min(9, r.stood + dt)
	end
	if r.mode == "rallying" and r.morale < k.morale * 0.5 and not moving then
		return
	end
	if moving then
		r.mode = if foe and running then "charging" else "marching"
	elseif k.range > 0 and r.ammo >= 1 and r.foe ~= 0 then
		r.mode = "shooting"
	else
		r.mode = "waiting"
	end
end

-- Marks who is gone and lists those on the field.
local function on_field(b)
	local live = {}
	for _, r in b.regiments do
		r._gone = r.mode == "gone" or r.arrive > b.time or r.strength < 1
		if not r._gone then
			r._out = sqrt(r.hw * r.hw + r.hd * r.hd)
			live[#live + 1] = r
		end
	end
	return live
end

-- The regiments whose turn it is look round before a step of `dt` seconds.
-- Each looks twice a second, or every other step of a battle that runs fast,
-- so a big battle spreads the work.
function Battle.look(b, dt: number)
	if b.phase == "over" then
		return
	end
	dt *= b.rules.speed
	local live = on_field(b)
	local every = max(1, floor(LOOK / dt + 0.5))
	if every == 1 and dt < LOOK * 0.8 then
		every = 2
	end
	for i, r in live do
		if (b.steps + i) % every == 0 then
			look(b, r, live, dt * every)
		end
	end
end

-- One step of the battle, `dt` seconds of it: 0.1 is a good one. It works
-- out who fights, who falls and who breaks, and how fast each regiment moves
-- until the next step; `Battle.advance` then moves them. What happened is
-- in `b.events`. Steps up to half a second long go the same way, within what
-- luck does. Longer ones do for a rough idea: at a second, a battle can be won
-- one time in ten more or less often, and past that lines run through each
-- other.
-- The regiments look round first, unless they `looked` already: a game has
-- `Battle.look` and the generals on another frame than the step.
function Battle.step(b, dt: number, looked: boolean?)
	table.clear(b.events)
	if b.phase == "over" then
		return
	end
	if not looked then
		Battle.look(b, dt)
	end
	dt *= b.rules.speed
	b.steps += 1
	for _, r in b.regiments do
		if r.arrive > 0 and r.arrive <= b.time and r.mode ~= "gone" then
			r.arrive = 0
			say(b, "arrived", r, 0, r.strength)
		end
	end
	local live, by_id = on_field(b), {}
	for _, r in b.regiments do
		by_id[r.id] = r
		if r._gone then
			r.vx, r.vz = 0, 0
		end
	end
	for _, r in live do
		r._wounds, r._dealt, r._shock, r._fear = 0, 0, 0, 0
		r._foes, r._worst, r._from = 0, 0, false
		r._foe, r._side = false, 9
		r._px, r._pz = 0, 0
		r._still = r.vx * r.vx + r.vz * r.vz < 0.05
		local near = if r.foe ~= 0 then by_id[r.foe] else nil
		if near and not near._gone then
			r._near, r._near_far = near, edge(r, near)
		else
			r._near = false
		end
	end
	-- Who touches whom: a sweep along x, so only near ones are compared.
	-- They are put in order as whole numbers, millimetres and then whose.
	local count = #live
	local order = table.create(count)
	for i, r in live do
		local fx, fz = abs(r.fx), abs(r.fz)
		local half = fx * r.hd + fz * r.hw
		r._half, r._deep = half, fz * r.hd + fx * r.hw
		half += 1.5 + min(6, r.k.reach)
		r._low, r._high = r.x - half, r.x + half
		order[i] = floor(r._low * 1000) * 8192 + i
	end
	table.sort(order)
	for i, key in order do
		order[i] = live[key % 8192]
	end
	for i = 1, count do
		local a = order[i]
		for j = i + 1, count do
			local c = order[j]
			if c._low > a._high then
				break
			end
			-- Friends only keep off each other's heels; enemies reach further.
			local friends = a.side == c.side
			local near = if friends then 1.2 else 8
			if abs(c.z - a.z) <= a._deep + c._deep + near and (not friends or abs(c.x - a.x) <= a._half + c._half + near) then
				local one, two = a, c
				if c.id < a.id then
					one, two = c, a
				end
				local gap, ox, oz = gap_between(one, two)
				if friends then
					if gap < 1.2 then
						part(one, two, gap, ox, oz)
					end
				elseif gap < in_reach(one, two) and not (a.mode == "fleeing" and c.mode == "fleeing") then
					fight(b, one, two, gap, ox, oz, dt)
					one._fear += two.k.fear
					two._fear += one.k.fear
				end
			end
		end
	end
	for _, r in live do
		if r._foe then
			r.foe, r.foe_side = r._foe.id, r._side
			r.calm = 0
		else
			r.foe_side = 0
		end
		if r.impact > 0 then
			r.impact = max(0, r.impact - dt / IMPACT)
		end
		shoot(b, r, by_id, dt)
	end
	for _, r in live do
		settle(b, r, dt)
	end
	for _, r in live do
		if r.morale <= 0 and r.mode ~= "fleeing" and not r._gone then
			local foe = r._foe
			if foe and foe.morale <= 0 and foe.mode ~= "fleeing" and not foe._gone and foe.morale < r.morale then
				-- Both are at their end: the enemy cracks first.
				r.morale = 0.01
			else
				break_away(b, r)
			end
			if foe and foe.k.morale < 100 and foe.mode ~= "fleeing" and foe._foe == r then
				foe._lift = 6
			end
		end
	end
	for _, r in live do
		if r._lift > 0 then
			-- They run! It does a tired regiment good.
			r.morale = min(max(r.morale, r.k.morale), r.morale + r._lift)
			r._lift = 0
		end
		r.morale = max(0, min(100, r.morale))
	end
	for _, r in live do
		if not r._gone then
			move(b, r, by_id, dt)
			-- Running and fighting tire; standing rests.
			local tire
			if r.mode == "fighting" then
				tire = 0.85
			elseif r.mode == "charging" or r.mode == "fleeing" or r.momentum > 0.2 then
				tire = 1.5
			elseif r.mode == "marching" then
				tire = 0.12
			else
				tire = -1.4
			end
			if tire > 0 then
				tire *= b.rules.tire * 60 / max(1, r.k.stamina) * (if r.k.stamina >= 100 then 0 else 1)
			end
			r.tired = max(0, min(100, r.tired + tire * dt))
		end
	end
	Battle.count(b)
	b.time += dt
end

-- Moves every regiment `dt` seconds on, at the speed the last step gave it.
function Battle.advance(b, dt: number)
	dt *= b.rules.speed
	for _, r in b.regiments do
		r.x += r.vx * dt
		r.z += r.vz * dt
	end
end

-- Adds up the armies, and ends the battle when one side is left.
function Battle.count(b)
	local armies, sides = {}, {}
	for _, r in b.regiments do
		local army = armies[r.army]
		if not army then
			army = { army = r.army, side = r.side, start = 0, left = 0, fighting = 0, kills = 0, regiments = 0, broken = 0, lost = 0 }
			armies[r.army] = army
		end
		local side = sides[r.side]
		if not side then
			side = { side = r.side, start = 0, fighting = 0 }
			sides[r.side] = side
		end
		army.start += r.start
		army.left += r.strength
		army.kills += r.kills
		army.lost += r.start - r.strength
		army.regiments += 1
		side.start += r.start
		if r.mode ~= "gone" and r.mode ~= "fleeing" and r.strength > 0 then
			army.fighting += r.strength
			side.fighting += r.strength
		else
			army.broken += 1
		end
	end
	b.armies = armies
	local standing, last, seen = 0, 0, 0
	for _, side in sides do
		seen += 1
		if side.fighting > 0 and side.fighting >= side.start * b.rules.breaks * 0.01 then
			standing += 1
			last = side.side
		else
			for _, r in b.regiments do
				if r.side == side.side and r.mode ~= "gone" and r.mode ~= "fleeing" and r.strength > 0 and r.arrive <= b.time then
					r.routs = max(r.routs, b.rules.rallies)
					break_away(b, r)
				end
			end
		end
	end
	if seen >= 2 and standing <= 1 then
		b.phase = "over"
		b.winner = last
		-- Those left on the field stand; the beaten run on for home.
		for _, r in b.regiments do
			if r.mode == "fleeing" then
				r.vx, r.vz = flee(b, r, 1)
			elseif r.mode ~= "gone" then
				r.vx, r.vz, r.foe_side = 0, 0, 0
				r.mode = "waiting"
			end
		end
		table.insert(b.events, { name = "over", id = 0, army = last, other = 0, n = floor(b.time + 0.5), x = 0, z = 0 })
	end
end

-- Gives a regiment an order.
function Battle.order(r, order: string, said)
	said = said or {}
	if r.mode == "fleeing" or r.mode == "gone" then
		return false
	end
	local was, was_x, was_z = r.target, r.goal_x, r.goal_z
	r.order = order
	r.run = if said.run then 1 else 0
	if order == "attack" or order == "charge" then
		r.target = said.target or 0
	else
		r.target = 0
		r.goal_x = said.x or r.x
		r.goal_z = said.z or r.z
		if said.fx and said.fz then
			local long = sqrt(said.fx * said.fx + said.fz * said.fz)
			if long > 1e-6 then
				r.face_x, r.face_z = said.fx / long, said.fz / long
			end
		elseif order == "hold" then
			r.face_x, r.face_z = r.fx, r.fz
		else
			local dx, dz = r.goal_x - r.x, r.goal_z - r.z
			local far = sqrt(dx * dx + dz * dz)
			if far > 0.5 then
				r.face_x, r.face_z = dx / far, dz / far
			end
		end
	end
	if said.files then
		r.want_files = said.files
	end
	if r.target ~= was or r.target == 0 and abs(r.goal_x - was_x) + abs(r.goal_z - was_z) > 20 then
		-- Somewhere else altogether, so the old way there is no use.
		r.via_x, r.via_z, r.seek = 0, 0, 1
	end
	return true
end

-- Changes a regiment's formation. It is slow and weak while it forms up.
function Battle.form(r, f)
	r.f = f
	r.want_files = 0
	r.stood = -2.5
	r.momentum = 0
	Battle.shape(r)
end

-- Wounds a regiment from outside the battle: a hero's blow, a spell or a
-- bomb. `wounds` is in the same points as a soldier's health.
function Battle.strike(b, r, wounds: number, shock: number?): number
	if r.mode == "gone" or r.strength < 1 or wounds <= 0 then
		return 0
	end
	r._wounds, r._dealt, r._shock, r._fear = wounds, 0, shock or 0, 0
	r._foes, r._worst, r._from = 0, 0, false
	return settle(b, r, 0.1)
end

-- The enemy general. It thinks about once a second and gives its regiments
-- the same orders a player would.

-- How well one kind does against another, soldier to soldier.
local function suits(k, c): number
	return (k.attack - c.defence) * 0.4 + (k.defence - c.attack) * 0.3 + k.damage / c.health * 20 - c.damage / k.health * 20
end

-- What `r`'s charge is worth against `c` as it stands now.
local function charging(r, c): number
	if c.foe_side > 0 or c.fx * (c.x - r.x) + c.fz * (c.z - r.z) > 0 then
		return 45
	end
	-- Head on into spears is how a charge dies.
	return -max(0, c.k.brace + c.f.hold) * 0.7
end

-- Gives orders to an army's regiments, by its plan: `hold`, `advance`,
-- `envelop` or `rush`.
function Battle.think(b, army: number, plan: string)
	if plan == "none" or b.phase == "over" then
		return
	end
	local own, foes = {}, {}
	local side = nil
	local ox, oz, ex, ez, on, en = 0, 0, 0, 0, 0, 0
	for _, r in b.regiments do
		if r.army == army then
			side = r.side
		end
	end
	for _, r in b.regiments do
		if r.mode ~= "gone" and r.strength > 0 and r.arrive <= b.time then
			if r.army == army then
				if r.mode ~= "fleeing" then
					table.insert(own, r)
					ox += r.x * r.strength
					oz += r.z * r.strength
					on += r.strength
				end
			elseif r.side ~= side and r.mode ~= "fleeing" then
				table.insert(foes, r)
				ex += r.x * r.strength
				ez += r.z * r.strength
				en += r.strength
			end
		end
	end
	if #own == 0 or #foes == 0 then
		return
	end
	ox, oz, ex, ez = ox / on, oz / on, ex / en, ez / en
	local wx, wz = ex - ox, ez - oz
	local apart = max(0.01, sqrt(wx * wx + wz * wz))
	wx, wz = wx / apart, wz / apart
	local rx, rz = -wz, wx
	-- Where the front of its fighting line is, and how wide the armies are.
	local front, slow, closest = -1e9, 1e9, 1e9
	for _, r in own do
		if r.k.range <= 0 and r.k.run <= 6 then
			front = max(front, (r.x - ox) * wx + (r.z - oz) * wz)
			slow = min(slow, r.k.walk * r.f.speed)
		end
	end
	local line = front > -1e8
	if not line then
		front = 0
	end
	local wide = 10
	for _, c in foes do
		wide = max(wide, abs((c.x - ex) * rx + (c.z - ez) * rz) + c.hw)
	end
	-- How far each is from each enemy's edge, which way each enemy is across
	-- and how good a mark it is for anybody, worked out once: the choices
	-- below ask for them again and again.
	local many = #foes
	local fars, acrosses, taken, wavers = {}, table.create(many), {}, false
	local marks, fast_marks = table.create(many), table.create(many)
	for j, c in foes do
		acrosses[j] = (c.x - ex) * rx + (c.z - ez) * rz
		local mark = (1 - c.morale / 100) * 18 + (if c.foe_side > 0 then 16 else 0)
		marks[j] = mark + (if c.k.range > 0 then 14 else 0)
		fast_marks[j] = mark + (if c.k.range > 0 then 45 else 0)
	end
	-- A big army hears its orders in turns, so its general never thinks for
	-- longer than a middling one's does.
	local turns = min(4, math.ceil(#own * many / 240))
	local turn_now = floor(b.time + 0.5) % turns
	for i, r in own do
		if r.target ~= 0 then
			taken[r.target] = (taken[r.target] or 0) + 1
		end
		if r.foe_side > 0 then
			closest = 0
			wavers = wavers or r.morale < r.k.morale * 0.45
		elseif i % turns == turn_now then
			local row = table.create(many)
			local least = 1e9
			for j, c in foes do
				local far = edge(r, c)
				row[j] = far
				if far < least then
					least = far
				end
			end
			closest = min(closest, max(0, least - r.hd))
			fars[i] = row
		end
	end
	-- What each kind makes of each enemy, once for each kind there is.
	local suited = {}
	local wait = plan == "hold" and closest > 24
	-- Once the armies have run through each other, the way from one's middle
	-- to the other's says nothing: each regiment goes for its own mark, or
	-- both would stand about for ever.
	local loose = plan ~= "hold" and closest > 0 and apart < 60
	local deaf = if b.time < HORN then DEAF * min(1, b.rules.luck * 3) else 0
	for i, r in own do
		local row = fars[i]
		if row and not (deaf > 0 and r.order == "hold" and luck(b) < deaf) then
			local across = (r.x - ox) * rx + (r.z - oz) * rz
			local fast = r.k.run > 6
			local ranged = r.k.range > 0 and r.ammo >= 1
			-- The enemy it would have to pass to reach the ones behind, and
			-- the nearest of them all.
			local guard, guard_far = nil, 1e9
			local near, near_far = nil, 1e9
			for j, c in foes do
				local far = row[j]
				if far < near_far then
					near, near_far = c, far
				end
				if far < guard_far and c.k.range <= 0 and c.foe_side == 0 then
					guard, guard_far = c, far
				end
			end
			local suit = suited[r.k]
			if not suit then
				suit = table.create(many)
				for j, c in foes do
					suit[j] = suits(r.k, c.k) + (if fast then fast_marks[j] else marks[j])
				end
				suited[r.k] = suit
			end
			local charges = r.k.charge * r.f.press > 40
			local each_metre = if fast then 0.45 elseif plan == "rush" then 1.1 else 0.9
			local each_taken = if fast then 10 else 16
			local past_guard = if fast or not guard then 1e9 else guard_far + 3
			local best, best_worth, best_far = nil, -1e9, 0
			for j, c in foes do
				local far = row[j]
				-- The wings look to their own side of the field.
				local worth = suit[j] - max(0, far - r.hd) * each_metre - abs(acrosses[j] - across) * 0.3
				if far > past_guard and c ~= guard then
					worth -= 30 * each_metre
				end
				if charges then
					worth += charging(r, c)
				end
				if taken[c.id] then
					worth -= taken[c.id] * each_taken
				end
				if c.id == r.target then
					worth += 14
				end
				if worth > best_worth then
					best, best_worth, best_far = c, worth, far
				end
			end
			local far = max(0, best_far - r.hd)
			if ranged then
				if near and near_far - r.hd < 20 and near.k.range <= 0 and near.foe_side == 0 and line and (r.x - ox) * wx + (r.z - oz) * wz > front - 20 and plan ~= "rush" then
					-- Back behind the line before they reach it.
					Battle.order(r, "withdraw", { x = r.x - wx * 25, z = r.z - wz * 25, fx = wx, fz = wz })
				elseif plan == "hold" or far > r.k.range * 0.85 then
					if not wait then
						local ahead, hx, hz = min(apart * 0.5, far - r.k.range * 0.8), wx, wz
						if loose then
							local dx, dz = best.x - r.x, best.z - r.z
							local long = max(0.01, sqrt(dx * dx + dz * dz))
							ahead, hx, hz = far - r.k.range * 0.8, dx / long, dz / long
						end
						if ahead > 3 and plan ~= "hold" then
							Battle.order(r, "march", { x = r.x + hx * ahead, z = r.z + hz * ahead, fx = hx, fz = hz })
						end
					end
				elseif r.order ~= "hold" then
					Battle.order(r, "hold", { fx = wx, fz = wz })
				end
			elseif wait then
				-- It lets them come.
				if r.order ~= "hold" and r.order ~= "march" then
					Battle.order(r, "hold", { fx = wx, fz = wz })
				end
			elseif fast then
				-- Round the end of their line, then into a flank or the archers.
				local dx, dz = best.x - r.x, best.z - r.z
				local behind = dx * wx + dz * wz
				local out = if across >= 0 then 1 else -1
				local past = (r.x - ex) * rx * out + (r.z - ez) * rz * out
				local open = best.foe_side > 0 or best.k.range > 0 or best_worth > 30
				if not loose and behind > 25 and past < wide + 12 and not (open and far < 60 and best.k.brace < 40) then
					local swing = if plan == "envelop" then 1 else 0.8
					Battle.order(r, "march", {
						x = ex + rx * out * (wide + 18) - wx * 12 * swing,
						z = ez + rz * out * (wide + 18) - wz * 12 * swing,
						run = closest < 60,
					})
				elseif loose or open or closest < 12 then
					Battle.order(r, "charge", { target = best.id })
				end
			elseif plan == "rush" or loose or far < 32 or r.k.brace >= 60 and far < 12 then
				local r_behind = (r.x - ox) * wx + (r.z - oz) * wz < front - 14
				-- A reserve goes in when a friend wavers.
				if plan == "rush" or loose or not r_behind or wavers or best.foe_side == 0 and far < 18 then
					local all_out = r.k.charge > 20 or plan == "rush" and far < 32
					Battle.order(r, if all_out then "charge" else "attack", { target = best.id })
				end
			else
				-- The line goes forward together, as fast as its slowest.
				local along = (r.x - ox) * wx + (r.z - oz) * wz
				local lead = max(0, front - along)
				local held = lead > 14
				local ahead = min(apart * 0.6, 14) + (if held then 0 else lead)
				if plan == "envelop" and abs(across) < wide * 0.35 then
					-- The middle hangs back so the wings close first.
					ahead *= 0.6
				end
				Battle.order(r, "march", { x = r.x + wx * ahead, z = r.z + wz * ahead, fx = wx, fz = wz })
			end
		end
	end
end

-- Stands a regiment on ground this high, metres, and this steep, degrees: a
-- slope slows it.
function Battle.stand(r, height: number, slope: number)
	r.y = height
	r.going = if slope > 45 then 0.15 elseif slope > 8 then 1 - (slope - 8) * 0.023 else 1
end

-- Whether it is an army's turn to think after a step of `dt` seconds of the
-- battle: each does once a second, one after another.
function Battle.due(b, army: number, dt: number): boolean
	local beat = max(1, floor(1 / dt + 0.5))
	return (b.steps + army * max(1, floor(beat / 4))) % beat == 0
end

-- One whole step of a battle that plays by itself, in the order a game takes
-- it: who fights and who falls, then, halfway to the next, the generals whose
-- turn it is think, by the plan each army has in `plans`, and the regiments
-- whose turn it is look round.
function Battle.turn(b, dt: number, plans)
	Battle.step(b, dt, true)
	Battle.advance(b, dt * 0.5)
	for army, plan in plans or {} do
		if Battle.due(b, army, dt * b.rules.speed) then
			Battle.think(b, army, plan)
		end
	end
	Battle.look(b, dt)
	Battle.advance(b, dt * 0.5)
end

-- Plays a battle on its own until it ends or `seconds` have passed, with a
-- plan for each army, and calls `each(b)` every step when given.
function Battle.play(b, seconds: number, plans, each)
	local dt = min(0.1, 0.5 / b.rules.speed)
	while b.phase ~= "over" and b.time < seconds do
		Battle.turn(b, dt, plans)
		if each then
			each(b)
		end
	end
	return b
end

return Battle
