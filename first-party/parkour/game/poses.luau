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
local min, max, acos = math.min, math.max, math.acos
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

-- The bones a pose moves, by the names every skeleton's are found by.
Poses.bones = {
  "hips", "spine", "head",
  "leftUpperArm", "leftLowerArm", "leftHand",
  "rightUpperArm", "rightLowerArm", "rightHand",
  "leftUpperLeg", "leftLowerLeg", "leftFoot",
  "rightUpperLeg", "rightLowerLeg", "rightFoot",
}

-- Strides a second up a wall.
Poses.climb_rate = 2.4

local LEFT_ARM, RIGHT_ARM, LEFT_LEG, RIGHT_LEG = 1, 2, 3, 4
Poses.LEFT_ARM, Poses.RIGHT_ARM, Poses.LEFT_LEG, Poses.RIGHT_LEG = 1, 2, 3, 4

-- A pose is a table of
--   pitch roll twist   how the body is turned from upright: forward, to
--                      its right, to its left
--   bend turn          the same for its chest, on top
--   level              how upright its head stays, 0 with the chest to 1
--   hips               how high its hips are above its soles, in legs, or
--                      nil to leave them
--   rise ahead side    moves them, in legs
--   slope              tilts the whole pose to the ground or the line it
--                      follows, up to the front
--   fixed              its limbs turn with its body, as in a somersault
--   [1] to [4]         left arm, right arm, left leg, right leg: the way
--                      its upper and lower half point, `right, up, ahead`
--                      each, or a `place` to reach with the way its elbow
--                      or knee points. Nil leaves that limb to its clip.
--   toes               how far its feet are bent up
--
-- What a shape is told, `c`:
--   age (seconds into the move), speed, run (its own running speed), side
--   (1 right, -1 left), style, flow, time, steps (strides a second along
--   a wall), seed (its own number), size (1
--   for a person), wide (half its width), leg and arm (their lengths),
--   vx vy vz, line (how steep its line is, up to the front), up and over
--   (how far through going up and over an obstacle it is, 0 to 1), hold
--   (x, y, z it holds in the world), and `at(right, up, ahead)` (a place
--   in the world from its soles).

local function reach(x, y, z, px, py, pz)
  return { x = x, y = y, z = z, px = px, py = py, pz = pz }
end

-- One leg of a run at `phase`, `x` out to the side.
local function running_leg(phase, x, high)
  local thigh = 0.3 + (high or 0.85) * sin(phase)
  local knee = 0.3 + 1.25 * max(0, sin(phase + 0.7))
  return { x, -cos(thigh), sin(thigh), x * 0.6, -cos(thigh - knee), sin(thigh - knee) }
end

-- One arm of a run, swinging against the leg at `phase` on its side.
local function running_arm(phase, x)
  local a = 0.1 - 0.8 * sin(phase)
  return { x, -cos(a), sin(a), -x * 0.5, -cos(a + 1.4), sin(a + 1.4) }
end

local SHAPES = {}

function SHAPES.slide(c)
  -- Down on one hip, the front leg out along the ground, the other folded
  -- under it, one hand behind for balance.
  local lead = c.side
  local shake = 0.03 * sin(c.time * 31 + c.seed) * min(1, c.speed / c.run)
  local front = { 0.1 * lead, -0.13 + shake, 1, 0.06 * lead, -0.2 - shake, 1 }
  local under = { -0.5 * lead, 0.12, 0.9, 0.75 * lead, -0.34, -0.42 }
  local behind = { -0.62 * lead, -0.62, -0.5, -0.12 * lead, -0.9, -0.42 }
  local out = { 0.62 * lead, 0.02 + shake, 0.62, 0.25 * lead, 0.62, 0.72 }
  return {
    pitch = -0.72, roll = -0.16 * lead, twist = 0.18 * lead, bend = 0.3, turn = 0,
    level = 0.75, hips = 0.27, rise = 0, ahead = -0.08, side = 0, slope = c.line,
    if lead > 0 then behind else out, if lead > 0 then out else behind,
    if lead > 0 then under else front, if lead > 0 then front else under,
    toes = 0.35,
  }
