-- Parkour on a Cashel character: reads what its player asks and what
-- stands round it, runs the rules in `moves` and moves the body with
-- `game.move_character`. This is the only file of the rules' that calls
-- the game; docs/other-engines.md says what another engine's would do.
--
-- What a character is doing is kept in its own `parkour` state, so a
-- rollback, a saved game and every player's copy see the same move.
--
-- Another script may steer it:
--
--   local Parkour = require(game.ReplicatedStorage["cashel-parkour-engine"])
--   Parkour.ask(guard, "slide")      -- a guard, an enemy or a cutscene
--   Parkour.hold(player, true)       -- no parkour until held with false
--   local move, speed, flow = Parkour.doing(player)

local Moves = require(game.ReplicatedStorage["cashel-parkour-moves"])

local Parkour = {}

Parkour.RUNNER = "cashel.parkour.runner"
Parkour.LINE = "cashel.parkour.line"
Parkour.HOOK = "cashel.parkour.hook"
Parkour.SURFACE = "cashel.parkour.surface"
Parkour.WALK = "character.move"

local RUNNER, LINE, HOOK, SURFACE, WALK =
  Parkour.RUNNER, Parkour.LINE, Parkour.HOOK, Parkour.SURFACE, Parkour.WALK

local abs, min, max, floor = math.abs, math.min, math.max, math.floor
local sin, cos, sqrt = math.sin, math.cos, math.sqrt
local RADIAN = math.pi / 180
local clamp = Moves.clamp

-- A move's number, as `parkour.doing` keeps it: 0 for none, then in the
-- order `Moves.names` lists them.
local NUMBER = {}
for i, name in Moves.names do
  NUMBER[name] = i - 1
end
Parkour.NUMBER = NUMBER

-- The state it reads, by name. Every call takes a name from here rather
-- than written out: Cashel refuses a call that writes out the name of
-- something no object in the game has, and a game may have a zipline
-- before its first runner, or a runner and no ziplines.
local OF, OF_LINE = {}, {}
for _, key in {
  "doing", "ask", "mind", "speed", "flow", "chain", "times", "air", "rest",
  "line", "wall", "way", "from", "to", "high", "early",
} do
  OF[key] = `parkour.{key}`
end
for _, key in { "kind", "from", "to", "high", "fit", "speed", "one_way" } do
  OF_LINE[key] = `parkour_line.{key}`
end
Parkour.OF = OF

-- What another script may ask for, as `parkour.ask` keeps it until the
-- character's next step, and -1 while it is held off.
local ASKS = { slide = 1, grapple = 2, dash = 3, jump = 4, stop = 5 }
local HELD_OFF = -1

-- What a character may be doing that parkour leaves alone.
local BUSY = { Seated = true, Dead = true, Physics = true, Swimming = true, Climbing = true }

-- The bits of `parkour.mind`, past the last two moves' numbers.
local SIDE, CLIMBED, BACK, ASKED, STYLE = 256, 512, 1024, 2048, 4096

-- Turning ---------------------------------------------------------------

local function turned(qx, qy, qz, qw, x, y, z)
  local tx = 2 * (qy * z - qz * y)
  local ty = 2 * (qz * x - qx * z)
  local tz = 2 * (qx * y - qy * x)
  return x + qw * tx + (qy * tz - qz * ty),
    y + qw * ty + (qz * tx - qx * tz),
    z + qw * tz + (qx * ty - qy * tx)
end
Parkour.turned = turned

-- Settings --------------------------------------------------------------

-- The settings written as `name=value` in the runner's `fine` text.
function Parkour.fine(text)
  local own = {}
  for key, value in string.gmatch(text, "([%w_]+)%s*=%s*([^%s,;]+)") do
    if value == "true" or value == "yes" or value == "on" then
      own[key] = true
    elseif value == "false" or value == "no" or value == "off" then
      own[key] = false
    else
      own[key] = tonumber(value) or value
    end
  end
  return own
end

