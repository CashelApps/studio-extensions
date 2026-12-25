-- The show-swing tool: how one of the game's Weapons moves through a blow,
-- for the view of the open Weapon to play. The model goes where the game's
-- own poses put it in a hand, the line its tip flies along is drawn as it
-- goes, and the numbers beside it are the ones the game plays by.
local Common = require("./common")
local Frames = require("./frames")
local Armoury = require("./armoury")
local Poses = require("game/poses")
local Weapons = require("game/weapons")
local Core = Common.Core

local acos, asin, abs, atan2 = math.acos, math.asin, math.abs, math.atan2
local cos, deg, floor = math.cos, math.deg, math.floor
local max, min, rad, sin, sqrt = math.max, math.min, math.rad, math.sin, math.sqrt

-- What may be shown, and the button that throws it.
local BLOWS = { Light = "light", Heavy = "heavy", Special = "special" }
local STRING = "Best string"

-- How much slower slow motion is.
local SLOWER = 4
-- The most poses and pieces of a line one view takes, with a few to spare.
local MOST_POSES, MOST_PIECES = 60, 230
-- How far the poses may stray from the blow between two of them, in degrees.
local CLOSE = 2
-- How finely the blow is read before the poses are picked from it, a second.
local FINE = 200

-- TURNS ----------------------------------------------------------------

-- A turn is three rows of three; `R[row][column]`.
local function turn_of(q)
	local x, y, z, w = q[1], q[2], q[3], q[4]
	return {
		{ 1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w) },
		{ 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w) },
		{ 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y) },
	}
end

local function quaternion_of(R)
	local x, y, z, w
	local trace = R[1][1] + R[2][2] + R[3][3]
	if trace > 0 then
		local s = 2 * sqrt(trace + 1)
		x, y, z, w = (R[3][2] - R[2][3]) / s, (R[1][3] - R[3][1]) / s, (R[2][1] - R[1][2]) / s, s / 4
	elseif R[1][1] > R[2][2] and R[1][1] > R[3][3] then
		local s = 2 * sqrt(1 + R[1][1] - R[2][2] - R[3][3])
		x, y, z, w = s / 4, (R[1][2] + R[2][1]) / s, (R[1][3] + R[3][1]) / s, (R[3][2] - R[2][3]) / s
	elseif R[2][2] > R[3][3] then
		local s = 2 * sqrt(1 + R[2][2] - R[1][1] - R[3][3])
		x, y, z, w = (R[1][2] + R[2][1]) / s, s / 4, (R[2][3] + R[3][2]) / s, (R[1][3] - R[3][1]) / s
	else
		local s = 2 * sqrt(1 + R[3][3] - R[1][1] - R[2][2])
		x, y, z, w = (R[1][3] + R[3][1]) / s, (R[2][3] + R[3][2]) / s, s / 4, (R[2][1] - R[1][2]) / s
	end
	return { x, y, z, w }
end

-- Between two turns, the short way round.
local function between(a, b, t)
	local on = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4]
	local way = if on < 0 then -1 else 1
	on = min(1, abs(on))
	local from, to = 1 - t, t
	if on < 0.9995 then
		local angle = acos(on)
		from, to = sin((1 - t) * angle) / sin(angle), sin(t * angle) / sin(angle)
	end
	to *= way
	local q = { a[1] * from + b[1] * to, a[2] * from + b[2] * to, a[3] * from + b[3] * to, a[4] * from + b[4] * to }
	local long = sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
	return { q[1] / long, q[2] / long, q[3] / long, q[4] / long }
end

local function cross(a, b)
	return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end

local function dot(a, b)
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function along(R, p)
	return { dot(R[1], p), dot(R[2], p), dot(R[3], p) }
end

