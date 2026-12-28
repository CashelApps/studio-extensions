-- The fighter: one boss, soldier or helper of a fight. The rules decide what
-- it does; this finds who it fights, tells the rules what it can see, and
-- carries out what they answer.
local Stage = require(game.ReplicatedStorage["cashel-boss_fights-stage"])
local Rules = Stage.Rules
local bf, bf_fight = Stage.bf, Stage.bf_fight

local floor, sqrt, max, min, abs, pi = math.floor, math.sqrt, math.max, math.min, math.abs, math.pi
local atan2, cos, sin = math.atan2, math.cos, math.sin

local IDLE, READY, WARN, STRIKE = Rules.IDLE, Rules.READY, Rules.WARN, Rules.STRIKE
local REST, DOWN, ROAR, HOME = Rules.REST, Rules.DOWN, Rules.ROAR, Rules.HOME

-- How many times a second it thinks. It moves on every tick between.
local THINKS = 8
-- Seconds it remembers somebody it can no longer see.
local REMEMBERS = 3
-- Seconds before a strike that its body says so.
local FLASH = 0.28
-- Metres below where it came in at which it has fallen out of the world.
local FALLS = 40
-- How much of a knock is left after each tick: a boss gives half a step and
-- an elite a step. The rest are thrown as far as their own feet let them.
local BRACE = { boss = 0.6, elite = 0.85 }
local POINTS = "health.points"

local function tell(me, what, data)
	data.who = me
	game.emit_with("encounter_" .. what, data, me)
end

-- Where the game notes that a fighter is the scene's own, with parts that
-- have to leave with it.
local function holds_key(me)
	return "bf.holds." .. me
end

-- What it starts a fight with. A copy brought in by an arena or by another
-- fighter was told which sheet and fight it is; one placed in the scene goes
-- by its settings.
local function born(me, world, now)
	local sheet = Stage.sheet(game.get(me, bf.sheet))
	local brought = sheet.number ~= nil
	if not brought then
		sheet = Stage.sheet(game.setting(me, "sheet"))
	end
	local fight = Stage.fight(game.get(me, bf.fight))
	if not fight.number then
		fight = Stage.fight(game.setting(me, "fight"))
	end
	local x, y, height = Stage.place(me, world)
	-- A plain body's place is its middle and a model's is mostly its feet, so
	-- one given a model since would hang in the air until it first moved.
	if brought or Stage.walks(me, world) then
		height = Stage.stand(me, x, y, height, 3, world)
	end
	local s = Rules.fresh(sheet, now)
	for i = 1, #sheet.attacks do
		s.ready[i] = 0
	end
	s.home = { x, y, height }
	s.seen, s.seed, s.locks, s.came = -1, 1 + (me * 7919 + 17) % 100000, 0, now
	game.set(me, bf.sheet, sheet.number or 0)
	game.set(me, bf.fight, fight.number or 0)
	game.set(me, bf.side, Rules.side(sheet.role))
	game.set(me, bf.stance, 1)
	game.set(me, bf.mode, IDLE)
	game.set(me, bf.phase, 1)
	-- A 3D body faces where its model does; a flat one looks left.
	local aim = pi
	if world == Stage.GROUND then
		aim = Stage.facing(me)
	end
	game.set(me, bf.aim, aim)
	-- The book says how much health it has; one brought in was given it.
	if not brought and Stage.has(me, "health") then
		game.set(me, POINTS, sheet.health)
	end
	s.health = sheet.health
	s.called = game.get(me, bf.born) < 0 and 1 or nil
	-- Those that come in together take turns to think, so a crowd's thinking
	-- is spread over the ticks between. How far its top is above its place
	-- goes with that, for the signs over its head: 0 says the game is flat.
	local _, above = Stage.body(me, world)
	game.set(me, bf.born, (Stage.enrol(me)), world == Stage.GROUND and max(0.01, above) or 0)
	game.keep(holds_key(me), Stage.parts(me)[1] ~= nil or nil)
	Stage.remember(me, s)
end

---------------------------------------------------------------------------
-- What it can tell of the world
---------------------------------------------------------------------------

