-- The danger mark: a shape on the ground that fills up, then strikes who
-- stands in it. A fighter lays them as it attacks; on an object of its own
-- it is a trap that warns, strikes and rests by its settings.
local Stage = require(game.ReplicatedStorage["cashel-boss_fights-stage"])
local Rules = Stage.Rules
local bf, bf_mark = Stage.bf, Stage.bf_mark

local floor, ceil, sqrt, max, min, pi = math.floor, math.ceil, math.sqrt, math.max, math.min, math.pi
local sin, cos, tan, abs = math.sin, math.cos, math.tan, math.abs

local FORM = Stage.FORM
local LOOK = { clean = 0, runes = 1, stripes = 2, pixels = 3 }
local WHO = Stage.WHO

-- Seconds the flash of a strike takes to fade.
local FADE = 0.35
-- As good as never, in ticks: how long a trap waits for somebody.
local NEVER = 1000000000
-- How far a body reaches past its middle, for a ball in flight.
local BODY = 0.35

local function struck_key(me)
	return "bf.hit." .. me
end

-- The number of the look its object asks for.
local function look_of(me)
	return LOOK[game.setting(me, "look")] or 0
end

local function colours(me)
	local r, g, b = Stage.unhue(game.get(me, bf_mark.hue))
	if not r then
		r, g, b = Stage.colour(game.setting(me, "colour"))
	end
	return r or 1, g or 0.29, b or 0.18
end

-- Which of its fighter's attacks a mark is of, by its place in the sheet: 0
-- for a trap's.
local function attack_of(how)
	return floor(how / 16) % 64
end

-- The middle of its shape and how far that reaches from there. A line's
-- place is its near end.
local function middle(m, x, y)
	if m.form == FORM.line or m.form == FORM.shot then
		return x + cos(m.turn) * m.length / 2, y + sin(m.turn) * m.length / 2,
			sqrt(m.length * m.length + m.width * m.width) / 2
	elseif m.form == FORM.cross then
		return x, y, sqrt(m.length * m.length + m.width * m.width / 4)
	end
	return x, y, m.outer
end

local function read(me)
	local m = { form = game.get(me, bf_mark.form), turn = game.get(me, bf_mark.turn) }
	m.outer, m.inner = game.get(me, bf_mark.size)
	m.angle, m.length = game.get(me, bf_mark.reach)
	m.width, m.tall = game.get(me, bf_mark.width)
	return m
end

-- How high the mark's own plane is above its middle at an offset from it.
local function rise(me, dx, dy)
	local x, y, z, w = game.rotation(me)
	local up = 1 - 2 * (x * x + z * z)
	if up < 0.2 then
		return 0
	end
	return -(2 * (x * y - w * z) * dx + 2 * (y * z + w * x) * dy) / up
end

-- Lays it on the ground of a 3D game, and gives how high that is. One that
-- follows somebody keeps to the plane it lies in between two looks at the
-- whole ground under it.
local function lay(me, m, x, y, ground, whole)
	local cx, cy, reach = middle(m, x, y)
	-- Just clear of the ground, and each a hair from the next, so two that
	-- cross don't flicker.
	local clear = 0.04 + (me % 8) * 0.004
	local height, nx, ny, nz
	if whole then
		height, nx, ny, nz = Stage.lay(cx, cy, ground, reach, Stage.GROUND)
	else
		local px, py, pz = game.position_xyz(me)
		local qx, qy, qz, qw = game.rotation(me)
		height = py - clear + rise(me, cx - px, cy - pz)
		nx, ny, nz = 2 * (qx * qy - qw * qz), 1 - 2 * (qx * qx + qz * qz), 2 * (qy * qz + qw * qx)
	end
	game.set_position_xyz(me, cx, height + clear, cy)
	game.set_rotation(me, Stage.lying(nx, ny, nz, m.turn))
	return height
end

