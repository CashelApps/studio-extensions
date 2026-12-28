-- How a character's body looks in each parkour move, on any skeleton with
-- a hip, arms and legs: where its hips go, how its back leans, and which
-- way each arm and leg points. A hand or a foot can be put on a place,
-- such as the top of a wall or the handle of a zipline.
--
-- Like `moves`, nothing here touches a game. `Poses.shape` says how a move
-- looks at one moment and `Poses.solve` turns that into the turn to lay
-- over each bone, from where the skeleton's joints are now: so it works on
-- top of whatever the character was playing, whatever its bones are
-- called and however they point.
--
-- Everything is in the world's own axes, in metres and radians, y up. A
-- turn is a quaternion x, y, z, w.

local Poses = {}

local sqrt, sin, cos, abs = math.sqrt, math.sin, math.cos, math.abs
local min, max, atan2 = math.min, math.max, math.atan2
local PI, TAU = math.pi, math.pi * 2

-- Turns -----------------------------------------------------------------

local function mul(ax, ay, az, aw, bx, by, bz, bw)
  return aw * bx + ax * bw + ay * bz - az * by,
    aw * by - ax * bz + ay * bw + az * bx,
    aw * bz + ax * by - ay * bx + az * bw,
    aw * bw - ax * bx - ay * by - az * bz
end

local function rot(qx, qy, qz, qw, x, y, z)
  local tx = 2 * (qy * z - qz * y)
  local ty = 2 * (qz * x - qx * z)
  local tz = 2 * (qx * y - qy * x)
  return x + qw * tx + (qy * tz - qz * ty),
    y + qw * ty + (qz * tx - qx * tz),
    z + qw * tz + (qx * ty - qy * tx)
end

-- The turn of `a` about the axis x, y, z, which is one long.
local function about(x, y, z, a)
  local s = sin(a * 0.5)
  return x * s, y * s, z * s, cos(a * 0.5)
end

-- Part of the way, 0 to 1, from one turn to another, the short way round.
local function mix(ax, ay, az, aw, bx, by, bz, bw, k)
  local near = if ax * bx + ay * by + az * bz + aw * bw < 0 then -k else k
  local j = 1 - k
  local x, y, z, w = ax * j + bx * near, ay * j + by * near, az * j + bz * near, aw * j + bw * near
  local d = sqrt(x * x + y * y + z * z + w * w)
  if d < 1e-6 then
    return bx, by, bz, bw
  end
  return x / d, y / d, z / d, w / d
end

-- The shortest turn that takes one way to another, both one long.
local function arc(ax, ay, az, bx, by, bz)
  local w = 1 + ax * bx + ay * by + az * bz
  if w < 1e-4 then
    -- Straight back: half a turn about anything across it.
    if abs(ax) < 0.8 then
      local d = sqrt(ay * ay + az * az)
      return 0, az / d, -ay / d, 0
    end
    local d = sqrt(ax * ax + az * az)
    return -az / d, 0, ax / d, 0
  end
  local x, y, z = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
  local d = sqrt(x * x + y * y + z * z + w * w)
  return x / d, y / d, z / d, w / d
end

local function unit(x, y, z)
  local d = sqrt(x * x + y * y + z * z)
  if d < 1e-6 then
    return 0, -1, 0, 0
  end
  return x / d, y / d, z / d, d
end

local function clamp(v, low, high)
  return max(low, min(high, v))
end

local function smooth(v)
  v = clamp(v, 0, 1)
  return v * v * (3 - 2 * v)
end

Poses.mul, Poses.rot, Poses.arc, Poses.mix, Poses.about = mul, rot, arc, mix, about
Poses.smooth = smooth

-- The moves' shapes -----------------------------------------------------

-- The bones a pose moves, by the names every skeleton's are found by. A
-- skeleton needs its hips and its arms or legs; the rest make it better.
Poses.bones = {
  "hips", "spine", "head",
  "leftUpperArm", "leftLowerArm", "leftHand",
  "rightUpperArm", "rightLowerArm", "rightHand",
  "leftUpperLeg", "leftLowerLeg", "leftFoot",
  "rightUpperLeg", "rightLowerLeg", "rightFoot",
  "chest", "leftShoulder", "rightShoulder",
}

-- Strides a second up a wall.
Poses.climb_rate = 2.2

local LEFT_ARM, RIGHT_ARM, LEFT_LEG, RIGHT_LEG = 1, 2, 3, 4
Poses.LEFT_ARM, Poses.RIGHT_ARM, Poses.LEFT_LEG, Poses.RIGHT_LEG = 1, 2, 3, 4

-- A pose is a table of
--   pitch roll twist   how the body is turned from upright: forward, to
--                      its right, to its left
--   bend turn          the same for its back, on top
--   level              how upright its head stays, 0 with the chest to 1
--   hips               how high its hips are above its soles, in legs: 1
--                      is stood straight. Nil leaves them
--   ahead side         moves them, in legs
--   slope              tilts the whole pose to the ground or the line it
--                      follows, up to the front
--   fixed              its limbs turn with its body, as in a somersault
--   floor              its hands and feet stay above the ground
--   [1] to [4]         left arm, right arm, left leg, right leg: the way
--                      its upper and lower half point, `right, up, ahead`
--                      each. Nil leaves that limb to its clip. `to` is a
--                      place it reaches for and `much` how far it is there
--   toes               how far each foot is bent up, left then right
--
-- What a shape is told, `c`:
--   age (seconds into the move), gone (seconds since it ended, or nil),
--   speed, run (its own running speed), side (1 right, -1 left), style,
--   flow, time, steps (strides a second along a wall), seed (its own
--   number), size (1 for a person), wide (half its width), leg and arm
--   (their lengths), vx vy vz, line (how steep its line is, up to the
--   front), up and over (how far through going up and over an obstacle it
--   is, 0 to 1), hold (x, y, z it holds in the world), foot (1 or -1, the
--   leg it leapt off), fell (metres a second it came down at) and
--   `at(right, up, ahead)` (a place in the world from its soles).
--
-- Each move is drawn as an animator draws one: a row for each key pose, in
-- degrees, with the seconds it falls on. `near` is the side the move is on
-- (the hand on the wall, the leg that leads) and `far` the other.
--
--   { when, {pitch, roll, twist}, {bend, turn, level}, {hips, ahead, side},
--     near arm, far arm, near leg, far leg, {near toes, far toes} }
--
-- An arm is {raised, out, elbow, forearm out} and a leg {raised, out, knee,
-- shin out}: raised 0 hangs down, 90 is straight ahead, 180 straight up and
-- less than 0 behind. Roll, twist and turn are towards the near side.

local RAD = PI / 180

local function reach(x, y, z, px, py, pz)
  return { x = x, y = y, z = z, px = px, py = py, pz = pz }
end