end

-- Over something: a hand planted on its top, in the way its height, depth
-- and speed ask for.
function SHAPES.vault(c)
  local up, over, side, size = c.up, c.over, c.side, c.size
  local style = c.style
  local hold = c.hold
  local planted = over < 0.85
  local function hand(across)
    if not (planted and hold) then
      return nil
    end
    return reach(hold.x + c.rx * across * size, hold.y + 0.07 * size, hold.z + c.rz * across * size,
      across * 2.4, -0.3, -0.8)
  end
  if style == 1 then
    -- One foot on it and off again.
    local step = smooth(up)
    local lead = { 0.12 * side, -0.25 - 0.7 * over, 1 - 0.9 * over, 0.04 * side, -1, -0.2 - 0.5 * over }
    local trail = { -0.1 * side, -0.95 + 0.3 * over, -0.4 + 1.1 * over, -0.05 * side, -0.62, -0.85 + 0.5 * over }
    local ahead = { 0.25 * side, -0.55, 0.75, -0.2 * side, 0.45, 0.9 }
    local back = { -0.3 * side, -0.75, -0.6, 0, -0.75, 0.55 }
    return {
      pitch = 0.3 * step, roll = 0, twist = -0.12 * side, bend = 0.12, turn = 0, level = 0.8,
      hips = nil, rise = -0.12 * step, ahead = 0, side = 0, slope = 0,
      if side > 0 then ahead else back, if side > 0 then back else ahead,
      if side > 0 then trail else lead, if side > 0 then lead else trail, toes = 0,
    }
  elseif style == 3 then
    -- Both hands on it, the knees through between them.
    local through = smooth(over * 1.3)
    local away = { 0.3, -0.75, -0.55 - 0.3 * through, 0.15, -0.8, -0.5 }
    local l = hand(-0.2) or { -away[1], away[2], away[3], -away[4], away[5], away[6] }
    local r = hand(0.2) or away
    local tuck = 1 - 0.75 * max(0, up * 2 - 1)
    return {
      pitch = 1.05 - 0.75 * through, roll = 0, twist = 0, bend = 0.25, turn = 0, level = 0.65,
      hips = 0.98 - 0.22 * up - 0.02 * through, rise = 0, ahead = -0.15 + 0.2 * through, side = 0, slope = 0,
      l, r,
      { -0.22, -0.55 * tuck - 0.1, -0.25 + 1.2 * through + 0.7 * up, -0.1, -0.7, -0.75 + 0.7 * through },
      { 0.22, -0.55 * tuck - 0.1, -0.35 + 1.2 * through + 0.7 * up, 0.1, -0.7, -0.75 + 0.7 * through },
      toes = 0,
    }
  elseif style == 4 then
    -- Slowly: a hand behind, both legs swung over in front.
    local swing = smooth(up)
    local free = { -0.75 * side, 0.1, 0.45, -0.3 * side, 0.4, 0.8 }
    local plant = hand(0.3 * side) or { 0.4 * side, -0.8, -0.45, 0.1 * side, -0.95, -0.2 }
    return {
      pitch = -0.4 * swing, roll = 0.2 * side, twist = 0, bend = 0.2, turn = 0, level = 0.9,
      hips = 0.95 - 0.4 * swing, rise = 0, ahead = -0.05, side = 0.1 * side, slope = 0,
      if side > 0 then free else plant, if side > 0 then plant else free,
      { -0.15, -0.35 + 0.4 * swing, 0.9, -0.05, -0.55 + 0.35 * swing, 0.7 * swing + 0.1 },
      { 0.1, -0.6 + 0.55 * swing, 0.8, 0.05, -0.8 + 0.5 * swing, 0.55 * swing }, toes = 0.2,
    }
  elseif style == 5 then
    -- Up onto it: hands on its top, pushed down past them, then a knee up.
    local press = smooth(up)
    local plant = 0.24
    return {
      pitch = 0.45 + 0.25 * sin(press * PI), roll = 0, twist = 0.1 * side, bend = 0.2, turn = 0, level = 0.7,
      hips = 1 - 0.38 * press + 0.2 * over, rise = 0, ahead = -0.1, side = 0, slope = 0,
      hand(-plant), hand(plant),
      if side > 0 then { -0.15, -0.8, -0.35, -0.05, -0.8, -0.6 } else { -0.3, -0.75 + 0.8 * press, 0.55 + 0.4 * press, 0, -0.95, -0.2 },
      if side > 0 then { 0.3, -0.75 + 0.8 * press, 0.55 + 0.4 * press, 0, -0.95, -0.2 } else { 0.15, -0.8, -0.35, 0.05, -0.8, -0.6 },
      toes = 0,
    }
  end
  -- At speed: one hand on it, both legs swung past on the other side.
  local swing = smooth(up * 1.1)
  local land = smooth(over * 1.6 - 0.6)
  local flung = { -0.85 * side, 0.15, -0.15, -0.6 * side, 0.45, 0.35 }
  local plant = hand(0.26 * side) or { 0.4 * side, -0.75, -0.55, 0.15 * side, -0.9, -0.35 }
  local s = -side
  local near = { (0.75 * swing + 0.1) * s, -0.35 - 0.4 * land, 0.75, (0.7 - 0.6 * land) * s, -0.3 - 0.6 * land, 0.45 - 0.2 * land }
  local far = { (0.5 * swing + 0.1) * s, -0.45 - 0.2 * land, 0.45 - 0.5 * land, (0.55 - 0.5 * land) * s, -0.45, -0.45 }
  return {
    pitch = 0.42 * swing * (1 - 0.6 * land), roll = 0.5 * side * swing * (1 - land), twist = -0.2 * side * swing,
    bend = 0.1, turn = 0, level = 0.85,
    hips = 0.98 - 0.36 * swing * (1 - 0.7 * land), rise = 0, ahead = 0, side = -0.12 * side * swing, slope = 0,
    if side > 0 then flung else plant, if side > 0 then plant else flung,
    if side > 0 then near else far, if side > 0 then far else near, toes = 0,
  }
