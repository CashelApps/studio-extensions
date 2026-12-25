-- Has a character nobody plays do one move over and over: it runs ahead from
-- where it stands, asks for the move at `at`, jumps off at `off`, stands for
-- a moment at `far` and goes back to do it again. It asks for everything as
-- any script may, through `Parkour.ask` and the character's own walk and
-- jump, so what it shows is what a player gets.
local Parkour = require(game.ReplicatedStorage["cashel-parkour-engine"])

local NEW, READY, GOING, DONE, STUCK = 0, 1, 2, 3, 4
local ASKED, HELD, LEFT = 1, 2, 4
-- What it does at `at` for each move. Nothing here for one that comes by
-- itself: a roll from any fall, and a vault that is set to need no jump.
local ASKS = {
  slide = "slide", dash = "dash", vault = "jump",
  wall_run = "leap", wall_climb = "leap", zipline = "leap", grapple = "leap", rail = "leap",
}
-- How long after its jump it throws its rope, or presses again by a line
-- that has to be asked for.
local THROWS, PRESSES = 0.17, 0.23
-- One that gets no farther for this long, or takes this long over a go, has
-- done all it can.
local STILL, LONGEST = 1, 14

local function begin(self, now, phase)
  game.set(self, "parkour_practice.phase", phase)
  local _, asked = game.get(self, "parkour_practice.times")
  game.set(self, "parkour_practice.times", now, asked)
end

-- Back to where it started, as it was then, so every go is the same.
local function back(self)
  local x, z = game.get(self, "parkour_practice.start")
  local ax, az = game.get(self, "parkour_practice.way")
  local half = math.atan2(-ax, -az) / 2
  game.set_world_position_xyz(self, x, game.get(self, "parkour_practice.high"), z)
  game.set_world_rotation(self, 0, math.sin(half), 0, math.cos(half))
  game.set_velocity_xyz(self, 0, 0, 0)
  Parkour.ask(self, "stop")
  game.set(self, Parkour.OF.flow, 0)
  game.set(self, Parkour.OF.chain, 0)
end

function on_tick(self, dt)
  local phase = game.get(self, "parkour_practice.phase")
  if phase == STUCK or game.player(self) or not Parkour.runs(self) then
    return
  end
  local now = game.time()
  local since, asked_at = game.get(self, "parkour_practice.times")
  local x, y, z = game.world_position_xyz(self)
  if phase == NEW then
    local qx, qy, qz, qw = game.world_rotation(self)
    local ax, _, az = Parkour.turned(qx, qy, qz, qw, 0, 0, -1)
    local long = math.sqrt(ax * ax + az * az)
    if long < 1e-3 then
      ax, az, long = 0, -1, 1
    end
    game.set(self, "parkour_practice.start", x, z)
    game.set(self, "parkour_practice.high", y)
    game.set(self, "parkour_practice.way", ax / long, az / long)
    begin(self, now, READY)
    return
  elseif phase == READY then
    -- A breath, so it is seen standing before it goes.
    if now - since >= 0.35 then
      game.set(self, "parkour_practice.did", 0)
      game.set(self, "parkour_practice.best", 0, now)
      Parkour.drive(self, true)
      begin(self, now, GOING)
    end
    return
  elseif phase == DONE then
    if now - since >= (game.setting(self, "rest") or 0.8) then
      back(self)
      begin(self, now, READY)
    end
    return
  end

  local sx, sz = game.get(self, "parkour_practice.start")
  local ax, az = game.get(self, "parkour_practice.way")
  local along = (x - sx) * ax + (z - sz) * az
  local best, moved_at = game.get(self, "parkour_practice.best")
  local doing = Parkour.doing(self)
  if along > best + 0.05 or doing ~= "none" then
    game.set(self, "parkour_practice.best", math.max(best, along), now)
    moved_at = now
  end
  if along >= game.setting(self, "far") or now - moved_at > STILL or now - since > LONGEST then
    -- It slows to a stand from here.
    local vx, _, vz = game.velocity_xyz(self)
    Parkour.drive(self, false)
    Parkour.ask(self, "stop")
    pcall(game.walk_toward, self, x + 0.2 * vx, z + 0.2 * vz)
    game.set(self, "parkour_practice.goes", math.min(1000000, game.get(self, "parkour_practice.goes") + 1))
    begin(self, now, DONE)
    return
  end

  local pace = game.setting(self, "pace")
  if pace <= 0 then
    pace = game.setting(self, "run_speed", Parkour.WALK) or 7
  end
  local ok, why = pcall(game.walk_toward, self, sx + ax * (along + 8), sz + az * (along + 8), pace)
  if not ok then
    -- An AI or a routine moves it.
    game.log(`Parkour practice: {game.kind(self)} can't practise. {why}`)
    begin(self, now, STUCK)
    return
  end

  local move, at, off = game.setting(self, "move"), game.setting(self, "at"), game.setting(self, "off")
  local did = game.get(self, "parkour_practice.did")
  local asks = did
  if at > 0 and along >= at and did % 2 == 0 then
    asks += ASKED
    asked_at = now
    game.set(self, "parkour_practice.times", since, now)
    if ASKS[move] == "leap" then
      game.jump(self)
    elseif ASKS[move] then
      Parkour.ask(self, ASKS[move])
    end
  elseif did % 4 == ASKED and move == "grapple" and now - asked_at >= THROWS then
    asks += HELD
    Parkour.ask(self, "grapple")
  elseif did % 4 == ASKED and move == "zipline" and now - asked_at >= PRESSES then
    asks += HELD
    if doing ~= "zipline" and Parkour.reader(self)("zipline_grab") == "jump" then
      Parkour.ask(self, "jump")
    end
  end
  if off > 0 and along >= off and did < LEFT and (doing == move or move == "vault") then
    asks += LEFT
    Parkour.ask(self, "jump")
  end
  if asks ~= did then
    game.set(self, "parkour_practice.did", asks)
  end
end
