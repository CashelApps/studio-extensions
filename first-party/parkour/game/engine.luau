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
--   Parkour.drive(rival, true)       -- moves as one a player has would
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
  "doing", "ask", "mind", "speed", "flow", "chain", "times", "air", "rest", "rests",
  "line", "way", "from", "to", "high", "early",
} do
  OF[key] = `parkour.{key}`
end
for _, key in {
  "kind", "axis", "from", "to", "high", "fit", "mid", "deep", "speed", "one_way", "place", "lean",
} do
  OF_LINE[key] = `parkour_line.{key}`
end
-- What slows a character or speeds it up, in a game that has any of it.
local STATUS = { component = "status", pace = "status.move_speed" }
-- What it reads of how a character walks, looks, crouches and jumps in the
-- air.
local CHARACTER = { component = "character", grounded = "character.grounded" }
local EYES = { yaw = "look.yaw" }
local CROUCH = { component = "crouch", low = "crouch.low", on = "crouch.on" }
local AIR_JUMPS = { component = "air_jumps", used = "air_jumps.used" }
Parkour.CHARACTER = CHARACTER
Parkour.OF = OF

-- Whether an object carries a component: one that no part of this game
-- declares is carried by nothing.
local function carries(o, component)
  local ok, has = pcall(game.has, o, component)
  return ok and has
end

-- What another script may ask for, `ASK` times over in `parkour.ask` until
-- the character's next step, and what is there while it is held off.
local ASKS = { slide = 1, grapple = 2, dash = 3, jump = 4, stop = 5 }
local HELD_OFF = 6
local ASK = 16

-- The rest of `parkour.ask`, for one a player has: the bits of what they
-- pressed on a step that was not its turn, for the next one, which is.
local PRESSES = { jump = 1, slide = 2, grapple = 4, dash = 8 }

-- And for one that nobody plays: 0 when it stands and has nothing to go
-- over, 1 on its way, 2 and up once something is ahead of it, one more for
-- each look it has had at that, `ENOUGH` at the most.
local GOING, CLOSE, ENOUGH = 1, 2, 9
-- What is there instead while a script drives it.
local DRIVEN = 15

-- What a character may be doing that parkour leaves alone.
local BUSY = { Seated = true, Dead = true, Physics = true, Swimming = true, Climbing = true }

-- The bits of `parkour.mind`, past the last two moves' numbers.
local SIDE, CLIMBED, BACK, ASKED, SEEN, SHEER, RAN, STYLE =
  256, 512, 1024, 2048, 4096, 16384, 32768, 65536
Parkour.SIDE, Parkour.STYLE = SIDE, STYLE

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

-- What the runner's `fine` text, `name=value` after `name=value`, says of
-- one setting, or nil. Looked up as it is asked for: a step asks for few,
-- and reading the whole text costs more than all of them.
local function written(fine, key)
  local from = 1
  while true do
    local first, last = string.find(fine, key, from, true)
    if not first then
      return nil
    end
    local value = string.match(fine, "^%s*=%s*([^%s,;]+)", last + 1)
    if value and not (first > 1 and string.find(fine, "^[%w_]", first - 1)) then
      if value == "true" or value == "yes" or value == "on" then
        return true
      elseif value == "false" or value == "no" or value == "off" then
        return false
      end
      return tonumber(value) or value
    end
    from = last + 1
  end
end

-- Every setting of each style, its own and the ones it leaves as they are.
local STYLES = {}
for name, own in Moves.styles do
  local all = table.clone(Moves.settings)
  for key, value in own do
    all[key] = value
  end
  STYLES[name] = all
end

-- What the maker chose for `key`: set on the runner, or written in `fine`
-- when it has no setting of its own, else as its style has it. Words where
-- a number goes, or a number nothing could be, are passed over. Nil for one
-- the rules don't know.
local function reader(o)
  local style = STYLES[game.setting(o, "style", RUNNER) or "arcade"] or STYLES.arcade
  local fine = game.setting(o, "fine", RUNNER)
  if fine == "" then
    fine = nil
  end
  return function(key)
    local v
    if Moves.shown[key] then
      v = game.setting(o, key, RUNNER)
      if v == "style" then
        v = nil
      elseif v == "on" then
        v = true
      elseif v == "off" then
        v = false
      end
    elseif fine then
      v = written(fine, key)
      if v ~= nil and not Moves.takes(key, v) then
        v = nil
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
-- kept under. What is kept is text: far quicker to read back than a table.
function Parkour.key(what, o)
  local _, sy = game.size(o)
  local kind = game.kind(o)
  if #kind > 26 then
    kind = string.sub(kind, 1, 13) .. string.sub(kind, -13) .. #kind
  end
  return "parkour." .. what .. "." .. kind .. ":" .. floor(min(sy, 999) * 100 + 0.5)
end

-- A length up to 300 metres either way as four letters, to the hundredth of
-- a millimetre: numbers written out take a step four times as long to read.
local LETTER, LETTERS, PARTS = 33, 90, 1e5
local MIDDLE = 320 * PARTS + LETTER * (1 + LETTERS + LETTERS ^ 2 + LETTERS ^ 3)

