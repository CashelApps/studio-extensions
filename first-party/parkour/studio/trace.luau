-- Plays the moves in a little world of boxes, with the game's own rules, so
-- the popup can draw exactly what a character will do and the saved cases in
-- `portable/moves.json` can hold another engine to it. Nothing here needs a
-- game: a world is a list of boxes `{x0, y0, z0, x1, y1, z1}`, lines and
-- hooks.
local Moves = require("game/moves")

local Trace = {}
local sqrt, abs, min, max = math.sqrt, math.abs, math.min, math.max
Trace.DT = 1 / 60

local World = {}
World.__index = World

-- The first box from x, y, z along dx, dy, dz, each grown by ex, ey, ez.
function World:cast(x, y, z, dx, dy, dz, reach, ex, ey, ez)
	local long = sqrt(dx * dx + dy * dy + dz * dz)
	if long < 1e-9 then
		return nil
	end
	local p, d, e = { x, y, z }, { dx / long, dy / long, dz / long }, { ex or 0, ey or 0, ez or 0 }
	local best, which, axis, side
	for i, b in self.boxes do
		local t0, t1, near, sign, clear = 0, reach, nil, 0, false
		for a = 1, 3 do
			local low, high = b[a] - e[a], b[a + 3] + e[a]
			if abs(d[a]) < 1e-9 then
				if p[a] <= low or p[a] >= high then
					clear = true
					break
				end
			else
				local ta, tb, s = (low - p[a]) / d[a], (high - p[a]) / d[a], -1
				if ta > tb then
					ta, tb, s = tb, ta, 1
				end
				if ta > t0 then
					t0, near, sign = ta, a, s
				end
				t1 = min(t1, tb)
				if t0 > t1 then
					clear = true
					break
				end
			end
		end
		if not clear and (not best or t0 < best) then
			best, which, axis, side = t0, i, near, sign
		end
	end
	if not best then
		return nil
	end
	return which, p[1] + d[1] * best, p[2] + d[2] * best, p[3] + d[3] * best,
		if axis == 1 then side else 0, if axis == 2 then side else 0, if axis == 3 then side else 0, best
end

function World:solid(x, y, z, tall)
	local r = self.wide
	for _, b in self.boxes do
		if x + r > b[1] + 1e-4 and x - r < b[4] - 1e-4 and y + tall > b[2] + 1e-4 and y < b[5] - 1e-4
			and z + r > b[3] + 1e-4 and z - r < b[6] - 1e-4 then
			return true
		end
	end
	return false
end

-- What the rules ask of a world.
function World:ray(x, y, z, dx, dy, dz, reach)
	return self:cast(x, y, z, dx, dy, dz, reach)
end
function World:sweep(x, y, z, dx, dz, reach, tall, wide)
	return self:cast(x, y + tall / 2, z, dx, 0, dz, reach, 0.02 + wide * abs(dz), tall / 2, 0.02 + wide * abs(dx))
end
function World:line(kind, x, y, z, reach, skip)
	local best, near
	for i, l in self.lines do
		if l.kind == kind and i ~= skip then
			local ux, uy, uz, long = Moves.unit(l[4] - l[1], l[5] - l[2], l[6] - l[3])
			local a = max(0, min(long, (x - l[1]) * ux + (y - l[2]) * uy + (z - l[3]) * uz))
			local far = sqrt((l[1] + ux * a - x) ^ 2 + (l[2] + uy * a - y) ^ 2 + (l[3] + uz * a - z) ^ 2)
			if far < reach and (not best or far < near) then
				best, near = i, far
			end
		end
	end
	local l = best and self.lines[best]
	if not l then
		return nil
	end
	return best, l[1], l[2], l[3], l[4], l[5], l[6], l.speed, l.one_way
end
function World:hook(reach)
	local h = self.hooks[1]
	if not h then
		return nil
	end
	return 1, h[1], h[2], h[3]
end
function World:slip()
	return 1
end
function World:spare()
	return true
end
function World:place()
	return nil
end

function Trace.world(boxes, lines, hooks)
	return setmetatable({ boxes = boxes or {}, lines = lines or {}, hooks = hooks or {}, wide = 0.35 }, World)
end

