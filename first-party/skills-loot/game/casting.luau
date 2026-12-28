-- Abilities as they are used: aiming one, winding it up, letting it go, and
-- what it does to whoever it reaches.
--
-- One ability is one entry of the book. Its `kind` picks one of the ways
-- below, and `own` leaves the doing to the game's script, which hears
-- `ability_used` with everything it needs.
local Rules = require(game.ReplicatedStorage["cashel-skills_loot-rules"])
local Book = require(game.ReplicatedStorage["cashel-skills_loot-book"])
local Common = require(game.ReplicatedStorage["cashel-skills_loot-common"])
local Looks = require(game.ReplicatedStorage["cashel-skills_loot-looks"])
local Heroes = require(game.ReplicatedStorage["cashel-skills_loot-heroes"])
local FLAT, tries, has, whole = Common.FLAT, Common.tries, Common.has, Common.whole
local HEALTH, TEAM = Common.HEALTH, Common.TEAM
local alive, side, reached, toward, turned = Common.alive, Common.side, Common.reached, Common.toward, Common.turned
local Level, Cast, Strike = Common.Level, Common.Cast, Common.Strike

local Casting = {}

local ABILITIES = "cashel.skills_loot.abilities"
-- What a copy with the `strike` behaviour is.
local SHOT, AREA = 1, 2
-- Whom a shot went through: the last six, newest first.
local WENT = { Strike.last_1, Strike.last_2, Strike.last_3 }
-- A shot leaves this far in front of whoever fires it.
local IN_FRONT = 0.7

-- Everything about an ability in a hero's hands: its numbers with their
-- skills and stats, and whose side it is on.
local function ready(hero, id)
	local sheet = Heroes.sheet(hero)
	local used = Rules.ability(Book, sheet, id)
	if used then
		used.sheet = sheet
		used.side = side(hero)
		used.friends = used.entry.targets == "friends"
	end
	return used
end

------------------------------------------------------------------ striking

-- The share of a damage type that reaches something: less for each stat
-- that resists it and for its own `resists`, more for a weakness.
function Casting.resists(target, kind)
	local share = 1
	if Heroes.is_hero(target) then
		for _, stat in ipairs(Book.stats) do
			if stat.drives == "resist" and stat.against == kind then
				share *= 1 - math.min(95, Heroes.stat(target, stat.id)) / 100
			end
		end
	end
	if tries(game.setting, target, "damage_type", "resists") == kind then
		share *= 1 - (tries(game.setting, target, "by", "resists") or 0) / 100
	end
	return math.max(0, share)
end

-- Gives something health back, up to its most. Answers how much it took.
local function mend(object, points)
	local now = game.get(object, HEALTH)
	local most = tries(game.setting, object, "most", "health") or 999
	local given = math.clamp(whole(points), 0, math.max(0, most - now))
	if given > 0 then
		game.set(object, HEALTH, now + given)
	end
	return given
end

-- Throws something away from a place, or towards it.
local function throw(target, from, x, y, z, push)
	local dx, dy, dz, far = toward(from[1], if FLAT then from[2] else y, from[3], x, y, z)
	if far < 0.01 then
		return
	end
	local vx, vy, vz = tries(game.velocity_xyz, target)
	if vx then
		local lift = if FLAT then 0 else math.abs(push) * 0.25
		tries(game.set_velocity_xyz, target, vx + dx * push, vy + dy * push + lift, vz + dz * push)
	end
end

