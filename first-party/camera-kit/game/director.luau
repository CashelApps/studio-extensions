-- Camera director (cashel.camera-kit): shows the game's camera shots.
--
-- Each tick it picks, for each player a shot names (and player 0, every
-- player), the live shot with the highest priority plus boost, works out
-- where that shot wants the camera and which way it looks, and blends the
-- camera over to it from where the camera last was, with the shot's own
-- ease. When no shot is live it blends back to the game's own camera and
-- hands the camera back to it. In 3D it moves the players' camera
-- (Scriptable while a shot shows); in 2D it moves its own object, the
-- game's camera object. Everything it remembers is in `game.keep`, so a
-- rollback, a saved game and a late joiner see the same camera.
--
-- The design follows Phantom Camera's (MIT, Copyright (c) 2022 Marcus
-- Skov) and Cinemachine's public documents: virtual cameras with a
-- priority, one host that shows the highest, snapshot blends. No code was
-- copied from either.

local KEY = "camera_kit."
local SHOT = "cashel.camera_kit.shot"
local TAU_FLOOR = 1e-6

-- A camera shot's setting, as its inspector shows it.
local function shot_setting(shot, key)
  return game.setting(shot, key, SHOT)
end

-- Words -------------------------------------------------------------------

local function words(text)
  local out = {}
  if type(text) == "string" then
    for word in string.gmatch(text, "%S+") do
      out[#out + 1] = word
    end
  end
  return out
end

-- Every object in play made from each of `ids`; with `player` above 0,
-- only that player's own when any is theirs.
local function objects_of(ids, player)
  local found = {}
  local mine = {}
  for i = 1, #ids do
    local ok, list = pcall(game.find_all, ids[i])
    if ok and list then
      for j = 1, #list do
        local o = list[j]
        found[#found + 1] = o
        if player > 0 and game.player(o) == player then
          mine[#mine + 1] = o
        end
      end
    end
  end
  if #mine > 0 then
    return mine
  end
  return found
end

-- Maths ---------------------------------------------------------------------

local function clamp(v, low, high)
  if v < low then
    return low
  elseif v > high then
    return high
  end
  return v
end

local function ease(name, t)
  t = clamp(t, 0, 1)
  if name == "linear" then
    return t
  elseif name == "ease_in" then
    return t * t * t
  elseif name == "ease_out" then
    local u = 1 - t
    return 1 - u * u * u
  elseif name == "overshoot" then
    -- Past the goal and back, as a back-out curve does.
    local c = 1.70158
    local u = t - 1
    return 1 + (c + 1) * u * u * u + c * u * u
  elseif name == "cut" then
    return 1
  end
  -- ease_in_out: smootherstep.
  return t * t * t * (t * (t * 6 - 15) + 10)
end

-- `x, y, z` turned by the unit quaternion `qx, qy, qz, qw`.
local function turn(qx, qy, qz, qw, x, y, z)
  local tx = 2 * (qy * z - qz * y)
  local ty = 2 * (qz * x - qx * z)
  local tz = 2 * (qx * y - qy * x)
  return x + qw * tx + (qy * tz - qz * ty),
    y + qw * ty + (qz * tx - qx * tz),
    z + qw * tz + (qx * ty - qy * tx)
end

-- The turn that has a camera, which looks along its own -z, look along
-- `fx, fy, fz` with the world's up kept up.
local function look_along(fx, fy, fz)
  local n = math.sqrt(fx * fx + fy * fy + fz * fz)
  if n < TAU_FLOOR then
    return 0, 0, 0, 1
  end
  -- The camera's own axes: z back along the look, x across, y up.
  local zx, zy, zz = -fx / n, -fy / n, -fz / n
  local xx, xy, xz = zz, 0, -zx
  local m = math.sqrt(xx * xx + xz * xz)
  if m < TAU_FLOOR then
    -- Straight up or down: keep x across the world.
    xx, xy, xz = 1, 0, 0
  else
    xx, xz = xx / m, xz / m
  end
  local yx = zy * xz - zz * xy
  local yy = zz * xx - zx * xz
  local yz = zx * xy - zy * xx
  local trace = xx + yy + zz
  if trace > 0 then
    local s = 0.5 / math.sqrt(trace + 1)
    return (yz - zy) * s, (zx - xz) * s, (xy - yx) * s, 0.25 / s
  elseif xx > yy and xx > zz then
    local s = 2 * math.sqrt(1 + xx - yy - zz)
    return 0.25 * s, (yx + xy) / s, (zx + xz) / s, (yz - zy) / s
  elseif yy > zz then
    local s = 2 * math.sqrt(1 + yy - xx - zz)
    return (yx + xy) / s, 0.25 * s, (zy + yz) / s, (zx - xz) / s
  end
  local s = 2 * math.sqrt(1 + zz - xx - yy)
  return (zx + xz) / s, (zy + yz) / s, 0.25 * s, (xy - yx) / s
end

-- The way from quaternion `a` to `b`, `t` of the way, the short way round.
local function nlerp(a, b, t)
  local bx, by, bz, bw = b[1], b[2], b[3], b[4]
  if a[1] * bx + a[2] * by + a[3] * bz + a[4] * bw < 0 then
    bx, by, bz, bw = -bx, -by, -bz, -bw
  end
  local x = a[1] + (bx - a[1]) * t
  local y = a[2] + (by - a[2]) * t
  local z = a[3] + (bz - a[3]) * t
  local w = a[4] + (bw - a[4]) * t
  local n = math.sqrt(x * x + y * y + z * z + w * w)
  if n < TAU_FLOOR then
    return { b[1], b[2], b[3], b[4] }
  end
  return { x / n, y / n, z / n, w / n }
end

local function lerp3(a, b, t)
  return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- How much of the way a lag of `lag` seconds goes in `dt` seconds.
local function catch_up(lag, dt)
  if lag <= 0 then
    return 1
  end
  return 1 - math.exp(-dt / lag)
end

-- The nearest point to `p` on the path through `points`.
local function nearest_on_path(points, p)
  if #points == 1 then
    return points[1]
  end
  local best, best_d = points[1], math.huge
  for i = 1, #points - 1 do
    local a, b = points[i], points[i + 1]
    local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
    local len = dx * dx + dy * dy + dz * dz
    local t = 0
    if len > TAU_FLOOR then
      t = clamp(((p[1] - a[1]) * dx + (p[2] - a[2]) * dy + (p[3] - a[3]) * dz) / len, 0, 1)
    end
    local q = { a[1] + dx * t, a[2] + dy * t, a[3] + dz * t }
    local ex, ey, ez = p[1] - q[1], p[2] - q[2], p[3] - q[3]
    local d = ex * ex + ey * ey + ez * ez
    if d < best_d then
      best, best_d = q, d
    end
  end
  return best
end

local function where(o, flat)
  if flat then
    local x, y = game.position(o)
    return { x, y, 0 }
  end
  local x, y, z = game.position_xyz(o)
  return { x, y, z }
end

-- Picking ---------------------------------------------------------------------

-- Whether any of `targets` is inside the zone box round `zone`'s object.
local function in_zone(shot, targets, flat)
  local zone = shot_setting(shot, "zone")
  if zone == nil or zone == "" then
    return true
  end
  local ok, z = pcall(game.find, zone)
  if not ok or z == nil then
    return false
  end
  local c = where(z, flat)
  local size = shot_setting(shot, "zone_size")
  local hx, hy, hz = size[1] / 2, size[2] / 2, size[3] / 2
  for i = 1, #targets do
    local p = where(targets[i], flat)
    if math.abs(p[1] - c[1]) <= hx and math.abs(p[2] - c[2]) <= hy
      and (flat or math.abs(p[3] - c[3]) <= hz) then
      return true
    end
  end
  return false
end

-- Whether a shot can show with no target: one that stays and looks its own way.
local function needs_targets(shot)
  local follow = shot_setting(shot, "follow")
  local look = shot_setting(shot, "look")
  return not ((follow == "stay" or follow == "rail") and look == "own")
end

-- The live shot to show to player `player`, and its targets, or nil.
local function pick(shots, player, current, flat)
  local best, best_score, best_targets = nil, -math.huge, nil
  for i = 1, #shots do
    local s = shots[i]
    local priority = shot_setting(s, "priority")
    if priority ~= nil and game.get(s, "camera_shot.on") then
      local for_player = shot_setting(s, "player")
      -- The score first: a shot that can't beat the best so far is never
      -- picked, so its targets and zone needn't be found.
      local score = priority + game.get(s, "camera_shot.boost")
      local can_win = score > best_score or (score == best_score and s == current)
      -- A 2D game has one view, so every shot is for every player there.
      if can_win and (flat or for_player == 0 or for_player == player) then
        local targets = objects_of(words(shot_setting(s, "targets")), player)
        if (#targets > 0 or not needs_targets(s)) and in_zone(s, targets, flat) then
          best, best_score, best_targets = s, score, targets
        end
      end
    end
  end
  return best, best_targets
end

-- The players who own `targets`, when two or more do and `shot` isn't a
-- group shot (which frames them all together), else nil. Every player's
-- view then lets each of them follow their own copy, as an online or
-- split-screen game wants.
local function owners(shot, targets)
  if #targets < 2 or shot_setting(shot, "follow") == "group" then
    return nil
  end
  local list, taken = {}, {}
  for i = 1, #targets do
    local p = game.player(targets[i])
    if p ~= nil and p > 0 and not taken[p] then
      taken[p] = true
      list[#list + 1] = p
    end
  end
  if #list < 2 then
    return nil
  end
  return list
end

-- Where a shot wants the camera ------------------------------------------------

-- The shot's goal: where it would put the camera and which way it would
-- look, before its lags. `view` keeps its framed track point.
local function goal(shot, targets, view, flat, fov)
  local n = #targets
  local mid = { 0, 0, 0 }
  if n > 0 then
    local lead = shot_setting(shot, "lead")
    for i = 1, n do
      local p = where(targets[i], flat)
      if lead > 0 then
        local vx, vy, vz = game.velocity_xyz(targets[i])
        p[1], p[2], p[3] = p[1] + vx * lead, p[2] + vy * lead, p[3] + vz * lead
      end
      mid[1], mid[2], mid[3] = mid[1] + p[1], mid[2] + p[2], mid[3] + p[3]
    end
    mid[1], mid[2], mid[3] = mid[1] / n, mid[2] / n, mid[3] / n
  end

  local follow = shot_setting(shot, "follow")
  local off = shot_setting(shot, "offset")
  local ox, oy, oz = off[1], off[2], off[3]
  if n > 0 and not flat and shot_setting(shot, "offset_turns") then
    local qx, qy, qz, qw = game.rotation(targets[1])
    ox, oy, oz = turn(qx, qy, qz, qw, ox, oy, oz)
  end
  if flat then
    oz = 0
  end

  local pos
  if follow == "stay" or n == 0 and follow ~= "rail" then
    pos = where(shot, flat)
  elseif follow == "framed" then
    local t = view.track or { mid[1], mid[2], mid[3] }
    local dz = shot_setting(shot, "dead_zone")
    for k = 1, 3 do
      if mid[k] - t[k] > dz[k] then
        t[k] = mid[k] - dz[k]
      elseif t[k] - mid[k] > dz[k] then
        t[k] = mid[k] + dz[k]
      end
    end
    view.track = t
    pos = { t[1] + ox, t[2] + oy, t[3] + oz }
  elseif follow == "group" then
    local radius = 0
    for i = 1, n do
      local p = where(targets[i], flat)
      local dx, dy, dz = p[1] - mid[1], p[2] - mid[2], p[3] - mid[3]
      radius = math.max(radius, math.sqrt(dx * dx + dy * dy + dz * dz))
    end
    radius = radius + shot_setting(shot, "padding")
    local len = math.sqrt(ox * ox + oy * oy + oz * oz)
    if flat or len < TAU_FLOOR then
      pos = { mid[1] + ox, mid[2] + oy, mid[3] + oz }
    else
      local half = math.rad(math.max(fov, 1)) / 2
      local d = clamp(radius / math.tan(half),
        shot_setting(shot, "min_distance"), shot_setting(shot, "max_distance"))
      pos = { mid[1] + ox / len * d, mid[2] + oy / len * d, mid[3] + oz / len * d }
    end
  elseif follow == "rail" then
    local points = {}
    local rail = words(shot_setting(shot, "rail"))
    for i = 1, #rail do
      local ok, o = pcall(game.find, rail[i])
      if ok and o then
        points[#points + 1] = where(o, flat)
      end
    end
    if #points == 0 then
      pos = where(shot, flat)
    elseif n == 0 then
      pos = points[1]
    else
      pos = nearest_on_path(points, mid)
    end
  else
    pos = { mid[1] + ox, mid[2] + oy, mid[3] + oz }
  end

  if shot_setting(shot, "limit") then
    local low = shot_setting(shot, "limit_min")
    local high = shot_setting(shot, "limit_max")
    for k = 1, 3 do
      pos[k] = clamp(pos[k], math.min(low[k], high[k]), math.max(low[k], high[k]))
    end
  end

  local rot = { 0, 0, 0, 1 }
  if not flat then
    local look = shot_setting(shot, "look")
    if look == "own" or n == 0 then
      local qx, qy, qz, qw = game.rotation(shot)
      rot = { qx, qy, qz, qw }
    elseif look == "mimic" then
      local qx, qy, qz, qw = game.rotation(targets[1])
      rot = { qx, qy, qz, qw }
    else
      local lo = shot_setting(shot, "look_offset")
      local qx, qy, qz, qw = look_along(mid[1] + lo[1] - pos[1], mid[2] + lo[2] - pos[2],
        mid[3] + lo[3] - pos[3])
      rot = { qx, qy, qz, qw }
    end
  end
  return pos, rot
end

-- Where player `player`'s camera is now, whoever moves it, to blend from.
local function seen_now(self, player, flat)
  if flat then
    return where(self, flat), { 0, 0, 0, 1 }
  end
  local x, y, z, qx, qy, qz, qw = game.camera_cframe(player)
  return { x, y, z }, { qx, qy, qz, qw }
end

-- The game's own camera, where it is now, for blending back to it.
local function rig_pose(self, player, flat)
  if flat then
    return where(self, flat), { 0, 0, 0, 1 }
  end
  if game.camera_type(player) == "Custom" then
    local x, y, z, qx, qy, qz, qw = game.camera_cframe(player)
    return { x, y, z }, { qx, qy, qz, qw }
  end
  -- Scriptable hides the game's camera from camera_cframe, but its rig
  -- still moves the camera object this director is on.
  local x, y, z = game.position_xyz(self)
  local qx, qy, qz, qw = game.rotation(self)
  return { x, y, z }, { qx, qy, qz, qw }
end

-- What a view remembers ----------------------------------------------------------

-- A view is kept as one line of text: the layout, the shot, then every
-- number, to a hundred-thousandth, as two letters of the planes above
-- Unicode's first, 20 bits each. Reading numbers back with tonumber, or
-- the nested table through game.keep's JSON, cost most of the director's
-- work; one utf8.codepoint call and a little arithmetic cost a fraction of
-- it. The layout lets a later kit tell an old save's view and start it
-- afresh. A view showing nothing keeps nothing.
local LAYOUT = 3
local EASES = { "ease_in_out", "linear", "ease_in", "ease_out", "overshoot", "cut" }
local EASE_AT = {}
for i, name in EASES do
  EASE_AT[name] = i
end
local SCALE = 1e5
local PLANE = 65536 -- U+10000, the first letter used
local DIGIT = 1048576 -- 2^20 letters from there
local HALF = 549755813888 -- 2^39, so a number below 0 has a code too
local TOP = 1099511627775 -- 2^40 - 1
local LETTERS = PLANE * DIGIT + PLANE + HALF

-- Puts `v` at `codes[i]` and `codes[i + 1]`; the next place.
local function put(codes, i, v)
  local n = math.floor(v * SCALE + 0.5) + HALF
  if n < 0 then
    n = 0
  elseif n > TOP then
    n = TOP
  end
  local high = n // DIGIT
  codes[i], codes[i + 1] = PLANE + high, PLANE + n - high * DIGIT
  return i + 2
end

-- The number at `c[i]` and `c[i + 1]`.
local function take(c, i)
  return (c[i] * DIGIT + c[i + 1] - LETTERS) / SCALE
end

-- A pose {p = {x, y, z}, r = {x, y, z, w}, f = degrees}: a flag, then its
-- place and turn, then f when `with_f`. A pose at `same`'s place (the
-- shown pose of a view that isn't blending) is flag 2 and f alone.
local function put_pose(codes, i, pose, with_f, same)
  if pose == nil then
    return put(codes, i, 0)
  end
  local p, r = pose.p, pose.r
  if same ~= nil then
    local q, s = same.p, same.r
    if p[1] == q[1] and p[2] == q[2] and p[3] == q[3]
      and r[1] == s[1] and r[2] == s[2] and r[3] == s[3] and r[4] == s[4] then
      i = put(codes, i, 2)
      return put(codes, i, pose.f)
    end
  end
  i = put(codes, i, 1)
  i = put(codes, i, p[1])
  i = put(codes, i, p[2])
  i = put(codes, i, p[3])
  i = put(codes, i, r[1])
  i = put(codes, i, r[2])
  i = put(codes, i, r[3])
  i = put(codes, i, r[4])
  if with_f then
    i = put(codes, i, pose.f)
  end
  return i
end

local function encode(view)
  if view.out == nil then
    return ""
  end
  local codes = {}
  local i = put(codes, 1, view.t)
  i = put(codes, i, view.dur)
  i = put(codes, i, EASE_AT[view.ease] or 1)
  i = put(codes, i, view.blend or 1)
  i = put(codes, i, view.f0)
  i = put(codes, i, view.fset)
  i = put_pose(codes, i, view.from, true, nil)
  i = put_pose(codes, i, view.at, false, nil)
  i = put_pose(codes, i, view.out, true, view.at)
  local track = view.track
  if track ~= nil then
    i = put(codes, i, 1)
    i = put(codes, i, track[1])
    i = put(codes, i, track[2])
    i = put(codes, i, track[3])
  else
    i = put(codes, i, 0)
  end
  return LAYOUT .. " " .. view.shot .. " " .. utf8.char(table.unpack(codes))
end

local function decode(text)
  if type(text) ~= "string" or text == "" then
    return nil
  end
  local layout, shot, blob = string.match(text, "^(%d+) (%d+) (.+)$")
  if layout == nil or tonumber(layout) ~= LAYOUT then
    return nil
  end
  local ok, c = pcall(function()
    return { utf8.codepoint(blob, 1, -1) }
  end)
  if not ok or #c % 2 ~= 0 or #c < 20 then
    return nil
  end
  local view = {
    shot = tonumber(shot), t = take(c, 1), dur = take(c, 3),
    ease = EASES[take(c, 5)] or "ease_in_out", blend = take(c, 7),
    f0 = take(c, 9), fset = take(c, 11),
  }
  local at = 13
  local last = #c - 1
  local function take_pose(with_f)
    if at > last then
      return nil
    end
    local flag = take(c, at)
    at += 2
    if flag == 2 and view.at ~= nil and at <= last then
      local pose = { p = view.at.p, r = view.at.r, f = take(c, at) }
      at += 2
      return pose
    elseif flag ~= 1 or at + 12 > last then
      return nil
    end
    local pose = {
      p = { take(c, at), take(c, at + 2), take(c, at + 4) },
      r = { take(c, at + 6), take(c, at + 8), take(c, at + 10), take(c, at + 12) },
    }
    at += 14
    if with_f and at <= last then
      pose.f = take(c, at)
      at += 2
    end
    return pose
  end
  view.from = take_pose(true)
  view.at = take_pose(false)
  view.out = take_pose(true)
  if view.out == nil or view.out.f == nil then
    return nil
  end
  if at + 6 <= last and take(c, at) == 1 then
    view.track = { take(c, at + 2), take(c, at + 4), take(c, at + 6) }
  end
  return view
end

-- The view kept under `key`, and the line it was read from.
local function kept_view(key)
  local line = game.kept(key)
  return decode(line), line
end

-- Keeps `view` under `key`, unless its line is the one already kept.
local function keep_view(key, view, before)
  local line = encode(view)
  if line ~= (before or "") then
    game.keep(key, line)
  end
end


-- One player's view, a tick on -------------------------------------------------

-- Player `player`'s view a tick on. `shared` is every player's view as it
-- stands this tick (player 0's), which a player's own view hands back to
-- while it shows. With player 0 it also says, as a second answer, which
-- players should follow their own copy of the live shot's targets.
local function show(self, player, shots, dt, flat, shared)
  local key = KEY .. "v" .. player
  local kept, line = kept_view(key)
  local view = kept or { shot = 0, t = 1, dur = 0, f0 = 60, fset = 0 }
  view.line = line
  local live, targets = pick(shots, player, view.shot, flat)
  local split = nil
  if live ~= nil and player == 0 and not flat then
    split = owners(live, targets)
    if split ~= nil then
      -- Each of those players' own views shows it instead.
      live, targets = nil, nil
    end
  end
  local shot = live or 0

  if view.out == nil then
    if shot == 0 then
      -- Nothing showing and nothing to show: the game's own camera has it.
      return view, split
    end
    -- Taking the camera over: the field of view the game has now.
    view.fset = 0
  end
  if not flat and view.fset == 0 then
    -- Until the kit sets the field of view, the game's own is followed.
    view.f0 = game.camera_field_of_view(player)
  end

  if shot ~= view.shot then
    -- A new shot: blend over from where the camera is now.
    if view.out ~= nil then
      view.from = view.out
    else
      local p, r = seen_now(self, player, flat)
      view.from = { p = p, r = r, f = view.f0 }
    end
    if shot ~= 0 then
      view.dur = shot_setting(live, "blend")
      view.ease = shot_setting(live, "ease")
    else
      view.dur = game.setting(self, "back_blend")
      view.ease = game.setting(self, "back_ease")
    end
    if view.ease == "cut" then
      view.dur = 0
    end
    view.t = 0
    view.shot = shot
    view.at = nil
    view.track = nil
  end

  -- Where the shot wants it, after its lags; or, going back, where every
  -- player's view is, else the game's own camera.
  local p, r, f
  if shot ~= 0 then
    local wide = shot_setting(live, "field_of_view")
    if wide <= 0 then
      wide = view.f0
    end
    local gp, gr = goal(live, targets, view, flat, wide)
    if view.at == nil then
      view.at = { p = gp, r = gr }
    else
      view.at.p = lerp3(view.at.p, gp, catch_up(shot_setting(live, "lag"), dt))
      view.at.r = nlerp(view.at.r, gr, catch_up(shot_setting(live, "turn_lag"), dt))
    end
    p, r, f = view.at.p, view.at.r, wide
  elseif shared ~= nil then
    p, r, f = shared.p, shared.r, shared.f
  else
    p, r = rig_pose(self, player, flat)
    f = view.f0
  end

  -- The blend from where the camera was.
  view.t = view.t + dt
  local a = 1
  if view.dur > 0 and view.from ~= nil then
    a = ease(view.ease, view.t / view.dur)
  end
  local from = view.from or { p = p, r = r, f = f }
  local out = {
    p = lerp3(from.p, p, a),
    r = nlerp(from.r, r, clamp(a, 0, 1)),
    f = clamp(from.f + (f - from.f) * a, 1, 120),
  }
  local done = view.dur <= 0 or view.t >= view.dur

  if shot == 0 and done then
    -- Back where it goes: hand it over.
    if flat then
      game.set_position(self, p[1], p[2])
    elseif shared ~= nil then
      -- Every player's view still shows, so this player sees it again: it
      -- takes this player's camera back on its next tick.
      game.set_camera_cframe(player, p[1], p[2], p[3], r[1], r[2], r[3], r[4])
      if view.fset == 1 then
        game.set_camera_field_of_view(player, f)
      end
    else
      game.set_camera_type(player, "Custom")
      if view.fset == 1 then
        game.set_camera_field_of_view(player, view.f0)
      end
    end
    view.out = nil
    view.from = nil
    view.fset = 0
    return view, split
  end

  if flat then
    game.set_position(self, out.p[1], out.p[2])
  else
    if game.camera_type(player) ~= "Scriptable" then
      game.set_camera_type(player, "Scriptable")
    end
    game.set_camera_cframe(player, out.p[1], out.p[2], out.p[3], out.r[1], out.r[2], out.r[3], out.r[4])
    if math.abs(out.f - game.camera_field_of_view(player)) > 1e-3 then
      game.set_camera_field_of_view(player, out.f)
      view.fset = 1
    end
  end
  view.out = out
  if done then
    view.from = nil
  end
  view.blend = a
  return view, split
end

-- Whether the game is 2D, which has no camera a script can turn: there the
-- director moves its own object. Asked once and kept. Setting the type of
-- the camera of the last player a game can seat to the type it starts
-- with is refused only in 2D, and changes nothing a player sees in 3D.
local function is_flat()
  local space = game.kept(KEY .. "space")
  if space == nil then
    local ok, err = pcall(game.set_camera_type, 1008, "Custom")
    space = "3d"
    if not ok and string.find(tostring(err), "only in a 3D game", 1, true) then
      space = "2d"
    end
    game.keep(KEY .. "space", space)
  end
  return space == "2d"
end

function on_tick(self, dt)
  -- Only the first director in play acts, so two never fight.
  if game.first_object("camera_director") ~= self then
    return
  end
  -- Only the objects carrying the shot behaviour. Before a game has a
  -- shot, `camera_shot` isn't declared, and the engine reads the shot
  -- script's `game.set(self, "camera_shot.on", ...)` as an attribute that
  -- every object with a script and every player carries; then none of
  -- them is a shot. Once a shot is in the game, only shots carry it.
  local ok, found = pcall(game.objects, "camera_shot")
  local shots = {}
  if ok and #found > 0 and shot_setting(found[1], "priority") ~= nil then
    shots = found
  end
  local flat = is_flat()

  -- Every player's view first, then each player's own, so a player's own
  -- shot shows over every player's.
  local everyone, split = show(self, 0, shots, dt, flat, nil)
  keep_view(KEY .. "v0", everyone, everyone.line)
  game.set(self, "camera_director.shot", everyone.shot)
  game.set(self, "camera_director.blend", clamp(everyone.blend or 1, 0, 1))
  if flat then
    return
  end

  -- The players with a view of their own: each a shot is for, each who
  -- follows their own copy of every player's shot, and each whose view
  -- still shows, until it has handed back.
  local players, listed = {}, {}
  local function add(p)
    if p ~= nil and p > 0 and not listed[p] then
      listed[p] = true
      players[#players + 1] = p
    end
  end
  for i = 1, #shots do
    add(shot_setting(shots[i], "player"))
  end
  if split ~= nil then
    for i = 1, #split do
      add(split[i])
    end
  end
  local before = game.kept(KEY .. "players") or ""
  for word in string.gmatch(before, "%S+") do
    add(tonumber(word))
  end
  table.sort(players)

  local showing = {}
  for i = 1, #players do
    local player = players[i]
    local view = show(self, player, shots, dt, flat, everyone.out)
    keep_view(KEY .. "v" .. player, view, view.line)
    if view.out ~= nil then
      showing[#showing + 1] = player
    end
  end
  local now = table.concat(showing, " ")
  if now ~= before then
    game.keep(KEY .. "players", now)
  end
end
