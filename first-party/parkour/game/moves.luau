-- How a character moves by parkour: it slides, vaults, runs along and up
-- walls, rides ziplines, pulls or swings on a rope, grinds rails, rolls
-- out of a fall and dashes, and keeps its speed from one into the next.
--
-- Nothing here touches a game. It takes plain tables and numbers (where
-- the body is, how fast it goes, what is asked of it) and asks about the
-- world only through the few functions it is handed, so a game in any
-- engine can run it: docs/other-engines.md says how.
--
-- Lengths are metres, speeds metres a second, times seconds and y is up.
-- A body's place is the middle of its soles.
--
--   body   x y z vx vy vz grounded tall wide low step climbs, spare (how
--          many jumps it may still make in the air) and falls (how many
--          times harder it is pulled as it falls, 1 as it rose)
--   want   x z (the way it pushes, up to one long), jump slide
--          slide_held grapple grapple_held dash, face_x face_z; early (how
--          long ago it last asked to jump); alone, for one that nobody
--          plays, which climbs over what has stopped it without being asked
--          and lands on its feet; and looks, false on a step it should start
--          nothing new
--   world  a table whose methods answer for the world round it:
--          ray(x,y,z, dx,dy,dz, reach, use) -> hit, x,y,z, nx,ny,nz, far
--          sweep(x,y,z, dx,dz, reach, tall, wide, use) -> hit, x,y,z, nx,ny,nz, far
--          line(kind, x,y,z, reach, skip) -> id, ax,ay,az, bx,by,bz, speed, one_way
--          hook(reach) -> id, x,y,z     place(id) -> x,y,z
--          slip(hit) -> how much a slide is slowed on it, 1 as on any ground
--          waits(hit) -> whether a player only goes over it by jumping at it;
--          a world where nothing waits can leave this out
--          rides(hit) -> whether it's a rail; leave this out where rails
--          aren't solid
--          spare() -> whether this step has room for one more look ahead, for
--          a game that shares them out among many; true for one that doesn't
--
-- `ray` and `sweep` answer with the first solid thing they meet, or nil. One
-- that starts inside something meets it at once: `far` is 0.
--
-- `use` names the move that asks ("vault", "wall_run", "wall_climb"), so a
-- game can keep a surface out of it by answering that nothing is there.
--
-- `Moves.step` answers with the velocity to move the body at this step, or
-- nil when no move has it and it walks as it always does.

local Moves = {}

local sqrt, sin, cos, abs = math.sqrt, math.sin, math.cos, math.abs
local min, max, floor, ceil = math.min, math.max, math.floor, math.ceil
local PI = math.pi
local RADIAN = PI / 180

-- Every move by name, as a character's state and a game's events call it.
-- `carry` is the speed a move won, held through the air and along the
-- ground until the character is back at its own run.
Moves.names = {
  "none", "carry", "slide", "vault", "wall_run", "wall_climb", "zipline",
  "grapple", "rail", "roll", "dash",
}

-- What a setting is measured in: `length` in metres for a person 1.8 m
-- tall, so a mouse and a giant both move as their size should; `speed` in
-- shares of the character's own running speed; `rise` in shares of its own
-- jump height; `turn` in degrees a second. The rest are as they stand.
Moves.units = {
  slide_from = "speed", slide_top = "speed", slide_grip = "speed",
  slide_steer = "turn", slide_jump = "rise",
  vault_least = "length", vault_height = "length", vault_depth = "length",
  vault_drop = "length",
  wall_speed = "speed", wall_fall = "length", wall_least = "length",
  wall_climb = "length",
  wall_jump = "rise", wall_push = "speed",
  zipline_speed = "speed", zipline_reach = "length", zipline_jump = "rise",
  grapple_reach = "length", grapple_speed = "speed", grapple_reel = "speed",
  rail_least = "speed", rail_top = "speed", rail_reach = "length",
  rail_jump = "rise",
  roll_drop = "length", roll_speed = "speed",
  dash_speed = "speed",
  carry_loss = "speed",
}

-- The settings every style starts from: quick and generous, as an arcade
-- game's are.
Moves.settings = {
  fit_to_size = true,
  slide = true, slide_from = 0.7, slide_boost = 1.3, slide_top = 2.2,
  slide_grip = 0.45, slide_slope = 1, slide_steer = 90, slide_jump = 1,
  slide_rest = 0.9, slide_holds = true,
  vault = true, vault_when = "running", vault_least = 0.35,
  vault_height = 1.35, vault_depth = 1.6, vault_drop = 4, vault_keep = 1,
  vault_perfect = 1.2,
  wall_run = true, wall_time = 1.5, wall_speed = 1.15, wall_fall = 0.6,
  wall_least = 0.5, wall_jump = 1.1, wall_push = 0.8, wall_climb = 1.4,
  zipline = true, zipline_speed = 2, zipline_reach = 1.6,
  zipline_grab = "touch", zipline_jump = 1,
  grapple = true, grapple_way = "pull", grapple_reach = 28,
  grapple_speed = 2.8, grapple_reel = 0.12, grapple_rest = 0.6,
  grapple_holds = true,
  rail = true, rail_least = 1.2, rail_top = 3.2, rail_reach = 0.9,
  rail_slope = 1, rail_jump = 1.1,
  roll = true, roll_when = "always", roll_drop = 3, roll_speed = 1,
  dash = false, dash_speed = 2.6, dash_time = 0.16, dash_rest = 1,
  carry = true, carry_loss = 0.5,
  flow = true, flow_speed = 1.25, flow_time = 4,
}

-- The settings to put in front of a maker, each a control of its own. The
-- rest are fine tuning, for those who go looking.
Moves.shown = {}
for _, key in {
  "style", "slide", "vault", "wall_run", "zipline", "grapple", "rail", "roll", "dash",
  "slide_boost", "slide_grip", "slide_steer", "vault_when", "vault_height", "vault_depth",
  "wall_time", "wall_speed", "wall_jump", "wall_climb", "zipline_speed", "zipline_grab",
  "grapple_way", "grapple_to", "grapple_reach", "grapple_speed", "rail_top", "roll_drop",
  "dash_speed", "dash_rest", "carry_loss", "flow_speed",
} do
  Moves.shown[key] = true
end

-- The three styles a maker starts from. Each says only what it changes.
Moves.styles = {
  arcade = {},
  realistic = {
    slide_boost = 1.08, slide_top = 1.6, slide_grip = 0.8, slide_steer = 45,
    slide_jump = 0.8, slide_rest = 1.6,
    vault_height = 1.2, vault_keep = 0.85, vault_perfect = 1.05,
    vault_drop = 2.5,
    wall_time = 0.7, wall_speed = 0.95, wall_fall = 0.9, wall_jump = 0.85,
    wall_push = 0.6, wall_climb = 0.8,
    zipline_speed = 1.5, zipline_jump = 0.6, zipline_grab = "jump",
    grapple = false, grapple_speed = 1.6, grapple_reach = 15,
    rail = false, rail_least = 0.9, rail_top = 1.8, rail_jump = 0.9,
    roll_drop = 2.5, roll_speed = 0.8,
    carry_loss = 1.4, flow = false, flow_speed = 1.05,
  },
  cartoon = {
    slide_boost = 1.5, slide_top = 3, slide_grip = 0.25, slide_steer = 140,
    slide_jump = 1.3, slide_rest = 0.4,
    vault_height = 1.7, vault_depth = 2.4, vault_drop = 12,
    vault_perfect = 1.4,
    wall_time = 2.6, wall_speed = 1.4, wall_fall = 0.3, wall_jump = 1.5,
    wall_push = 1.1, wall_climb = 2.6,
    zipline_speed = 2.8, zipline_reach = 2.2, zipline_jump = 1.5,
    grapple_speed = 3.8, grapple_reach = 40, grapple_rest = 0.2,
    rail_least = 1.6, rail_top = 4.5, rail_reach = 1.4, rail_jump = 1.5,
    roll_drop = 5, roll_speed = 1.3,
    dash = true, dash_speed = 3.2, dash_rest = 0.6,
    carry_loss = 0.25, flow_speed = 1.45, flow_time = 6,
  },
}