-- What the maker chose for `key`: written in `fine`, else set on the
-- runner, else as its style has it, else nil for the rules' own.
local function reader(o)
  local style = Moves.styles[game.setting(o, "style", RUNNER) or "arcade"] or Moves.styles.arcade
  local fine = game.setting(o, "fine", RUNNER)
  local own = if fine and fine ~= "" then Parkour.fine(fine) else nil
  return function(key)
    local v
    if own then
      v = own[key]
    end
    if v == nil then
      v = game.setting(o, key, RUNNER)
      if v == "style" then
        v = nil
      elseif v == "on" then
        v = true
      elseif v == "off" then
        v = false
      end
    end
    if v == nil then
      v = style[key]
    end
    return v
  end
end
Parkour.reader = reader

-- The key a thing learnt about every object of this one's kind and size is
-- kept under.
function Parkour.key(what, o)
  local _, sy = game.size(o)
  local kind = game.kind(o)
  return `parkour.{what}.{string.sub(kind, 1, 13)}{string.sub(kind, -13)}{#kind}:{floor(min(sy, 999) * 100 + 0.5)}`
end

-- How big its body is: how tall, half how wide, and how far its soles are
-- below its place. Measured on its own shapes the first time one of its
-- kind and size moves, then kept.
local function fit_of(o, x, y, z)
  local _, sy = game.size(o)
  local key = Parkour.key("fit", o)
  local fit = game.kept(key)
  if fit then
    return fit.tall, fit.wide, fit.foot
  end
  local foot = game.underside(o) or 0
  local only = { o }
  local top, _, high = game.cast_ray(x, y + 200, z, 0, -400, 0, only, true)
  if not top then
    return 1.8 * sy, 0.35 * sy, foot
  end
  local tall = max(0.05, high - (y - foot))
  local side, across = game.cast_ray(x + 100, y - foot + tall * 0.5, z, -200, 0, 0, only, true)
  local wide = if side then clamp(across - x, 0.02, tall * 2) else tall * 0.2
  if not (game.has(o, "crouch") and game.get(o, "crouch.low")) then
    game.keep(key, { tall = tall, wide = wide, foot = foot })
  end
  return tall, wide, foot
end
Parkour.fit = fit_of

-- The same once it has been measured, or nil: this only reads.
function Parkour.fitted(o)
  local fit = game.kept(Parkour.key("fit", o))
  if fit then
    return fit.tall, fit.wide, fit.foot
  end
  return nil
end

-- Whether an object carries a component: one that no part of this game
-- declares is carried by nothing.
local function carries(o, component)
  local ok, has = pcall(game.has, o, component)
  return ok and has
end

-- Whether it is a character that does parkour.
function Parkour.runs(o)
  return game.exists(o) and carries(o, "parkour")
end

-- The world round it ----------------------------------------------------

local World = {}
World.__index = World

-- Whether a move may use what a ray met: never another character, and not
-- a surface its maker keeps out of that move.
local function usable(hit, use)
  if game.has(hit, "character") then
    return false
  end
  return not (use and game.setting(hit, use, SURFACE) == false)
end

function World:ray(x, y, z, dx, dy, dz, reach, use)
  local hit, hx, hy, hz, nx, ny, nz, far =
    game.cast_ray(x, y, z, dx * reach, dy * reach, dz * reach, self.mine)
  if hit and usable(hit, use) then
    return hit, hx, hy, hz, nx, ny, nz, far
  end
  return nil
end

-- A flat box as wide as asked and as tall, moved along the ground.
function World:sweep(x, y, z, dx, dz, reach, tall, wide, use)
  local half = math.atan2(-dx, -dz) * 0.5
  local hit, hx, hy, hz, nx, ny, nz, far = game.cast_shape(
    1, nil, x, y + tall * 0.5, z, 0, sin(half), 0, cos(half),
    wide * 2, tall, 0.04, dx * reach, 0, dz * reach, self.mine
  )
  if hit and usable(hit, use) then
    return hit, hx, hy, hz, nx, ny, nz, far + 0.02
  end
  return nil
end

function World:fits(x, y, z, tall)
  local r = min(self.wide * 0.9, tall * 0.5)
  local hit = game.cast_shape(
    2, nil, x, y + r, z, 0, 0, 0, 1, r, nil, nil, 0, max(tall - 2 * r, 0.01), 0, self.mine
  )
  return hit == nil
