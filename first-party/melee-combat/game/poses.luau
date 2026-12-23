-- What a blow and the body making it look like, worked out from numbers
-- alone: where a blade or a fist is along its swing, where the hands and
-- feet go, which way the chest turns and how a burst of sparks flies.
-- Nothing here names an engine, like `core.luau`.
--
-- Places are a person's, 1.8 metres tall: `x` to the right, `y` up from
-- the feet and `f` ahead, in metres. Whoever draws them scales them.

local Poses = {}

local cos, floor, max, min = math.cos, math.floor, math.max, math.min
local rad, sin, sqrt = math.rad, math.sin, math.sqrt
local PI = math.pi

local function mix(a, b, t)
	return a + (b - a) * t
end

local function clamp(t)
	return max(0, min(1, t))
end

-- Starts at once and settles, as a blow does.
local function out(t)
	t = 1 - clamp(t)
	return 1 - t * t * t
end

-- Starts and ends gently.
local function ease(t)
	t = clamp(t)
	return t * t * (3 - 2 * t)
end
Poses.ease, Poses.out, Poses.mix = ease, out, mix

-- SWINGS ---------------------------------------------------------------

local POKES = 4

-- Where the end of a blade, a fist or a foot is, `u` of the way through
-- its blow. `side` is 1 for the right hand and -1 for the left.
local EDGE = {
	straight = function(side, u, reach)
		return side * 0.14 * (1 - u), 1.32, mix(0.3, reach, out(u))
	end,
	swing = function(side, u, reach, half)
		local a = side * half * (1 - 2 * u)
		return sin(a) * reach, mix(1.42, 1, u), cos(a) * reach
	end,
	back = function(side, u, reach, half)
		local a = -side * half * (1 - 2 * u)
		return sin(a) * reach, mix(1.02, 1.42, u), cos(a) * reach
	end,
	rise = function(side, u, reach)
		local a = mix(-0.95, 1.35, u)
		return side * mix(0.45, -0.2, u), 1.05 + sin(a) * reach * 0.85, cos(a) * reach
	end,
	over = function(side, u, reach)
		local a = mix(2, -0.6, u)
		return side * mix(0.2, -0.05, u), 1.25 + sin(a) * reach * 0.9, cos(a) * reach
	end,
	low = function(side, u, reach, half)
		local a = side * half * (1 - 2 * u)
		return sin(a) * reach, 0.22, cos(a) * reach
	end,
	spin = function(side, u, reach)
		local a = side * PI * (1 - 2 * u)
		return sin(a) * reach, 1.08, cos(a) * reach
	end,
	flurry = function(side, u, reach)
		local poke = min(POKES - 1, floor(u * POKES))
		local along = u * POKES - poke
		local hand = if poke % 2 == 0 then side else -side
		return hand * 0.16, 1.2 + 0.09 * (poke % 3), mix(0.4, reach, sin(along * PI))
	end,
}

-- Half the angle a drawn swing covers, never so narrow it can't be seen
-- nor so wide it starts behind the back.
local function half_of(arc)
	return rad(max(60, min(210, arc)) / 2)
end

function Poses.edge(path, side, u, reach, arc)
	return (EDGE[path] or EDGE.straight)(side, clamp(u), reach, half_of(arc))
end

local ROUND = { swing = true, back = true, rise = true, over = true, low = true, spin = true }

-- The streak a blow leaves in the air: a list of short pieces from the
-- newest to the oldest, each with its middle (x, y, f), the way it runs
-- (tx, ty, tf), the way its width lies (rx, ry, rf), how long and how wide
-- it is, and `age` from 0 at the edge to 1 at its tail. `left` runs from 1
-- as the blow ends to 0 when its streak is gone.
local PIECES = 11
function Poses.swoosh(move, side, u, left)
	local pieces = {}
	local round = ROUND[move.path]
	-- The edge flies past what it hits and slows, so the streak is widest
	-- in the middle of the blow.
	local head = clamp(u)
	local span = if move.path == "spin" then 0.5 else if round then 0.62 else 0.5
	local tail = max(0, head - span * left)
	if head - tail < 0.02 then
		return pieces
	end
	local n = if round then PIECES else 4
	local px, py, pf = Poses.edge(move.path, side, head, move.reach, move.arc)
	for i = 1, n do
		local at = mix(head, tail, i / n)
		local x, y, f = Poses.edge(move.path, side, at, move.reach, move.arc)
		local tx, ty, tf = px - x, py - y, pf - f
		local long = sqrt(tx * tx + ty * ty + tf * tf)
		if long > 0.001 then
			local mx, my, mf = (px + x) / 2, (py + y) / 2, (pf + f) / 2
			-- Its width runs back towards the shoulder.
			local rx, ry, rf = mx * 0.9, my - 1.2, mf
			local wide = max(0.001, sqrt(rx * rx + ry * ry + rf * rf))
			local age = (i - 0.5) / n
			pieces[#pieces + 1] = {
				x = mx, y = my, f = mf,
				tx = tx / long, ty = ty / long, tf = tf / long,
				rx = rx / wide, ry = ry / wide, rf = rf / wide,
				long = long * 1.12,
				wide = (if round then 0.34 * move.reach else 0.1) * (1 - age) * (0.35 + 0.65 * left),
				age = age,
			}
		end
		px, py, pf = x, y, f
	end
	return pieces
