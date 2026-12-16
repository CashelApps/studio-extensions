-- Shared helpers for the Bridge for REAPER scripts. Each tool script
-- loads this file, checks the job Studio handed it, does its work in
-- REAPER and writes a short answer. Written from REAPER's public
-- ReaScript documentation.
local J = {}

J.PLUGIN = "cashel.reaper-bridge"
J.TITLE = "Bridge for REAPER"
J.INVALID = "The sound hand-off is incomplete. Start the tool again from Studio."
J.MOST_BYTES = 128 * 1024 * 1024
J.MOST_OBJECTS = 16

local problem
local function check(ok, reason)
  if not ok then
    problem = reason or J.INVALID
    error(problem, 0)
  end
  return ok
end
J.check = check

function J.problem()
  return problem
end

local function normalized(path)
  if type(path) ~= "string" then return "" end
  return (path:gsub("\\", "/"):gsub("/+$", ""))
end
J.normalized = normalized

-- JSON, strictly: Studio writes plain JSON, so anything else is refused.
local ARRAY = {}
J.null = setmetatable({}, { __tostring = function() return "null" end })

function J.is_array(value)
  return type(value) == "table" and getmetatable(value) == ARRAY
end

function J.is_object(value)
  return type(value) == "table" and getmetatable(value) == nil and value ~= J.null
end

local escapes = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f",
  n = "\n", r = "\r", t = "\t" }

