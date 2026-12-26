-- What a blow and the body making it look like, worked out from numbers
-- alone: where a blade or a fist is along its swing, where the hands and
-- feet go, which way the chest turns and how a burst of sparks flies.
-- Nothing here names an engine, like `core.luau`.
--
-- Places are a person's, 1.8 metres tall: `x` to the right, `y` up from
-- the feet and `f` ahead, in metres. Whoever draws them scales them.

local Poses = {}

local abs, cos, floor, max, min = math.abs, math.cos, math.floor, math.max, math.min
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

local function straightened(x, y, f)
	local long = max(0.001, sqrt(x * x + y * y + f * f))
	return x / long, y / long, f / long
end

-- How wide a streak is, `t` of the way from its newest place to its tail:
-- it opens at once from the blade and closes to a point.
local function tapers(t)
	return (1 - t) ^ 1.25
end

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
		return sin(a) * reach, mix(1.85, 0.72, u), cos(a) * reach
	end,
	back = function(side, u, reach, half)
		local a = -side * half * (1 - 2 * u)
		return sin(a) * reach, mix(0.72, 1.82, u), cos(a) * reach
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
	-- All the way round, from the side it is held out on.
	spin = function(side, u, reach)
		local a = side * (PI / 3 - 2 * PI * u)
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

-- How far along its path a blow is as it lands: the wind-up brings it that
-- far, and the blow itself carries it past.
local MEETS = { straight = 0.55, swing = 0.4, back = 0.4, rise = 0.45, over = 0.62, low = 0.4, spin = 0.17, flurry = 0.12 }

-- How far along its path a blow is, or nil before it starts, and how far
-- drawn back it is until then, both from 0 to 1. `lead` is the share of the
-- wind-up it is already coming round in.
function Poses.along(path, part, u, lead)
	if part == "recover" then
		return 1, 1
	end
	local meets = MEETS[path] or MEETS.straight
	if part == "strike" then
		return mix(meets, 1, clamp(u)), 1
	end
	local t = (u - (1 - lead)) / lead
	if t > 0 then
		return meets * t * t, 1
	end
	return nil, ease(u / (1 - lead) * 1.1)
end

local ROUND = { swing = true, back = true, rise = true, over = true, low = true, spin = true }

-- The streak a blow leaves in the air, as a ribbon: places from the newest
-- to the oldest, each with where its outer edge is (x, y, f), the way in
-- across it (ix, iy, if_) and how wide it is there, which comes to nothing at
-- its tail. `left` runs from 1 as the blow ends to 0 when its streak is
-- gone.
local PLACES = 14
function Poses.swoosh(move, side, u, left)
	local ribbon = {}
	local round = ROUND[move.path]
	-- The edge flies past what it hits and slows, so the streak is widest
	-- in the middle of the blow.
	local head = clamp(u)
	local span = if move.path == "spin" then 0.5 else if round then 0.62 else 0.5
	local tail = max(0, head - span * left)
	if head - tail < 0.02 then
		return ribbon
	end
	local n = if round then PLACES else 4
	local across = (if round then 0.34 * move.reach else 0.1) * (0.35 + 0.65 * left)
	for i = 0, n do
		local x, y, f = Poses.edge(move.path, side, mix(head, tail, i / n), move.reach, move.arc)
		-- Its width runs back towards the shoulder.
		local ix, iy, if_ = straightened(-x * 0.9, 1.2 - y, -f)
		if not round then
			-- A straight blow's stands on edge.
			ix, iy, if_ = 0, -1, 0
		end
		ribbon[i + 1] = { x = x, y = y, f = f, ix = ix, iy = iy, if_ = if_, wide = across * tapers(i / n) }
	end
	return ribbon
end

-- BURSTS ---------------------------------------------------------------