end

function SHAPES.wall_run(c)
  -- Feet to the wall, body out from it, the near hand brushing along.
  local side, size = c.side, c.size
  local phase = TAU * c.steps * c.time
  local wall = reach(0, 0, 0, side * 0.35, -0.8, -0.5)
  wall.x, wall.y, wall.z = c.at(side * (c.wide + 0.01 * size), 1.32 * size, 0.42 * size)
  local free = running_arm(phase + (if side > 0 then 0 else PI), -side * 0.45)
  return {
    pitch = 0.2, roll = -0.36 * side, twist = -0.12 * side, bend = 0.05, turn = 0.12 * sin(phase), level = 0.7,
    hips = nil, rise = 0.03 * abs(sin(phase)) - 0.04, ahead = 0, side = -0.1 * side, slope = 0,
    if side > 0 then free else wall, if side > 0 then wall else free,
    running_leg(phase, 0.36 * side - 0.05), running_leg(phase + PI, 0.36 * side + 0.05), toes = 0,
  }
end

function SHAPES.wall_climb(c)
  -- Up it on the toes, a hand after a foot.
  local size = c.size
  local phase = TAU * Poses.climb_rate * c.time
  local function hand(side, high)
    local x, y, z = c.at(side * 0.2 * size, (1.55 + 0.32 * high) * size, c.wide + 0.02 * size)
    return reach(x, y, z, side * 0.9, -0.6, -0.3)
  end
  local function leg(p, x)
    local thigh = 0.95 + 0.6 * sin(p)
    local knee = 1.25 + 0.65 * sin(p)
    return { x, -cos(thigh), sin(thigh), x * 0.5, -cos(thigh - knee), sin(thigh - knee) }
  end
  return {
    pitch = -0.1, roll = 0.05 * sin(phase), twist = 0.1 * sin(phase), bend = 0.05, turn = 0, level = 0.4,
    hips = nil, rise = -0.06, ahead = -0.18, side = 0, slope = 0,
    hand(-1, sin(phase)), hand(1, -sin(phase)), leg(phase + PI, -0.16), leg(phase, 0.16), toes = -0.3,
  }