end

-- BURSTS ---------------------------------------------------------------

-- What each kind of burst is: its spikes, how far they fly in metres, how
-- long it lasts in seconds, how much of a circle or a ball they fill, and
-- whether a ring runs out from it. The numbers are a fighter's: hit 1,
-- heavy 2, blocked 3, parried 4, broken 5.
local BURSTS = {
	{ spikes = 9, far = 0.5, long = 0.2, wide = 0.045, life = 0.2, spread = 1, ring = false },
	{ spikes = 13, far = 0.95, long = 0.4, wide = 0.075, life = 0.3, spread = 1, ring = true },
	{ spikes = 9, far = 0.55, long = 0.16, wide = 0.03, life = 0.22, spread = 0.6, ring = false },
	{ spikes = 12, far = 1.1, long = 0.45, wide = 0.05, life = 0.36, spread = 1, ring = true },
	{ spikes = 15, far = 1.1, long = 0.22, wide = 0.11, life = 0.42, spread = 0.9, ring = true },
}
Poses.BURSTS = BURSTS

-- The spikes of a burst `t` of the way through its life, each with the way
-- it flies (x, y, z), how far out its middle is, and its length and width.
-- `seed` turns each burst its own way. A flat game's lie in its plane.
function Poses.burst(kind, t, seed, flat)
	local burst = BURSTS[kind]
	local spikes = {}
	local go, fade = out(t), 1 - t * t
	for i = 1, burst.spikes do
		-- Turned by the golden angle, so no two lie together.
		local a = (i + seed * 0.37) * 2.39996
		local x, y, z
		if flat then
			x, y, z = cos(a), sin(a), 0
		else
			y = 1 - 2 * (i - 0.5) / burst.spikes
			local wide = sqrt(1 - y * y)
			x, z = cos(a) * wide, sin(a) * wide
		end
		local far = burst.far * (0.55 + 0.45 * ((i * 7 + seed) % 5) / 4)
		spikes[i] = {
			x = x, y = y, z = z,
			out = far * go,
			long = burst.long * fade * (1 - 0.4 * go),
			wide = burst.wide * fade,
		}
	end
	return spikes, burst.ring and { out = burst.far * 1.15 * go, wide = burst.wide * 0.7 * (1 - t) } or nil
end

-- BODIES ---------------------------------------------------------------

-- Where the hands rest between blows: up in front of the chin, the left
-- one a little ahead.
local GUARD = { x = 0.17, y = 1.36, f = 0.3, ahead = 0.1 }

local function hand_at_rest(side)
	return side * GUARD.x, GUARD.y, GUARD.f + (if side < 0 then GUARD.ahead else 0)
end

-- A hand on its way to a far place: along the line from its own shoulder,
-- no further than an arm.
local ARM = 0.6
local function arm_to(side, x, y, f, most)
	local sx, sy = side * 0.18, 1.42
	local dx, dy, df = x - sx, y - sy, f
	local far = max(0.001, sqrt(dx * dx + dy * dy + df * df))
	local go = min(far, most or ARM) / far
	return sx + dx * go, sy + dy * go, df * go
end

-- The same for a foot, from the hip.
local LEG = 0.86
local function leg_to(side, x, y, f)
	local sx, sy = side * 0.1, 0.95
	local dx, dy, df = x - sx, y - sy, f
	local far = max(0.001, sqrt(dx * dx + dy * dy + df * df))
	local go = min(far, LEG) / far
	return sx + dx * go, sy + dy * go, df * go
end

-- Where a hand is drawn back to before each kind of blow.
local DRAWN = {
	straight = { 0.3, 1.22, -0.12 },
	swing = { 0.62, 1.38, 0.02 },
	back = { -0.3, 1.18, 0.22 },
	rise = { 0.42, 0.72, 0 },
	over = { 0.2, 1.92, -0.05 },
	low = { 0.55, 0.9, 0.05 },
	spin = { -0.35, 1.15, 0.25 },
	flurry = { 0.26, 1.24, 0.02 },
}