-- Shows it in a 3D game: its size, its shape and its colour, filling up
-- until it strikes.
local function appear(me, m, ticks)
	local w, h
	if m.form == FORM.line or m.form == FORM.shot then
		w, h = m.length, m.width
	elseif m.form == FORM.cross then
		w, h = m.length * 2, m.length * 2
	else
		w, h = m.outer * 2, m.outer * 2
	end
	w, h = w + 0.3, h + 0.3
	game.set_size(me, w, 1, h)
	local r, g, b = colours(me)
	-- The shader works in light, so the colour's curve comes off here.
	game.set_shader_parameter(me, "form", m.form + look_of(me) * 8, m.outer, m.inner, m.angle * pi / 180)
	game.set_shader_parameter(me, "area", w, h, m.length, m.width)
	game.set_shader_parameter(me, "tint", r ^ 2.2, g ^ 2.2, b ^ 2.2, 1)
	game.set_shader_parameter(me, "fill", 0)
	game.tween(me, "shader_parameter/fill", max(1, ticks), "Linear", "In", 0, 0, false, 1)
end

-- Whether the fighter that laid it is still at that same attack.
local function still_on(by, began)
	if not Stage.alive(by) or not Stage.has(by, "bf") then
		return false
	end
	local mode = game.get(by, bf.mode)
	local _, now = game.get(by, bf.turns)
	return (mode == Rules.WARN or mode == Rules.STRIKE) and now == began
end