-- The turn that takes a weapon that lies as `lie` to one that points along
-- `t` with its sharp side leading `e`.
local function laid(lie, t, e)
	local on = dot(e, t)
	e = { e[1] - on * t[1], e[2] - on * t[2], e[3] - on * t[3] }
	local long = sqrt(dot(e, e))
	if long < 0.001 then
		-- A thrust leads with its point; its sharp side is up.
		local up = if abs(t[2]) > 0.9 then { 0, 0, 1 } else { 0, 1, 0 }
		on = dot(up, t)
		e = { up[1] - on * t[1], up[2] - on * t[2], up[3] - on * t[3] }
		long = sqrt(dot(e, e))
	end
	e = { e[1] / long, e[2] / long, e[3] / long }
	local side, was = cross(t, e), cross(lie.ahead, lie.lead)
	local R = {}
	for row = 1, 3 do
		R[row] = {}
		for column = 1, 3 do
			R[row][column] = t[row] * lie.ahead[column] + e[row] * lie.lead[column] + side[row] * was[column]
		end
	end
	return R
end

-- The degrees of a turn, round y, then x, then z, as the view takes them:
-- of the ways to write it, the one nearest `near`.
local function degrees_of(R, near)
	local x = asin(max(-1, min(1, -R[2][3])))
	local y, z
	if abs(R[2][3]) > 0.9999 then
		-- Looking straight up or down, only one of the two turns counts.
		z = rad(near[3])
		local more = if R[2][3] < 0 then 1 else -1
		y = more * atan2(R[1][2], R[1][1]) + more * z
	else
		y, z = atan2(R[1][3], R[3][3]), atan2(R[2][1], R[2][2])
	end
	local best, least = nil, 1e9
	for _, way in { { deg(x), deg(y), deg(z) }, { 180 - deg(x), deg(y) + 180, deg(z) + 180 } } do
		local far = 0
		for i = 1, 3 do
			way[i] += 360 * floor((near[i] - way[i]) / 360 + 0.5)
			far += abs(way[i] - near[i])
		end
		if far < least then
			best, least = way, far
		end
	end
	return best
end

local function turn_by(degrees)
	local a, b, c = rad(degrees[1]), rad(degrees[2]), rad(degrees[3])
	local cx, sx, cy, sy, cz, sz = cos(a), sin(a), cos(b), sin(b), cos(c), sin(c)
	return {
		{ cy * cz + sy * sx * sz, sy * sx * cz - cy * sz, sy * cx },
		{ cx * sz, cx * cz, -sx },
		{ cy * sx * sz - sy * cz, sy * sz + cy * sx * cz, cy * cx },
	}
end

-- How far apart two turns are, in degrees.
local function apart(A, B)
	local on = dot(A[1], B[1]) + dot(A[2], B[2]) + dot(A[3], B[3])
	return deg(acos(max(-1, min(1, (on - 1) / 2))))
end

-- THE BLOW -------------------------------------------------------------

-- The moves `blow` is, by name, or nil when nothing starts with it.
local function moves_of(set, rules, blow: string)
	if blow == STRING then
		local best = Frames.best(set, rules)
		return if best.moves[1] then best.moves else nil
	end
	for _, link in set.start do
		if link.button == BLOWS[blow] and #link.when == 0 then
			return { link.to }
		end
	end
	return nil
end

-- The parts those moves go through, one after another, with when each
-- begins and ends in seconds. A follow-up starts as the blow before it ends.
local function parts_of(set, rules, names)
	local parts, now = {}, 0
	for at, name in names do
		local move = set.moves[name]
		local steps = { { "wind_up", move.wind }, { "strike", move.hit } }
		if at == #names then
			table.insert(steps, { "recover", move.rest })
		end
		for _, step in steps do
			local long = Core.ticks(rules, step[2] / rules.pace) / rules.rate
			table.insert(parts, { move = move, name = name, part = step[1], from = now, to = now + long })
			now += long
		end
	end
	return parts, now
end