-- How the chest turns through a blow: degrees to the side of the hand that
-- makes it, and degrees down, drawn back and followed through.
local TURNS = {
	straight = { 34, -30, 0, 6 },
	swing = { 42, -38, -2, 6 },
	back = { -40, 34, 4, -2 },
	rise = { 24, -18, 26, -14 },
	over = { 14, -10, -16, 32 },
	low = { 34, -30, 26, 26 },
	spin = { -40, 40, 6, 6 },
	flurry = { 14, -14, 4, 8 },
}

-- A place two metres from the chest, `turn` degrees to the right and
-- `down` degrees below level, for the chest to look at.
local function looking(turn, down)
	local a, b = rad(turn), rad(down)
	return { sin(a) * cos(b) * 2, 1.25 - sin(b) * 2, cos(a) * cos(b) * 2 }
end

local function blend(a, b, t)
	return { mix(a[1], b[1], t), mix(a[2], b[2], t), mix(a[3], b[3], t) }
end

-- The pose for one moment of a blow: a table of places for whichever of
-- `chest` (where it looks), `right`, `left`, `right_foot` and `left_foot`
-- the pose moves. The rest stay as the model's own animation has them.
-- `part` is "wind_up", "strike" or "recover" and `u` how far through it.
-- With `turned` the whole body is spun by whoever draws it, so a spin's
-- hands stay out ahead of the chest.
function Poses.blow(move, part, u, turned)
	local side = if move.limb == "left" then -1 else 1
	local path = move.path
	local pose = {}
	local turns = TURNS[path] or TURNS.straight
	local foot = move.limb == "foot"
	local lean = if foot then -14 else 0
	local from = { side * turns[1], turns[3] + lean }
	local to = { side * turns[2], turns[4] + lean }
	if move.limb == "body" and path == "straight" then
		-- A shoulder charge leads with the shoulder.
		from, to = { 20, 18 }, { -48, 24 }
	end
	local a, b
	if part == "wind_up" then
		local t = ease(u * 1.25)
		a, b = from[1] * t, from[2] * t
	elseif part == "strike" then
		local t = out(u * 1.15)
		a, b = mix(from[1], to[1], t), mix(from[2], to[2], t)
	else
		local t = 1 - ease(u)
		a, b = to[1] * t, to[2] * t
	end
	pose.chest = looking(a, b)

	-- The limb that lands it.
	local function through(limb_side, late)
		local x, y, f
		if path == "spin" and turned then
			x, y, f = limb_side * 0.75, 1.2, 0.45
		else
			x, y, f = Poses.edge(path, side, clamp((u - late) / (1 - late)), move.reach, move.arc)
		end
		return x, y, f
	end
	if foot then
		local rest = { 0.12, 0.09, 0.02 }
		local drawn = if path == "low" then { 0.34, 0.24, 0.05 } else { 0.16, 0.62, 0.22 }
		if part == "wind_up" then
			pose.right_foot = blend(rest, drawn, ease(u))
		elseif part == "strike" then
			local x, y, f = through(1, 0)
			local high = if path == "low" then 0.16 else y - 0.3
			local x1, y1, f1 = leg_to(1, x, high, f)
			pose.right_foot = blend(drawn, { x1, y1, f1 }, out(u * 2))
		else
			local x, y, f = Poses.edge(path, side, 1, move.reach, move.arc)
			local x1, y1, f1 = leg_to(1, x, if path == "low" then 0.16 else y - 0.3, f)
			pose.right_foot = blend({ x1, y1, f1 }, rest, ease(u * 1.3))
		end
		pose.right = { hand_at_rest(1) }
		pose.left = { hand_at_rest(-1) }
		return pose
	end
	local hands = if move.limb == "both" or move.limb == "body" then { 1, -1 } else { side }
	pose.right = { hand_at_rest(1) }
	pose.left = { hand_at_rest(-1) }
	for _, hand in ipairs(hands) do
		local rest = { hand_at_rest(hand) }
		local place
		if move.limb == "body" and path == "straight" then
			place = { hand * 0.12, 1.2, 0.24 }
		else
			local drawn = DRAWN[path] or DRAWN.straight
			-- Both hands on one haft: the other follows the first.
			local across = if #hands > 1 then side * (0.1 * hand) else 0
			local back = { side * drawn[1] + across, drawn[2] - (if hand ~= side then 0.12 else 0), drawn[3] }
			if part == "wind_up" then
				place = blend(rest, back, ease(u * 1.2))
			elseif part == "strike" then
				local x, y, f = through(hand, if hand == side then 0 else 0.04)
				if path == "flurry" and hand ~= side then
					x = -x
				end
				local x1, y1, f1 = arm_to(hand, x + across, y, f)
				place = blend(back, { x1, y1, f1 }, out(u * 4))
			else
				local x, y, f = Poses.edge(path, side, 1, move.reach, move.arc)
				if path == "spin" and turned then
					x, y, f = hand * 0.75, 1.2, 0.45
				end
				local x1, y1, f1 = arm_to(hand, x + across, y, f)
				place = blend({ x1, y1, f1 }, rest, ease(u * 1.2))
			end
		end
		if hand > 0 then
			pose.right = place
		else
			pose.left = place
		end
	end
	return pose