-- Lands an ability on one object: its damage or healing, a critical hit,
-- its effect, its push and how it looks. Answers the points it took or gave.
function Casting.strike(by, target, used, from)
	local entry = used.entry
	local amount = used.amount
	local there = if Common.there(by) then by else nil
	local x, y, z = game.position_xyz(target)
	local critical = amount > 0 and game.random() * 100 < used.crit_chance
	if critical then
		amount *= 1 + used.crit_damage / 100
	end
	local done = 0
	if entry.heals then
		done = if has(target, "health") then mend(target, amount) else 0
	elseif amount > 0 then
		if entry.type ~= "" then
			amount *= Casting.resists(target, entry.type)
		end
		if amount > 0 then
			done = tries(game.damage, target, amount, there) or 0
		end
		local leech = Rules.driven(Book, used.sheet, "leech", 0)
		if done > 0 and leech > 0 and there and alive(there) then
			mend(there, math.max(1, done * leech / 100))
		end
	end
	Looks.number(target, done, (if critical then Looks.CRITICAL else 0) + (if entry.heals then Looks.HEALS else 0))
	if entry.effect ~= "" then
		tries(game.give_effect, target, entry.effect, there)
	end
	if used.push ~= 0 and from then
		throw(target, from, x, y, z, used.push)
	end
	Looks.flash(x, y, z, if critical then 1.7 else 1.1, entry.colour, nil, entry.burst)
	Looks.sound(entry.hit_sound)
	return done
end
local strike = Casting.strike

-- Strikes everyone an ability reaches within a circle. `but` is left alone.
local function strike_round(by, used, x, y, z, radius, but)
	for _, one in ipairs(reached(used.side, x, y, z, radius, used.friends)) do
		if one ~= but then
			strike(by, one, used, { x, y, z })
		end
	end
end

-- Lands an ability of the book on one object, wherever it is: for a game's
-- script that does an ability of its own (`own`). `share` is how much of
-- its amount lands, 1 when left out.
function Casting.land(by, target, id, share)
	local used = ready(by, id)
	if not used or not Common.reachable(target, used.friends) then
		return 0
	end
	used.amount *= share or 1
	return strike(by, target, used, { game.position_xyz(by) })
end

-------------------------------------------------------------------- aiming

