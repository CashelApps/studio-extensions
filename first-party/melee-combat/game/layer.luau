-- Joins the rules in `core.luau` to a Cashel game. It reads what a fighter
-- is asked to do, picks whom it aims at, moves and turns it, finds what its
-- blows meet and keeps it all in the object's shared `melee` state, the
-- same way in a side-on, a top-down and a 3D game. A port to another
-- engine writes this file again and keeps `core.luau` as it is.

local Core = require(game.ReplicatedStorage["cashel-melee_combat-core"])
local Weapons = require(game.ReplicatedStorage["cashel-melee_combat-weapons"])

local Layer = {}

local abs, floor, max, min = math.abs, math.floor, math.max, math.min
local atan2, cos, sin, sqrt = math.atan2, math.cos, math.sin, math.sqrt
local PI = math.pi

local KIND = "cashel.melee_combat.fighter"
local LOOKS = "cashel.melee_combat.looks"
Layer.KIND, Layer.LOOKS = KIND, LOOKS

-- The kinds of world a fight can be in, as a fighter's state keeps them.
local SIDE, TOP, DEEP = 1, 2, 3
local WORLDS = { side_on = SIDE, top_down = TOP, three_d = DEEP }
Layer.SIDE, Layer.TOP, Layer.DEEP = SIDE, TOP, DEEP

-- What a fighter works with when its game has it. A script may name only
-- what its game declares, so these go through `get` and `put`, which pass
-- over whatever is missing.
local PART = {
	points = "health.points",
	safe = "health.safe",
	team = "team.number",
	face_x = "facing.x",
	face_y = "facing.y",
	yaw = "look.yaw",
	locked = "lock_on.target",
	fx_at = "melee_fx.at",
	fx_deep = "melee_fx.deep",
	fx_when = "melee_fx.when",
}
-- A fighter's own state, by name. A game has it only once something in it
-- fights, and a call that writes out a name the game doesn't have stops its
-- scripts from loading, so every call takes the name from here.
local FIGHT = {
	kind = "melee",
	doing = "melee.doing",
	move = "melee.move",
	when = "melee.when",
	hold = "melee.hold",
	open = "melee.open",
	stamina = "melee.stamina",
	combo = "melee.combo",
	last = "melee.last",
	hurt = "melee.hurt",
	wants = "melee.wants",
	target = "melee.target",
	aim = "melee.aim",
	drive = "melee.drive",
	struck = "melee.struck",
	step = "melee.step",
	weapon = "melee.weapon",
}
Layer.FIGHT = FIGHT
-- What hits, blocks and the rest are to the looks, by number.
local EFFECT = { hit = 1, heavy = 2, blocked = 3, parried = 4, broken = 5 }
Layer.EFFECT = EFFECT

-- Ticks something stays safe from anything else after a melee blow, so an
-- enemy shows its push and a string of blows still lands.
local TOUCHED = 10
-- How far ahead the end of "down" is set for something out of health.
local GONE = 100000000
local REST = 128
local PERSON = 1.8

local function get(o, field)
	local ok, a, b = pcall(game.get, o, field)
	if ok then
		return a, b
	end
	return nil
end

local function put(o, field, a, b)
	return (pcall(game.set, o, field, a, b))
end

local function wrap(a)
	return (a + PI) % (2 * PI) - PI
end
Layer.wrap = wrap

-- A number another script or an event gave, from 0 to `most`: `usual` when
-- it is missing or no number at all.
local function given(value, usual, most)
	local n = tonumber(value)
	if n == nil or n ~= n then
		return usual
	end
	return max(0, min(most, n))
end
-- The longest an order, a guard or a stagger lasts, in seconds.
local LONGEST = 60

-- The unit vector an angle points along. In 3D 0 is -z, the way a model
-- faces, and grows to the left; in a flat game 0 is right and grows up.
local function way_of(world, a)
	if world == DEEP then
		return -sin(a), 0, -cos(a)
	elseif world == SIDE then
		return if cos(a) < 0 then -1 else 1, 0, 0
	end
	return cos(a), sin(a), 0
end
Layer.way_of = way_of

local function angle_of(world, x, y, z)
	if world == DEEP then
		return atan2(-x, -z)
	elseif world == SIDE then
		return if x < 0 then PI else 0
	end
	return atan2(y, x)
end
Layer.angle_of = angle_of

-- STATE ----------------------------------------------------------------

-- A fighter as this call sees it: `o` its object, `rules` its settings,
-- each read the first time it is asked for, and `me` what the rules core
-- keeps for it. An object carries sixteen numbers of its own state, so
-- pairs of them share a field. `rules.holding` is the Weapon in its hands,
-- which `take_in_hand` puts there, or false.
local function rules_of(o, rate)
	return setmetatable({ rate = rate, holding = false }, {
		__index = function(rules, key)
			-- How long both freeze for is one of its looks, beside the shake.
			local value = game.setting(o, key, if key == "hit_stop" then LOOKS else KIND)
			if value == nil then
				value = Core.RULES[key]
			end
			local holding = rawget(rules, "holding")
			if holding and Weapons.SHARES[key] then
				value *= holding[key]
			end
			rawset(rules, key, value)
			return value
		end,
	})
end

-- What has been read of the moves and the routines written for fighters, by
-- their words. The same words always read the same and nobody writes to what
-- they come to, so a game whose scripts keep their memory reads each once.
-- Where every call starts afresh, nothing can be kept here.
local MOST_READ = 64
local known = { count = 0, sets = {}, routines = {} }
local function once(kind, words, read, ...)
	local it = known[kind][words]
	if it == nil then
		it = read(...)
		if not table.isfrozen(known) then
			if known.count >= MOST_READ then
				known.count, known.sets, known.routines = 0, {}, {}
			end
			known.count += 1
			known[kind][words] = it
		end
	end
	return it
end

-- Its moves: its own text's, or its style's.
local function moves_of(f)
	if f.set == nil then
		local style, text = f.rules.style, f.rules.moves
		f.set = once("sets", style .. "|" .. text, Core.set_for, style, text)
	end
	return f.set
end

local function routine_of(text)
	return once("routines", text, Core.routine, text)
end

-- What the blow it is making has met, so one swing hits a thing once: up
-- to six, by the last sixteen bits of their handles, three to a number. In
-- a bigger crowd it meets them in the order of those numbers, and the six
-- it keeps are the last ones it met: anything before them has been met.
local MOST_STRUCK = 6
local function mark_of(t)
	return t % 65535 + 1
end

