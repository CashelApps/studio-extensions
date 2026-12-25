-- The places the popup shows a move in: for each one a little set of blocks,
-- lines and points, as big as the character's own numbers make them, with
-- the way it goes through them worked out by the game's own rules. So the
-- wall is as long as its run, the block as high as it vaults and the cable
-- as far off as it reaches, and all of it changes as a setting does.
--
-- Everything is in the set's own metres: x to the right, y up from its
-- floor, and z back, so a character starts at `lead` and runs towards -z.
-- `at`, `off` and `far` are how far ahead of that start it asks for the
-- move, presses jump again and is done, as Parkour practice takes them.
local Moves = require("game/moves")
local Trace = require("./trace")

local Sets = {}
local min, max, floor = math.min, math.max, math.floor
local FAR = 1e5

-- "0.45", "3.5" or "14": metres and seconds as a person says them.
local function said(n)
	if n >= 9.95 then
		return tostring(floor(n + 0.5))
	elseif n < 0.995 then
		return tostring(floor(n * 100 + 0.5) / 100)
	end
	return tostring(floor(n * 10 + 0.5) / 10)
end
Sets.said = said

-- "1.35" or "38.9": a setting, as its row shows it.
local function set(n)
	return tostring(if n >= 9.995 then floor(n * 10 + 0.5) / 10 else floor(n * 100 + 0.5) / 100)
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

local function highest(path)
	local top = 0
	for _, at in path do
		top = max(top, at[2])
	end
	return top
end