end

function World:slip(hit)
  return game.setting(hit, "slip", SURFACE) or 1
end

-- A zipline's or a rail's ends, as its own step last left them.
local function ends(o)
  local ax, az = game.get(o, OF_LINE.from)
  local bx, bz = game.get(o, OF_LINE.to)
  local ay, by = game.get(o, OF_LINE.high)
  return ax, ay, az, bx, by, bz
end
Parkour.ends = ends

function World:line(kind, x, y, z, reach, skip)
  local longest = game.kept("parkour.longest")
  if not longest then
    return nil
  end
  local wanted = if kind == "rail" then 2 else 1
  local best, near = nil, reach * reach
  local ax, ay, az, bx, by, bz
  local lines = "parkour_line"
  local list = game.nearby_xyz(x, y, z, longest + reach, lines)
  for i = 1, min(#list, 64) do
    local o = list[i]
    if o ~= skip and game.get(o, OF_LINE.kind) == wanted then
      local px, py, pz, qx, qy, qz = ends(o)
      local ux, uy, uz = qx - px, qy - py, qz - pz
      local long = ux * ux + uy * uy + uz * uz
      if long > 0.09 then
        local part = clamp(((x - px) * ux + (y - py) * uy + (z - pz) * uz) / long, 0, 1)
        local ox, oy, oz = px + ux * part - x, py + uy * part - y, pz + uz * part - z
        local off = ox * ox + oy * oy + oz * oz
        if off < near then
          best, near = o, off
          ax, ay, az, bx, by, bz = px, py, pz, qx, qy, qz
        end
      end
    end
  end
  if not best then
    return nil
  end
  return best, ax, ay, az, bx, by, bz,
    game.get(best, OF_LINE.speed), game.get(best, OF_LINE.one_way)
end

-- Where a grapple point is taken hold of.
local function hook_place(o)
  local x, y, z = game.world_position_xyz(o)
  local up = game.setting(o, "lift", HOOK) or 0
  if up ~= 0 then
    local qx, qy, qz, qw = game.world_rotation(o)
    local ux, uy, uz = turned(qx, qy, qz, qw, 0, up, 0)
    return x + ux, y + uy, z + uz
  end
  return x, y, z
end
Parkour.hook_place = hook_place

-- The way it aims: through the middle of its player's picture, from the
-- place along it nearest the character, else ahead and up.
function World:aim()
  local b = self.body
  local y = b.y + b.tall * 0.6
  if self.player and self.plane == "free" then
    local ok, cx, cy, cz, qx, qy, qz, qw = pcall(game.camera_cframe, self.player)
    if ok then
      local dx, dy, dz = turned(qx, qy, qz, qw, 0, 0, -1)
      local along = max(0, (b.x - cx) * dx + (y - cy) * dy + (b.z - cz) * dz)
      return cx + dx * along, cy + dy * along, cz + dz * along, dx, dy, dz, true
    end
  end
  local dx, dz = Moves.flat(self.want.x, self.want.z)
  if dx == 0 and dz == 0 then
    dx, dz = self.want.face_x, self.want.face_z
  end
  return b.x, y, b.z, dx * 0.77, 0.64, dz * 0.77, false
end

-- What it would throw its rope at: the grapple point nearest the middle
-- of the picture, or the one most ahead of it, else, when it takes hold
-- of anything, the wall or ledge it looks at.
function World:hook(reach)
  local b = self.body
  local chest = b.y + b.tall * 0.6
  local ox, oy, oz, dx, dy, dz, looks = self:aim()
  -- Any point well inside the picture will do; one it looks straight at
  -- comes before a wall there, and a wall before one off to the side.
  local best, close, bx, by, bz = nil, if looks then 0.78 else 0.3, 0, 0, 0
  local any, list = pcall(game.nearby_xyz, b.x, chest, b.z, reach, "parkour_hook")
  if any then
    for i = 1, min(#list, 32) do
      local o = list[i]
      local x, y, z = hook_place(o)
      local ux, uy, uz, far = Moves.unit(x - ox, y - oy, z - oz)
      local facing = ux * dx + uy * dy + uz * dz
      -- Near ones first among those it aims at about as well.
      local score = facing - 0.02 * far / reach
      if score > close and far > 1 then
        local hx, hy, hz, off = Moves.unit(x - b.x, y - chest, z - b.z)
        local met, _, _, _, _, _, _, at =
          game.cast_ray(b.x, chest, b.z, hx * off, hy * off, hz * off, self.mine)
        if not met or met == o or at > off - 0.6 * self.size then
          best, close, bx, by, bz = o, score, x, y, z
        end
      end
    end
  end
  if best and (not looks or close > 0.92 or self.read("grapple_to") == "points") then
    return best, bx, by, bz
  end
  if self.read("grapple_to") ~= "points" then
    local hit, x, y, z, _, ny = self:ray(ox, oy, oz, dx, dy, dz, reach, "grapple")
    if hit and (ny <= 0.5 or y >= chest) then
      -- What stands between takes the rope instead.
      local hx, hy, hz, off = Moves.unit(x - b.x, y - chest, z - b.z)
      local met, mx, my, mz, _, _, _, at = self:ray(b.x, chest, b.z, hx, hy, hz, off, "grapple")
      if met and at < off - 0.3 * self.size then
        return met, mx, my, mz
      end
      return hit, x, y, z
    end
  end
  return best, bx, by, bz
end

function World:place(o)
  if o > 0 and game.exists(o) and carries(o, "parkour_hook") then
    return hook_place(o)
  end
  return nil
end

-- What it asks ----------------------------------------------------------

local function down(o, action)
  local ok, held = pcall(game.held, o, action)
  if not ok then
    return false, false
  end
  return held, game.pressed(o, action)
end

local function share(o, key)
  local ok, v = pcall(game.action_value, o, game.setting(o, key, WALK))
  return if ok then v else 0
end

-- The way its player pushes it over the ground, up to one long, as its
-- own walking reads it.
local function pushed(o, plane)
  local side, ahead = share(o, "right") - share(o, "left"), share(o, "forward") - share(o, "back")
  local sx, sy = game.stick(o)
  if abs(sx) > abs(side) then
    side = sx
  end
  if abs(sy) > abs(ahead) then
    ahead = sy
  end
  if plane == "x" then
    return clamp(side, -1, 1), 0
  elseif plane == "z" then
    return 0, clamp(-side, -1, 1)
  end
  local much = sqrt(side * side + ahead * ahead)
  if much > 1 then
    side, ahead = side / much, ahead / much
  end
  local yaw = game.get(o, "look.yaw") / 100 * RADIAN
  local s, c = sin(yaw), cos(yaw)
  return side * c - ahead * s, -side * s - ahead * c
end

-- Its memory ------------------------------------------------------------

local NAMES = Moves.names

local function put(o, field, was, now)
  if was ~= now then
    game.set(o, field, now)
  end
end

local function put2(o, field, was_x, was_y, x, y)
  if was_x ~= x or was_y ~= y then
    game.set(o, field, x, y)
  end
end

-- What it was doing, as the rules keep it, and the same numbers as they
-- were read, so a step writes only what it changed.
local function recall(o, doing)
  local s, was = {}, {}
  was.doing = doing
  was.mind = game.get(o, OF.mind)
  was.speed, was.flow = game.get(o, OF.speed), game.get(o, OF.flow)
  was.chain = game.get(o, OF.chain)
  was.since, was.flowed_at = game.get(o, OF.times)
  was.air, was.fall = game.get(o, OF.air)
  was.rest, was.left_at = game.get(o, OF.rest)
  was.line, was.wall = game.get(o, OF.line), game.get(o, OF.wall)
  was.wx, was.wz = game.get(o, OF.way)
  was.ax, was.az = game.get(o, OF.from)
  was.bx, was.bz = game.get(o, OF.to)
  was.ay, was.by = game.get(o, OF.high)
  for key, value in was do
    s[key] = value
  end
  local mind = was.mind
  s.doing = NAMES[doing + 1]
  s.was = NAMES[mind % 16 + 1]
  s.last = NAMES[mind // 16 % 16 + 1]
  s.side = if mind // SIDE % 2 == 1 then 1 else -1
  s.climbed = mind // CLIMBED % 2 == 1
  s.back = mind // BACK % 2 == 1
  s.asked = mind // ASKED % 2 == 1
  s.style = mind // STYLE
  s.wy = 0
  return s, was
end

local function remember(o, s, was)
  local doing = NUMBER[s.doing]
  if doing ~= was.doing then
    game.set(o, OF.doing, doing)
  end
  put(o, OF.mind, was.mind, NUMBER[s.was] + 16 * NUMBER[s.last]
    + (if s.side > 0 then SIDE else 0) + (if s.climbed then CLIMBED else 0)
    + (if s.back then BACK else 0) + (if s.asked then ASKED else 0)
    + STYLE * s.style)
  put(o, OF.speed, was.speed, s.speed)
  put(o, OF.flow, was.flow, s.flow)
  put(o, OF.chain, was.chain, s.chain)
  put(o, OF.line, was.line, s.line)
  put(o, OF.wall, was.wall, s.wall)
  put2(o, OF.times, was.since, was.flowed_at, s.since, s.flowed_at)
  put2(o, OF.air, was.air, was.fall, s.air, s.fall)
  put2(o, OF.rest, was.rest, was.left_at, s.rest, s.left_at)
  put2(o, OF.way, was.wx, was.wz, s.wx, s.wz)
  put2(o, OF.from, was.ax, was.az, s.ax, s.az)
  put2(o, OF.to, was.bx, was.bz, s.bx, s.bz)
  put2(o, OF.high, was.ay, was.by, s.ay, s.by)
end

-- A line it holds, where the line is now: one on a train moves with it.
local function follow_line(s)
  if s.line == 0 or not game.exists(s.line) then
    return false
  end
  local ax, ay, az, bx, by, bz = ends(s.line)
  if s.back then
    ax, ay, az, bx, by, bz = bx, by, bz, ax, ay, az
  end
  s.ax, s.ay, s.az, s.bx, s.by, s.bz = ax, ay, az, bx, by, bz
  local far
  s.wx, s.wy, s.wz, far = Moves.unit(bx - ax, by - ay, bz - az)
  if s.doing == "zipline" then
    s.style = floor(game.get(s.line, OF_LINE.speed) * 100)
  end
  return far > 0
end

-- Whether it goes along its line from its far end to its near one.
local function backwards(s)
  local ax, _, az, bx, _, bz = ends(s.line)
  local ay, by = game.get(s.line, OF_LINE.high)
  local near = (s.ax - ax) ^ 2 + (s.ay - ay) ^ 2 + (s.az - az) ^ 2
  local far = (s.ax - bx) ^ 2 + (s.ay - by) ^ 2 + (s.az - bz) ^ 2
  return far < near
end

local ON_LINE = { zipline = true, rail = true }

-- One step --------------------------------------------------------------

-- What the number of each of the rules' moves is called in its event's data.
local SAYS = {
  slide = "speed", slide_jump = "speed", vault = "height", perfect_vault = "speed",
  wall_run = "side", wall_climb = "height", wall_jump = "push", zipline = "line",
  line_jump = "speed", grapple = "length", rail = "speed", roll = "fell",
  dash = "speed", air_jump = "up", chain = "count",
}

function Parkour.tick(o, dt)
  local state = game.walker_state(o)
  if not state then
    if game.tick() == 1 then
      game.log(`Parkour: {game.kind(o)} has no Character movement, so it has nothing to move. Add it, or use a runner on the character instead.`)
    end
    return
  end
  local doing, ask = game.get(o, OF.doing), game.get(o, OF.ask)
  if ask == HELD_OFF or ask == ASKS.stop or BUSY[state] then
    if ask == ASKS.stop then
      game.set(o, OF.ask, 0)
    end
    if doing ~= 0 then
      game.set(o, OF.doing, 0)
      game.emit_with("parkour_ended", { move = NAMES[doing + 1] }, o)
    end
    return
  end

  local player = game.player(o)
  local grounded = game.get(o, "character.grounded")
  local vx, vy, vz = game.velocity_xyz(o)
  local still = doing == 0 and grounded and ask == 0 and vx * vx + vz * vz < 0.01
    and game.get(o, OF.chain) == 0
  if still and not player then
    return
  end

  local plane = game.setting(o, "plane", WALK) or "free"
  local read = reader(o)
  local want = { looks = true }
  local now = game.time()
  if player then
    want.x, want.z = pushed(o, plane)
    local _, jump = down(o, game.setting(o, "jump", WALK))
    want.jump = jump
    local slide_held, slide = down(o, read("slide_key") or "slide")
    local low_held, low = down(o, game.setting(o, "crouch", WALK))
    if low and game.setting(o, "crouch_mode", WALK) == "toggle" then
      low_held = true
    elseif game.setting(o, "crouch_mode", WALK) == "toggle" then
      low_held = game.has(o, "crouch") and game.get(o, "crouch.on")
    end
    want.slide, want.slide_held = slide or low, slide_held or low_held
    want.grapple_held, want.grapple = down(o, read("grapple_key") or "grapple")
    local _, dash = down(o, read("dash_key") or "dash")
    want.dash = dash
    want.early = now - game.get(o, OF.early)
    if want.jump then
      game.set(o, OF.early, now)
    end
  else
    -- Nobody plays it: it goes on the way it is going.
    want.x, want.z = Moves.flat(vx, vz)
    -- Looks for a wall to vault every third step, each of a crowd in turn.
    want.looks = ask > 0 or doing > 1 or (game.tick() + o) % 3 == 0
  end
  if ask > 0 then
    want.slide = want.slide or ask == ASKS.slide
    want.grapple = want.grapple or ask == ASKS.grapple
    want.dash = want.dash or ask == ASKS.dash
    want.jump = want.jump or ask == ASKS.jump
    game.set(o, OF.ask, 0)
  end
  if still and not (want.jump or want.grapple or want.dash)
    and game.get(o, OF.air) == 0 then
    return
  end

  local s, was = recall(o, doing)
  if ask > 0 then
    s.asked = true
  end
  if s.asked or not player then
    want.slide_held, want.grapple_held = true, true
  end
  if ON_LINE[s.doing] and not follow_line(s) then
    Moves.stop(s, now)
  end

  local x, y, z = game.world_position_xyz(o)
  local tall, wide, foot = fit_of(o, x, y, z)
  local low = tall
  if game.setting(o, "crouch_lowers", WALK) then
    local height = game.setting(o, "crouch_height", WALK) or 0
    low = if height > 0 then min(height, tall) else tall * 0.6
  end
  local qx, qy, qz, qw = game.world_rotation(o)
  local ahead_x, _, ahead_z = turned(qx, qy, qz, qw, 0, 0, -1)
  want.face_x, want.face_z = Moves.flat(ahead_x, ahead_z)

  local jumps = game.setting(o, "air_jumps", WALK) or 0
  local spare = 0
  if jumps > 0 then
    spare = jumps - (if game.has(o, "air_jumps") then game.get(o, "air_jumps.used") else 0)
  end
  local b = {
    x = x, y = y - foot, z = z, vx = vx, vy = vy, vz = vz,
    grounded = grounded, tall = tall, wide = wide, low = low,
    step = game.setting(o, "step_height", WALK) or 0.3,
    climbs = game.setting(o, "climb", WALK) == true,
    falls = game.setting(o, "fall_gravity", WALK) or 1,
    spare = spare,
  }
  local ok = pcall(game.held, o, game.setting(o, "run", WALK))
  local run = game.setting(o, if ok and player then "run_speed" else "walk_speed", WALK) or 5
  local slowed, pace = pcall(game.get, o, "status.move_speed")
  if slowed then
    run *= pace / 100
  end
  local _, pull = game.gravity()
  local tuned = Moves.tuned(read, {
    tall = tall, run = run, jump = game.setting(o, "jump_height", WALK) or 1.2,
    gravity = abs(pull),
  })
  local world = setmetatable({
    mine = { o }, body = b, want = want, player = player, plane = plane,
    read = read, wide = wide, size = tuned.size,
  }, World)

  local go, told = Moves.step(s, b, want, world, tuned, now, dt)
  if go then
    -- One that faces where it looks goes on doing so.
    local faces = game.setting(o, "facing", WALK) ~= "look" and (go.face_x ~= 0 or go.face_z ~= 0)
    local moved = game.move_character(o, go.x, max(go.y, -60), go.z,
      if faces then go.face_x else nil, if faces then go.face_z else nil, go.low)
    if not moved then
      Moves.stop(s, now)
    end
  end
  if ON_LINE[s.doing] then
    s.back = backwards(s)
  end
  local ended = NAMES[doing + 1]
  if s.doing == "none" or s.doing == "carry" then
    s.asked = false
    s.style = s.style % 16
  end
  if doing > 1 and s.doing ~= ended then
    game.emit_with("parkour_ended", { move = ended }, o)
  end
  if told then
    for _, what in told do
      if what.name == "air_jump" then
        if game.has(o, "air_jumps") then
          game.set(o, "air_jumps.used", jumps - spare + 1)
        end
      elseif what.name == "slide_jump" and game.setting(o, "crouch_mode", WALK) == "toggle"
        and game.has(o, "crouch") then
        -- It jumps up out of the crouch its slide began with.
        game.set(o, "crouch.on", false)
      end
      game.emit_with(`parkour_{what.name}`, { [SAYS[what.name] or "value"] = what.value }, o)
    end
  end
  remember(o, s, was)
end

-- For other scripts -----------------------------------------------------

-- Asks a character for a move on its next step: "slide", "grapple",
-- "dash", "jump" (off a wall or a line, or over what is ahead) or "stop".
function Parkour.ask(o, what)
  local number = ASKS[what]
  assert(number, `Parkour.ask takes slide, grapple, dash, jump or stop, not {tostring(what)}`)
  if game.get(o, OF.ask) ~= HELD_OFF then
    game.set(o, OF.ask, number)
  end
end

-- Keeps a character from any parkour while `held`, as in a cutscene.
function Parkour.hold(o, held)
  game.set(o, OF.ask, if held then HELD_OFF else 0)
end

-- What a character is doing by name, how fast that move goes and how much
-- flow it has built, 0 to 1.
function Parkour.doing(o)
  return NAMES[game.get(o, OF.doing) + 1], game.get(o, OF.speed), game.get(o, OF.flow)
end

-- A character's settings in metres and seconds, as its steps use them.
function Parkour.tuned(o, tall)
  local _, pull = game.gravity()
  local ok = pcall(game.held, o, game.setting(o, "run", WALK))
  local read = reader(o)
  return Moves.tuned(read, {
    tall = tall or Parkour.fitted(o) or 1.8,
    run = game.setting(o, if ok then "run_speed" else "walk_speed", WALK) or 5,
    jump = game.setting(o, "jump_height", WALK) or 1.2,
    gravity = abs(pull),
  }), read
end

-- Whether a character is on its own feet: not seated, swimming, climbing a
-- hold, knocked about or dead, when it has no parkour to do.
function Parkour.free(o)
  local state = game.walker_state(o)
  return state ~= nil and not BUSY[state]
end

-- What its rope would take hold of now, and where, or nil: for a mark or a
-- crosshair. The fifth answer is whether that is a grapple point. The show
-- box, which reads nothing that is kept and asks no walker how it is, hands
-- in how big the character is, and only asks for one that is free.
function Parkour.aimed(o, tall, wide, foot)
  if not tall then
    if not Parkour.free(o) then
      return nil
    end
    tall, wide, foot = Parkour.fitted(o)
  end
  if not tall or game.time() < game.get(o, OF.rest)
    or game.get(o, OF.ask) == HELD_OFF then
    return nil
  end
  local tuned, read = Parkour.tuned(o, tall)
  if not tuned.grapple then
    return nil
  end
  local plane = game.setting(o, "plane", WALK) or "free"
  local x, y, z = game.world_position_xyz(o)
  local qx, qy, qz, qw = game.world_rotation(o)
  local ahead_x, _, ahead_z = turned(qx, qy, qz, qw, 0, 0, -1)
  local face_x, face_z = Moves.flat(ahead_x, ahead_z)
  local push_x, push_z = pushed(o, plane)
  local id, hx, hy, hz = setmetatable({
    mine = { o }, player = game.player(o), plane = plane, read = read, size = tuned.size, wide = wide,
    body = { x = x, y = y - foot, z = z, tall = tall, wide = wide },
    want = { x = push_x, z = push_z, face_x = face_x, face_z = face_z },
  }, World):hook(tuned.grapple_reach)
  if not id then
    return nil
  end
  local _, _, _, far = Moves.unit(hx - x, hy - y + foot - tall * 0.6, hz - z)
  if far < 2 * tuned.size then
    return nil
  end
  return id, hx, hy, hz, carries(id, "parkour_hook")
end

-- Ziplines, rails and grapple points --------------------------------------

local AXES = { x = 1, y = 2, z = 3 }

-- How far an object reaches from its place along one of its own axes, and
-- how far its top is above it: measured on its shapes, or half a metre
-- of its size for one with none, as a built-in shape's is.
local function measured(o, axis, x, y, z, size)
  local way = { 0, 0, 0 }
  way[axis] = 1
  local qx, qy, qz, qw = game.world_rotation(o)
  local ux, uy, uz = turned(qx, qy, qz, qw, way[1], way[2], way[3])
  local only = { o }
  local far = size[axis] * 4 + 1
  local hit, _, _, _, _, _, _, at =
    game.cast_ray(x + ux * far, y + uy * far, z + uz * far, -ux * far, -uy * far, -uz * far, only, true)
  local half = if hit then far - at else size[axis] * 0.5
  local top, _, high = game.cast_ray(x, y + far, z, 0, -far, 0, only, true)
  return half, if top then high - y else nil
end

-- Works out where a zipline's or a rail's ends are, when it is new or has
-- moved.
function Parkour.line_tick(o)
  local x, y, z = game.world_position_xyz(o)
  local qx, qy, qz, qw = game.world_rotation(o)
  local kind = if game.setting(o, "kind", LINE) == "rail" then 2 else 1
  local size = { game.size(o) }
  local along = game.setting(o, "along", LINE)
  local axis = AXES[along]
  if not axis then
    axis = 1
    for i = 2, 3 do
      if size[i] > size[axis] then
        axis = i
      end
    end
  end
  local fresh = game.get(o, OF_LINE.kind) ~= kind
  local half, top = game.get(o, OF_LINE.fit)
  if fresh or half == 0 then
    local thin = math.huge
    for i = 1, 3 do
      if i ~= axis then
        thin = min(thin, size[i])
      end
    end
    half, top = measured(o, axis, x, y, z, size)
    top = top or thin * 0.5
    game.set(o, OF_LINE.fit, half, top)
    game.set(o, OF_LINE.kind, kind)
    game.set(o, OF_LINE.speed, game.setting(o, "speed", LINE) or 0)
    game.set(o, OF_LINE.one_way, game.setting(o, "one_way", LINE) == true)
  end
  local long = game.setting(o, "length", LINE) or 0
  if long > 0 then
    half = long * 0.5
  end
  local up = (game.setting(o, "lift", LINE) or 0) + (if kind == 2 then top else 0)
  local way = { 0, 0, 0 }
  way[axis] = half
  local ux, uy, uz = turned(qx, qy, qz, qw, way[1], way[2], way[3])
  local ax, ay, az, bx, by, bz = ends(o)
  local nax, nay, naz = x - ux, y - uy + up, z - uz
  local nbx, nby, nbz = x + ux, y + uy + up, z + uz
  put2(o, OF_LINE.from, ax, az, nax, naz)
  put2(o, OF_LINE.to, bx, bz, nbx, nbz)
  put2(o, OF_LINE.high, ay, by, nay, nby)
  local reach = half + abs(up)
  if reach > (game.kept("parkour.longest") or 0) then
    game.keep("parkour.longest", reach)
  end
end

return Parkour
