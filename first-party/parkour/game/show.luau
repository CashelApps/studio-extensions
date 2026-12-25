-- How a character's parkour looks and sounds. `Show.tick` and `Show.heard`
-- run with the game: they play sounds and clips, throw dust and sparks and
-- shake the camera. `Show.draw` runs once a drawn frame, in the show box,
-- and lays each move's pose over the character's bones, with its rope, its
-- zipline handle, the mark on what its rope can reach and the air that
-- streaks past it. Nothing here changes what the game's rules see, so a
-- game plays the same with it, without it or with one's own look instead.

local Moves = require(game.ReplicatedStorage["cashel-parkour-moves"])
local Parkour = require(game.ReplicatedStorage["cashel-parkour-engine"])
local Poses = require(game.ReplicatedStorage["cashel-parkour-poses"])
local OF = Parkour.OF

local Show = {}

local LOOKS = "cashel.parkour.looks"
Show.LOOKS = LOOKS
-- What its looks keep, by name, for the same reason as the engine's: a game
-- may have runners and none of their looks.
local KEPT = {}
for _, key in { "feet", "size", "free", "bones", "flight", "flown", "look" } do
  KEPT[key] = `parkour_looks.{key}`
end
local GROUNDED = Parkour.CHARACTER.grounded

local abs, min, max, floor = math.abs, math.min, math.max, math.floor
local sin, cos, sqrt, atan2 = math.sin, math.cos, math.sqrt, math.atan2
local TAU = math.pi * 2
local clamp, turned = Moves.clamp, Parkour.turned
local rot, arc = Poses.rot, Poses.arc
local smooth = Poses.smooth
local NAMES = Moves.names

-- Most characters posed in one frame, and most ropes and handles drawn.
local MOST_POSED = 14
-- Seconds a pose takes to come in and to go.
local COMES, GOES = 0.12, 0.18
-- Seconds each move's way out of it takes, and the share of them that shows
-- in full before the character's own clip comes back.
local OUT = { slide = 0.36, vault = 0.24, roll = 0.26, dash = 0.16, land = 0.12 }
local FULL = { slide = 0.5, vault = 0.3, roll = 0.4 }
-- What it does in the air between its moves, and as it comes down, by the
-- number `parkour_looks.flight` keeps, and how long each goes on. `gone` is
-- the last of any of them, as it fades from a character held off its parkour.
local FLIGHT = { "leap", "wall_jump", "flip", "back_flip", "land", "gone" }
local LEAP, KICK, FLIP, LAND, GONE = 1, 2, 3, 5, 6
local LEADS, FROM, WISH = 8, 16, 128
local KICKS, LANDS = 0.3, 0.38
-- And how long `gone` is kept: until the way out of any move is over, so that
-- none of one it leapt out of shows again after it.
local LINGERS = max(GOES, OUT.slide)

-- Its skeleton ------------------------------------------------------------

local LIFTS = { 0.001, 0.01, 0.1, 1, 10, 100, 1000 }

-- The bones a pose moves, by place, or nil for a model it can't pose.
local function bones_in(o)
  local places = {}
  for i, name in Poses.bones do
    places[i] = game.bone(o, name) or -1
  end
  if places[1] < 0 or (places[4] < 0 and places[10] < 0) then
    return nil
  end
  if places[2] < 0 then
    -- No bone called its spine: its chest, else what holds its arm.
    local chest = game.bone(o, "chest") or game.bone(o, "upperChest")
    if not chest and places[4] >= 0 then
      local at = places[4]
      for _ = 1, 8 do
        local _, held = game.bone(o, at)
        if not held or held == places[1] then
          break
        end
        at = held
        chest = held
      end
    end
    places[2] = chest or -1
  end
  if places[16] < 0 then
    places[16] = game.bone(o, "upperChest") or -1
  end
  for i = 16, #Poses.bones do
    -- One bone does one part's work.
    for j = 1, 15 do
      if places[i] == places[j] then
        places[i] = -1
      end
    end
  end
  return places
end

-- Where its leg is from its hips, in the hips' own space.
local function from_hips(o, hips, leg)
  local hx, hy, hz, qx, qy, qz, qw = game.bone_world(o, hips)
  local x, y, z = game.bone_world(o, leg)
  if not (hx and x) then
    return nil
  end
  return rot(-qx, -qy, -qz, qw, x - hx, y - hy, z - hz)
end