local function letters(length)
  local n = floor((clamp(length, -300, 300) + 320) * PARTS + 0.5)
  return string.char(LETTER + n // LETTERS ^ 3, LETTER + n // LETTERS ^ 2 % LETTERS,
    LETTER + n // LETTERS % LETTERS, LETTER + n % LETTERS)
end

local function length_of(a, b, c, d)
  return (((a * LETTERS + b) * LETTERS + c) * LETTERS + d - MIDDLE) / PARTS
end

-- How big its body is, once one of its kind and size has been measured, or
-- nil: how tall, half how wide, and how far its soles are below its place.
function Parkour.fitted(o)
  local kept = game.kept(Parkour.key("fit", o))
  if not kept then
    return nil
  end
  local a, b, c, d, e, f, g, h, i, j, k, l = string.byte(kept, 1, 12)
  return length_of(a, b, c, d), length_of(e, f, g, h), length_of(i, j, k, l)
end

-- What all of a game's characters share of a step ------------------------

-- What the dear things a character does take of the room that a step has for
-- all of them together: a look ahead, one ray at what might be ahead, a move
-- gone on with by one that nobody plays, and measuring a body. The room holds
-- two looks, one of them for a player alone: a crowd has `CROWD_ROOM`, and
-- what is measured once has `ONCE_ROOM`. What is under way always goes on,
-- `ALWAYS`, and leaves the rest that much less.
local LOOK, GLANCE, RUN, FIT = 6, 2, 2, 4
local ROOM, LOOK_ROOM, CROWD_ROOM, ONCE_ROOM, ALWAYS = 12, 10, 7, 9, 200

-- Takes room for something dear in this step when there is enough left, so a
-- full match or a crowd that wants it at once spends no more on any one step:
-- the rest take theirs on the steps after.
local DEAR = "parkour.dear"
local function takes(cost, room)
  local now = game.tick()
  local n = tonumber(game.kept(DEAR)) or 0
  local taken = if n // 256 == now then n % 256 else 0
  if taken + cost > min(room, 255) then
    return false
  end
  game.keep(DEAR, tostring(now * 256 + taken + cost))
  return true
end

-- The same for something that is learnt once about each kind of character.
function Parkour.learns(cost)
  return takes(cost, ONCE_ROOM)
end

-- Whether one that nobody plays, with no move under way, may look round on
-- this step. `most` of a crowd do in a step and each comes round in turn,
-- however many there are: the more there are, the less often each does.
local CROWD = "parkour.crowd"
local function crowd_turn(own, lanes, most)
  most = min(most, 31)
  local now = game.tick()
  -- How many wanted to of late, so that they part into as many turns, and
  -- how many have wanted to on this step.
  local n = tonumber(game.kept(CROWD)) or 0
  local at, late, count = n // 4096, n // 64 % 64, n % 64
  if at ~= now then
    late, count = max(count, late - (now - at), 0), 0
  end
  count = min(count + 1, 63)
  game.keep(CROWD, tostring(now * 4096 + late * 64 + count))
  local turns = max(1, math.ceil(late / most))
  return count <= 2 * most and (own // lanes + now // lanes) % turns == 0
end

-- How many that nobody plays have a move under way, and how many of them are
-- still to have their turn on this step. Each has it once in `lanes` steps, so
-- they are counted for each of those apart, and one step is taken to have as
-- many as it had the last time round. With `one` this is one of them.
-- `AT_ONCE` have at the most: a crowd goes over a wall a few at a time.
local MOVING, AT_ONCE = "parkour.moving", 6
local function under_way(lanes, one)
  lanes = min(lanes, 4)
  local now = game.tick() % 4194304
  local n = tonumber(game.kept(MOVING)) or 0
  -- The step it was counted on, how many that step had the last time round,
  -- and a count for each of the last `lanes` steps.
  local at, before, counts = n // 1073741824, n // 16777216 % 64, n % 16777216
  local mine = 64 ^ (now % lanes)
  if at ~= now then
    if now < at or now - at > lanes then
      counts = 0
    end
    for step = at + 1, min(now - 1, at + lanes - 1) do
      local slot = 64 ^ (step % lanes)
      counts -= counts // slot % 64 * slot
    end
    before = counts // mine % 64
    counts -= before * mine
  end
  if one and counts // mine % 64 < 63 then
    counts += mine
    game.keep(MOVING, string.format("%d", now * 1073741824 + before * 16777216 + counts))
  end
  local due = max(before - counts // mine % 64, 0)
  local all = due
  for lane = 0, lanes - 1 do
    all += counts // 64 ^ lane % 64
  end
  return all, due
end

-- A number of its own for taking turns by. Objects made together often have
-- numbers a few apart, a character and what it carries, so these are mixed
-- until any share of them falls on each turn.
local function own_number(o)
  return o * 40503 // 65536
end
Parkour.own_number = own_number

-- The same, measured on its own shapes. The fourth answer is whether it was
-- measured just now, which is enough for one step to do, or can't be yet.
local function fit_of(o, x, y, z)
  local tall, wide, foot = Parkour.fitted(o)
  if tall then
    return tall, wide, foot, false
  end
  local _, sy = game.size(o)
  if not Parkour.learns(FIT) then
    return 1.8 * sy, 0.35 * sy, 0, true
  end
  foot = game.underside(o) or 0
  if carries(o, CROUCH.component) and game.get(o, CROUCH.low) then
    -- Its shapes are lowered: it is measured once it stands.
    return 1.8 * sy, 0.35 * sy, foot, true
  end
  local only = { o }
  local top, _, high = game.cast_ray(x, y + 200, z, 0, -400, 0, only, true)
  if not top then
    return 1.8 * sy, 0.35 * sy, foot, false
  end
  tall = max(0.05, high - (y - foot))
  local side, across = game.cast_ray(x + 100, y - foot + tall * 0.5, z, -200, 0, 0, only, true)
  wide = if side then clamp(across - x, 0.02, tall * 2) else tall * 0.2
  game.keep(Parkour.key("fit", o), letters(tall) .. letters(wide) .. letters(foot))
  return tall, wide, foot, true
end
Parkour.fit = fit_of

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
  if game.has(hit, CHARACTER.component) then
    return false
  end
  local says = use and game.setting(hit, use, SURFACE)
  return says ~= false and says ~= "off"
end

-- Whether a player only means to go over it when they jump at it.
function World:waits(hit)
  return game.setting(hit, "vault", SURFACE) == "jump"
end

-- Whether it's a rail, for riding.
function World:rides(hit)
  return game.setting(hit, "kind", LINE) == "rail"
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

-- A step that lasts two 120ths of a second has room for twice the looks, and
-- one character in it for two.
function World:spare()
  if self.looked < self.share
    and takes(LOOK, (if self.player then ROOM else LOOK_ROOM) * self.share - self.due) then
    self.looked += 1
    return true
  end
  return false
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
  local longest = tonumber(game.kept("parkour.longest"))
  if not longest then
    return nil
  end
  local wanted = if kind == "rail" then 2 else 1
  local best, near = nil, reach * reach
  local ax, ay, az, bx, by, bz
  local lines = "parkour_line"
  local list = game.nearby_xyz(x, y, z, longest + reach, lines)
  for i = 1, min(#list, 32) do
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
  local least = if looks then 0.78 else 0.3
  local any, list = pcall(game.nearby_xyz, b.x, chest, b.z, reach, "parkour_hook")
  local points = {}
  if any then
    for i = 1, min(#list, 20) do
      local o = list[i]
      local x, y, z = hook_place(o)
      local ux, uy, uz, far = Moves.unit(x - ox, y - oy, z - oz)
      -- Near ones first among those it aims at about as well.
      local score = ux * dx + uy * dy + uz * dz - 0.02 * far / reach
      if score > least and far > 1 then
        points[#points + 1] = { o = o, x = x, y = y, z = z, score = score }
      end
    end
    table.sort(points, function(p, q)
      return p.score > q.score or (p.score == q.score and p.o < q.o)
    end)
  end
  local best, close, bx, by, bz = nil, 0, 0, 0, 0
  for i = 1, min(#points, 2) do
    -- The best of them that nothing stands in front of.
    local p = points[i]
    local hx, hy, hz, off = Moves.unit(p.x - b.x, p.y - chest, p.z - b.z)
    local met, _, _, _, _, _, _, at =
      game.cast_ray(b.x, chest, b.z, hx * off, hy * off, hz * off, self.mine)
    if not met or met == p.o or at > off - 0.6 * self.size then
      best, close, bx, by, bz = p.o, p.score, p.x, p.y, p.z
      break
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

-- Asking for a control or a component the game doesn't have costs as much as
-- looking for a wall, so each is asked for once and then listed here.
local MISSING = "parkour.missing"
local function lacks(missing, name)
  return missing ~= nil and string.find(missing, name, 1, true) ~= nil
    and string.find(missing, "|" .. name .. "|", 1, true) ~= nil
end

local function list_missing(name)
  game.keep(MISSING, `{game.kept(MISSING) or "|"}{name}|`)
end

-- Whether its player holds a control, whether they have just pressed it, and
-- whether there is such a control.
local function down(o, action, missing, want)
  if lacks(missing, action) then
    return false, false, false
  end
  local ok, held = pcall(game.held, o, action)
  if ok then
    return held, game.pressed(o, action), true
  end
  list_missing(action)
  want.missed = true
  return false, false, false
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
  local yaw = game.get(o, EYES.yaw) / 100 * RADIAN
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

-- What it was doing, as the rules keep it, and the same as it was read, so
-- a step writes only what it changed. When its rope and its dash rest until
-- is read `on_ask`, since few steps use them.
local function recall(o, doing, mind, on_ask)
  local since, flowed_at = game.get(o, OF.times)
  local air, fall = game.get(o, OF.air)
  local rest, left_at = game.get(o, OF.rest)
  local early, seen_at = game.get(o, OF.early)
  local wx, wz = game.get(o, OF.way)
  local ax, az = game.get(o, OF.from)
  local bx, bz = game.get(o, OF.to)
  local ay, by = game.get(o, OF.high)
  local s = {
    doing = NAMES[doing + 1], was = NAMES[mind % 16 + 1], last = NAMES[mind // 16 % 16 + 1],
    side = if mind // SIDE % 2 == 1 then 1 else -1,
    climbed = mind // CLIMBED % 2 == 1, back = mind // BACK % 2 == 1, asked = mind // ASKED % 2 == 1,
    seen = mind // SEEN % 4, sheer = mind // SHEER % 2 == 1, ran = mind // RAN % 2 == 1,
    style = mind // STYLE, speed = game.get(o, OF.speed), flow = game.get(o, OF.flow),
    chain = game.get(o, OF.chain), line = game.get(o, OF.line),
    since = since, flowed_at = flowed_at, air = air, fall = fall, rest = rest, left_at = left_at,
    early = early, seen_at = seen_at, wx = wx, wy = 0, wz = wz,
    ax = ax, ay = ay, az = az, bx = bx, by = by, bz = bz,
    go = false, told = false, turns = 0, landed = false, fell = 0,
  }
  if on_ask then
    s.rope_rest, s.dashed_at = game.get(o, OF.rests)
  end
  return s, table.clone(s)
end

local function remember(o, s, was, mind)
  if s.doing ~= was.doing then
    game.set(o, OF.doing, NUMBER[s.doing])
  end
  put(o, OF.mind, mind, NUMBER[s.was] + 16 * NUMBER[s.last]
    + (if s.side > 0 then SIDE else 0) + (if s.climbed then CLIMBED else 0)
    + (if s.back then BACK else 0) + (if s.asked then ASKED else 0)
    + SEEN * s.seen + (if s.sheer then SHEER else 0) + (if s.ran then RAN else 0)
    + STYLE * s.style)
  put(o, OF.speed, was.speed, s.speed)
  put(o, OF.flow, was.flow, s.flow)
  put(o, OF.chain, was.chain, s.chain)
  put(o, OF.line, was.line, s.line)
  put2(o, OF.times, was.since, was.flowed_at, s.since, s.flowed_at)
  put2(o, OF.air, was.air, was.fall, s.air, s.fall)
  put2(o, OF.rest, was.rest, was.left_at, s.rest, s.left_at)
  put2(o, OF.rests, was.rope_rest, was.dashed_at, s.rope_rest, s.dashed_at)
  put2(o, OF.way, was.wx, was.wz, s.wx, s.wz)
  put2(o, OF.from, was.ax, was.az, s.ax, s.az)
  put2(o, OF.to, was.bx, was.bz, s.bx, s.bz)
  put2(o, OF.high, was.ay, was.by, s.ay, s.by)
  put2(o, OF.early, was.early, was.seen_at, s.early, s.seen_at)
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

-- The moves a body does as low as it goes.
local LOW = { slide = true, vault = true, roll = true }

-- One step --------------------------------------------------------------

-- Whether one that nobody plays, on its feet with no move under way, has
-- something ahead that it might go over. One ray at the height of the lowest
-- thing worth a vault says so for a quarter of what a proper look costs, so a
-- crowd can afford to look often. One that has stopped looks only at what it
-- stands against, the way it faces, and once: it may have meant to stop.
local function glance(o, read, vx, vz, still)
  local tall, wide, foot = Parkour.fitted(o)
  if not tall then
    return true
  end
  local dx, dz, v
  if still then
    local qx, qy, qz, qw = game.world_rotation(o)
    local ahead_x, _, ahead_z = turned(qx, qy, qz, qw, 0, 0, -1)
    dx, dz = Moves.flat(ahead_x, ahead_z)
  else
    dx, dz, v = Moves.flat(vx, vz)
  end
  local size = tall / 1.8
  local least = max((read("vault_least") or Moves.settings.vault_least) * size,
    game.setting(o, "step_height", WALK) or 0.3)
  local reach = wide + (if still then 0.15 * size else 0.42 * v + 0.05)
  local x, y, z = game.world_position_xyz(o)
  local hit = game.cast_ray(x, y - foot + least + 0.05 * size, z, dx * reach, 0, dz * reach, { o })
  return hit ~= nil and usable(hit, "vault")
end

-- Notes what its player presses on a step between its turns, for the next
-- one that is its turn.
local function between(o)
  local missing, read = game.kept(MISSING), reader(o)
  local presses = 0
  local function note(name, action)
    if action and not lacks(missing, action) then
      local ok, now = pcall(game.pressed, o, action)
      if ok and now then
        presses = bit32.bor(presses, PRESSES[name])
      end
    end
  end
  note("jump", game.setting(o, "jump", WALK))
  note("slide", game.setting(o, "crouch", WALK))
  note("slide", read("slide_key"))
  note("grapple", read("grapple_key") or "grapple")
  note("dash", read("dash_key") or "dash")
  if presses > 0 then
    game.set(o, OF.ask, bit32.bor(game.get(o, OF.ask), presses))
  end
end

-- What the controls of its player ask for, all but the way they push it.
local function pressed(o, read, missing, want)
  local function on(move)
    local v = read(move)
    return if v == nil then Moves.settings[move] else v
  end
  local asks = game.get(o, OF.ask)
  local waited = asks % ASK
  if waited > 0 then
    game.set(o, OF.ask, asks - waited)
  end
  local function waits(name)
    return waited > 0 and bit32.btest(waited, PRESSES[name])
  end
  local _, jump = down(o, game.setting(o, "jump", WALK), missing, want)
  want.jump = jump or waits("jump")
  if on("slide") then
    local held, now = false, false
    local own = read("slide_key")
    if own then
      held, now = down(o, own, missing, want)
    end
    local low_held, low = down(o, game.setting(o, "crouch", WALK), missing, want)
    if game.setting(o, "crouch_mode", WALK) == "toggle" then
      low_held = low or (carries(o, CROUCH.component) and game.get(o, CROUCH.on))
    end
    want.slide, want.slide_held = now or low or waits("slide"), held or low_held
  end
  if on("grapple") then
    want.grapple_held, want.grapple = down(o, read("grapple_key") or "grapple", missing, want)
    want.grapple = want.grapple or waits("grapple")
  end
  if on("dash") then
    local _, dash = down(o, read("dash_key") or "dash", missing, want)
    want.dash = dash or waits("dash")
  end
end

-- How fast it runs, or walks when it has no run, as slowed as it is.
local function run_of(o, player, missing, want)
  local pace = "walk_speed"
  if player then
    local _, _, runs = down(o, game.setting(o, "run", WALK), missing, want)
    pace = if runs then "run_speed" else pace
  end
  local run = game.setting(o, pace, WALK) or 5
  if not lacks(missing, STATUS.component) then
    local ok, has = pcall(game.has, o, STATUS.component)
    if not ok then
      list_missing(STATUS.component)
      want.missed = true
    elseif has then
      run *= game.get(o, STATUS.pace) / 100
    end
  end
  return run
end

-- What few steps ask of its body, read from its own walking when one does.
local Body = {}
Body.__index = function(b, key)
  local o, v = b.o, nil
  if key == "low" then
    -- How tall it is at its lowest.
    v = b.tall
    if game.setting(o, "crouch_lowers", WALK) then
      local height = game.setting(o, "crouch_height", WALK) or 0
      v = if height > 0 then min(height, b.tall) else b.tall * 0.6
    end
  elseif key == "step" then
    v = game.setting(o, "step_height", WALK) or 0.3
  elseif key == "climbs" then
    v = game.setting(o, "climb", WALK) == true
  elseif key == "falls" then
    v = game.setting(o, "fall_gravity", WALK) or 1
  elseif key == "spare" then
    v = game.setting(o, "air_jumps", WALK) or 0
    if v > 0 and carries(o, AIR_JUMPS.component) then
      v -= game.get(o, AIR_JUMPS.used)
    end
  end
  b[key] = v
  return v
end

-- What the number of each of the rules' moves is called in its event's data.
local SAYS = {
  slide = "speed", slide_jump = "speed", vault = "height", perfect_vault = "speed",
  wall_run = "side", wall_climb = "height", wall_jump = "push", zipline = "line",
  line_jump = "speed", grapple = "length", rail = "speed", roll = "fell",
  dash = "speed", air_jump = "up", chain = "count",
}

-- The rules are worked out 60 times a second at most, each character on a
-- tick of its own, so a match of players costs a quick game no more than a
-- slow one. Between, a character goes on as it was last sent.
local function go_on(o, doing)
  if doing == 0 then
    return
  end
  local vx, vy, vz = game.velocity_xyz(o)
  local name = NAMES[doing + 1]
  local x, z = vx, vz
  if name ~= "carry" then
    x, z = game.get(o, OF.way)
  end
  local faces = x * x + z * z > 1e-6 and game.setting(o, "facing", WALK) ~= "look"
  game.move_character(o, vx, vy, vz, if faces then x else nil, if faces then z else nil, LOW[name] == true)
end

function Parkour.tick(o, dt)
  local doing, asks = game.get(o, OF.doing), game.get(o, OF.ask)
  local ask, waits = asks // ASK, asks % ASK
  local player = game.player(o)
  -- Whether it is somebody's to steer, a player's or a script's.
  local led = player ~= nil or waits == DRIVEN
  local every = max(1, floor(1 / (60 * dt) + 0.5))
  -- Players take turns by their number, so a full match shares its steps
  -- out evenly.
  local own, both = player or own_number(o), every
  if not led and ask == 0 and doing == 0 then
    -- Nobody steers it: with no move under way, every third turn will do.
    every *= 3
  end
  if ask == 0 and (game.tick() + own) % every ~= 0 then
    if player then
      between(o)
    end
    go_on(o, doing)
    return
  end
  local state = game.walker_state(o)
  if not state then
    if game.tick() <= every then
      game.log(`Parkour: {game.kind(o)} has no Character movement, so it has nothing to move. Add it, or use a runner on the character instead.`)
    end
    return
  end
  -- These moves are for level ground. Where everything falls towards a point,
  -- as round a planet, it walks as it would without them.
  if ask == HELD_OFF or ask == ASKS.stop or BUSY[state] or game.gravity_towards() then
    put(o, OF.ask, asks, (if ask == ASKS.stop then 0 else ASK * ask) + (if player then 0 else waits))
    if doing ~= 0 then
      -- It ends as any move does, so its pose goes on its way out.
      local mind = game.get(o, OF.mind)
      local s, was = recall(o, doing, mind)
      Moves.stop(s, game.time())
      s.asked, s.style = false, s.style % 16
      remember(o, s, was, mind)
      if doing > 1 then
        game.emit_with("parkour_ended", { move = NAMES[doing + 1] }, o)
      end
    end
    return
  end

  local grounded = game.get(o, CHARACTER.grounded)
  local vx, vy, vz = game.velocity_xyz(o)
  local still = vx * vx + vz * vz < 0.01
  local now = game.time()
  -- On its feet with nothing under way: such a step is left out unless its
  -- player asks for something or it is time to look ahead again.
  local calm = doing == 0 and grounded and ask == 0 and game.get(o, OF.air) == 0
  if calm and game.get(o, OF.chain) > 0 then
    -- A chain waits on its feet until its time is up.
    local _, flowed_at = game.get(o, OF.times)
    calm = now - flowed_at <= reader(o)("flow_time")
  elseif calm then
    calm = game.get(o, OF.flow) == 0
  end
  -- Nobody steers it, and it is on its feet with nothing under way.
  local alone = calm and not led
  local close = if alone then waits else 0
  if still and not led and (if calm then close == 0 or close > ENOUGH
    else doing == 0 and ask == 0 and not grounded and abs(vy) < 0.05) then
    -- One that nothing moves stands where it was put, on the ground or not.
    return
  elseif alone and not still and (close == 0 or close > ENOUGH) then
    close = GOING
    game.set(o, OF.ask, GOING)
  end

  local mind = game.get(o, OF.mind)
  local missing = game.kept(MISSING)
  if missing and game.tick() % 150 < every then
    -- The oldest is asked for again: a maker may add one as the game runs.
    local rest = string.match(missing, "^|[^|]*(|.+)$")
    game.keep(MISSING, rest)
  end
  local read = reader(o)
  local want = { looks = true }
  if player then
    pressed(o, read, missing, want)
  end
  local quiet = ask == 0 and not (want.jump or want.slide or want.grapple or want.dash)
  local share = max(1, floor(120 * dt + 0.5))
  dt *= every
  local idle = calm and quiet
  if idle then
    local _, seen_at = game.get(o, OF.early)
    if (still and led) or Moves.rests(mind // SEEN % 4, seen_at, now) then
      return
    end
  end
  -- What those with a move under way will still take of this step.
  local due = 0
  if led or ask > 0 then
    -- It takes what its step needs.
  elseif doing > 0 then
    takes(RUN, ALWAYS)
    under_way(both, true)
  else
    local new = close < CLOSE and not Moves.sees(mind // SEEN % 4)
    if new and not crowd_turn(own, every, if calm then 2 * share else share) then
      return
    end
    local moving, more = under_way(both)
    due = more * RUN
    if new then
      if not takes(if calm then GLANCE else RUN, CROWD_ROOM * share - due) then
        return
      elseif calm then
        -- A proper look is for its next turn.
        put(o, OF.ask, close,
          if glance(o, read, vx, vz, still) then CLOSE elseif still then 0 else GOING)
        return
      end
    end
    if moving >= AT_ONCE then
      return
    end
  end
  local plane = game.setting(o, "plane", WALK) or "free"
  if player then
    want.x, want.z = pushed(o, plane)
    if idle and want.x * want.x + want.z * want.z <= 0.09 then
      return
    end
  else
    want.alone = true
    if led then
      -- On the way it faces, though a wall may have stopped it.
      local qx, qy, qz, qw = game.world_rotation(o)
      local ahead_x, _, ahead_z = turned(qx, qy, qz, qw, 0, 0, -1)
      want.x, want.z = Moves.flat(ahead_x, ahead_z)
    elseif still then
      want.x, want.z = 0, 0
    else
      -- It goes on the way it is going.
      want.x, want.z = Moves.flat(vx, vz)
    end
  end
  if ask > 0 then
    want.slide = want.slide or ask == ASKS.slide
    want.grapple = want.grapple or ask == ASKS.grapple
    want.dash = want.dash or ask == ASKS.dash
    want.jump = want.jump or ask == ASKS.jump
    game.set(o, OF.ask, if player then 0 else waits)
  end

  local s, was = recall(o, doing, mind, want.grapple or want.dash or doing == NUMBER.grapple)
  if ask > 0 then
    s.asked = true
  end
  if s.asked or not player then
    want.slide_held, want.grapple_held = true, true
  end
  want.early = now - s.early
  if want.jump and player then
    s.early = now
  end
  if ON_LINE[s.doing] and not follow_line(s) then
    Moves.stop(s, now)
  end

  local x, y, z = game.world_position_xyz(o)
  local tall, wide, foot, new = fit_of(o, x, y, z)
  if new then
    return
  end
  if want.dash or want.grapple or (still and alone) then
    -- These go the way it faces when its player pushes it no way, and so
    -- does one that a wall has stopped.
    local qx, qy, qz, qw = game.world_rotation(o)
    local ahead_x, _, ahead_z = turned(qx, qy, qz, qw, 0, 0, -1)
    want.face_x, want.face_z = Moves.flat(ahead_x, ahead_z)
    if still and alone then
      want.x, want.z = want.face_x, want.face_z
    end
  end
  local b = setmetatable({
    x = x, y = y - foot, z = z, vx = vx, vy = vy, vz = vz,
    grounded = grounded, tall = tall, wide = wide, o = o,
  }, Body)
  local _, pull = game.gravity()
  local tuned = Moves.tuned(read, {
    tall = tall, run = run_of(o, player, missing, want),
    jump = game.setting(o, "jump_height", WALK) or 1.2, gravity = abs(pull),
  })
  local world = setmetatable({
    mine = { o }, body = b, want = want, player = player, plane = plane,
    read = read, wide = wide, size = tuned.size, share = share, looked = 0,
    due = due,
  }, World)

  if want.missed and quiet and not (grounded and s.air > 0) then
    -- Finding that out took as long as a look round, so it looks next step,
    -- unless it has just landed: a slide or a roll starts then or never.
    want.looks = false
  end
  local go, told = Moves.step(s, b, want, world, tuned, now, dt)
  if doing == 0 and not led and s.doing ~= "none" then
    under_way(both, true)
  end
  if alone then
    -- Whether it goes on looking at what is ahead of it.
    local looked = world.looked > 0
    put(o, OF.ask, close,
      if go or (looked and not Moves.sees(s.seen)) then (if still then 0 else GOING)
      elseif looked then min(max(close, GOING) + 1, ENOUGH + 1)
      else max(close, CLOSE))
  end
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
        if carries(o, AIR_JUMPS.component) then
          game.set(o, AIR_JUMPS.used, game.get(o, AIR_JUMPS.used) + 1)
        end
      elseif what.name == "slide_jump" and game.setting(o, "crouch_mode", WALK) == "toggle"
        and carries(o, CROUCH.component) then
        -- It jumps up out of the crouch its slide began with.
        game.set(o, CROUCH.on, false)
      end
      game.emit_with(`parkour_{what.name}`, { [SAYS[what.name] or "value"] = what.value }, o)
    end
  end
  remember(o, s, was, mind)
end

-- For other scripts -----------------------------------------------------

-- Asks a character for a move on its next step: "slide", "grapple",
-- "dash", "jump" (off a wall or a line, or over what is ahead) or "stop".
function Parkour.ask(o, what)
  local number = ASKS[what]
  assert(number, `Parkour.ask takes slide, grapple, dash, jump or stop, not {tostring(what)}`)
  local asks = game.get(o, OF.ask)
  if asks // ASK ~= HELD_OFF then
    game.set(o, OF.ask, ASK * number + asks % ASK)
  end
end

-- Has one that nobody plays do its moves as one with a player would, while
-- `driven`: it looks round as often, and it pushes on the way it faces, so
-- it goes on up a wall that has stopped it. Dearer than one of a crowd, so
-- for a rival, a partner or a trainer.
function Parkour.drive(o, driven)
  if not game.player(o) then
    local asks = game.get(o, OF.ask)
    put(o, OF.ask, asks, asks - asks % ASK + (if driven then DRIVEN else 0))
  end
end

-- Keeps a character from any parkour while `held`, as in a cutscene.
function Parkour.hold(o, held)
  game.set(o, OF.ask, (if held then ASK * HELD_OFF else 0) + game.get(o, OF.ask) % ASK)
end

-- Whether a character is held off its parkour.
function Parkour.held(o)
  return game.get(o, OF.ask) // ASK == HELD_OFF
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
  local x, y, z = game.world_position_xyz(o)
  if not tall then
    if not Parkour.free(o) then
      return nil
    end
    tall, wide, foot = fit_of(o, x, y, z)
  end
  if game.time() < game.get(o, OF.rests) or Parkour.held(o) then
    return nil
  end
  local tuned, read = Parkour.tuned(o, tall)
  if not tuned.grapple then
    return nil
  end
  local plane = game.setting(o, "plane", WALK) or "free"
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

-- How far out a board sets off from to find an end of something, and how wide
-- it is: from further out when it is inside it already.
local OUT, BOARD = { 6, 40, 300 }, { 12, 80, 80 }

-- What is found of a kind of object of one size, to run a line along, is
-- kept under.
local function line_key(o, size)
  local kind, sizes = game.kind(o), 0
  for i = 1, 3 do
    sizes = (sizes * 100003 + floor(min(abs(size[i]), 1e6) * 1000 + 0.5)) % 4294967296
  end
  return `parkour.l.{string.sub(kind, 1, 13)}{string.sub(kind, -13)}{#kind}:{string.format("%x", sizes)}`
end

-- How far an object's shapes reach from its place along its own x, y and z,
-- each way on and then back, or false when it has none to meet. A flat board
-- is brought in from outside, one for each step, which is all that a step
-- has room for: nil until every side has had its own. `kept` is what has
-- been found so far, and how far out the next board sets off from.
local function extents(o, x, y, z, key, kept)
  local found = {}
  for n in string.gmatch(kept, "%S+") do
    found[#found + 1] = tonumber(n)
  end
  local out = table.remove(found)
  if #found == 6 then
    return found
  elseif game.tick() % 4 > 1 or not Parkour.learns(LOOK) then
    -- Half of all steps are left for measuring characters on.
    return nil
  end
  local axis, sign = #found // 2 + 1, if #found % 2 == 0 then 1 else -1
  local qx, qy, qz, qw = game.world_rotation(o)
  local way, board, far = { 0, 0, 0 }, { BOARD[out], BOARD[out], BOARD[out] }, OUT[out]
  way[axis], board[axis] = sign, 0.02
  local ux, uy, uz = turned(qx, qy, qz, qw, way[1], way[2], way[3])
  local hit, _, _, _, _, _, _, at = game.cast_shape(
    11, nil, x + ux * far, y + uy * far, z + uz * far, qx, qy, qz, qw,
    board[1], board[2], board[3], -ux * 2 * far, -uy * 2 * far, -uz * 2 * far, { o }
  )
  if not hit and #found == 0 then
    game.keep(key, nil)
    return false
  elseif hit and at < 0.001 and out < #OUT then
    out += 1
  else
    found[#found + 1] = if hit then far - at - 0.01 else 0
    out = 1
  end
  local text = {}
  for i, n in found do
    text[i] = string.format("%.4f", n)
  end
  text[#text + 1] = tostring(out)
  game.keep(key, table.concat(text, " "))
  return nil
end

-- What a line is on: which of its own ways it runs along, half how far, where
-- the middle of it is from its place, and whether it has shapes to meet. One
-- of the built-in shapes is as big as its size says. A model's size is only
-- how much it is scaled by, so it is measured. Nil until that is done.
local function lies(o, own, x, y, z, size)
  local axis = own
  if not axis then
    axis = 1
    for i = 2, 3 do
      if size[i] > size[axis] then
        axis = i
      end
    end
  end
  local half = size[axis] * 0.5
  local key = line_key(o, size)
  local kept = game.kept(key)
  if not kept then
    if own or size[1] ~= size[2] or size[2] ~= size[3] then
      local way = { 0, 0, 0 }
      way[axis] = size[axis] * 4 + 1
      local qx, qy, qz, qw = game.world_rotation(o)
      local ux, uy, uz = turned(qx, qy, qz, qw, way[1], way[2], way[3])
      local hit, _, _, _, _, _, _, at = game.cast_ray(x + ux, y + uy, z + uz, -ux, -uy, -uz, { o }, true)
      if hit and abs(way[axis] - at - half) < 0.01 * size[axis] then
        return axis, half, 0, 0, 0, true
      end
    end
    game.keep(key, "1")
    return nil
  end
  local found = extents(o, x, y, z, key, kept)
  if found == nil then
    return nil
  elseif not found then
    return axis, half, 0, 0, 0, false
  end
  local long, mid = {}, {}
  for i = 1, 3 do
    local on, back = found[2 * i - 1], found[2 * i]
    long[i], mid[i] = on + back, (on - back) * 0.5
  end
  if not own then
    axis = if long[1] >= long[2] and long[1] >= long[3] then 1 elseif long[3] >= long[2] then 3 else 2
  end
  return axis, max(long[axis] * 0.5, 0.005), mid[1], mid[2], mid[3], true
end

-- Works out where a zipline's or a rail's ends are, when it is new or has
-- moved.
function Parkour.line_tick(o)
  local x, y, z = game.world_position_xyz(o)
  local qx, qy, qz, qw = game.world_rotation(o)
  local kind = if game.setting(o, "kind", LINE) == "rail" then 2 else 1
  local known = game.get(o, OF_LINE.kind)
  -- One that stands still has its settings read now and then, for a maker
  -- who changes them as the game runs.
  local lean = qx + 2 * qy + 4 * qz + 8 * qw
  local was_x, was_z = game.get(o, OF_LINE.place)
  local was_y, was_lean = game.get(o, OF_LINE.lean)
  local still = abs(x - was_x) + abs(y - was_y) + abs(z - was_z) + abs(lean - was_lean) < 1e-3
  if still and known ~= 0 and (game.tick() + o) % 30 ~= 0 then
    return
  elseif not still then
    game.set(o, OF_LINE.place, x, z)
    game.set(o, OF_LINE.lean, y, lean)
  end
  -- Which of its own ways it runs along, 3 more when nobody chose it.
  local own, axis = AXES[game.setting(o, "along", LINE)], game.get(o, OF_LINE.axis)
  local half, top = game.get(o, OF_LINE.fit)
  local mid_x, mid_y = game.get(o, OF_LINE.mid)
  local mid_z = game.get(o, OF_LINE.deep)
  if known ~= kind or (if own then axis ~= own else axis < 4) then
    if not Parkour.learns(GLANCE) then
      return
    end
    local size = { game.size(o) }
    local solid
    axis, half, mid_x, mid_y, mid_z, solid = lies(o, own, x, y, z, size)
    if not axis then
      return
    end
    -- How far its top is over the middle of it, for feet to go on.
    local mx, my, mz = turned(qx, qy, qz, qw, mid_x, mid_y, mid_z)
    local over = half + abs(mid_x) + abs(mid_y) + abs(mid_z) + size[1] + size[2] + size[3]
    local met, high
    if solid then
      local _
      met, _, high = game.cast_ray(x + mx, y + my + over, z + mz, 0, -2 * over, 0, { o }, true)
    end
    if met then
      top = high - y - my
    else
      top = math.huge
      for i = 1, 3 do
        if i ~= axis then
          top = min(top, size[i] * 0.5)
        end
      end
    end
    axis = if own then axis else axis + 3
    game.set(o, OF_LINE.axis, axis)
    game.set(o, OF_LINE.fit, half, top)
    game.set(o, OF_LINE.mid, mid_x, mid_y)
    game.set(o, OF_LINE.deep, mid_z)
    game.set(o, OF_LINE.kind, kind)
  end
  put(o, OF_LINE.speed, game.get(o, OF_LINE.speed), game.setting(o, "speed", LINE) or 0)
  put(o, OF_LINE.one_way, game.get(o, OF_LINE.one_way), game.setting(o, "one_way", LINE) == true)
  local long = game.setting(o, "length", LINE) or 0
  if long > 0 then
    half = long * 0.5
  end
  local up = (game.setting(o, "lift", LINE) or 0) + (if kind == 2 then top else 0)
  local way = { 0, 0, 0 }
  way[(axis - 1) % 3 + 1] = half
  local ux, uy, uz = turned(qx, qy, qz, qw, way[1], way[2], way[3])
  local mx, my, mz = turned(qx, qy, qz, qw, mid_x, mid_y, mid_z)
  mx, my, mz = x + mx, y + my + up, z + mz
  local ax, ay, az, bx, by, bz = ends(o)
  put2(o, OF_LINE.from, ax, az, mx - ux, mz - uz)
  put2(o, OF_LINE.to, bx, bz, mx + ux, mz + uz)
  put2(o, OF_LINE.high, ay, by, my - uy, my + uy)
  local reach = half + abs(up) + abs(mid_x) + abs(mid_y) + abs(mid_z)
  if reach > (tonumber(game.kept("parkour.longest")) or 0) then
    -- Kept as text, which is far quicker to read back than a number.
    game.keep("parkour.longest", tostring(math.ceil(reach)))
  end
end

return Parkour