local function unpack_struck(a, b)
	local list = {}
	for _, three in ipairs({ a, b }) do
		while three > 0 do
			list[#list + 1] = three % 65536
			three = floor(three / 65536)
		end
	end
	return list
end

local function pack_struck(list)
	return (list[1] or 0) + (list[2] or 0) * 65536 + (list[3] or 0) * 4294967296,
		(list[4] or 0) + (list[5] or 0) * 65536 + (list[6] or 0) * 4294967296
end

-- The step of its routine it is on, -1 while it was told to block, and where
-- it began in tenths of a metre, 0 until it is asked: one number between
-- them. A place over 50 km out is not kept.
local WIDE = 1048576
local function pack_step(me)
	return if me.home > 0 then me.home * 128 + me.at % 128 else me.at
end

local function unpack_step(step)
	local at = step % 128
	return if at == 127 then -1 else at, max(0, floor(step / 128))
end

local function pack_home(a, b)
	a, b = floor(a * 10 + 0.5) + WIDE / 2, floor(b * 10 + 0.5) + WIDE / 2
	return if min(a, b) > 0 and max(a, b) < WIDE then a + b * WIDE else 0
end

local function unpack_home(home)
	if home == 0 then
		return nil
	end
	return (home % WIDE - WIDE / 2) / 10, (floor(home / WIDE) - WIDE / 2) / 10
end

-- What it is asked for, and what it has in its hands when that isn't its
-- own: `held` is a style by its place in the list and `might` its power in
-- hundredths, each 0 for the fighter's own. All four are in one number of
-- its state. `weapon` beside them is the id of one of the game's Weapons, ""
-- for the one it was made with, kept as a number.
local function pack_wants(me)
	return me.want + 8 * me.button + 64 * me.held + 4096 * me.might
end

local function take_in_hand(f)
	local me, rules = f.me, f.rules
	f.set = nil
	rules.style, rules.moves = nil, nil
	for key in pairs(Weapons.SHARES) do
		rules[key] = nil
	end
	local holding = nil
	if me.held > 0 then
		rules.style, rules.moves = Core.STYLE_ORDER[me.held] or Core.STYLE_ORDER[1], ""
	else
		holding = Weapons.read(if me.weapon ~= "" then me.weapon else game.setting(f.o, "weapon", KIND))
		if holding then
			rules.style, rules.moves = Weapons.fights_as(holding, rules.style, rules.moves)
		end
	end
	rules.holding = holding or false
	if me.might > 0 then
		rules.power = me.might / 100 * (if holding then holding.power else 1)
	end
end

local function load(f)
	local o = f.o
	local wants, want_at = game.get(o, FIGHT.wants)
	local me = {
		doing = Core.DOING[game.get(o, FIGHT.doing) + 1],
		combo = game.get(o, FIGHT.combo),
		target = game.get(o, FIGHT.target),
		want = wants % 8,
		button = floor(wants / 8) % 8,
		held = floor(wants / 64) % 64,
		might = floor(wants / 4096),
		want_at = want_at,
		weapon = Weapons.numbered(game.get(o, FIGHT.weapon)),
	}
	f.me = me
	take_in_hand(f)
	-- A move is kept as its place in the set, which reads its text once.
	local at = game.get(o, FIGHT.move)
	me.move = if at > 0 then moves_of(f).order[at] or "" else ""
	me.struck = unpack_struck(game.get(o, FIGHT.struck))
	me.stamina, me.balance = game.get(o, FIGHT.stamina)
	me.began, me.ends = game.get(o, FIGHT.when)
	me.freeze, me.chain = game.get(o, FIGHT.hold)
	me.open, me.open_until = game.get(o, FIGHT.open)
	me.combo_at, me.spent_at = game.get(o, FIGHT.last)
	me.hurt_at, me.guard_at = game.get(o, FIGHT.hurt)
	me.angle, me.charge = game.get(o, FIGHT.aim)
	local step
	step, me.since = game.get(o, FIGHT.step)
	me.at, me.home = unpack_step(step)
	local bits
	me.speed, bits = game.get(o, FIGHT.drive)
	me.strikes = bit32.extract(bits, 0, 4)
	me.landed = bit32.extract(bits, 4, 2)
	me.locked = bit32.extract(bits, 6, 1)
	me.taken = bit32.extract(bits, 8, 8)
	me.world = bit32.extract(bits, 16, 2)
	me.tall = bit32.extract(bits, 18, 14) / 100
	f.was, f.bits = table.clone(me), bits
	f.scale = (if me.tall > 0 then me.tall else PERSON) / PERSON
end

-- Whether nothing is happening to it, so its next tick can pass it by.
local function at_rest(me, rules, now)
	return me.doing == "ready"
		and me.move == ""
		and me.want == 0
		and me.combo == 0
		and me.taken == 0
		and me.open == 0
		and me.speed == 0
		and me.target == 0
		and me.at == 0
		and now > me.chain
		and (rules.stamina <= 0 or me.stamina >= rules.stamina)
		and (rules.balance <= 0 or me.balance >= rules.balance)
end

local function is_fighter(o)
	local ok, has = pcall(game.has, o, FIGHT.kind)
	return ok and has
end

local function near(world, x, y, z, far, part)
	local ok, found
	if world == DEEP then
		ok, found = pcall(game.nearby_xyz, x, y, z, far, part)
	else
		ok, found = pcall(game.nearby, x, y, far, part)
	end
	return if ok then found else {}
end

-- Seen from above there is no ground to rub on, so what its blow threw
-- would slide for ever: it is slowed until the blow is over, then stopped.
-- Another fighter slows itself.
local function settle(f, marks, share)
	local x, y = game.position(f.o)
	for _, t in ipairs(near(TOP, x, y, 0, 6 * PERSON * f.scale)) do
		if table.find(marks, mark_of(t)) and t ~= f.o and not is_fighter(t) then
			local vx, vy = game.velocity(t)
			local keep = if vx * vx + vy * vy < 0.1 then 0 else share
			pcall(game.set_velocity, t, vx * keep, vy * keep)
		end
	end
end

local function save(f)
	local o, me, was = f.o, f.me, f.was
	if me.world == TOP and me.struck ~= was.struck and #was.struck > 0 then
		-- What its blow threw stops once the blow lets go of it.
		local gone = {}
		for _, mark in ipairs(was.struck) do
			if not table.find(me.struck, mark) then
				gone[#gone + 1] = mark
			end
		end
		if #gone > 0 then
			settle(f, gone, 0)
		end
	end
	local function pair(field, a, b)
		if me[a] ~= was[a] or me[b] ~= was[b] then
			game.set(o, field, me[a], me[b])
		end
	end
	local function one(field, key)
		if me[key] ~= was[key] then
			game.set(o, field, me[key])
		end
	end
	if me.doing ~= was.doing then
		game.set(o, FIGHT.doing, Core.DOES[me.doing])
	end
	one(FIGHT.combo, "combo")
	one(FIGHT.target, "target")
	if me.move ~= was.move then
		game.set(o, FIGHT.move, if me.move == "" then 0 else moves_of(f).at[me.move] or 0)
	end
	if me.struck ~= was.struck then
		game.set(o, FIGHT.struck, pack_struck(me.struck))
	end
	pair(FIGHT.stamina, "stamina", "balance")
	pair(FIGHT.when, "began", "ends")
	pair(FIGHT.hold, "freeze", "chain")
	pair(FIGHT.open, "open", "open_until")
	pair(FIGHT.last, "combo_at", "spent_at")
	pair(FIGHT.hurt, "hurt_at", "guard_at")
	pair(FIGHT.aim, "angle", "charge")
	if me.at ~= was.at or me.home ~= was.home or me.since ~= was.since then
		game.set(o, FIGHT.step, pack_step(me), me.since)
	end
	local wants = pack_wants(me)
	if wants ~= pack_wants(was) or me.want_at ~= was.want_at then
		game.set(o, FIGHT.wants, wants, me.want_at)
	end
	if me.weapon ~= was.weapon then
		game.set(o, FIGHT.weapon, Weapons.number(me.weapon))
	end
	local bits = me.strikes
		+ me.landed * 16
		+ me.locked * 64
		+ (if at_rest(me, f.rules, f.now) then REST else 0)
		+ min(255, me.taken) * 256
		+ me.world * 65536
		+ min(16383, floor(me.tall * 100 + 0.5)) * 262144
	if me.speed ~= was.speed or bits ~= f.bits then
		game.set(o, FIGHT.drive, me.speed, bits)
	end
end

local function fighter(o, now, rate)
	local f = { o = o, now = now, rate = rate, rules = rules_of(o, rate) }
	load(f)
	return f
end

-- What a fighter is doing, by name, without reading all of it.
local function does(o)
	return Core.DOING[game.get(o, FIGHT.doing) + 1]
end

-- A fighter as its looks see it, with its moves, or nil.
function Layer.see(o)
	if not game.exists(o) or not is_fighter(o) then
		return nil
	end
	local f = fighter(o, game.tick(), game.tick_rate())
	moves_of(f)
	return f
end

-- What another part of the game may read of a fighter, or nil.
function Layer.peek(o)
	local f = Layer.see(o)
	return f and f.me
end

-- How much of its health something has left, from 0 to 1, or -1 when it
-- has none to lose or is gone.
function Layer.health_share(o)
	local points = get(o, PART.points)
	if points == nil then
		return -1
	end
	local ok, most = pcall(game.setting, o, "most", "health")
	return if ok and type(most) == "number" and most > 0 then max(0, min(1, points / most)) else -1
end

-- WHAT IS IN ITS HANDS -------------------------------------------------

-- Has a fighter fight with something else from now on: a style by its place
-- in the list, or one of the game's Weapons by its id. `power` is how hard it
-- hits with it (0: as hard as it always does). What it was in the middle of
-- was the old weapon's, so it ends. The game and its rules hear of it as
-- `melee_took`.
local BUSY = { wind_up = true, strike = true, recover = true }
local function take_up(f, held, power, weapon)
	local me = f.me
	local might = floor(given(power, 0, 1000) * 100 + 0.5)
	local changed = me.held ~= held or me.weapon ~= weapon
	if not changed and me.might == might then
		return
	end
	me.held, me.might, me.weapon = held, might, weapon
	take_in_hand(f)
	if changed then
		me.move, me.struck, me.charge, me.chain = "", {}, 0, 0
		if BUSY[me.doing] then
			me.doing, me.began, me.ends, me.speed = "ready", f.now, f.now, 0
		end
		pcall(
			game.emit_with,
			"melee_took",
			{ who = f.o, style = f.rules.style, power = f.rules.power, weapon = Layer.weapon_of(f) or "" },
			f.o
		)
	end
end

-- The id of the Weapon in a fighter's hands, or nil when it fights with a
-- style alone.
function Layer.weapon_of(f)
	if not f.rules.holding then
		return nil
	end
	return if f.me.weapon ~= "" then f.me.weapon else game.setting(f.o, "weapon", KIND)
end

-- The next of what it carries: its own, then each in its list, then its own
-- again.
local function take_next(f)
	local list, at = Core.carried(f.rules.carries, Weapons.read), 0
	if #list == 0 then
		return
	end
	for i, one in ipairs(list) do
		if one.style == f.me.held and one.weapon == f.me.weapon then
			at = i
		end
	end
	local one = list[at + 1]
	if one then
		take_up(f, one.style, one.power, one.weapon)
	else
		take_up(f, 0, 0, "")
	end
end

-- Puts a style in a fighter's hands by its name: "" gives it back its own.
function Layer.take_up(o, style, power)
	if not game.exists(o) or not is_fighter(o) then
		return false
	end
	local held = if style == nil or style == "" then 0 else table.find(Core.STYLE_ORDER, style)
	if held == nil then
		return false
	end
	local f = fighter(o, game.tick(), game.tick_rate())
	take_up(f, held, tonumber(power), "")
	save(f)
	return true
end

-- Puts one of the game's Weapons in a fighter's hands by its id or its
-- name: "" gives it back its own.
function Layer.take_weapon(o, weapon, power)
	if not game.exists(o) or not is_fighter(o) then
		return false
	end
	local id = if weapon == nil or weapon == "" then "" else Weapons.find(weapon)
	if id == nil then
		return false
	end
	local f = fighter(o, game.tick(), game.tick_rate())
	take_up(f, 0, tonumber(power), id)
	save(f)
	return true
end

-- WHERE THINGS ARE -----------------------------------------------------

-- What kind of world it fights in and how tall it stands, worked out the
-- first time it acts. A move's metres are for a person's size, so a
-- one-tile hero and a six-metre giant fight with the same sets.
local function measure(f)
	local o, me, rules = f.o, f.me, f.rules
	local deep, under = pcall(game.underside, o)
	local world = WORLDS[rules.world]
	if world == nil then
		if deep then
			world = DEEP
		elseif game.setting(o, "right", "topdown.move") ~= nil then
			world = TOP
		else
			local _, down = game.gravity()
			world = if down ~= 0 then SIDE else TOP
		end
	end
	local tall = rules.size
	if tall <= 0 then
		if world == DEEP then
			local x, y, z = game.world_position_xyz(o)
			local hit, _, top = game.cast_ray(x, y + 30, z, 0, -60, 0, { o }, true)
			tall = if hit then top - y + (under or 0) else 0
		else
			local wide, high = game.size(o)
			-- From above, a person is drawn about as long as they are wide.
			tall = if world == TOP then 1.5 * max(wide, high) else high
		end
	end
	me.world = world
	me.tall = max(0, floor(tall * 100 + 0.5) / 100)
	f.scale = (if me.tall > 0 then me.tall else PERSON) / PERSON
end

local function place(world, o)
	if world == DEEP then
		return game.world_position_xyz(o)
	end
	local x, y = game.position(o)
	return x, y, 0
end

-- The way something faces, as an angle, or nil when nothing says.
local function facing(world, o)
	if world == DEEP then
		local x, y, z, w = game.world_rotation(o)
		return atan2(2 * (x * z + w * y), 1 - 2 * (x * x + y * y))
	end
	local x, y = get(o, PART.face_x) or 0, get(o, PART.face_y) or 0
	if world == SIDE then
		return if x == 0 then nil elseif x < 0 then PI else 0
	end
	return if x == 0 and y == 0 then nil else atan2(y, x)
end
Layer.facing = facing

-- Where this fighter stands (x, y, z), the middle of its body, which its
-- blows start from (mx, my, mz), and the way it faces.
local function stand(f)
	if f.x then
		return
	end
	local world = f.me.world
	f.x, f.y, f.z = place(world, f.o)
	f.mx, f.my, f.mz = f.x, f.y, f.z
	if world == DEEP then
		local ok, under = pcall(game.underside, f.o)
		f.my = f.y - (if ok and under then under else 0) + f.scale * PERSON * 0.6
	end
	f.face = facing(world, f.o) or f.me.angle
end

-- How far something is from this fighter across the ground, the way to it
-- as an angle, and how far up.
local function way_to(f, t)
	stand(f)
	local world = f.me.world
	local x, y, z = place(world, t)
	local dx, dy, dz = x - f.x, y - f.y, z - f.z
	if world == DEEP then
		return sqrt(dx * dx + dz * dz), atan2(-dx, -dz), dy
	elseif world == SIDE then
		return abs(dx), if dx < 0 then PI else 0, dy
	end
	return sqrt(dx * dx + dy * dy), atan2(dy, dx), 0
end

-- WHOM IT FIGHTS -------------------------------------------------------

local function standing(t)
	local points = get(t, PART.points)
	return points == nil or points > 0
end

-- The one thing it was told to fight, by the object it is made from, or "".
local function sole(f)
	if f.only == nil then
		f.only = f.rules.only or ""
	end
	return f.only
end

-- Whether its blows are meant for something. One told to fight a single
-- thing fights that and nothing else. Otherwise two of one team never fight,
-- and `rivals` are another team, or, where a team isn't said, anyone a
-- player controls to those nobody does and the other way round.
local function rival(f, t)
	local o = f.o
	if t == o then
		return false
	elseif sole(f) ~= "" then
		return game.kind(t) == f.only
	end
	local hits = f.rules.hits
	local mine, its = get(o, PART.team) or 0, get(t, PART.team) or 0
	if mine ~= 0 and mine == its then
		return false
	elseif hits == "everyone" then
		return true
	elseif hits == "players" then
		return game.player(t) ~= nil
	elseif hits == "others" then
		return game.player(t) == nil
	elseif mine ~= 0 and its ~= 0 then
		return true
	end
	return (game.player(o) == nil) ~= (game.player(t) == nil)
end

-- Everything standing it may fight within `far`, other fighters first and
-- then anything else with health. What it was told to fight is looked up by
-- name, so a crowd in between never hides it.
local FOUGHT = { "melee", "health" }
local function foes(f, far)
	stand(f)
	local found, seen = {}, {}
	if sole(f) ~= "" then
		local known, all = pcall(game.find_all, f.only)
		for i, t in ipairs(if known then all else {}) do
			if i > 32 then
				break
			end
			if rival(f, t) and standing(t) then
				found[#found + 1] = t
			end
		end
		return found
	end
	for _, part in ipairs(FOUGHT) do
		for i, t in ipairs(near(f.me.world, f.x, f.y, f.z, far, part)) do
			if i > 32 then
				break
			end
			if not seen[t] then
				seen[t] = true
				if rival(f, t) and standing(t) then
					found[#found + 1] = t
				end
			end
		end
	end
	return found
end

-- The one a blow is most likely meant for: near, and the way its player
-- holds, or else the way it faces. Something behind it is only picked from
-- close by, and never while its player holds another way; `all` takes it
-- wherever it is.
local function choose(f, way, far, all)
	local scale = f.scale
	local best, least = nil, math.huge
	for _, t in ipairs(foes(f, far)) do
		local off, a, up = way_to(f, t)
		local turn = abs(wrap(a - (way or f.face))) / PI
		local meant = all or turn < 0.6 or (way == nil and off < 3 * scale)
		if meant and off <= far and abs(up) <= 2.5 * PERSON * scale then
			local score = off + turn * scale * (if way then 4 else 2.2)
			if not is_fighter(t) then
				score += 1.2 * scale
			end
			if score < least then
				best, least = t, score
			end
		end
	end
	return best
end

local function there(f, t)
	return t ~= 0 and game.exists(t) and standing(t)
end

-- What its target is doing, for the follow-ups that wait for it.
local function sees(f, t)
	local world = f.me.world
	local _, a = way_to(f, t)
	local seen = {}
	local look = facing(world, t)
	if is_fighter(t) then
		local doing = does(t)
		seen.stunned = doing == "hurt" or doing == "broken"
		seen.down = doing == "down"
		if look == nil then
			look = game.get(t, FIGHT.aim)
		end
	else
		local state = game.walker_state(t)
		seen.down = state == "Physics" or state == "Dead"
		seen.stunned = world == DEEP and game.reacting(t) == "stagger"
	end
	seen.behind = look ~= nil and abs(wrap(a - look)) < PI * 0.36
	local share = Layer.health_share(t)
	seen.low = share >= 0 and share <= 0.25
	return seen
end

-- WHAT IT IS ASKED TO DO -----------------------------------------------

local function pressed(o, action)
	if action == nil or action == "" then
		return false
	end
	local ok, is = pcall(game.pressed, o, action)
	return ok and is
end

local function amount(o, action)
	if action == nil or action == "" then
		return 0
	end
	local ok, is = pcall(game.action_value, o, action)
	return if ok then is else 0
end

-- What its player, or an AI that presses its buttons, asks for this tick.
-- Nil when that is nothing.
local function buttons(o, rules)
	local input = nil
	for _, name in ipairs(Core.ATTACKS) do
		local action = rules[name]
		if amount(o, action) > 0.5 then
			input = input or { hold = {} }
			input.hold[name] = true
			input[name] = pressed(o, action)
		end
	end
	if pressed(o, rules.dodge) then
		input = input or { hold = {} }
		input.dodge = true
	end
	if amount(o, rules.block) > 0.5 then
		input = input or { hold = {} }
		input.blocking = true
	end
	if pressed(o, rules.lock) then
		input = input or { hold = {} }
		input.lock = true
	end
	if pressed(o, rules.switch) then
		input = input or { hold = {} }
		input.switch = true
	end
	return input
end

local MOVERS = { "character.move", "platformer.move", "topdown.move" }
local function mover_of(f)
	if f.mover == nil then
		f.mover = false
		for _, kind in ipairs(MOVERS) do
			if game.setting(f.o, "right", kind) ~= nil then
				f.mover = kind
				break
			end
		end
	end
	return f.mover
end

-- The way its player holds, as an angle in the world, or nil. In a side-on
-- game up and down count as neither forward nor back.
local function held_way(f)
	local o, mover, world = f.o, mover_of(f), f.me.world
	local x, y = game.stick(o)
	if x * x + y * y < 0.09 then
		x, y = 0, 0
		if mover then
			local deep = mover == "character.move"
			x = amount(o, game.setting(o, "right", mover)) - amount(o, game.setting(o, "left", mover))
			y = amount(o, game.setting(o, if deep then "forward" else "up", mover))
				- amount(o, game.setting(o, if deep then "back" else "down", mover))
		end
	end
	if x * x + y * y < 0.09 then
		return nil, false
	end
	if world == DEEP then
		local plane = game.setting(o, "plane", "character.move")
		if plane == "x" or plane == "z" then
			if abs(x) < 0.3 then
				return nil, true
			end
			local right = if plane == "x" then -PI / 2 else 0
			return if x > 0 then right else wrap(right + PI), false
		end
		local yaw = math.rad((get(o, PART.yaw) or 0) / 100)
		return wrap(yaw + atan2(-x, y)), false
	elseif world == SIDE then
		if abs(x) < 0.3 then
			return nil, true
		end
		return if x < 0 then PI else 0, false
	end
	return atan2(y, x), false
end

-- Whether its look, not its feet, says where it aims: a first-person or a
-- strafing player's body follows the mouse, so nothing here turns it.
local function aims_by_look(f)
	if f.by_look == nil then
		f.by_look = f.me.world == DEEP
			and mover_of(f) == "character.move"
			and game.player(f.o) ~= nil
			and game.setting(f.o, "facing", "character.move") ~= "movement"
	end
	return f.by_look
end

-- How fast it goes across the ground, and how fast its mover walks it.
local function going(f)
	local o, world = f.o, f.me.world
	local vx, vy, vz = game.velocity_xyz(o)
	local mover = mover_of(f)
	if world == DEEP then
		local walk = if mover then game.setting(o, "walk_speed", mover) else nil
		return sqrt(vx * vx + vz * vz), walk or 4 * f.scale, mover and game.setting(o, "run_speed", mover)
	end
	local top = if mover then game.setting(o, if world == SIDE then "run_speed" else "speed", mover) else nil
	return if world == SIDE then abs(vx) else sqrt(vx * vx + vy * vy), top or 5 * f.scale, nil
end

local function in_air(f)
	if f.air == nil then
		local state = game.walker_state(f.o)
		f.air = state == "Jumping" or state == "Freefall"
	end
	return f.air
end

-- Fills in what the rules want to know as something is asked for: whom it
-- would aim at, which way is held against that, and how it is moving.
local function look_round(f, input)
	stand(f)
	local me, rules, scale = f.me, f.rules, f.scale
	local way, sideways = held_way(f)
	f.way = way
	local far = 4.2 * scale * max(1, rules.reach)
	if f.partner or (me.locked == 1 and there(f, me.target)) then
		f.choice = if there(f, me.target) then me.target else nil
	else
		f.choice = choose(f, way, far)
	end
	local ahead = f.face
	if aims_by_look(f) then
		-- It strikes where it looks, and helps only with what is there.
		if f.choice then
			local _, a = way_to(f, f.choice)
			if abs(wrap(a - ahead)) > 0.7 then
				f.choice = nil
			end
		end
	elseif f.choice then
		local _, a = way_to(f, f.choice)
		ahead = a
	end
	if way then
		local turn = abs(wrap(way - ahead))
		input.way = input.way or (if turn < 0.9 then "forward" elseif turn > 2.2 then "back" else "side")
	elseif sideways then
		input.way = input.way or "side"
	end
	local speed, walk, run = going(f)
	input.running = if run then speed > (walk + run) / 2 else speed > walk * 1.15
	input.air = in_air(f)
	if f.choice then
		input.target = sees(f, f.choice)
	end
	if input.dodge or me.want == 4 then
		if input.dodge_way == nil then
			local back = rules.dodges == "step" or (me.world == DEEP and f.choice ~= nil)
			input.dodge_way = way or wrap(f.face + (if back then PI else 0))
		end
	end
end

-- MOVING ---------------------------------------------------------------

-- Turns it towards an angle, no faster than a quick person could.
local function turn_to(f, a, most)
	local o, world = f.o, f.me.world
	if world ~= DEEP then
		local x, y = way_of(world, a)
		x = if x > 0.38 then 1 elseif x < -0.38 then -1 else 0
		y = if y > 0.38 then 1 elseif y < -0.38 then -1 else 0
		if get(o, PART.face_x) ~= x then
			put(o, PART.face_x, x)
		end
		if world == TOP and get(o, PART.face_y) ~= y then
			put(o, PART.face_y, y)
		end
		return
	end
	if aims_by_look(f) then
		return
	end
	stand(f)
	local off = wrap(a - f.face)
	if abs(off) < 0.004 then
		return
	end
	local step = (most or 20) / f.rate
	f.face = wrap(f.face + min(step, max(-step, off)))
	game.set_world_rotation(o, 0, sin(f.face / 2), 0, cos(f.face / 2))
	if game.player(o) == nil and get(o, PART.yaw) ~= nil then
		put(o, PART.yaw, floor(math.deg(f.face) * 100 + 0.5))
	end
end

-- The engine leaves a character that no player or script walks standing
-- where it is, so one that is thrown or steps is asked to walk to where it
-- already stands. That also lets go of wherever a brain was sending it.
local function awake(o, x, z)
	if game.player(o) == nil then
		pcall(game.walk_toward, o, x, z)
	end
end

-- Moves it along `me.angle` at so many metres a second for a person's
-- size, keeping how fast it rises or falls. A walking character's mover
-- pulls it towards what is held before it next steps, so that is taken off
-- first.
local function drive(f, speed, hang)
	local o, me, world = f.o, f.me, f.me.world
	local dx, dy, dz = way_of(world, me.angle)
	speed *= f.scale
	if world ~= DEEP then
		local vx, vy = game.velocity(o)
		local wx, wy = dx * speed, if world == TOP then dy * speed elseif hang then 0 else vy
		if abs(wx - vx) + abs(wy - vy) > 0.002 then
			pcall(game.set_velocity, o, wx, wy)
		end
		return
	end
	local vx, vy, vz = game.velocity_xyz(o)
	local wx, wz = dx * speed, dz * speed
	if mover_of(f) == "character.move" then
		stand(f)
		awake(o, f.x, f.z)
		if not in_air(f) then
			local way = held_way(f)
			local pull = game.setting(o, "acceleration", "character.move") / f.rate
			local px, pz = -wx, -wz
			if way then
				local _, walk = going(f)
				local ax, _, az = way_of(DEEP, way)
				px, pz = ax * walk - wx, az * walk - wz
			end
			local far = sqrt(px * px + pz * pz)
			if far > 0.001 then
				local share = min(pull, far) / far
				wx, wz = wx - px * share, wz - pz * share
			end
		end
		-- A jump pressed while it can't act doesn't lift it.
		if vy > 0 and pressed(o, game.setting(o, "jump", "character.move")) then
			vy = 0
		end
	end
	if hang then
		vy = 0
	end
	if abs(wx - vx) + abs(wz - vz) > 0.002 or hang then
		pcall(game.set_velocity_xyz, o, wx, vy, wz)
	end
end

-- Behind its guard it walks slowly.
local function slow(f)
	local o, world = f.o, f.me.world
	local speed, walk = going(f)
	local top = walk * f.rules.slows
	if speed <= top or speed < 0.01 then
		return
	end
	local share = top / speed
	if world == DEEP then
		if mover_of(f) == "character.move" then
			local pull = game.setting(o, "acceleration", "character.move") / f.rate
			share = max(0, top - pull) / speed
		end
		local vx, vy, vz = game.velocity_xyz(o)
		pcall(game.set_velocity_xyz, o, vx * share, vy, vz * share)
	else
		local vx, vy = game.velocity(o)
		pcall(game.set_velocity, o, vx * share, if world == TOP then vy * share else vy)
	end
end

-- Throws something back and up, at once. `up` is for a person's size under
-- the earth's pull, and is worked out again for this game's.
local function throw_back(world, o, way, push, up, scale)
	local dx, dy, dz = way_of(world, way)
	push *= scale
	local rise = 0
	if up > 0 and world ~= TOP then
		local _, down = game.gravity()
		rise = up * sqrt(scale * (if down < 0 then -down else 9.8) / 9.8)
	end
	if world == DEEP then
		local x, _, z = game.world_position_xyz(o)
		awake(o, x, z)
		local pull = game.setting(o, "acceleration", "character.move")
		if pull and not is_fighter(o) then
			push = sqrt(pull * 0.28 * push) -- its own feet stop it, so it goes as far
		end
		local _, vy = game.velocity_xyz(o)
		return (pcall(game.set_velocity_xyz, o, dx * push, max(vy, rise), dz * push))
	end
	local _, vy = game.velocity(o)
	return (pcall(game.set_velocity, o, dx * push, if world == TOP then dy * push else max(vy, rise)))
end

-- HOW IT FEELS ---------------------------------------------------------

local function look(o, key)
	return game.setting(o, key, LOOKS)
end

-- What the Weapon in a fighter's hands says of one of its sounds, or nil.
local function own_sound(f, key)
	local asset = f.rules.holding and f.rules.holding[key]
	return if asset ~= "" then asset or nil else nil
end

local function sound(o, what, asset, loud)
	if asset == nil or asset == "" then
		return
	end
	local name = "melee_" .. what
	-- No two are quite the same.
	local pitch = 0.94 + ((game.tick() * 7 + o * 3) % 12) * 0.01
	if pcall(game.set_sound, name, 10, o, nil, nil, asset) then
		pcall(game.set_sound, name, 5, o, loud)
		pcall(game.set_sound, name, 6, o, pitch)
		pcall(game.set_sound, name, 1, o)
	end
end

local function shake(o, strength, seconds)
	local player = game.player(o)
	local most = look(o, "shake")
	if player and most and most > 0 and strength > 0 then
		pcall(game.shake_camera, player, min(1, strength * most), seconds, 18)
	end
end

-- A blink of light on whatever was hit. A flat one's colour goes there and
-- back by itself; a 3D one's glow is put out by its own next ticks.
local function flash(world, t, glows)
	if world ~= DEEP then
		pcall(game.tween, t, "colour", 3, "Linear", "Out", 0, 0, true, 1, 0.32, 0.28)
	elseif glows then
		pcall(game.set_glow, t, 0.7, 1, 0.9, 0.8)
	end
end

-- Shows, sounds and shakes one blow. `safe` is how long the one hit was
-- still safe for, so a flash never starts over another.
local function feel(f, t, move, answer, x, y, z, safe)
	local o, how = f.o, answer.how
	local kind = EFFECT[if how == "hit" and (answer.points >= 18 or move.down or f.me.charge > 0.5) then "heavy" else how]
	if kind == nil then
		return
	end
	-- Whoever is hit shows it when it has looks of its own, so three rivals
	-- hit by one swing each do.
	local shows = if put(t, PART.fx_at, x, y) then t else o
	if shows == t or put(o, PART.fx_at, x, y) then
		put(shows, PART.fx_deep, z, kind)
		put(shows, PART.fx_when, f.now, floor((wrap(f.me.angle) + 4) * 1000))
	end
	local weight = min(1, 0.25 + move.damage / 40)
	if how == "hit" or how == "broken" then
		sound(t, "hit", own_sound(f, "hit_sound") or look(o, "hit_sound") or look(t, "hit_sound"), 0.5 + weight * 0.5)
		if look(t, "flash") or (look(t, "flash") == nil and look(o, "flash")) then
			if safe == 0 then
				flash(f.me.world, t, is_fighter(t))
			end
		end
	elseif how == "blocked" then
		sound(t, "block", look(t, "block_sound") or look(o, "block_sound"), 0.7)
	elseif how == "parried" then
		sound(t, "parry", look(t, "parry_sound") or look(o, "parry_sound"), 1)
	end
	shake(o, weight * (if how == "blocked" then 0.4 else 0.8), 0.14)
	shake(t, weight * (if how == "blocked" then 0.5 else 1), 0.2)
end

-- Tells the game what a blow did. Both hear it, and any rule. A fighter's own
-- blow also says what it was thrown with, where it met them, where it came
-- from and how far it could have reached.
local TOLD = { hit = "melee_hit", blocked = "melee_blocked", parried = "melee_parried", dodged = "melee_dodged", broken = "melee_broken" }
local function tell(how, by, t, points, name, down, blow)
	local event = TOLD[how]
	if event then
		local said = { by = by, who = t, points = points, move = name }
		if blow then
			said.weapon, said.at, said.from, said.reach = blow.weapon, blow.at, blow.from, blow.reach
		end
		pcall(game.emit_with, event, said, t)
	end
	if down then
		pcall(game.emit_with, "melee_down", { by = by, who = t }, t)
	end
end

-- A BLOW LANDING -------------------------------------------------------

local function strike_off(me, t)
	local list = table.clone(me.struck)
	if #list >= MOST_STRUCK then
		table.remove(list, table.find(list, min(table.unpack(list))))
	end
	list[#list + 1] = mark_of(t)
	me.struck = list
end

local function struck_off(me, t)
	local list, mark = me.struck, mark_of(t)
	return table.find(list, mark) ~= nil or (#list >= MOST_STRUCK and mark < min(table.unpack(list)))
end

-- Takes points off something's health, at once.
local function hurt(t, points, by)
	if points <= 0 then
		return 0
	end
	if (get(t, PART.safe) or 0) > 0 then
		put(t, PART.safe, 0) -- what is left of the last blow's own moment
	end
	local ok, lost = pcall(game.damage, t, points, by)
	if not ok then
		-- The tick has told all it can: the points go without a word.
		local left = get(t, PART.points)
		if left == nil then
			return 0
		end
		lost = min(left, points)
		put(t, PART.points, left - lost)
	end
	if game.exists(t) and (get(t, PART.safe) or 0) > TOUCHED then
		put(t, PART.safe, TOUCHED)
	end
	return lost
end

-- Gives something one blow: through its dodge, block and parry when it is
-- a fighter, and straight to its health when it isn't. `hit` is what
-- `Core.take` asks for. Answers what came of it, or nil when it is still
-- safe from something else.
local function meet(world, by, t, hit, now, rate)
	local safe = get(t, PART.safe) or 0
	local fights = is_fighter(t)
	local g = if fights then fighter(t, now, rate) else nil
	-- A dodge is safe from everything, and yet a blow that meets it counts.
	-- Any other safety, such as a power-up's, keeps the blow off.
	if safe > TOUCHED and not (g and Core.dodging(g.me, g.rules, now)) then
		return nil
	end
	local answer
	local scale = 1
	if g then
		local him = g.me
		if him.world == 0 then
			measure(g)
		end
		scale = g.scale
		local face = facing(world, t) or (if him.doing == "guard" then him.angle else hit.way + PI)
		hit.from = abs(wrap(hit.way + PI - face))
		answer = Core.take(him, moves_of(g), g.rules, hit, now)
		save(g)
	else
		local knock = hit.knock or 1
		answer = { how = "hit", points = hit.points, push = hit.move.push * knock, lift = hit.move.lift * knock, heavy = true }
	end
	answer.safe = safe
	if answer.how == "missed" or answer.how == "dodged" or answer.how == "parried" then
		return answer
	end
	if answer.push > 0 or answer.lift > 0 then
		-- A frozen fighter goes when it is let go; only its rise starts now.
		local held = g ~= nil and answer.heavy and g.me.freeze > now
		throw_back(world, t, hit.way, if held then 0 else answer.push, answer.lift, scale)
	end
	if not g and world == DEEP then
		local stun = hit.move.stun
		pcall(game.react, t, if stun >= 0.45 then "stagger" else "flinch", by, min(100, max(25, stun * 150)))
	end
	local points = floor(answer.points + 0.5)
	if answer.how ~= "blocked" and hit.points > 0 then
		points = max(1, points)
	end
	answer.lost = hurt(t, points, by)
	return answer
end

-- Where a blow from this fighter's middle would first touch something: how
-- far its middle is along the ground, half its width that way, and the
-- place it touches. Nil when nothing of it is level with the blow.
local function touch_place(f, t)
	stand(f)
	local world = f.me.world
	local x, y, z = place(world, t)
	if world ~= DEEP then
		local wide, high = game.size(t)
		local dx, dy = x - f.mx, y - f.my
		if world == SIDE then
			local half = wide / 2
			local level = min(y + high / 2, max(y - high / 2, f.my))
			return abs(dx), half, x - (if dx < 0 then -half else half), level, 0, max(0, abs(dy) - (f.scale * PERSON + high) * 0.45)
		end
		local far = sqrt(dx * dx + dy * dy)
		local half = (wide + high) / 4
		local share = if far > 0 then max(0, far - half) / far else 0
		return far, half, f.mx + dx * share, f.my + dy * share, 0, 0
	end
	local dx, dz = x - f.mx, z - f.mz
	local far = sqrt(dx * dx + dz * dz)
	if far < 0.05 then
		return far, 0.3 * f.scale, f.mx, f.my, f.mz, 0
	end
	-- A line asks a quarter of the work a ball does, and nearly always meets it.
	local hit, hx, hy, hz = game.cast_ray(f.mx, f.my, f.mz, dx, 0, dz, { t }, true)
	if hit == nil then
		-- Shorter than its middle, or higher up: the lowest part of it.
		local ok, under = pcall(game.underside, t)
		under = if ok and under then under else 0
		local up = 0.15 * f.scale
		local low = y - under + (if under > 0.02 then min(up, under) else up)
		hit, hx, hy, hz = game.cast_ray(f.mx, f.my, f.mz, dx, low - f.my, dz, { t }, true)
		if hit == nil then
			hit, hx, hy, hz = game.cast_shape(12, nil, f.mx, f.my, f.mz, nil, nil, nil, nil, 0.08 * f.scale, nil, nil, dx, low - f.my, dz, { t })
		end
	end
	if hit == nil then
		return nil
	end
	local reached = sqrt((hx - f.mx) ^ 2 + (hz - f.mz) ^ 2)
	return far, max(0.05, far - reached), hx, hy, hz, 0
end

-- How high up a person each path of blow lands, in metres.
local LANDS = { straight = 1.32, swing = 1.4, back = 1.16, rise = 1.25, over = 1.55, low = 0.25, spin = 1.08, flurry = 1.25 }

-- Where a blow that touched something at `x`, `y`, `z` shows on it: level
-- with the hand or the blade that landed it, where there is any of it to hit.
local function shown_at(f, t, move, x, y, z)
	local world, high = f.me.world, LANDS[move.path]
	if high == nil or world == TOP then
		return x, y, z
	elseif world == SIDE then
		local _, ty = place(world, t)
		local _, tall = game.size(t)
		return x, min(ty + tall * 0.4, max(ty - tall * 0.4, f.my + (high - PERSON / 2) * f.scale)), z
	end
	local tx, _, tz = place(world, t)
	local up = f.my + (high - PERSON * 0.6) * f.scale
	local hit, hx, hy, hz = game.cast_ray(f.mx, up, f.mz, tx - f.mx, 0, tz - f.mz, { t }, true)
	if hit == nil then
		return x, y, z
	end
	return hx, hy, hz
end

-- Whether a wall stands between its middle and a place.
local function walled(f, t, x, y, z)
	if f.me.world ~= DEEP then
		return false
	end
	local dx, dy, dz = x - f.mx, y - f.my, z - f.mz
	if dx * dx + dy * dy + dz * dz < 0.0025 then
		return false
	end
	local wall = game.cast_ray(f.mx, f.my, f.mz, dx * 0.96, dy * 0.96, dz * 0.96, { f.o, t })
	return wall ~= nil and game.anchored(wall) and not is_fighter(wall) and get(wall, PART.points) == nil and game.holder(wall) == nil
end

-- A crate, a ball or a barrel in the way: pushed, and told it was hit, so
-- its own script can break it.
local function shove(f, t, move, way, x, y, z)
	local world, scale = f.me.world, f.scale
	local push = (move.push + 1.5) * f.rules.knock * scale
	local dx, dy, dz = way_of(world, way)
	if world == DEEP then
		-- Up to a person's weight it flies as a person would, and a heavier
		-- one less and less.
		local mass = game.mass(t)
		local impulse = mass * push * min(1, sqrt(80 * scale ^ 3 / mass))
		pcall(game.push_at, t, dx * impulse, impulse * 0.25, dz * impulse, x, y, z)
	else
		local wide, high = game.size(t)
		local tall = PERSON * scale
		push *= min(1, tall * tall / max(0.01, wide * high))
		local _, vy = game.velocity(t)
		pcall(game.set_velocity, t, dx * push, if world == TOP then dy * push else max(vy, push * 0.3))
	end
	pcall(game.damage, t, max(1, move.damage * f.rules.power), f.o)
end

-- Everything the blow it is making meets this tick.
local function blows(f, move)
	stand(f)
	local o, me, rules, world, now = f.o, f.me, f.rules, f.me.world, f.now
	local scale = f.scale * rules.reach
	local reach = move.reach * scale
	local found
	if world == DEEP then
		found = game.overlap(2, nil, f.mx, f.my, f.mz, nil, nil, nil, nil, reach)
	else
		found = near(world, f.mx, f.my, 0, reach + 3 * PERSON * f.scale)
	end
	-- A blow brought down from the air meets what is under it too.
	local round = move.arc >= 360 or (move.path == "over" and in_air(f))
	local dx, dy, dz = way_of(world, me.angle)
	-- Whatever stands further round than this isn't met, however wide it is.
	local behind = if round then 7 else max(120, move.arc / 2 + 90) * PI / 180
	local met, most = 0, Core.meets(f.rate)
	if #found > MOST_STRUCK then
		table.sort(found, function(a, b)
			return mark_of(a) < mark_of(b)
		end)
	end
	for _, t in ipairs(found) do
		if t ~= o and not struck_off(me, t) then
			local living = is_fighter(t) or get(t, PART.points) ~= nil
			local meant
			if living then
				meant = rival(f, t) and standing(t)
			else
				meant = not game.anchored(t) and game.mass(t) > 0 and game.holder(t) == nil
			end
			if meant then
				local tx, ty, tz = place(world, t)
				local rx, ry, rz = tx - f.mx, ty - f.my, tz - f.mz
				local ahead, aside
				if world == DEEP then
					ahead, aside = rx * dx + rz * dz, rx * dz - rz * dx
				elseif world == SIDE then
					ahead, aside = rx * dx, 0
				else
					ahead, aside = rx * dx + ry * dy, ry * dx - rx * dy
				end
				local far, wide, x, y, z, over = nil, nil, nil, nil, nil, nil
				if abs(atan2(aside, ahead)) <= behind then
					far, wide, x, y, z, over = touch_place(f, t)
				end
				if far then
					if world == SIDE then
						aside = over
					end
					local meets
					if round then
						meets = sqrt(ahead * ahead + aside * aside) - wide <= reach
					else
						meets = Core.touches(move, scale, ahead, aside, wide)
					end
					if meets and not walled(f, t, x, y, z) then
						local way = if far > 0.05 then angle_of(world, rx, ry, rz) else me.angle
						if living then
							local answer = meet(world, o, t, {
								move = move,
								charge = me.charge,
								points = Core.points(move, rules, me.charge),
								way = way,
								knock = rules.knock,
							}, now, f.rate)
							if answer and answer.how ~= "missed" then
								strike_off(me, t)
								local down = answer.how == "hit" and answer.heavy and move.down
								local sx, sy, sz = shown_at(f, t, move, x, y, z)
								feel(f, t, move, answer, sx, sy, sz, answer.safe)
								tell(answer.how, o, t, answer.lost or 0, me.move, down, {
									weapon = Layer.weapon_of(f) or "",
									at = Vector3.new(sx, sy, sz or 0),
									from = Vector3.new(f.mx, f.my, f.mz or 0),
									reach = floor(reach * 100 + 0.5) / 100,
								})
								Core.landed(me, moves_of(f), rules, answer.how, now)
								met += 1
								if me.doing ~= "strike" then
									return
								end
							end
						else
							strike_off(me, t)
							shove(f, t, move, way, x, y, z)
							feel(f, t, move, { how = "hit", points = 0 }, x, y, z, 1)
							met += 1
						end
						if met >= most then
							return
						end
					end
				end
			end
		end
	end
end

-- A TICK ---------------------------------------------------------------

-- Out of health: it lies where it fell until it has some again.
local function lie(f)
	local me, now = f.me, f.now
	if me.doing ~= "down" or me.ends - now < GONE / 2 then
		local speed, angle = me.speed, me.angle
		me.want, me.button, me.charge, me.combo, me.open, me.chain, me.at = 0, 0, 0, 0, 0, 0, 0
		me.move, me.struck, me.target, me.locked = "", {}, 0, 0
		me.doing, me.began, me.ends = "down", now, now + GONE
		me.speed, me.angle = speed, angle
	end
	if now - me.began <= 0.3 * f.rate and game.walker_state(f.o) ~= "Physics" then
		drive(f, Core.speed(me, moves_of(f), f.rules, now) or 0)
	elseif me.speed ~= 0 then
		me.speed = 0
	end
end

local function rise(f)
	local me = f.me
	for key, value in pairs(Core.fresh(f.rules)) do
		me[key] = value
	end
	me.angle, me.at, me.since = f.was.angle, 0, 0
end

-- Holds on to one target, with the fighter's own lock-on button or with
-- the camera's, which leads where the game has it.
local function hold_target(f, press)
	local me, rules = f.me, f.rules
	local camera = get(f.o, PART.locked)
	if camera ~= nil and camera > 0 then
		local t = camera - 1
		if there(f, t) then
			me.target, me.locked = t, 1
			return
		end
	elseif camera ~= nil and me.locked == 1 and (rules.lock == nil or rules.lock == "") then
		me.target, me.locked = 0, 0
		return
	end
	if press then
		if me.locked == 1 then
			me.target, me.locked = 0, 0
		else
			local t = choose(f, held_way(f), rules.lock_range)
			if t then
				me.target, me.locked = t, 1
			end
		end
	elseif me.locked == 1 then
		local lost = not there(f, me.target)
		if not lost then
			lost = way_to(f, me.target) > rules.lock_range * 1.25
		end
		if lost then
			-- It goes on to whoever is nearest, if anyone is.
			local t = choose(f, nil, rules.lock_range * 0.6)
			me.target, me.locked = t or 0, if t then 1 else 0
		end
	end
end

-- Whether a blow is about to land on it.
local function threatened(f, t, far)
	if not is_fighter(t) then
		return false
	end
	local doing = does(t)
	local _, ends = game.get(t, FIGHT.when)
	if doing == "wind_up" then
		return ends - f.now <= f.rules.parry * f.rate * 0.6 and far < 3.2
	end
	return doing == "strike" and far < 3.2
end

-- How far and which way a fighter whose routine goes home has to go, and the
-- place itself, across and ahead or up. It began where it stood the first
-- time it was asked.
local function way_home(f, steps)
	local goes = false
	for _, step in ipairs(steps) do
		goes = goes or step.what == "home"
	end
	if not goes then
		return nil
	end
	local me, world = f.me, f.me.world
	local x, y, z = place(world, f.o)
	local b = if world == DEEP then z else y
	if me.home == 0 then
		me.home = pack_home(x, b)
	end
	local hx, hb = unpack_home(me.home)
	if hx == nil then
		return nil
	end
	local dx, db = hx - x, if world == SIDE then 0 else hb - b
	local a = if world == DEEP then angle_of(world, dx, 0, db) else angle_of(world, dx, db, 0)
	return sqrt(dx * dx + db * db), a, hx, hb
end

-- Has it walk at its own pace: to a place its mover knows the way to, or
-- the way an angle points.
local function walk(f, a, x, z)
	local o, world = f.o, f.me.world
	if world == DEEP and mover_of(f) == "character.move" then
		pcall(game.walk_toward, o, x, z)
		return
	end
	local dx, dy, dz = way_of(world, a)
	local pace = 2.4 * f.scale
	if world == DEEP then
		local _, vy = game.velocity_xyz(o)
		pcall(game.set_velocity_xyz, o, dx * pace, vy, dz * pace)
	else
		local _, vy = game.velocity(o)
		pcall(game.set_velocity, o, dx * pace, if world == TOP then dy * pace else vy)
	end
end

-- What a fighter that plays a routine presses, and where it walks.
local TURNS = { forward = 0, left = PI / 2, right = -PI / 2, back = PI }
local function play(f, steps, input)
	local me, rules, world = f.me, f.rules, f.me.world
	if not there(f, me.target) then
		me.target = choose(f, nil, rules.lock_range, true) or 0
	end
	local doing = steps[me.at]
	local seen = { held = Core.held(me, moves_of(f)) }
	local far, a = 0, 0
	if me.target ~= 0 then
		far, a = way_to(f, me.target)
		seen.far = far / f.scale
		seen.threat = threatened(f, me.target, seen.far)
	end
	local homeward, home_a, home_x, home_z = way_home(f, steps)
	-- Its target may stand between it and there.
	if homeward and not (me.target ~= 0 and seen.far < 1.8 and abs(wrap(home_a - a)) < PI / 3) then
		seen.home = homeward / f.scale
	end
	local ask
	ask, me.at, me.since = Core.play(steps, me.at, me.since, me, rules, seen, f.now)
	for key, value in pairs(ask) do
		if key ~= "hold" then
			input[key] = value
		end
	end
	for key in pairs(ask.hold) do
		input.hold[key] = true
	end
	f.partner = true
	if doing and (doing.what == "come" and not input.come or doing.what == "home" and not input.home) then
		-- It is there: it stops where it stands.
		drive(f, 0)
	end
	local free = me.doing == "ready" and f.now >= me.freeze
	if free and input.home then
		walk(f, home_a, home_x, home_z)
	end
	if me.target == 0 then
		return
	end
	if input.dodge then
		input.dodge_way = wrap(a + (TURNS[input.way or "back"] or PI))
		if world == SIDE then
			input.dodge_way = if cos(input.dodge_way) < 0 then PI else 0
		end
	end
	if free then
		-- It backs away from its target, never turning its back.
		turn_to(f, a, 7)
		if input.come then
			local x, _, z = place(world, me.target)
			walk(f, a, x, z)
		end
	end
end

-- How long it keeps its target after a fight, in seconds.
local MINDED = 3

-- Whether a dodge has it face whoever it fights now: a step all the way, a
-- dash while nobody steers it or it is locked on, and a roll as it comes up
-- out of it. A mover would leave it looking the way it went.
local function eyes_on(f)
	local me, how = f.me, f.rules.dodges
	local steered = held_way(f) ~= nil
	if me.doing ~= "dodge" then
		return not steered and me.doing == "ready" and (me.open == Core.DODGED or me.open == Core.PERFECT)
	elseif how == "step" then
		return true
	elseif how == "roll" then
		return not steered and f.now - me.began > (me.ends - me.began) * 0.72
	end
	return not steered or me.locked == 1
end

-- Aims what it does: at its target while it winds up, so a late sidestep
-- still gets it past.
local function aim(f)
	local me, rules, world = f.me, f.rules, f.me.world
	local doing, now = me.doing, f.now
	if world == DEEP and (doing == "hurt" or doing == "broken" or doing == "down") then
		-- It is thrown without turning to look where it goes: it keeps its
		-- face, or its back, to what struck it.
		stand(f)
		local back = wrap(me.angle + PI)
		turn_to(f, if abs(wrap(back - f.face)) < PI / 2 then back else me.angle, 24)
		return
	end
	if now < me.freeze then
		return
	end
	local target = if there(f, me.target) then me.target else nil
	if target and eyes_on(f) then
		local _, a = way_to(f, target)
		turn_to(f, a, 24)
	elseif doing == "wind_up" then
		local move = moves_of(f).moves[me.move]
		if aims_by_look(f) then
			if move and not move.still then
				stand(f)
				me.angle = f.face
			end
			return
		end
		local share = (now - me.began) / max(1, me.ends - me.began)
		if target and move and not move.still and share < 0.75 and world ~= SIDE then
			local _, a = way_to(f, target)
			local step = 8 / f.rate
			me.angle = wrap(me.angle + min(step, max(-step, wrap(a - me.angle))))
		end
		turn_to(f, me.angle, 24)
	elseif doing == "strike" or doing == "recover" then
		if not aims_by_look(f) then
			turn_to(f, me.angle, 24)
		end
	elseif doing == "dodge" then
		if rules.dodges == "roll" then
			turn_to(f, me.angle, 24)
		end
	elseif doing == "guard" or (doing == "ready" and me.locked == 1) then
		if target then
			local _, a = way_to(f, target)
			local speed, walk, run = going(f)
			if doing == "guard" or not run or speed <= (walk + run) / 2 then
				turn_to(f, a, 14)
				if doing == "guard" then
					me.angle = a
				end
			end
		elseif doing == "guard" then
			stand(f)
			me.angle = f.face
		end
	end
end

-- Moves it as what it is doing asks.
local function step(f)
	local me, rules, now = f.me, f.rules, f.now
	local doing = me.doing
	local set = moves_of(f)
	local gap = nil
	if (doing == "wind_up" or doing == "strike") and now >= me.freeze and there(f, me.target) then
		local move = set.moves[me.move]
		if move and move.step >= 0 then
			local far, wide = touch_place(f, me.target)
			if far then
				gap = (far - wide - move.reach * f.scale * rules.reach * 0.8) / f.scale
			end
		end
	end
	local speed = Core.speed(me, set, rules, now, gap)
	if speed == nil then
		if doing == "guard" then
			slow(f)
		end
		return
	end
	local acting = doing == "wind_up" or doing == "strike" or doing == "recover"
	if now < me.freeze then
		-- Both hang for a moment as a blow lands.
		drive(f, 0, acting and in_air(f))
	elseif acting and speed == 0 and in_air(f) then
		if f.dive then
			local fall = -11 * f.scale
			if me.world == DEEP then
				local vx, _, vz = game.velocity_xyz(f.o)
				pcall(game.set_velocity_xyz, f.o, vx, fall, vz)
			elseif me.world == SIDE then
				local vx = game.velocity(f.o)
				pcall(game.set_velocity, f.o, vx, fall)
			end
		end
	else
		drive(f, speed)
	end
end

-- A crowd that starts together takes turns to be measured, over this many
-- ticks, so no one tick has it all to do.
local SPREAD = 4

-- One tick of one fighter.
function Layer.tick(o, dt)
	local now = game.tick()
	local rate = floor(1 / dt + 0.5)
	local rules = rules_of(o, rate)
	local _, bits = game.get(o, FIGHT.drive)
	local input = buttons(o, rules)
	local points = get(o, PART.points)
	if input == nil and bit32.btest(bits, REST) and (points == nil or points > 0) and (get(o, PART.locked) or 0) == 0 then
		return
	elseif
		input == nil
		and bit32.extract(bits, 16, 2) == 0
		and (now + o) % SPREAD ~= 0
		and game.get(o, FIGHT.doing) == 0
		and game.get(o, FIGHT.wants) == 0
		and (points == nil or points > 0)
	then
		return -- it is measured on its own turn
	end

	local f = { o = o, now = now, rate = rate, rules = rules }
	load(f)
	local me = f.me
	if me.world == 0 or me.stamina < 0 then
		measure(f)
		me.stamina, me.balance = rules.stamina, rules.balance
	end
	if me.world == DEEP and me.taken > 0 and now == me.hurt_at + 5 then
		pcall(game.set_glow, o, nil)
	end
	local plays = if (rules.plays or "") ~= "" then routine_of(rules.plays) else nil
	if points ~= nil and points <= 0 then
		lie(f)
		if plays and plays.rise and now - me.began >= plays.rise * rate then
			put(o, PART.points, game.setting(o, "most", "health"))
		end
		save(f)
		return
	elseif me.doing == "down" and me.ends - now > GONE / 2 then
		rise(f)
	end

	input = input or { hold = {} }
	if game.seat_of(o) ~= nil then
		-- At a wheel, a tiller or an oar its buttons are the seat's.
		input, plays = { hold = {} }, nil
		me.want, me.at, me.since, me.target, me.locked = 0, 0, 0, 0, 0
	end
	if me.at == -1 then
		-- It was told to block until then.
		if now < me.since then
			input.blocking = true
		else
			me.at, me.since = 0, 0
		end
	elseif plays then
		play(f, plays, input)
	end
	if not f.partner then
		hold_target(f, input.lock)
	end
	if input.switch and (me.doing == "ready" or me.doing == "guard" or me.doing == "recover") then
		take_next(f)
	end
	if input.light or input.heavy or input.special or input.dodge or me.want ~= 0 then
		look_round(f, input)
	end

	local was = me.doing
	for _, news in ipairs(Core.step(me, input, moves_of(f), rules, now)) do
		if news.what == "swing" then
			stand(f)
			if aims_by_look(f) then
				me.angle = f.face
			elseif f.choice then
				local _, a = way_to(f, f.choice)
				me.angle = a
			else
				me.angle = f.way or f.face
			end
			if me.locked == 0 and not f.partner then
				me.target = f.choice or 0
			end
		elseif news.what == "strike" then
			local move = moves_of(f).moves[news.move]
			f.dive = move.path == "over" and in_air(f)
			local own = move.sound
			sound(o, "swing", if own and own ~= "" then own else own_sound(f, "swing_sound") or look(o, "swing_sound"), min(1, 0.35 + move.damage / 50))
		elseif news.what == "dodge" then
			if f.choice and me.locked == 0 and not f.partner then
				me.target = f.choice
			end
			-- Nothing else in the game can hurt it either.
			local long = Core.ticks(rules, rules.dodge_safe)
			if (get(o, PART.safe) or 0) < long then
				put(o, PART.safe, long)
			end
		elseif news.what == "guard" then
			if me.locked == 0 and not f.partner then
				me.target = choose(f, held_way(f), 5 * f.scale) or 0
			end
		end
	end
	if me.doing == "ready" and was ~= "ready" and not mover_of(f) and not in_air(f) then
		drive(f, 0) -- with no mover of its own, nothing else stops it
	end

	if me.world == TOP and #me.struck > 0 then
		settle(f, me.struck, 1 - 9 / rate)
	end

	aim(f)
	step(f)
	local move = Core.striking(me, moves_of(f), now)
	if me.doing == "strike" and now < me.freeze and #me.struck >= Core.meets(rate) then
		-- It hangs on whom it met first, and may have more of a crowd to meet.
		move = moves_of(f).moves[me.move]
	end
	if move then
		blows(f, move)
	end

	if me.doing == "ready" and me.move == "" and me.locked == 0 and me.target ~= 0 and not f.partner then
		-- It stays minded of whom it fought for a moment, so their health
		-- doesn't blink off a screen between two blows.
		if now - me.began > MINDED * rate or not there(f, me.target) then
			me.target = 0
		end
	end
	save(f)
end

-- ORDERS AND OTHER THINGS' BLOWS ---------------------------------------

local ORDERS = { light = 1, heavy = 2, special = 3, dodge = 4 }

-- Has a fighter do something, as its buttons would: "light", "heavy",
-- "special", "dodge", "guard" for so many seconds, "parry" (a guard for
-- just as long as one parries) or "stop".
function Layer.order(o, what, seconds)
	if not game.exists(o) or not is_fighter(o) then
		return false
	end
	local now, rate = game.tick(), game.tick_rate()
	local f = fighter(o, now, rate)
	local code = ORDERS[what]
	if code then
		f.me.want, f.me.want_at = code, now
	elseif what == "guard" then
		f.me.at, f.me.since = -1, now + Core.ticks(f.rules, given(seconds, 1, LONGEST))
	elseif what == "parry" then
		f.me.at, f.me.since = -1, now + Core.ticks(f.rules, f.rules.parry)
	elseif what == "stop" then
		f.me.at, f.me.since, f.me.want = 0, 0, 0
	else
		return false
	end
	save(f)
	return true
end

-- A blow from anything at all, such as a trap, a boss's own attack or a
-- falling log: `points` of damage from `by`, thrown the way `shape` names.
-- It can be blocked, parried and dodged like any other. Answers "hit",
-- "blocked", "parried", "dodged", "broken" or "missed".
function Layer.hurt(t, by, points, shape)
	if not game.exists(t) then
		return "missed"
	end
	points = given(points, 0, 1000000)
	local now, rate = game.tick(), game.tick_rate()
	local move = Core.fill("blow", if Core.SHAPES[shape] then shape else "cross", { damage = points })
	local deep = pcall(game.underside, t)
	local world = if deep then DEEP else TOP
	local turned = 0
	if is_fighter(t) then
		local g = fighter(t, now, rate)
		if g.me.world == 0 then
			measure(g)
			save(g)
		end
		world, turned = g.me.world, g.me.angle
	end
	local way = 0
	if by ~= nil and by ~= t and game.exists(by) then
		local x, y, z = place(world, t)
		local bx, by_, bz = place(world, by)
		way = angle_of(world, x - bx, y - by_, z - bz)
	else
		-- From nobody, it comes from in front.
		by = nil
		way = wrap((facing(world, t) or turned) + PI)
	end
	local answer = meet(world, by, t, { move = move, charge = 0, points = points, way = way, knock = 1 }, now, rate)
	if answer == nil then
		return "missed"
	end
	tell(answer.how, by, t, answer.lost or 0, "", answer.how == "hit" and answer.heavy and move.down)
	if answer.how == "parried" and by ~= nil and is_fighter(by) then
		Layer.stagger(by, 0.9)
	end
	return answer.how
end

-- Leaves a fighter open for so many seconds, as a parry does.
function Layer.stagger(o, seconds)
	if not game.exists(o) or not is_fighter(o) then
		return false
	end
	local now, rate = game.tick(), game.tick_rate()
	local f = fighter(o, now, rate)
	local me = f.me
	me.doing, me.began, me.ends = "broken", now, now + Core.ticks(f.rules, given(seconds, 1, LONGEST))
	me.move, me.struck, me.want, me.chain, me.charge, me.speed = "", {}, 0, 0, 0, 0
	save(f)
	return true
end

-- A shot, a trap or another behaviour's hit that met a raised guard: the
-- guard gives back its share, and all of it in the moment that parries.
local function guarded(o, by, lost)
	if by == nil or lost <= 0 or does(o) ~= "guard" then
		return
	end
	local now, rate = game.tick(), game.tick_rate()
	local f = fighter(o, now, rate)
	local me, rules = f.me, f.rules
	if now - max(me.guard_at, me.hurt_at) <= 1 then
		return -- one of this plugin's own blows, which its guard has met
	end
	local left = get(o, PART.points)
	if left == nil or left <= 0 or not game.exists(by) then
		return
	end
	local _, a = way_to(f, by)
	if abs(wrap(a - f.face)) > Core.GUARD_ARC / 2 then
		return
	end
	local parries = now < me.ends
	local back = floor(lost * (if parries then 1 else rules.guards) + 0.5)
	put(o, PART.points, left + back)
	if parries then
		me.open, me.open_until = Core.PARRIED, now + Core.ticks(rules, 1)
		pcall(game.react, by, "stagger", o, 70)
	elseif rules.stamina > 0 then
		me.stamina = max(0, me.stamina - 12)
		me.spent_at = now
	end
	local answer = { how = if parries then "parried" else "blocked", points = lost }
	sound(o, if parries then "parry" else "block", look(o, if parries then "parry_sound" else "block_sound"), 0.8)
	save(f)
	tell(answer.how, by, o, lost - back, "", false)
end

-- What a fighter hears: orders, and being hurt by something else.
function Layer.hear(o, name, source, note)
	if name == "damaged" then
		guarded(o, source, tonumber(note) or 0)
		return
	elseif name == "melee_try_weapon" then
		-- The Studio's Weapons button, while the person plays: only whoever
		-- they play takes it up, and the saved game never hears of it.
		local data = game.event_data() or {}
		if data.player and game.player(o) == data.player then
			Layer.take_weapon(o, data.weapon)
		end
		return
	end
	local what = string.match(name, "^fight_(%a+)$") or string.match(name, "^bt_(%a+)$")
	if what then
		Layer.order(o, what, note)
	end
end

return Layer