-- What others of the group are doing: everybody after the same target. How
-- many fighters are in play at all comes second.
local function group(me, target)
	local all = game.objects("bf")
	local targets = game.get_many(all, bf.target)
	local modes = game.get_many(all, bf.mode)
	local sides = game.get_many(all, bf.side)
	local asked, began = game.get_many(all, bf.turns)
	local others = {}
	for i, o in ipairs(all) do
		if o ~= me and targets[i] == target and modes[i] ~= IDLE and modes[i] ~= HOME then
			others[#others + 1] = { id = o, side = sides[i], mode = modes[i], asked = asked[i], began = began[i] }
		end
	end
	return others, #all
end

-- Whether it waits in an arena with gates whose fight hasn't begun.
local function shut_out(me)
	local arena = game.get(me, bf.arena)
	return arena ~= 0 and game.exists(arena) and Stage.has(arena, "bf_fight") and game.get(arena, bf_fight.on) == 0
		and game.setting(arena, "gates") ~= ""
end

-- Out of several it could fight, whom it goes for now that it has rested:
-- the one it has, or somebody else of them, so a group shares a boss.
local function turn_to(me, target, who, reach, fighting, x, y, height, world)
	local list, gaps, last = {}, {}, 0
	for _, o in ipairs(Stage.foes(me, who, x, y, height, reach, world)) do
		if #list < 4 and (o == target or fighting or Stage.sees(me, o, world)) then
			local ox, oy = Stage.place(o, world)
			list[#list + 1] = o
			gaps[#list] = sqrt((ox - x) ^ 2 + (world == Stage.SIDE and 0 or (oy - y) ^ 2))
			last = o == target and #list or last
		end
	end
	return #list > 1 and list[Rules.aim(gaps, last, game.random())] or target
end

-- Who it fights now: the one it already has while that still holds, else
-- the nearest it can see. An arena that has begun shows it everybody inside,
-- and a hit from beyond its sight tells it where that came from.
local function find(me, s, sheet, fight, x, y, height, now, rate, world)
	local arena = game.get(me, bf.arena)
	local fighting = false
	if arena ~= 0 and game.exists(arena) and Stage.has(arena, "bf_fight") then
		fighting = game.get(arena, bf_fight.on) == 1
		if not fighting and s.mode == IDLE and s.seen < 0 then
			-- It waits for its fight to begin.
			return 0, false
		end
	elseif fight.number and now - s.came < 0.5 * rate then
		-- An arena it stands in may be about to take it on.
		return 0, false
	end
	local who = game.setting(me, "fights")
	local reach = fighting and fight.leash + sheet.sight or sheet.sight * (s.mode == IDLE and 1 or 1.6)
	local struck = s.struck and now - s.struck <= REMEMBERS * rate
	local target = game.get(me, bf.target)
	if target == 0 and struck and s.by ~= 0 and game.exists(s.by) and Stage.foe(me, who, s.by) then
		target = s.by
	end
	if s.rested and (s.mode == READY or (s.mode == REST and now >= s.till)) then
		s.rested = nil
		target = target ~= 0 and turn_to(me, target, who, reach, fighting, x, y, height, world) or target
	end
	if target ~= 0 and Stage.alive(target) then
		local tx, ty = Stage.place(target, world)
		if struck or sqrt((tx - x) ^ 2 + (ty - y) ^ 2) <= reach then
			if fighting or Stage.sees(me, target, world) then
				s.seen = now
			end
			if now - s.seen <= REMEMBERS * rate then
				return target, true
			end
		end
	end
	if struck then
		reach = max(reach, sheet.sight * 3)
	end
	for i, o in ipairs(Stage.foes(me, who, x, y, height, reach, world)) do
		if fighting or struck or Stage.sees(me, o, world) then
			s.seen = now
			return o, true
		elseif i >= 4 then
			break
		end
	end
	return 0, false
end

---------------------------------------------------------------------------
-- What it does
---------------------------------------------------------------------------

-- Lights its body up in the colour of its attack, or puts it back.
local function glow(me, world, strength, attack)
	if world ~= Stage.GROUND then
		return
	end
	local cue = game.setting(me, "cue")
	if cue ~= "auto" and cue ~= "glow" then
		return
	end
	if not strength then
		pcall(game.set_glow, me)
		return
	end
	local r, g, b = Stage.colour(attack.colour)
	pcall(game.set_glow, me, strength, r or 1, g or 0.3, b or 0.12)
end

-- Puts the marks of an attack on the ground.
local function warn(me, s, sheet, attack, number, x, y, height, target, now, rate, world)
	local aim = game.get(me, bf.aim)
	local tx, ty, theight = x + cos(aim) * attack.far * 0.5, y + sin(aim) * attack.far * 0.5, height
	if target ~= 0 then
		tx, ty, theight = Stage.place(target, world)
	end
	if world == Stage.SIDE then
		-- On a side-on stage it strikes along the floor.
		ty = y
	end
	local list, seed = Rules.marks(attack, { x = x, y = y, turn = aim }, { x = tx, y = ty }, s.seed)
	s.seed = seed
	local hue = Stage.hue(Stage.colour(attack.colour))
	local phase = sheet.phases[s.phase]
	local lasts = max(1, Rules.ticks(attack.strike, rate))
	local side = Stage.WHOM[game.setting(me, "fights")] or 0
	local kind = game.setting(me, "mark")
	if kind == "" then
		kind = Stage.MARK
	end
	local under = Stage.body(me, world)
	local target_under = target ~= 0 and Stage.body(target, world) or under
	local turns = Rules.turns_with(attack)
	local far_line = attack.shape == "line" and attack.at == "target"
	for _, mark in ipairs(list) do
		local wait = floor(mark.wait * rate + 0.5)
		local strike = s.till + wait
		local follow, ox, oy = 0, 0, 0
		if mark.follows then
			follow, ox, oy = 1, mark.ox, mark.oy
		elseif turns then
			-- It keeps in front of its fighter as that turns to its target, which
			-- the rules laid it towards.
			local straight = (abs(tx - x) + abs(ty - y) > 1e-6) and atan2(ty - y, tx - x) or aim
			follow, ox, oy = 2, sqrt((mark.x - x) ^ 2 + (mark.y - y) ^ 2), Stage.turned(mark.turn - straight)
			mark.turn = Stage.turned(aim + oy)
			mark.x, mark.y = x + cos(mark.turn) * ox, y + sin(mark.turn) * ox
		end
		Stage.mark(kind, {
			form = Stage.FORM[attack.shape],
			outer = mark.outer, inner = mark.inner, angle = attack.angle,
			length = attack.length, width = attack.shape == "shot" and attack.radius * 2 or attack.width,
			tall = attack.tall,
			x = mark.x, y = mark.y, turn = mark.turn,
			height = (mark.follows or far_line) and theight - target_under or height - under,
			show = now + wait, strike = strike, lock = strike - Rules.ticks(attack.lock, rate), over = strike + lasts,
			by = me, aims = target, side = side, began = now, attack = number,
			follow = follow, ox = ox, oy = oy,
			damage = floor(attack.damage * phase.damage + 0.5), push = attack.push, speed = attack.speed, hue = hue,
		}, world)
	end
	-- It may turn until the last mark stops following.
	s.locks = max(0, s.till + Rules.last_mark(attack, rate) - Rules.ticks(attack.lock, rate))
end

-- Calls helpers in: copies of a fighter's own object, round the caller.
local function call_in(me, who, count, x, y, height, world)
	local sheet = Stage.sheet(who)
	local arena, fight = game.get(me, bf.arena), game.get(me, bf.fight)
	local ground = height - Stage.body(me, world)
	local base = game.get(me, bf.aim)
	for i = 1, count do
		local turn = base + pi / 2 + (i - 0.5 - count / 2) * min(1.1, 2 * pi / count)
		local px, py = x + cos(turn) * 3.2, y + sin(turn) * 3.2
		if world == Stage.SIDE then
			px, py = x + (i % 2 == 0 and 1 or -1) * (2 + floor((i - 1) / 2) * 1.4), y
		elseif not Stage.clear(me, x, y, ground, turn, 3.2, world) then
			px, py = x + cos(turn) * 1.2, y + sin(turn) * 1.2
		end
		local floor_ = Stage.floor(px, py, ground, world, { me })
		Stage.bring(px, py, floor_, sheet, fight, arena, world, true)
	end
end

-- Carries out what just happened to it.
local function happened(me, s, sheet, out, x, y, height, target, gap, now, rate, world)
	local event = out.event
	local phase = sheet.phases[s.phase]
	if event == "wake" then
		Stage.act(me, sheet, "", "taunt", target, world)
		pcall(game.look_at, me, target ~= 0 and target or nil, 600)
		tell(me, "wake", { target = target })
	elseif event == "warn" then
		local attack = sheet.attacks[out.attack]
		warn(me, s, sheet, attack, out.attack, x, y, height, target, now, rate, world)
		glow(me, world, 0.35, attack)
		Stage.sound(attack.sound)
		Stage.act(me, sheet, attack.play, "brace", target, world)
		tell(me, "warn", { target = target, attack = attack.id, seconds = attack.warn, damage = attack.damage })
	elseif event == "strike" then
		local attack = sheet.attacks[out.attack]
		glow(me, world, nil)
		Stage.sound(attack.sound_strike)
		if attack.play_strike ~= "" then
			Stage.act(me, sheet, attack.play_strike, nil, target, world)
		end
		-- A charge runs its whole line; any other lunge stops in front of who
		-- it is after.
		local far = attack.lunge
		if attack.shape ~= "line" and target ~= 0 then
			far = min(far, max(0, gap - 0.9))
		end
		game.set(me, bf.goal, far / max(attack.strike, 0.15), 0)
		tell(me, "strike", { target = target, attack = attack.id })
	elseif event == "phase" then
		glow(me, world, nil)
		if phase.play ~= "" or phase.roar > 0 then
			Stage.act(me, sheet, phase.play, "taunt", target, world)
		end
		Stage.sound(phase.sound)
		if phase.roar > 0 then
			Stage.shake(x, y, height, 25, 0.35, min(1, phase.roar), world)
		end
		if out.call then
			call_in(me, out.call, out.count, x, y, height, world)
		end
		tell(me, "phase", { phase = s.phase, name = phase.name })
	elseif event == "calm" then
		pcall(game.look_at, me, nil)
		tell(me, "calm", {})
	end
end

-- Breaks its stance: it drops what it was doing and stands open.
local function broken(me, s, sheet, world)
	game.set(me, bf.attack, 0, s.last)
	glow(me, world, nil)
	Stage.act(me, sheet, "", "stagger", 0, world)
	tell(me, "stagger", { seconds = (s.till - s.from) / game.tick_rate() })
end

-- Where to walk until the next thought, and how fast: less than nothing to
-- step round facing its target, more to walk facing its way. A 3D character
-- always faces its way, with its head turned to its target.
local function walk(me, s, sheet, out, x, y, height, target, tx, ty, gap, others, now, rate, world)
	if (s.mode ~= READY and s.mode ~= HOME) or game.setting(me, "moves") == "stands" then
		return x, y, 0
	end
	local pace, gx, gy, faces = sheet.speed * sheet.phases[s.phase].speed, x, y, false
	if out.go == "home" then
		gx, gy = s.home[1], s.home[2]
	elseif target == 0 or gap < 0.01 then
		return x, y, 0
	elseif out.go == "target" then
		-- It aims a little past where it means to stop, since a walk ends just
		-- short, so it always comes within reach.
		local stop = out.gap - (game.get(me, bf.pace) > 0 and 0.1 or 0)
		if gap > stop then
			local near = max(0.3, out.gap - 0.45)
			gx, gy = tx + (x - tx) / gap * near, ty + (y - ty) / gap * near
		elseif gap < out.gap - 0.6 then
			gx, gy = tx + (x - tx) / gap * out.gap, ty + (y - ty) / gap * out.gap
			pace, faces = pace * 0.7, true
		else
			return x, y, 0
		end
	elseif out.go == "round" then
		-- It keeps its distance and drifts to where the group is thin.
		if world == Stage.SIDE then
			gx, gy = tx + (x < tx and -1 or 1) * out.gap, y
			if abs(gx - x) < 0.35 then
				return x, y, 0
			end
		else
			local mine = atan2(y - ty, x - tx)
			local angles = {}
			for _, other in ipairs(others) do
				local ox, oy = Stage.place(other.id, world)
				angles[#angles + 1] = atan2(oy - ty, ox - tx)
			end
			local drift = Rules.drift(mine, angles)
			if drift == 0 and floor((now + me * 37) / (rate * 2.5)) % 3 == 0 then
				-- With room to spare it still paces now and then.
				drift = me % 2 == 0 and 1 or -1
			end
			local angle = mine + drift * min(0.6, 1.6 / max(1, out.gap))
			gx, gy = tx + cos(angle) * out.gap, ty + sin(angle) * out.gap
		end
		local off = sqrt((gx - x) ^ 2 + (gy - y) ^ 2)
		if off < 0.35 then
			return x, y, 0
		end
		faces = off <= 3
		pace = faces and pace * 0.55 or pace
	else
		return x, y, 0
	end
	if world ~= Stage.SIDE then
		-- It keeps out of the others' way.
		for _, other in ipairs(others) do
			local ox, oy = Stage.place(other.id, world)
			local dx, dy = x - ox, y - oy
			local d2 = dx * dx + dy * dy
			if d2 < 2.6 and d2 > 0.0001 then
				local d = sqrt(d2)
				gx, gy = gx + dx / d * (1.65 - d), gy + dy / d * (1.65 - d)
			end
		end
	end
	local wx, wy = Stage.way(me, x, y, height, gx, gy, world)
	if not wx then
		return x, y, 0
	end
	return wx, wy, faces and -pace or pace
end

-- One thought.
local function think(me, now, rate, world)
	local s = Stage.recall(me)
	if not s then
		return
	end
	local sheet = Stage.sheet(game.get(me, bf.sheet))
	local fight = Stage.fight(game.get(me, bf.fight))
	local x, y, height = Stage.place(me, world)
	local points, share = Stage.points(me), 1
	local fallen = world == Stage.GROUND and s.home[3] - height or world == Stage.SIDE and s.home[2] - y or 0
	if points and points > 0 and fallen > FALLS then
		-- It went over an edge: it is out of the fight, so nobody waits for it.
		game.set(me, POINTS, 1)
		game.damage(me, 1000000)
		return
	end
	if points and points <= 0 then
		-- Out of health but still standing in the game: it lies where it fell.
		if s.mode ~= IDLE then
			glow(me, world, nil)
			s.mode, s.attack = IDLE, 0
			game.set(me, bf.mode, IDLE)
			game.set(me, bf.target, 0)
			game.set(me, bf.attack, 0, 0)
			game.set(me, bf.pace, 0)
			Stage.remember(me, s)
		end
		return
	elseif points then
		share = min(1, points / sheet.health)
		if points < s.health and s.mode == IDLE and shut_out(me) then
			-- Nobody picks it off through gates it hasn't been met behind.
			points, share = s.health, min(1, s.health / sheet.health)
			game.set(me, POINTS, points)
		elseif points < s.health then
			if Rules.hurt(sheet, s, now, rate, s.health - points) then
				broken(me, s, sheet, world)
			end
			-- A hit from out of sight wakes it.
			s.struck, s.by = now, s.by or 0
			if s.mode == IDLE then
				s.seen = now
			end
		end
		s.health = points
	end

	local target, seen = find(me, s, sheet, fight, x, y, height, now, rate, world)
	local gap, tx, ty = 0, x, y
	if target ~= 0 then
		tx, ty = Stage.place(target, world)
		gap = world == Stage.SIDE and abs(tx - x) or sqrt((tx - x) ^ 2 + (ty - y) ^ 2)
	end
	local off = 0
	if gap > 0.1 then
		local way = world == Stage.SIDE and (tx < x and pi or 0) or atan2(ty - y, tx - x)
		off = abs(Stage.turned(way - game.get(me, bf.aim)))
	end
	local others, crowd = {}, 0
	if target ~= 0 then
		others, crowd = group(me, target)
	elseif s.mode ~= IDLE and s.mode ~= HOME then
		crowd = #game.objects("bf")
	end
	local me_too = { id = me, side = Rules.side(sheet.role), mode = s.mode, asked = s.asked, began = s.began }
	local busy, before, began = Rules.queue(me_too, others)
	local was = s.mode
	local out = Rules.think(sheet, fight, s, now, rate, {
		seen = seen, gap = gap, share = share,
		away = sqrt((x - s.home[1]) ^ 2 + (world == Stage.SIDE and 0 or (y - s.home[2]) ^ 2)),
		busy = busy, before = before, began = began, off = off, roll = game.random(),
		called = s.called ~= nil, crowd = crowd,
	})
	for i = 1, #sheet.attacks do
		s.ready[i] = s.ready[i] or 0
	end
	happened(me, s, sheet, out, x, y, height, target, gap, now, rate, world)
	if out.event == "rest" then
		s.rested = 1
	end
	if was == HOME and s.mode == IDLE then
		-- Home again, it is as fresh as when the fight began.
		s.seen = -1
		if points then
			game.set(me, POINTS, sheet.health)
			s.health = sheet.health
		end
	end

	local gx, gy, pace = walk(me, s, sheet, out, x, y, height, target, tx, ty, gap, others, now, rate, world)
	if Stage.walks(me, world) then
		if pace ~= 0 then
			game.walk_toward(me, gx, gy, abs(pace))
		elseif game.get(me, bf.pace) ~= 0 or (was == STRIKE and s.mode ~= STRIKE) then
			-- Out of a walk or a lunge.
			Stage.halt(me, x, y, world)
		end
	end
	if s.mode ~= STRIKE then
		game.set(me, bf.goal, gx, gy)
	end
	game.set(me, bf.pace, pace)
	game.set(me, bf.target, s.mode == IDLE and 0 or target)
	game.set(me, bf.mode, s.mode)
	game.set(me, bf.phase, s.phase)
	game.set(me, bf.when, s.from, s.till)
	game.set(me, bf.attack, s.attack, s.last)
	game.set(me, bf.turns, s.asked, s.began)
	game.set(me, bf.locks, (s.mode == WARN or s.mode == STRIKE) and s.locks or 0)
	if sheet.stance > 0 then
		game.set(me, bf.stance, s.mode == DOWN and 0 or Rules.stance(sheet, s, now, rate) / sheet.stance)
	end
	Stage.remember(me, s)
end

---------------------------------------------------------------------------
-- Every tick
---------------------------------------------------------------------------

function on_tick(self, dt)
	local now, rate = game.tick(), game.tick_rate()
	local world = Stage.world()
	local turn = game.get(self, bf.born)
	if turn <= 0 then
		born(self, world, now)
		return
	end
	local mode = game.get(self, bf.mode)
	local from, till = game.get(self, bf.when)
	-- It thinks on its own ticks, and exactly as what it is doing ends, so a
	-- strike lands on its tick.
	local timed = mode ~= IDLE and mode ~= READY and mode ~= HOME
	local due = (now + turn) % max(1, floor(rate / THINKS)) == 0
	if timed then
		-- While it warns it still counts its hits, which can stop it.
		due = now >= till or due
	end
	if due then
		think(self, now, rate, world)
		mode = game.get(self, bf.mode)
		from, till = game.get(self, bf.when)
	end
	if mode == IDLE then
		return
	end
	local sheet = Stage.sheet(game.get(self, bf.sheet))
	local x, y, height = Stage.place(self, world)
	local target, pace = game.get(self, bf.target), game.get(self, bf.pace)
	local attack = sheet.attacks[(game.get(self, bf.attack))]
	local walks = Stage.walks(self, world)
	local gx, gy = game.get(self, bf.goal)

	if mode == WARN and attack and now == max(from + 1, till - Rules.ticks(FLASH, rate)) then
		glow(self, world, 2.6, attack)
	end

	-- Turning: to its target, until the last mark it warns of is locked. In a
	-- lunge it goes straight.
	local tx, ty
	if (mode == READY or mode == ROAR or ((mode == WARN or (mode == STRIKE and gx == 0)) and now < game.get(self, bf.locks)))
		and target ~= 0 and game.exists(target)
	then
		tx, ty = Stage.place(target, world)
	elseif mode == HOME and pace > 0 then
		tx, ty = gx, gy
	end
	if tx and (tx - x) ^ 2 + (ty - y) ^ 2 > 0.01 then
		local aim = game.get(self, bf.aim)
		local new = Stage.turn(aim, atan2(ty - y, tx - x), sheet.turn * pi / 180 * dt)
		if new ~= aim then
			game.set(self, bf.aim, new)
		end
		if not walks then
			Stage.face(self, new, world)
		end
	end
	if walks and pace == 0 and (mode == READY or mode == ROAR or mode == WARN or (mode == STRIKE and gx == 0)) then
		-- A character faces the way it walks. Standing, its body comes round
		-- to its aim, at least a full turn a second.
		Stage.face(self, game.get(self, bf.aim), world, max(360, sheet.turn) * pi / 180 * dt)
	end

	if mode == STRIKE and gx > 0 and game.setting(self, "moves") ~= "stands" then
		-- A lunge carries it along its aim while the strike lasts.
		local ticks = max(1, Rules.ticks(max(attack and attack.strike or 0, 0.15), rate))
		local aim = game.get(self, bf.aim)
		if world == Stage.SIDE then
			aim = cos(aim) < 0 and pi or 0
		end
		if now - from < ticks and Stage.clear(self, x, y, height - Stage.body(self, world), aim, gx * dt + 0.9, world) then
			Stage.dash(self, x, y, aim, gx, world)
			if not walks then
				Stage.face(self, aim, world)
			end
		else
			Stage.halt(self, x, y, world)
			game.set(self, bf.goal, 0, 0)
		end
	elseif walks then
		if pace == 0 then
			Stage.brace(self, x, y, BRACE[sheet.role] or 1)
		end
	elseif pace ~= 0 then
		Stage.go(self, x, y, gx, gy, abs(pace), dt, world)
	else
		Stage.halt(self, x, y, world)
	end
end

function on_event(self, name, source)
	if name == "eliminated" then
		-- It is leaving play, so nobody can aim at it any more.
		if game.get(self, bf.born) > 0 then
			local sheet = Stage.sheet(game.get(self, bf.sheet))
			game.emit_with("encounter_down", { who = self, fighter = sheet.id, role = sheet.role })
		end
		-- What it holds would stay behind in the air.
		if game.kept(holds_key(self)) and game.setting(self, "when_out", "health") ~= "stay" then
			game.keep(holds_key(self), nil)
			for _, id in ipairs(Stage.parts(self, true)) do
				local part = game.find(id)
				if part then
					game.despawn(part)
				end
			end
		end
	elseif name == "damaged" then
		-- It remembers who struck it last, in case it can't see them.
		local s = Stage.recall(self)
		if s and source and source ~= self and s.by ~= source then
			s.by = source
			Stage.remember(self, s)
		end
	elseif name == "boss_fighter_break" or name == "boss_fighter_wake" then
		-- Another script asks: a parry that opens it up, or an alarm.
		local s = Stage.recall(self)
		if not s then
			return
		end
		local now, rate = game.tick(), game.tick_rate()
		if name == "boss_fighter_wake" then
			s.seen = now
		elseif s.mode ~= IDLE and s.mode ~= DOWN then
			local sheet = Stage.sheet(game.get(self, bf.sheet))
			local data = game.event_data()
			local seconds = type(data) == "table" and tonumber(data.seconds) or sheet.stagger
			s.mode, s.from, s.till = DOWN, now, now + max(1, Rules.ticks(max(0, min(20, seconds)), rate))
			s.stance, s.hurt, s.attack, s.asked = sheet.stance, s.till, 0, s.till
			local world = Stage.world()
			broken(self, s, sheet, world)
			local x, y = Stage.place(self, world)
			Stage.halt(self, x, y, world)
			game.set(self, bf.mode, DOWN)
			game.set(self, bf.when, s.from, s.till)
			game.set(self, bf.stance, 0)
			game.set(self, bf.pace, 0)
			game.set(self, bf.locks, 0)
		end
		Stage.remember(self, s)
	end
end

---------------------------------------------------------------------------
-- Its plain body in a flat game
---------------------------------------------------------------------------

-- The object itself is one plain box, so what makes it somebody is drawn over
-- it: each piece a shape, how far across and up from its middle, how wide and
-- tall, all in parts of the box's own size, and its colour. `front` goes round
-- to the side it looks to, and is written for one that looks left.
local BODIES = {
	giant = {
		{ "box", 0, 0.14, 0.86, 0.4, 0.35, 0.38, 0.44 }, { "box", -0.5, 0.2, 0.26, 0.28, 0.43, 0.46, 0.53 },
		{ "box", 0.5, 0.2, 0.26, 0.28, 0.43, 0.46, 0.53 }, { "box", 0, 0.5, 0.36, 0.24, 0.43, 0.46, 0.53 },
		{ "box", 0, -0.1, 1, 0.07, 0.2, 0.22, 0.27 }, { "box", 0, -0.37, 0.1, 0.26, 0.14, 0.16, 0.2 },
		front = { { "box", -0.04, 0.5, 0.27, 0.045, 1, 0.69, 0.29 } },
	},
	beast = {
		{ "box", 0, 0.5, 0.62, 0.12, 0.79, 0.71, 0.54 }, { "box", 0, -0.38, 0.4, 0.24, 0.16, 0.1, 0.08 },
		front = {
			{ "box", 0.56, 0.14, 0.22, 0.1, 0.29, 0.18, 0.15 }, { "sphere", -0.44, 0.14, 0.44, 0.62, 0.48, 0.32, 0.25 },
			{ "box", -0.64, 0, 0.22, 0.24, 0.29, 0.18, 0.15 }, { "sphere", -0.5, 0.24, 0.08, 0.12, 1, 0.83, 0.3 },
		},
	},
	robed = {
		{ "box", 0, -0.46, 1.2, 0.09, 0.36, 0.27, 0.5 }, { "box", 0, -0.04, 1, 0.05, 0.72, 0.6, 0.39 },
		{ "sphere", 0, 0.38, 0.86, 0.46, 0.16, 0.12, 0.24 },
		front = {
			{ "sphere", -0.18, 0.38, 0.13, 0.07, 1, 0.54, 0.24 }, { "sphere", 0.1, 0.38, 0.13, 0.07, 1, 0.54, 0.24 },
			{ "box", -0.68, 0.02, 0.07, 1.06, 0.72, 0.6, 0.39 }, { "sphere", -0.68, 0.58, 0.28, 0.155, 1, 0.54, 0.24 },
		},
	},
	engine = {
		{ "box", 0, -0.43, 1.14, 0.17, 0.18, 0.21, 0.23 }, { "box", -0.48, 0, 0.12, 0.66, 0.69, 0.47, 0.18 },
		{ "box", 0.48, 0, 0.12, 0.66, 0.69, 0.47, 0.18 }, { "sphere", 0, 0.26, 0.84, 0.84, 0.37, 0.44, 0.47 },
		front = { { "sphere", -0.06, 0.26, 0.44, 0.44, 0.15, 0.2, 0.23 }, { "sphere", -0.08, 0.26, 0.3, 0.3, 0.44, 0.89, 1 } },
	},
	knight = {
		{ "box", 0, 0.1, 0.96, 0.32, 0.55, 0.58, 0.65 }, { "box", 0, -0.24, 0.46, 0.4, 0.7, 0.16, 0.23 },
		{ "box", 0, 0.6, 0.5, 0.09, 0.7, 0.16, 0.23 }, { "box", 0, 0.42, 0.56, 0.28, 0.64, 0.68, 0.74 },
		front = {
			{ "box", -0.05, 0.43, 0.42, 0.04, 0.56, 0.89, 1 }, { "box", -0.72, 0.16, 0.1, 0.86, 0.87, 0.91, 0.95 },
			{ "box", -0.72, -0.24, 0.42, 0.05, 0.69, 0.47, 0.18 },
		},
	},
	soldier = {
		{ "box", 0, 0.08, 0.94, 0.32, 0.48, 0.43, 0.37 }, { "sphere", 0, 0.42, 0.6, 0.32, 0.63, 0.56, 0.49 },
		front = {
			{ "box", -0.06, 0.42, 0.4, 0.045, 1, 0.48, 0.29 }, { "sphere", 0.44, 0, 0.56, 0.3, 0.42, 0.29, 0.21 },
			{ "box", -0.68, 0.1, 0.09, 1.1, 0.78, 0.8, 0.82 },
		},
	},
	archer = {
		{ "box", 0, 0.06, 0.92, 0.32, 0.37, 0.45, 0.31 }, { "sphere", 0, 0.42, 0.7, 0.36, 0.27, 0.33, 0.24 },
		front = {
			{ "box", 0.42, 0.16, 0.2, 0.46, 0.54, 0.42, 0.25 }, { "box", -0.06, 0.41, 0.36, 0.045, 0.85, 1, 0.42 },
			{ "box", -0.7, 0.05, 0.09, 0.84, 0.54, 0.42, 0.25 }, { "box", -0.52, 0.05, 0.4, 0.035, 0.87, 0.87, 0.8 },
		},
	},
	critter = {
		{ "sphere", 0, 0.05, 1.1, 1.1, 0.48, 0.25, 0.36 },
		front = {
			{ "sphere", -0.3, 0.16, 0.22, 0.27, 1, 0.88, 0.3 }, { "sphere", 0.1, 0.16, 0.22, 0.27, 1, 0.88, 0.3 },
			{ "sphere", -0.33, 0.14, 0.09, 0.13, 0.14, 0.08, 0.1 }, { "sphere", 0.07, 0.14, 0.09, 0.13, 0.14, 0.08, 0.1 },
		},
	},
}

local function draw_body(o)
	local body = BODIES[game.setting(o, "body")]
	if not body then
		return false
	end
	local x, y = game.position(o)
	local wide, tall = game.size(o)
	local function draw(pieces, side)
		for _, p in ipairs(pieces) do
			game.show_piece(p[1], x + p[2] * wide * side, y + p[3] * tall, 0, 0, 0, 0, 1, p[4] * wide, p[5] * tall, 1, p[6], p[7], p[8])
		end
	end
	draw(body, 1)
	-- Seen from above it looks every way, so its front comes round smoothly.
	draw(body.front, max(-1, min(1, -4 * cos(game.get(o, bf.aim)))))
	return true
end

---------------------------------------------------------------------------
-- Signs over its head
---------------------------------------------------------------------------

-- A picture is drawn from what an object holds, never from what the game
-- keeps, so each one says itself whether the game is flat.
function on_show(objects, dt)
	local now, rate = game.tick(), game.tick_rate()
	local room, bodies = 10, 24
	for _, o in ipairs(objects) do
		if bodies > 0 and draw_body(o) then
			bodies = bodies - 1
		end
	end
	for _, o in ipairs(objects) do
		local mode = game.get(o, bf.mode)
		if (mode == WARN or mode == DOWN) and room > 0 then
			local cue = game.setting(o, "cue")
			local _, above = game.get(o, bf.born)
			local world = above > 0 and Stage.GROUND or Stage.TOP
			if above <= 0 then
				_, above = Stage.body(o, world)
			end
			local x, y, height = Stage.place(o, world)
			local big = max(0.7, min(2.2, above))
			local from, till = game.get(o, bf.when)
			local function draw(shape, across, up, deep, w, h, r, g, b)
				if world == Stage.GROUND then
					game.show_piece(shape, x + across, height + above + up, y + deep, 0, 0, 0, 1, w, h, w, r, g, b)
				else
					game.show_piece(shape, x + across, y + above + up, 0, 0, 0, 0, 1, w, h, 1, r, g, b)
				end
			end
			if mode == DOWN and cue ~= "none" then
				-- Dizzy: three lights go round its head.
				for i = 0, 2 do
					local a = now / rate * 4 + i * 2 * pi / 3
					local d = 0.16 * big
					draw("sphere", cos(a) * 0.38 * big, 0.22 * big + (world == Stage.GROUND and 0 or sin(a) * 0.1 * big),
						sin(a) * 0.38 * big, d, d, 1, 0.86, 0.3)
				end
				room = room - 1
			elseif mode == WARN and (cue == "sign" or (cue == "auto" and world ~= Stage.GROUND)) then
				local attack = Stage.sheet(game.get(o, bf.sheet)).attacks[(game.get(o, bf.attack))]
				local r, g, b = Stage.colour(attack and attack.colour)
				r, g, b = r or 1, g or 0.29, b or 0.18
				-- It drops in, and turns white as the strike comes.
				local pop = min(1, (now - from) / (0.12 * rate))
				local hot = till - now <= FLASH * rate
				if hot then
					r, g, b = 1, 1, 1
				end
				local up = (0.3 + 0.25 * (1 - pop) ^ 2) * big
				local w = 0.13 * big * (hot and 1.25 or 1)
				draw("box", 0, up + 0.36 * big, 0, w, 0.4 * big, r, g, b)
				draw("box", 0, up, 0, w, w, r, g, b)
				room = room - 1
			end
		end
	end
end