-- A set to fill: its pieces, what a character of this size needs round it,
-- and room to reach its run in before the first of them.
local function new(t, me, up)
	local s = t.size
	local lead = 0.55 * me.run + 0.6 * s
	local made = {
		boxes = {}, lines = {}, hooks = {}, marks = {},
		up = up or 0, lead = lead, wide = 3 * s, at = 0, off = 0, far = 0, says = "",
	}
	-- How far its floor goes to the right of the line it runs on.
	made.right = 0.5 * made.wide
	-- Pieces are added as they are built and traced against as they stand.
	function made:box(name, kind, x0, y0, z0, x1, y1, z1)
		local box = { min(x0, x1), min(y0, y1), min(z0, z1), max(x0, x1), max(y0, y1), max(z0, z1), name = name, kind = kind }
		table.insert(self.boxes, box)
		return box
	end
	-- One it starts on, up to `edge`.
	function made:ledge(edge)
		return self:box("Start", "floor", -0.5 * self.wide, 0, -edge, 0.5 * self.wide, self.up, lead + 0.9 * s)
	end
	-- Runs a character already at its run from the end of the run-up.
	function made:run(steps, want)
		local boxes = { { -FAR, -1, -FAR, FAR, 0, FAR } }
		for _, box in self.boxes do
			table.insert(boxes, box)
		end
		local r = Trace.runner(Trace.world(boxes, self.lines, self.hooks), t, me, 0, self.up, 0)
		r.b.vz, r.b.grounded = -me.run, true
		return Trace.run(r, steps, want)
	end
	-- How far ahead of the start step `i` of a path is.
	function made:along(path, i)
		return lead - path[max(1, min(#path, floor(i + 0.5)))][3]
	end
	-- Where words are read without covering who does the move: on the edge of
	-- the floor nearest whoever watches, under the way it runs.
	function made:under(z)
		return { self.right, -0.3 * s, z }
	end
	-- An arrow or a line between two places, and words over it.
	function made:measure(kind, from, to, text, at)
		table.insert(self.marks, { kind = kind, from = from, to = to })
		if text then
			table.insert(self.marks, {
				kind = "label", text = text,
				at = at or { (from[1] + to[1]) / 2, (from[2] + to[2]) / 2 + 0.25 * s, (from[3] + to[3]) / 2 },
			})
		end
	end
	return made, s
end

-- `tuned(only)` answers with the rules' numbers when just the moves in
-- `only` are on, so one move's set never turns into another's.

function Sets.slide(tuned, me)
	local t = tuned({ slide = true })
	local made, s = new(t, me)
	local before = 6
	local path = made:run(900, function(i, one)
		if i > before + 40 and one.state.doing ~= "slide" then
			return nil, true
		end
		return { z = -1, slide = i == before, slide_held = i >= before }
	end)
	local a = when(path, "slide") or before
	local b = (when(path, "slide", a, true) or #path) - 1
	local far = path[a][3] - path[b][3]
	made.at = made:along(path, a - 1)
	made.far = made:along(path, b) + 0.3 * me.run
	-- A beam to go under, as low as it fits, where it is still quick. It is
	-- held up from the far side alone, so it is seen going under.
	local clear, deep = me.tall * 0.6 + 0.2 * s, min(1.1 * s, 0.3 * far)
	if far > 1.4 * me.tall then
		local z = path[a][3] - 0.36 * far
		local half = 0.5 * made.wide
		made:box("Beam", "slide", -half, clear, z, half, clear + 0.7 * s, z - deep)
		made:box("Post", "slide", -half - 0.3 * s, 0, z, -half, clear + 0.7 * s, z - deep)
	end
	local time = (b - a) / 60
	local hill = t.slide_grip / max(1e-6, t.gravity * t.slide_slope)
	local steep = if hill < 0.95 then `{floor(math.deg(math.asin(hill)) + 0.5)}°` else nil
	made:measure("arrow", { 0.42 * made.wide, 0.03 * s, path[a][3] }, { 0.42 * made.wide, 0.03 * s, path[b][3] },
		`{said(far)} m in {said(time)} s`, made:under((path[a][3] + path[b][3]) / 2))
	made.says = `Crouch while running: it slides {said(far)} m in {said(time)} s on the flat`
		.. (if steep then `, and keeps going down any slope over {steep}.` else ".")
	return made
end

function Sets.vault(tuned, me)
	local t = tuned({ vault = true })
	local made, s = new(t, me)
	local h1, d1 = t.vault_height * 0.7, max(t.vault_depth * 0.55, 0.15 * me.tall)
	local h2, d2 = t.vault_height * 0.97, t.vault_depth + 2.2 * me.tall
	local z1 = me.run * 0.2 + me.tall * 0.3
	local z2 = z1 + d1 + me.run * 0.55 + me.tall * 0.9
	local half = 0.5 * made.wide
	made:box("Block", "vault", -half, 0, -z1, half, h1, -z1 - d1)
	made:box("Deep block", "vault", -half, 0, -z2, half, h2, -z2 - d2)
	local pressed, presses = 0, {}
	local path = made:run(600, function(i, one)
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
			table.insert(presses, i)
		end
		return { z = -1, jump = jump == true }
	end)
	if presses[1] then
		made.at = made:along(path, presses[1] - 1)
		made.off = made:along(path, (presses[2] or presses[1]) - 1)
	end
	made.far = made.lead + z2 + 0.45 * d2
	local high, deep = set(t.vault_height), set(t.vault_depth)
	-- How big a block it could go over there.
	table.insert(made.marks, {
		kind = "box", min = { -half, 0, -z1 - t.vault_depth }, max = { half, t.vault_height, -z1 },
	})
	table.insert(made.marks, {
		kind = "label", text = `{high} m high, {deep} m deep`,
		-- Over the head of whoever goes over it.
		at = { made.right, t.vault_height + 1.15 * me.tall + 0.25 * s, -z1 - 0.5 * t.vault_depth },
	})
	local reached = path[#path][2] > h2 * 0.9
	made.says = `{if t.vault_when == "jump" then "Jump at something in its way" else "Run into something in its way"}`
		.. `: it goes over what is up to {high} m high and {deep} m deep, and up onto anything deeper.`
		.. (if reached then "" else " It is too slow to get up onto the second one here.")
	return made
end

function Sets.wall_run(tuned, me)
	local t = tuned({ wall_run = true, vault = true })
	local made, s = new(t, me)
	local x = (me.wide or 0.35 * me.tall / 1.8) + 0.32 * s
	-- As long and as high as anything first, then as its run needs.
	local wall = made:box("Wall", "wall", -x, 0, -0.1 * me.run, -x - 0.4 * s, FAR, -FAR)
	local on, off
	local path = made:run(1200, function(i, one)
		if one.state.doing == "wall_run" then
			on = on or i
		end
		local jump = i == 8
		local sinking = one.b.vy < 0 and one.b.y < 0.3 * s
		if on and not off and (i - on >= max(4, floor(t.wall_time * 60) - 2) or i > on + 6 and sinking) then
			jump, off = true, i
		end
		if on and i > on + 10 and one.b.grounded or i > 200 and not on then
			return nil, true
		end
		if off and i > off then
			-- Off the wall it goes the way it was thrown: on, and out from it.
			local long = max(0.1, math.sqrt(one.b.vx * one.b.vx + one.b.vz * one.b.vz))
			return { z = one.b.vz / long, x = one.b.vx / long }
		end
		return { z = -1, x = -0.03, jump = jump }
	end)
	local a = when(path, "wall_run") or 1
	local b = when(path, "wall_run", a, true) or #path
	local far, out = path[a][3] - path[b][3], path[#path][1]
	local over = math.sqrt((path[b][3] - path[#path][3]) ^ 2 + (out - path[b][1]) ^ 2)
	local time = (b - a) / 60
	wall[3] = path[b][3] - 0.6 * me.tall
	wall[5] = highest(path) + 1.25 * me.tall
	made.at = made:along(path, 7)
	made.off = if off then made:along(path, off - 1) else 0
	made.far = made:along(path, #path) + 0.3 * me.run
	-- It is thrown out from the wall as well as on, and lands on the floor.
	made.right = max(made.right, out + 1.5 * s)
	if far > 0.1 then
		local h = max(path[a][2], path[b][2]) + 1.45 * me.tall
		local face = -x + 0.02 * s
		made:measure("arrow", { face, h, path[a][3] }, { face, h, path[b][3] }, `{said(far)} m in {said(time)} s`)
		-- Beside the way it flies, on the side it is watched from.
		local beside = 0.5 * s
		made:measure("arrow", { path[b][1] + beside, 0.03 * s, path[b][3] }, { out + beside, 0.03 * s, path[#path][3] }, `{said(over)} m jump`)
	end
	made.says = if far > 0.1
		then `Jump beside a wall: it runs {said(far)} m along it in {said(time)} s, then jumps {said(t.wall_jump * t.wall_jump / (2 * t.gravity))} m up and {said(over)} m away from it.`
		else "It is too slow to run along a wall: raise its running speed."
	return made
end

function Sets.wall_climb(tuned, me)
	local t = tuned({ wall_run = true, vault = true })
	local made, s = new(t, me)
	local face = me.run * 0.24 + 0.5 * me.tall
	local half, deep = 0.5 * made.wide, 2.6 * me.tall
	local wall = made:box("Wall", "wall", -half, 0, -face, half, 1, -face - deep)
	local pressed
	local function climbed(high)
		wall[5], pressed = high, nil
		local path = made:run(420, function(i, one)
			local b = one.b
			if -b.z > face + 0.9 * me.tall or i > 60 and b.grounded and b.y < 0.1 then
				return nil, true
			end
			local jump = not pressed and face + b.z - b.wide < me.run * 0.13 + 0.12 * s
			if jump then
				pressed = i
			end
			return { z = -1, jump = jump }
		end)
		return path, path[#path][2] > high - 0.1 * s
	end
	-- The highest wall it gets up, by trying them.
	local low, high = 0, Moves.reaches(t).edge_up * 1.25 + 0.2 * s
	for _ = 1, 7 do
		local middle = (low + high) / 2
		local _, up = climbed(middle)
		if up then
			low = middle
		else
			high = middle
		end
	end
	-- This one is a little lower than that, so it gets up every time.
	local up = 0.9 * low
	local path = climbed(up)
	made.at = if pressed then made:along(path, pressed - 1) else 0
	made.far = made.lead + face + 0.9 * me.tall
	made:measure("arrow", { 0.42 * made.wide, 0, -face + 0.04 * s }, { 0.42 * made.wide, up, -face + 0.04 * s }, `{said(up)} m`,
		{ half, 0.5 * up, -face - 0.8 * s })
	made.high = low
	made.says = `Jump straight at a wall and keep pushing: it gets up this one, {said(up)} m high, and up to {said(low)} m at the most.`
	return made
end

function Sets.zipline(tuned, me)
	local t = tuned({ zipline = true })
	local start = me.tall * 1.05 + me.jump * 0.75 + t.zipline_reach * 0.3
	local ends = me.tall * 1.12 + 0.3 * me.tall
	local z1 = me.run * 0.35
	local long = max(5 * me.tall, t.zipline_speed * 1.1)
	-- It starts on a block when the line would hardly drop.
	local up = max(0, ends + long * 0.13 - start)
	up = if up > 0.05 then up else 0
	start += up
	local made, s = new(t, me, up)
	if up > 0 then
		made:ledge(z1 + 0.2 * me.tall)
	end
	table.insert(made.lines, { 0, start, -z1, 0, ends, -z1 - long, kind = "zipline" })
	local on
	local path = made:run(900, function(i, one)
		if one.state.doing == "zipline" then
			on = on or i
		end
		if on and i > on + 10 and one.b.grounded or i > 240 and not on then
			return nil, true
		end
		-- Pressed once to leave the ground and, where it has to ask, again by the line.
		return { z = -1, jump = i == 10 or (i == 24 and not on) }
	end)
	local a = when(path, "zipline") or 1
	local b = when(path, "zipline", a, true) or #path
	local fast = 0
	for i = a, b do
		fast = max(fast, path[i][5])
	end
	made.at = made:along(path, 9)
	made.far = made:along(path, #path) + 0.3 * me.run
	local hand = { 0, path[a][2] + me.tall * 1.05, path[a][3] }
	table.insert(made.marks, { kind = "sphere", at = hand, radius = t.zipline_reach })
	table.insert(made.marks, { kind = "label", text = `{set(t.zipline_reach)} m reach`, at = { 0, hand[2] + t.zipline_reach + 0.25 * s, hand[3] } })
	table.insert(made.marks, { kind = "label", text = `up to {said(fast)} m/s`, at = { 0, (start + ends) / 2 + 0.45 * s, -z1 - long * 0.62 } })
	made.says = `{if t.zipline_grab == "jump" then "Jump, then press jump again by a line" else "Jump near a line"}`
		.. `: it takes hold from {set(t.zipline_reach)} m away, rides at up to {said(fast)} m/s and jumps {said(t.zipline_jump * t.zipline_jump / (2 * t.gravity))} m up off it.`
	return made
end

function Sets.grapple(tuned, me)
	-- With its vault on, its hands take the edge it is drawn up to.
	local t = tuned({ grapple = true, vault = true })
	local swing = t.grapple_way == "swing"
	local reach = set(t.grapple_reach)
	local made, s, path, hx, hy, a, b
	if swing then
		local up = 2.1 * me.tall
		made, s = new(t, me, up)
		local edge = me.run * 0.2
		hx, hy = edge + me.run * 0.15 + 2.6 * me.tall, min(up + 3 * me.tall, t.grapple_reach * 0.8)
		made:ledge(edge)
		table.insert(made.hooks, { 0, hy, -hx })
		local on, let
		path = made:run(600, function(i, one)
			local body = one.b
			if one.state.doing == "grapple" then
				on = on or i
			end
			if on and not let and i > on + 12 and body.vy > 0.25 * me.run and -body.z > hx then
				let = i
			end
			if i > 60 and body.grounded and body.y < 0.1 then
				return nil, true
			end
			return { z = -1, jump = i == 6, grapple = i == 16, grapple_held = i >= 16 and not let }
		end)
		made.at = made:along(path, 5)
		made.off = if let then made:along(path, let - 1) else 0
	else
		hx = min(0.62 * t.grapple_reach, 6 * me.tall) + me.run * 0.35
		hy = min(0.4 * t.grapple_reach, 3.4 * me.tall)
		made, s = new(t, me)
		local half = 0.5 * made.wide
		local block = made:box("Block", "floor", -half, 0, -hx, half, hy, -hx - 60 * s)
		table.insert(made.hooks, { 0, hy + 0.7 * s, -hx - 0.5 * s })
		path = made:run(420, function(i, one)
			local body = one.b
			if i > 40 and body.grounded and (body.y > hy - 0.1 and -body.z > hx + 0.8 * me.tall or i > 200) then
				return nil, true
			end
			return { z = -1, jump = i == 12, grapple = i == 22, grapple_held = i >= 22 }
		end)
		made.at = made:along(path, 11)
		block[3] = min(path[#path][3], -hx - 0.8 * me.tall) - 0.5 * me.run - s
	end
	a = when(path, "grapple") or 1
	b = when(path, "grapple", a, true) or #path
	made.far = made:along(path, #path) + 0.25 * me.run
	local hook = made.hooks[1]
	made:measure("line", { 0, path[a][2] + 0.6 * me.tall, path[a][3] }, hook, `{reach} m of rope`)
	made.says = if swing
		then `Aim and hold the grapple control: the rope takes hold up to {reach} m away and it swings until it lets go.`
		else `Aim and hold the grapple control: the rope takes hold up to {reach} m away and draws it in at {said(t.grapple_speed)} m/s.`
	return made
end

function Sets.rail(tuned, me)
	local t = tuned({ rail = true })
	-- It jumps from a ledge and comes down on the rail's near end.
	local hop = 2 * math.sqrt(2 * me.jump / me.gravity)
	local z1 = me.run * hop * 0.6
	local long = max(5 * me.tall, t.rail_least * 1.4)
	local high, low = max(1.25 * me.tall, 0.35 * me.tall + 0.12 * long), 0.35 * me.tall
	local top = high + 0.12 * me.tall
	local made, s = new(t, me, top)
	made:ledge(me.run * 0.15)
	table.insert(made.lines, { 0, high, -z1, 0, low, -z1 - long, kind = "rail" })
	local on, off
	local path = made:run(900, function(i, one)
		local b = one.b
		if one.state.doing == "rail" then
			on = on or i
		end
		local jump = i == 5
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
	made.at = made:along(path, 4)
	made.off = if off then made:along(path, off - 1) else 0
	made.far = made:along(path, #path) + 0.3 * me.run
	local from, to = said(path[min(#path, a + 1)][5]), said(path[max(1, b - 1)][5])
	table.insert(made.marks, { kind = "label", text = `{from} m/s`, at = { 0, path[a][2] + 1.3 * me.tall, path[a][3] } })
	table.insert(made.marks, { kind = "label", text = `{to} m/s`, at = { 0, path[max(1, b - 1)][2] + 1.3 * me.tall, path[max(1, b - 1)][3] } })
	made.says = `Land on a rail and it rides it: from {from} m/s to {to} m/s down this one, never over {said(t.rail_top)} m/s, and jumps {said(t.rail_jump * t.rail_jump / (2 * t.gravity))} m up off it.`
	return made
end

function Sets.roll(tuned, me)
	local t = tuned({ roll = true })
	local up = t.roll_drop * 1.12
	local made, s = new(t, me, up)
	local edge = me.run * 0.15
	made:ledge(edge)
	local on
	local path = made:run(900, function(i, one)
		if one.state.doing == "roll" then
			on = on or i
		end
		if on and i > on + 46 or i > 600 then
			return nil, true
		end
		return { z = -1, slide_held = true }
	end)
	made.far = made:along(path, #path)
	made:measure("arrow", { 0.42 * made.wide, t.roll_drop, -edge - 0.05 * s }, { 0.42 * made.wide, 0, -edge - 0.05 * s },
		`{set(t.roll_drop)} m fall`, { 0.5 * made.wide, 0.45 * t.roll_drop, -edge - 1.05 * s })
	made.says = `{if t.roll_when == "slide" then "Hold crouch as it lands" else "Keep moving as it lands"}`
		.. `: after a fall of {set(t.roll_drop)} m or more it rolls and comes out at {said(path[#path][5])} m/s.`
	return made
end

function Sets.dash(tuned, me)
	local t = tuned({ dash = true })
	local made, s = new(t, me)
	local before = 6
	local path = made:run(before + floor(t.dash_time * 60) + 24, function(i)
		return { z = -1, dash = i == before }
	end)
	local a = when(path, "dash") or before
	local b = when(path, "dash", a, true) or #path
	local from, to = path[max(1, a - 1)][3], path[max(1, b - 1)][3]
	made.at = made:along(path, a - 1)
	made.far = made:along(path, #path)
	made:measure("arrow", { 0.42 * made.wide, 0.03 * s, from }, { 0.42 * made.wide, 0.03 * s, to },
		`{said(from - to)} m in {said((b - a) / 60)} s`, made:under((from + to) / 2))
	made.says = `Press the dash control: {said(from - to)} m at {said(t.dash_speed)} m/s, on the ground or in the air, then {set(t.dash_rest)} s before the next.`
	return made
end

return Sets