end

function SHAPES.zipline(c)
  -- Both hands on the handle, the legs trailing and swaying.
  local size, t = c.size, c.time + c.seed * 0.37
  local sway = sin(t * 2.6)
  local quick = clamp(c.speed / (2 * c.run), 0.2, 1.2)
  local l, r
  if c.hold then
    local w = 0.13 * size
    l = reach(c.hold.x - c.rx * w, c.hold.y, c.hold.z - c.rz * w, -0.9, -0.25, 0.35)
    r = reach(c.hold.x + c.rx * w, c.hold.y, c.hold.z + c.rz * w, 0.9, -0.25, 0.35)
  end
  return {
    pitch = -0.22 * quick + 0.04 * sway, roll = 0.07 * sin(t * 1.9), twist = 0.14 * sin(t * 1.3), bend = 0, turn = 0,
    level = 0.6, hips = nil, rise = 0, ahead = 0.12 * quick, side = 0, slope = 0,
    l, r,
    { -0.08, -0.82, 0.5 * quick + 0.08 * sway, -0.02, -0.72, -0.62 * quick },
    { 0.1, -0.92, 0.22 * quick - 0.08 * sway, 0.05, -0.62, -0.78 * quick }, toes = -0.35,
  }
end

function SHAPES.grapple(c)
  -- One hand up the rope, the body after it.
  local h = c.hold
  local pull = c.style ~= 2
  local steep = clamp(c.line, -0.4, 1)
  local kick = sin(c.time * 5) * 0.06
  local up_rope, by_hip
  if h then
    up_rope = reach(h.x, h.y, h.z, 0.5, -0.8, -0.3)
    if not pull then
      local x, y, z = c.at(0, 0, 0)
      by_hip = reach(
        x + (h.x - x) * 0.72, y + (h.y - y) * 0.72, z + (h.z - z) * 0.72, -0.8, -0.5, 0.2)
    end
  end
  if pull then
    return {
      pitch = 0.75 - 0.6 * steep, roll = -0.12, twist = 0.35, bend = -0.05, turn = 0.1, level = 0.8,
      hips = nil, rise = 0, ahead = 0, side = 0, slope = 0,
      { -0.55, -0.5, -0.62, -0.25, -0.8, -0.45 }, up_rope,
      { -0.14, -0.45 + kick, 0.85, -0.05, -0.9, -0.42 }, { 0.12, -0.86, -0.5 - kick, 0.05, -0.6, -0.8 }, toes = -0.4,
    }
  end
  -- Hung on it, the legs swung the way it goes.
  local going = clamp(c.ahead_speed / c.run, -1.2, 1.2)
  local rising = clamp(c.vy / c.run, -1, 1)
  local lead = clamp(0.35 * going + 0.5 * going * rising, -0.7, 1)
  return {
    pitch = -0.35 * lead, roll = 0, twist = 0.15, bend = 0, turn = 0, level = 0.7,
    hips = nil, rise = 0, ahead = 0, side = 0, slope = 0,
    by_hip, up_rope,
    { -0.08, -0.85, lead, -0.03, -0.9, lead * 0.6 - 0.25 },
    { 0.1, -0.9, lead * 0.7 - 0.1, 0.04, -0.75, lead * 0.5 - 0.6 }, toes = -0.4,
  }
end