-- Learns a model's skeleton, and answers with how long a metre of its bones
-- is, -1 for one it can't pose, or nil until it knows. A pose moves its
-- hips, and a bone's own metre is whatever its model was made in, so one leg
-- is moved by next to nothing and measured: a few steps, the first time one
-- of its kind is seen. What it has so far is kept as text, which is far
-- quicker to read back than a table.
local function learn(o)
  local key = Parkour.key("bone", o)
  local know = game.kept(key)
  if know and not string.find(know, " ", 1, true) then
    return tonumber(know)
  elseif not Parkour.learns(if know then 3 else 5) then
    return nil
  end
  if not know then
    -- A leg, or an arm when it has none.
    local hips = game.bone(o, Poses.bones[1])
    local leg = game.bone(o, Poses.bones[10]) or game.bone(o, Poses.bones[4])
    if not (hips and leg) then
      game.keep(key, "-1")
      return -1
    end
    local rx, ry, rz = from_hips(o, hips, leg)
    if not rx then
      return nil
    end
    local _, _, _, mx, my, mz, tx, ty, tz = game.bone(o, leg)
    if mx ~= 0 or my ~= 0 or mz ~= 0 or tx ~= 0 or ty ~= 0 or tz ~= 0 then
      -- The game turns this bone itself: left alone.
      local _, sy = game.size(o)
      game.keep(key, tostring(sy))
      return sy
    end
    game.keep(key, string.format("%d %d %d %d %.6f %.6f %.6f", o, 1, hips, leg, rx, ry, rz))
    game.set_bone(o, leg, 0, LIFTS[1], 0, 0, 0, 0, 1)
    return nil
  end
  local by, step, hips, leg, x, y, z = string.match(know, "(%S+) (%S+) (%S+) (%S+) (%S+) (%S+) (%S+)")
  by, step, hips, leg = tonumber(by), tonumber(step), tonumber(hips), tonumber(leg)
  if by ~= o then
    if not game.exists(by) then
      game.keep(key, nil)
    end
    return nil
  end
  local rx, ry, rz = from_hips(o, hips, leg)
  if not rx then
    return nil
  end
  local far = sqrt((rx - tonumber(x)) ^ 2 + (ry - tonumber(y)) ^ 2 + (rz - tonumber(z)) ^ 2)
  if far > 0.004 or step == #LIFTS then
    game.set_bone(o, leg, 0, 0, 0, 0, 0, 0, 1)
    local scale = max(far / LIFTS[step], 1e-5)
    game.keep(key, string.format("%.8g", scale))
    return scale
  end
  game.keep(key, string.format("%d %d %d %d %s %s %s", o, step + 1, hips, leg, x, y, z))
  game.set_bone(o, leg, 0, LIFTS[step + 1], 0, 0, 0, 0, 1)
  return nil
end

-- Its own clips -------------------------------------------------------------

-- The clip its model plays for a move: as `clips` maps it, else the one
-- with the move's own name.
local function clip_for(o, move)
  local text = game.setting(o, "clips", LOOKS)
  if text and text ~= "" then
    for name, clip in string.gmatch(text, "([%w_]+)%s*=%s*([^,;]+)") do
      if name == move then
        clip = string.match(clip, "^(.-)%s*$")
        return string.sub(clip, 1, 32)
      end
    end
  end
  return nil
end

-- Dust, sparks and sounds ---------------------------------------------------

