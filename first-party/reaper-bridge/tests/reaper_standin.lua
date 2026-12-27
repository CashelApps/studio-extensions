-- A stand-in for the parts of REAPER's ReaScript API the bridge uses, for
-- the tests beside it only. It is not REAPER and proves nothing about
-- REAPER itself: it holds projects, tracks and items in tables and mixes
-- them on a render as these tests need.
--
-- What it does: item position, offset, length, linear fades, take and
-- item volume, play rate, solo and mute; a track's and the master's pan
-- law at the middle (the project's own, or -3 dB when a project sets
-- none, so a script that leaves the law unset is caught); a one-channel
-- render made by adding the two channels, so a script that leaves the
-- downmix to it is caught; 24-bit WAV files with an extra odd-sized chunk;
-- a simple project file; tabs, a new tab per project when asked, closing
-- a tab, a backup on each save, quitting only with nothing unsaved,
-- listing a folder, and files that are there but can't be opened.
--
-- What it does not do: pitch shifting (a pitched take plays at its own
-- pitch, louder by `pitch_overshoot` to stand for the peaks a real pitch
-- shift can add), resampling, effects, sends, pan positions other than
-- the middle, or REAPER's own loudness measure (`CalculateNormalization`
-- here is a plain average, close enough to check the scripts' sums).
local S = { projects = {}, current = nil, messages = {}, defers = {}, exits = {}, quit = false,
  clock = 0, renders = 0, script = SCRIPT_PATH, version = "7.27/linux-x86_64", actions = {},
  new_tabs = false, closed = {}, recent = {}, open_at_quit = nil, pitch_overshoot = 1, mix_gain = 1,
  render_seconds = 0, default_panlaw = 10 ^ (-3 / 20) }
STANDIN = S

-- Files that are there but can't be opened, as when another program such
-- as a virus checker holds them or their permissions shut REAPER out:
-- opening one gives "permission denied" (error 13), not "no such file".
S.locked = {}
local open = io.open
io.open = function(path, mode)
  if S.locked[path] then return nil, path .. ": Permission denied", 13 end
  return open(path, mode)
end