function SHAPES.rail(c)
  -- Side on and low, a foot before and a foot behind, arms out.
  local size, t = c.size, c.time + c.seed * 0.61
  local wave = sin(t * 3.1) + 0.5 * sin(t * 5.3)
  local slope = c.line
  local gap = 0.3 * size
  local function foot(ahead, px, pz)
    local x, y, z = c.at(0, (0.09 + 0) * size + slope * ahead, ahead)
    return reach(x, y, z, px, 0.1, pz)
  end
  return {
    pitch = 0.18, roll = 0.05 * wave, twist = -1.05, bend = 0.25, turn = 0.55, level = 1,
    hips = 0.74 + 0.03 * sin(t * 4.1), rise = 0, ahead = -0.02, side = -0.06, slope = 0,
    { -0.45, 0.22 + 0.16 * wave, 0.8, -0.25, 0.35 + 0.1 * wave, 0.75 },
    { 0.55, 0.18 - 0.16 * wave, -0.75, 0.3, 0.3 - 0.1 * wave, -0.8 },
    foot(gap, 0.9, 0.6), foot(-gap, 0.9, -0.35), toes = 0,
  }
end

function SHAPES.roll(c)
  -- Once round over a shoulder, knees in.
  local p = clamp(c.age / c.lasts, 0, 1)
  local round = smooth(p) * 0.6 + p * 0.4
  local tuck = min(1, sin(p * PI) * 1.8)
  local drop = 1 - 0.45 * tuck
  return {
    pitch = if p >= 1 then 0 else TAU * round, roll = 0.35 * sin(p * PI) * c.side, twist = 0, bend = 0.75 * tuck, turn = 0,
    level = 0, hips = drop, rise = 0, ahead = 0, side = 0, slope = 0, fixed = true,
    { -0.35, -0.5, 0.7 * tuck + 0.15, 0.3 * tuck, -0.55, 0.8 * tuck }, { 0.35, -0.5, 0.7 * tuck + 0.15, -0.3 * tuck, -0.55, 0.8 * tuck },
    { -0.18, -1 + 1.15 * tuck, 0.95 * tuck, -0.08, -0.85, -0.6 * tuck }, { 0.18, -1 + 1.05 * tuck, 0.95 * tuck, 0.08, -0.85, -0.7 * tuck },
    toes = -0.2,
  }
end

function SHAPES.dash(c)
  -- Flat out, arms swept back.
  return {
    pitch = 0.62, roll = 0, twist = 0, bend = 0.05, turn = 0, level = 0.85,
    hips = 0.86, rise = 0, ahead = 0, side = 0, slope = 0,
    { -0.35, -0.45, -0.82, -0.2, -0.35, -0.9 }, { 0.35, -0.45, -0.82, 0.2, -0.35, -0.9 },
    { -0.1, -0.35, 0.94, -0.05, -0.75, -0.65 }, { 0.1, -0.72, -0.7, 0.05, -0.35, -0.94 }, toes = -0.3,
  }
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

-- The ways a limb `one` and `two` long points from `x, y, z` in pose `p`:
-- its upper half's, then its lower half's. Nil when the pose leaves it.
local function limb(p, i, rx, rz, fx, fz, x, y, z, one, two, dx, dy, dz, dw)
  local l = p[i]
  if not l then
    return nil
  end
  if not l.px then
    local ux, uy, uz = turned_way(p, rx, rz, fx, fz, l[1], l[2], l[3], dx, dy, dz, dw)
    return ux, uy, uz, turned_way(p, rx, rz, fx, fz, l[4], l[5], l[6], dx, dy, dz, dw)
  end
  -- To its place, its elbow or knee kept to one side.
  local nx, ny, nz, far = unit(l.x - x, l.y - y, l.z - z)
  far = clamp(far, abs(one - two) * 1.02 + 1e-4, (one + two) * 0.998)
  local c = clamp((one * one + far * far - two * two) / (2 * one * far), -1, 1)
  local s = sqrt(1 - c * c)
  local px, py, pz = rx * l.px + fx * l.pz, l.py, rz * l.px + fz * l.pz
  local along = px * nx + py * ny + pz * nz
  px, py, pz = unit(px - nx * along, py - ny * along, pz - nz * along)
  local ux, uy, uz = nx * c + px * s, ny * c + py * s, nz * c + pz * s
  return ux, uy, uz, unit(nx * far - ux * one, ny * far - uy * one, nz * far - uz * one)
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