local function clamp(v, low, high)
  return max(low, min(high, v))
end

-- `x, z` made one long, and how long it was.
local function flat(x, z)
  local d = sqrt(x * x + z * z)
  if d < 1e-6 then
    return 0, 0, 0
  end
  return x / d, z / d, d
end

local function unit(x, y, z)
  local d = sqrt(x * x + y * y + z * z)
  if d < 1e-6 then
    return 0, 0, 0, 0
  end
  return x / d, y / d, z / d, d
end

local function toward(v, to, by)
  if v < to then
    return min(to, v + by)
  end
  return max(to, v - by)
end

-- The way `x, z` turned towards `tx, tz` by no more than `most` radians.
local function steered(x, z, tx, tz, most)
  local cross = x * tz - z * tx
  local dot = x * tx + z * tz
  local by = clamp(math.atan2(cross, dot), -most, most)
  local s, c = sin(by), cos(by)
  return x * c - z * s, x * s + z * c
end

Moves.flat, Moves.unit, Moves.clamp = flat, unit, clamp

-- Whether `value`, as somebody wrote it, is one that setting could have: the
-- same kind of thing as it is, and no number that nothing could be.
function Moves.takes(key, value)
  local usual = Moves.settings[key]
  if type(value) == "number" and not (abs(value) <= 1000) then
    return false
  end
  return usual == nil or type(usual) == type(value)
end

-- One character's settings in metres and seconds. `read(key)` gives a
-- setting as its maker wrote it, and `me` says how `tall` the character
-- is, how fast it `run`s, how high it `jump`s and the `gravity` it feels.
-- Each is worked out the first time it is asked for, so a step reads only
-- the settings of the moves it does.
function Moves.tuned(read, me)
  local size = if read("fit_to_size") == false then 1 else max(0.05, me.tall / 1.8)
  local t = {
    size = size,
    run = max(0.1, me.run),
    jump = max(0, me.jump),
    gravity = max(0.1, me.gravity),
  }
  return setmetatable(t, {
    __index = function(_, key)
      local v = read(key)
      if v == nil then
        v = Moves.settings[key]
      end
      local unit_of = Moves.units[key]
      if unit_of == "length" then
        v *= size
      elseif unit_of == "speed" then
        v *= t.run
      elseif unit_of == "rise" then
        v = sqrt(2 * t.gravity * max(0, v) * t.jump)
      elseif unit_of == "turn" then
        v *= RADIAN
      end
      t[key] = v
      return v
    end,
  })
end

-- A character that has done nothing yet. While it does no move, and up a
-- wall, `a` and `b` hold what is ahead of it, as `look` and `measure` below
-- leave it: a near face at `ax, az` that looks towards `bx, bz`, its top at
-- `ay` and `by` metres of it to clear.
function Moves.fresh()
  return {
    doing = "none", was = "none", since = 0,
    speed = 0, side = 1, style = 0, line = 0, ran = false, left_at = -10,
    wx = 0, wy = 0, wz = 0, ax = 0, ay = 0, az = 0, bx = 0, by = 0, bz = 0,
    air = 0, fall = 0, rest = -10, rope_rest = -10, dashed_at = -10,
    chain = 0, flow = 0, last = "none",
    flowed_at = -10, seen = 0, seen_at = -10, sheer = false,
  }
end

-- How far from where its move has it a body may be and still be in that
-- move. Further off, something else has put it there: a door, a lift, a
-- trap or a new life. It lets go then, rather than fly back.
local function slack(b, t, dt)
  return t.size + 2 * dt * sqrt(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz)
end

