-- Drifts (cashel.river-tools): a floating object turns to face downstream,
-- as a log or a boat left alone on a river does. The engine's own floating
-- already lifts it and carries it with the current; this only eases its
-- heading round to the way the water runs, about up alone. Only square
-- roots and sums, so every machine works out the same.

local function clamp(v, low, high)
  return math.max(low, math.min(high, v))
end

function on_tick(self, dt)
  local every = game.setting(self, "every")
  if every > 1 and (game.tick() + self) % every ~= 0 then
    return
  end
  local x, y, z = game.position_xyz(self)
  local surface, fx, fz = game.water_at(x, y, z)
  if surface == nil or fx == nil or y > surface + 1 then
    return -- on land, or out of the water
  end
  local flow = math.sqrt(fx * fx + fz * fz)
  if flow < 0.05 then
    return -- still water leaves it be
  end
  local dx, dz = fx / flow, fz / flow
  -- The turn about up that faces -z, the way objects face, downstream:
  -- cos and sin of its angle are -dz and -dx, and its half-angle comes
  -- from them by square roots alone.
  local c = math.sqrt(clamp((1 - dz) / 2, 0, 1))
  local s = math.sqrt(clamp((1 + dz) / 2, 0, 1))
  if dx > 0 then
    s = -s
  end
  local qx, qy, qz, qw = game.rotation(self)
  if qy * s + qw * c < 0 then
    s, c = -s, -c
  end
  local k = clamp(game.setting(self, "turn") * dt * every, 0, 1)
  local nx, ny, nz, nw = qx * (1 - k), qy + (s - qy) * k, qz * (1 - k), qw + (c - qw) * k
  local length = math.sqrt(nx * nx + ny * ny + nz * nz + nw * nw)
  if length > 0 then
    game.set_rotation(self, nx / length, ny / length, nz / length, nw / length)
  end
end