local function read_wav(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read("a")
  f:close()
  local at, fmt, samples = 13, nil, nil
  while at < #data do
    local id, size = data:sub(at, at + 3), string.unpack("<I4", data, at + 4)
    local body = at + 8
    if id == "fmt " then
      local tag, ch, rate, _, align, bits = string.unpack("<I2I2I4I4I2I2", data, body)
      if tag == 0xFFFE then tag = string.unpack("<I2", data, body + 24) end
      fmt = { tag = tag, channels = ch, rate = rate, align = align, bits = bits }
    elseif id == "data" then
      samples = { body = body, size = size }
    end
    at = body + size + size % 2
  end
  local ch = {}
  for c = 1, fmt.channels do ch[c] = {} end
  local width = fmt.bits // 8
  local frames = samples.size // fmt.align
  local p = samples.body
  for n = 1, frames do
    for c = 1, fmt.channels do
      local v
      if fmt.tag == 3 then
        v = string.unpack(fmt.bits == 32 and "<f" or "<d", data, p)
      elseif fmt.bits == 8 then
        v = (string.unpack("<I1", data, p) - 128) / 128
      else
        v = string.unpack("<i" .. width, data, p) / 2 ^ (fmt.bits - 1)
      end
      ch[c][n] = v
      p = p + width
    end
  end
  return { path = path, rate = fmt.rate, channels = fmt.channels, frames = frames, ch = ch }
end
S.read_wav = read_wav

local function write_wav(path, rate, chans, mix, frames)
  local parts = {}
  for n = 1, frames do
    for c = 1, chans do
      local v = math.max(-1, math.min(1, mix[c][n] or 0))
      local i = math.floor(v * 8388607 + 0.5)
      parts[#parts + 1] = string.pack("<i3", i)
    end
  end
  local data = table.concat(parts)
  local fmt = string.pack("<I2I2I4I4I2I2", 1, chans, rate, rate * chans * 3, chans * 3, 24)
  local extra = "LIST" .. string.pack("<I4", 3) .. "abc" .. "\0"
  local body = "WAVE" .. "fmt " .. string.pack("<I4", #fmt) .. fmt .. "data" .. string.pack("<I4", #data) .. data
    .. (#data % 2 == 1 and "\0" or "") .. extra
  local f = assert(io.open(path, "wb"))
  f:write("RIFF" .. string.pack("<I4", #body) .. body)
  f:close()
end
S.write_wav = write_wav

local function project_of(p)
  if p == 0 or p == nil then return S.current end
  return p
end

local function new_project(path)
  return { path = path, tracks = {}, info = {}, sinfo = {}, dirty = 0, count = 0,
    master = { info = { I_NCHAN = 2 }, name = "MASTER" } }
end

local function sorted(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  local i = 0
  return function() i = i + 1 if keys[i] then return keys[i], t[keys[i]] end end
end

local function number(v)
  return string.format("%.17g", v)
end

-- A small text form of a project, close enough to RPP for these tests.
local function save(p)
  assert(p.path ~= "", "saving an untitled project would ask for a name")
  local lines = { '<REAPER_PROJECT 0.1 "7.0" 0' }
  if p.panlaw then lines[#lines + 1] = "  PANLAW " .. number(p.panlaw) end
  for k, v in sorted(p.sinfo) do lines[#lines + 1] = "  S " .. k .. ' "' .. v .. '"' end
  for k, v in sorted(p.info) do lines[#lines + 1] = "  N " .. k .. " " .. number(v) end
  for k, v in sorted(p.master.info) do lines[#lines + 1] = "  M " .. k .. " " .. number(v) end
  for _, t in ipairs(p.tracks) do
    lines[#lines + 1] = '  <TRACK "' .. (t.name or "") .. '"'
    for k, v in sorted(t.info) do lines[#lines + 1] = "    N " .. k .. " " .. number(v) end
    for _, it in ipairs(t.items) do
      lines[#lines + 1] = "    <ITEM"
      for k, v in sorted(it.info) do lines[#lines + 1] = "      N " .. k .. " " .. number(v) end
      local tk = it.takes[1]
      for k, v in sorted(tk.info) do lines[#lines + 1] = "      T " .. k .. " " .. number(v) end
      lines[#lines + 1] = '      FILE "' .. tk.source.path .. '"'
      lines[#lines + 1] = "    >"
    end
    lines[#lines + 1] = "  >"
  end
  lines[#lines + 1] = ">"
  local old = io.open(p.path, "rb")
  if old then
    local before = old:read("a")
    old:close()
    local bak = assert(io.open(p.path .. "-bak", "wb"))
    bak:write(before)
    bak:close()
    -- What REAPER keeps when the person asks it to: timestamped copies in
    -- a Backups folder beside the project, and its undo history.
    if S.backups then
      local dir, name = p.path:match("^(.*)/([^/]+)%.rpp$")
      reaper.RecursiveCreateDirectory(dir .. "/Backups")
      S.saves = (S.saves or 0) + 1
      local copy = assert(io.open(string.format("%s/Backups/%s-2026-12-16_%06d.rpp-bak", dir, name, S.saves), "wb"))
      copy:write(before)
      copy:close()
      local undo = assert(io.open(p.path .. "-UNDO", "wb"))
      undo:write("undo")
      undo:close()
    end
  end
  local f = assert(io.open(p.path, "wb"))
  f:write(table.concat(lines, "\n") .. "\n")
  f:close()
  p.dirty = 0
end
S.save = save

local function load(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local text = f:read("a")
  f:close()
  if text:sub(1, 15) ~= "<REAPER_PROJECT" then return nil end
  local p = new_project(path)
  local track, item
  for line in text:gmatch("[^\n]+") do
    local trimmed = line:gsub("^%s+", "")
    local tname = trimmed:match('^<TRACK "(.*)"$')
    if tname then
      track = { name = tname, info = { I_SOLO = 0, B_MUTE = 0, I_NCHAN = 2 }, items = {} }
      p.tracks[#p.tracks + 1] = track
      item = nil
    elseif trimmed == "<ITEM" then
      item = { info = {}, takes = { { info = {} } }, track = track }
      track.items[#track.items + 1] = item
    elseif trimmed:match("^PANLAW ") then
      p.panlaw = tonumber(trimmed:match("^PANLAW (%S+)"))
    elseif trimmed:match("^FILE ") then
      local file = trimmed:match('^FILE "(.*)"$')
      if not file:match("^/") then file = path:match("^(.*/)") .. file end
      item.takes[1].source = read_wav(file) or { path = file, missing = true }
      item.takes[1].item = item
    else
      local kind, k, v = trimmed:match("^([SNMT]) (%S+) (.*)$")
      if kind == "S" then p.sinfo[k] = v:match('^"(.*)"$')
      elseif kind == "M" then p.master.info[k] = tonumber(v)
      elseif kind == "N" and item and line:match("^      ") then item.info[k] = tonumber(v)
      elseif kind == "N" and track and line:match("^    ") then track.info[k] = tonumber(v)
      elseif kind == "N" then p.info[k] = tonumber(v)
      elseif kind == "T" then item.takes[1].info[k] = tonumber(v) end
    end
  end
  return p
end
S.load = load

local function length(p)
  local most = 0
  for _, t in ipairs(p.tracks) do
    for _, it in ipairs(t.items) do
      most = math.max(most, (it.info.D_POSITION or 0) + (it.info.D_LENGTH or 0))
    end
  end
  return most
end

-- A track's level at the middle: its volume and its pan law there, the
-- project's law when it has none of its own (below zero).
local function level(p, t)
  local law = t.info.D_PANLAW
  if law == nil or law < 0 then law = p.panlaw or S.default_panlaw end
  return (t.info.D_VOL or 1) * (law <= 1 and law or 1)
end

local function render(p)
  S.renders = S.renders + 1
  S.clock = S.clock + S.render_seconds
  local info, s = p.info, p.sinfo
  local folder, pattern = s.RENDER_FILE, s.RENDER_PATTERN
  assert(folder and pattern, "render without a target")
  local rate = math.floor(info.RENDER_SRATE or 44100)
  local chans = math.floor(info.RENDER_CHANNELS or 2)
  local lanes = math.max(2, chans)
  local from, to
  if (info.RENDER_BOUNDSFLAG or 0) == 1 then from, to = 0, length(p) else from, to = info.RENDER_STARTPOS, info.RENDER_ENDPOS end
  local frames = math.floor((to - from) * rate + 0.5)
  if frames <= 0 then return end
  local mix = {}
  for c = 1, lanes do mix[c] = {} end
  local solo = false
  for _, t in ipairs(p.tracks) do if (t.info.I_SOLO or 0) > 0 then solo = true end end
  local master = level(p, p.master) * S.mix_gain
  for _, t in ipairs(p.tracks) do
    if (not solo or (t.info.I_SOLO or 0) > 0) and (t.info.B_MUTE or 0) == 0 then
      local track = level(p, t) * master
      for _, it in ipairs(t.items) do
        local tk = it.takes[1]
        local src = tk.source
        local pos, len = it.info.D_POSITION or 0, it.info.D_LENGTH or 0
        local offs, prate = tk.info.D_STARTOFFS or 0, tk.info.D_PLAYRATE or 1
        local vol = (tk.info.D_VOL or 1) * (it.info.D_VOL or 1) * track
        if (tk.info.D_PITCH or 0) ~= 0 then vol = vol * S.pitch_overshoot end
        local fi, fo = it.info.D_FADEINLEN or 0, it.info.D_FADEOUTLEN or 0
        for n = 1, frames do
          local t0 = from + (n - 1) / rate
          if t0 >= pos and t0 < pos + len then
            local u = t0 - pos
            local g = vol
            if fi > 0 and u < fi then g = g * u / fi end
            if fo > 0 and len - u < fo then g = g * (len - u) / fo end
            local idx = math.floor((offs + u * prate) * src.rate + 0.5) + 1
            for c = 1, lanes do
              local v = src.ch[math.min(c, src.channels)][idx] or 0
              mix[c][n] = (mix[c][n] or 0) + v * g
            end
          end
        end
      end
    end
  end
  if chans == 1 then
    local sum = {}
    for n = 1, frames do sum[n] = (mix[1][n] or 0) + (mix[2][n] or 0) end
    mix = { sum }
  end
  write_wav(folder .. "/" .. pattern .. ".wav", rate, chans, mix, frames)
end

-- REAPER starts a job with a new, empty project.
S.current = new_project("")
S.projects[1] = S.current

reaper = {}
local R = reaper

function R.get_action_context() return false, S.script, 0, 0, -1, -1, -1 end
function R.GetAppVersion() return S.version end
function R.RecursiveCreateDirectory(path) os.execute('mkdir -p "' .. path .. '"') return 1 end
-- The files and folders in a folder, as REAPER lists them: it keeps the
-- list it read, and index -1 makes it read the folder again. Plain Lua
-- can't list a folder, so the tests hand in LIST_FILES and LIST_DIRS.
local listed = {}
function R.EnumerateFiles(path, index)
  if index < 0 or not listed[path] then
    local names = {}
    for _, name in ipairs(LIST_FILES(path)) do names[#names + 1] = name end
    listed[path] = names
  end
  if index < 0 then return nil end
  return listed[path][index + 1]
end
local folders = {}
function R.EnumerateSubdirectories(path, index)
  if index < 0 or not folders[path] then
    local names = {}
    for _, name in ipairs(LIST_DIRS(path)) do names[#names + 1] = name end
    folders[path] = names
  end
  if index < 0 then return nil end
  return folders[path][index + 1]
end
function R.ShowMessageBox(msg) S.messages[#S.messages + 1] = msg return 1 end
function R.defer(fn) S.defers[#S.defers + 1] = fn end
function R.atexit(fn) S.exits[#S.exits + 1] = fn end
function R.time_precise() return S.clock end

function R.Main_openProject(name)
  local path = name:match("^noprompt:(.*)$")
  assert(path, "a prompt would block the job")
  local p = load(path)
  if not p then return end
  S.recent[#S.recent + 1] = path
  if not S.new_tabs then
    for i, q in ipairs(S.projects) do if q == S.current then table.remove(S.projects, i) break end end
  end
  S.projects[#S.projects + 1] = p
  S.current = p
end

function R.Main_SaveProject(p) save(project_of(p)) end
function R.EnumProjects(i)
  if i == -1 then return S.current, S.current and S.current.path end
  local p = S.projects[i + 1]
  if p then return p, p.path end
end
function R.SelectProjectInstance(p) S.current = p end
function R.IsProjectDirty(p) return project_of(p).dirty end
function R.GetProjectStateChangeCount(p) return project_of(p).count end
function R.GetProjectLength(p) return length(project_of(p)) end

local function touch(p) p.dirty = 1 p.count = p.count + 1 end
S.touch = touch

-- Close a tab as REAPER does, leaving an empty project if it was the last.
function S.close(p)
  for i, q in ipairs(S.projects) do if q == p then table.remove(S.projects, i) break end end
  S.closed[#S.closed + 1] = p.path
  if #S.projects == 0 then S.projects[1] = new_project("") end
  if S.current == p then S.current = S.projects[#S.projects] end
end

function R.GetSetProjectInfo(p, key, value, set)
  p = project_of(p)
  if set then p.info[key] = value touch(p) end
  return p.info[key] or 0
end
function R.GetSetProjectInfo_String(p, key, value, set)
  p = project_of(p)
  if set then p.sinfo[key] = value touch(p) end
  return true, p.sinfo[key] or ""
end

function R.InsertTrackAtIndex(i)
  local p = S.current
  table.insert(p.tracks, i + 1, { info = { I_SOLO = 0, B_MUTE = 0, I_NCHAN = 2 }, items = {} })
  touch(p)
end
function R.DeleteTrack(t)
  local p = S.current
  for i, q in ipairs(p.tracks) do if q == t then table.remove(p.tracks, i) touch(p) return end end
end
function R.GetTrack(_, i) return S.current.tracks[i + 1] end
function R.CountTracks() return #S.current.tracks end
function R.GetMasterTrack() return S.current.master end
function R.GetSetMediaTrackInfo_String(t, key, value, set)
  assert(key == "P_NAME")
  if set then t.name = value end
  return true, t.name or ""
end
function R.SetMediaTrackInfo_Value(t, key, value) t.info[key] = value touch(S.current) return true end
function R.GetMediaTrackInfo_Value(t, key) return t.info[key] or 0 end

function R.AddMediaItemToTrack(t)
  local it = { info = {}, takes = {}, track = t }
  t.items[#t.items + 1] = it
  touch(S.current)
  return it
end
function R.AddTakeToMediaItem(it)
  local tk = { info = { D_VOL = 1, D_PLAYRATE = 1, D_STARTOFFS = 0, D_PITCH = 0, B_PPITCH = 1 }, item = it }
  it.takes[#it.takes + 1] = tk
  return tk
end
function R.PCM_Source_CreateFromFile(path) return read_wav(path) end
function R.PCM_Source_Destroy() end
function R.SetMediaItemTake_Source(tk, src) tk.source = src return true end
function R.SetMediaItemInfo_Value(it, key, value) it.info[key] = value return true end
function R.SetMediaItemTakeInfo_Value(tk, key, value) tk.info[key] = value return true end
function R.UpdateItemInProject() end
function R.CountTrackMediaItems(t) return #t.items end
function R.GetTrackMediaItem(t, i) return t.items[i + 1] end
function R.GetActiveTake(it) return it.takes[1] end
function R.TakeIsMIDI() return false end
function R.GetMediaItemTake_Source(tk) return tk.source end
function R.GetMediaSourceParent() return nil end
function R.GetMediaSourceFileName(source) return source.path end

function R.CalculateNormalization(src, to, target)
  local peak, sum, count = 0, 0, 0
  for c = 1, src.channels do
    for _, v in ipairs(src.ch[c]) do
      peak = math.max(peak, math.abs(v))
      sum = sum + v * v
      count = count + 1
    end
  end
  local measure
  if to == 2 or to == 3 then measure = 20 * math.log(peak, 10)
  else measure = -0.691 + 10 * math.log(sum / count, 10) end
  return 10 ^ ((target - measure) / 20)
end

function R.Main_OnCommand(id)
  S.actions[#S.actions + 1] = id
  if id == 42230 then
    render(S.current)
  elseif id == 40860 then
    assert(S.current.dirty == 0, "closing the tab would ask to save")
    S.close(S.current)
  elseif id == 40004 then
    S.open_at_quit = {}
    for _, p in ipairs(S.projects) do
      assert(p.dirty == 0, "quit would ask to save")
      S.open_at_quit[#S.open_at_quit + 1] = p.path
    end
    S.quit = true
  end
end

-- Run the pending deferred calls once, as REAPER does on each timer tick.
function S.tick(seconds)
  S.clock = S.clock + (seconds or 0.5)
  local pending = S.defers
  S.defers = {}
  for _, fn in ipairs(pending) do fn() end
  return #S.defers
end

function S.exit()
  for _, fn in ipairs(S.exits) do fn() end
end