-- Where a hero aims an ability: a place, and who stands there if it found
-- someone. `aims` on its abilities says how; `auto` follows the mouse where
-- there is one and finds the nearest foe where there is none.
function Casting.aim(hero, used)
	local how = tries(game.setting, hero, "aims", ABILITIES) or "auto"
	local x, y, z = game.position_xyz(hero)
	local player = game.player(hero)
	if player and (how == "auto" or how == "pointer") then
		local ok, on, px, py, pz, _, _, _, _, down = pcall(game.pick, player)
		if ok and px then
			if on and on ~= hero and Common.reachable(on, used.friends) and Common.same_side(used.side, side(on)) == used.friends then
				px, py, pz = game.position_xyz(on)
				return px, py, pz, on
			end
			-- Seen from high above, the ground under the pointer is where to
			-- fly over, not into.
			if not FLAT and used.entry.kind == "shot" and (down or 0) < -0.5 then
				py = y
			end
			if (px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2 > 0.04 then
				return px, py, pz, nil
			end
		end
	end
	local fx, fy, fz = Common.facing(hero)
	if how ~= "facing" then
		-- The nearest it could reach, those in front first.
		local best, best_far = nil, math.huge
		for _, one in ipairs(reached(used.side, x, y, z, used.reach + used.radius, used.friends)) do
			if one ~= hero then
				local dx, dy, dz, far = toward(x, y, z, game.position_xyz(one))
				if dx * fx + dy * fy + dz * fz < 0 then
					far = far * 2 + 2
				end
				if far < best_far then
					best, best_far = one, far
				end
			end
		end
		if best then
			local bx, by, bz = game.position_xyz(best)
			return bx, by, bz, best
		end
	end
	return x + fx * used.reach, y + fy * used.reach, z + fz * used.reach, nil
end

------------------------------------------------------------ what goes flying

-- Puts something with the `strike` behaviour in play for an ability: a shot
-- or an area. `stock` is the object it is without one of the ability's own.
local function lay(stock, hero, used, x, y, z, size, fields)
	local entry = used.entry
	local own = entry.object ~= ""
	local copy = Looks.put(if own then entry.object else stock, x, y, z, {
		colour = if own then nil else entry.colour,
		size = if own then nil else size,
	})
	if not copy or not pcall(game.set_copy, copy, Strike.kind, fields.kind) then
		game.log(`Skills and Loot: {entry.id} needs an object called {if own then entry.object else stock} with the Ability strike behaviour.`)
		return nil
	end
	fields.by = hero
	fields.side = used.side
	fields.ability = entry.n
	fields.born = game.tick()
	fields.amount = used.amount
	for name, value in pairs(fields) do
		if type(value) == "table" then
			game.set_copy(copy, Strike[name], value[1], value[2])
		else
			game.set_copy(copy, Strike[name], value)
		end
	end
	return copy
end

-- The angle of one of several things sent out at once, in radians.
local function fanned(i, count, degrees)
	return math.rad((i - (count + 1) / 2) * degrees)
end

-- The way along the ground from one place to another.
local function level_way(x, y, z, tx, ty, tz)
	return toward(x, y, z, tx, if FLAT then ty else y, tz)
end

-- What each kind of ability does as it goes off, aimed at a place.
local GOES = {}

function GOES.shot(hero, used, x, y, z, tx, ty, tz)
	local speed = used.entry.speed
	local dx, dy, dz = toward(x, y, z, tx, ty, tz)
	for i = 1, used.shots do
		local wx, wy, wz = turned(dx, dy, dz, fanned(i, used.shots, used.entry.spread))
		lay("rpg-shot", hero, used, x + wx * IN_FRONT, y + wy * IN_FRONT, z + wz * IN_FRONT, nil, {
			kind = SHOT,
			ends = Common.tick_in(used.reach / speed),
			way = { wx * speed, wy * speed },
			way_z = wz * speed,
			left = used.pierces,
			radius = used.radius,
		})
	end
end

function GOES.area(hero, used, _, _, _, tx, ty, tz)
	local radius = math.max(0.5, used.radius)
	local wide = radius * 2
	for i = 1, used.shots do
		local px, py, pz = tx, ty, tz
		if i > 1 then
			-- The rest fall round the first.
			local angle, out = game.random() * math.pi * 2, math.sqrt(game.random()) * radius * 1.6
			px += math.cos(angle) * out
			if FLAT then
				py += math.sin(angle) * out
			else
				pz += math.sin(angle) * out
			end
		end
		-- It strikes a moment after it is laid, so foes may step off it.
		local lands = 0.25 + (i - 1) * 0.12
		local strikes = Common.tick_in(lands)
		local copy = lay("rpg-area", hero, used, px, Looks.ground(px, py, pz), pz, { wide, if FLAT then wide else 1, wide }, {
			kind = AREA,
			next = strikes,
			ends = strikes + game.ticks(math.max(0.3, used.lasts)),
			radius = radius,
		})
		if copy and used.entry.object == "" then
			if FLAT then
				-- Faint until it strikes, and never so solid that it hides
				-- what stands in it.
				tries(game.set_copy_transparency, copy, 0.92)
				Looks.change(copy, "transparency", lands, "Quad", 0.6)
			else
				tries(game.set_shader_parameter, copy, "progress", 0)
				tries(game.set_shader_parameter, copy, "form", 1, 1)
				Looks.change(copy, "shader_parameter/progress", lands, "Linear", 1)
			end
		end
		if used.entry.falls then
			Looks.fall(px, Looks.ground(px, py, pz), pz, math.clamp(radius * 0.35, 0.4, 1.6), used.entry.colour, lands)
		end
	end
end

function GOES.around(hero, used, x, y, z)
	local radius = math.max(0.5, used.radius)
	Looks.ring(x, y, z, radius, used.entry.colour, 0.45, false)
	strike_round(hero, used, x, y, z, radius, if used.friends then nil else hero)
end

function GOES.cone(hero, used, x, y, z, tx, ty, tz)
	local dx, dy, dz = level_way(x, y, z, tx, ty, tz)
	local colour = used.entry.colour
	Looks.ring(x, y, z, used.reach, colour, 0.35, false, used.entry.angle, math.atan2(-dx, -dz))
	for i = 1, 3 do
		local out = used.reach * (0.3 + i * 0.2)
		Looks.flash(x + dx * out, y + dy * out, z + dz * out, 0.8 + i * 0.3, colour, 0.25)
	end
	local within = math.cos(math.rad(used.entry.angle) / 2)
	for _, one in ipairs(reached(used.side, x, y, z, used.reach, used.friends)) do
		if one ~= hero then
			local ax, ay, az, far = level_way(x, y, z, game.position_xyz(one))
			if far < 0.8 or ax * dx + ay * dy + az * dz >= within then
				strike(hero, one, used, { x, y, z })
			end
		end
	end
end

function GOES.chain(hero, used, x, y, z, tx, ty, tz, on)
	local colour = used.entry.colour
	local hit = { [hero] = true }
	local ax, ay, az, reach = x, y, z, used.reach
	-- It starts on whoever is aimed at, else on the nearest to the aim.
	local one = on or Common.nearest(used.side, tx, ty, tz, 3, used.friends, hit) or Common.nearest(used.side, x, y, z, reach, used.friends, hit)
	if one then
		local ox, oy, oz = game.position_xyz(one)
		local _, _, _, far = toward(x, y, z, ox, oy, oz)
		if far > reach + 1 then
			one = nil
		end
	end
	if not one then
		local dx, dy, dz = toward(x, y, z, tx, ty, tz)
		Looks.line(x, y, z, x + dx * reach * 0.5, y + dy * reach * 0.5, z + dz * reach * 0.5, colour)
		return
	end
	reach = if used.radius > 0 then used.radius else reach * 0.6
	for _ = 0, used.jumps do
		hit[one] = true
		local bx, by, bz = game.position_xyz(one)
		Looks.line(ax, ay, az, bx, by, bz, colour)
		strike(hero, one, used, { ax, ay, az })
		ax, ay, az = bx, by, bz
		one = Common.nearest(used.side, ax, ay, az, reach, used.friends, hit)
		if not one then
			return
		end
	end
end

function GOES.self(hero, used, x, y, z)
	local entry = used.entry
	Looks.ring(x, y, z, math.max(1.2, used.radius), entry.colour, 0.6, false)
	local ones = if used.radius > 0 then reached(used.side, x, y, z, used.radius, true) else { hero }
	for _, one in ipairs(ones) do
		if entry.heals then
			strike(hero, one, used)
		else
			if entry.effect ~= "" then
				tries(game.give_effect, one, entry.effect, hero)
			end
			local ox, oy, oz = game.position_xyz(one)
			Looks.flash(ox, oy, oz, 1.6, entry.colour, 0.45, entry.burst)
		end
	end
end

function GOES.dash(hero, used, x, y, z, tx, ty, tz)
	local speed = used.entry.speed
	local dx, dy, dz = level_way(x, y, z, tx, ty, tz)
	if has(hero, "rpg_abilities") then
		game.set(hero, Cast.dash, Common.tick_in(math.max(0.05, used.reach / speed)), used.entry.n)
		game.set(hero, Cast.way, dx * speed, dy * speed)
		game.set(hero, Cast.way_z, dz * speed)
		game.set(hero, Cast.aim, x, y)
		game.set(hero, Cast.aim_z, z)
	end
	for _, one in ipairs(reached(used.side, x, y, z, math.max(1, used.entry.radius), used.friends)) do
		if one ~= hero then
			strike(hero, one, used, { x, y, z })
		end
	end
	Looks.ring(x, y, z, 1.4, used.entry.colour, 0.35, false)
end

function GOES.summon(hero, used, x, y, z, tx, ty, tz)
	local dx, dy, dz = level_way(x, y, z, tx, ty, tz)
	local team = if has(hero, "team") then game.get(hero, TEAM) else 0
	for i = 1, used.shots do
		local wx, wy, wz = turned(dx, dy, dz, fanned(i, used.shots, 50))
		local px, py, pz = x + wx * 1.6, y + wy * 1.6, z + wz * 1.6
		local copy = Looks.put(used.entry.object, px, py, pz, {})
		if copy then
			tries(game.set_copy, copy, Level.level, Heroes.level(hero))
			tries(game.set_copy, copy, Level.master, hero, if used.lasts > 0 then Common.tick_in(used.lasts) else 0)
			if team > 0 then
				tries(game.set_copy, copy, TEAM, team)
			end
		else
			game.log(`Skills and Loot: {used.entry.id} summons {used.entry.object}, which the game has no object for.`)
		end
		Looks.flash(px, py, pz, 1.4, used.entry.colour, 0.4)
	end
end

-- One of the game's own scripts does the rest. A wide one shows where.
function GOES.own(_, used, _, _, _, tx, ty, tz)
	if used.radius > 0 then
		Looks.ring(tx, ty, tz, used.radius, used.entry.colour, 0.6, false)
		Looks.flash(tx, ty, tz, math.min(used.radius, 1.8), used.entry.colour, 0.4, used.entry.burst)
	end
end

local function go_off(hero, used, tx, ty, tz, on)
	local x, y, z = game.position_xyz(hero)
	-- Nothing goes off further away than it reaches.
	local dx, dy, dz, far = toward(x, y, z, tx, ty, tz)
	if far > used.reach then
		tx, ty, tz = x + dx * used.reach, y + dy * used.reach, z + dz * used.reach
	end
	Looks.sound(used.entry.sound)
	GOES[used.entry.kind](hero, used, x, y, z, tx, ty, tz, on)
	game.emit_with("ability_used", {
		ability = used.entry.id,
		x = tx,
		y = ty,
		z = tz,
		on = on,
		amount = used.amount,
		reach = used.reach,
		radius = used.radius,
	}, hero)
end

--------------------------------------------------------------------- using

-- Uses an ability, whether or not the hero knows it, aimed at a place or
-- where the hero aims. `slot` is the hotbar slot that waits its cooldown
-- out. Answers true, or false and why not: `unknown`, `busy`, `waits` or
-- `empty`.
function Casting.use(hero, id, tx, ty, tz, slot)
	if not Book.by.abilities[id] then
		return false, "unknown"
	end
	local slots = Heroes.has_slots(hero)
	if slots and ((game.get(hero, Cast.cast)) > game.tick() or (game.get(hero, Cast.dash)) > game.tick()) then
		return false, "busy"
	end
	if slot and Heroes.left(hero, slot) > 0 then
		return false, "waits"
	end
	local used = ready(hero, id)
	local ability = used.entry
	local cost = whole(used.cost)
	if cost > 0 and used.bar and has(hero, used.bar) then
		local field = used.bar .. ".points"
		local points = game.get(hero, field)
		if points < cost then
			return false, "empty"
		end
		game.set(hero, field, points - cost)
	end
	if slot then
		Heroes.set_wait(hero, slot, used.cooldown)
	end
	local on = nil
	if not tx then
		tx, ty, tz, on = Casting.aim(hero, used)
	end
	tz = tz or 0
	if ability.clip ~= "" and Common.moves(hero, ability.clip) then
		Common.play(hero, ability.clip)
	end
	if used.cast > 0 and slots then
		game.set(hero, Cast.casting, ability.n)
		game.set(hero, Cast.cast, Common.tick_in(used.cast), game.tick())
		game.set(hero, Cast.aim, tx, ty)
		game.set(hero, Cast.aim_z, tz)
		-- What is coming, drawn on the ground, so whoever stands there may
		-- step away.
		local x, y, z = game.position_xyz(hero)
		if ability.kind == "around" then
			Looks.ring(x, y, z, math.max(0.5, used.radius), ability.colour, used.cast, true)
		elseif ability.kind == "cone" then
			local dx, _, dz = level_way(x, y, z, tx, ty, tz)
			Looks.ring(x, y, z, used.reach, ability.colour, used.cast, true, ability.angle, math.atan2(-dx, -dz))
		end
	else
		go_off(hero, used, tx, ty, tz, on)
	end
	return true
end

-- Whether a dash reached something a tick ago already, from where it was
-- then: `from`, moved as far as that thing has moved since.
local function had_reached(one, ours, from, near, friends, dt)
	local vx, vy, vz = tries(game.velocity_xyz, one)
	local x, y, z = from[1] + (vx or 0) * dt, from[2] + (vy or 0) * dt, from[3] + (vz or 0) * dt
	return table.find(reached(ours, x, y, z, near, friends), one) ~= nil
end

-- Carries a dash on, striking each foe once as it comes within reach of
-- it, one that stands in its way too. `aim` holds where it was a tick ago:
-- whoever was within reach from there has been struck already.
local function dash_on(hero, now, dt)
	local ends, n = game.get(hero, Cast.dash)
	if n == 0 then
		return
	end
	local vx, vy = game.get(hero, Cast.way)
	local vz = game.get(hero, Cast.way_z)
	local ability = Book.numbered.abilities[n]
	if now >= ends or not ability then
		game.set(hero, Cast.dash, 0, 0)
		pcall(game.set_velocity_xyz, hero, vx * 0.2, vy * 0.2, vz * 0.2)
		return
	end
	local x, y, z = game.position_xyz(hero)
	if not pcall(game.set_velocity_xyz, hero, vx, vy, vz) then
		game.set_position_xyz(hero, x + vx * dt, y + vy * dt, z + vz * dt)
	end
	if (ends - now) % 3 == 0 then
		Looks.flash(x, y, z, 1.1, ability.colour, 0.3)
	end
	local px, py = game.get(hero, Cast.aim)
	local pz = game.get(hero, Cast.aim_z)
	game.set(hero, Cast.aim, x, y)
	game.set(hero, Cast.aim_z, z)
	local ours, near, friends = side(hero), math.max(1, ability.radius), ability.targets == "friends"
	local used = nil
	for _, one in ipairs(reached(ours, x, y, z, near, friends)) do
		if one ~= hero and not had_reached(one, ours, { px, py, pz }, near, friends, dt) then
			used = used or ready(hero, ability.id)
			strike(hero, one, used, { x, y, z })
		end
	end
end

-- What a character no player controls does with its abilities: mends
-- itself when hurt, else uses the first ready one that reaches the nearest
-- foe it sees, no oftener than its `every`.
function Casting.think(hero)
	if game.get(hero, Cast.next) > game.tick() then
		return
	end
	local x, y, z = game.position_xyz(hero)
	local foe, far = Common.nearest(side(hero), x, y, z, game.setting(hero, "sees", ABILITIES), false)
	if not foe then
		return
	end
	local most = tries(game.setting, hero, "most", "health") or 1
	local hurt = has(hero, "health") and game.get(hero, HEALTH) < most / 2
	for slot = 1, Heroes.slots(hero) do
		local ability = Heroes.in_slot(hero, slot)
		if ability and Heroes.left(hero, slot) <= 0 then
			local fits
			if ability.heals then
				fits = hurt
			elseif ability.kind == "self" then
				fits = true
			elseif ability.kind == "around" then
				fits = far <= math.max(0.5, ability.radius)
			else
				fits = far <= ability.reach + ability.radius * 0.5
			end
			if fits then
				local ox, oy, oz = game.position_xyz(foe)
				if Casting.use(hero, ability.id, ox, oy, oz, slot) then
					local every = game.setting(hero, "every", ABILITIES) * (0.75 + game.random() * 0.5)
					game.set(hero, Cast.next, Common.tick_in(every))
					return
				end
			end
		end
	end
end

-- One tick of a hero's abilities: what winds up goes off, a dash carries
-- on, and its player's keys, or its own mind, use the next.
function Casting.tick(hero, dt)
	local now = game.tick()
	local up = Common.up(hero)
	local casting = game.get(hero, Cast.casting)
	if casting > 0 and now >= (game.get(hero, Cast.cast)) then
		game.set(hero, Cast.casting, 0)
		local ability = Book.numbered.abilities[casting]
		if ability and up then
			local tx, ty = game.get(hero, Cast.aim)
			go_off(hero, ready(hero, ability.id), tx, ty, game.get(hero, Cast.aim_z), nil)
		end
	end
	dash_on(hero, now, dt)
	if not up then
		return
	end
	if game.player(hero) then
		local keys = game.setting(hero, "keys", ABILITIES)
		for slot = 1, Heroes.slots(hero) do
			if tries(game.held, hero, keys .. slot) and Heroes.left(hero, slot) <= 0 then
				local ability = Heroes.in_slot(hero, slot)
				if ability then
					local done, why = Casting.use(hero, ability.id, nil, nil, nil, slot)
					if not done and why == "empty" and tries(game.pressed, hero, keys .. slot) then
						game.emit_with("ability_refused", { ability = ability.id, why = why }, hero)
					end
				end
			end
		end
	elseif (now + hero) % 12 == 0 and game.setting(hero, "by_itself", ABILITIES) then
		Casting.think(hero)
	end
end

--------------------------------------------------- shots and areas in play

-- The numbers of what laid a shot or an area: worked out from whoever used
-- it as they are now, or from the book alone once they are gone.
local function used_by(self)
	local ability = Book.numbered.abilities[game.get(self, Strike.ability)]
	if not ability then
		return nil
	end
	local by = game.get(self, Strike.by)
	local sheet = if Common.there(by) then Heroes.sheet(by) else Rules.sheet(Book, { level = 1 })
	local used = Rules.ability(Book, sheet, ability.id)
	used.sheet = sheet
	used.side = game.get(self, Strike.side)
	used.friends = ability.targets == "friends"
	used.amount = game.get(self, Strike.amount)
	return used, by
end

-- A shot's blast: everyone within its radius at once.
local function blast(self, used, by, x, y, z)
	local radius = game.get(self, Strike.radius)
	Looks.ring(x, y, z, radius, used.entry.colour, 0.4, false)
	Looks.flash(x, y, z, radius * 1.4, used.entry.colour, 0.35, used.entry.burst)
	strike_round(by, used, x, y, z, radius)
end

-- The end of a shot that met a wall or flew its whole way.
local function stop(self, x, y, z, met)
	local used, by = used_by(self)
	if used and game.get(self, Strike.radius) > 0 then
		blast(self, used, by, x, y, z)
	elseif used and met then
		Looks.flash(x, y, z, 0.7, used.entry.colour, 0.25, used.entry.burst)
		Looks.sound(used.entry.hit_sound)
	end
	game.despawn(self)
end

-- Whether a shot meets something solid on its way this tick.
local function meets(self, by, x, y, z, mx, my, mz)
	if FLAT then
		for _, one in tries(game.overlap, 2, nil, x + mx, y + my, 0, nil, nil, nil, nil, 0.1) or {} do
			if one ~= self and one ~= by and not has(one, "health") and game.collides(one) and game.anchored(one) then
				return true
			end
		end
		return false
	end
	local met = tries(game.cast_ray, x, y, z, mx, my, mz, { self, if Common.there(by) then by else self })
	return met ~= nil and not has(met, "health")
end

-- Remembers one more a shot goes through, in the place of the one it went
-- through longest ago and has left. False when all it remembers are still
-- in its way, so in a crowd it waits rather than strike anyone twice.
local function goes_through(self, went, near, one)
	local at = #went
	while at > 0 and near[went[at]] do
		at -= 1
	end
	if at == 0 then
		return false
	end
	table.remove(went, at)
	table.insert(went, 1, one)
	for i, field in ipairs(WENT) do
		game.set(self, field, went[i * 2 - 1], went[i * 2])
	end
	return true
end

local function shot_tick(self, dt, x, y, z)
	local ability = Book.numbered.abilities[game.get(self, Strike.ability)]
	if not ability or game.tick() >= game.get(self, Strike.ends) then
		stop(self, x, y, z, false)
		return
	end
	local by, ours = game.get(self, Strike.by), game.get(self, Strike.side)
	local vx, vy = game.get(self, Strike.way)
	local vz = game.get(self, Strike.way_z)
	local friends, speed = ability.targets == "friends", ability.speed
	local passed, went = { [by] = true }, {}
	for _, field in ipairs(WENT) do
		local a, b = game.get(self, field)
		passed[a], passed[b] = true, true
		table.insert(went, a)
		table.insert(went, b)
	end
	if ability.homing > 0 then
		local near = Common.nearest(ours, x, y, z, 7, friends, passed)
		if near then
			local dx, dy, dz = toward(x, y, z, game.position_xyz(near))
			local turn = math.min(1, ability.homing * 8 * dt)
			local wx, wy, wz = vx / speed, vy / speed, vz / speed
			wx, wy, wz = toward(0, 0, 0, wx + (dx - wx) * turn, wy + (dy - wy) * turn, wz + (dz - wz) * turn)
			vx, vy, vz = wx * speed, wy * speed, wz * speed
			game.set(self, Strike.way, vx, vy)
			game.set(self, Strike.way_z, vz)
		end
	end
	local mx, my, mz = vx * dt, vy * dt, vz * dt
	-- Everyone it flies through this tick, so a fast shot misses nobody.
	local near = reached(ours, x + mx / 2, y + my / 2, z + mz / 2, speed * dt / 2 + 0.2, friends)
	local still = {}
	for _, one in ipairs(near) do
		still[one] = true
	end
	for _, one in ipairs(near) do
		if not passed[one] and goes_through(self, went, still, one) then
			local used = used_by(self)
			if game.get(self, Strike.radius) > 0 then
				blast(self, used, by, x, y, z)
			else
				strike(by, one, used, { x - mx, y - my, z - mz })
			end
			local left = game.get(self, Strike.left)
			if left <= 0 then
				game.despawn(self)
				return
			end
			game.set(self, Strike.left, left - 1)
		end
	end
	if meets(self, by, x, y, z, mx, my, mz) then
		stop(self, x, y, z, true)
		return
	end
	game.set_position_xyz(self, x + mx, y + my, z + mz)
end

local function area_tick(self, x, y, z)
	local now = game.tick()
	local ends = game.get(self, Strike.ends)
	if now > ends then
		game.despawn(self)
		return
	end
	if now < game.get(self, Strike.next) then
		return
	end
	local used, by = used_by(self)
	if not used then
		game.despawn(self)
		return
	end
	local radius = game.get(self, Strike.radius)
	local first = game.get(self, Strike.seen) == 0
	-- The one that lasts strikes again and again; any other fades.
	game.set(self, Strike.next, if used.lasts > 0 then Common.tick_in(used.entry.every) else ends + 1)
	game.set(self, Strike.seen, 1)
	if first then
		if used.lasts <= 0 then
			tries(game.tween, self, "transparency", math.max(1, ends - now), "Quad", "Out", 0, 0, false, 1)
		end
		Looks.ring(x, y + 0.5, z, radius, used.entry.colour, 0.4, false)
		Looks.flash(x, y + 0.6, z, radius * 1.2, used.entry.colour, 0.4, used.entry.burst)
	end
	strike_round(by, used, x, y, z, radius)
end

-- One tick of a shot or an area: the `strike` behaviour's whole work.
function Casting.strike_tick(self, dt)
	local x, y, z = game.position_xyz(self)
	if game.get(self, Strike.kind) == AREA then
		area_tick(self, x, y, z)
	else
		shot_tick(self, dt, x, y, z)
	end
end

return Casting