function J.decode(text)
  if type(text) ~= "string" then error(J.INVALID, 0) end
  local at, depth = 1, 0
  local function fail() error(J.INVALID, 0) end
  local function space() at = text:find("[^ \t\r\n]", at) or #text + 1 end
  local function str()
    local out = {}
    at = at + 1
    while true do
      local s = text:find("[\0-\31\"\\]", at)
      if not s then fail() end
      out[#out + 1] = text:sub(at, s - 1)
      local c = text:sub(s, s)
      if c == '"' then
        at = s + 1
        break
      elseif c ~= "\\" then
        fail()
      end
      local n = text:sub(s + 1, s + 1)
      if escapes[n] then
        out[#out + 1] = escapes[n]
        at = s + 2
      elseif n == "u" then
        local hex = text:match("^%x%x%x%x", s + 2)
        if not hex then fail() end
        local code = tonumber(hex, 16)
        at = s + 6
        if code >= 0xD800 and code <= 0xDBFF then
          local low = text:match("^\\u(%x%x%x%x)", at)
          if not low then fail() end
          local second = tonumber(low, 16)
          if second < 0xDC00 or second > 0xDFFF then fail() end
          code = 0x10000 + (code - 0xD800) * 0x400 + (second - 0xDC00)
          at = at + 6
        elseif code >= 0xDC00 and code <= 0xDFFF then
          fail()
        end
        out[#out + 1] = utf8.char(code)
      else
        fail()
      end
    end
    local result = table.concat(out)
    if not utf8.len(result) then fail() end
    return result
  end
  local function number()
    local start = at
    if text:sub(at, at) == "-" then at = at + 1 end
    local whole = text:match("^%d+", at)
    if not whole or (#whole > 1 and whole:sub(1, 1) == "0") then fail() end
    at = at + #whole
    local part = text:match("^%.%d+", at)
    if part then at = at + #part elseif text:sub(at, at) == "." then fail() end
    local power = text:match("^[eE][-+]?%d+", at)
    if power then at = at + #power elseif text:match("^[eE]", at) then fail() end
    local value = tonumber(text:sub(start, at - 1))
    if not value or value ~= value or value == math.huge or value == -math.huge then fail() end
    return value
  end
  local value
  local function list(open, close, item)
    depth = depth + 1
    if depth > 32 then fail() end
    at = at + 1
    space()
    if text:sub(at, at) == close then
      at = at + 1
    else
      while true do
        item()
        space()
        local c = text:sub(at, at)
        at = at + 1
        if c == close then break elseif c ~= "," then fail() end
      end
    end
    depth = depth - 1
  end
  function value()
    space()
    local c = text:sub(at, at)
    if c == "{" then
      local t = {}
      list("{", "}", function()
        space()
        if text:sub(at, at) ~= '"' then fail() end
        local key = str()
        space()
        if text:sub(at, at) ~= ":" then fail() end
        at = at + 1
        if t[key] ~= nil then fail() end
        t[key] = value()
      end)
      return t
    elseif c == "[" then
      local t = setmetatable({}, ARRAY)
      list("[", "]", function() t[#t + 1] = value() end)
      return t
    elseif c == '"' then
      return str()
    elseif text:sub(at, at + 3) == "true" then
      at = at + 4
      return true
    elseif text:sub(at, at + 4) == "false" then
      at = at + 5
      return false
    elseif text:sub(at, at + 3) == "null" then
      at = at + 4
      return J.null
    end
    return number()
  end
  local ok, result = pcall(function()
    local v = value()
    space()
    if at <= #text then fail() end
    return v
  end)
  if not ok then error(J.INVALID, 0) end
  return result
end

local function encode(value)
  local kind = type(value)
  if kind == "string" then
    return '"' .. value:gsub('[%c"\\]', function(c)
      if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" end
      return string.format("\\u%04x", c:byte())
    end) .. '"'
  elseif kind == "number" then
    check(value == value and value ~= math.huge and value ~= -math.huge)
    if math.type(value) == "integer" then return string.format("%d", value) end
    return string.format("%.17g", value)
  elseif kind == "boolean" then
    return tostring(value)
  elseif value == nil or value == J.null then
    return "null"
  end
  check(kind == "table")
  local out = {}
  if J.is_array(value) then
    for _, item in ipairs(value) do out[#out + 1] = encode(item) end
    return "[" .. table.concat(out, ",") .. "]"
  end
  local keys = {}
  for key in pairs(value) do
    check(type(key) == "string")
    keys[#keys + 1] = key
  end
  table.sort(keys)
  for _, key in ipairs(keys) do out[#out + 1] = encode(key) .. ":" .. encode(value[key]) end
  return "{" .. table.concat(out, ",") .. "}"
end
J.encode = encode

-- Files. Each write goes to a fresh file in this job's folder first and
-- is renamed into place, so nothing half-written is ever seen and no
-- link left in the work folder is written through.
local function read(path, limit)
  local file = io.open(path, "rb")
  if not file then return nil end
  local text = file:read(limit or "a")
  file:close()
  return text
end
J.read = read

function J.exists(path)
  local file = io.open(path, "rb")
  if file then file:close() end
  return file ~= nil
end

local staged = 0
local function stage(write)
  staged = staged + 1
  local path = J.folder .. "/staging-" .. staged
  local file = check(io.open(path, "wb"), "Could not write in Studio's job folder. Check file access.")
  local ok, written = pcall(write, file)
  local closed = file:close()
  check(ok and written and closed, "Could not finish writing a file. Check free disk space.")
  return path
end

function J.write(path, text)
  local temp = stage(function(file) return file:write(text) end)
  J.publish(temp, path)
end

function J.copy(source, destination)
  local input = check(io.open(source, "rb"), "Could not read Studio's sound file.")
  local ok, temp = pcall(stage, function(file)
    while true do
      local block = input:read(1048576)
      if not block then return true end
      if not file:write(block) then return false end
    end
  end)
  input:close()
  check(ok, problem)
  J.publish(temp, destination)
end

-- Rename into place. On Windows a rename cannot replace a file, so the
-- old one moves aside first and comes back if the rename fails.
function J.publish(path, destination)
  if os.rename(path, destination) then return end
  local aside = destination .. ".previous-" .. J.id
  check(J.exists(destination) and not J.exists(aside) and os.rename(destination, aside),
    "Could not move the previous file safely. Check file access.")
  if not os.rename(path, destination) then
    os.rename(aside, destination)
    check(false, "Could not replace the file. Check file access and try again.")
  end
  os.remove(aside)
end

function J.say(says)
  local ok = pcall(J.write, J.folder .. "/said.json", encode({ says = says }))
  return ok
end

function J.refuse(message)
  pcall(J.write, J.folder .. "/said.json", encode({ problem = message }))
end

-- WAV files: the header is walked the way Studio's import walks it, so a
-- file that passes here is complete and one Studio can read.
local FORMATS = { [1] = "int", [3] = "float" }

function J.wav(path)
  local file = io.open(path, "rb")
  if not file then return nil end
  local function done(result)
    file:close()
    return result
  end
  local size = file:seek("end")
  file:seek("set", 0)
  local head = file:read(12)
  if not size or size < 12 or size > J.MOST_BYTES or not head or #head ~= 12
    or head:sub(1, 4) ~= "RIFF" or head:sub(9, 12) ~= "WAVE"
    or string.unpack("<I4", head, 5) + 8 ~= size then
    return done(nil)
  end
  local at, chunks, shape, data, offset = 12, 0, nil, nil, nil
  while at < size do
    chunks = chunks + 1
    if chunks > 64 then return done(nil) end
    file:seek("set", at)
    local header = file:read(8)
    if not header or #header ~= 8 then return done(nil) end
    local id, length = header:sub(1, 4), string.unpack("<I4", header, 5)
    if at + 8 + length > size then return done(nil) end
    if id == "fmt " then
      if shape or length < 16 or length > 128 then return done(nil) end
      local body = file:read(length)
      local tag, channels, rate, _, align, bits = string.unpack("<I2I2I4I4I2I2", body)
      if tag == 0xFFFE and length >= 26 then tag = string.unpack("<I2", body, 25) end
      shape = { format = FORMATS[tag], channels = channels, rate = rate, align = align, bits = bits }
    elseif id == "data" then
      if data or length == 0 then return done(nil) end
      data, offset = length, at + 8
    end
    at = at + 8 + length + length % 2
    if at > size then return done(nil) end
  end
  if not shape or not data or not shape.format or shape.channels < 1 or shape.channels > 8
    or shape.rate < 1 or shape.rate > 192000 then
    return done(nil)
  end
  local width = shape.bits // 8
  local ints = { [8] = true, [16] = true, [24] = true, [32] = true }
  local floats = { [32] = true, [64] = true }
  if shape.bits % 8 ~= 0 or shape.align ~= width * shape.channels
    or (shape.format == "int" and not ints[shape.bits])
    or (shape.format == "float" and not floats[shape.bits]) then
    return done(nil)
  end
  shape.frames = data // shape.align
  shape.seconds = shape.frames / shape.rate
  shape.data, shape.offset, shape.bytes = data, offset, size
  return done(shape)
end

-- Every frame's loudest sample, from 0 to 1, read from the file itself.
function J.levels(path, shape, each)
  local file = check(io.open(path, "rb"), "Could not read Studio's sound file.")
  file:seek("set", shape.offset)
  local width = shape.bits // 8
  local code, scale, middle
  if shape.format == "float" then
    code = shape.bits == 32 and "<f" or "<d"
    scale, middle = 1, 0
  elseif shape.bits == 8 then
    code, scale, middle = "<I1", 128, 128
  else
    code = "<i" .. width
    scale, middle = 2 ^ (shape.bits - 1), 0
  end
  local frames_left, frame = shape.frames, 0
  local per_block = math.max(1, 65536 // shape.align)
  while frames_left > 0 do
    local count = math.min(per_block, frames_left)
    local block = file:read(count * shape.align)
    if not block or #block < count * shape.align then break end
    local at = 1
    for _ = 1, count do
      local loudest = 0
      for _ = 1, shape.channels do
        local sample = string.unpack(code, block, at)
        at = at + width
        local level = math.abs(sample - middle) / scale
        if level > loudest then loudest = level end
      end
      each(frame, loudest)
      frame = frame + 1
    end
    frames_left = frames_left - count
  end
  file:close()
end

function J.peak(path, shape)
  local peak = 0
  J.levels(path, shape, function(_, level)
    if level > peak then peak = level end
  end)
  return peak
end

function J.db(amplitude)
  if amplitude <= 0 then return -math.huge end
  return 20 * math.log(amplitude, 10)
end

function J.amplitude(db)
  return 10 ^ (db / 20)
end

-- Arguments. A missing or null argument takes its default; anything else
-- must be a number in range.
function J.number(arguments, name, default, low, high, words)
  local value = arguments[name]
  if value == nil or value == J.null then return default end
  check(type(value) == "number" and value >= low and value <= high, words)
  return value
end

local function plain(value)
  return type(value) == "string" and #value >= 1 and #value <= 64 and value:match("^[%w_%-]+$") ~= nil
end
J.plain = plain

local function reserved(name)
  local key = name:lower()
  return key == "con" or key == "prn" or key == "aux" or key == "nul"
    or key:match("^com%d$") or key:match("^lpt%d$")
end

-- The job Studio handed this script: its folder, its file and its sounds,
-- all checked before anything changes.
function J.start(tool, way)
  local env = os.getenv("CASHEL_BRIDGE_JOB")
  local folder = normalized(env)
  local root, id = folder:match("^(.*)/jobs/([0-9a-f]+)$")
  check(root and #id == 24 and (root:match("^/") or root:match("^%a:/")),
    "Start this tool from Studio with its assigned job folder.")
  J.folder, J.id, J.root = folder, id, root
  local text = read(folder .. "/job.json", 2097153)
  check(text and #text <= 2097152)
  local read_ok, job = pcall(J.decode, text)
  check(read_ok and J.is_object(job) and job.layout == 1 and job.job == id and job.plugin == J.PLUGIN
    and job.tool == tool and job.way == way and plain(job.game)
    and J.is_object(job.arguments) and J.is_array(job.objects))
  check(#job.objects >= 1 and #job.objects <= J.MOST_OBJECTS,
    "Choose from 1 to 16 sounds and start the tool again.")
  check(type(job.work) == "string" and normalized(job.work) == root .. "/work/" .. J.PLUGIN .. "/" .. job.game)
  job.work = normalized(job.work)
  local seen = {}
  for _, item in ipairs(job.objects) do
    check(J.is_object(item) and item.kind == "sound" and plain(item.asset) and not reserved(item.asset)
      and not seen[item.asset], "Choose sounds or music only, each once, and start the tool again.")
    seen[item.asset] = true
    check(item.link == job.game .. "/" .. item.asset and type(item.name) == "string"
      and item.file == "out/" .. item.asset .. ".wav" and item.back == "back/" .. item.asset .. ".wav"
      and (item.content == nil or type(item.content) == "string"))
    item.path = folder .. "/" .. item.file
    item.shape = check(J.wav(item.path), "Studio's copy of " .. J.label(item) .. " is missing or is not a WAV file it can read.")
  end
  reaper.RecursiveCreateDirectory(folder .. "/back", 0)
  reaper.RecursiveCreateDirectory(folder .. "/render", 0)
  return job
end

-- Text from the game or a project, made safe and short for a message.
function J.words(text)
  text = (tostring(text):gsub("%c", " "):gsub("^%s+", ""):gsub("%s+$", ""))
  if utf8.len(text) and utf8.len(text) > 80 then text = text:sub(1, utf8.offset(text, 78) - 1) .. "..." end
  return text
end

function J.label(item)
  return J.words(type(item.name) == "string" and item.name ~= "" and item.name or item.asset)
end

function J.find(job, asset)
  for _, item in ipairs(job.objects) do
    if item.asset == asset then return item end
  end
end

-- A tool that starts from one sound (`asset`) and fills others (`assets`),
-- which the assistant made first as copies of it.
function J.pick(job, words)
  local args = job.arguments
  local source = plain(args.asset) and J.find(job, args.asset)
  check(source, words)
  local names = args.assets
  check(J.is_array(names) and #names >= 1 and #names <= J.MOST_OBJECTS - 1,
    "Name from 1 to 15 sounds to fill as assets, each a copy made first.")
  local targets, seen = {}, { [source.asset] = true }
  for _, name in ipairs(names) do
    local item = plain(name) and not seen[name] and J.find(job, name)
    check(item, "List each sound in assets once, and never the one you start from.")
    seen[name] = true
    targets[#targets + 1] = item
  end
  return source, targets
end

-- REAPER itself: version 7 or newer, with every function these scripts use.
local NEEDS = { "AddMediaItemToTrack", "AddTakeToMediaItem", "PCM_Source_CreateFromFile",
  "SetMediaItemTake_Source", "SetMediaItemInfo_Value", "SetMediaItemTakeInfo_Value",
  "GetSetProjectInfo", "GetSetProjectInfo_String", "GetSetMediaTrackInfo_String",
  "SetMediaTrackInfo_Value", "GetMediaTrackInfo_Value", "InsertTrackAtIndex", "GetTrack",
  "CountTracks", "GetMasterTrack", "Main_OnCommand", "Main_openProject", "Main_SaveProject",
  "EnumProjects", "IsProjectDirty", "RecursiveCreateDirectory", "UpdateItemInProject",
  "CalculateNormalization", "GetProjectLength", "defer", "atexit", "ShowMessageBox",
  "time_precise", "SelectProjectInstance", "GetProjectStateChangeCount" }

function J.check_reaper()
  local version = reaper.GetAppVersion and reaper.GetAppVersion() or ""
  local major = tonumber(version:match("^(%d+)%."))
  check(major and major >= 7, "Bridge for REAPER needs REAPER 7 or newer. Update REAPER and try again.")
  for _, name in ipairs(NEEDS) do
    check(type(reaper[name]) == "function",
      "This copy of REAPER has no " .. name .. ". Update REAPER and try again.")
  end
end

-- A project of its own for a background job, in the job's folder, so the
-- person's own projects are never opened or changed.
J.ACTION_RENDER = 42230 -- File: Render project, using the most recent render settings, auto-close render dialog
J.ACTION_QUIT = 40004 -- File: Quit REAPER
J.BLANK = '<REAPER_PROJECT 0.1 "7.0" 0\n>\n'

function J.new_project(name, rate)
  local path = J.folder .. "/" .. name .. ".rpp"
  J.write(path, J.BLANK)
  J.open(path)
  if rate then
    reaper.GetSetProjectInfo(0, "PROJECT_SRATE", rate, true)
    reaper.GetSetProjectInfo(0, "PROJECT_SRATE_USE", 1, true)
  end
  return path
end

function J.track(index, name, channels)
  reaper.InsertTrackAtIndex(index, false)
  local track = check(reaper.GetTrack(0, index), "REAPER could not add a track.")
  if name then reaper.GetSetMediaTrackInfo_String(track, "P_NAME", name, true) end
  local lanes = math.max(2, channels + channels % 2)
  reaper.SetMediaTrackInfo_Value(track, "I_NCHAN", lanes)
  local master = reaper.GetMasterTrack(0)
  if reaper.GetMediaTrackInfo_Value(master, "I_NCHAN") < lanes then
    reaper.SetMediaTrackInfo_Value(master, "I_NCHAN", lanes)
  end
  return track
end

-- One take of a sound file on a track: `from` seconds into the file,
-- `length` seconds long, placed `at` seconds into the project.
function J.place(track, path, at, from, length)
  local item = check(reaper.AddMediaItemToTrack(track), "REAPER could not add the sound.")
  local take = check(reaper.AddTakeToMediaItem(item), "REAPER could not add the sound.")
  local source = check(reaper.PCM_Source_CreateFromFile(path), "REAPER could not read the sound.")
  reaper.SetMediaItemTake_Source(take, source)
  reaper.SetMediaItemInfo_Value(item, "D_POSITION", at)
  reaper.SetMediaItemInfo_Value(item, "D_LENGTH", length)
  reaper.SetMediaItemTakeInfo_Value(take, "D_STARTOFFS", from)
  -- No fades of its own, and no automatic ones (-1), until asked for.
  for key, value in pairs({ D_FADEINLEN = 0, D_FADEOUTLEN = 0, D_FADEINLEN_AUTO = -1, D_FADEOUTLEN_AUTO = -1 }) do
    reaper.SetMediaItemInfo_Value(item, key, value)
  end
  reaper.UpdateItemInProject(item)
  return item, take, source
end

function J.fades(item, fade_in, fade_out, shape)
  reaper.SetMediaItemInfo_Value(item, "D_FADEINLEN", fade_in)
  reaper.SetMediaItemInfo_Value(item, "D_FADEOUTLEN", fade_out)
  reaper.SetMediaItemInfo_Value(item, "C_FADEINSHAPE", shape or 0)
  reaper.SetMediaItemInfo_Value(item, "C_FADEOUTSHAPE", shape or 0)
  reaper.UpdateItemInProject(item)
end

-- Render the project's master mix between two times into this job's
-- render folder, as a WAV, and check the whole file arrived.
function J.render(name, from, to, rate, channels)
  local folder = J.folder .. "/render"
  local target = folder .. "/" .. name .. ".wav"
  os.remove(target)
  local text, number = reaper.GetSetProjectInfo_String, reaper.GetSetProjectInfo
  text(0, "RENDER_FILE", folder, true)
  text(0, "RENDER_PATTERN", name, true)
  text(0, "RENDER_FORMAT", "evaw", true)
  number(0, "RENDER_SETTINGS", 0, true)
  number(0, "RENDER_BOUNDSFLAG", 0, true)
  number(0, "RENDER_STARTPOS", from, true)
  number(0, "RENDER_ENDPOS", to, true)
  number(0, "RENDER_SRATE", rate, true)
  number(0, "RENDER_CHANNELS", channels, true)
  number(0, "RENDER_TAILFLAG", 0, true)
  number(0, "RENDER_ADDTOPROJ", 0, true)
  number(0, "RENDER_DITHER", 0, true)
  number(0, "RENDER_NORMALIZE", 0, true)
  reaper.Main_OnCommand(J.ACTION_RENDER, 0)
  local shape = check(J.wav(target), "REAPER did not finish writing the sound. Check its render settings and try again.")
  return target, shape
end

-- Hand a finished file to Studio: it reads whatever is in back/.
function J.give_back(path, item)
  J.publish(path, J.folder .. "/" .. item.back)
end

-- The project Studio linked to a sound, and the note saying which copy
-- of the sound it was made from: reopened only while that is still the
-- game's copy.
function J.still_ours(item, kept, note)
  if not item.content or item.content == "" or not J.exists(kept) then return false end
  local text = read(note, 4097)
  if not text or #text > 4096 then return false end
  local ok, value = pcall(J.decode, text)
  return ok and J.is_object(value) and value.content == item.content
end

-- REAPER may spell a path with other slashes or letter case, so two paths
-- name the same file when their last four parts match: they are always in
-- Studio's own job or work folders.
local function tail(path)
  local parts = {}
  for part in normalized(path):lower():gmatch("[^/]+") do parts[#parts + 1] = part end
  return table.concat(parts, "/", math.max(1, #parts - 3))
end

function J.same_file(a, b)
  return type(a) == "string" and a ~= "" and tail(a) == tail(b)
end

function J.open(path)
  reaper.Main_openProject("noprompt:" .. path)
  local project, open = reaper.EnumProjects(-1)
  check(project and J.same_file(open, path), "REAPER could not open the project. Check the work folder and try again.")
  return project
end

-- Files a job made only for itself, removed once REAPER has let go of them.
J.leftovers = {}

-- Leave REAPER with nothing unsaved, so it can quit without asking.
function J.finish()
  pcall(function()
    local blank = J.folder .. "/closing.rpp"
    J.write(blank, J.BLANK)
    reaper.Main_openProject("noprompt:" .. blank)
  end)
  for _, path in ipairs(J.leftovers) do os.remove(path) end
  reaper.Main_OnCommand(J.ACTION_QUIT, 0)
end

-- Run a background job: check everything, do it, say what happened and
-- always quit, so a hidden REAPER never waits on a question.
function J.run(tool, work)
  local ok, says = pcall(function()
    local job = J.start(tool, "job")
    J.check_reaper()
    return work(job)
  end)
  if ok then
    J.say(says)
  elseif J.folder then
    J.refuse(problem or "REAPER could not finish the job. Check the sound and try again.")
  end
  J.finish()
end

function J.seconds(value)
  if value >= 10 then return string.format("%.1f s", value) end
  return string.format("%.3f s", value)
end

return J