end

-- Holding a guard: hands up and close, chest a little side on. `hit` runs
-- from 1 the moment a blow lands on it to 0.
function Poses.guard(hit)
	local give = 0.16 * hit
	return {
		chest = looking(-16, 8 - 14 * hit),
		right = { 0.12, 1.42, 0.3 - give },
		left = { -0.13, 1.4, 0.36 - give },
	}
end

-- Turning a blow aside: both hands sweep across and out.
function Poses.parry(t)
	local go = out(t * 1.4) * (1 - ease(t * 1.2 - 0.2))
	return {
		chest = looking(mix(-16, 26, go), mix(8, 2, go)),
		right = { mix(0.12, 0.44, go), mix(1.42, 1.5, go), mix(0.3, 0.44, go) },
		left = { mix(-0.13, 0.2, go), mix(1.4, 1.44, go), mix(0.36, 0.5, go) },
	}
end

-- Struck: the chest goes the way it was pushed, `away` and `aside` being
-- that way ahead and to the right (each -1 to 1), and the hands drop.
function Poses.hurt(u, away, aside, much)
	local go = out(u * 5) * (1 - ease(u)) * much
	return {
		chest = looking(-aside * 30 * go, away * 34 * go),
		right = { 0.3, mix(1.36, 1.02, go), mix(0.3, 0.16, go) },
		left = { -0.32, mix(1.36, 0.98, go), mix(0.36, 0.2, go) },
	}
end

-- Off its balance: bent over and swaying, arms hanging.
function Poses.broken(u, seconds)
	local go = min(1, u * 8) * (1 - ease((u - 0.8) * 5))
	local sway = sin(seconds * 5)
	return {
		chest = looking(12 * sway * go, (34 + 5 * sin(seconds * 3.1)) * go),
		right = { 0.26 + 0.05 * sway, mix(1.3, 0.78, go), mix(0.3, 0.26, go) },
		left = { -0.26 + 0.05 * sway, mix(1.3, 0.74, go), mix(0.36, 0.3, go) },
	}
end

-- A roll: everything drawn in. The whole body is turned over by whoever
-- draws it. A step only leans and brings the hands up.
function Poses.dodge(u, ahead, aside, rolls)
	local go = min(1, u * 6) * (1 - ease((u - 0.7) / 0.3))
	if not rolls then
		return {
			chest = looking(aside * 24 * go, ahead * 26 * go),
			right = { hand_at_rest(1) },
			left = { hand_at_rest(-1) },
		}
	end
	return {
		chest = looking(0, 38 * go),
		right = { 0.2, mix(1.36, 0.85, go), 0.34 },
		left = { -0.2, mix(1.36, 0.85, go), 0.34 },
		right_foot = { 0.12, mix(0.09, 0.5, go), mix(0.02, 0.2, go) },
		left_foot = { -0.12, mix(0.09, 0.5, go), mix(0.02, 0.2, go) },
	}
end

-- How far the whole body is turned over (radians, towards the way it goes)
-- and how far its hips drop (metres) in a roll, a fall or getting up.
function Poses.over_in_roll(u)
	return 2 * PI * ease(u * 1.12), 0.52 * sin(PI * clamp(u * 1.05))
end

function Poses.over_in_fall(since, left)
	local lies = ease(since / 0.38)
	if left < 0.5 then
		lies *= ease(left / 0.5)
	end
	return PI / 2 * 0.97 * lies, 0.82 * lies
end

-- The rest of a body lying down: arms out to its sides.
function Poses.lying(since)
	local go = ease(since / 0.38)
	return {
		right = { mix(0.3, 0.55, go), 1.2, 0.02 },
		left = { mix(-0.3, -0.55, go), 1.15, 0.02 },
	}
end

return table.freeze(Poses)
