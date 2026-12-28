-- Floats along (cashel.river-tools): carries a flat object with the water it
-- is on, in a 2D or tile game. A 3D game's floating things are lifted and
-- carried by the engine; a flat game's current carries only what swims, so a
-- leaf, a log or an empty boat reads the water here and goes with it. Only
-- square roots and sums, so every machine works out the same.

-- The picture's front as drawn, as a way across and up.
local FRONT = { right = { 1, 0 }, up = { 0, 1 }, left = { -1, 0 }, down = { 0, -1 } }
-- How far under the surface a thing that rides it sits, tiles: just in the
-- water, so the water is still found there.
local UNDER = 0.02
-- How nearly it must already point downstream to be left alone: about 3
-- degrees, as the cosine of the turn between.
local NEAR = 0.9985

-- Turns the picture so its front points the way the water runs.
local function face(self, front, dx, dy, dt)
  local wx, wy = game.get(self, "floats_along.way")
  if wx * dx + wy * dy > NEAR then
    return
  end
  -- The turn from the front to downstream, and half of it.
  local c = front[1] * dx + front[2] * dy
  local s = front[1] * dy - front[2] * dx
  local hc = math.sqrt(math.max(0, (1 + c) / 2))
  local hs = math.sqrt(math.max(0, (1 - c) / 2))
  if s < 0 then
    hs = -hs
  end
  local first = wx == 0 and wy == 0
  local ticks = first and 0 or math.floor(game.setting(self, "turn") / dt + 0.5)
  game.tween(self, "rotation", ticks, "Sine", "Out", 0, 0, false, 0, 0, hs, hc)
  game.set(self, "floats_along.way", dx, dy)
end

function on_tick(self, dt)
  local x, y = game.position_xyz(self)
  local surface, fx, fy = game.water_at(x, y, 0)
  local afloat = game.get(self, "floats_along.afloat")
  local flow = surface and math.sqrt(fx * fx + fy * fy) or 0
  if flow > 0 and not afloat then
    game.set(self, "floats_along.began", x, y)
    game.set(self, "floats_along.afloat", true)
    afloat = true
  end
  if flow == 0 then
    -- On land, or in still water: it waits, or sets off again.
    if afloat and game.setting(self, "again") then
      local bx, by = game.get(self, "floats_along.began")
      game.set_position(self, bx, by)
    end
    return
  end
  local far = game.setting(self, "share") * dt
  local nx, ny = x + fx * far, y + fy * far
  if game.setting(self, "surface") then
    ny = surface - UNDER
  end
  -- It never leaves the water: past the end of the river it stops, or sets
  -- off again.
  if game.water_at(nx, ny, 0) == nil then
    if not game.setting(self, "again") then
      return
    end
    nx, ny = game.get(self, "floats_along.began")
  end
  game.set_position(self, nx, ny)
  local front = FRONT[game.setting(self, "points")]
  if front then
    face(self, front, fx / flow, fy / flow, dt)
  end
end