-- What each kind of burst is: its spikes, how far they fly and how long and
-- wide they are in metres, how long it lasts in seconds, how far the flash
-- at its middle reaches, and whether a ring runs out from it. The numbers are a fighter's: hit 1,
-- heavy 2, blocked 3, parried 4, broken 5.
local BURSTS = {
	{ spikes = 10, far = 0.55, long = 0.32, wide = 0.026, life = 0.2, flash = 0.5, ring = false },
	{ spikes = 15, far = 0.95, long = 0.58, wide = 0.036, life = 0.3, flash = 0.95, ring = true },
	{ spikes = 10, far = 0.6, long = 0.24, wide = 0.02, life = 0.22, flash = 0.4, ring = false },
	{ spikes = 14, far = 1.1, long = 0.62, wide = 0.026, life = 0.36, flash = 1.1, ring = true },
	{ spikes = 17, far = 1.1, long = 0.34, wide = 0.055, life = 0.42, flash = 0.9, ring = true },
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
-- `part` is "wind_up", "strike" or "recover", `u` how far through it and
-- `lead` as `Poses.along` takes it. With `turned` the whole body is spun by
-- whoever draws it, so a spin's hands stay out ahead of the chest.
function Poses.blow(move, part, u, lead, turned)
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
	local on, drawn = Poses.along(path, part, u, lead)
	-- How far it has come from where it was drawn back to.
	local gone = if on then clamp(on / (MEETS[path] or MEETS.straight)) else 0
	local a, b
	if on == nil then
		a, b = from[1] * drawn, from[2] * drawn
	elseif part ~= "recover" then
		local t = out(on * 1.1)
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
			x, y, f = Poses.edge(path, side, (on - late) / (1 - late), move.reach, move.arc)
		end
		return x, y, f
	end
	if foot then
		local rest = { 0.12, 0.09, 0.02 }
		local raised = if path == "low" then { 0.34, 0.24, 0.05 } else { 0.16, 0.62, 0.22 }
		if on == nil then
			pose.right_foot = blend(rest, raised, drawn)
		elseif part ~= "recover" then
			local x, y, f = through(1, 0)
			local high = if path == "low" then 0.16 else y - 0.3
			local x1, y1, f1 = leg_to(1, x, high, f)
			pose.right_foot = blend(raised, { x1, y1, f1 }, gone)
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
			local held = DRAWN[path] or DRAWN.straight
			-- Both hands on one haft: the other follows the first.
			local across = if #hands > 1 then side * (0.1 * hand) else 0
			local back = { side * held[1] + across, held[2] - (if hand ~= side then 0.12 else 0), held[3] }
			if on == nil then
				place = blend(rest, back, drawn)
			elseif part ~= "recover" then
				local x, y, f = through(hand, if hand == side then 0 else 0.04)
				if path == "flurry" and hand ~= side then
					x = -x
				end
				local x1, y1, f1 = arm_to(hand, x + across, y, f)
				place = blend(back, { x1, y1, f1 }, gone)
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

-- Ready for a fight and not yet doing anything: hands up, chest a little
-- side on, breathing.
function Poses.stance(seconds)
	local breath = 0.012 * sin(seconds * 2.2)
	return {
		chest = looking(-10, 4),
		right = { 0.2, 1.24 + breath, 0.3 },
		left = { -0.18, 1.28 + breath, 0.36 },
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
		chest = looking(-aside * 46 * go, (away * 34 + abs(aside) * 12) * go),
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

-- How far a body bends in a roll, in degrees, and how drawn in it is on the
-- way through it, 0 to 1.
local TUCK = 60
local function tucked(u)
	return min(1, u * 6) * (1 - ease((u - 0.7) / 0.3))
end

-- A roll: everything drawn in. The whole body is turned over by whoever
-- draws it. A step only leans and brings the hands up.
function Poses.dodge(u, ahead, aside, rolls)
	local go = tucked(u)
	if not rolls then
		return {
			chest = looking(aside * 24 * go, ahead * 26 * go),
			right = { hand_at_rest(1) },
			left = { hand_at_rest(-1) },
		}
	end
	return {
		chest = looking(0, TUCK * go),
		right = { 0.2, mix(1.36, 0.85, go), 0.34 },
		left = { -0.2, mix(1.36, 0.85, go), 0.34 },
		right_foot = { 0.12, mix(0.09, 0.5, go), mix(0.02, 0.2, go) },
		left_foot = { -0.12, mix(0.09, 0.5, go), mix(0.02, 0.2, go) },
	}
end

-- How far the hips of a body turned over by `angle` come down for it to
-- lie on the ground and not in it. `parts` are the places on it that could
-- touch first, three numbers each: how far above its hips, how far out the
-- way it goes and how far round that it reaches, in metres.
local HIPS = 0.95
local function settled(angle, parts)
	local up, along = cos(angle), sin(angle)
	local under = 0
	for i = 1, #parts, 3 do
		under = max(under, parts[i + 1] * along + parts[i + 2] * abs(along) - parts[i] * up)
	end
	return HIPS - under
end

-- How far the whole body is turned over (radians, towards the way it goes)
-- and how far its hips drop (metres) in a roll, a fall or getting up. It
-- faces the way it goes at `ahead` 1 and away from it at -1.
function Poses.over_in_roll(u, ahead)
	local over, go = 2 * PI * ease(u * 1.12), tucked(u)
	local bent = rad(TUCK * go)
	-- Its feet, its head and its back.
	return over,
		settled(over, {
			0.41 * go - HIPS,
			ahead * 0.2 * go,
			0.1,
			0.2 + 0.6 * cos(bent),
			ahead * 0.6 * sin(bent),
			0.05,
			0.3,
			0,
			0.13,
		})
end

function Poses.over_in_fall(since, left, ahead)
	local lies = ease(since / 0.38)
	if left < 0.5 then
		lies *= ease(left / 0.5)
	end
	local over = PI / 2 * 0.97 * lies
	-- It goes over on its heels or its toes, and ends flat on its back or
	-- its front.
	return over, settled(over, { -HIPS, 0, 0.11 + 0.03 * ahead, 0.2, 0, 0.12 })
end

-- The rest of a body lying down: arms out to its sides.
function Poses.lying(since)
	local go = ease(since / 0.38)
	return {
		right = { mix(0.3, 0.55, go), 1.2, 0.02 },
		left = { mix(-0.3, -0.55, go), 1.15, 0.02 },
	}
end

-- WEAPONS --------------------------------------------------------------

-- What each style fights with, for a fighter whose game gives it nothing
-- to hold. A weapon is a few pieces along one line out of the hand: where
-- a piece starts and ends in metres from the grip, how wide and how thick
-- it is, and what it is made of. A piece with `across` lies over the line,
-- as a sword's guard does, and one with `aside` sits that far to the side
-- its edge leads, as an axe's blade does. `points` is where it points while the hands are
-- up (right, up, ahead) and `hangs` where it does with the arms down.
local UP, HANGING = { -0.32, 0.78, 0.55 }, { 0.12, -0.5, 0.85 }
local function sword(long, wide, grip, guard)
	return {
		{ from = -grip, to = 0.05, wide = 0.035, thick = 0.035, of = "grip" },
		{ from = -grip - 0.045, to = -grip, wide = 0.055, thick = 0.055, of = "gold" },
		{ from = 0.05, to = 0.085, across = guard, thick = 0.045, of = "gold" },
		{ from = 0.085, to = long * 0.86, wide = wide, thick = 0.014, of = "steel" },
		{ from = long * 0.86, to = long * 0.95, wide = wide * 0.66, thick = 0.012, of = "steel" },
		{ from = long * 0.95, to = long, wide = wide * 0.3, thick = 0.01, of = "steel" },
		{ from = 0.085, to = long * 0.84, wide = wide * 0.22, thick = 0.02, of = "shine" },
	}
end
local DAGGER = sword(0.42, 0.045, 0.07, 0.12)
local WEAPONS = {
	sword = { right = sword(0.98, 0.058, 0.1, 0.22), points = UP, hangs = HANGING },
	greatsword = { right = sword(1.45, 0.095, 0.28, 0.34), points = { -0.3, 0.85, 0.42 }, hangs = { 0.14, -0.42, -0.9 } },
	daggers = { right = DAGGER, left = DAGGER, points = { -0.4, 0.5, 0.75 }, hangs = HANGING },
	sword_and_shield = { right = sword(0.84, 0.062, 0.09, 0.2), shield = true, points = UP, hangs = HANGING },
	spear = {
		right = {
			{ from = -0.75, to = 1.2, wide = 0.034, thick = 0.034, of = "wood" },
			{ from = 1.14, to = 1.24, wide = 0.05, thick = 0.05, of = "gold" },
			{ from = 1.24, to = 1.44, wide = 0.085, thick = 0.018, of = "steel" },
			{ from = 1.44, to = 1.56, wide = 0.045, thick = 0.014, of = "steel" },
		},
		points = { -0.16, 0.2, 1 }, hangs = { 0.02, 1, 0.12 },
	},
	hammer = {
		right = {
			{ from = -0.3, to = 0.86, wide = 0.042, thick = 0.042, of = "wood" },
			{ from = -0.26, to = 0.1, wide = 0.05, thick = 0.05, of = "grip" },
			{ from = 0.72, to = 0.92, across = 0.42, thick = 0.19, of = "steel" },
			{ from = 0.7, to = 0.94, across = 0.1, thick = 0.215, of = "gold" },
		},
		points = { -0.3, 0.85, 0.42 }, hangs = { 0.12, -0.6, 0.78 },
	},
	axe = {
		right = {
			{ from = -0.18, to = 0.62, wide = 0.036, thick = 0.032, of = "wood" },
			{ from = -0.14, to = 0.07, wide = 0.044, thick = 0.04, of = "grip" },
			{ from = 0.45, to = 0.58, across = 0.11, thick = 0.052, of = "steel" },
			{ from = 0.44, to = 0.59, across = 0.09, aside = 0.09, thick = 0.032, of = "steel" },
			{ from = 0.4, to = 0.62, across = 0.05, aside = 0.15, thick = 0.018, of = "steel" },
			{ from = 0.38, to = 0.64, across = 0.016, aside = 0.18, thick = 0.012, of = "shine" },
		},
		points = UP, hangs = { 0.12, -0.6, 0.78 },
	},
	staff = {
		right = {
			{ from = -0.85, to = 0.95, wide = 0.038, thick = 0.038, of = "wood" },
			{ from = -0.12, to = 0.12, wide = 0.046, thick = 0.046, of = "grip" },
			{ from = -0.87, to = -0.73, wide = 0.05, thick = 0.05, of = "gold" },
			{ from = 0.83, to = 0.97, wide = 0.05, thick = 0.05, of = "gold" },
		},
		points = { -0.55, 0.62, 0.55 }, hangs = { 0.02, 1, 0.12 },
	},
}
Poses.WEAPONS = WEAPONS

-- Between two ways, through the near side.
local function swung(a, b, t)
	return straightened(mix(a[1], b[1], t), mix(a[2], b[2], t), mix(a[3], b[3], t))
end

-- Where a weapon is drawn back to before each kind of blow, for the side
-- of the hand that holds it.
local COCKED = {
	straight = { 0.05, 0.02, 1 },
	swing = { 0.55, 0.5, -0.65 },
	back = { -0.75, 0.25, -0.35 },
	rise = { 0.35, -0.75, -0.4 },
	over = { 0.1, 0.65, -0.75 },
	low = { 0.85, -0.25, -0.3 },
	spin = { -0.8, 0.1, -0.2 },
	flurry = { 0, 0.05, 1 },
}

-- The way a weapon points (right, up, ahead) at one moment, from the hand
-- `hand` (1 right, -1 left) at `hx, hy, hf`, and the way its edge leads.
-- `part`, `u`, `lead` and `turned` are as `Poses.blow` takes them.
function Poses.weapon(weapon, move, part, u, lead, turned, hand, hx, hy, hf)
	local up = { weapon.points[1] * hand, weapon.points[2], weapon.points[3] }
	if move and move.limb ~= "foot" and move.limb ~= "body" then
		local side = if move.limb == "left" then -1 else 1
		local path = move.path
		local cocked = COCKED[path] or COCKED.straight
		local back = { cocked[1] * side, cocked[2], cocked[3] }
		local swings = move.limb == "both" or side == hand or path == "flurry" or path == "spin"
		if swings then
			local on, drawn = Poses.along(path, part, u, lead)
			-- Held out to the side when the body does the turning.
			local at = if path == "spin" and turned then 0 else on or 0
			local x, y, f = Poses.edge(path, side, at, move.reach, move.arc)
			if path == "flurry" then
				x, f = hand * 0.1, max(f, 1)
			end
			local tx, ty, tf = straightened(x - hx, y - hy, f - hf)
			local x1, y1, f1 = Poses.edge(path, side, min(1, at + 0.04), move.reach, move.arc)
			local x0, y0, f0 = Poses.edge(path, side, max(0, at - 0.04), move.reach, move.arc)
			local ex, ey, ef = straightened(x1 - x0, y1 - y0, f1 - f0)
			if on == nil then
				tx, ty, tf = swung(up, back, drawn)
			elseif part ~= "recover" then
				tx, ty, tf = swung(back, { tx, ty, tf }, clamp(on / (MEETS[path] or MEETS.straight) * 1.6))
			else
				tx, ty, tf = swung({ tx, ty, tf }, up, ease(u * 1.2))
			end
			return tx, ty, tf, ex, ey, ef
		end
	end
	local way = up
	if part == "guard" then
		-- Held across, ahead of the face.
		way = { -0.88 * hand, 0.42, 0.22 }
	elseif part == "parry" then
		way = { mix(-0.88, 0.62, out(u * 2)) * hand, 0.6, mix(0.22, 0.5, out(u * 2)) }
	elseif part == "hurt" then
		way = { swung(up, { 0.35 * hand, -0.2, 0.9 }, out(u * 5) * (1 - ease(u))) }
	elseif part == "broken" or part == "down" then
		way = { swung(up, { 0.15 * hand, -0.75, 0.6 }, min(1, u * 8)) }
	elseif part == "dodge" then
		way = { 0.3 * hand, 0.1, 0.95 }
	elseif part == "hangs" then
		way = { weapon.hangs[1] * hand, weapon.hangs[2], weapon.hangs[3] }
	end
	local x, y, f = straightened(way[1], way[2], way[3])
	-- Its edge leads ahead, or up when it points ahead.
	if abs(f) > 0.8 then
		return x, y, f, 0, 1, 0
	end
	return x, y, f, 0, 0, 1
end

-- TRAILS ---------------------------------------------------------------

-- Which part of a blow is `on` of the way along its path, and how far
-- through that part: `Poses.along` the other way round.
local function moment(path, on, lead)
	local meets = MEETS[path] or MEETS.straight
	if on < meets then
		return "wind_up", 1 - lead + lead * sqrt(on / meets)
	end
	return "strike", (on - meets) / (1 - meets)
end

-- How much of a weapon's length its streak covers, from the tip back.
local COVERS = 0.62

-- The streak of the weapon itself, or of the bare hand or foot without one:
-- a ribbon as `Poses.swoosh` answers, from where it is now back to where it
-- was, so the streak always starts at the blade. `u`, `lead`, `turned` and
-- `hand` are as `Poses.blow` and `Poses.weapon` take them.
function Poses.trail(weapon, move, u, left, lead, turned, hand)
	local ribbon = {}
	local path = move.path
	local round = ROUND[path]
	local head = clamp(u)
	local tail = max(0, head - (if path == "spin" then 0.45 elseif round then 0.6 else 0.5) * left)
	if head - tail < 0.02 then
		return ribbon
	end
	local foot = move.limb == "foot"
	local limb = if foot then "right_foot" elseif hand > 0 then "right" else "left"
	local parts = if weapon and not foot then weapon[limb] else nil
	local long, covers = 0.07, 0.14
	if parts then
		long = 0
		for _, bit in ipairs(parts) do
			long = max(long, bit.to)
		end
		covers = long * COVERS
	end
	if not round then
		covers = min(covers, 0.09)
	end
	covers *= 0.35 + 0.65 * left
	local spins = path == "spin" and turned
	local side = if move.limb == "left" then -1 else 1
	for i = 0, PLACES do
		local at = mix(head, tail, i / PLACES)
		local part, through = moment(path, at, lead)
		local place = Poses.blow(move, part, through, lead, turned)[limb]
		if place == nil then
			return ribbon
		end
		local x, y, f = place[1], place[2], place[3]
		local dx, dy, df
		if parts then
			dx, dy, df = Poses.weapon(weapon, move, part, through, lead, turned, hand, x, y, f)
		else
			-- From the hip or the shoulder out.
			dx, dy, df = straightened(x - hand * 0.18, y - (if foot then 0.95 else 1.42), f)
		end
		if spins then
			-- The body has turned that far with it.
			local c, s = cos(side * 2 * PI * at), sin(side * 2 * PI * at)
			x, f = x * c - f * s, x * s + f * c
			dx, df = dx * c - df * s, dx * s + df * c
		end
		local ix, iy, if_ = -dx, -dy, -df
		if not round then
			-- A thrust runs along itself, so its streak stands on edge.
			ix, iy, if_ = 0, -1, 0
		end
		ribbon[i + 1] = {
			x = x + dx * long, y = y + dy * long, f = f + df * long,
			ix = ix, iy = iy, if_ = if_,
			wide = covers * tapers(i / PLACES),
		}
	end
	return ribbon
end

-- BONES ----------------------------------------------------------------

-- Which bone is which, by the words in their names, so a skeleton of a
-- person's own and a body of jointed parts pose as a common one does:
-- "arm-left", "Bip01 L UpperArm", "LeftArm".
local PARTS = {
	arm = { "arm", "upperarm", "bicep" },
	hand = { "hand", "wrist", "palm", "fist" },
	leg = { "leg", "thigh", "upperleg", "upleg" },
	foot = { "foot", "ankle", "boot", "shoe" },
	hips = { "hips", "pelvis", "hip" },
	spine = { "spine", "waist", "abdomen", "upper", "torso", "body" },
	chest = { "chest", "torso", "ribs", "neck", "head" },
}
-- What makes a name some other part of the limb, or no part of the body.
local ELSE = {}
for word in string.gmatch("fore forearm lower lowerarm lowerleg elbow knee finger thumb index middle ring pinky toe toes twist ik pole target socket helper control ctrl end", "%a+") do
	ELSE[word] = true
end

local function words_of(name)
	local words = {}
	name = string.gsub(string.gsub(name, "(%l)(%u)", "%1 %2"), "(%u)(%u%l)", "%1 %2")
	for word in string.gmatch(string.lower(name), "%a+") do
		words[word] = true
	end
	return words
end

local function read_bones(names, holders)
	local bones = {}
	for at, name in ipairs(names) do
		local words, held = words_of(name), bones[holders[at] or 0]
		local other = false
		for word in pairs(words) do
			other = other or ELSE[word] == true
		end
		-- A `hand` held by a `left-arm` is its left hand.
		local side = if words.left or words.l then "left" elseif words.right or words.r then "right" elseif held then held.side else nil
		bones[at] = { name = name, held = held, words = words, other = other, side = side, deep = if held then held.deep + 1 else 0 }
	end
	return bones
end

local function within(bone, holder)
	while bone ~= nil and bone ~= holder do
		bone = bone.held
	end
	return bone ~= nil
end

-- The highest bone called one of `part`'s words, the first word best, on
-- that side and held by `holder` when they are given.
local function highest(bones, part, side, holder)
	for _, word in ipairs(PARTS[part]) do
		local best = nil
		for _, bone in ipairs(bones) do
			if bone.words[word] and not bone.other and bone.side == side and bone ~= holder and (holder == nil or within(bone, holder)) and (best == nil or bone.deep < best.deep) then
				best = bone
			end
		end
		if best then
			return best
		end
	end
	return nil
end

-- The bones a pose moves, by name, or nil for a thing without two arms and
-- hands. `names` are its bones, each after the one that holds it, whose
-- place in the list is in `holders`. `tops` are what holds all the rest.
function Poses.read_rig(names, holders)
	local bones = read_bones(names, holders)
	local rig, arm = { tops = {} }, nil
	for _, side in ipairs({ "right", "left" }) do
		arm = highest(bones, "arm", side)
		local hand = if arm then highest(bones, "hand", side, arm) else nil
		if hand == nil then
			return nil
		end
		rig[side .. "_arm"], rig[side .. "_hand"] = arm.name, hand.name
		local leg = highest(bones, "leg", side)
		local foot = if leg then highest(bones, "foot", side, leg) else nil
		if foot then
			rig[side .. "_leg"], rig[side .. "_foot"] = leg.name, foot.name
		end
	end
	local hips, spine = highest(bones, "hips"), highest(bones, "spine")
	local chest = if spine then highest(bones, "chest", nil, spine) else nil
	if chest and within(arm, spine) then
		rig.spine, rig.chest = spine.name, chest.name
	end
	if hips and within(arm, hips) then
		rig.tops[1] = hips.name
	else
		-- Its legs and its body hang from nothing they share.
		for _, bone in ipairs(bones) do
			if bone.held == nil and #rig.tops < 8 then
				table.insert(rig.tops, bone.name)
			end
		end
	end
	return rig
end

return table.freeze(Poses)