-- Lays a turn over bone `b`, which is to stand turned by `N` from where
-- the skeleton has it, when the bone it hangs from is turned by `D`.
local function lay(out, b, dx, dy, dz, dw, nx, ny, nz, nw)
  local qx, qy, qz, qw = mul(dx, dy, dz, dw, b.qx, b.qy, b.qz, b.qw)
  local wx, wy, wz, ww = mul(nx, ny, nz, nw, b.qx, b.qy, b.qz, b.qw)
  local x, y, z, w = mul(-qx, -qy, -qz, qw, wx, wy, wz, ww)
  out[#out + 1] = { place = b.place, x = 0, y = 0, z = 0, qx = x, qy = y, qz = z, qw = w }
end

local LIMBS = {
  { "leftUpperArm", "leftLowerArm", "leftHand", true },
  { "rightUpperArm", "rightLowerArm", "rightHand", true },
  { "leftUpperLeg", "leftLowerLeg", "leftFoot", false },
  { "rightUpperLeg", "rightLowerLeg", "rightFoot", false },
}

-- The turns to lay over a skeleton for pose `a`, `k` of the way from pose
-- `b` (nil for none), at `weight`.
--
-- `bones` has each bone found, by name: its `place`, where it is (`x y z`)
-- and how it is turned (`qx qy qz qw`) in the world as the character's own
-- clips have it. `body` has the character's level `rx rz` (right) and `fx
-- fz` (ahead), the height of the `ground` under it, how long its `leg` is
-- and the `scale` of its bones' own lengths. Answers a list of what to lay
-- over which bone, and for each of a pose's limbs, in their order, where its
-- hand or foot is then and where the limb begins: `{x, y, z, x, y, z}`. Its
-- arms go `arms` of the way (nil for all of it).
function Poses.solve(bones, body, a, b, k, weight, arms)
  local out, ends = {}, {}
  local hips = bones.hips
  if not hips then
    return out, ends
  end
  local rx, rz, fx, fz, leg = body.rx, body.rz, body.fx, body.fz, body.leg

  -- The hips: turned, and moved to where the pose has them.
  local ax, ay, az, aw = lean(a, rx, rz, fx, fz)
  local hx, hy, hz, hw = ax, ay, az, aw
  local bx, by, bz, bw = ax, ay, az, aw
  local function lift(p)
    local up = p.rise * leg
    if p.hips then
      up += body.ground + p.hips * leg - hips.y
    end
    return up
  end
  local up, out_to, ahead = lift(a), a.side * leg, a.ahead * leg
  if b then
    bx, by, bz, bw = lean(b, rx, rz, fx, fz)
    hx, hy, hz, hw = mix(bx, by, bz, bw, ax, ay, az, aw, k)
    up = lift(b) + (up - lift(b)) * k
    out_to = b.side * leg + (out_to - b.side * leg) * k
    ahead = b.ahead * leg + (ahead - b.ahead * leg) * k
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
  local ox, oy, oz = hips.x + mx, hips.y + my, hips.z + mz

  -- The chest on them.
  local sx, sy, sz, sw = dx, dy, dz, dw
  local spine = bones.spine
  local cx, cy, cz = ox, oy, oz
  if spine then
    local x, y, z = rot(dx, dy, dz, dw, spine.x - hips.x, spine.y - hips.y, spine.z - hips.z)
    cx, cy, cz = ox + x, oy + y, oz + z
    local bend, turn = a.bend, a.turn
    if b then
      bend, turn = b.bend + (bend - b.bend) * k, b.turn + (turn - b.turn) * k
    end
    if bend ~= 0 or turn ~= 0 then
      -- About the body's own right and up, as it is turned now.
      local wx, wy, wz = rot(dx, dy, dz, dw, rx, 0, rz)
      local vx, vy, vz = rot(dx, dy, dz, dw, 0, 1, 0)
      local px, py, pz, pw = about(wx, wy, wz, -bend * weight)
      px, py, pz, pw = mul(px, py, pz, pw, about(vx, vy, vz, turn * weight))
      sx, sy, sz, sw = mul(px, py, pz, pw, dx, dy, dz, dw)
      lay(out, spine, dx, dy, dz, dw, sx, sy, sz, sw)
    end
  end
  local head = bones.head
  if head then
    local level = if b then b.level + (a.level - b.level) * k else a.level
    if level > 0 then
      local x, y, z, w = mix(sx, sy, sz, sw, 0, 0, 0, 1, level)
      lay(out, head, sx, sy, sz, sw, x, y, z, w)
    end
  end

  -- Each arm from its shoulder and each leg from its hip.
  for i, names in LIMBS do
    local one, two, tip = bones[names[1]], bones[names[2]], bones[names[3]]
    if one and two then
      local px, py, pz, pw, x, y, z
      if names[4] and spine then
        px, py, pz, pw = sx, sy, sz, sw
        x, y, z = rot(sx, sy, sz, sw, one.x - spine.x, one.y - spine.y, one.z - spine.z)
        x, y, z = cx + x, cy + y, cz + z
      else
        px, py, pz, pw = dx, dy, dz, dw
        x, y, z = rot(dx, dy, dz, dw, one.x - hips.x, one.y - hips.y, one.z - hips.z)
        x, y, z = ox + x, oy + y, oz + z
      end
      -- Which way its halves point now, turned with the body.
      local ux, uy, uz, first = unit(two.x - one.x, two.y - one.y, two.z - one.z)
      local lx, ly, lz, second = ux, uy, uz, first
      if tip then
        lx, ly, lz, second = unit(tip.x - two.x, tip.y - two.y, tip.z - two.z)
      end
      ux, uy, uz = rot(px, py, pz, pw, ux, uy, uz)
      lx, ly, lz = rot(px, py, pz, pw, lx, ly, lz)
      local gx, gy, gz, jx, jy, jz = limb(a, i, rx, rz, fx, fz, x, y, z, first, second, ax, ay, az, aw)
      if not gx then
        gx, gy, gz, jx, jy, jz = ux, uy, uz, lx, ly, lz
      end
      if b then
        local ex, ey, ez, vx, vy, vz = limb(b, i, rx, rz, fx, fz, x, y, z, first, second, bx, by, bz, bw)
        if not ex then
          ex, ey, ez, vx, vy, vz = ux, uy, uz, lx, ly, lz
        end
        gx, gy, gz = between(ex, ey, ez, gx, gy, gz, k)
        jx, jy, jz = between(vx, vy, vz, jx, jy, jz, k)
      end
      local much = if names[4] then weight * (arms or 1) else weight
      gx, gy, gz = between(ux, uy, uz, gx, gy, gz, much)
      jx, jy, jz = between(lx, ly, lz, jx, jy, jz, much)
      local qx, qy, qz, qw = arc(ux, uy, uz, gx, gy, gz)
      qx, qy, qz, qw = mul(qx, qy, qz, qw, px, py, pz, pw)
      lay(out, one, px, py, pz, pw, qx, qy, qz, qw)
      -- The lower half, turned with the upper first.
      if tip then
        lx, ly, lz = unit(rot(qx, qy, qz, qw, tip.x - two.x, tip.y - two.y, tip.z - two.z))
      else
        lx, ly, lz = gx, gy, gz
      end
      local tx, ty, tz, tw = arc(lx, ly, lz, jx, jy, jz)
      tx, ty, tz, tw = mul(tx, ty, tz, tw, qx, qy, qz, qw)
      lay(out, two, qx, qy, qz, qw, tx, ty, tz, tw)
      ends[i] = {
        x + gx * first + jx * second, y + gy * first + jy * second, z + gz * first + jz * second, x, y, z,
      }
      if tip and not names[4] then
        local toes = if b then b.toes + (a.toes - b.toes) * k else a.toes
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
