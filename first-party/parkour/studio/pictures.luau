-- What the popup's drawings show: each move done by the character itself,
-- with its own size, speed and settings, in a little world made for it. A
-- drawing is `Pictures.WIDE` across and `Pictures.TALL` down, its ground at
-- `Pictures.GROUND`, and everything here answers in its units, so the page
-- draws what a player will really get and changes as a setting does.
local Moves = require("game/moves")
local Trace = require("./trace")

local Pictures = { WIDE = 640, TALL = 300, GROUND = 244, SIDE = 26, POINTS = 28 }
local min, max, sqrt, floor = math.min, math.max, math.sqrt, math.floor
local FAR = 1e5

local function round(n)
	return floor(n * 10 + 0.5) / 10
end

-- "0.45", "3.5" or "14": metres and seconds as a person says them.
local function said(n)
	if n >= 9.95 then
		return tostring(floor(n + 0.5))
	elseif n < 0.995 then
		return tostring(floor(n * 100 + 0.5) / 100)
	end
	return tostring(round(n))
end

-- "1.35" or "38.9": a setting, as its row shows it.
local function set(n)
	return tostring(if n >= 9.995 then round(n) else floor(n * 100 + 0.5) / 100)
end
Pictures.said = said

-- The way from a run's places to the drawing's: `back` is what is shown
-- behind the start and `long` and `high` how much there is to fit.
local function view(me, back, long, high)
	local s = min((Pictures.WIDE - 2 * Pictures.SIDE) / long, (Pictures.GROUND - 34) / high, 104 / me.tall)
	-- What is left over goes either side.
	local spare = (Pictures.WIDE - 2 * Pictures.SIDE - long * s) / 2
	local out = { s = s, body = s * me.tall / 100 }
	return out,
		function(along)
			return round(Pictures.SIDE + spare + (along + back) * s)
		end,
		function(up)
			return round(Pictures.GROUND - up * s)
		end
end