-- Says what just happened, for the game to hear.
local function tell(s, name, value)
  local told = s.told
  if not told then
    told = {}
    s.told = told
  end
  told[#told + 1] = { name = name, value = value }
end

-- Moves the body at this velocity this step, turned to `face`.
local function go(s, x, y, z, face_x, face_z, low)
  s.go = {
    x = x, y = y, z = z,
    face_x = face_x or 0, face_z = face_z or 0, low = low == true,
  }
  return true
end

-- Moves on to `name`. A move that differs from the last builds the chain
-- and, with it, the flow.
local function begin(s, t, now, name)
  s.was, s.doing, s.since, s.seen = s.doing, name, now, 0
  if name == "none" or name == "carry" then
    return
  end
  if s.last ~= name or now - s.flowed_at > 1.2 then
    s.chain += 1
    if t.flow then
      s.flow = min(1, s.flow + (if s.last ~= name then 0.2 else 0.08))
    end
  end
  s.last, s.flowed_at = name, now
end

-- Ends the move, sent off at this velocity, which the character keeps.
local function leave(s, t, now, x, y, z, face_x, face_z)
  begin(s, t, now, if t.carry then "carry" else "none")
  s.left_at = now
  return go(s, x, y, z, face_x or x, face_z or z, false)
end

-- How much quicker its moves are for the flow it has built.
local function quicker(s, t)
  if s.flow > 0 then
    return 1 + s.flow * (t.flow_speed - 1)
  end
  return 1
end

local MOVES, STARTS = {}, {}

-- ---------------------------------------------------------------- slide

function STARTS.slide(s, b, w, world, t, now, dt)
  if not b.grounded or not (w.slide or (w.slide_held and s.landed and not w.alone)) or not t.slide then
    return false
  end
  local dx, dz, v = flat(b.vx, b.vz)
  if s.landed and s.doing == "none" and v > 0.3 * t.slide_from then
    v = max(v, s.speed)
  end
  if v < t.slide_from then
    return false
  end
  if w.x * dx + w.z * dz < -0.3 then
    return false
  end
  begin(s, t, now, "slide")
  if now >= s.rest then
    s.rest = now + t.slide_rest
    v = max(v, min(max(v, t.run) * t.slide_boost * quicker(s, t), t.slide_top))
  end
  s.speed, s.wx, s.wz = v, dx, dz
  tell(s, "slide", v)
  return MOVES.slide(s, b, w, world, t, now, dt)
end

function MOVES.slide(s, b, w, world, t, now, dt)
  local age = now - s.since
  local dx, dz, v = s.wx, s.wz, s.speed
  if not b.grounded and s.air > 0.12 then
    -- Off an edge: its speed goes with it.
    return leave(s, t, now, dx * v, b.vy - t.gravity * dt, dz * v)
  end
  -- The ground under it: down a slope it gains, up one it loses.
  local hit, _, _, _, nx, ny, nz = world:ray(b.x, b.y + 0.4 * t.size, b.z, 0, -1, 0, 1.1 * t.size)
  local down, slip = 0, if hit then world:slip(hit) else 1
  if hit and ny > 0.2 then
    down = nx * dx + nz * dz
  else
    nx, ny, nz = 0, 1, 0
  end
  v += (t.gravity * t.slide_slope * down - t.slide_grip * slip) * dt
  v = min(v, t.slide_top)
  if w.x ~= 0 or w.z ~= 0 then
    dx, dz = steered(dx, dz, w.x, w.z, t.slide_steer * dt)
  end
  local real = b.vx * dx + b.vz * dz
  if age > 0.1 and real < v * 0.35 then
    -- Run into something: it slides no faster than it is let.
    v = max(0, real)
  end
  s.speed, s.wx, s.wz = v, dx, dz
  if w.jump then
    tell(s, "slide_jump", v)
    return leave(s, t, now, dx * v, t.slide_jump, dz * v)
  end
  local wants = w.slide_held or age < 0.25 or not t.slide_holds
  if v < t.run * 0.42 or not wants then
    begin(s, t, now, "none")
    s.left_at = now
    return false
  end
  local along = -(nx * dx + nz * dz) / ny * v
  local fall = if b.grounded then min(0, along) else b.vy - t.gravity * dt
  return go(s, dx * v, fall, dz * v, dx, dz, true)
end

-- ---------------------------------------------------------------- vault

-- Asking what stands round it is the dearest thing a character does, so it
-- takes turns: in one it looks for a ledge ahead, measures the one it saw,
-- makes sure there is room on it, or feels for walls. A step takes one turn
-- for each 60th of a second it lasts, so a game asks as much of its world
-- in a second at any step.
local TURNS = 60

-- How long what it saw holds before it looks again: a ledge it measured,
-- and nothing to go over.
local HOLDS, GLANCE = 0.12, 0.06

-- What it saw ahead, in `seen`.
local NOTHING, FACE, LEDGE, NO_WAY = 0, 1, 2, 3

-- Whether a character on its feet, doing nothing and asked for nothing, may
-- leave this step out: it has looked too short a while ago to look again,
-- and saw nothing it might go over.
function Moves.rests(seen, seen_at, now)
  return (seen == NOTHING and now - seen_at < GLANCE) or (seen == NO_WAY and now - seen_at < HOLDS)
end

-- Whether what it saw is something it may go over, which it is close to.
function Moves.sees(seen)
  return seen == FACE or seen == LEDGE
end

-- Looks for something ahead a body could go over: a flat box as wide as its
-- shoulders, from the lowest edge worth a vault to the highest, so it meets
-- a rail or a thin floor as well as a wall. What its world says waits for a
-- jump, such as a car its player may be about to get into, it only sees then.
local function look(s, b, w, world, now, dx, dz, reach, least, most, asked)
  s.seen, s.seen_at = NOTHING, now
  local hit, _, _, _, nx, ny, nz, far =
    world:sweep(b.x, b.y + least, b.z, dx, dz, reach, most - least, b.wide * 0.7, "vault")
  if hit and ny <= 0.65 and -(nx * dx + nz * dz) >= 0.45
    and (asked or w.alone or not b.grounded or not world.waits or not world:waits(hit)) then
    s.seen = FACE
    s.ax, s.az = b.x + dx * far, b.z + dz * far
    s.bx, s.bz = flat(nx, nz)
  end
end

-- How far ahead the face it saw is, or nil when it is off to one side of
-- the way it goes now.
local function ahead(s, b, dx, dz)
  local x, z = s.ax - b.x, s.az - b.z
  local square = s.bx * dx + s.bz * dz
  if square > -0.4 or x * dx + z * dz < -b.wide or abs(x * dz - z * dx) > 0.6 * b.wide + 0.1 then
    return nil
  end
  return (x * s.bx + z * s.bz) / square
end

-- Measures what it saw: its top, how deep it is (-1 when it is too deep to
-- clear) and whether it is `sheer`, the ground past it too far down.
local function measure(s, b, world, t, dx, dz, least, most)
  s.seen = NO_WAY
  local size = t.size
  local x, z = s.ax, s.az
  local over = b.y + most + 0.1 * size
  -- Down through it a hand past its face. One that starts inside it is
  -- under a top too high to reach.
  local hand = 0.12 * size
  local found, _, top, _, _, _, _, far =
    world:ray(x + dx * hand, over, z + dz * hand, 0, -1, 0, most + 0.1 * size + t.vault_drop)
  if found and far < 0.001 then
    return
  end
  if found and top - b.y >= least then
    -- Back at it from as far as it could clear, then down past its far side.
    s.by, s.sheer = -1, false
    local back, _, _, _, _, _, _, at = world:ray(
      x + dx * t.vault_depth, top - 0.06 * size, z + dz * t.vault_depth, -dx, 0, -dz, t.vault_depth - hand)
    if back and at > 0.001 then
      local deep = t.vault_depth - at
      local under, _, low = world:ray(
        x + dx * (deep + hand), top + 0.1 * size, z + dz * (deep + hand), 0, -1, 0,
        0.1 * size + t.vault_drop + top - b.y)
      s.by, s.sheer = deep, not under or top - low > t.vault_drop
    end
    -- A rail it meets at one end is for riding, not for getting up onto.
    if s.by < 0 and t.rail and world.rides and world:rides(found) then
      return
    end
  else
    -- Thinner than a hand, a fence or a rail: a finger past its face.
    local low = if found then top else nil
    found, _, top, _, _, _, _, far =
      world:ray(x + dx * 0.03 * size, over, z + dz * 0.03 * size, 0, -1, 0, most + 0.1 * size)
    if not found or far < 0.001 or top - b.y < least then
      return
    end
    s.by, s.sheer = hand, not low or top - low > t.vault_drop
  end
  s.seen, s.ay = LEDGE, top
end

-- Whether a body as low as it goes has room to go over the ledge `far`
-- ahead, and to come down past it: nothing across its way, and nothing
-- hanging over its edge. One it can't get past may still be stood on.
local function room(s, b, world, t, dx, dz, far)
  local deep = s.by
  local past = far + (if deep >= 0 then deep + 2 * b.wide else 0.05 * t.size + b.wide)
  local across, _, _, _, _, _, _, at = world:ray(b.x, s.ay + 0.5 * b.low, b.z, dx, 0, dz, past)
  if across then
    if deep < 1.6 * b.wide or at < far + 0.05 * t.size + b.wide then
      return false
    end
    s.by, s.sheer = -1, false
  end
  local edge = far + 0.05 * t.size
  return world:ray(b.x + dx * edge, s.ay + 0.05 * t.size, b.z + dz * edge, 0, 1, 0, b.low) == nil
end

-- Takes one of this step's turns, when it has one left and its game does.
local function turn(s, world)
  if s.turns < 1 or not world:spare() then
    return false
  end
  s.turns -= 1
  return true
end

-- A body in the air feels for a wall three ways between one look ahead and
-- the next: on the side it last ran along, on the other, and ahead of it, to
-- climb. The steps between two looks share the three out, so a game of short
-- steps feels each way once, and one of long steps two or three in a step.
local NEAR_SIDE, FAR_SIDE, AHEAD = 1, 2, 3
local function feels(s, now, dt, way)
  if s.turns < 1 then
    return false
  end
  local steps = max(1, ceil(GLANCE / dt - 0.01))
  local at = floor((now - s.seen_at) / dt + 0.5) % steps
  if steps == 1 then
    return true
  end
  return 3 * (at - 1) < way * (steps - 1) and way * (steps - 1) <= 3 * at
end

-- Begins a vault over, or up onto, the ledge it measured.
local function over_it(s, b, w, world, t, now, dt, dx, dz, v, far, rise, wait, need, asked)
  local top, deep = s.ay, s.by
  begin(s, t, now, "vault")
  -- Turned a little square on to what it vaults.
  local ix, iz = flat(dx * 0.7 - s.bx * 0.3, dz * 0.7 - s.bz * 0.3)
  s.wx, s.wy, s.wz = ix, 0, iz
  s.ax, s.ay, s.az = b.x + dx * far, top, b.z + dz * far
  s.bx, s.by, s.bz = deep, b.y, clamp(max(wait, need), 0.1, 0.45)
  -- Asked for at just the right moment, it comes off quicker.
  local perfect = asked and abs(wait - need) < 0.1 and t.vault_perfect > 1
  s.speed = max(v * t.vault_keep, 0.55 * t.run) * (if perfect then t.vault_perfect else 1)
  s.side = -s.side
  if deep < 0 then
    s.style = if rise < 0.6 * t.size then 1 else 5
  elseif rise < 0.55 * t.size then
    s.style = 1
  elseif v < 0.5 * t.run then
    s.style = 4
  elseif deep > 0.75 * t.size or rise > 1.15 * t.size then
    s.style = 3
  else
    s.style = 2
  end
  tell(s, "vault", rise)
  if perfect then
    tell(s, "perfect_vault", s.speed)
  end
  return MOVES.vault(s, b, w, world, t, now, dt)
end

function STARTS.vault(s, b, w, world, t, now, dt)
  if not t.vault then
    s.seen, s.seen_at = NOTHING, if b.grounded then now else s.seen_at
    return false
  elseif w.x * w.x + w.z * w.z <= 0.09 then
    return false
  end
  local dx, dz, v = flat(b.vx, b.vz)
  local wx, wz = flat(w.x, w.z)
  if v < 0.25 * t.run then
    dx, dz = wx, wz
  elseif wx * dx + wz * dz < 0.5 then
    return false
  end
  -- Its own walking has taken off already on the step that asked for a jump.
  local asked = (w.jump or (w.early or 1) < 0.06) and (b.grounded or s.air < 0.07)
  local pace = max(v, 0.5 * t.run)
  local least = if b.grounded or asked then max(t.vault_least, b.step + 0.02) else 0.06 * t.size
  local far = if s.seen ~= NOTHING then ahead(s, b, dx, dz) else nil
  if s.seen ~= NOTHING and not far then
    s.seen, s.seen_at = NOTHING, -10
  end
  if s.seen == FACE and turn(s, world) then
    measure(s, b, world, t, dx, dz, least, t.vault_height)
  end
  local gap = if far then max(0, far - b.wide) else 0
  if w.alone and b.grounded and far and gap < 0.2 * t.size and v < 0.25 * t.run then
    asked = true
  end
  if s.seen == LEDGE then
    local rise = s.ay - b.y
    local wait = gap / pace
    local need = 0.09 + 0.12 * rise / t.size
    local waits = false
    if b.grounded and not asked then
      -- On its feet, over the edge of a roof only when its player asks for it.
      waits = t.vault_when == "jump" or v < 0.55 * t.run or (s.by >= 0 and s.sheer)
    elseif not asked and b.vy > 0 then
      -- Its jump clears it as it is.
      waits = b.vy * wait - 0.5 * t.gravity * wait * wait > rise
    end
    if rise < least or rise > t.vault_height then
      s.seen = NO_WAY
    elseif not waits and wait <= (if asked then 0.42 else need) and turn(s, world) then
      if not (b.grounded or asked) and t.rail
        and world:line("rail", b.x + dx * far, s.ay, b.z + dz * far, 0.4 * t.size) then
        -- A rail it is about to land on.
        s.seen = NO_WAY
      elseif room(s, b, world, t, dx, dz, far) then
        return over_it(s, b, w, world, t, now, dt, dx, dz, v, far, rise, wait, need, asked)
      else
        s.seen = NO_WAY
      end
    end
  end
  if s.doing ~= "wall_climb" and now - s.seen_at >= (if s.seen == LEDGE or (s.seen == NO_WAY and b.grounded) then HOLDS else GLANCE)
    and turn(s, world) then
    look(s, b, w, world, now, dx, dz, b.wide + pace * 0.42 + 0.05, least, t.vault_height, asked)
  end
  return false
end

function MOVES.vault(s, b, w, world, t, now, dt)
  local age = now - s.since
  local dx, dz = s.wx, s.wz
  local off_x, off_z, off = s.ax - b.x, s.az - b.z, slack(b, t, dt)
  if sqrt(off_x * off_x + off_z * off_z) > off + t.vault_depth + 0.5 * s.speed + 2 * b.wide
    or abs(b.y - s.ay) > off + t.vault_height then
    Moves.stop(s, now)
    return false
  end
  local face = off_x * dx + off_z * dz
  local goal = s.ay + 0.05 * t.size
  local up, v
  if b.y < goal - 0.02 and face > -0.1 * t.size then
    -- Up to its top, quickest first, as a jump rises. Held back on the way
    -- it catches up at half as fast again, never in one leap.
    local whole = goal - s.by
    local function rises(after)
      return s.by + whole * sin(min(1, after / s.bz) * PI / 2)
    end
    up = clamp((rises(age + dt) - b.y) / dt, 0, 1.5 * max(whole, 0) * PI / 2 / s.bz)
    if rises(age) - b.y > 0.3 * t.size or age > s.bz + 0.4 then
      -- Something holds it down: whoever is on top, or a roof that came by.
      begin(s, t, now, "none")
      s.seen, s.seen_at, s.left_at = NO_WAY, now, now
      return go(s, 0, 0, 0, dx, dz)
    end
    local gap = face - b.wide
    v = if gap > 0 then min(max(s.speed, 1), gap / max(s.bz - age, dt)) else 0
  else
    up = clamp((goal - b.y) / dt, -4, 4)
    v = s.speed
    local past = -face
    local clear = if s.bx >= 0 then s.bx + b.wide * 0.7 else b.wide + 0.2 * t.size
    if past >= clear then
      s.left_at = now
      return leave(s, t, now, dx * v, if s.bx >= 0 then min(0.5, up) else 0, dz * v)
    end
  end
  if age > s.bz + 0.12 and up < 0.5 and b.vx * dx + b.vz * dz < 0.15 * v then
    -- A higher step stands behind its top: it goes up that next.
    begin(s, t, now, "none")
    s.seen, s.seen_at, s.left_at = NOTHING, -10, now
    return go(s, 0, 0, 0, dx, dz)
  elseif age > s.bz + 1.1 then
    return leave(s, t, now, dx * v * 0.5, min(0.5, up), dz * v * 0.5)
  end
  return go(s, dx * v, up, dz * v, dx, dz, true)
end

-- ----------------------------------------------------------- wall run

-- The way the wall it last ran along looks: square to its way, on the side
-- it did not have the wall.
local function wall_looks(s)
  return s.side * s.wz, -s.side * s.wx
end

function STARTS.wall_run(s, b, w, world, t, now, dt)
  if b.grounded or s.air < 0.05 or s.turns < 1 or not t.wall_run then
    return false
  end
  local dx, dz, v = flat(b.vx, b.vz)
  if v < 0.5 * t.run or w.x * dx + w.z * dz < 0.25 or b.vy < -11 * t.size then
    return false
  end
  -- A little ahead of it on each side.
  local y = b.y + b.tall * 0.55
  local reach = b.wide + 0.55 * t.size
  for way = NEAR_SIDE, FAR_SIDE do
    local side = if way == NEAR_SIDE then s.side else -s.side
    local px, pz = flat(-dz * side + dx * 0.25, dx * side + dz * 0.25)
    local hit, nx, ny, nz
    if feels(s, now, dt, way) then
      local _
      hit, _, _, _, nx, ny, nz = world:ray(b.x, y, b.z, px, 0, pz, reach, "wall_run")
    end
    if hit and abs(ny) < 0.3 then
      nx, nz = flat(nx, nz)
      local into = -(nx * dx + nz * dz)
      -- Never twice along one wall before it lands.
      local was_x, was_z = wall_looks(s)
      local same = s.ran and hit == s.line and nx * was_x + nz * was_z > 0.9
      if into > -0.35 and into < 0.82 and not same
        and not world:ray(b.x, b.y + 0.05, b.z, 0, -1, 0, t.wall_least)
        -- It goes on for a stride at least: a post is no wall.
        and world:ray(b.x + (dx + nx * into) * 0.9 * t.size, y, b.z + (dz + nz * into) * 0.9 * t.size,
          -nx, 0, -nz, reach + 0.35 * t.size, "wall_run") then
        local tx, tz = flat(dx + nx * into, dz + nz * into)
        begin(s, t, now, "wall_run")
        s.wx, s.wy, s.wz = tx, 0, tz
        s.ax, s.ay, s.az = nx, 0, nz
        s.line, s.ran = hit, true
        -- 1 with the wall on its right, -1 on its left.
        s.side = if nx * -tz + nz * tx < 0 then 1 else -1
        s.speed = max(v, t.run * 0.9)
        s.by = clamp(b.vy, -1.5 * t.size, 3 * t.size)
        tell(s, "wall_run", s.side)
        return go(s, tx * s.speed, s.by, tz * s.speed, tx, tz, false)
      end
    end
  end
  return false
end

function MOVES.wall_run(s, b, w, world, t, now, dt)
  local dx, dz, nx, nz, v = s.wx, s.wz, s.ax, s.az, s.speed
  if w.jump then
    -- Off it, more the way its player pushes.
    local push = t.wall_push * (1 + 0.35 * max(0, w.x * nx + w.z * nz))
    tell(s, "wall_jump", push)
    return leave(s, t, now, dx * v * 0.92 + nx * push, t.wall_jump, dz * v * 0.92 + nz * push)
  end
  local age = now - s.since
  local hit, _, _, _, mx, my, mz, far =
    world:ray(b.x, b.y + b.tall * 0.55, b.z, -nx, 0, -nz, b.wide + 0.75 * t.size, "wall_run")
  if not hit or abs(my) > 0.4 then
    local real = b.vx * dx + b.vz * dz
    if age > 0.12 and real < v * 0.3 then
      -- Stopped, or put down somewhere else, just as its wall went.
      v = max(0, real)
    end
    -- Past its end: on through the air.
    return leave(s, t, now, dx * v, max(s.by, 1.2 * t.size), dz * v)
  end
  mx, mz = flat(mx, mz)
  local turn = mx * dx + mz * dz
  dx, dz = flat(dx - mx * turn, dz - mz * turn)
  v = toward(v, t.wall_speed * quicker(s, t), t.run * (if v > t.wall_speed then 0.4 else 2) * dt)
  local done = age > t.wall_time or w.slide or b.grounded
    or w.x * dx + w.z * dz < -0.2 or w.x * w.x + w.z * w.z < 0.04
    or (age > 0.12 and b.vx * dx + b.vz * dz < v * 0.3)
  -- Lighter at first, then its weight comes back: `wall_fall` metres down
  -- by the end of its longest run.
  local time = max(0.1, t.wall_time)
  s.by -= t.wall_fall / (0.392 * time * time) * (0.35 + 1.3 * clamp(age / time, 0, 1)) * dt
  if s.by > 0 then
    s.by = max(0, s.by - 6 * t.size * dt)
  end
  s.line, s.speed, s.wx, s.wz, s.ax, s.az = hit, v, dx, dz, mx, mz
  if done then
    return leave(s, t, now, dx * v + mx * 0.6, min(s.by, 0), dz * v + mz * 0.6)
  end
  -- Drawn in against it, or let out from it.
  local hold = clamp((far - b.wide - 0.03 * t.size) / dt, -2, 7) * 0.5
  return go(s, dx * v - mx * hold, s.by, dz * v - mz * hold, dx, dz, false)
end

-- --------------------------------------------------------- wall climb

function STARTS.wall_climb(s, b, w, world, t, now, dt)
  if b.grounded or s.air < 0.04 or s.climbed or not feels(s, now, dt, AHEAD) or not t.wall_run or t.wall_climb <= 0 then
    return false
  end
  local wx, wz, much = flat(w.x, w.z)
  if much < 0.4 or b.vy < -8 * t.size or b.vy > 6 * t.size then
    return false
  end
  local hit, _, _, _, nx, ny, nz, far =
    world:ray(b.x, b.y + b.tall * 0.6, b.z, wx, 0, wz, b.wide + 0.42 * t.size, "wall_climb")
  if not hit or abs(ny) > 0.3 then
    return false
  end
  nx, nz = flat(nx, nz)
  if -(nx * wx + nz * wz) < 0.8 then
    return false
  end
  begin(s, t, now, "wall_climb")
  s.climbed = true
  s.wx, s.wy, s.wz = -nx, 0, -nz
  -- What is left of its jump, and its steps up the wall after it.
  local rising = max(0, b.vy)
  s.speed = t.wall_climb + rising * rising / (2 * t.gravity)
  tell(s, "wall_climb", s.speed)
  return MOVES.wall_climb(s, b, w, world, t, now, dt)
end

function MOVES.wall_climb(s, b, w, world, t, now, dt)
  local age = now - s.since
  local nx, nz = -s.wx, -s.wz
  local pushed = -(w.x * nx + w.z * nz)
  local high = s.speed
  local time = 0.28 + 0.16 * high / t.size
  if w.jump and age > 0.08 then
    local left = high * max(0, 1 - age / time) ^ 2
    if pushed < 0.7 or world:ray(b.x, b.y + left + 0.9 * t.vault_height, b.z, -nx, 0, -nz, b.wide + 0.5 * t.size, "wall_climb") then
      -- A kick off it, back the way it came. One that pushes on up a wall
      -- whose top this climb reaches means to get up there, and does.
      s.ran = false
      tell(s, "wall_jump", t.wall_push)
      return leave(s, t, now, nx * t.wall_push, t.wall_jump, nz * t.wall_push)
    end
  end
  if STARTS.vault(s, b, w, world, t, now, dt) then
    -- Its hands are over the top.
    return true
  end
  local hit, _, _, _, _, _, _, far =
    world:ray(b.x, b.y + b.tall * 0.5, b.z, -nx, 0, -nz, b.wide + 0.5 * t.size, "wall_climb")
  if hit and s.seen ~= LEDGE and now - s.seen_at >= GLANCE then
    -- The wall itself is what it would go over: its top is measured next.
    s.seen, s.seen_at = FACE, now
    s.ax, s.az, s.bx, s.bz = b.x - nx * far, b.z - nz * far, nx, nz
  end
  if age >= time or not hit or pushed < 0.25 or w.slide then
    return leave(s, t, now, -nx * 0.4, 0, -nz * 0.4, -nx, -nz)
  end
  -- Quick up the first steps and slower to the last.
  local up = 2 * high / time * (1 - age / time)
  local hold = clamp((far - b.wide - 0.03 * t.size) / dt, -1.5, 2.5) * 0.5
  return go(s, -nx * hold, up, -nz * hold, -nx, -nz, false)
end

-- ----------------------------------------------------------- zipline

-- Takes hold of the line from A to B at `along` metres from A, going the
-- way its player pushes, or down it.
local function hold_line(s, name, t, now, id, ax, ay, az, bx, by, bz, b, w, one_way)
  local ux, uy, uz, long = unit(bx - ax, by - ay, bz - az)
  if long < 0.3 then
    return false
  end
  local ways = (w.x * ux + w.z * uz) * 2 + (b.vx * ux + b.vz * uz) / t.run - uy * 1.2
  if ways < 0 and not one_way then
    ax, ay, az, bx, by, bz = bx, by, bz, ax, ay, az
    ux, uy, uz = -ux, -uy, -uz
  end
  begin(s, t, now, name)
  s.line, s.ran = id, false
  s.wx, s.wy, s.wz = ux, uy, uz
  s.ax, s.ay, s.az = ax, ay, az
  s.bx, s.by, s.bz = bx, by, bz
  return true
end

-- Where a place is from the start of the piece of line it holds, how far
-- along that is, how long the piece is, and whether it is too far off to
-- be holding it still.
local function on_line(s, b, t, dt, y, reach)
  local dx, dy, dz = b.x - s.ax, y - s.ay, b.z - s.az
  local along = dx * s.wx + dy * s.wy + dz * s.wz
  local _, _, _, long = unit(s.bx - s.ax, s.by - s.ay, s.bz - s.az)
  local most = slack(b, t, dt)
  local off = sqrt(max(0, dx * dx + dy * dy + dz * dz - along * along))
  return dx, dy, dz, along, long, off > reach + most or along < -most or along > long + most
end

-- Whether another piece goes on from the end of the one it holds, much the
-- same way, and with `take` moves on to that.
local function goes_on(s, t, world, name, take)
  local id, ax, ay, az, bx, by, bz, _, one_way =
    world:line(name, s.bx, s.by, s.bz, 0.9 * t.size, s.line)
  if not id then
    return false
  end
  local near = (ax - s.bx) ^ 2 + (ay - s.by) ^ 2 + (az - s.bz) ^ 2
  local far = (bx - s.bx) ^ 2 + (by - s.by) ^ 2 + (bz - s.bz) ^ 2
  if far < near then
    if one_way then
      return false
    end
    ax, ay, az, bx, by, bz = bx, by, bz, ax, ay, az
  end
  local ux, uy, uz, long = unit(bx - ax, by - ay, bz - az)
  if long < 0.3 or ux * s.wx + uy * s.wy + uz * s.wz < 0.35 then
    return false
  end
  if take then
    s.line = id
    s.wx, s.wy, s.wz = ux, uy, uz
    s.ax, s.ay, s.az, s.bx, s.by, s.bz = ax, ay, az, bx, by, bz
  end
  return true
end

-- The most pieces of a line it goes on over in one step.
local PIECES = 4

function STARTS.zipline(s, b, w, world, t, now, dt)
  if not w.jump and (b.grounded or (s.turns < 2 and floor(s.air * TURNS + 0.5) % 2 == 1)) then
    -- In the air, lines and rails are looked for in turn.
    return false
  elseif not t.zipline or not (w.jump or t.zipline_grab == "touch") then
    return false
  end
  local skip = if now - s.left_at < 0.45 then s.line else nil
  local id, ax, ay, az, bx, by, bz, speed, one_way =
    world:line("zipline", b.x, b.y + b.tall * 1.05, b.z, t.zipline_reach, skip)
  if not id or not hold_line(s, "zipline", t, now, id, ax, ay, az, bx, by, bz, b, w, one_way) then
    return false
  end
  s.style = if speed and speed > 0 then speed * 100 // 1 else 0
  s.speed = max(1.5 * t.size, b.vx * s.wx + b.vy * s.wy + b.vz * s.wz)
  tell(s, "zipline", id)
  return MOVES.zipline(s, b, w, world, t, now, dt)
end

function MOVES.zipline(s, b, w, world, t, now, dt)
  local age = now - s.since
  local hang = b.tall * 1.12
  local x, y, z, along, long, lost = on_line(s, b, t, dt, b.y + hang, t.zipline_reach)
  if lost then
    Moves.stop(s, now)
    return false
  end
  local top = (if s.style > 0 then s.style / 100 else t.zipline_speed) * quicker(s, t)
  local v = toward(s.speed, top, (t.run * 2.2 + t.gravity * max(0, -s.wy)) * dt)
  s.speed = v
  if w.jump and age > 0.1 then
    tell(s, "line_jump", v)
    return leave(s, t, now, s.wx * v + w.x * 0.3 * t.run, t.zipline_jump + max(0, s.wy * v * 0.5), s.wz * v + w.z * 0.3 * t.run)
  end
  local real = b.vx * s.wx + b.vy * s.wy + b.vz * s.wz
  for _ = 1, PIECES do
    -- It lets go a little before the end, but rides all of a piece that
    -- another goes on from.
    if along < long - max(0.5 * t.size, v * dt * 2) then
      break
    elseif not goes_on(s, t, world, "zipline", along >= long - v * dt) then
      return leave(s, t, now, s.wx * v, max(2 * t.size, s.wy * v * 0.6), s.wz * v)
    elseif along < long - v * dt then
      break
    end
    x, y, z, along, long = on_line(s, b, t, dt, b.y + hang, t.zipline_reach)
  end
  local ux, uy, uz = s.wx, s.wy, s.wz
  if (w.slide and age > 0.1) or (age > 0.35 and real < v * 0.2) then
    return leave(s, t, now, ux * v * 0.9, min(0, uy * v), uz * v * 0.9)
  end
  -- Along it, drawn in under it from where it took hold.
  local pull = min(1 / dt, 5 + 30 * age)
  local ox, oy, oz = ux * along - x, uy * along - y, uz * along - z
  local fx, fz = flat(ux, uz)
  return go(s, ux * v + ox * pull, uy * v + oy * pull, uz * v + oz * pull, fx, fz, false)
end

-- -------------------------------------------------------------- rail

function STARTS.rail(s, b, w, world, t, now, dt)
  if b.grounded or b.vy > 1.5 * t.size or (s.turns < 2 and floor(s.air * TURNS + 0.5) % 2 == 0) or not t.rail then
    return false
  end
  local skip = if now - s.left_at < 0.35 then s.line else nil
  local id, ax, ay, az, bx, by, bz, speed, one_way =
    world:line("rail", b.x, b.y, b.z, t.rail_reach, skip)
  if not id then
    return false
  end
  local ux, uy, uz, long = unit(bx - ax, by - ay, bz - az)
  local along = (b.x - ax) * ux + (b.y - ay) * uy + (b.z - az) * uz
  local _, _, v = flat(b.vx, b.vz)
  if along < 0 or along > long or b.y < ay + uy * along - 0.45 * t.size
    or v < 0.2 * t.run and w.x == 0 and w.z == 0 then
    return false
  end
  if not hold_line(s, "rail", t, now, id, ax, ay, az, bx, by, bz, b, w, one_way) then
    return false
  end
  s.speed = max(t.rail_least * quicker(s, t), b.vx * s.wx + b.vz * s.wz, speed or 0)
  tell(s, "rail", s.speed)
  return MOVES.rail(s, b, w, world, t, now, dt)
end

function MOVES.rail(s, b, w, world, t, now, dt)
  local age = now - s.since
  local x, y, z, along, long, lost = on_line(s, b, t, dt, b.y, t.rail_reach)
  if lost then
    Moves.stop(s, now)
    return false
  end
  local v = s.speed
    + (-s.wy * t.gravity * t.rail_slope + (w.x * s.wx + w.z * s.wz) * 0.25 * t.run - 0.1 * t.run) * dt
  v = clamp(v, t.rail_least * 0.8, t.rail_top)
  s.speed = v
  if w.jump then
    local side = 0.45 * t.run
    tell(s, "line_jump", v)
    return leave(s, t, now, s.wx * v + w.x * side, t.rail_jump + max(0, s.wy * v), s.wz * v + w.z * side)
  end
  local real = b.vx * s.wx + b.vy * s.wy + b.vz * s.wz
  for _ = 1, PIECES do
    if along < long - v * dt then
      break
    elseif not goes_on(s, t, world, "rail", true) then
      return leave(s, t, now, s.wx * v, max(1.2 * t.size, s.wy * v), s.wz * v)
    end
    x, y, z, along, long = on_line(s, b, t, dt, b.y, t.rail_reach)
  end
  local ux, uy, uz = s.wx, s.wy, s.wz
  if (w.slide and age > 0.15) or (age > 0.3 and real < v * 0.2) then
    return leave(s, t, now, ux * v, 0, uz * v)
  end
  local pull = min(1 / dt, 8 + 40 * age)
  local ox, oy, oz = ux * along - x, uy * along + 0.03 * t.size - y, uz * along - z
  local fx, fz = flat(ux, uz)
  return go(s, ux * v + ox * pull, uy * v + oy * pull, uz * v + oz * pull, fx, fz, false)
end

-- ----------------------------------------------------------- grapple

function STARTS.grapple(s, b, w, world, t, now, dt)
  if not (w.grapple and t.grapple) or now < s.rope_rest then
    return false
  end
  local id, x, y, z = world:hook(t.grapple_reach)
  if not id then
    return false
  end
  local hx, hy, hz, far = unit(x - b.x, y - b.y - b.tall * 0.6, z - b.z)
  if far < 2 * t.size then
    return false
  end
  begin(s, t, now, "grapple")
  s.line, s.ran = id, false
  s.ax, s.ay, s.az = x, y, z
  s.wx, s.wy, s.wz = hx, hy, hz
  s.bx, s.by, s.bz = far, 0, 0
  s.speed = far
  s.style = if t.grapple_way == "swing" then 2 else 1
  tell(s, "grapple", far)
  return MOVES.grapple(s, b, w, world, t, now, dt)
end

function MOVES.grapple(s, b, w, world, t, now, dt)
  local age = now - s.since
  local chest = b.y + b.tall * 0.6
  local x, y, z = world:place(s.line, s.ax, s.ay, s.az)
  if x then
    s.ax, s.ay, s.az = x, y, z
  end
  local ux, uy, uz, far = unit(s.ax - b.x, s.ay - chest, s.az - b.z)
  if far > s.speed + slack(b, t, dt) then
    -- Further off than its rope has ever let it be.
    Moves.stop(s, now)
    s.rope_rest = now + t.grapple_rest
    return false
  end
  s.wx, s.wy, s.wz = ux, uy, uz
  local vx, vy, vz = b.vx, b.vy, b.vz
  local fx, fz = flat(ux, uz)
  -- Letting go of the key lets go of the rope; for a player who would
  -- rather not hold it, a second press does.
  local let_go = if t.grapple_holds then not w.grapple_held else w.grapple and age > 0.1
  if s.style == 1 then
    local top = t.grapple_speed * quicker(s, t)
    local near = 1.5 * t.size + b.wide
    -- It eases in to what it is pulled to over a quarter of a second or so;
    -- let go sooner to keep it all.
    local ease = min(1, 0.4 + 0.6 * max(0, far - near) / max(4.5 * t.size, 0.27 * top))
    if far < near or age > 0.4 + 1.6 * s.bx / top or (let_go and age > 0.15) then
      s.rope_rest = now + t.grapple_rest
      -- Up and over the edge it was pulled to.
      local up = if far < near * 1.6 and uy > -0.2 then max(vy, sqrt(2 * t.gravity * 1.1 * t.size)) else vy
      return leave(s, t, now, vx * 0.92, up, vz * 0.92)
    end
    if w.jump and age > 0.1 then
      s.rope_rest = now + t.grapple_rest
      return leave(s, t, now, vx, max(vy, 0) * 0.5 + sqrt(2 * t.gravity * t.jump), vz)
    end
    s.speed = far
    local take = min(1, (4 + 10 * age) * dt)
    local side = 0.35 * t.run
    vx += (ux * top * ease + w.x * side - vx) * take
    vy += (uy * top * ease - vy) * take
    vz += (uz * top * ease + w.z * side - vz) * take
    return go(s, vx, vy, vz, fx, fz, false)
  end
  -- A swing: it falls as it would, held to the rope's length.
  if let_go or (w.jump and age > 0.1) or age > 12 then
    s.rope_rest = now + t.grapple_rest
    local up = if vy > 0 or w.jump then vy + sqrt(2 * t.gravity * t.jump) * 0.55 else vy
    return leave(s, t, now, vx * 1.08, up, vz * 1.08)
  end
  -- It winds in no faster than what it holds follows.
  local long = max(2.2 * t.size, s.speed - t.grapple_reel * dt, far - 0.5 * t.size)
  s.speed = long
  vx += w.x * 0.9 * t.run * dt
  vz += w.z * 0.9 * t.run * dt
  vy -= t.gravity * dt
  local px, py, pz = b.x + vx * dt - s.ax, chest + vy * dt - s.ay, b.z + vz * dt - s.az
  local nx, ny, nz, off = unit(px, py, pz)
  if off > long then
    vx = (nx * long + s.ax - b.x) / dt
    vy = (ny * long + s.ay - chest) / dt
    vz = (nz * long + s.az - b.z) / dt
  end
  local wx, wz, v = flat(vx, vz)
  if v > 1 then
    fx, fz = wx, wz
  end
  return go(s, vx, vy, vz, fx, fz, false)
end

-- --------------------------------------------------------- roll, dash

function STARTS.roll(s, b, w, world, t, now, dt)
  if not (s.landed and t.roll) then
    return false
  end
  local hard = sqrt(2 * t.gravity * t.roll_drop)
  if s.fell < hard or (t.roll_when == "slide" and not w.slide_held) then
    return false
  end
  local dx, dz, v = flat(b.vx, b.vz)
  if v < 0.2 * t.run then
    dx, dz = flat(w.x, w.z)
    if dx == 0 and dz == 0 then
      return false
    end
  end
  begin(s, t, now, "roll")
  s.wx, s.wz = dx, dz
  s.speed = max(v, t.roll_speed)
  -- How far a fall that quick is.
  tell(s, "roll", s.fell * s.fell / (2 * t.gravity))
  return MOVES.roll(s, b, w, world, t, now, dt)
end

-- How long a roll lasts.
Moves.roll_time = 0.5

function MOVES.roll(s, b, w, world, t, now, dt)
  local age = now - s.since
  local dx, dz, v = s.wx, s.wz, s.speed
  if age >= Moves.roll_time or (w.jump and age > 0.2) then
    return leave(s, t, now, dx * v, if w.jump then sqrt(2 * t.gravity * t.jump) else 0, dz * v)
  end
  if w.x ~= 0 or w.z ~= 0 then
    dx, dz = steered(dx, dz, w.x, w.z, 2.5 * dt)
    s.wx, s.wz = dx, dz
  end
  local fall = if b.grounded then 0 else b.vy - t.gravity * dt
  return go(s, dx * v, fall, dz * v, dx, dz, true)
end

function STARTS.dash(s, b, w, world, t, now, dt)
  -- One in the air, until it lands.
  if not (w.dash and t.dash) or now < s.dashed_at + t.dash_rest
    or (not b.grounded and s.dashed_at > now - s.air) then
    return false
  end
  local dx, dz = flat(w.x, w.z)
  if dx == 0 and dz == 0 then
    dx, dz = flat(w.face_x or 0, w.face_z or 0)
    if dx == 0 and dz == 0 then
      return false
    end
  end
  begin(s, t, now, "dash")
  s.dashed_at = now
  s.wx, s.wz = dx, dz
  s.speed = t.dash_speed
  tell(s, "dash", t.dash_speed)
  return MOVES.dash(s, b, w, world, t, now, dt)
end

function MOVES.dash(s, b, w, world, t, now, dt)
  local v = s.speed
  if now - s.since >= t.dash_time then
    v = max(t.run, v * 0.55)
    return leave(s, t, now, s.wx * v, 0, s.wz * v)
  end
  return go(s, s.wx * v, 0, s.wz * v, s.wx, s.wz, false)
end

-- ------------------------------------------------------------- carry

-- The speed a move won, kept through the air and along the ground until
-- it has eased back to the character's own run. Its own walking takes over
-- from there, and at once when it stops pushing on the ground.
function MOVES.carry(s, b, w, world, t, now, dt)
  local dx, dz, v = flat(b.vx, b.vz)
  local pushed = w.x * dx + w.z * dz
  if w.jump and not b.grounded and s.was == "wall_run" and now - s.left_at < 0.15 then
    -- A jump off the wall pressed a moment late still counts.
    s.left_at = -10
    tell(s, "wall_jump", t.wall_push)
    local nx, nz = wall_looks(s)
    return go(s, b.vx * 0.92 + nx * t.wall_push, t.wall_jump, b.vz * 0.92 + nz * t.wall_push, b.vx, b.vz, false)
  end
  if v <= t.run * 1.03 or (b.grounded and pushed < 0.2) then
    begin(s, t, now, "none")
    return false
  end
  if not b.grounded and b.climbs and world.looked < 1
    and world:ray(b.x, b.y + b.tall * 0.6, b.z, dx, 0, dz, b.wide + 2 * v * dt + 0.35 * t.size) then
    -- A wall ahead whose edge or ladder its own climbing may take. A step
    -- has no room for this and a look round, so one that looked leaves it
    -- to the next.
    begin(s, t, now, "none")
    return false
  end
  -- A rope or a long rail may send it off far quicker than it can steer:
  -- what is over 1.8 of its runs goes soonest.
  local loss = t.carry_loss * (if b.grounded then 1.6 else 0.35) + 1.2 * max(0, v - 1.8 * t.run)
  if pushed < -0.2 then
    loss += 2 * t.run
  end
  v = max(t.run, v - loss * dt)
  if w.x ~= 0 or w.z ~= 0 then
    dx, dz = steered(dx, dz, w.x, w.z, (if b.grounded then 3.2 else 1.7) * dt)
  end
  local up = 0
  local grace = not b.grounded and s.air < 0.1 and b.vy <= 0.5
  if w.jump and grace or b.grounded and (w.jump or (w.early or 1) < 0.12) then
    -- A jump just off an edge counts, and so does one a moment before it lands.
    up = sqrt(2 * t.gravity * t.jump)
  elseif b.grounded and s.turns < 1 then
    -- It looked ahead this step instead: down as it was going.
    up = min(0, b.vy)
  elseif b.grounded then
    local hit, _, _, _, nx, ny, nz = world:ray(b.x, b.y + 0.4 * t.size, b.z, 0, -1, 0, 0.9 * t.size)
    if hit and ny > 0.3 then
      up = min(0, -(nx * dx + nz * dz) / ny * v)
    end
  elseif w.jump and (b.spare or 0) > 0 then
    up = sqrt(2 * t.gravity * t.jump)
    tell(s, "air_jump", up)
  else
    up = b.vy - t.gravity * (if b.vy < 0 then b.falls or 1 else 1) * dt
  end
  return go(s, dx * v, up, dz * v, dx, dz, false)
end

-- The order free moves are looked for in: what a player asks for first,
-- then what the body meets.
local ORDER = { "grapple", "dash", "zipline", "rail", "roll", "slide", "vault", "wall_climb", "wall_run" }

-- One step. Changes `s` and answers with how to move the body this step
-- (its velocity `x y z`, the way it faces `face_x face_z` and whether it is
-- `low`) and what happened, a list of `name` and `value`. Either is nil
-- when there is none.
function Moves.step(s, b, w, world, t, now, dt)
  s.go, s.told = nil, nil
  s.turns = clamp(floor(dt * TURNS + 0.5), 1, 2)
  s.landed = b.grounded and s.air > 0.02
  s.fell = s.fall
  if b.grounded then
    s.air, s.fall, s.climbed = 0, 0, false
    if s.doing ~= "wall_run" then
      s.ran = false
    end
  else
    s.air += dt
    s.fall = max(if b.vy > 0 then 0 else s.fall, -b.vy)
    if s.doing == "none" and (not w.slide_held or s.air <= dt) then
      -- Held in the air, crouch slows a walk before it lands: this is how
      -- fast it lands sliding.
      s.speed = sqrt(b.vx * b.vx + b.vz * b.vz)
    end
  end
  if s.chain > 0 and (s.doing == "none" or s.doing == "carry") and now - s.flowed_at > t.flow_time then
    -- The chain is over: its flow drains away.
    if s.chain > 1 then
      tell(s, "chain", s.chain)
    end
    s.chain, s.last = 0, "none"
  end
  if s.chain == 0 and s.flow > 0 then
    s.flow = max(0, s.flow - dt)
  end
  local doing = s.doing
  local free = doing == "none" or doing == "carry"
  local moved = false
  if not free then
    if w.grapple and doing ~= "vault" and doing ~= "roll" and doing ~= "grapple" then
      moved = STARTS.grapple(s, b, w, world, t, now, dt)
    end
    moved = moved or MOVES[doing](s, b, w, world, t, now, dt)
    free = not moved
    if free then
      -- What is round it now is looked at from its next step.
      s.turns = 0
    end
  end
  if free and w.looks ~= false then
    for i = 1, #ORDER do
      if STARTS[ORDER[i]](s, b, w, world, t, now, dt) then
        moved = true
        break
      end
    end
  end
  if not moved and s.doing == "carry" then
    moved = MOVES.carry(s, b, w, world, t, now, dt)
  end
  return if moved then s.go else nil, s.told
end

-- Ends whatever it is doing, for a game that needs the character back: a
-- cutscene, a hit or a door.
function Moves.stop(s, now)
  s.was, s.doing, s.since, s.left_at = s.doing, "none", now, now
end

-- How far each move takes a character with these settings, for a map of
-- where a player can go and for the words the Studio says: metres.
function Moves.reaches(t)
  local g = t.gravity
  local up = sqrt(2 * g * t.jump)
  local function over(speed, take_off, rise)
    local left = take_off * take_off - 2 * g * rise
    if left < 0 then
      return 0
    end
    return speed * (take_off + sqrt(left)) / g
  end
  local wall = if t.wall_run then t.wall_speed * t.wall_time else 0
  return {
    jump_up = t.jump,
    jump_over = over(t.run, up, 0),
    vault_up = if t.vault then t.vault_height else 0,
    vault_over = if t.vault then t.vault_depth else 0,
    edge_up = t.jump * 0.95 + (if t.wall_run then t.wall_climb else 0) + (if t.vault then t.vault_height else 0),
    slide_jump_over = if t.slide then over(min(t.run * t.slide_boost, t.slide_top), t.slide_jump, 0) else 0,
    wall_along = wall,
    wall_jump_up = if t.wall_run then t.wall_jump * t.wall_jump / (2 * g) else 0,
    wall_jump_over = if t.wall_run then over(sqrt((t.wall_speed * 0.92) ^ 2 + t.wall_push ^ 2), t.wall_jump, 0) else 0,
    zipline = if t.zipline then t.zipline_reach else 0,
    grapple = if t.grapple then t.grapple_reach else 0,
    rail = if t.rail then t.rail_reach else 0,
    over = over,
  }
end

return Moves