-- Rows into one list of numbers a key, with how fast each goes past its
-- key: level at a turning point and never past one, so nothing overshoots
-- that wasn't drawn to.
local function track(rows, loops)
  local keys, count = {}, #rows
  for i, row in rows do
    local key = {}
    for j = 2, #row do
      for _, v in row[j] do
        key[#key + 1] = v
      end
    end
    keys[i] = { at = row[1], v = key, s = {} }
  end
  local long = loops or 0
  for i, key in keys do
    local before, after = keys[i - 1], keys[i + 1]
    local ta, tb = 0, 0
    if loops then
      if not before then
        before, ta = keys[count], long
      end
      if not after then
        after, tb = keys[1], long
      end
    end
    for n, v in key.v do
      local s = 0
      if before and after then
        local h1, h2 = key.at - (before.at - ta), after.at + tb - key.at
        local d1, d2 = (v - before.v[n]) / h1, (after.v[n] - v) / h2
        if d1 * d2 > 0 then
          local w1, w2 = 2 * h2 + h1, h2 + 2 * h1
          s = (w1 + w2) / (w1 / d1 + w2 / d2)
        end
      end
      key.s[n] = s
    end
  end
  keys.long = loops
  return keys
end

-- The numbers of a track at a time.
local function sample(keys, t)
  local count, long = #keys, keys.long
  if long then
    t = keys[1].at + (t - keys[1].at) % long
  end
  local a, b, start, stop = keys[1], keys[1], keys[1].at, keys[1].at
  if t >= keys[count].at then
    a, b = keys[count], if long then keys[1] else keys[count]
    start, stop = a.at, if long then keys[1].at + long else a.at
  elseif t > a.at then
    for i = 2, count do
      if keys[i].at > t then
        a, b = keys[i - 1], keys[i]
        start, stop = a.at, b.at
        break
      end
    end
  end
  local h = stop - start
  if h <= 0 then
    return table.clone(a.v)
  end
  local k = (t - start) / h
  local k2, k3 = k * k, k * k * k
  local p, q, r, s = 2 * k3 - 3 * k2 + 1, 3 * k2 - 2 * k3, (k3 - 2 * k2 + k) * h, (k3 - k2) * h
  local out = {}
  local av, bv, as, bs = a.v, b.v, a.s, b.s
  for n = 1, #av do
    out[n] = av[n] * p + bv[n] * q + as[n] * r + bs[n] * s
  end
  return out
end

-- An arm or a leg of the numbers from `i`, on the side `sign`.
local function limb_of(v, i, sign, bends)
  local a, o, b, p = v[i] * RAD, v[i + 1] * RAD, v[i + 2] * RAD, v[i + 3] * RAD
  local low = a + b * bends
  local co, cp = cos(o), cos(p)
  return { sin(o) * sign, -cos(a) * co, sin(a) * co, sin(p) * sign, -cos(low) * cp, sin(low) * cp }
end

local PITCH, ROLL, TWIST, BEND, TURN, LEVEL, HIPS, AHEAD, SIDE = 1, 2, 3, 4, 5, 6, 7, 8, 9
local NEAR_ARM, FAR_ARM, NEAR_LEG, FAR_LEG, TOES = 10, 14, 18, 22, 26

-- A pose from a track's numbers, its near side on the right (`side` 1) or
-- the left (-1).
local function posed(v, side)
  local near_arm, far_arm = limb_of(v, NEAR_ARM, side, 1), limb_of(v, FAR_ARM, -side, 1)
  local near_leg, far_leg = limb_of(v, NEAR_LEG, side, -1), limb_of(v, FAR_LEG, -side, -1)
  local right = side > 0
  return {
    pitch = v[PITCH] * RAD, roll = v[ROLL] * RAD * side, twist = -v[TWIST] * RAD * side,
    bend = v[BEND] * RAD, turn = -v[TURN] * RAD * side, level = v[LEVEL],
    hips = v[HIPS], ahead = v[AHEAD], side = v[SIDE] * side, slope = 0,
    if right then far_arm else near_arm, if right then near_arm else far_arm,
    if right then far_leg else near_leg, if right then near_leg else far_leg,
    toes = { v[TOES + (if right then 1 else 0)] * RAD, v[TOES + (if right then 0 else 1)] * RAD },
  }
end

local function arm_of(side)
  return if side > 0 then RIGHT_ARM else LEFT_ARM
end

local function leg_of(side)
  return if side > 0 then RIGHT_LEG else LEFT_LEG
end

-- Goes from 0 to 1 between two moments and back between two more.
local function over_and_back(v, a, b, d, e)
  return smooth((v - a) / (b - a)) * (1 - smooth((v - d) / (e - d)))
end

local SHAPES = {}

-- One leg and one arm through a stride of a run, from its foot coming down:
-- {raised, out, knee, shin out}, {toes} and {raised, out, elbow, in}.
local STRIDE = track({
  { 0.00, { 34, 3, 14, 3, 14 }, { -48, 14, 62, -2 } },
  { 0.10, { 14, 3, 34, 3, 0 }, { -44, 14, 64, -3 } },
  { 0.28, { -30, 3, 12, 3, -28 }, { -8, 12, 78, -8 } },
  { 0.42, { -22, 4, 88, 4, -40 }, { 40, 10, 96, -14 } },
  { 0.58, { 34, 5, 118, 5, -18 }, { 56, 10, 100, -16 } },
  { 0.76, { 76, 4, 88, 4, 6 }, { 34, 11, 92, -12 } },
  { 0.90, { 60, 3, 30, 3, 16 }, { -22, 13, 72, -6 } },
}, 1)

-- Down on one hip, the leading leg out along the ground, the other folded
-- under it, the hand behind it trailing on the ground.
local SLIDE = track({
  { 0.00, { 2, 0, 0 }, { 6, 0, 0.9 }, { 0.92, 0, 0 }, { -35, 18, 70, -5 }, { 40, 15, 85, -10 }, { 62, 4, 55, 4 }, { -12, 6, 45, 4 }, { 15, -10 } },
  { 0.09, { -18, 5, 6 }, { 12, 6, 0.9 }, { 0.58, 0.02, 0 }, { -44, 36, 40, 20 }, { 84, 30, 50, 5 }, { 80, 5, 24, 4 }, { 40, 22, 104, -4 }, { 20, -15 } },
  { 0.21, { -58, 9, 14 }, { 20, 10, 0.8 }, { 0.22, 0, 0 }, { -58, 40, 10, 30 }, { 104, 30, 34, -5 }, { 86, 6, 4, 5 }, { 56, 50, 128, -18 }, { 32, -20 } },
  { 0.42, { -50, 7, 12 }, { 18, 8, 0.8 }, { 0.23, 0, 0 }, { -50, 36, 18, 28 }, { 82, 30, 58, -5 }, { 84, 6, 11, 5 }, { 60, 48, 126, -16 }, { 26, -20 } },
  { 1.80, { -42, 6, 10 }, { 18, 6, 0.85 }, { 0.24, 0, 0 }, { -44, 34, 22, 26 }, { 76, 28, 66, -5 }, { 82, 6, 16, 5 }, { 60, 46, 124, -16 }, { 20, -20 } },
})
-- Up off its back hand, over the leading foot and into a run.
local SLIDE_OUT = track({
  { 0.00, { -46, 6, 11 }, { 18, 7, 0.85 }, { 0.24, 0, 0 }, { -47, 35, 20, 27 }, { 79, 29, 62, -5 }, { 83, 6, 14, 5 }, { 60, 47, 125, -16 }, { 22, -20 } },
  { 0.11, { 6, 4, 6 }, { 28, 0, 0.9 }, { 0.50, 0.06, 0 }, { -40, 26, 14, 10 }, { 78, 20, 74, -10 }, { 76, 4, 84, 4 }, { 44, 22, 116, 0 }, { 10, -25 } },
  { 0.24, { 26, 0, 0 }, { 12, 0, 0.9 }, { 0.84, 0.05, 0 }, { 40, 13, 88, -10 }, { -40, 15, 62, 0 }, { 24, 3, 42, 3 }, { 52, 6, 98, 4 }, { -8, 0 } },
  { 0.36, { 16, 0, 0 }, { 6, 0, 0.9 }, { 0.96, 0, 0 }, { 52, 11, 96, -14 }, { -46, 14, 62, 0 }, { -26, 3, 14, 3 }, { 72, 5, 84, 4 }, { -26, 5 } },
})

function SHAPES.slide(c)
  local p
  if c.gone then
    p = posed(sample(SLIDE_OUT, c.gone), c.side)
  else
    p = posed(sample(SLIDE, c.age), c.side)
    -- The ground goes by under it.
    local shake = 0.014 * sin(c.time * 37 + c.seed) * min(1, c.speed / c.run)
    p.hips += shake
    p.bend += 0.8 * shake
  end
  p.slope, p.floor = c.line, true
  return p
end

-- Ways over something, by how far through it is: 0 leaving the ground, 1 at
-- its height, 2 past it and 3 back at a run.
--
-- One foot on it and off again.
local STEP = track({
  { 0.0, { 14, 0, 0 }, { 6, 0, 0.9 }, { 0.95, 0, 0 }, { -38, 14, 60, 0 }, { 55, 12, 84, -10 }, { 52, 5, 84, 5 }, { -28, 5, 14, 5 }, { 8, -25 } },
  { 0.6, { 24, 0, 0 }, { 12, 0, 0.9 }, { 0.90, 0, 0 }, { -30, 24, 40, 8 }, { 66, 22, 66, -4 }, { 88, 6, 100, 5 }, { -30, 6, 28, 5 }, { 10, -35 } },
  { 1.0, { 28, 0, 0 }, { 16, 0, 0.9 }, { 0.80, 0.02, 0 }, { -10, 26, 45, 5 }, { 44, 24, 66, -4 }, { 52, 5, 66, 5 }, { -8, 6, 84, 5 }, { 4, -25 } },
  { 1.5, { 20, 0, 0 }, { 8, 0, 0.9 }, { 0.95, 0.03, 0 }, { 34, 16, 80, -8 }, { -14, 18, 62, 0 }, { 0, 4, 14, 4 }, { 60, 6, 104, 5 }, { -14, 0 } },
  { 2.0, { 14, 0, 0 }, { 4, 0, 0.9 }, { 1.00, 0, 0 }, { 66, 18, 70, -8 }, { -46, 22, 44, 5 }, { -38, 5, 16, 5 }, { 84, 6, 66, 5 }, { -34, 8 } },
  { 3.0, { 14, 0, 0 }, { 4, 0, 0.9 }, { 0.96, 0, 0 }, { 10, 14, 80, -8 }, { -8, 14, 78, -6 }, { -10, 5, 88, 5 }, { 30, 5, 18, 5 }, { -30, 10 } },
})
-- At speed: the near hand on it, both legs flung past on the far side.
local SPEED = track({
  { 0.0, { 12, 0, 0 }, { 4, 0, 0.9 }, { 0.98, 0, 0 }, { 66, 14, 48, 0 }, { -42, 18, 58, 0 }, { -28, 4, 14, 4 }, { 64, 6, 78, 5 }, { -28, 8 } },
  { 0.5, { 26, 24, 6 }, { 6, -4, 0.85 }, { 0.92, 0, -0.04 }, { 58, 12, 16, 0 }, { 18, 62, 34, 48 }, { 6, -8, 66, -12 }, { 74, 30, 40, 32 }, { -30, 6 } },
  { 1.0, { 28, 54, 10 }, { 4, -8, 0.8 }, { 0.50, 0.02, -0.16 }, { 20, 16, 6, 4 }, { 8, 98, 18, 88 }, { 60, -36, 60, -44 }, { 74, 54, 14, 52 }, { -20, -18 } },
  { 1.4, { 16, 46, 8 }, { 6, -4, 0.85 }, { 0.54, 0.05, -0.16 }, { -18, 18, 4, 6 }, { 30, 92, 16, 78 }, { 84, -28, 40, -34 }, { 66, 40, 20, 38 }, { -10, -8 } },
  { 1.8, { 14, 16, 0 }, { 14, 0, 0.9 }, { 0.84, 0.02, -0.04 }, { -50, 20, 14, 8 }, { 62, 52, 34, 26 }, { 76, -6, 64, -6 }, { 40, 12, 10, 8 }, { 6, 14 } },
  { 2.2, { 18, 0, 0 }, { 12, 0, 0.9 }, { 0.88, 0, 0 }, { -34, 18, 48, 2 }, { 50, 22, 74, -6 }, { 50, 3, 104, 4 }, { 14, 5, 40, 5 }, { -8, 0 } },
  { 3.0, { 14, 0, 0 }, { 4, 0, 0.9 }, { 0.97, 0, 0 }, { -40, 14, 66, -2 }, { 50, 11, 94, -12 }, { 74, 4, 80, 4 }, { -28, 4, 14, 4 }, { 8, -28 } },
})
-- Both hands on it from a dive, the knees through between them.
local KONG = track({
  { 0.0, { 24, 0, 0 }, { -4, 0, 0.85 }, { 1.00, 0, 0 }, { 84, 12, 40, -4 }, { 76, 12, 48, -4 }, { -32, 5, 10, 5 }, { 10, 5, 60, 5 }, { -35, -20 } },
  { 0.45, { 62, 0, 0 }, { -12, 0, 0.8 }, { 1.00, -0.05, 0 }, { 104, 9, 8, 0 }, { 104, 9, 8, 0 }, { -40, 6, 26, 5 }, { -30, 6, 34, 5 }, { -40, -40 } },
  { 1.0, { 70, 0, 0 }, { 14, 0, 0.7 }, { 0.66, -0.10, 0 }, { 58, 9, 6, 0 }, { 58, 9, 6, 0 }, { 46, 12, 118, 6 }, { 36, 12, 112, 6 }, { -30, -30 } },
  { 1.35, { 44, 0, 0 }, { 30, 0, 0.7 }, { 0.58, 0.06, 0 }, { 2, 13, 4, 6 }, { 2, 13, 4, 6 }, { 102, 9, 132, 5 }, { 96, 9, 132, 5 }, { -10, -10 } },
  { 1.7, { 6, 0, 0 }, { 16, 0, 0.85 }, { 0.74, 0.06, 0 }, { -50, 22, 10, 12 }, { -50, 22, 10, 12 }, { 92, 6, 74, 5 }, { 84, 6, 92, 5 }, { 12, 6 } },
  { 2.1, { 4, 0, 0 }, { 12, 0, 0.9 }, { 0.92, 0, 0 }, { 10, 52, 30, 28 }, { 34, 46, 36, 22 }, { 40, 6, 18, 5 }, { 62, 6, 84, 5 }, { 16, 6 } },
  { 3.0, { 14, 0, 0 }, { 4, 0, 0.9 }, { 0.97, 0, 0 }, { -44, 14, 64, -2 }, { 46, 11, 92, -12 }, { -20, 4, 12, 4 }, { 72, 4, 90, 4 }, { -24, 6 } },
})
-- Slowly: sat back over it on the near hand, one leg after the other.
local LAZY = track({
  { 0.0, { 6, 0, 0 }, { 4, 0, 0.9 }, { 0.97, 0, 0 }, { 40, 16, 34, 0 }, { -14, 18, 34, 4 }, { -6, 4, 18, 4 }, { 40, 6, 58, 5 }, { -10, 4 } },
  { 0.6, { -14, 8, -6 }, { 12, 4, 0.9 }, { 0.90, 0, 0.02 }, { 4, 20, 10, 6 }, { 28, 46, 34, 26 }, { 26, 0, 40, 0 }, { 84, 14, 26, 10 }, { -8, 12 } },
  { 1.0, { -30, 14, -10 }, { 22, 6, 0.9 }, { 0.36, -0.02, 0.04 }, { -30, 24, 6, 14 }, { 52, 50, 30, 24 }, { 74, -4, 40, -6 }, { 92, 14, 6, 10 }, { 4, 18 } },
  { 1.5, { -22, 8, -4 }, { 22, 2, 0.9 }, { 0.38, 0.02, 0.03 }, { -44, 24, 8, 14 }, { 66, 38, 46, 10 }, { 94, 2, 20, 2 }, { 66, 10, 24, 8 }, { 14, 14 } },
  { 2.1, { 8, 0, 0 }, { 16, 0, 0.9 }, { 0.90, 0, 0 }, { -30, 20, 26, 8 }, { 40, 24, 56, -4 }, { 56, 4, 52, 4 }, { 12, 5, 26, 5 }, { 10, 0 } },
  { 3.0, { 8, 0, 0 }, { 6, 0, 0.9 }, { 0.98, 0, 0 }, { 14, 12, 50, -4 }, { -10, 12, 40, 0 }, { 14, 4, 16, 4 }, { -12, 4, 20, 4 }, { 4, -10 } },
})
-- Up onto it: hung from its top, pulled up, pressed out, a knee over.
local ONTO = track({
  { 0.0, { 0, 0, 0 }, { -8, 0, 0.6 }, { 1.00, -0.10, 0 }, { 165, 14, 14, 0 }, { 165, 14, 14, 0 }, { 58, 8, 88, 6 }, { 2, 5, 14, 5 }, { 20, -30 } },
  { 0.35, { 8, 0, 4 }, { 4, 0, 0.7 }, { 1.00, -0.08, 0 }, { 140, 20, 60, 0 }, { 140, 20, 60, 0 }, { 26, 7, 40, 6 }, { 62, 8, 96, 6 }, { -20, 15 } },
  { 0.7, { 36, 0, 0 }, { 26, 0, 0.7 }, { 0.98, -0.08, 0 }, { 80, 26, 80, 0 }, { 80, 26, 80, 0 }, { 44, 10, 82, 6 }, { 10, 6, 44, 5 }, { 0, -30 } },
  { 1.0, { 62, 0, 0 }, { 22, 0, 0.7 }, { 0.54, -0.04, 0 }, { 24, 16, 8, 0 }, { 24, 16, 8, 0 }, { 104, 16, 138, 8 }, { -14, 6, 58, 5 }, { 6, -35 } },
  { 1.5, { 46, 0, 0 }, { 24, 0, 0.8 }, { 0.54, 0.08, 0 }, { 4, 18, 20, 4 }, { 14, 18, 24, 4 }, { 90, 10, 122, 6 }, { 30, 8, 118, 5 }, { 4, -25 } },
  { 2.1, { 22, 0, 0 }, { 14, 0, 0.9 }, { 0.88, 0.02, 0 }, { -24, 18, 40, 4 }, { 38, 16, 60, -6 }, { 28, 6, 44, 5 }, { 62, 6, 100, 5 }, { -4, 0 } },
  { 3.0, { 10, 0, 0 }, { 4, 0, 0.9 }, { 0.98, 0, 0 }, { 20, 12, 60, -6 }, { -20, 14, 50, 0 }, { -14, 4, 12, 4 }, { 36, 5, 40, 4 }, { -16, 6 } },
})
local OVER = { STEP, SPEED, KONG, LAZY, ONTO }
-- When its hands take hold and when they let go, by the same measure, and
-- how far apart they are.
local HOLDS = {
  [2] = { 0.30, 0.75, 1.65, 1.95, 0.2 },
  [3] = { 0.35, 0.80, 1.35, 1.65, 0.2 },
  [4] = { 0.25, 0.65, 1.70, 2.00, 0.28 },
  [5] = { -1, -0.5, 1.50, 1.90, 0.24 },
}

function SHAPES.vault(c)
  local style, side, size = c.style, c.side, c.size
  local u = c.up + c.over
  if c.gone then
    u = 2 + c.gone / 0.24
  end
  local p = posed(sample(OVER[style] or SPEED, u), side)
  local on = HOLDS[style]
  if on and c.hold and not c.gone then
    local much = over_and_back(u, on[1], on[2], on[3], on[4])
    if much > 0 then
      local function hand(s)
        local across = s * on[5] * size
        local arm = p[arm_of(s)]
        arm.to = reach(c.hold.x + c.rx * across, c.hold.y + 0.05 * size, c.hold.z + c.rz * across,
          s * (if style == 5 then 0.7 else 1.6), if style == 5 then 0.1 else -0.2, -0.9)
        arm.much = much
      end
      hand(side)
      if style == 3 or style == 5 then
        hand(-side)
      end
    end
  end
  if style == 5 and u < 1 then
    p.look = 0.5 * (1 - u)
  end
  p.floor = c.up >= 1 or c.up <= 0
  return p
end

-- Along a wall: a run on it, the body out from it and the near hand on it.
function SHAPES.wall_run(c)
  local side, size = c.side, c.size
  local phase = c.steps * c.time
  local near, far = sample(STRIDE, phase), sample(STRIDE, phase + 0.5)
  local swing = sin(TAU * (phase + 0.12))
  local bob = cos(TAU * 2 * (phase - 0.36))
  -- It lands on the wall harder than it runs.
  local start = 1 - smooth(c.age / 0.22)
  local tilt = 24 - 8 * start
  local p = posed({
    12 + 4 * bob, -tilt, 4 + 7 * swing, 4 - 3 * bob + 10 * start, -4 - 13 * swing, 0.75,
    0.96 + 0.03 * bob - 0.12 * start, 0, -0.16,
    50 + 0.35 * near[6], 60, 30, 50,
    far[6] * 1.15, 34, far[8] * 0.8, 18,
    near[1] * 1.1, tilt - 6, near[3], tilt - 4, far[1] * 1.1, 6 - tilt, far[3], 4 - tilt,
    near[5], far[5],
  }, side)
  local arm = p[arm_of(side)]
  local x, y, z = c.at(side * (c.wide + 0.02 * size), (1.30 + 0.05 * bob) * size, (0.36 + 0.12 * swing) * size)
  arm.to, arm.much = reach(x, y, z, side * 0.2, -0.9, -0.3), if c.gone then 0 else 0.92
  return p
end

-- Up a wall on the toes, a hand after a foot.
local CLIMB = track({
  { 0.00, { 100, 14, 122, 4, 10 }, { 1.98, 0.02 } },
  { 0.14, { 92, 12, 104, 4, 18 }, { 1.92, 0.02 } },
  { 0.42, { 32, 7, 10, 5, -20 }, { 1.42, 0.02 } },
  { 0.56, { 26, 8, 44, 5, -35 }, { 1.26, -0.05 } },
  { 0.78, { 78, 13, 128, 4, -10 }, { 1.60, -0.16 } },
}, 1)

function SHAPES.wall_climb(c)
  local size = c.size
  local phase = Poses.climb_rate * c.time
  local right, left = sample(CLIMB, phase), sample(CLIMB, phase + 0.5)
  local swing = sin(TAU * (phase + 0.05))
  local push = cos(TAU * 2 * (phase - 0.4))
  local start = 1 - smooth(c.age / 0.16)
  -- The arm across from the leg that steps goes up with it.
  local p = posed({
    4 - 5 * push, -6 * swing, 9 * swing, 2 - 4 * push + 10 * start, -8 * swing, 0.55,
    0.99 + 0.03 * push - 0.14 * start, -0.16 - 0.03 * push, 0.03 * swing,
    150, 14, 20, 0, 150, 14, 20, 0,
    right[1], right[2], right[3], right[4], left[1], left[2], left[3], left[4], right[5], left[5],
  }, 1)
  for i = 1, 2 do
    local s, hand = i * 2 - 3, if i == 1 then right else left
    local x, y, z = c.at(s * 0.21 * size, hand[6] * size, c.wide + hand[7] * size)
    p[i].to, p[i].much = reach(x, y, z, s * 1.1, -0.5, -0.5), if c.gone then 0 else 1
  end
  p.look = 0.45
  return p
end

-- Hung from a zipline by both hands: the legs fly up ahead as it takes hold
-- and swing until they settle.
local HANG = track({
  { 0.00, { 10, 0, 0 }, { -4, 0, 0.8 }, { 1.00, -0.04, 0 }, { 165, 14, 14, 0 }, { 165, 14, 14, 0 }, { 24, 5, 52, 5 }, { -18, 5, 50, 5 }, { -10, -30 } },
  { 0.20, { -30, 0, 6 }, { 14, 0, 0.8 }, { 0.98, 0.24, 0 }, { 165, 14, 10, 0 }, { 165, 14, 10, 0 }, { 82, 6, 30, 5 }, { 66, 7, 62, 5 }, { -20, -25 } },
  { 0.52, { 12, 0, -5 }, { -10, 0, 0.8 }, { 0.97, -0.10, 0 }, { 165, 14, 10, 0 }, { 165, 14, 10, 0 }, { -4, 5, 54, 5 }, { -26, 6, 64, 5 }, { -35, -40 } },
  { 0.88, { -17, 0, 4 }, { 8, 0, 0.8 }, { 0.97, 0.13, 0 }, { 165, 14, 10, 0 }, { 165, 14, 10, 0 }, { 52, 5, 48, 5 }, { 30, 6, 70, 5 }, { -25, -30 } },
  { 1.30, { -2, 0, 0 }, { 0, 0, 0.8 }, { 0.97, 0.01, 0 }, { 165, 14, 10, 0 }, { 165, 14, 10, 0 }, { 16, 5, 50, 5 }, { -8, 6, 68, 5 }, { -32, -38 } },
  { 1.70, { -10, 0, 0 }, { 4, 0, 0.8 }, { 0.97, 0.07, 0 }, { 165, 14, 10, 0 }, { 165, 14, 10, 0 }, { 32, 5, 48, 5 }, { 8, 6, 66, 5 }, { -30, -36 } },
})

function SHAPES.zipline(c)
  local size, t = c.size, c.time + c.seed * 0.37
  local p = posed(sample(HANG, c.age), c.side)
  -- The faster it goes the further its legs trail.
  local quick = clamp(c.speed / (2 * c.run), 0, 1.2) * smooth(c.age / 1.2)
  local sway = sin(t * 2.3)
  p.pitch += 0.12 * quick + 0.03 * sway
  p.ahead -= 0.08 * quick
  p.roll += 0.06 * sin(t * 1.7)
  p.twist += 0.1 * sin(t * 1.25)
  if c.hold then
    for s = -1, 1, 2 do
      local w = 0.13 * size * s
      local arm = p[arm_of(s)]
      arm.to, arm.much = reach(c.hold.x + c.rx * w, c.hold.y, c.hold.z + c.rz * w, s * 0.9, -0.2, 0.5), if c.gone then 0 else 1
    end
  end
  p.look = 0.12
  return p
end

-- After a rope that pulls it: thrown, then flown behind its own hand.
local PULL = track({
  { 0.00, { 6, 0, 8 }, { 4, 0, 0.9 }, { 1.00, 0, 0 }, { 60, 10, 60, 0 }, { 46, 18, 70, -6 }, { -14, 5, 40, 5 }, { 44, 5, 74, 5 }, { -20, 0 } },
  { 0.09, { 12, 0, -18 }, { -6, -10, 0.9 }, { 1.02, 0, 0 }, { 100, 8, 0, 0 }, { -30, 26, 40, 8 }, { -34, 5, 14, 5 }, { 66, 6, 92, 5 }, { -35, 0 } },
  { 0.24, { 30, 0, -16 }, { -14, -8, 0.85 }, { 1.03, 0, 0 }, { 110, 8, 0, 0 }, { -62, 24, 8, 14 }, { -40, 5, 10, 5 }, { 84, 7, 104, 5 }, { -42, -12 } },
  { 0.60, { 26, 0, -14 }, { -8, -6, 0.85 }, { 1.02, 0, 0 }, { 110, 8, 0, 0 }, { -46, 26, 18, 14 }, { -26, 5, 28, 5 }, { 60, 7, 92, 5 }, { -42, -20 } },
  { 1.20, { 22, 0, -14 }, { -6, -6, 0.85 }, { 1.02, 0, 0 }, { 110, 8, 0, 0 }, { -40, 28, 24, 14 }, { -20, 5, 40, 5 }, { 34, 7, 76, 5 }, { -42, -30 } },
})

function SHAPES.grapple(c)
  -- One hand up the rope, the body after it. Its rope hand is its right.
  local h = c.hold
  local holds = if h and not c.gone then smooth(c.age / 0.07) else 0
  if c.style ~= 2 then
    local p = posed(sample(PULL, c.age), 1)
    local out = smooth((c.age - 0.06) / 0.2)
    -- Along the way it is pulled: flat out to a rope ahead, upright to one
    -- above.
    p.pitch += out * (0.62 - 0.78 * clamp(c.line, -0.3, 1.2))
    local kick = 0.09 * sin(c.time * 6.5) * out
    p[LEFT_LEG][3] += kick
    p[RIGHT_LEG][3] -= kick
    if h then
      p[RIGHT_ARM].to, p[RIGHT_ARM].much = reach(h.x, h.y, h.z, 0.6, -0.7, -0.3), holds
    end
    return p
  end
  -- Hung on it, in line with the rope: arched on the way down, long at the
  -- bottom, and kicked up ahead on the way up.
  local going = clamp(c.ahead_speed / c.run, -1.2, 1.2)
  local rising = clamp(c.vy / c.run, -1, 1) * (if going < 0 then -1 else 1)
  local up, down = max(0, rising), max(0, -rising)
  local tip = 0
  if h then
    local x, y, z = c.at(0, 1.1 * c.size, 0)
    local ahead, high = (h.x - x) * c.fx + (h.z - z) * c.fz, h.y - y
    tip = clamp(atan2(ahead, max(high, 0.1)), -1, 1) * smooth(c.age / 0.18)
  end
  local sway = 3 * sin(c.time * 2.1 + c.seed)
  local p = posed({
    tip / RAD - 12 * up + 6 * down, sway, 4, 16 * up - 16 * down, 0, 0.75,
    1.0, 0.1 * up - 0.06 * down, 0,
    165, 8, 10, 0, 150, 12, 40, 0,
    8 + 78 * up - 34 * down, 5, 14 + 14 * up + 52 * down, 5,
    -4 + 66 * up - 18 * down, 6, 26 + 40 * up + 58 * down, 5, -32 + 20 * up, -36,
  }, 1)
  p.fixed = true
  if h then
    local x, y, z = c.at(0, 0, 0)
    p[RIGHT_ARM].to, p[RIGHT_ARM].much = reach(h.x, h.y, h.z, 0.7, -0.5, 0.2), holds
    -- The other hand lower on the same rope.
    local dx, dy, dz, far = unit(h.x - x, h.y - y, h.z - z)
    local along = min(1.62 * c.size, far)
    p[LEFT_ARM].to = reach(x + dx * along, y + dy * along, z + dz * along, -0.8, -0.5, 0.3)
    p[LEFT_ARM].much = holds
  end
  return p
end

function SHAPES.rail(c)
  -- Side on and low, a foot before and a foot behind, the arms out for
  -- balance: caught low as it lands on it.
  local size, t = c.size, c.time + c.seed * 0.61
  local wave = sin(t * 2.7) + 0.6 * sin(t * 4.7 + 1)
  local land = 1 - smooth(c.age / 0.3)
  local slope = c.line
  local gap = 0.34 * size
  local p = posed({
    16 + 6 * land, -3 * wave, 58, 16 + 10 * land, -34 + 5 * wave, 1,
    0.70 - 0.16 * land + 0.025 * sin(t * 3.6), 0, 0.05,
    -62, 40, 22 + 6 * wave, 34 + 8 * wave, 78 + 10 * land, 24, 34 - 6 * wave, 34 - 8 * wave,
    -20, 14, 40, 6, 60, 14, 60, 6, 0, 0,
  }, 1)
  p[LEFT_ARM][2] += 0.16 * wave + 0.12
  p[RIGHT_ARM][2] += 0.5 - 0.16 * wave
  p[RIGHT_ARM][5] += 0.55 - 0.1 * wave
  local function foot(i, ahead, pz)
    local x, y, z = c.at(0, 0.09 * size + slope * ahead, ahead)
    p[i].to, p[i].much = reach(x, y, z, 0.9, 0.1, pz), if c.gone then 0 else 1
  end
  foot(LEFT_LEG, gap, 0.7)
  foot(RIGHT_LEG, -gap, -0.2)
  return p
end

-- Once round over the near shoulder and up on a foot, by how far through.
local ROLL = track({
  { 0.00, { 16, 0, 0 }, { 22, 0, 0.5 }, { 0.74, 0, 0 }, { 66, 12, 34, -6 }, { 50, 16, 44, -4 }, { 58, 6, 78, 5 }, { 30, 6, 74, 5 }, { 0, -10 } },
  { 0.16, { 72, 14, 10 }, { 46, 0, 0.1 }, { 0.62, 0.04, 0 }, { 96, 8, 66, -24 }, { 74, 14, 60, -14 }, { 62, 8, 96, 5 }, { 40, 8, 84, 5 }, { -20, -30 } },
  { 0.40, { 186, 24, 16 }, { 58, 0, 0 }, { 0.52, 0.04, 0 }, { 66, 6, 104, -34 }, { 58, 10, 104, -30 }, { 112, 9, 128, 5 }, { 100, 10, 122, 5 }, { -20, -20 } },
  { 0.62, { 288, 12, 8 }, { 54, 0, 0 }, { 0.27, 0, 0 }, { 66, 14, 74, -14 }, { 62, 14, 74, -14 }, { 116, 9, 128, 5 }, { 92, 12, 124, 5 }, { 0, -10 } },
  { 0.80, { 342, 2, 0 }, { 40, 0, 0.3 }, { 0.40, 0, 0 }, { 74, 22, 44, 0 }, { 40, 30, 40, 8 }, { 98, 7, 104, 5 }, { 46, 12, 124, 5 }, { 6, -25 } },
  { 1.00, { 382, 0, 0 }, { 24, 0, 0.7 }, { 0.70, 0.03, 0 }, { -30, 18, 60, 0 }, { 60, 14, 84, -10 }, { 70, 5, 84, 4 }, { 4, 6, 72, 5 }, { 0, -30 } },
  { 1.60, { 374, 0, 0 }, { 6, 0, 0.9 }, { 0.97, 0, 0 }, { 42, 11, 92, -12 }, { -44, 14, 62, 0 }, { -10, 4, 16, 4 }, { 74, 5, 92, 4 }, { -20, 4 } },
})

function SHAPES.roll(c)
  local p = posed(sample(ROLL, if c.gone then 1 + c.gone / 0.4 else c.age / c.lasts), c.side)
  p.fixed, p.floor = true, true
  return p
end

-- Flat out from a drive of one knee, the arms thrown back.
local DASH = track({
  { 0.00, { 18, 0, 0 }, { 6, 0, 0.9 }, { 0.90, 0, 0 }, { 50, 12, 80, -8 }, { -30, 16, 60, 0 }, { 30, 4, 74, 4 }, { 10, 4, 30, 4 }, { -6, -10 } },
  { 0.07, { 46, 0, 0 }, { -6, 0, 0.85 }, { 0.90, 0, 0 }, { -56, 24, 18, 12 }, { -66, 20, 8, 12 }, { 96, 5, 92, 4 }, { -50, 5, 8, 4 }, { 6, -40 } },
  { 0.22, { 42, 0, 0 }, { -4, 0, 0.85 }, { 0.92, 0, 0 }, { -64, 26, 6, 16 }, { -64, 26, 6, 16 }, { 88, 5, 96, 4 }, { -46, 5, 24, 4 }, { 0, -40 } },
  { 0.60, { 32, 0, 0 }, { 0, 0, 0.85 }, { 0.94, 0, 0 }, { -50, 24, 20, 12 }, { -54, 24, 16, 12 }, { 60, 5, 80, 4 }, { -30, 5, 44, 4 }, { 0, -40 } },
})

function SHAPES.dash(c)
  local p = posed(sample(DASH, c.age), c.side)
  p.floor = true
  return p
end

-- A leap by how it goes, not how long: -1 leaving the ground, 0 at the top
-- of it, 1 as fast down as it left and more in a long fall. Its lead knee
-- drives, it opens out at the top, and its feet come forward to land.
local LEAP = track({
  { -1.1, { 12, 0, 0 }, { -4, 0, 0.9 }, { 1.02, 0, 0 }, { -46, 18, 56, 2 }, { 84, 14, 70, -8 }, { 66, 5, 98, 5 }, { -32, 5, 8, 5 }, { 8, -40 } },
  { -0.6, { 14, 0, 4 }, { -10, -6, 0.9 }, { 1.03, 0, 0 }, { -40, 40, 30, 22 }, { 104, 26, 36, 8 }, { 96, 6, 84, 5 }, { -48, 6, 22, 5 }, { 6, -45 } },
  { 0.0, { 16, 0, 6 }, { -4, -8, 0.9 }, { 1.02, 0, 0 }, { -18, 68, 18, 56 }, { 78, 52, 20, 38 }, { 88, 8, 36, 6 }, { -52, 8, 60, 6 }, { 4, -40 } },
  { 0.6, { 12, 0, 2 }, { 8, -2, 0.9 }, { 1.00, 0, 0 }, { 8, 80, 22, 72 }, { 40, 74, 24, 62 }, { 66, 8, 26, 6 }, { -10, 8, 74, 6 }, { 12, -30 } },
  { 1.1, { 6, 0, 0 }, { 14, 0, 0.9 }, { 0.98, 0, 0 }, { 34, 66, 40, 50 }, { 44, 64, 40, 48 }, { 44, 7, 26, 6 }, { 22, 8, 56, 6 }, { 14, 4 } },
  { 2.2, { 2, 0, 0 }, { 10, 0, 0.9 }, { 0.98, 0, 0 }, { 60, 84, 34, 70 }, { 60, 84, 34, 70 }, { 38, 8, 44, 6 }, { 14, 8, 60, 6 }, { 6, -10 } },
})

function SHAPES.leap(c)
  local quick = 4.6 * sqrt(c.size)
  local u = clamp(-c.vy / quick, -1.1, 2.2)
  local p = posed(sample(LEAP, u), c.foot or 1)
  -- Down a long way: its arms go round and its legs tread.
  local long = smooth((u - 1.2) / 0.8)
  if long > 0 then
    local t = c.time * 9
    for i = 1, 2 do
      local a, arm = t + i * PI, p[i]
      arm[2] += 0.5 * long * sin(a)
      arm[3] += 0.5 * long * cos(a)
      arm[5] += 0.6 * long * sin(a - 0.5)
      arm[6] += 0.5 * long * cos(a - 0.5)
      local leg = p[i + 2]
      leg[3] += 0.4 * long * sin(a)
      leg[6] += 0.4 * long * sin(a - 0.8)
    end
  end
  return p
end

-- Off a wall: the far leg straight behind it, the arms thrown up.
local KICK = track({
  { 0.00, { 0, 0, 0 }, { 14, 0, 0.9 }, { 0.92, 0, 0 }, { 30, 20, 70, -4 }, { 20, 20, 70, -4 }, { 66, 6, 104, 5 }, { -30, 6, 84, 5 }, { 0, -10 } },
  { 0.09, { 22, 0, 8 }, { -14, -8, 0.9 }, { 1.03, 0, 0 }, { 60, 38, 50, 10 }, { 132, 22, 34, 4 }, { 100, 6, 104, 5 }, { -56, 6, 6, 5 }, { 0, -45 } },
  { 0.30, { 18, 0, 6 }, { -10, -8, 0.9 }, { 1.03, 0, 0 }, { -10, 62, 24, 44 }, { 104, 40, 26, 18 }, { 98, 7, 68, 5 }, { -52, 7, 36, 5 }, { 4, -45 } },
})

function SHAPES.wall_jump(c)
  return posed(sample(KICK, c.age), c.foot or 1)
end

-- Once round in the air, tucked, by how far through.
local FLIP = track({
  { 0.00, { 8, 0, 0 }, { -10, 0, 0.8 }, { 1.02, 0, 0 }, { 150, 16, 24, 0 }, { 150, 16, 24, 0 }, { 60, 5, 84, 5 }, { -28, 5, 12, 5 }, { 0, -40 } },
  { 0.18, { 52, 0, 0 }, { 34, 0, 0.2 }, { 1.02, 0, 0 }, { 104, 14, 44, -10 }, { 104, 14, 44, -10 }, { 108, 8, 122, 6 }, { 72, 8, 108, 6 }, { -20, -30 } },
  { 0.45, { 172, 0, 0 }, { 52, 0, 0 }, { 1.00, 0, 0 }, { 58, 16, 62, -20 }, { 58, 16, 62, -20 }, { 122, 10, 138, 6 }, { 116, 10, 136, 6 }, { -25, -25 } },
  { 0.72, { 286, 0, 0 }, { 40, 0, 0 }, { 1.00, 0, 0 }, { 62, 22, 50, -8 }, { 62, 22, 50, -8 }, { 116, 9, 118, 6 }, { 104, 9, 122, 6 }, { -20, -20 } },
  { 0.90, { 344, 0, 0 }, { 14, 0, 0.6 }, { 1.00, 0, 0 }, { 60, 58, 26, 40 }, { 54, 58, 26, 40 }, { 74, 8, 44, 6 }, { 46, 8, 70, 6 }, { 6, -10 } },
  { 1.00, { 364, 0, 0 }, { 10, 0, 0.9 }, { 1.00, 0, 0 }, { 26, 74, 24, 62 }, { 40, 70, 26, 56 }, { 60, 8, 28, 6 }, { 4, 8, 66, 6 }, { 12, -20 } },
})
Poses.flip_time = 0.56

function SHAPES.flip(c)
  local k = c.age / Poses.flip_time
  local p = posed(sample(FLIP, k), c.foot or 1)
  p.fixed = true
  return p
end

function SHAPES.back_flip(c)
  local p = SHAPES.flip(c)
  p.pitch = -p.pitch
  p.bend *= 0.6
  return p
end

-- Down on its feet: taken up by its knees, at a run or stood.
local LAND_RUN = track({
  { 0.00, { 10, 0, 0 }, { 12, 0, 0.9 }, { 0.94, 0, 0 }, { 26, 44, 44, 24 }, { 40, 44, 44, 22 }, { 40, 4, 18, 4 }, { -6, 5, 70, 5 }, { 12, -20 } },
  { 0.07, { 20, 0, 0 }, { 24, 0, 0.9 }, { 0.72, 0, 0 }, { 12, 32, 52, 10 }, { 14, 32, 50, 10 }, { 32, 4, 76, 4 }, { 26, 6, 108, 5 }, { 0, -25 } },
  { 0.20, { 20, 0, 0 }, { 12, 0, 0.9 }, { 0.88, 0, 0 }, { 44, 14, 84, -8 }, { -36, 16, 60, 0 }, { -20, 4, 30, 4 }, { 70, 5, 100, 4 }, { -24, 0 } },
  { 0.34, { 14, 0, 0 }, { 4, 0, 0.9 }, { 0.97, 0, 0 }, { 52, 10, 96, -14 }, { -48, 14, 62, 0 }, { -24, 4, 84, 4 }, { 60, 4, 34, 4 }, { -38, 12 } },
})
local LAND = track({
  { 0.00, { 6, 0, 0 }, { 10, 0, 0.9 }, { 0.96, 0, 0 }, { 34, 50, 40, 30 }, { 34, 50, 40, 30 }, { 22, 7, 24, 5 }, { 8, 7, 22, 5 }, { 10, 6 } },
  { 0.08, { 24, 0, 0 }, { 28, 0, 0.9 }, { 0.62, -0.04, 0 }, { 26, 34, 40, 14 }, { 6, 36, 44, 14 }, { 66, 12, 108, 6 }, { 44, 12, 104, 6 }, { 0, -14 } },
  { 0.24, { 14, 0, 0 }, { 16, 0, 0.9 }, { 0.84, -0.02, 0 }, { 10, 26, 34, 8 }, { 4, 26, 34, 8 }, { 40, 9, 66, 5 }, { 24, 9, 60, 5 }, { 0, 0 } },
  { 0.42, { 3, 0, 0 }, { 4, 0, 0.9 }, { 0.98, 0, 0 }, { 4, 14, 20, 0 }, { 2, 14, 20, 0 }, { 10, 6, 14, 5 }, { -2, 6, 12, 5 }, { 0, 0 } },
})

function SHAPES.land(c)
  local at_a_run = c.speed > 0.35 * c.run
  local p = posed(sample(if at_a_run then LAND_RUN else LAND, c.age), c.foot or 1)
  -- A small drop bends it little.
  local hard = clamp((c.fell or 6) / 9, 0.3, 1.15)
  p.hips = 1 - (1 - p.hips) * hard
  p.bend *= hard
  p.pitch *= hard
  p.floor = true
  return p
end

-- How a move looks at one moment, or nil for one with no pose of its own.
function Poses.shape(name, c)
  local shape = SHAPES[name]
  return if shape then shape(c) else nil
end

Poses.shapes = SHAPES

-- Onto a skeleton -------------------------------------------------------

-- The way a body is turned from upright by a pose, along its `right`
-- (rx, rz) and `ahead` (fx, fz), both level.
local function lean(p, rx, rz, fx, fz)
  local x, y, z, w = about(rx, 0, rz, -(p.pitch - p.slope))
  if p.roll ~= 0 then
    x, y, z, w = mul(x, y, z, w, about(fx, 0, fz, p.roll))
  end
  if p.twist ~= 0 then
    x, y, z, w = mul(x, y, z, w, about(0, 1, 0, p.twist))
  end
  return x, y, z, w
end

-- A way given as `right, up, ahead` of a pose, in the world.
local function turned_way(p, rx, rz, fx, fz, right, up, ahead, dx, dy, dz, dw)
  local x, y, z
  if p.slope ~= 0 then
    local s, c = sin(p.slope), cos(p.slope)
    up, ahead = up * c + ahead * s, ahead * c - up * s
  end
  x, y, z = unit(rx * right + fx * ahead, up, rz * right + fz * ahead)
  if p.fixed then
    return rot(dx, dy, dz, dw, x, y, z)
  end
  return x, y, z
end

-- From one way to another, part of the way.
local function between(ax, ay, az, bx, by, bz, k)
  if k >= 1 then
    return bx, by, bz
  elseif k <= 0 then
    return ax, ay, az
  end
  local x, y, z, w = arc(ax, ay, az, bx, by, bz)
  x, y, z, w = mix(0, 0, 0, 1, x, y, z, w, k)
  return rot(x, y, z, w, ax, ay, az)
end

-- The ways a limb `one` and `two` long points from `x, y, z` to end at a
-- place, or as near it as it goes, its elbow or knee kept towards `p`.
local function bent(x, y, z, tx, ty, tz, one, two, px, py, pz)
  local nx, ny, nz, far = unit(tx - x, ty - y, tz - z)
  far = clamp(far, abs(one - two) * 1.02 + 1e-4, (one + two) * 0.998)
  local c = clamp((one * one + far * far - two * two) / (2 * one * far), -1, 1)
  local s = sqrt(1 - c * c)
  local along = px * nx + py * ny + pz * nz
  px, py, pz = unit(px - nx * along, py - ny * along, pz - nz * along)
  local ux, uy, uz = nx * c + px * s, ny * c + py * s, nz * c + pz * s
  local lx, ly, lz = unit(nx * far - ux * one, ny * far - uy * one, nz * far - uz * one)
  return ux, uy, uz, lx, ly, lz
end

-- The same for limb `i` of pose `p`. Nil when the pose leaves it.
local function limb(p, i, rx, rz, fx, fz, x, y, z, one, two, dx, dy, dz, dw)
  local l = p[i]
  if not l then
    return nil
  end
  local ux, uy, uz = turned_way(p, rx, rz, fx, fz, l[1], l[2], l[3], dx, dy, dz, dw)
  local lx, ly, lz = turned_way(p, rx, rz, fx, fz, l[4], l[5], l[6], dx, dy, dz, dw)
  local to, much = l.to, l.much or 0
  if to and much > 0 then
    local ax, ay, az, bx, by, bz = bent(x, y, z, to.x, to.y, to.z, one, two,
      rx * to.px + fx * to.pz, to.py, rz * to.px + fz * to.pz)
    ux, uy, uz = between(ux, uy, uz, ax, ay, az, much)
    lx, ly, lz = between(lx, ly, lz, bx, by, bz, much)
  end
  return ux, uy, uz, lx, ly, lz
end

-- Lays a turn over bone `b`, which is to stand turned by `N` from where
-- the skeleton has it, when the bone it hangs from is turned by `D`.
local function lay(out, b, dx, dy, dz, dw, nx, ny, nz, nw)
  local qx, qy, qz, qw = mul(dx, dy, dz, dw, b.qx, b.qy, b.qz, b.qw)
  local wx, wy, wz, ww = mul(nx, ny, nz, nw, b.qx, b.qy, b.qz, b.qw)
  local x, y, z, w = mul(-qx, -qy, -qz, qw, wx, wy, wz, ww)
  out[#out + 1] = { place = b.place, x = 0, y = 0, z = 0, qx = x, qy = y, qz = z, qw = w }
end

local LIMBS = {
  { "leftUpperArm", "leftLowerArm", "leftHand", "leftShoulder" },
  { "rightUpperArm", "rightLowerArm", "rightHand", "rightShoulder" },
  { "leftUpperLeg", "leftLowerLeg", "leftFoot" },
  { "rightUpperLeg", "rightLowerLeg", "rightFoot" },
}

-- The turns to lay over a skeleton for pose `a`, `k` of the way from pose
-- `b` (nil for none), at `weight`.
--
-- `bones` has each bone found, by name: its `place`, where it is (`x y z`)
-- and how it is turned (`qx qy qz qw`) in the world as the character's own
-- clips have it. `body` has the character's level `rx rz` (right) and `fx
-- fz` (ahead), the height of the `ground` under it, how long its `leg` is,
-- its `size` (1 for a person) and the `scale` of its bones' own lengths.
-- Answers a list of what to lay over which bone, and for each of a pose's
-- limbs, in their order, where its hand or foot is then and where the limb
-- begins: `{x, y, z, x, y, z}`. Its arms go `arms` of the way (nil for all
-- of it).
function Poses.solve(bones, body, a, b, k, weight, arms)
  local out, ends = {}, {}
  local hips = bones.hips
  if not hips then
    return out, ends
  end
  local rx, rz, fx, fz, leg = body.rx, body.rz, body.fx, body.fz, body.leg
  local size = body.size or 1

  -- How far its hips are above where its legs begin, and its ankles above
  -- its soles.
  local ankle, seat = 0.085 * size, 0
  local one, two = bones.leftUpperLeg, bones.rightUpperLeg
  if one and two then
    local mx, my, mz = (one.x + two.x) / 2 - hips.x, (one.y + two.y) / 2 - hips.y, (one.z + two.z) / 2 - hips.z
    seat = sqrt(mx * mx + my * my + mz * mz)
    if my > 0 then
      seat = -seat
    end
  end

  local function part(from, to)
    return if b then from + (to - from) * k else to
  end

  -- The hips: turned, and moved to where the pose has them.
  local ax, ay, az, aw = lean(a, rx, rz, fx, fz)
  local hx, hy, hz, hw = ax, ay, az, aw
  local bx, by, bz, bw = ax, ay, az, aw
  local function lift(p)
    if not p.hips then
      return 0
    end
    -- Sat on the ground it is as low as its hips go.
    return body.ground + p.hips * leg + (ankle + seat) * clamp((p.hips - 0.2) / 0.8, 0, 1.1) - hips.y
  end
  local up, out_to, ahead = lift(a), a.side * leg, a.ahead * leg
  if b then
    bx, by, bz, bw = lean(b, rx, rz, fx, fz)
    hx, hy, hz, hw = mix(bx, by, bz, bw, ax, ay, az, aw, k)
    up = part(lift(b), up)
    out_to = part(b.side * leg, out_to)
    ahead = part(b.ahead * leg, ahead)
  end
  local dx, dy, dz, dw = mix(0, 0, 0, 1, hx, hy, hz, hw, weight)
  local mx = (rx * out_to + fx * ahead) * weight
  local my = up * weight
  local mz = (rz * out_to + fz * ahead) * weight
  lay(out, hips, 0, 0, 0, 1, dx, dy, dz, dw)
  local moved = out[1]
  moved.x, moved.y, moved.z = rot(-hips.qx, -hips.qy, -hips.qz, hips.qw, mx, my, mz)
  local per = 1 / body.scale
  moved.x, moved.y, moved.z = moved.x * per, moved.y * per, moved.z * per

  -- Its back on them, bent along its length where it has a chest too: `s`
  -- is how the bone its arms hang from is turned, and `held` where it is.
  local sx, sy, sz, sw = dx, dy, dz, dw
  local held, cx, cy, cz = hips, hips.x + mx, hips.y + my, hips.z + mz
  local ox, oy, oz = cx, cy, cz
  local back = { bones.spine, bones.chest }
  if back[1] and back[2] and back[1].place == back[2].place then
    back[2] = nil
  end
  local bend, turn = part(if b then b.bend else 0, a.bend) * weight, part(if b then b.turn else 0, a.turn) * weight
  local share = if bones.spine and back[2] then 0.5 else 1
  for i = 1, 2 do
    local bone = back[i]
    if bone then
      local x, y, z = rot(sx, sy, sz, sw, bone.x - held.x, bone.y - held.y, bone.z - held.z)
      cx, cy, cz, held = cx + x, cy + y, cz + z, bone
      if bend ~= 0 or turn ~= 0 then
        -- About the body's own right and up, as it is turned now.
        local wx, wy, wz = rot(sx, sy, sz, sw, rx, 0, rz)
        local vx, vy, vz = rot(sx, sy, sz, sw, 0, 1, 0)
        local px, py, pz, pw = about(wx, wy, wz, -bend * share)
        px, py, pz, pw = mul(px, py, pz, pw, about(vx, vy, vz, turn * share))
        px, py, pz, pw = mul(px, py, pz, pw, sx, sy, sz, sw)
        lay(out, bone, sx, sy, sz, sw, px, py, pz, pw)
        sx, sy, sz, sw = px, py, pz, pw
      end
    end
  end
  local head = bones.head
  if head then
    local level = part(if b then b.level else 0, a.level)
    local look = part(if b then b.look or 0 else 0, a.look or 0) * weight
    if level > 0 or look ~= 0 then
      local x, y, z, w = mix(sx, sy, sz, sw, 0, 0, 0, 1, level)
      if look ~= 0 then
        x, y, z, w = mul(x, y, z, w, about(rx, 0, rz, look))
      end
      lay(out, head, sx, sy, sz, sw, x, y, z, w)
    end
  end

  -- Each arm from its shoulder and each leg from its hip.
  local floor = a.floor or (b and b.floor)
  local slope = part(if b then b.slope else 0, a.slope)
  for i, names in LIMBS do
    local one, two, tip = bones[names[1]], bones[names[2]], bones[names[3]]
    if one and two then
      local is_arm = i <= RIGHT_ARM
      local px, py, pz, pw, x, y, z = dx, dy, dz, dw, ox, oy, oz
      local from = hips
      if is_arm then
        px, py, pz, pw, x, y, z, from = sx, sy, sz, sw, cx, cy, cz, held
      end
      local much = if is_arm then weight * (arms or 1) else weight
      -- Which way its halves go: from a joint at x, y, z.
      local _, _, _, first = unit(two.x - one.x, two.y - one.y, two.z - one.z)
      local second = first
      if tip then
        _, _, _, second = unit(tip.x - two.x, tip.y - two.y, tip.z - two.z)
      end
      local jx, jy, jz = rot(px, py, pz, pw, one.x - from.x, one.y - from.y, one.z - from.z)
      jx, jy, jz = x + jx, y + jy, z + jz

      -- Its collar goes up and round with an arm raised or thrown forward.
      local collar = is_arm and bones[names[4]]
      if collar and a[i] then
        local wx, wy, wz = limb(a, i, rx, rz, fx, fz, jx, jy, jz, first, second, ax, ay, az, aw)
        if b then
          local vx, vy, vz = limb(b, i, rx, rz, fx, fz, jx, jy, jz, first, second, bx, by, bz, bw)
          if vx then
            wx, wy, wz = between(vx, vy, vz, wx, wy, wz, k)
          end
        end
        local vx, vy, vz = rot(px, py, pz, pw, 0, 1, 0)
        local gx, gy, gz = rot(px, py, pz, pw, fx, 0, fz)
        local s = if i == LEFT_ARM then 1 else -1
        local raised = clamp(0.12 + 0.42 * (wx * vx + wy * vy + wz * vz), 0, 0.5) * much * s
        local round = -0.3 * (wx * gx + wy * gy + wz * gz) * much * s
        local ex, ey, ez, ew = about(gx, gy, gz, raised)
        local qx, qy, qz, qw = about(vx, vy, vz, round)
        qx, qy, qz, qw = mul(ex, ey, ez, ew, qx, qy, qz, qw)
        qx, qy, qz, qw = mul(qx, qy, qz, qw, px, py, pz, pw)
        lay(out, collar, px, py, pz, pw, qx, qy, qz, qw)
        local kx, ky, kz = rot(px, py, pz, pw, collar.x - from.x, collar.y - from.y, collar.z - from.z)
        local tx, ty, tz = rot(qx, qy, qz, qw, one.x - collar.x, one.y - collar.y, one.z - collar.z)
        jx, jy, jz = x + kx + tx, y + ky + ty, z + kz + tz
        px, py, pz, pw = qx, qy, qz, qw
      end
      x, y, z = jx, jy, jz

      -- Which way its halves point now, turned with the body.
      local ux, uy, uz = unit(two.x - one.x, two.y - one.y, two.z - one.z)
      local lx, ly, lz = ux, uy, uz
      if tip then
        lx, ly, lz = unit(tip.x - two.x, tip.y - two.y, tip.z - two.z)
      end
      ux, uy, uz = rot(px, py, pz, pw, ux, uy, uz)
      lx, ly, lz = rot(px, py, pz, pw, lx, ly, lz)
      local gx, gy, gz, hx2, hy2, hz2 = limb(a, i, rx, rz, fx, fz, x, y, z, first, second, ax, ay, az, aw)
      if not gx then
        gx, gy, gz, hx2, hy2, hz2 = ux, uy, uz, lx, ly, lz
      end
      if b then
        local ex, ey, ez, vx, vy, vz = limb(b, i, rx, rz, fx, fz, x, y, z, first, second, bx, by, bz, bw)
        if not ex then
          ex, ey, ez, vx, vy, vz = ux, uy, uz, lx, ly, lz
        end
        gx, gy, gz = between(ex, ey, ez, gx, gy, gz, k)
        hx2, hy2, hz2 = between(vx, vy, vz, hx2, hy2, hz2, k)
      end
      gx, gy, gz = between(ux, uy, uz, gx, gy, gz, much)
      hx2, hy2, hz2 = between(lx, ly, lz, hx2, hy2, hz2, much)
      if floor then
        -- Never through the ground, whatever its proportions.
        local tx, ty, tz = x + gx * first + hx2 * second, y + gy * first + hy2 * second, z + gz * first + hz2 * second
        local along = (tx - ox) * fx + (tz - oz) * fz
        local low = body.ground + slope * along + (if is_arm then 0.04 * size else ankle)
        if ty < low then
          local nx, ny, nz = unit(tx - x, ty - y, tz - z)
          local on = gx * nx + gy * ny + gz * nz
          gx, gy, gz, hx2, hy2, hz2 = bent(x, y, z, tx, low, tz, first, second,
            gx - nx * on + fx * 0.02, gy - ny * on, gz - nz * on + fz * 0.02)
        end
      end
      local qx, qy, qz, qw = arc(ux, uy, uz, gx, gy, gz)
      qx, qy, qz, qw = mul(qx, qy, qz, qw, px, py, pz, pw)
      lay(out, one, px, py, pz, pw, qx, qy, qz, qw)
      -- The lower half, turned with the upper first.
      if tip then
        lx, ly, lz = unit(rot(qx, qy, qz, qw, tip.x - two.x, tip.y - two.y, tip.z - two.z))
      else
        lx, ly, lz = gx, gy, gz
      end
      local tx, ty, tz, tw = arc(lx, ly, lz, hx2, hy2, hz2)
      tx, ty, tz, tw = mul(tx, ty, tz, tw, qx, qy, qz, qw)
      lay(out, two, qx, qy, qz, qw, tx, ty, tz, tw)
      ends[i] = {
        x + gx * first + hx2 * second, y + gy * first + hy2 * second, z + gz * first + hz2 * second, x, y, z,
      }
      if tip and not is_arm then
        local toes = part(if b then b.toes[i - 2] else 0, a.toes[i - 2])
        if toes ~= 0 then
          local px2, py2, pz2, pw2 = about(rx, 0, rz, toes * weight)
          px2, py2, pz2, pw2 = mul(px2, py2, pz2, pw2, tx, ty, tz, tw)
          lay(out, tip, tx, ty, tz, tw, px2, py2, pz2, pw2)
        end
      end
    end
  end
  return out, ends
end

-- How long a skeleton's leg and arm are, from where its joints are.
function Poses.lengths(bones)
  local function long(names)
    local one, two, tip = bones[names[1]], bones[names[2]], bones[names[3]]
    if not (one and two) then
      return nil
    end
    local _, _, _, a = unit(two.x - one.x, two.y - one.y, two.z - one.z)
    if not tip then
      return a * 2
    end
    local _, _, _, b = unit(tip.x - two.x, tip.y - two.y, tip.z - two.z)
    return a + b
  end
  return long(LIMBS[LEFT_LEG]) or long(LIMBS[RIGHT_LEG]), long(LIMBS[LEFT_ARM]) or long(LIMBS[RIGHT_ARM])
end

return Poses