-- How the weapon stands through the whole of it: moments with how it is
-- turned and where its own middle is, and the parts it is made of. It starts
-- upright, as the view opened it, and ends there.
local function moments_of(weapon, f, parts)
	local lie = Weapons.lie(weapon.values)
	local held = Weapons.shape(weapon.values, lie, Poses.WEAPONS[f.style])
	local size = max(0.001, weapon.values.size)
	local grip = lie.grip
	local rest = Poses.blow(parts[1].move, "recover", 1, Core.LEAD, false)
	local moments = {}
	local STILL = { 0, 0, 0, 1 }
	-- Where the part before left it, which the next eases out of.
	local left = { turn = STILL, x = 0, y = 0, f = 0 }
	for at, one in parts do
		local move = one.move
		local hand = if move.limb == "left" and held.left then -1 else 1
		local name = if hand > 0 then "right" else "left"
		local home = rest[name]
		local long = one.to - one.from
		local steps = max(2, floor(long * FINE + 0.5))
		one.first = #moments + (if at == 1 then 1 else 0)
		for step = if at == 1 then 0 else 1, steps do
			local u = step / steps
			local place = Poses.blow(move, one.part, u, Core.LEAD, false)[name]
			local tx, ty, tf, ex, ey, ef = Poses.weapon(held, move, one.part, u, Core.LEAD, false, hand, place[1], place[2], place[3])
			-- A person's ahead is the view's -z.
			local q = quaternion_of(laid(lie, { tx, ty, -tf }, { ex, ey, -ef }))
			local x, y, ahead = place[1] - home[1], place[2] - home[2], place[3] - home[3]
			if one.part == "wind_up" then
				local t = Poses.ease(u / 0.5)
				q = between(left.turn, q, t)
				x, y, ahead = Poses.mix(left.x, x, t), Poses.mix(left.y, y, t), Poses.mix(left.f, ahead, t)
			elseif one.part == "recover" then
				local t = Poses.ease((u - 0.45) / 0.55)
				q = between(q, STILL, t)
				x, y, ahead = x * (1 - t), y * (1 - t), ahead * (1 - t)
			end
			local R = turn_of(q)
			local gone = along(R, grip)
			table.insert(moments, {
				at = one.from + long * u,
				R = R,
				q = q,
				x = x, y = y, f = ahead,
				place = { grip[1] + x / size - gone[1], grip[2] + y / size - gone[2], grip[3] - ahead / size - gone[3] },
			})
		end
		one.last = #moments
		left = moments[#moments]
		left = { turn = left.q, x = left.x, y = left.y, f = left.f }
	end
	return moments, lie
end

-- The fewest of those moments that still move as all of them do, going
-- straight from each to the next.
local function poses_of(moments, slower: number, size: number)
	local near = { 0, 0, 0 }
	for _, one in moments do
		near = degrees_of(one.R, near)
		one.degrees = near
	end
	-- The moment between `a` and `b` furthest from where going straight
	-- between them would be, and how far.
	local function worst(a, b)
		local at, most = nil, 0
		local A, B = moments[a], moments[b]
		for i = a + 1, b - 1 do
			local one = moments[i]
			local t = (one.at - A.at) / (B.at - A.at)
			local way, off = {}, 0
			for k = 1, 3 do
				way[k] = Poses.mix(A.degrees[k], B.degrees[k], t)
				off = max(off, abs(Poses.mix(A.place[k], B.place[k], t) - one.place[k]))
			end
			-- A centimetre out of place in the hand shows as much as a degree.
			local far = max(apart(turn_by(way), one.R), off * size * 100)
			if far > most then
				at, most = i, far
			end
		end
		return { from = a, to = b, at = at, far = most }
	end
	local spans = { worst(1, #moments) }
	while #spans < MOST_POSES - 1 do
		local pick = 1
		for i, span in spans do
			if span.far > spans[pick].far then
				pick = i
			end
		end
		local span = spans[pick]
		if span.far <= CLOSE or span.at == nil then
			break
		end
		spans[pick] = worst(span.from, span.at)
		table.insert(spans, worst(span.at, span.to))
	end
	table.sort(spans, function(a, b)
		return a.from < b.from
	end)
	local poses = {}
	local function add(one)
		local position, rotation = {}, {}
		for k = 1, 3 do
			position[k], rotation[k] = floor(one.place[k] * 1000 + 0.5) / 1000, floor(one.degrees[k] * 10 + 0.5) / 10
		end
		table.insert(poses, { at = floor(one.at * slower * 1000 + 0.5) / 1000, position = position, rotation = rotation })
	end
	add(moments[1])
	for _, span in spans do
		add(moments[span.to])
	end
	return poses
end

-- The line its tip flies along in each blow, and what each blow does where
-- it starts to land.
local function lines_of(weapon, f, parts, moments, lie, slower: number)
	local drawings, blows = {}, 0
	for _, one in parts do
		blows += if one.part == "strike" then 1 else 0
	end
	local most = floor(MOST_PIECES / max(1, blows))
	local tip = lie.to or 0.9 / max(0.001, weapon.values.size)
	local function tip_at(one)
		local out = along(one.R, { lie.grip[1] + lie.ahead[1] * tip, lie.grip[2] + lie.ahead[2] * tip, lie.grip[3] + lie.ahead[3] * tip })
		for k = 1, 3 do
			out[k] = floor((out[k] + one.place[k]) * 1000 + 0.5) / 1000
		end
		return out
	end
	local colour = string.match(tostring(weapon.values.streak), "^#%x%x%x%x%x%x") or "#80bdff"
	for at, one in parts do
		if one.part == "strike" and one.move.limb ~= "foot" and one.move.limb ~= "body" then
			-- It is already coming round as its wind-up ends.
			local wind = parts[at - 1]
			local first = wind.last - floor((wind.last - wind.first) * Core.LEAD)
			local count = one.last - first
			local every = max(1, math.ceil(count / max(4, min(most, 48))))
			local points = {}
			for i = first, one.last - 1, every do
				table.insert(points, tip_at(moments[i]))
			end
			table.insert(points, tip_at(moments[one.last]))
			table.insert(drawings, {
				kind = "path", points = points, colour = colour,
				grows = { moments[first].at * slower, one.to * slower }, trail = 0.3 * slower,
			})
			local damage = one.move.damage * one.move.hits * f.rules.power
			table.insert(drawings, {
				kind = "label", at = tip_at(moments[wind.last]), colour = "#ffffff",
				text = string.sub(`{one.name} {Core.plain(floor(damage * 10 + 0.5) / 10)}`, 1, 32),
				during = { one.from * slower, min((one.to + 0.25), parts[#parts].to) * slower },
			})
		end
	end
	return drawings
end

local function hundredth(value: number): number
	return floor(value * 100 + 0.5) / 100
end

function run(input)
	local args = input.arguments or {}
	local weapon = Armoury.need(Armoury.meant(input))
	local blow = Common.given(args.blow) or "Light"
	if blow ~= STRING and not BLOWS[blow] then
		error(`Pick Light, Heavy, Special or {STRING}.`, 0)
	end
	local f = Common.armed(weapon)
	local names = moves_of(f.set, f.rules, blow)
	if names == nil then
		return { says = `{weapon.name} has no {string.lower(blow)} blow of its own. Its combos say what each button starts.`, reads = { clock = 1 } }
	end
	local parts, long = parts_of(f.set, f.rules, names)
	local slower = if args.slow == true then SLOWER else 1
	local moments, lie = moments_of(weapon, f, parts)

	local damage, reach = 0, 0
	for _, name in names do
		local move = f.set.moves[name]
		damage += move.damage * move.hits * f.rules.power
		reach = max(reach, move.reach * f.rules.reach)
	end
	local drawings = if args.show_path == false then nil else lines_of(weapon, f, parts, moments, lie, slower)
	if drawings and drawings[1] == nil then
		-- A kick or a charge: the weapon only comes along.
		drawings = nil
	end
	return {
		says = `{weapon.name}, {table.concat(names, ", ")}: {Core.plain(hundredth(damage))} damage, reaching {Core.plain(hundredth(reach))} m, {Core.plain(hundredth(long))} seconds from start to end.`,
		drawings = drawings,
		reads = {
			damage = floor(damage * 10 + 0.5) / 10,
			reach = hundredth(reach),
			wind_up = hundredth(parts[1].to),
			lasts = hundredth(long),
			clock = floor(long * slower * 1000 + 0.5) / 1000,
		},
		stage = { moves = poses_of(moments, slower, weapon.values.size) },
	}
end