-- A character at x, y, z: `t` its tuned numbers and `me` its body, as
-- `Moves.tuned` takes it.
function Trace.runner(world, t, me, x, y, z)
	world.wide = me.wide or 0.35 * me.tall / 1.8
	return {
		world = world, t = t, me = me, state = Moves.fresh(), tick = 0, told = {},
		b = {
			x = x, y = y, z = z, vx = 0, vy = 0, vz = 0, grounded = world:solid(x, y - 0.02, z, me.tall),
			tall = me.tall, wide = world.wide, low = me.tall * 0.6, step = 0.3 * me.tall / 1.8,
		},
	}
end

-- One step of the game: the walker moves the body, then the rules decide
-- how the next one goes, as a game's own order has it.
function Trace.step(r, want)
	local b, me, world, dt = r.b, r.me, r.world, Trace.DT
	if want.jump then
		r.jumped = r.tick
	end
	local w = {
		x = want.x or 0, z = want.z or 0, looks = true,
		jump = want.jump, early = if r.jumped then (r.tick - r.jumped) * dt else nil,
		slide = want.slide, slide_held = want.slide_held or want.slide,
		grapple = want.grapple, grapple_held = want.grapple_held or want.grapple,
		dash = want.dash,
	}
	local go = r.go
	local vx, vy, vz
	if go then
		vx, vy, vz = go.x, go.y, go.z
	else
		local grip = (if b.grounded then 40 else 12) * dt * me.run / 7
		local ex, ez = w.x * me.run - b.vx, w.z * me.run - b.vz
		local off = sqrt(ex * ex + ez * ez)
		if off > grip then
			ex, ez = ex / off * grip, ez / off * grip
		end
		vx, vz = b.vx + ex, b.vz + ez
		vy = if not b.grounded then b.vy - me.gravity * dt
			elseif w.jump then sqrt(2 * me.gravity * me.jump)
			else 0
	end
	local tall = if go and go.low then b.low else b.tall
	local function move(axis, by)
		if by == 0 then
			return 0
		end
		local nx = b.x + (if axis == 1 then by else 0)
		local ny = b.y + (if axis == 2 then by else 0)
		local nz = b.z + (if axis == 3 then by else 0)
		if not world:solid(nx, ny, nz, tall) then
			b.x, b.y, b.z = nx, ny, nz
			return by
		end
		if axis ~= 2 and b.grounded then
			for up = 0.05, b.step, 0.05 do
				if not world:solid(nx, ny + up, nz, tall) then
					b.x, b.y, b.z = nx, ny + up, nz
					return by
				end
			end
		end
		local low, high = 0, 1
		for _ = 1, 10 do
			local k = (low + high) / 2
			if world:solid(b.x + (nx - b.x) * k, b.y + (ny - b.y) * k, b.z + (nz - b.z) * k, tall) then
				high = k
			else
				low = k
			end
		end
		b.x, b.y, b.z = b.x + (nx - b.x) * low, b.y + (ny - b.y) * low, b.z + (nz - b.z) * low
		return by * low
	end
	local my, mx, mz = move(2, vy * dt), move(1, vx * dt), move(3, vz * dt)
	b.vx, b.vz = mx / dt, mz / dt
	b.vy = if my ~= vy * dt and vy < 0 then 0 else my / dt
	local on = world:solid(b.x, b.y - 0.02, b.z, tall)
	if not on and b.grounded and vy <= 0 then
		for down = 0.02, 0.2, 0.02 do
			if world:solid(b.x, b.y - down, b.z, tall) then
				b.y -= down - 0.02
				on = true
				break
			end
		end
	end
	b.grounded = on and vy <= 0.001
	r.tick += 1
	local told
	r.go, told = Moves.step(r.state, b, w, world, r.t, r.tick * dt, dt)
	for _, one in told or {} do
		table.insert(r.told, { tick = r.tick, name = one.name, value = one.value })
	end
	return r.state.doing
end

-- Runs a character for `steps` with what `want(i, r)` asks, and answers its
-- path: where its feet were after each step, what it was doing and how fast.
function Trace.run(r, steps, want)
	local path = {}
	for i = 1, steps do
		local asked, stop = want(i, r)
		if stop then
			break
		end
		local doing = Trace.step(r, asked)
		local b = r.b
		path[i] = { b.x, b.y, b.z, doing, sqrt(b.vx * b.vx + b.vz * b.vz), b.vy }
	end
	return path