-- Writes the path from step `a` to step `b` as `POINTS` points.
local function trail(out, name, path, a, b, px, py)
	local n = Pictures.POINTS
	for i = 1, n do
		local at = path[max(1, min(#path, floor(a + (b - a) * (i - 1) / (n - 1) + 0.5)))]
		out[`{name}x{i}`], out[`{name}y{i}`] = px(-at[3]), py(at[2])
	end
end

-- Stands figure `n` where the body was at step `i`.
local function stand(out, n, path, i, px, py)
	local at = path[max(1, min(#path, floor(i + 0.5)))]
	out[`f{n}x`], out[`f{n}y`] = px(-at[3]), py(at[2])
end

-- The first step from `from` on which it is, or with `isnt` stops, doing `name`.
local function when(path, name, from, isnt)
	for i = from or 1, #path do
		if (path[i][4] == name) ~= (isnt == true) then
			return i
		end
	end
	return nil
end

local function highest(path, a, b)
	local top = 0
	for i = a or 1, b or #path do
		top = max(top, path[i][2])
	end
	return top
end

-- A runner already at its run, along a floor.
local function running(boxes, lines, hooks, t, me, up)
	table.insert(boxes, 1, { -FAR, -1, -FAR, FAR, 0, FAR })
	local r = Trace.runner(Trace.world(boxes, lines, hooks), t, me, 0, up or 0, 0)
	r.b.vz, r.b.grounded = -me.run, true
	return r
end

-- `tuned(only)` answers with the rules' numbers when just the moves in
-- `only` are on, so one move's drawing never turns into another's.

function Pictures.slide(tuned, me)
	local t = tuned({ slide = true })
	local before = 18
	local r = running({}, {}, {}, t, me)
	local path = Trace.run(r, 900, function(i, one)
		if i > before + 6 and one.state.doing ~= "slide" and i > before + 40 then
			return nil, true
		end
		return { z = -1, slide = i == before, slide_held = i >= before }
	end)
	local a = when(path, "slide") or before
	local b = (when(path, "slide", a, true) or #path) - 1
	local far = path[a][3] - path[b][3]
	local top = path[min(a + 1, #path)][5]
	local out, px, py = view(me, 0, far - path[a][3] + 1.2 * me.tall, 2.3 * me.tall)
	trail(out, "p", path, a, b, px, function()
		return 0
	end)
	-- How fast it goes along it, as a hill over the ground.
	for i = 1, Pictures.POINTS do
		local at = path[floor(a + (b - a) * (i - 1) / (Pictures.POINTS - 1) + 0.5)]
		out[`py{i}`] = round(Pictures.GROUND - 78 - 66 * at[5] / max(top, 0.1))
	end
	stand(out, 1, path, 1, px, py)
	stand(out, 2, path, a + (b - a) * 0.12, px, py)
	stand(out, 3, path, a + (b - a) * 0.42, px, py)
	stand(out, 4, path, a + (b - a) * 0.74, px, py)
	stand(out, 5, path, b + 1, px, py)
	out.a, out.b = px(-path[a][3]), px(-path[b][3])
	out.mid = round((out.a + out.b) / 2)
	-- A beam it goes under: as low as it fits.
	out.beam_x, out.beam_y = out.f3x, py(me.tall * 0.66)
	out.beam_w, out.beam_h = round(0.45 * me.tall * out.s), round(0.62 * me.tall * out.s)
	out.beam_top = round(out.beam_y - out.beam_h)
	out.beam_left = round(out.beam_x - out.beam_w / 2)
	out.top_y = round(Pictures.GROUND - 78 - 66)
	local time = (b - a) / 60
	local hill = t.slide_grip / max(1e-6, t.gravity * t.slide_slope)
	local steep = if hill < 0.95 then `{floor(math.deg(math.asin(hill)) + 0.5)}°` else nil
	out.far, out.time, out.top, out.steep = `{said(far)} m`, `{said(time)} s`, `{said(top)} m/s`, steep or "none"
	out.under = `{said(me.tall * 0.6)} m`
	out.jump = `{said(Moves.reaches(t).slide_jump_over)} m`
	out.says = `Crouch while running: it slides {out.far} in {out.time} on the flat`
		.. (if steep then `, and keeps going down any slope over {steep}.` else ".")
	return out
end

function Pictures.vault(tuned, me)
	local t = tuned({ vault = true })
	local h1, d1 = t.vault_height * 0.7, max(t.vault_depth * 0.55, 0.15 * me.tall)
	local h2, d2 = t.vault_height * 0.97, t.vault_depth + 1.5 * me.tall
	local z1 = me.run * 0.45 + me.tall * 0.4
	local z2 = z1 + d1 + me.run * 0.55 + me.tall * 0.9
	local r = running({ { -5, 0, -z1 - d1, 5, h1, -z1 }, { -5, 0, -z2 - d2, 5, h2, -z2 } }, {}, {}, t, me)
	local pressed = 0
	local path = Trace.run(r, 600, function(i, one)
		local b = one.b
		if -b.z > z2 + d2 * 0.75 then
			return nil, true
		end
		-- With vaults only on a jump, it jumps at each.
		local face = if -b.z < z1 then z1 elseif -b.z < z2 then z2 else nil
		local near = face and face + b.z - b.wide < me.run * 0.22
		local jump = t.vault_when == "jump" and near and b.grounded and i - pressed > 20 and one.state.doing ~= "vault"
		if jump then
			pressed = i
		end
		return { z = -1, jump = jump == true }
	end)
	local a = when(path, "vault") or 1
	local b = when(path, "vault", a, true) or #path
	local c = when(path, "vault", b) or #path
	local d = when(path, "vault", c, true) or #path
	local out, px, py = view(me, 0.2 * me.tall, z2 + d2 + 0.2 * me.tall, max(t.vault_height + 1.12 * me.tall, 2.1 * me.tall))
	trail(out, "p", path, 1, #path, px, py)
	stand(out, 1, path, max(1, a - 14), px, py)
	stand(out, 2, path, a + (b - a) * 0.42, px, py)
	stand(out, 3, path, b + 4, px, py)
	stand(out, 4, path, c + (d - c) * 0.35, px, py)
	stand(out, 5, path, #path, px, py)
	out.x1, out.w1, out.y1, out.h1 = px(z1), round(d1 * out.s), py(h1), round(h1 * out.s)
	out.x2, out.w2, out.y2, out.h2 = px(z2), round(d2 * out.s), py(h2), round(h2 * out.s)
	out.most_y = py(t.vault_height)
	out.deep_x = px(z1 + t.vault_depth)
	out.x1b, out.x2b = px(z1 + d1), px(z2 + d2)
	out.high, out.deep = `{set(t.vault_height)} m`, `{set(t.vault_depth)} m`
	out.keep = `{floor(100 * t.vault_keep + 0.5)}%`
	local reached = path[#path][2] > h2 * 0.9
	out.says = `{if t.vault_when == "jump" then "Jump at something in its way" else "Run into something in its way"}`
		.. `: it goes over what is up to {out.high} high and {out.deep} deep, and up onto anything deeper.`
		.. (if reached then "" else " It is too slow to get up onto the second one here.")
	return out
end

function Pictures.wall_run(tuned, me)
	local t = tuned({ wall_run = true, vault = true })
	local wide = me.wide or 0.35 * me.tall / 1.8
	local x = wide + 0.32 * t.size
	local r = running({ { x, 0, -FAR, x + 2, FAR, -me.run * 0.2 } }, {}, {}, t, me)
	local on, off
	local path = Trace.run(r, 1200, function(i, one)
		local doing = one.state.doing
		if doing == "wall_run" then
			on = on or i
		end
		local jump = i == 14
		local sinking = one.b.vy < 0 and one.b.y < 0.3 * t.size
		if on and not off and (i - on >= max(4, floor(t.wall_time * 60 * 0.96)) or i > on + 6 and sinking) then
			jump, off = true, i
		end
		if on and i > on + 10 and one.b.grounded or i > 200 and not on then
			return nil, true
		end
		-- Off the wall it goes the way it was thrown.
		return { z = -1, x = if off then -0.05 else 0.03, jump = jump }
	end)
	local a = when(path, "wall_run") or 1
	local b = when(path, "wall_run", a, true) or #path
	local top = highest(path)
	local far = path[a][3] - path[b][3]
	local out, px, py = view(me, 0.1 * me.tall, -path[#path][3] + 0.9 * me.tall, top + 1.3 * me.tall)
	trail(out, "p", path, 1, a, px, py)
	trail(out, "w", path, a, b, px, py)
	trail(out, "q", path, b, #path, px, py)
	stand(out, 1, path, 4, px, py)
	stand(out, 2, path, a + (b - a) * 0.12, px, py)
	stand(out, 3, path, a + (b - a) * 0.5, px, py)
	stand(out, 4, path, a + (b - a) * 0.88, px, py)
	stand(out, 5, path, b + (#path - b) * 0.42, px, py)
	stand(out, 6, path, #path, px, py)
	out.wall_x, out.wall_w = px(me.run * 0.2), 0
	out.wall_w = round(max(0, px(-path[b][3] + 0.5 * me.tall) - out.wall_x))
	out.wall_y = 22
	out.wall_h = Pictures.GROUND - 22
	out.a, out.b = px(-path[a][3]), px(-path[b][3])
	out.mid = round((out.a + out.b) / 2)
	out.land = px(-path[#path][3])
	out.jump_mid = round((out.b + out.land) / 2)
	local over = path[b][3] - path[#path][3]
	local time = (b - a) / 60
	out.far, out.time, out.over = `{said(far)} m`, `{said(time)} s`, `{said(over)} m jump`
	out.up = `{said(t.wall_jump * t.wall_jump / (2 * t.gravity))} m`
	out.says = if far > 0.1
		then `Jump beside a wall and keep pushing: it runs {out.far} along it in {out.time}, then jumps {out.up} up and {said(over)} m on.`
		else "It is too slow to run along a wall: raise its running speed."
	return out
end

-- The highest wall it gets up, by trying them.
local function climbed(t, me, high)
	local face = me.run * 0.42 + 0.5 * me.tall
	local r = running({ { -5, 0, -face - 4 * me.tall, 5, high, -face } }, {}, {}, t, me)
	local jumped
	local path = Trace.run(r, 420, function(i, one)
		local b = one.b
		if -b.z > face + 0.9 * me.tall or i > 60 and b.grounded and b.y < 0.1 then
			return nil, true
		end
		local jump = not jumped and face + b.z - b.wide < me.run * 0.13 + 0.12 * t.size
		jumped = jumped or jump
		return { z = -1, jump = jump }
	end)
	return path, face, path[#path][2] > high - 0.1 * t.size
end

function Pictures.wall_climb(tuned, me)
	local t = tuned({ wall_run = true, vault = true })
	local low, high = 0, Moves.reaches(t).edge_up * 1.25 + 0.2 * t.size
	local path, face
	for _ = 1, 7 do
		local middle = (low + high) / 2
		local _, _, up = climbed(t, me, middle)
		if up then
			low = middle
		else
			high = middle
		end
	end
	path, face = climbed(t, me, low)
	local out, px, py = view(me, 0.1 * me.tall, face + 1.7 * me.tall, low + 1.15 * me.tall)
	trail(out, "p", path, 1, #path, px, py)
	local a = when(path, "wall_climb") or floor(#path / 2)
	local b = when(path, "wall_climb", a, true) or #path
	stand(out, 1, path, 4, px, py)
	stand(out, 2, path, a + (b - a) * 0.3, px, py)
	stand(out, 3, path, a + (b - a) * 0.9, px, py)
	stand(out, 4, path, #path, px, py)
	out.x, out.y, out.h = px(face), py(low), round(low * out.s)
	out.w = Pictures.WIDE - out.x
	out.step_y = py(t.jump)
	out.high, out.most = `{said(low)} m`, low
	out.says = `Jump straight at a wall and keep pushing: it gets up one {out.high} high.`
	return out
end

function Pictures.zipline(tuned, me)
	local t = tuned({ zipline = true })
	local start = me.tall * 1.05 + me.jump * 0.75 + t.zipline_reach * 0.3
	local ends = me.tall * 1.12 + 0.3 * me.tall
	local z1 = me.run * 0.5
	local long = max(5 * me.tall, t.zipline_speed * 1.1)
	-- It starts on a block when the line would hardly drop.
	local up = max(0, ends + long * 0.13 - start)
	start += up
	local line = { 0, start, -z1, 0, ends, -z1 - long, kind = "zipline" }
	local boxes = if up > 0.05 then { { -5, 0, -z1 - 0.2 * me.tall, 5, up, 50 } } else {}
	local r = running(boxes, { line }, {}, t, me, up)
	local on
	local path = Trace.run(r, 900, function(i, one)
		if one.state.doing == "zipline" then
			on = on or i
		end
		if on and i > on + 10 and one.b.grounded or i > 240 and not on then
			return nil, true
		end
		-- Pressed once to leave the ground and, where it has to ask, again by the line.
		return { z = -1, jump = i == 16 or (i == 30 and not on) }
	end)
	local a = when(path, "zipline") or 1
	local b = when(path, "zipline", a, true) or #path
	local fast = 0
	for i = a, b do
		fast = max(fast, path[i][5])
	end
	local out, px, py = view(me, 0.2 * me.tall, max(z1 + long, -path[#path][3]) + 0.8 * me.tall, start + 0.35 * me.tall)
	trail(out, "p", path, 1, a, px, py)
	trail(out, "w", path, a, b, px, py)
	trail(out, "q", path, b, #path, px, py)
	stand(out, 1, path, 4, px, py)
	stand(out, 2, path, a + (b - a) * 0.22, px, py)
	stand(out, 3, path, a + (b - a) * 0.55, px, py)
	stand(out, 4, path, a + (b - a) * 0.86, px, py)
	stand(out, 5, path, #path, px, py)
	out.x1, out.y1, out.x2, out.y2 = px(z1), py(start), px(z1 + long), py(ends)
	out.block_x, out.block_y = px(-0.2 * me.tall), py(up)
	out.block_w, out.block_h = round(px(z1 + 0.2 * me.tall) - out.block_x), round(up * out.s)
	out.hand_x, out.hand_y = px(-path[a][3]), py(path[a][2] + me.tall * 1.05)
	out.reach_r = round(t.zipline_reach * out.s)
	out.fast, out.reach = `{said(fast)} m/s`, `{set(t.zipline_reach)} m`
	out.up = `{said(t.zipline_jump * t.zipline_jump / (2 * t.gravity))} m`
	out.mid_x, out.mid_y = round((out.x1 + out.x2) / 2), round((out.y1 + out.y2) / 2)
	out.says = `{if t.zipline_grab == "jump" then "Jump, then press jump again by a line" else "Jump near a line"}`
		.. `: it takes hold from {out.reach} away, rides at up to {out.fast} and jumps {out.up} up off it.`
	return out
end

function Pictures.grapple(tuned, me)
	local t = tuned({ grapple = true })
	local swing = t.grapple_way == "swing"
	local out, px, py, path, a, b, hx, hy
	if swing then
		local up = 2.1 * me.tall
		hx, hy = me.run * 0.5 + 2.6 * me.tall, min(up + 3 * me.tall, t.grapple_reach * 0.8)
		local edge = me.run * 0.35
		local r = running({ { -5, 0, -edge, 5, up, 50 } }, {}, { { 0, hy, -hx } }, t, me, up)
		local on, let
		path = Trace.run(r, 600, function(i, one)
			local s, body = one.state, one.b
			if s.doing == "grapple" then
				on = on or i
			end
			if on and not let and i > on + 12 and body.vy > 0.25 * me.run and -body.z > hx then
				let = i
			end
			if i > 60 and body.grounded and body.y < 0.1 then
				return nil, true
			end
			return { z = -1, jump = i == 14, grapple = i == 24, grapple_held = i >= 24 and not let }
		end)
		a = when(path, "grapple") or 1
		b = when(path, "grapple", a, true) or #path
		out, px, py = view(me, 0.2 * me.tall, max(-path[#path][3], hx) + 0.8 * me.tall, max(hy + 0.2 * me.tall, highest(path) + 1.1 * me.tall))
		out.block_x, out.block_y = px(-0.2 * me.tall), py(up)
		out.block_w, out.block_h = round(px(edge) - out.block_x), round(up * out.s)
	else
		hx = min(0.62 * t.grapple_reach, 6 * me.tall)
		hy = min(0.4 * t.grapple_reach, 3.4 * me.tall)
		hx += me.run * 0.35
		local r = running({ { -5, 0, -hx - 50, 5, hy, -hx } }, {}, { { 0, hy - 0.05 * me.tall, -hx } }, t, me)
		path = Trace.run(r, 420, function(i, one)
			local body = one.b
			if i > 40 and body.grounded and (body.y > hy - 0.1 and -body.z > hx + 0.8 * me.tall or i > 200) then
				return nil, true
			end
			return { z = -1, jump = i == 12, grapple = i == 22, grapple_held = i >= 22 }
		end)
		a = when(path, "grapple") or 1
		b = when(path, "grapple", a, true) or #path
		out, px, py = view(me, 0.2 * me.tall, max(-path[#path][3], hx + me.tall) + 0.5 * me.tall, max(hy, highest(path)) + 1.15 * me.tall)
		out.block_x, out.block_y = px(hx), py(hy)
		out.block_w, out.block_h = round(Pictures.WIDE - out.block_x), round(hy * out.s)
	end
	trail(out, "p", path, 1, a, px, py)
	trail(out, "w", path, a, b, px, py)
	trail(out, "q", path, b, #path, px, py)
	stand(out, 1, path, 4, px, py)
	stand(out, 2, path, a + (b - a) * 0.16, px, py)
	stand(out, 3, path, a + (b - a) * 0.52, px, py)
	stand(out, 4, path, a + (b - a) * 0.92, px, py)
	stand(out, 5, path, #path, px, py)
	-- The rope, from a raised hand.
	for i = 2, 4 do
		local dx, dy = px(hx) - out[`f{i}x`], py(hy) - (out[`f{i}y`] - me.tall * 0.62 * out.s)
		local far = max(1, sqrt(dx * dx + dy * dy))
		local arm = min(far, 0.4 * me.tall * out.s)
		out[`r{i}x`] = round(out[`f{i}x`] + dx / far * arm)
		out[`r{i}y`] = round(out[`f{i}y`] - me.tall * 0.62 * out.s + dy / far * arm)
	end
	out.hx, out.hy = px(hx), py(hy)
	out.swing = swing
	out.fast, out.reach, out.time = `{said(t.grapple_speed)} m/s`, `{set(t.grapple_reach)} m`, `{said((b - a) / 60)} s`
	out.says = if swing
		then `Aim and hold the grapple control: the rope takes hold up to {out.reach} away and it swings until it lets go.`
		else `Aim and hold the grapple control: the rope takes hold up to {out.reach} away and draws it in at {out.fast}.`
	return out
end

function Pictures.rail(tuned, me)
	local t = tuned({ rail = true })
	local z1 = me.run * 0.4
	local long = max(5 * me.tall, t.rail_least * 1.4)
	local high, low = max(1.25 * me.tall, 0.35 * me.tall + 0.12 * long), 0.35 * me.tall
	local line = { 0, high, -z1, 0, low, -z1 - long, kind = "rail" }
	local top = high + 0.12 * me.tall
	local r = running({ { -5, 0, -z1 + 0.1 * me.tall, 5, top, 50 } }, { line }, {}, t, me, top)
	local on, off
	local path = Trace.run(r, 900, function(i, one)
		local b = one.b
		if one.state.doing == "rail" then
			on = on or i
		end
		local jump = false
		if on and not off and -b.z > z1 + long * 0.8 then
			jump, off = true, i
		end
		if off and i > off + 6 and b.grounded or i > 300 and not on then
			return nil, true
		end
		return { z = -1, jump = jump }
	end)
	local a = when(path, "rail") or 1
	local b = when(path, "rail", a, true) or #path
	local out, px, py = view(me, 0.2 * me.tall, max(-path[#path][3], z1 + long) + 0.7 * me.tall, max(top, highest(path)) + 1.15 * me.tall)
	trail(out, "p", path, 1, a, px, py)
	trail(out, "w", path, a, b, px, py)
	trail(out, "q", path, b, #path, px, py)
	stand(out, 1, path, 4, px, py)
	stand(out, 2, path, a + (b - a) * 0.2, px, py)
	stand(out, 3, path, a + (b - a) * 0.52, px, py)
	stand(out, 4, path, a + (b - a) * 0.84, px, py)
	stand(out, 5, path, b + (#path - b) * 0.4, px, py)
	stand(out, 6, path, #path, px, py)
	out.x1, out.y1, out.x2, out.y2 = px(z1), py(high), px(z1 + long), py(low)
	out.post_x, out.post_y = round(out.x1 + (out.x2 - out.x1) * 0.5), round(out.y1 + (out.y2 - out.y1) * 0.5)
	out.block_x, out.block_y = px(-0.2 * me.tall), py(top)
	out.block_w, out.block_h = round(px(z1 - 0.1 * me.tall) - out.block_x), round(top * out.s)
	out.from, out.to = `{said(path[min(#path, a + 1)][5])} m/s`, `{said(path[max(1, b - 1)][5])} m/s`
	out.most, out.up = `{said(t.rail_top)} m/s`, `{said(t.rail_jump * t.rail_jump / (2 * t.gravity))} m`
	out.says = `Land on a rail and it rides it: from {out.from} to {out.to} down this one, never over {out.most}, and jumps {out.up} up off it.`
	return out
end

function Pictures.roll(tuned, me)
	local t = tuned({ roll = true })
	local up = t.roll_drop * 1.12
	local edge = me.run * 0.3
	local r = running({ { -5, 0, -edge, 5, up, 50 } }, {}, {}, t, me, up)
	local on
	local path = Trace.run(r, 900, function(i, one)
		if one.state.doing == "roll" then
			on = on or i
		end
		if on and i > on + 46 or i > 60 and not on and one.b.grounded and one.b.y < 0.1 and i > 600 then
			return nil, true
		end
		return { z = -1, slide_held = true }
	end)
	local a = when(path, "roll") or #path
	local b = when(path, "roll", a, true) or #path
	local e = 1
	while e < #path and path[e][2] > up - 0.02 do
		e += 1
	end
	local out, px, py = view(me, 0.2 * me.tall, -path[#path][3] + 0.7 * me.tall, up + 1.15 * me.tall)
	trail(out, "p", path, 1, a, px, py)
	trail(out, "w", path, a, b, px, py)
	stand(out, 1, path, 5, px, py)
	stand(out, 2, path, e + (a - e) * 0.6, px, py)
	stand(out, 3, path, a + (b - a) * 0.25, px, py)
	stand(out, 4, path, a + (b - a) * 0.66, px, py)
	stand(out, 5, path, #path, px, py)
	out.block_x, out.block_y = px(-0.2 * me.tall), py(up)
	out.block_w, out.block_h = round(px(edge) - out.block_x), round(up * out.s)
	out.edge = px(edge)
	out.drop_y = py(t.roll_drop)
	out.drop, out.keeps = `{set(t.roll_drop)} m`, `{said(path[#path][5])} m/s`
	out.says = `{if t.roll_when == "slide" then "Hold crouch as it lands" else "Keep moving as it lands"}`
		.. `: after a fall of {out.drop} or more it rolls and comes out at {out.keeps}.`
	return out
end

function Pictures.dash(tuned, me)
	local t = tuned({ dash = true })
	local r = running({}, {}, {}, t, me)
	local before = 12
	local path = Trace.run(r, before + floor(t.dash_time * 60) + 24, function(i)
		return { z = -1, dash = i == before }
	end)
	local a = when(path, "dash") or before
	local b = when(path, "dash", a, true) or #path
	local far = path[max(1, a - 1)][3] - path[max(1, b - 1)][3]
	local out, px, py = view(me, 0.3 * me.tall, -path[#path][3] + 0.9 * me.tall, 1.9 * me.tall)
	stand(out, 1, path, 2, px, py)
	stand(out, 2, path, a + (b - a) * 0.3, px, py)
	stand(out, 3, path, a + (b - a) * 0.95, px, py)
	stand(out, 4, path, #path, px, py)
	out.a, out.b = px(-path[max(1, a - 1)][3]), px(-path[max(1, b - 1)][3])
	out.mid, out.wide = round((out.a + out.b) / 2), round(max(0, out.b - out.a))
	out.far, out.time, out.fast = `{said(far)} m`, `{said((b - a) / 60)} s`, `{said(t.dash_speed)} m/s`
	out.says = `Press the dash control: {out.far} at {out.fast}, on the ground or in the air, then {set(t.dash_rest)} s before the next.`
	return out
end

return Pictures
