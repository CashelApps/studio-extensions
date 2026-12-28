-- The arena: runs one fight in the space its object covers. It shuts the
-- gates as a player walks in, brings in each wave, sets everything up again
-- if the players fall, and opens once the fight is won.
local Stage = require(game.ReplicatedStorage["cashel-boss_fights-stage"])
local Rules = Stage.Rules
local bf, bf_fight = Stage.bf, Stage.bf_fight

local floor, sqrt, max, min, abs, pi = math.floor, math.sqrt, math.max, math.min, math.abs, math.pi
local atan2, cos, sin = math.atan2, math.cos, math.sin

local WAITING, FOUGHT, WON = 0, 1, 2
-- How many times a second it looks.
local LOOKS = 10
-- Seconds with no player left inside before it is set up again.
local EMPTY = 3

local function key(me)
	return "bf.arena." .. me
end

local function words(text)
	local list = {}
	for word in string.gmatch(text or "", "%S+") do
		list[#list + 1] = word
	end
	return list
end

-- Where something is in the arena's own space: how far across and along
-- from its middle, each as a share of the way to the edge.
local function within(me, o, world)
	local x, y, height = Stage.place(me, world)
	local ox, oy, oheight = Stage.place(o, world)
	local sx, sy, sz = game.size(me)
	local dx, dy = ox - x, oy - y
	if world == Stage.GROUND then
		if abs(oheight - height) > sy / 2 + 2.5 then
			return 9, 9, 1, 1
		end
		local _, qy, _, qw = game.rotation(me)
		local yaw = 2 * atan2(qy, qw)
		local c, s = cos(yaw), sin(yaw)
		dx, dy = c * dx - s * dy, s * dx + c * dy
		sy = sz
	end
	return dx, dy, max(0.1, sx / 2), max(0.1, sy / 2)
end

-- Whether something is inside, by at least `more` metres when that is above
-- 0, or no further than that outside it when it is below.
local function inside(me, o, more, world)
	local dx, dy, hx, hy = within(me, o, world)
	-- Side-on, everybody stands at the bottom of it, or jumps above.
	hx, hy = max(0.1, hx - more), max(0.1, hy - (world == Stage.SIDE and -2.5 or more))
	if world ~= Stage.SIDE and game.setting(me, "round") then
		return (dx / hx) ^ 2 + (dy / hy) ^ 2 <= 1
	end
	return abs(dx) <= hx and abs(dy) <= hy
end

-- The players with health left who are inside.
local function players(me, more, world)
	local x, y, z = game.position_xyz(me)
	local sx, sy, sz = game.size(me)
	local reach = sqrt(sx * sx + sy * sy + (world == Stage.GROUND and sz * sz or 0)) / 2 + 4
	local list = {}
	for _, o in ipairs(Stage.near(x, y, z, reach, "health")) do
		if game.player(o) and Stage.alive(o) and inside(me, o, more, world) then
			list[#list + 1] = o
		end
	end
	return list
end

-- The fighters that belong to it, still in the fight or not.
local function members(me)
	local all = Stage.all("bf")
	local arenas = game.get_many(all, bf.arena)
	local list = {}
	for i, o in ipairs(all) do
		if arenas[i] == me then
			list[#list + 1] = o
		end
	end
	return list
end

---------------------------------------------------------------------------
-- Gates
---------------------------------------------------------------------------

-- How far a gate that fades is put aside in a flat game, where nothing can
-- be made to stop colliding.
local ASIDE = 4000

-- Shuts a gate or opens it. One that slides goes down into the ground of a
-- 3D or side-on game and along its own length in one seen from above. One
-- that fades comes up out of the air where it stands.
local function move_gate(me, gate, place, shut, now, rate, world)
	local o = game.find(gate)
	if not o or not place then
		return
	end
	local x, y, z = place[1], place[2], place[3]
	local way = game.setting(me, "gate_way")
	local ticks = max(1, Rules.ticks(shut and 0.3 or 0.8, rate))
	local first = now <= 2
	if way == "fade" or (way == "auto" and world == Stage.TOP) then
		local flat = world ~= Stage.GROUND
		if flat and (shut or first) then
			game.set_position_xyz(o, x, shut and y or y - ASIDE, z)
			if not first then
				-- It may still be on its way to being put aside from when it last
				-- opened: this move takes that one's place.
				game.tween(o, "position", 1, "Linear", "Out", 0, 0, false, x, y, z)
			end
		end
		if not flat then
			game.set_collides(o, shut)
		end
		if first and not shut then
			game.tween(o, "transparency", 1, "Linear", "Out", 0, 0, false, 1)
			pcall(game.tween, o, "shader_parameter/shut", 1, "Linear", "Out", 0, 0, false, 0)
		else
			game.tween(o, "transparency", ticks, "Quad", "Out", 0, 0, false, shut and place[6] or 1)
			pcall(game.tween, o, "shader_parameter/shut", ticks, "Quad", "Out", 0, 0, false, shut and 1 or 0)
			if flat and not shut then
				-- Once nobody can see it any more, it is put aside.
				game.tween(o, "position", 1, "Linear", "Out", ticks, 0, false, x, y - ASIDE, z)
			end
		end
		return
	end
	if not shut then
		if world == Stage.TOP then
			if place[4] >= place[5] then
				x = x + place[4]
			else
				y = y + place[5]
			end
		else
			y = y - place[5] - 0.1
		end
	end
	if first then
		game.set_position_xyz(o, x, y, z)
	else
		game.tween(o, "position", ticks, shut and "Quad" or "Sine", shut and "In" or "InOut", 0, 0, false, x, y, z)
	end
end

local function move_gates(me, kept, shut, now, rate, world)
	for _, gate in ipairs(words(game.setting(me, "gates"))) do
		move_gate(me, gate, kept.gates[gate], shut, now, rate, world)
	end
end

---------------------------------------------------------------------------
-- Waves
---------------------------------------------------------------------------

-- Where the fighters of a wave come in: the objects named for it, or spread
-- round the edge on the side away from the players.
local function spots(me, count, world)
	local list = {}
	local named = {}
	for _, id in ipairs(words(game.setting(me, "spots"))) do
		local o = game.find(id)
		if o then
			named[#named + 1] = o
		end
	end
	local x, y, height = Stage.place(me, world)
	local sx, sy, sz = game.size(me)
	local ground = world == Stage.GROUND and height - sy / 2 or 0
	if #named > 0 then
		for i = 1, count do
			local px, py, pheight = Stage.place(named[(i - 1) % #named + 1], world)
			-- Those past the first at each spot stand beside it.
			local ring = floor((i - 1) / #named)
			local a = ring * 2.4
			list[i] = { px + cos(a) * min(ring, 1) * 1.6, py + (world ~= Stage.SIDE and sin(a) * min(ring, 1) * 1.6 or 0), pheight }
		end
		return list
	end
	if world == Stage.SIDE then
		for i = 1, count do
			local side = i % 2 == 0 and 1 or -1
			list[i] = { x + side * (sx / 2) * max(0.2, 0.8 - 0.15 * floor((i - 1) / 2)), y, 0 }
		end
		return list
	end
	local ax, ay, n = 0, 0, 0
	for _, o in ipairs(players(me, -2, world)) do
		local ox, oy = Stage.place(o, world)
		ax, ay, n = ax + ox - x, ay + oy - y, n + 1
	end
	local away = n > 0 and (ax * ax + ay * ay > 0.01) and atan2(-ay, -ax) or 0
	local hx, hy = sx / 2, (world == Stage.GROUND and sz or sy) / 2
	local yaw = 0
	if world == Stage.GROUND then
		local _, qy, _, qw = game.rotation(me)
		yaw = 2 * atan2(qy, qw)
	end
	for i = 1, count do
		local a = away + (i - (count + 1) / 2) * min(0.9, 4 / count) + yaw
		local dx, dy = cos(a) * hx * 0.72, sin(a) * hy * 0.72
		local c, s = cos(yaw), sin(yaw)
		list[i] = { x + c * dx + s * dy, y - s * dx + c * dy, ground }
	end
	return list
end

local function bring_wave(me, fight, number, world)
	local wave = fight.waves[number]
	local count = 0
	for _, part in ipairs(wave) do
		count = count + part.count
	end
	local places = spots(me, count, world)
	local i, came = 0, 0
	for _, part in ipairs(wave) do
		local sheet = Stage.sheet(part.fighter)
		for _ = 1, part.count do
			i = i + 1
			local x, y, height = places[i][1], places[i][2], places[i][3]
			local ground = Stage.floor(x, y, height, world, { me })
			if Stage.bring(x, y, ground, sheet, fight.number or 0, me, world) then
				came = came + 1
			end
		end
	end
	return came
end

---------------------------------------------------------------------------
-- The fight
---------------------------------------------------------------------------

local function tell(me, what, data)
	data.arena = me
	game.emit_with("encounter_" .. what, data, me)
end

local function over(me, fight, won, seconds)
	tell(me, "end", { won = won, seconds = seconds, fight = fight.number and fight.id or "" })
end

-- Sets it up: whose fight it is, where its gates stand, and which fighters
-- placed in the scene belong to it.
local function set_up(me, now, rate, world)
	local stage = game.get(me, bf_fight.born)
	local fight = Stage.fight(game.setting(me, "fight"))
	local kept = game.kept(key(me)) or { gates = {}, placed = {} }
	if stage == 0 then
		game.set(me, bf_fight.fight, fight.number or 0)
		game.set(me, bf_fight.waves, #fight.waves)
		for _, gate in ipairs(words(game.setting(me, "gates"))) do
			local o = game.find(gate)
			if o and not kept.gates[gate] then
				local x, y, z = game.position_xyz(o)
				local wide, tall = game.size(o)
				local _, _, _, clear = game.colour(o)
				kept.gates[gate] = { x, y, z, wide, tall, clear or 0 }
			end
		end
		game.keep(key(me), kept)
		move_gates(me, kept, false, now, rate, world)
		game.set(me, bf_fight.born, 1)
		return
	end
	-- A moment later its fighters know which fight they are of. What they hold
	-- left with those who fell, so one set up again gets it back.
	local number = fight.number or 0
	local placed = {}
	for _, o in ipairs(Stage.all("bf")) do
		if game.get(o, bf.arena) == 0 and game.get(o, bf.fight) == number and inside(me, o, -3, world) then
			game.set(o, bf.arena, me)
			local kind = game.kind(o)
			if kind then
				placed[#placed + 1] = kind
				for _, part in ipairs(Stage.parts(o)) do
					if not game.find(part) then
						pcall(game.put_back, part)
					end
				end
			end
		end
	end
	if #placed > 0 then
		kept.placed = placed
	end
	game.keep(key(me), kept)
	game.set(me, bf_fight.born, 2)
end

local function begin(me, fight, now, rate, world)
	game.set(me, bf_fight.on, FOUGHT)
	game.set(me, bf_fight.since, now)
	game.set(me, bf_fight.wave, 0)
	game.set(me, bf_fight.next, now)
	game.set(me, bf_fight.empty, 0)
	game.set(me, bf_fight.led, false)
	move_gates(me, game.kept(key(me)) or { gates = {} }, true, now, rate, world)
	tell(me, "start", { fight = fight.number and fight.id or "", name = fight.name })
end

-- Puts it back as it was before anybody walked in.
local function reset(me, now, rate, world)
	local kept = game.kept(key(me)) or { gates = {}, placed = {} }
	local mine = {}
	for _, kind in ipairs(kept.placed) do
		mine[kind] = true
	end
	for _, o in ipairs(members(me)) do
		local kind = game.kind(o)
		Stage.forget(o)
		if not (kind and mine[kind]) then
			game.despawn(o)
		end
	end
	for _, kind in ipairs(kept.placed) do
		pcall(game.put_back, kind)
	end
	move_gates(me, kept, false, now, rate, world)
	game.set(me, bf_fight.on, WAITING)
	game.set(me, bf_fight.since, now)
	game.set(me, bf_fight.wave, 0)
	game.set(me, bf_fight.left, 0)
	game.set(me, bf_fight.boss, 0)
	game.set(me, bf_fight.empty, 0)
	-- Those put back come in fresh, so it takes them on again.
	game.set(me, bf_fight.born, 1)
end

local function win(me, fight, now, rate, world)
	game.set(me, bf_fight.on, WON)
	local seconds = (now - game.get(me, bf_fight.since)) / rate
	game.set(me, bf_fight.since, now)
	game.set(me, bf_fight.left, 0)
	game.set(me, bf_fight.boss, 0)
	game.set(me, bf_fight.empty, 0)
	move_gates(me, game.kept(key(me)) or { gates = {} }, false, now, rate, world)
	if game.setting(me, "slow_finish") then
		pcall(game.set_time_scale, 0.3, 0.9)
	end
	over(me, fight, true, seconds)
end

function on_tick(self, dt)
	local now, rate = game.tick(), game.tick_rate()
	local every = max(1, floor(rate / LOOKS))
	local world = Stage.world()
	local born = game.get(self, bf_fight.born)
	if born < 2 then
		-- It takes its fighters on once they have found their own feet.
		if born == 0 or (now + self) % every == 0 then
			set_up(self, now, rate, world)
		end
		return
	end
	if (now + self) % every ~= 0 then
		return
	end
	local fight = Stage.fight(game.get(self, bf_fight.fight))
	local on, ask = game.get(self, bf_fight.on), game.get(self, bf_fight.ask)
	if ask ~= 0 then
		game.set(self, bf_fight.ask, 0)
	end
	if on == WAITING then
		local starts = game.setting(self, "starts")
		local go = ask == 1
		if game.get(self, bf_fight.empty) < 0 then
			-- It was called off with players still inside: they walk out before
			-- walking in counts again.
			starts = ""
			if not players(self, -2, world)[1] then
				game.set(self, bf_fight.empty, 0)
			end
		end
		if starts == "enter" then
			-- Far enough in that no gate shuts on them.
			go = go or players(self, 1.2, world)[1] ~= nil
		elseif starts == "at_once" then
			go = go or players(self, -2, world)[1] ~= nil
		end
		if not go then
			-- A shot from outside starts it too.
			for _, o in ipairs(members(self)) do
				go = go or (game.get(o, bf.mode) ~= Rules.IDLE and players(self, -6, world)[1] ~= nil)
			end
		end
		if go then
			begin(self, fight, now, rate, world)
		end
		return
	end
	if on == WON then
		if ask == 3 then
			-- A rematch: it is set up again, then starts.
			reset(self, now, rate, world)
			game.set(self, bf_fight.ask, 1)
		elseif game.setting(self, "again") then
			if players(self, -2, world)[1] then
				game.set(self, bf_fight.empty, 0)
			elseif game.get(self, bf_fight.empty) == 0 then
				game.set(self, bf_fight.empty, now)
			elseif now - game.get(self, bf_fight.empty) > EMPTY * rate then
				reset(self, now, rate, world)
			end
		end
		return
	end

	if ask >= 2 then
		over(self, fight, false, (now - game.get(self, bf_fight.since)) / rate)
		reset(self, now, rate, world)
		game.set(self, bf_fight.empty, -1)
		game.set(self, bf_fight.ask, ask == 3 and 1 or 0)
		return
	end
	-- Lost: nobody has been left inside for a while.
	if players(self, -2, world)[1] then
		game.set(self, bf_fight.empty, 0)
	elseif game.get(self, bf_fight.empty) == 0 then
		game.set(self, bf_fight.empty, now)
	elseif now - game.get(self, bf_fight.empty) > EMPTY * rate then
		over(self, fight, false, (now - game.get(self, bf_fight.since)) / rate)
		reset(self, now, rate, world)
		return
	end

	local left, boss, leads = 0, 0, false
	local fighters = {}
	for _, o in ipairs(members(self)) do
		if Stage.alive(o) then
			left = left + 1
			fighters[left] = o
			if boss == 0 or (not leads and game.get(o, bf.side) == 0) then
				boss = o
				leads = game.get(o, bf.side) == 0
			end
		end
	end
	if leads then
		game.set(self, bf_fight.led, true)
	end
	game.set(self, bf_fight.left, left)
	game.set(self, bf_fight.boss, boss)

	local wave, waves = game.get(self, bf_fight.wave), #fight.waves
	if fight.win == "boss" and game.get(self, bf_fight.led) and not leads then
		-- With their leader down, the rest are beaten too.
		for _, o in ipairs(fighters) do
			game.damage(o, 1000000)
		end
		win(self, fight, now, rate, world)
		return
	end
	if wave < waves then
		local next_ = game.get(self, bf_fight.next)
		if left == 0 or wave == 0 then
			if next_ == 0 then
				game.set(self, bf_fight.next, now + max(1, Rules.ticks(fight.between, rate)))
			elseif now >= next_ then
				wave = wave + 1
				game.set(self, bf_fight.wave, wave)
				game.set(self, bf_fight.next, 0)
				-- They are in play from the next look on.
				game.set(self, bf_fight.left, bring_wave(self, fight, wave, world))
				tell(self, "wave", { wave = wave, waves = waves })
			end
		end
	elseif left == 0 and now - game.get(self, bf_fight.since) > every and game.get(self, bf_fight.next) == 0 then
		win(self, fight, now, rate, world)
	elseif game.get(self, bf_fight.next) ~= 0 then
		game.set(self, bf_fight.next, 0)
	end
end

function on_event(self, name, source)
	local on = game.get(self, bf_fight.on)
	if name == "boss_arena_go" and on == WAITING then
		game.set(self, bf_fight.ask, 1)
	elseif name == "boss_arena_stop" and on == FOUGHT then
		game.set(self, bf_fight.ask, 2)
	elseif name == "boss_arena_again" then
		game.set(self, bf_fight.ask, on == WAITING and 1 or 3)
	end
end