end

-- Plays one saved case, as `portable/moves.json` writes it: a character, a
-- world of boxes, lines and hooks, and the keys held when. Answers where it
-- is every fifth step and everything the rules told, to hold beside what the
-- case expects.
function Trace.replay(case)
	local own = case.settings or {}
	local style = Moves.styles[own.style or "arcade"]
	local t = Moves.tuned(function(key)
		local v = own[key]
		if v == nil then
			v = style[key]
		end
		return v
	end, case.me)
	local lines = {}
	for i, l in case.lines or {} do
		lines[i] = { l.from[1], l.from[2], l.from[3], l.to[1], l.to[2], l.to[3], kind = l.kind, speed = l.speed, one_way = l.one_way }
	end
	local at = case.at
	local r = Trace.runner(Trace.world(case.boxes, lines, case.hooks), t, case.me, at[1], at[2], at[3])
	local path = {}
	for i = 1, case.steps do
		local want = {}
		for _, one in case.puts or {} do
			if one.step == i then
				r.b.x, r.b.y, r.b.z = one.at[1], one.at[2], one.at[3]
			end
		end
		for _, k in case.keys do
			if i >= k.from and i < k.to then
				local key, first = k.key, i == k.from
				if key == "ahead" then
					want.z = -1
				elseif key == "back" then
					want.z = 1
				elseif key == "left" then
					want.x = -1
				elseif key == "right" then
					want.x = 1
				elseif first then
					want[key] = true
				end
				want[`{key}_held`] = true
			end
		end
		local x, z = want.x or 0, want.z or 0
		if x ~= 0 and z ~= 0 then
			want.x, want.z = x * sqrt(0.5), z * sqrt(0.5)
		end
		local doing = Trace.step(r, want)
		if i % 5 == 0 then
			local b = r.b
			table.insert(path, { b.x, b.y, b.z, doing })
		end
	end
	return path, r.told
end

-- How far a wall beside a gap carries a character: from the edge it jumps
-- from to where its feet are back at that edge's height. With `kick` it
-- jumps off the wall as its run comes to an end, and the second answer is
-- how far along that is.
function Trace.past_wall(t, me, kick)
	local wide = me.wide or 0.35 * me.tall / 1.8
	local face = wide + 0.1 * t.size
	local r = Trace.runner(
		Trace.world({ { -5, -1, 0, 5, 0, 50 }, { face, -50, -400, face + 1, 50, 5 } }), t, me, 0, 0, 0.5 * me.run)
	r.b.vz = -me.run
	local far, kicked = 0, nil
	Trace.run(r, 900, function(_, one)
		local b, s = one.b, one.state
		if b.z < 0 and b.y <= 0 then
			return nil, true
		end
		far = -b.z
		local off = kick and not kicked and s.doing == "wall_run"
			and one.tick * Trace.DT - s.since >= 0.85 * t.wall_time
		if off then
			kicked = far
		end
		return { z = -1, jump = off or (b.grounded and b.z < 0.45 * t.size) }
	end)
	return far, kicked
end

-- How far past a gap `gap` wide a pull throws a character that has built
-- all its flow, when the hook hangs `high` over the far edge.
function Trace.thrown(t, me, gap, high)
	local r = Trace.runner(
		Trace.world({ { -5, -1, 0, 5, 0, 50 }, { -5, -1, -gap - 400, 5, 0, -gap } }, {}, { { 0, high, -gap } }),
		t, me, 0, 0, 0.5 * me.run)
	r.b.vz, r.state.flow, r.state.flowed_at = -me.run, 1, 0
	local held = false
	Trace.run(r, 900, function(_, one)
		local b = one.b
		if b.z < -gap and b.grounded then
			return nil, true
		end
		local jump = b.grounded and b.z < 0.45 * t.size
		local throw = not held and not b.grounded and b.z < -0.1 * me.run
		held = held or throw
		return { z = -1, jump = jump, grapple = throw, grapple_held = held }
	end)
	return -r.b.z - gap
end

return Trace