-- Strikes everybody in it who has not been struck by it yet.
local function land(me, m, x, y, ground, by, how, world)
	local cx, cy, reach = middle(m, x, y)
	local shape = Stage.SHAPE[m.form]
	local damage, push = game.get(me, bf_mark.hit)
	local who = WHO[how % 4]
	local from = by ~= 0 and by or me
	local struck = game.kept(struck_key(me)) or {}
	local more = false
	local over = world == Stage.GROUND and sqrt(reach * reach + max(3, m.tall) ^ 2) or reach
	for _, o in ipairs(Stage.foes(from, who, cx, cy, ground, over + 1, world, game.get(me, bf_mark.team))) do
		local before = false
		for _, id in ipairs(struck) do
			before = before or id == o
		end
		if not before then
			local ox, oy, height = Stage.place(o, world)
			local inside = Rules.inside(shape, m.outer, m.inner, m.angle, m.length, m.width, m.turn, ox - x, oy - y, 0)
			if inside and world == Stage.GROUND then
				local under, above = Stage.body(o, world)
				local floor_ = ground + rise(me, ox - cx, oy - cy)
				inside = height - under <= floor_ + m.tall and height + above >= floor_ - 0.5
			end
			if inside then
				struck[#struck + 1] = o
				more = true
				Stage.hit(o, damage, by, push, x, y, world)
			end
		end
	end
	if more then
		game.keep(struck_key(me), struck)
	end
end

-- Sends off a shot's ball from its near end, at the height of its target.
local function launch(me, m, x, y, ground, by, aims, how, now, rate, world)
	local kind = by ~= 0 and Stage.has(by, "bf") and game.setting(by, "shot", Stage.FIGHTER) or ""
	if kind == nil or kind == "" then
		kind = Stage.BALL
	end
	local speed = max(0.2, (game.get(me, bf_mark.pace)))
	local damage, push = game.get(me, bf_mark.hit)
	local height, climb = ground + 1.1, 0
	if world == Stage.GROUND and aims ~= 0 and game.exists(aims) then
		local tx, ty, theight = Stage.place(aims, world)
		local gap = sqrt((tx - x) ^ 2 + (ty - y) ^ 2)
		if gap > 1 then
			climb = max(-0.6, min(0.6, (theight - height) / gap)) * speed
		end
	end
	Stage.mark(kind, {
		form = FORM.ball, outer = m.width / 2, inner = 0, angle = 0, length = m.length, width = m.width, tall = m.tall,
		x = x + cos(m.turn) * 0.6, y = y + sin(m.turn) * 0.6, height = world == Stage.GROUND and height or 0,
		turn = m.turn, show = now, strike = now, lock = now, over = now + ceil(m.length / speed * rate),
		by = by, aims = 0, side = how % 4, began = 0, attack = attack_of(how), follow = 0, ox = climb, oy = 0,
		damage = damage, push = push, speed = speed, hue = game.get(me, bf_mark.hue), team = game.get(me, bf_mark.team),
	}, world)
end

-- What an attack asks to see where it strikes: a copy of an object the game
-- has, such as its own explosion.
local function effect(by, how, x, y, ground, world)
	if by == 0 or not game.exists(by) or not Stage.has(by, "bf") then
		return
	end
	local attack = Stage.sheet(game.get(by, bf.sheet)).attacks[attack_of(how)]
	if attack and attack.effect ~= "" then
		local px, py, pz = Stage.point(x, y, ground, world)
		pcall(game.spawn_xyz, attack.effect, px, py, pz)
	end
end

local function gone(me)
	game.keep(struck_key(me), nil)
	game.despawn(me)
end

---------------------------------------------------------------------------
-- A ball in flight
---------------------------------------------------------------------------

local function fly(me, dt)
	local now = game.tick()
	local _, over = game.get(me, bf_mark.ends)
	if now >= over then
		gone(me)
		return
	end
	local world = Stage.world()
	local radius = game.get(me, bf_mark.size)
	local turn = game.get(me, bf_mark.turn)
	local speed = game.get(me, bf_mark.pace)
	local climb = game.get(me, bf_mark.keep)
	local how, by = game.get(me, bf_mark.how), game.get(me, bf_mark.by)
	local x, y, height = Stage.place(me, world)
	local nx, ny, nheight = x + cos(turn) * speed * dt, y + sin(turn) * speed * dt, height + climb * dt
	local _, stage = game.get(me, bf_mark.place)
	if stage == 0 then
		if world == Stage.GROUND then
			local r, g, b = colours(me)
			pcall(game.set_colour, me, r, g, b)
			pcall(game.set_glow, me, 2.5, r, g, b)
		end
		game.set(me, bf_mark.place, 0, 1)
	end
	-- It flies through its own side, and bursts on a wall or whom it hits.
	local from = by ~= 0 and by or me
	local damage, push = game.get(me, bf_mark.hit)
	for _, o in ipairs(Stage.foes(from, WHO[how % 4], nx, ny, nheight, radius + 3, world, game.get(me, bf_mark.team))) do
		local ox, oy, oheight = Stage.place(o, world)
		local under, above = Stage.body(o, world)
		-- The nearest it comes on this tick's way.
		local wx, wy = nx - x, ny - y
		local t = max(0, min(1, ((ox - x) * wx + (oy - y) * wy) / max(1e-6, wx * wx + wy * wy)))
		local off = sqrt((x + wx * t - ox) ^ 2 + (y + wy * t - oy) ^ 2)
		if off <= radius + BODY
			and (world ~= Stage.GROUND or (nheight + radius >= oheight - under and nheight - radius <= oheight + above))
		then
			Stage.hit(o, damage, by, push, x - cos(turn), y - sin(turn), world)
			effect(by, how, nx, ny, nheight, world)
			gone(me)
			return
		end
	end
	if Stage.blocked(me, x, y, height, nx, ny, nheight, world) then
		effect(by, how, nx, ny, nheight, world)
		gone(me)
		return
	end
	local px, py, pz = Stage.point(nx, ny, nheight, world)
	game.set_position_xyz(me, px, py, pz)
end

---------------------------------------------------------------------------
-- A trap
---------------------------------------------------------------------------

-- Readies a trap for its next strike, from its settings.
local function arm(me, now, rate, first, world)
	local function n(name)
		return game.setting(me, name)
	end
	local form = FORM[n("shape")]
	game.set(me, bf_mark.form, form)
	game.set(me, bf_mark.size, n("radius"), form == FORM.ring and min(n("inner"), n("radius") - 0.05) or 0)
	game.set(me, bf_mark.reach, n("angle"), n("length"))
	game.set(me, bf_mark.width, n("width"), n("tall"))
	game.set(me, bf_mark.hit, n("damage"), n("push"))
	game.set(me, bf_mark.how, (Stage.WHOM[n("hurts")] or 0) + Stage.flat(world))
	game.set(me, bf_mark.hue, 0)
	game.set(me, bf_mark.team, Stage.team(me))
	if first then
		-- It lies where its object stands and points along that object's red
		-- arrow, turned by its setting.
		local x, y, height = Stage.place(me, world)
		local turn = n("turn") * pi / 180
		if world == Stage.GROUND then
			local qx, qy, qz, qw = game.rotation(me)
			turn = turn + math.atan2(2 * (qx * qz - qw * qy), 1 - 2 * (qy * qy + qz * qz))
		end
		if form == FORM.line then
			-- A line lies across it: its near end is half of it back.
			x, y = x - cos(turn) * n("length") / 2, y - sin(turn) * n("length") / 2
		end
		game.set(me, bf_mark.turn, turn)
		game.set(me, bf_mark.keep, x, y)
		game.set(me, bf_mark.place, height, 0)
	else
		game.set(me, bf_mark.place, (game.get(me, bf_mark.place)), 0)
	end
	local wait = Rules.ticks(first and n("wait") or n("rest"), rate)
	local warn = max(1, Rules.ticks(n("warn"), rate))
	local starts = n("starts")
	if starts ~= "always" then
		-- Nobody has set it off yet: it waits past any fight, on top of its
		-- rest.
		wait = NEVER + (first and 0 or wait)
	end
	local show = now + wait
	local strike = show + warn
	game.set(me, bf_mark.when, show, strike)
	game.set(me, bf_mark.ends, show, strike + max(1, Rules.ticks(n("strike"), rate)))
end

local function set_off(me, now, rate)
	local show = game.get(me, bf_mark.when)
	if show <= now then
		return
	end
	local strike = now + max(1, Rules.ticks(game.setting(me, "warn"), rate))
	game.set(me, bf_mark.when, now, strike)
	game.set(me, bf_mark.ends, now, strike + max(1, Rules.ticks(game.setting(me, "strike"), rate)))
end

---------------------------------------------------------------------------
-- Every tick
---------------------------------------------------------------------------

function on_tick(self, dt)
	local form = game.get(self, bf_mark.form)
	if form == FORM.ball then
		fly(self, dt)
		return
	end
	local now, rate = game.tick(), game.tick_rate()
	local world = Stage.world()
	if form == 0 then
		arm(self, now, rate, true, world)
		-- What it looks like in the editor isn't what it looks like in play.
		if world == Stage.GROUND then
			game.set_size(self, 0.001, 0.001, 0.001)
		else
			game.set_size(self, 0.001, 0.001)
		end
		return
	end
	local by, how = game.get(self, bf_mark.by), game.get(self, bf_mark.how)
	local _, began = game.get(self, bf_mark.pace)
	-- One a fighter laid has the tick its attack began; a trap has none.
	local trap = by == 0 and began == 0
	local show, strike = game.get(self, bf_mark.when)
	local ground, stage = game.get(self, bf_mark.place)
	if now < show then
		if trap and (now + self) % 6 == 0 and game.setting(self, "starts") == "near" then
			local m = read(self)
			local x, y = game.get(self, bf_mark.keep)
			local cx, cy, reach = middle(m, x, y)
			local left = show - now
			if left > NEVER / 2 and left <= NEVER and Stage.foes(self, WHO[how % 4], cx, cy, ground, reach, world)[1] then
				set_off(self, now, rate)
			end
		end
		return
	end
	local lock, over = game.get(self, bf_mark.ends)
	-- One that a script warned of with `Encounter.warn` is of no attack, so
	-- nothing its fighter does stops it.
	if attack_of(how) > 0 and stage < 2 and now <= strike and not still_on(by, began) then
		-- Its fighter fell, or was stopped: the attack is off.
		gone(self)
		return
	end
	local m = read(self)
	local x, y
	if trap then
		x, y = game.get(self, bf_mark.keep)
	else
		x, y = Stage.place(self, world)
		if world == Stage.GROUND and stage > 0 and (form == FORM.line or form == FORM.shot) then
			-- Its object stands at the middle of the line.
			x, y = x - cos(m.turn) * m.length / 2, y - sin(m.turn) * m.length / 2
		end
	end

	local follow = floor(how / 4) % 4
	local moved = false
	if not trap and follow ~= 0 and now <= lock then
		local ox, oy = game.get(self, bf_mark.keep)
		if follow == 1 then
			local aims = game.get(self, bf_mark.aims)
			if aims ~= 0 and game.exists(aims) then
				local tx, ty, height = Stage.place(aims, world)
				x, y, moved = tx + ox, ty + oy, true
				if world == Stage.GROUND then
					ground = height - Stage.body(aims, world)
				end
			end
		elseif game.exists(by) then
			local bx, by_, height = Stage.place(by, world)
			local aim = game.get(by, bf.aim) + oy
			x, y, moved = bx + cos(aim) * ox, by_ + sin(aim) * ox, true
			if world == Stage.GROUND then
				ground = height - Stage.body(by, world)
			end
			m.turn = Stage.turned(aim)
			game.set(self, bf_mark.turn, m.turn)
		end
	end

	if world == Stage.GROUND then
		if stage == 0 or moved then
			local whole = stage == 0 or now == lock or (now + self) % 5 == 0
			ground = lay(self, m, x, y, ground, whole)
		end
		if stage == 0 then
			appear(self, m, strike - now)
		end
	elseif moved then
		game.set_position(self, x, y)
	end
	if stage == 0 then
		stage = 1
	end

	if now >= strike then
		if stage == 1 then
			stage = 2
			if world == Stage.GROUND then
				game.tween(self, "shader_parameter/fill", max(1, floor(FADE * rate + 0.5)), "Linear", "In", 0, 0, false, 2)
			end
			local cx, cy, reach = middle(m, x, y)
			if form == FORM.shot then
				launch(self, m, x, y, ground, by, game.get(self, bf_mark.aims), how, now, rate, world)
			else
				local damage = game.get(self, bf_mark.hit)
				if damage > 0 then
					Stage.shake(cx, cy, ground, reach + 8, min(0.6, 0.08 + reach * 0.04), 0.25, world)
				end
				effect(by, how, cx, cy, ground, world)
			end
		end
		if now < over and form ~= FORM.shot then
			land(self, m, x, y, ground, by, how, world)
		elseif now >= max(over, strike + floor(FADE * rate + 0.5)) then
			if trap then
				game.keep(struck_key(self), nil)
				if world == Stage.GROUND then
					game.set_size(self, 0.001, 0.001, 0.001)
				end
				arm(self, now, rate, false, world)
			else
				gone(self)
			end
			return
		end
	end
	game.set(self, bf_mark.place, ground, stage)
end

function on_event(self, name, source)
	if name == "boss_mark_go" and game.get(self, bf_mark.by) == 0 and game.get(self, bf_mark.form) ~= FORM.ball then
		set_off(self, game.tick(), game.tick_rate())
	end
end

---------------------------------------------------------------------------
-- Drawing in a flat game
---------------------------------------------------------------------------

-- A flat game has no ground for a plane to lie on, so each frame draws the
-- shapes from a see-through fill and a dashed edge: a circle is one disc, a
-- line one strip, and a cone or a ring is cut into strips. A frame has room
-- for 256 pieces, which the marks in play share.

local function piece(kind, x, y, turn, w, h, r, g, b)
	if kind and w > 0.004 and h > 0.004 then
		game.show_piece(kind, x, y, 0, 0, 0, sin(turn / 2), cos(turn / 2), w, h, 1, r, g, b)
	end
end

-- Whether its fill is a plain disc, and whether it takes strips.
local function is_round(m)
	return m.form == FORM.circle or m.form == FORM.cone and m.angle >= 359
end

local function is_cut(m)
	return m.form == FORM.ring or m.form == FORM.cone and m.angle < 359
end

-- Its fill, `grown` from 0 to 1 of its full size and `left` of it still
-- there as a strike fades, in at most `rows` strips.
local function fill(kinds, m, x, y, rows, grown, left, r, g, b)
	if is_round(m) then
		local across = m.outer * 2 * grown * sqrt(left)
		piece(kinds.disc, x, y, 0, across, across, r, g, b)
		return
	end
	-- A ring looks the same whichever way it's turned, so its strips lie
	-- level: their steps then sit straight on the screen, as pixel art's do.
	local turn = m.form == FORM.ring and 0 or m.turn
	local c, s = cos(turn), sin(turn)
	local function strip(along, across, w, h)
		piece(kinds.strip, x + along * c - across * s, y + along * s + across * c, turn, w, h, r, g, b)
	end
	if m.form == FORM.line or m.form == FORM.shot then
		local far = m.length * grown
		strip(far / 2, 0, far, m.width * left)
		return
	elseif m.form == FORM.cross then
		local far, half = m.length * grown, min(m.width / 2, m.length * grown)
		strip(0, 0, far * 2, half * 2 * left)
		strip(0, (far + half) / 2, half * 2 * left, far - half)
		strip(0, -(far + half) / 2, half * 2 * left, far - half)
		return
	end
	local outer, inner = m.outer * grown, 0
	if m.form == FORM.ring then
		inner, outer = m.inner, m.inner + (m.outer - m.inner) * grown
	end
	local half = m.form == FORM.cone and m.angle * pi / 360 or pi
	local side = half < pi / 2 and outer * sin(half) or outer
	-- No thinner than anybody can see.
	rows = max(3, min(rows, ceil(side * 2 / 0.12)))
	local h = side * 2 / rows
	for i = 1, rows do
		local across = -side + (i - 0.5) * h
		-- As wide as the shape is near the strip's far side, so its corners
		-- keep inside the edge.
		local far, close = abs(across) + h * 0.35, max(0, abs(across) - h * 0.35)
		local wide = sqrt(max(0, outer * outer - far * far))
		if m.form == FORM.cone then
			local slope = tan(half)
			local near = max(-wide, (slope > 0 and far or close) / slope)
			strip((near + wide) / 2, across, wide - near, h * left)
		elseif close < inner then
			local hole = sqrt(inner * inner - close * close)
			strip((hole + wide) / 2, across, wide - hole, h * left)
			strip(-(hole + wide) / 2, across, wide - hole, h * left)
		else
			strip(0, across, wide * 2, h * left)
		end
	end
end

-- A dashed round edge, turning slowly.
local function round_edge(m, x, y, radius, from, to, dashes, thin, spin, r, g, b)
	local step = (to - from) / dashes
	for i = 1, dashes do
		local a = from + (i - 0.5) * step + spin
		piece("box", x + cos(a) * radius, y + sin(a) * radius, a + pi / 2, step * radius * 0.62, thin, r, g, b)
	end
end

local function edge(m, x, y, room, now, r, g, b)
	local c, s = cos(m.turn), sin(m.turn)
	local thin = 0.07
	local function side(ax, ay, bx, by)
		local dx, dy = bx - ax, by - ay
		piece("box", x + (ax + bx) / 2 * c - (ay + by) / 2 * s, y + (ax + bx) / 2 * s + (ay + by) / 2 * c,
			m.turn + math.atan2(dy, dx), sqrt(dx * dx + dy * dy), thin, r, g, b)
	end
	if m.form == FORM.line or m.form == FORM.shot then
		local h = m.width / 2
		side(0, h, m.length, h)
		side(0, -h, m.length, -h)
		side(0, -h, 0, h)
		side(m.length, -h, m.length, h)
	elseif m.form == FORM.cross then
		local l, h = m.length, min(m.width / 2, m.length)
		for i = -1, 1, 2 do
			side(i * h, i * h, i * l, i * h)
			side(i * h, -i * h, i * l, -i * h)
			side(i * l, -h, i * l, h)
			side(i * h, i * h, i * h, i * l)
			side(-i * h, i * h, -i * h, i * l)
			side(-h, i * l, h, i * l)
		end
	elseif m.form == FORM.cone and m.angle < 359 then
		local half = m.angle * pi / 360
		side(0, 0, m.outer * cos(half), m.outer * sin(half))
		side(0, 0, m.outer * cos(half), -m.outer * sin(half))
		local dashes = max(4, min(room, ceil(m.outer * half * 2 / 0.4)))
		round_edge(m, x, y, m.outer, m.turn - half, m.turn + half, dashes, thin, 0, r, g, b)
	else
		local spin = now * 0.006
		if m.form == FORM.ring then
			room = floor(room / 1.6)
		end
		local dashes = max(8, min(room, ceil(m.outer * 2 * pi / 0.45)))
		round_edge(m, x, y, m.outer, 0, 2 * pi, dashes, thin, spin, r, g, b)
		if m.form == FORM.ring then
			round_edge(m, x, y, m.inner, 0, 2 * pi, max(6, floor(dashes * 0.6)), thin, -spin, r, g, b)
		end
	end
end

function on_show(objects, dt)
	local world = Stage.TOP
	local now, rate = game.tick(), game.tick_rate()
	local shown = {}
	for _, o in ipairs(objects) do
		local form = game.get(o, bf_mark.form)
		if form ~= 0 and game.get(o, bf_mark.how) >= Stage.FLAT then
			local show = game.get(o, bf_mark.when)
			if now >= show then
				shown[#shown + 1] = o
			end
		end
	end
	if #shown == 0 then
		return
	end
	-- The fill is see-through, as the plugin's own two objects are; a piece
	-- of any other object comes at that object's size. A game without them
	-- shows the edges alone.
	local function has(kind)
		return pcall(game.show_piece, kind, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0) and kind
	end
	local kinds = { strip = has(Stage.MARK), disc = has(Stage.BALL) }
	-- What the edges and the plain fills leave of a frame's pieces is for the
	-- strips of the cones and the rings, laid twice: a ring's rows are in two
	-- where its hole is.
	local marks, curved = {}, 0
	for i, o in ipairs(shown) do
		marks[i] = read(o)
		curved += (is_round(marks[i]) or is_cut(marks[i])) and 1 or 0
	end
	local dashes = min(40, floor(120 / max(1, curved)))
	local left, share = 248, 0
	for _, m in ipairs(marks) do
		if is_round(m) then
			left -= dashes + 2
		elseif is_cut(m) then
			left -= dashes + 2
			share += m.form == FORM.ring and 2 + 2 * m.inner / max(m.outer, 0.1) or 2
		else
			left -= m.form == FORM.cross and 18 or 6
		end
	end
	local rows = max(3, min(80, floor(left / max(1, share))))
	for i, o in ipairs(shown) do
		local m = marks[i]
		local x, y = Stage.place(o, world)
		local r, g, b = colours(o)
		if m.form == FORM.ball then
			local d = m.outer * 2
			piece("sphere", x, y, 0, d, d, r, g, b)
			piece("sphere", x, y, 0, d * 0.55, d * 0.55, 1, 0.97, 0.88)
		else
			if game.get(o, bf_mark.by) == 0 and select(2, game.get(o, bf_mark.pace)) == 0 then
				x, y = game.get(o, bf_mark.keep)
			end
			local show, strike = game.get(o, bf_mark.when)
			if now < strike then
				local grown = max(0, min(1, (now - show) / max(1, strike - show)))
				fill(kinds, m, x, y, rows, 1, 1, r, g, b)
				if grown > 0.03 then
					fill(kinds, m, x, y, ceil(rows * grown), grown, 1, r, g, b)
				end
				-- The edge beats in the last moments.
				local hot = grown > 0.75 and floor(now / 4) % 2 == 0 and 0.45 or 0
				edge(m, x, y, dashes, now, r + (1 - r) * hot, g + (1 - g) * hot, b + (1 - b) * hot)
			else
				local fade = min(1, (now - strike) / (FADE * rate))
				local hot = max(0, 1 - fade * 2)
				fill(kinds, m, x, y, rows, 1, 1 - fade, 1, 0.5 + 0.5 * hot, 0.35 + 0.65 * hot)
				fill(kinds, m, x, y, rows, 1, 1 - fade, r + (1 - r) * hot, g + (1 - g) * hot, b + (1 - b) * hot)
			end
		end
	end
end