-- Throws `count` particles from the emitter object its looks name, moved to
-- the place first and turned the way the character goes. Copies of that
-- object share the work, and one that has thrown this step is left there.
local function puff(o, which, x, y, z, count)
  local id = game.setting(o, which, LOOKS)
  if not id then
    return
  end
  local list = game.find_all(id)
  if #list == 0 then
    return
  end
  local e = list[o % #list + 1]
  local key, now = `parkour.puff.{e}`, tostring(game.tick())
  if game.kept(key) == now or game.emitter(e) == nil then
    return
  end
  game.keep(key, now)
  game.set_world_position_xyz(e, x, y, z)
  game.set_world_rotation(e, game.world_rotation(o))
  game.emit_particles(e, count)
end

local LOOPS = { slide = true, zipline = true, rail = true }
local ON_AND_ON = { slide = true, zipline = true, rail = true, grapple = true, wall_run = true, wall_climb = true }
local SOUNDS = {
  slide = "slide_sound", vault = "vault_sound", wall_run = "wall_sound", wall_climb = "wall_sound",
  wall_jump = "jump_sound", slide_jump = "jump_sound", line_jump = "jump_sound", air_jump = "jump_sound",
  zipline = "zipline_sound", grapple = "grapple_sound", rail = "rail_sound", roll = "roll_sound",
  dash = "dash_sound",
}
local LOOP = "parkour loop"

local function sound(o, name, asset, loops)
  local volume = game.setting(o, "volume", LOOKS) or 0.8
  if volume <= 0 then
    return
  end
  game.set_sound(name, 10, o, nil, nil, asset)
  game.set_sound(name, 5, o, volume)
  game.set_sound(name, 7, o, if loops then 1 else 0)
  game.set_sound(name, 9, o, 4, 45)
  game.set_sound(name, 1, o)
end

local function shake(o, share, seconds)
  local player = game.player(o)
  local much = (game.setting(o, "shake", LOOKS) or 0) * share
  if player and much > 0 then
    game.shake_camera(player, min(much, 1), seconds)
  end
end

-- How big its body is, as `note` below last left it, or nil.
local function fitted(o)
  local foot, sized = game.get(o, KEPT.feet)
  if sized == 0 then
    return nil
  end
  local tall, wide = game.get(o, KEPT.size)
  return tall, wide, foot
end

local function soles(o)
  local x, y, z = game.world_position_xyz(o)
  local tall, wide, foot = fitted(o)
  return x, y - (foot or 0), z, tall or 1.8, wide or 0.35
end

-- Through the air ---------------------------------------------------------

-- How it goes through the air from now on: which of `FLIGHT`, which of them
-- it comes from, which leg leads, and whether it would turn over.
local function begin(o, kind, from, lead, now, fell, wish)
  game.set(o, KEPT.flight, kind + LEADS * lead + FROM * from + (if wish then WISH else 0))
  game.set(o, KEPT.flown, now, fell)
end

-- The leg ahead as it leaves the ground, which leads: 0 its left, 1 its right.
-- Where its feet are is dear to ask, so only the player of a game on their own
-- does: others leap off one leg and then the other.
local function lead_of(o, now)
  local left, right = game.bone(o, Poses.bones[12]), game.bone(o, Poses.bones[15])
  if left and right and game.player(o) and not game.Players:GetPlayerByUserId(2).Character then
    local ax, _, az = game.bone_world(o, left)
    local bx, _, bz = game.bone_world(o, right)
    if ax and bx then
      local vx, _, vz = game.velocity_xyz(o)
      return if (bx - ax) * vx + (bz - az) * vz > 0 then 1 else 0
    end
  end
  return floor(now * 3) % 2
end

-- Whether it is in the air long enough to come right round.
local function room(o)
  local _, vy = game.velocity_xyz(o)
  local _, pull = game.gravity()
  local x, y, z, tall = soles(o)
  pull = max(abs(pull), 0.1)
  local met, _, _, _, _, _, _, below = game.cast_ray(x, y + 0.3 * tall, z, 0, -8 * tall, 0, { o })
  local drop = if met then max(0, below - 0.3 * tall) else 8 * tall
  local up = max(vy, 0)
  local down = pull * (game.setting(o, "fall_gravity", Parkour.WALK) or 1)
  return up / pull + sqrt(2 * (up * up / (2 * pull) + drop) / down) > 1.25 * Poses.flip_time
end

-- Follows it off the ground and back down between its moves.
local function fly(o, doing, now)
  local kept = game.get(o, KEPT.flight)
  if kept == 0 and doing >= 2 then
    return
  end
  local grounded = game.get(o, GROUNDED)
  if kept == 0 and (grounded or game.get(o, KEPT.bones) <= 0
    or game.setting(o, "leaps", LOOKS) == false) then
    return
  end
  local kind, lead, from = kept % LEADS, kept // LEADS % 2, kept // FROM % 8
  local since, fell = game.get(o, KEPT.flown)
  if doing >= 2 then
    -- Kept until the move's own pose has come in over it.
    if now - max(since, (game.get(o, OF.times))) > 2 * COMES then
      game.set(o, KEPT.flight, 0)
    end
    return
  elseif kind == GONE then
    if now - since > LINGERS then
      game.set(o, KEPT.flight, 0)
    end
    return
  elseif Parkour.held(o) then
    -- A cutscene or a move of the game's own has it, and shows it its own
    -- way: nothing begins here, and what it was in goes once it has come all
    -- the way in, with when it began in place of how fast it fell.
    if kind == LAND then
      if now - since > LANDS then
        game.set(o, KEPT.flight, 0)
      end
    elseif kind > 0 and now - since >= COMES then
      begin(o, GONE, kind, lead, now, since)
    end
    return
  elseif grounded then
    if kind ~= LAND then
      begin(o, LAND, kind, lead, now, fell)
    elseif now - since > LANDS then
      game.set(o, KEPT.flight, 0)
    end
    return
  end
  local _, vy = game.velocity_xyz(o)
  -- In twos, so that a fall is a few changes and not one a step.
  local falls = max(fell, 2 * floor(max(0, -vy) / 2))
  if kind == 0 or kind == LAND then
    -- A jump, or off an edge: a step down is neither.
    if vy > 1 or game.get(o, OF.air) > 0.1 then
      begin(o, LEAP, 0, lead_of(o, now), now, 0)
    end
  elseif kept >= WISH then
    if room(o) then
      begin(o, FLIP, kind, lead, now, 0)
    else
      game.set(o, KEPT.flight, kept - WISH)
    end
  elseif kind == KICK and now - since > KICKS or kind == FLIP and now - since > Poses.flip_time then
    begin(o, LEAP, kind, lead, now, falls)
  elseif falls ~= fell then
    game.set(o, KEPT.flown, since, falls)
  end
end

-- What it does in the air as it jumps out of a move, and how often in ten it
-- turns over when it only does so sometimes.
local OFF = {
  wall_jump = { KICK, 4 }, line_jump = { LEAP, 6 }, air_jump = { LEAP, 10 },
  slide_jump = { LEAP, 0 }, grapple = { LEAP, 6 },
}

local function take_off(o, what)
  local off = OFF[what]
  if not off or Parkour.held(o) or game.setting(o, "leaps", LOOKS) == false or game.setting(o, "poses", LOOKS) == false then
    return
  end
  local flips = game.setting(o, "flips", LOOKS) or "sometimes"
  local often = if flips == "never" then 0 elseif flips == "always" and off[2] > 0 then 10 else off[2]
  local now = game.time()
  -- The same leg does not lead twice running.
  local lead = 1 - game.get(o, KEPT.flight) // LEADS % 2
  begin(o, off[1], 0, lead, now, 0, (game.tick() * 7 + o) % 10 < often)
end

-- Hears what its parkour tells the game.
function Show.heard(o, event)
  local what = string.match(event, "^parkour_([%a_]+)$")
  if not what then
    return
  end
  take_off(o, what)
  if what == "ended" then
    local data = game.event_data()
    local move = data and data.move
    if move == "grapple" and not game.get(o, GROUNDED) then
      take_off(o, move)
    end
    local clip = clip_for(o, move)
    if clip and game.track(o, clip) then
      game.animate(o, clip, 2, 0.15)
    end
    if LOOPS[move] and game.sound(LOOP, o) ~= nil then
      game.set_sound(LOOP, 2, o)
    end
    return
  end
  if Poses.shapes[what] then
    local clip = clip_for(o, what)
    if clip then
      game.animate(o, clip, 1, 0.1)
      game.animate(o, clip, 5, if ON_AND_ON[what] then 1 else 0)
      -- Over its walking, as a move of its own.
      game.animate(o, clip, 7, 3)
    end
  end
  local asset = SOUNDS[what] and game.setting(o, SOUNDS[what], LOOKS)
  if asset then
    if LOOPS[what] then
      sound(o, LOOP, asset, true)
    else
      sound(o, `parkour {game.tick() % 3}`, asset, false)
    end
  end
  if what == "slide" or what == "roll" or what == "dash" then
    if game.get(o, GROUNDED) then
      local x, y, z = soles(o)
      puff(o, "dust", x, y + 0.05, z, if what == "slide" then 10 else 14)
    end
  end
  if what == "roll" then
    local data = game.event_data()
    local fell = data and data.fell or 8
    shake(o, clamp(fell / 16, 0.4, 1), 0.3)
  elseif what == "grapple" then
    shake(o, 0.35, 0.18)
  elseif what == "dash" then
    shake(o, 0.3, 0.15)
  end
end

-- Moves that keep its hands on something, or turn all of it over.
local FULL_HANDS = { zipline = true, grapple = true, vault = true, wall_climb = true, roll = true }
local AIMING = { component = "aiming", follow = "aiming.follow" }

-- A body turns its back towards where it looks, which would carry its hands
-- off what they hold. So it lets go of its look for such a move, and takes
-- it up again after, as far as it did before. `pace` is how many steps' worth
-- to do at once, for one that isn't asked every step.
local function steady(o, move, pace)
  local before = game.get(o, KEPT.look)
  if before < 0 and not FULL_HANDS[move] or not game.has(o, AIMING.component) then
    return
  end
  local follow = game.get(o, AIMING.follow)
  if FULL_HANDS[move] then
    if before < 0 then
      game.set(o, KEPT.look, follow)
    end
    if follow > 0 then
      game.set(o, AIMING.follow, max(0, follow - 25 * pace))
    end
  elseif follow < before then
    game.set(o, AIMING.follow, min(before, follow + 10 * pace))
  else
    game.set(o, KEPT.look, -1)
  end
end

local DUSTY = { slide = true, wall_run = true, wall_climb = true, rail = true }

local function goes(o)
  local vx, _, vz = game.velocity_xyz(o)
  return vx * vx + vz * vz > 0.01
end

-- Keeps on the character what its drawing needs and can't work out: the
-- show box reads the game, and nothing a script keeps.
local function note(o)
  local _, sy = game.size(o)
  local _, sized = game.get(o, KEPT.feet)
  if abs(sized - sy) > 0.002 * sy then
    local tall, wide, foot = Parkour.fitted(o)
    if tall then
      game.set(o, KEPT.size, tall, wide)
      game.set(o, KEPT.feet, foot, sy)
    end
  end
  local player = game.player(o)
  local free = player ~= nil and Parkour.free(o)
  if game.get(o, KEPT.free) ~= free then
    game.set(o, KEPT.free, free)
  end
  -- One that nobody plays has its bones learnt once it goes somewhere: a
  -- crowd that only stands about needs no poses.
  if game.get(o, KEPT.bones) == 0 and game.setting(o, "poses", LOOKS) ~= false
    and (player or goes(o)) then
    local scale = learn(o)
    if scale then
      game.set(o, KEPT.bones, scale)
    end
  end
end

function Show.tick(o, dt)
  local tick, player = game.tick(), game.player(o)
  local own = Parkour.own_number(o)
  local beat = (tick + own) % 4 == 0
  if not (player or beat or (tick + own) % 3 == 0) or not Parkour.runs(o) then
    return
  end
  local doing = game.get(o, OF.doing)
  if beat and (player or doing > 0 or (tick + own) % 32 == 0) then
    note(o)
  end
  -- On the steps between those it notes things on.
  if (tick + own) % 2 == 1 then
    fly(o, doing, game.time())
  end
  local move = NAMES[doing + 1]
  if player then
    steady(o, move, 1)
  elseif (tick + own) % 12 == 6 then
    -- A crowd does it on the one step of its round with nothing else to do.
    steady(o, move, 5)
  end
  if doing < 2 then
    return
  end
  if LOOPS[move] and beat and game.sound(LOOP, o) then
    -- Quicker, higher.
    local run = game.setting(o, "run_speed", Parkour.WALK) or 6
    game.set_sound(LOOP, 6, o, clamp(0.7 + 0.25 * game.get(o, OF.speed) / run, 0.6, 1.7))
  end
  if not DUSTY[move] or not (player or (tick + own) % 3 == 0) then
    return
  end
  local x, y, z, tall, wide = soles(o)
  if move == "slide" then
    if tick % 2 == 0 and game.get(o, GROUNDED) then
      puff(o, "dust", x, y + 0.05, z, 3)
    end
  elseif move == "rail" then
    puff(o, "sparks", x, y + 0.03, z, 3)
  else
    -- A foot on the wall, as the pose's step puts it there.
    local size = tall / 1.8
    local rate = 2 * (if move == "wall_run" then Show.wall_steps(o, size) else Poses.climb_rate)
    local now = game.time()
    if floor(now * rate) ~= floor((now - dt) * rate) then
      -- Which way the wall looks: up one it goes straight at it.
      local nx, nz = game.get(o, OF.from)
      if move == "wall_climb" then
        nx, nz = game.get(o, OF.way)
        nx, nz = -nx, -nz
      end
      puff(o, "dust", x - nx * wide, y + (if move == "wall_run" then 0.15 else 0.4) * size, z - nz * wide, 4)
    end
  end
end

-- Strides a second along a wall.
function Show.wall_steps(o, size)
  local run = game.setting(o, "run_speed", Parkour.WALK) or 6
  return max(run, 1) * 1.1 / (2.5 * size)
end

-- Drawing ---------------------------------------------------------------------

-- A number from 0 to 1 that looks picked at random, the same for the same n.
local function dice(n)
  local v = sin(n * 12.9898) * 43758.5453
  return v - floor(v)
end

-- A colour setting as three numbers from 0 to 1.
local function colour(o, key, r, g, b)
  local text = game.setting(o, key, LOOKS)
  local x, y, z = string.match(text or "", "^#(%x%x)(%x%x)(%x%x)")
  if not x then
    return r, g, b
  end
  return tonumber(x, 16) / 255, tonumber(y, 16) / 255, tonumber(z, 16) / 255
end

-- A rod from one place to another.
local function rod(ax, ay, az, bx, by, bz, thick, r, g, b)
  local dx, dy, dz = bx - ax, by - ay, bz - az
  local long = sqrt(dx * dx + dy * dy + dz * dz)
  if long < 0.005 then
    return
  end
  local qx, qy, qz, qw = arc(0, 1, 0, dx / long, dy / long, dz / long)
  game.show_piece("capsule", (ax + bx) / 2, (ay + by) / 2, (az + bz) / 2, qx, qy, qz, qw,
    thick, (long + thick) / 2, thick, r, g, b)
end

-- What it is doing as it is drawn, or nil when only its own clips show: the
-- `move` its body is in and its `age`, or how long it has `gone` for one it
-- is on its way out of; `before`, the same for what it came straight from,
-- and `k`, how far it has come from that; and `weight`, how much of it all
-- shows over its clips.
local function showing(o, now)
  local doing = game.get(o, OF.doing)
  local flight = game.get(o, KEPT.flight)
  local kind, lead = FLIGHT[flight % LEADS], flight // LEADS % 2
  local _, left_at = game.get(o, OF.rest)
  local gone = now - left_at
  local was = NAMES[game.get(o, OF.mind) % 16 + 1]
  local flown, fell = 0, 0
  if kind then
    flown, fell = game.get(o, KEPT.flown)
  end
  local foot = 1 - 2 * lead
  if kind == "gone" then
    if doing < 2 then
      local left = max(0, now - flown)
      return if left < GOES
        then { move = FLIGHT[flight // FROM % 8], age = max(0, now - fell), foot = foot, k = 1, weight = 1 - smooth(left / GOES) }
        else nil
    end
    kind = nil
  end
  if doing >= 2 then
    local age = max(0, now - (game.get(o, OF.times)))
    local come = smooth(age / COMES)
    local before
    if kind then
      before = { move = kind, age = max(0, now - flown), foot = foot, fell = fell }
    elseif Poses.shapes[was] then
      before = { move = was, gone = age }
    end
    return { move = NAMES[doing + 1], age = age, before = before,
      k = if before then come else 1, weight = if before then 1 else come }
  elseif kind then
    local age = max(0, now - flown)
    local lands = kind == "land"
    local come = smooth(age / (if lands then 0.06 else COMES))
    local from = FLIGHT[flight // FROM % 8]
    local before
    if from then
      before = { move = from, age = 1, foot = foot, fell = fell, falls = lands }
    elseif Poses.shapes[was] and left_at > flown - COMES then
      before = { move = was, gone = max(0, gone) }
    end
    local stays = if lands then 1 - smooth((age / LANDS - 0.4) / 0.6) else 1
    return { move = kind, age = age, foot = foot, fell = fell, before = before,
      k = if before then come else 1, weight = if before then stays else come * stays }
  end
  local out = OUT[was] or GOES
  if gone >= 0 and gone < out and Poses.shapes[was] then
    local full = FULL[was] or 0
    return { move = was, gone = gone, k = 1, weight = 1 - smooth((gone / out - full) / (1 - full)) }
  end
  return nil
end

-- How far up a line climbs the way a character faces it, and its ends.
local function lie(ax, ay, az, bx, by, bz, fx, fz)
  local ux, uy, uz, long = Moves.unit(bx - ax, by - ay, bz - az)
  local up = clamp(uy / max(sqrt(ux * ux + uz * uz), 0.1), -1.5, 1.5)
  return if ux * fx + uz * fz < 0 then -up else up, ux, uy, uz, long
end

-- The same for a move it has just left, as its pose fades. What the move
-- held is no longer kept: its place now has what the character sees ahead.
local function context_after(o, move, c, body, wx, wz)
  local size = c.size
  if move == "grapple" then
    -- The rope springs back along the way it pulled.
    local up = sqrt(max(0, 1 - wx * wx - wz * wz))
    local long = 8 * size
    c.hold = { x = body.x + wx * long, y = body.ground + 0.6 * body.tall + up * long, z = body.z + wz * long }
    c.line = atan2(up, sqrt(wx * wx + wz * wz))
  elseif move == "zipline" or move == "rail" then
    local line = game.get(o, OF.line)
    if line > 0 and game.exists(line) and pcall(Parkour.ends, line) then
      local ax, ay, az, bx, by, bz = Parkour.ends(line)
      c.line = lie(ax, ay, az, bx, by, bz, c.fx, c.fz)
    end
    if move == "zipline" then
      c.hold = { x = body.x, y = body.ground + 1.1 * body.tall, z = body.z }
    end
  end
  return c
end

-- What its pose is told: the measures, the way it goes and what it holds.
-- `p` is what `showing` said of the move.
local function context(o, p, now, body, bones)
  local move, gone = p.move, p.gone
  local x, y, z = body.x, body.y, body.z
  local rx, rz, fx, fz, ground, size = body.rx, body.rz, body.fx, body.fz, body.ground, body.size
  local vx, vy, vz = game.velocity_xyz(o)
  local mind = game.get(o, OF.mind)
  local ax, az = game.get(o, OF.from)
  local bx, bz = game.get(o, OF.to)
  local ay, by = game.get(o, OF.high)
  local wx, wz = game.get(o, OF.way)
  local leg, arm = Poses.lengths(bones)
  local c = {
    -- One on its way out has long come in.
    age = p.age or (if move == "dash" then 0.2 else 2) + gone, gone = gone, foot = p.foot, fell = p.fell,
    time = now, seed = o % 97, size = size, wide = body.wide,
    speed = sqrt(vx * vx + vz * vz), run = game.setting(o, "run_speed", Parkour.WALK) or 6,
    side = if mind // Parkour.SIDE % 2 == 1 then 1 else -1, style = mind // Parkour.STYLE, flow = game.get(o, OF.flow),
    leg = leg or 0.85 * size, arm = arm or 0.55 * size,
    rx = rx, rz = rz, fx = fx, fz = fz, vx = vx, vy = vy, vz = vz,
    ahead_speed = vx * fx + vz * fz, line = 0, up = 1, over = 1, lasts = Moves.roll_time,
    at = function(right, up, ahead)
      return x + rx * right + fx * ahead, ground + up, z + rz * right + fz * ahead
    end,
  }
  if p.falls then
    c.vy = -p.fell
  end
  if move == "slide" then
    -- The ground it lies along, from a little behind it to a little ahead.
    local reach = 0.45 * size
    local mine = { o }
    local _, _, front = game.cast_ray(x + fx * reach, ground + size, z + fz * reach, 0, -2 * size, 0, mine)
    local _, _, back = game.cast_ray(x - fx * reach, ground + size, z - fz * reach, 0, -2 * size, 0, mine)
    if front and back then
      c.line = clamp(atan2(front - back, 2 * reach), -0.8, 0.8)
    end
  elseif move == "wall_run" then
    c.steps = Show.wall_steps(o, size)
  elseif gone then
    return context_after(o, move, c, body, wx, wz)
  elseif move == "vault" then
    local size_up = max(ay - by, 0.05)
    local past = (x - ax) * wx + (z - az) * wz
    local clear = if bx >= 0 then bx + body.wide * 0.7 else body.wide + 0.2 * size
    c.over = clamp(past / clear, 0, 1)
    c.up = if c.over > 0 then 1 else clamp((ground - by) / size_up, 0, 1)
    c.hold = { x = ax + wx * 0.09 * size, y = ay, z = az + wz * 0.09 * size }
  elseif move == "grapple" then
    c.speed = sqrt(vx * vx + vy * vy + vz * vz)
    c.hold = { x = ax, y = ay, z = az }
    local dx, dz = ax - x, az - z
    c.line = atan2(ay - (ground + 0.6 * body.tall), sqrt(dx * dx + dz * dz))
  elseif move == "zipline" or move == "rail" then
    local ux, uy, uz, long
    c.line, ux, uy, uz, long = lie(ax, ay, az, bx, by, bz, fx, fz)
    if move == "zipline" then
      local hang = ground + body.tall * 1.12
      local along = clamp((x - ax) * ux + (hang - ay) * uy + (z - az) * uz, 0, long)
      c.on = { x = ax + ux * along, y = ay + uy * along, z = az + uz * along, ux = ux, uy = uy, uz = uz }
      c.hold = { x = c.on.x, y = c.on.y - 0.09 * size, z = c.on.z }
    end
  end
  return c
end

-- Its grapple's rope, thrown, then taut, then let go.
local function rope(o, c, hand, age, gone, size)
  local r, g, b = colour(o, "rope", 0.17, 0.18, 0.21)
  local thick = game.setting(o, "rope_width", LOOKS) or 0.03
  local h = c.hold
  local dx, dy, dz = h.x - hand[1], h.y - hand[2], h.z - hand[3]
  local far = sqrt(dx * dx + dy * dy + dz * dz)
  if gone then
    -- Drawn back in.
    local k = 1 - smooth(gone / 0.13)
    if k > 0 then
      rod(hand[1], hand[2], hand[3], hand[1] + dx * k, hand[2] + dy * k, hand[3] + dz * k, thick, r, g, b)
    end
    return
  end
  local throw = clamp(far / 140, 0.05, 0.16)
  local out = min(1, age / throw)
  local slack = 1 - smooth((age - throw) / 0.16)
  if slack <= 0 then
    rod(hand[1], hand[2], hand[3], h.x, h.y, h.z, thick, r, g, b)
  else
    -- Waves that run out along it and die away as it takes hold.
    local sx, sz = -dz, dx
    local s = sqrt(sx * sx + sz * sz)
    if s < 0.01 then
      sx, sz, s = c.rx, c.rz, 1
    end
    sx, sz = sx / s, sz / s
    local wide = min(0.05 * far, 0.7 * size) * slack
    local px, py, pz = hand[1], hand[2], hand[3]
    for i = 1, 12 do
      local k = i / 12
      local swing = wide * sin(k * TAU * 2 - age * 40) * sin(k * math.pi)
      local lift = 0.5 * wide * cos(k * TAU * 1.5 - age * 33) * sin(k * math.pi)
      local nx = hand[1] + dx * k * out + sx * swing
      local ny = hand[2] + dy * k * out + lift
      local nz = hand[3] + dz * k * out + sz * swing
      rod(px, py, pz, nx, ny, nz, thick, r, g, b)
      px, py, pz = nx, ny, nz
    end
  end
  local head = max(thick * 3.2, 0.08 * size)
  game.show_piece("sphere", hand[1] + dx * out, hand[2] + dy * out, hand[3] + dz * out, 0, 0, 0, 1,
    head, head, head, r * 0.8, g * 0.8, b * 0.8)
end

-- How far either side of its middle a hand takes the bar, and how far off
-- it a hand can be and still look as if it holds it, for a person's size.
local GRIP, SHORT = 0.13, 0.2

-- The bar it hangs from and the wheel on the line. One whose hands don't go
-- up to the bar hangs by a strap from each end of it to its shoulders, and
-- one whose arms are too short for it holds a loop hung from it by each hand.
local function handle(c, size, ends, arms)
  local at, h = c.on, c.hold
  local qx, qy, qz, qw = arc(1, 0, 0, c.rx, 0, c.rz)
  local wide = 0.4 * size
  game.show_piece("box", h.x, h.y, h.z, qx, qy, qz, qw, wide, 0.035 * size, 0.035 * size, 0.13, 0.14, 0.16)
  for side = -1, 1, 2 do
    local s = side * wide * 0.46
    rod(h.x + c.rx * s, h.y, h.z + c.rz * s, at.x, at.y + 0.02 * size, at.z, 0.018 * size, 0.55, 0.57, 0.6)
    local arm = ends and ends[if side < 0 then Poses.LEFT_ARM else Poses.RIGHT_ARM]
    if ends and (not arm or arms < 0.9) then
      local x, y, z = c.at(side * 0.14 * size, 1.35 * size, 0)
      if arm then
        x, y, z = arm[4], arm[5], arm[6]
      end
      rod(h.x + c.rx * s, h.y, h.z + c.rz * s, x, y, z, 0.03 * size, 0.9, 0.62, 0.16)
    elseif arm then
      local grip = side * GRIP * size
      local gx, gz = h.x + c.rx * grip, h.z + c.rz * grip
      local x, y, z = arm[1], arm[2], arm[3]
      local dx, dy, dz = x - gx, y - h.y, z - gz
      if dx * dx + dy * dy + dz * dz > (SHORT * size) ^ 2 then
        for edge = -1, 1, 2 do
          local e = edge * 0.05 * size
          rod(gx + c.rx * e, h.y, gz + c.rz * e, x, y, z, 0.02 * size, 0.9, 0.62, 0.16)
        end
      end
    end
  end
  local tx, ty, tz, tw = arc(0, 0, -1, at.ux, at.uy, at.uz)
  game.show_piece("box", at.x, at.y + 0.03 * size, at.z, tx, ty, tz, tw,
    0.05 * size, 0.08 * size, 0.17 * size, 0.9, 0.62, 0.16)
end

-- A ring round what its rope would take hold of.
local function mark(o, player, now, tall, wide, foot)
  local id, x, y, z, hook = Parkour.aimed(o, tall, wide, foot)
  if not id then
    return
  end
  local ok, cx, cy, cz, qx, qy, qz, qw = pcall(game.camera_cframe, player)
  if not ok then
    return
  end
  local r, g, b = colour(o, "mark", 1, 0.78, 0.24)
  local far = sqrt((x - cx) ^ 2 + (y - cy) ^ 2 + (z - cz) ^ 2)
  -- As big in the picture near or far.
  local wide = clamp(far * (if hook then 0.028 else 0.014), 0.06, 3)
  local rx, ry, rz = turned(qx, qy, qz, qw, 1, 0, 0)
  local ux, uy, uz = turned(qx, qy, qz, qw, 0, 1, 0)
  local dot = wide * (if hook then 0.2 else 0.26)
  local dots = if hook then 10 else 5
  for i = 1, dots do
    local a = TAU * i / dots + now * 0.9
    local s, t = cos(a) * wide, sin(a) * wide
    game.show_piece("sphere", x + rx * s + ux * t, y + ry * s + uy * t, z + rz * s + uz * t, 0, 0, 0, 1,
      dot, dot, dot, r, g, b)
  end
end

-- Air that streaks past it, faster and more of it the faster it goes.
local function streaks(o, now, x, y, z, size, vx, vy, vz, much)
  local v = sqrt(vx * vx + vy * vy + vz * vz)
  local dx, dy, dz = vx / v, vy / v, vz / v
  -- Two ways across the way it goes.
  local sx, sz = -dz, dx
  local s = sqrt(sx * sx + sz * sz)
  if s < 0.05 then
    sx, sz, s = 1, 0, 1
  end
  sx, sz = sx / s, sz / s
  local ux, uy, uz = -sz * dy, sz * dx - sx * dz, sx * dy
  local r, g, b = colour(o, "streak", 1, 1, 1)
  local count = floor(3 + 7 * much)
  for i = 1, count do
    local turn = now * 3.6 + i * 0.377
    local life = turn - floor(turn)
    local n = floor(turn) * 7 + i * 31 + o % 13
    local a, off = dice(n) * TAU, (0.75 + 1.1 * dice(n + 0.5)) * size
    local along = (3.2 - 7 * life) * size + dice(n + 0.25) * size
    local long = (0.35 + 0.9 * dice(n + 0.75)) * size * (0.6 + 0.6 * much)
    local thin = 0.011 * size * sin(life * math.pi)
    if thin > 0.001 then
      local px = x + dx * along + (sx * cos(a) + ux * sin(a)) * off
      local py = y + dy * along + uy * sin(a) * off
      local pz = z + dz * along + (sz * cos(a) + uz * sin(a)) * off
      if py > y - 0.9 * size then
        rod(px - dx * long / 2, py - dy * long / 2, pz - dz * long / 2,
          px + dx * long / 2, py + dy * long / 2, pz + dz * long / 2, thin, r, g, b)
      end
    end
  end
end

-- How long after the newest tick this frame is drawn, seconds: below 0 while
-- it is drawn between two ticks, as a character then is too.
local function since_tick()
  local rate = game.tick_rate()
  local late = game.time() - game.tick() / rate
  -- A clock that has moved on by itself says nothing of the frame.
  return if abs(late) * rate <= 1.01 then late else 0
end

-- Poses one character and draws what it holds. `know` is its bones and
-- their scale, or nil for a model with none, whose rope and handle are
-- drawn all the same.
local function draw_one(o, now, know, p)
  local move, before = p.move, p.before
  local tall, wide, foot = fitted(o)
  local x, y, z = game.world_position_xyz(o)
  -- Where the picture has it, so its hands stay on what is drawn for them.
  local late = since_tick()
  local mx, my, mz = game.velocity_xyz(o)
  mx, my, mz = mx * late, my * late, mz * late
  x, y, z = x + mx, y + my, z + mz
  local qx, qy, qz, qw = game.world_rotation(o)
  local ahead_x, _, ahead_z = turned(qx, qy, qz, qw, 0, 0, -1)
  local fx, fz = Moves.flat(ahead_x, ahead_z)
  if fx == 0 and fz == 0 then
    fz = -1
  end
  local size = tall / 1.8
  local body = {
    x = x, y = y, z = z, ground = y - foot, tall = tall, wide = wide, size = size,
    fx = fx, fz = fz, rx = -fz, rz = fx,
  }
  local bones = {}
  if know then
    for i, name in Poses.bones do
      local place = know.places[i]
      if place >= 0 then
        local bx, by, bz, ax, ay, az, aw = game.bone_world(o, place)
        if bx then
          bones[name] = { place = place, x = bx + mx, y = by + my, z = bz + mz, qx = ax, qy = ay, qz = az, qw = aw }
        end
      end
    end
  end
  local c = context(o, p, now, body, bones)
  local ends
  local arms = game.setting(o, "arms", LOOKS) or 1
  if bones.hips then
    local a, b = Poses.shape(move, c), nil
    if before then
      -- Straight out of another move: from its pose, not from its clip.
      local w = context(o, before, now, body, bones)
      if move == "vault" then
        w.side = -w.side
      end
      b = Poses.shape(before.move, w)
    end
    body.leg, body.scale = c.leg, know.scale
    local much = game.setting(o, "strength", LOOKS) or 1
    local laid
    laid, ends = Poses.solve(bones, body, a, b, p.k, much * p.weight, arms)
    for i = 1, #laid do
      local l = laid[i]
      game.set_bone(o, l.place, l.x, l.y, l.z, l.qx, l.qy, l.qz, l.qw)
    end
  end
  if move == "grapple" then
    local hand = ends and ends[Poses.RIGHT_ARM]
    local rx, ry, rz = c.at(0.2 * size, 1.25 * size, 0.2 * size)
    rope(o, c, hand or { rx, ry, rz }, p.age, p.gone, size)
  elseif move == "zipline" and not p.gone and game.setting(o, "handle", LOOKS) ~= false then
    handle(c, size, ends, arms)
  end
end

-- Draws every character in view for this frame.
function Show.draw(objects, dt)
  local now = game.time()
  local posed = {}
  for i = 1, #objects do
    local o = objects[i]
    local tall, wide, foot
    if Parkour.runs(o) then
      tall, wide, foot = fitted(o)
    end
    -- Nothing is drawn for one that has yet to be measured.
    if tall then
      local p = showing(o, now)
      local player = game.player(o)
      if p and p.weight > 0 then
        p.o, p.player = o, player
        posed[#posed + 1] = p
      end
      if player then
        if not (p and p.move == "grapple") and game.get(o, KEPT.free) and game.setting(o, "marks", LOOKS) ~= false then
          mark(o, player, now, tall, wide, foot)
        end
        if game.setting(o, "streaks", LOOKS) ~= false then
          local vx, vy, vz = game.velocity_xyz(o)
          local run = game.setting(o, "run_speed", Parkour.WALK) or 6
          local much = (sqrt(vx * vx + 0.3 * vy * vy + vz * vz) / run - 1.35) / 1.2
          if much > 0 then
            local x, y, z = game.world_position_xyz(o)
            streaks(o, now, x, y, z, tall / 1.8, vx, vy, vz, min(much, 1))
          end
        end
      end
    end
  end
  if #posed > MOST_POSED then
    -- Players before the rest of a crowd.
    table.sort(posed, function(a, b)
      local p, q = a.player ~= nil, b.player ~= nil
      if p ~= q then
        return p
      end
      return a.o < b.o
    end)
  end
  for i = 1, min(#posed, MOST_POSED) do
    local p = posed[i]
    local o = p.o
    local scale = game.get(o, KEPT.bones)
    local clip = clip_for(o, p.move)
    local know
    if scale > 0 and game.setting(o, "poses", LOOKS) ~= false and not (clip and game.track(o, clip)) then
      local places = bones_in(o)
      know = if places then { places = places, scale = scale } else nil
    end
    draw_one(o, now, know, p)
  end
end

return Show
