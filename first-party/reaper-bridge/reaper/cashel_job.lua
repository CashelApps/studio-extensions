-- Shared helpers for the Bridge for REAPER scripts. Each tool script
-- loads this file, checks the job Studio handed it, does its work in
-- REAPER and writes a short answer. Written for REAPER's ReaScript API.
local J = {}

J.PLUGIN = "cashel.reaper-bridge"
J.TITLE = "Bridge for REAPER"
J.INVALID = "The sound hand-off is incomplete. Start the tool again from Studio."
J.MOST_BYTES = 128 * 1024 * 1024
J.MOST_OBJECTS = 16
-- How much sound one background call takes, so it finishes well inside
-- the five minutes Studio gives it: 20 minutes of sound in all, and fewer
-- samples than 20 minutes of 48 kHz stereo.
J.MOST_SECONDS = 20 * 60
J.MOST_SAMPLES = 20 * 60 * 48000 * 2
-- The time a call may take before it stops and changes nothing, leaving
-- room to close REAPER before Studio's own limit.
J.SECONDS = 240
-- How near a render's level must be to the one asked for, in dB, and the
-- loudest a tool that changes pitch or speed lets a sound be.
J.TOLERANCE = 0.1
J.FULL = 0.98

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

function J.array(list)
  return setmetatable(list or {}, ARRAY)
end

-- A short fingerprint of some bytes, to tell whether a saved project
-- changed since it was last sent: 64-bit FNV-1a, which Lua 5.4's
-- integers, wrapping at 64 bits, work out exactly. That is enough for
-- this. The project is the person's own, not made to fool it. No two
-- different bytes give the same fingerprint at any step, so two files of
-- the same length that differ in one byte always get different ones. Any
-- other two match by chance about once in 2^64 times, and then a save
-- isn't sent until the next one.
local FNV_START, FNV_PRIME = 0xcbf29ce484222325, 0x100000001b3

local function fnv(h, text)
  local byte, p, n = string.byte, FNV_PRIME, #text
  local last = n - n % 8
  for i = 1, last, 8 do
    local a, b, c, d, e, f, g, k = byte(text, i, i + 7)
    h = ((((((((h ~ a) * p ~ b) * p ~ c) * p ~ d) * p ~ e) * p ~ f) * p ~ g) * p ~ k) * p
  end
  for i = last + 1, n do h = (h ~ byte(text, i)) * p end
  return h
end

function J.hash(text)
  return string.format("%016x", fnv(FNV_START, text))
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

-- Whether something is at `path`. A file that is there but can't be
-- opened for now, through its permissions or another program holding it
-- (a virus checker or a sync app), counts as there, so it is never taken
-- for missing and replaced. Only "no such file" (error 2) counts as gone.
local NO_SUCH_FILE = 2

function J.exists(path)
  local file, _, code = io.open(path, "rb")
  if file then
    file:close()
    return true
  end
  return code ~= NO_SUCH_FILE
end

-- The fingerprint of a file, read a block at a time, so a project of any
-- size is never held whole. Gives false when there is no such file, and
-- nil and "unreadable" when it is there but can't be read.
function J.hash_file(path)
  local file, _, code = io.open(path, "rb")
  if not file then
    if code == NO_SUCH_FILE then return false end
    return nil, "unreadable"
  end
  local h = FNV_START
  while true do
    local block, failed = file:read(1048576)
    if not block then
      file:close()
      if failed then return nil, "unreadable" end
      return string.format("%016x", h)
    end
    h = fnv(h, block)
  end
end

-- The most of one REAPER project the bridge reads whole, when it looks
-- through the work folder's projects for the sounds they name.
J.MOST_PROJECT_BYTES = 32 * 1024 * 1024

-- Read a REAPER project whole. Gives its text; false when there is no
-- such file; or nil and why: "big" past J.MOST_PROJECT_BYTES, or
-- "unreadable" when it is there but can't be read.
function J.read_project(path)
  local file, _, code = io.open(path, "rb")
  if not file then
    if code == NO_SUCH_FILE then return false end
    return nil, "unreadable"
  end
  local size = file:seek("end")
  if size and size > J.MOST_PROJECT_BYTES then
    file:close()
    return nil, "big"
  end
  local text = size and file:seek("set", 0) and file:read(J.MOST_PROJECT_BYTES + 1)
  file:close()
  if size == 0 then return "" end
  if not text then return nil, "unreadable" end
  if #text > J.MOST_PROJECT_BYTES then return nil, "big" end
  return text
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

function J.copy(source, destination, unreadable)
  local input = check(io.open(source, "rb"), unreadable or "Could not read Studio's sound file.")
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
-- file that passes here is complete and one Studio can read. A file over
-- the size this bridge takes gives nil and "big".
local FORMATS = { [1] = "int", [3] = "float" }

function J.wav(path)
  local file = io.open(path, "rb")
  if not file then return nil end
  local function done(result, why)
    file:close()
    return result, why
  end
  local size = file:seek("end")
  if size and size > J.MOST_BYTES then return done(nil, "big") end
  file:seek("set", 0)
  local head = file:read(12)
  if not size or size < 12 or not head or #head ~= 12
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

-- How a sample is stored: its string.pack code, its width in bytes, and
-- the scale and middle that turn it into a level from -1 to 1.
local function codec(shape)
  local width = shape.bits // 8
  if shape.format == "float" then return shape.bits == 32 and "<f" or "<d", width, 1, 0 end
  if shape.bits == 8 then return "<I1", 1, 128, 128 end
  return "<i" .. width, width, 2 ^ (shape.bits - 1), 0
end

-- A level from -1 to 1 as a stored sample, rounded and held in range.
local function encoder(shape)
  local code, _, scale, middle = codec(shape)
  if shape.format == "float" then
    return function(value) return string.pack(code, value) end
  end
  local low, high = -scale, scale - 1
  return function(value)
    local n = math.floor(value * scale + 0.5)
    if n < low then n = low elseif n > high then n = high end
    return string.pack(code, math.tointeger(n + middle))
  end
end

-- Every frame's loudest sample, from 0 to 1, read from the file itself:
-- `count` frames from frame `first`, or the whole file.
function J.levels(path, shape, each, first, count)
  first = math.max(0, math.min(first or 0, shape.frames))
  count = math.max(0, math.min(count or shape.frames, shape.frames - first))
  local file = check(io.open(path, "rb"), "Could not read Studio's sound file.")
  file:seek("set", shape.offset + first * shape.align)
  local code, width, scale, middle = codec(shape)
  local frames_left, frame = count, first
  local per_block = math.max(1, 65536 // shape.align)
  while frames_left > 0 do
    local block_frames = math.min(per_block, frames_left)
    local block = file:read(block_frames * shape.align)
    if not block or #block < block_frames * shape.align then break end
    local at = 1
    for _ = 1, block_frames do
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
    frames_left = frames_left - block_frames
  end
  file:close()
end

function J.peak(path, shape, first, count)
  local peak = 0
  J.levels(path, shape, function(_, level)
    if level > peak then peak = level end
  end, first, count)
  return peak
end

-- A WAV file's header for `frames` frames of plain samples.
function J.header(format, channels, rate, bits, frames)
  local align = channels * bits // 8
  local data = frames * align
  local fmt = string.pack("<I2I2I4I4I2I2", format == "float" and 3 or 1, channels, rate, rate * align, align, bits)
  return "RIFF" .. string.pack("<I4", 4 + 8 + #fmt + 8 + data + data % 2) .. "WAVE"
    .. "fmt " .. string.pack("<I4", #fmt) .. fmt .. "data" .. string.pack("<I4", data)
end

-- Fold a two-channel file to one channel in place, each sample the
-- average of the two, so a mono sound comes out of a stereo mix at the
-- level it went in, whatever REAPER's own downmix would do. With
-- `only_same` it is folded only when both channels are the same all
-- through, and otherwise left as it is. Returns the new shape, or nil
-- when it was left.
function J.fold(path, shape, only_same)
  check(shape.channels == 2, "REAPER rendered an unexpected number of channels.")
  local code, width = codec(shape)
  local pair = code .. code:sub(2)
  local float = shape.format == "float"
  local input = check(io.open(path, "rb"), "Could not read the sound REAPER made.")
  input:seek("set", shape.offset)
  local same = true
  local ok, temp = pcall(stage, function(file)
    if not file:write(J.header(shape.format, 1, shape.rate, shape.bits, shape.frames)) then return false end
    local left = shape.frames
    local per_block = math.max(1, 65536 // shape.align)
    while left > 0 do
      local count = math.min(per_block, left)
      local block = input:read(count * shape.align)
      if not block or #block < count * shape.align then return false end
      local out, at = {}, 1
      for n = 1, count do
        local a, b
        a, b, at = string.unpack(pair, block, at)
        if a ~= b then
          same = false
          if only_same then return true end
        end
        out[n] = string.pack(code, float and (a + b) / 2 or (a + b) // 2)
      end
      if not file:write(table.concat(out)) then return false end
      left = left - count
    end
    if shape.frames * width % 2 == 1 and not file:write("\0") then return false end
    return true
  end)
  input:close()
  check(ok, problem)
  if only_same and not same then
    os.remove(temp)
    return nil
  end
  J.publish(temp, path)
  return check(J.wav(path), "Could not finish writing a file. Check free disk space.")
end

-- Make the file at `path` loop, in place: its last `fade` frames are laid
-- over its first ones with a crossfade, so it comes out `fade` frames
-- shorter and its end runs straight on into its start. The crossfade
-- keeps the level even by first measuring how alike the two parts are:
-- equal power where they are unrelated, as in wind, rain or a crowd,
-- equal gain where they are the same, as in a steady hum in step with
-- itself, and the blend between for parts partly alike. Two parts out of
-- step, where one rises as the other falls, still dip in the middle; no
-- crossfade can help that, and moving the loop's end would take a loop
-- cut to the beat off it, so the likeness is given back for the tool to
-- report. If the blend would pass full scale, the whole loop is turned
-- down to stay under it. Only its first `frames` frames are used, when
-- given. Returns the new shape, how many dB it was turned down and how
-- alike the parts were, from -1 to 1.
function J.loop(path, shape, fade, frames)
  local length = math.min(shape.frames, frames or shape.frames) - fade
  check(fade >= 1 and length >= fade, "The crossfade is too long for this sound.")
  local code, width, scale, middle = codec(shape)
  local channels = shape.channels
  -- Every sample of the two parts, start (x) and end (y), with the gains
  -- for that frame.
  local function walk(gains, each)
    local head = check(io.open(path, "rb"), "Could not read the sound REAPER made.")
    local tail = check(io.open(path, "rb"), "Could not read the sound REAPER made.")
    head:seek("set", shape.offset)
    tail:seek("set", shape.offset + length * shape.align)
    local per_block = math.max(1, 65536 // shape.align)
    local done = 0
    while done < fade do
      local count = math.min(per_block, fade - done)
      local a = head:read(count * shape.align)
      local b = tail:read(count * shape.align)
      if not a or not b or #a < count * shape.align or #b < count * shape.align then
        head:close()
        tail:close()
        check(false, "Could not read the sound REAPER made.")
      end
      local at = 1
      for n = done, done + count - 1 do
        local rise, fall = gains(n)
        for c = 1, channels do
          local x = (string.unpack(code, a, at) - middle) / scale
          local y = (string.unpack(code, b, at) - middle) / scale
          at = at + width
          each(x, y, rise, fall, c)
        end
      end
      done = done + count
    end
    head:close()
    tail:close()
  end
  -- How alike the parts are: 1 when the same, 0 when unrelated and below
  -- 0 when out of step. Each channel's own average is taken away first,
  -- so a steady offset in the sound doesn't count as alike. The blend
  -- takes parts out of step as unrelated.
  local sx, sy, sxy, sxx, syy = {}, {}, {}, {}, {}
  for c = 1, channels do sx[c], sy[c], sxy[c], sxx[c], syy[c] = 0, 0, 0, 0, 0 end
  walk(function() return 1, 1 end, function(x, y, _, _, c)
    sx[c], sy[c], sxy[c], sxx[c], syy[c] = sx[c] + x, sy[c] + y, sxy[c] + x * y, sxx[c] + x * x, syy[c] + y * y
  end)
  local xy, xx, yy = 0, 0, 0
  for c = 1, channels do
    xy = xy + sxy[c] - sx[c] * sy[c] / fade
    xx = xx + sxx[c] - sx[c] * sx[c] / fade
    yy = yy + syy[c] - sy[c] * sy[c] / fade
  end
  local likeness = 0
  if xx > 1e-12 * fade and yy > 1e-12 * fade then likeness = math.max(-1, math.min(1, xy / math.sqrt(xx * yy))) end
  local alike = math.max(0, likeness)
  -- Gains that keep rise^2 + fall^2 + 2 * alike * rise * fall at 1: the
  -- sine and cosine of an equal-power fade when alike is 0, and two that
  -- add up to 1 when it is 1.
  local function gains(n)
    local angle = math.pi / 2 * (n + 0.5) / fade
    local odd = (math.sin(angle) - math.cos(angle)) / 2
    local even = math.sqrt(math.max(0, (1 - 2 * odd * odd * (1 - alike)) / (2 * (1 + alike))))
    return even + odd, even - odd
  end
  local function blend(each)
    walk(gains, function(x, y, rise, fall) each(x * rise + y * fall) end)
  end
  local peak = J.peak(path, shape, fade, length - fade)
  blend(function(value) if math.abs(value) > peak then peak = math.abs(value) end end)
  local gain = peak > 1 and J.FULL / peak or 1
  local pack = encoder(shape)
  local ok, temp = pcall(stage, function(file)
    if not file:write(J.header(shape.format, channels, shape.rate, shape.bits, length)) then return false end
    local out, written = {}, true
    blend(function(value)
      out[#out + 1] = pack(value * gain)
      if #out >= 16384 then
        written = file:write(table.concat(out)) and written
        out = {}
      end
    end)
    if not (file:write(table.concat(out)) and written) then return false end
    local input = io.open(path, "rb")
    if not input then return false end
    input:seek("set", shape.offset + fade * shape.align)
    local left = length - fade
    local per_block = math.max(1, 65536 // shape.align)
    while left > 0 do
      local count = math.min(per_block, left)
      local block = input:read(count * shape.align)
      if not block or #block < count * shape.align then
        input:close()
        return false
      end
      if gain ~= 1 then
        local parts, at = {}, 1
        for n = 1, count * channels do
          local value = (string.unpack(code, block, at) - middle) / scale
          at = at + width
          parts[n] = pack(value * gain)
        end
        block = table.concat(parts)
      end
      if not file:write(block) then
        input:close()
        return false
      end
      left = left - count
    end
    input:close()
    if length * shape.align % 2 == 1 and not file:write("\0") then return false end
    return true
  end)
  check(ok, problem)
  J.publish(temp, path)
  return check(J.wav(path), "Could not finish writing a file. Check free disk space."), J.db(gain), likeness
end

-- Parts of a loop this far out of step, or further, dip by about 1.5 dB
-- or more in the middle of the crossfade, and the tool says so.
J.OUT_OF_STEP = -0.3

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
  check(text, "REAPER could not read the job Studio handed it. Check that REAPER may read Studio's folder.")
  check(#text <= 2097152)
  local read_ok, job = pcall(J.decode, text)
  check(read_ok and J.is_object(job) and job.layout == 1 and job.job == id and job.plugin == J.PLUGIN
    and job.tool == tool and job.way == way and plain(job.game)
    and J.is_object(job.arguments) and J.is_array(job.objects))
  check(#job.objects >= 1 and #job.objects <= J.MOST_OBJECTS,
    "Choose from 1 to 16 sounds and start the tool again.")
  check(type(job.work) == "string" and normalized(job.work) == root .. "/work/" .. J.PLUGIN .. "/" .. job.game)
  job.work = normalized(job.work)
  local seen, seconds, samples = {}, 0, 0
  for _, item in ipairs(job.objects) do
    check(J.is_object(item) and item.kind == "sound" and plain(item.asset) and not reserved(item.asset)
      and not seen[item.asset], "Choose sounds or music only, each once, and start the tool again.")
    seen[item.asset] = true
    check(item.link == job.game .. "/" .. item.asset and type(item.name) == "string"
      and item.file == "out/" .. item.asset .. ".wav" and item.back == "back/" .. item.asset .. ".wav"
      and (item.content == nil or type(item.content) == "string"))
    item.path = folder .. "/" .. item.file
    local shape, why = J.wav(item.path)
    check(why ~= "big", J.label(item) .. " is bigger than 128 MB, more than Bridge for REAPER takes.")
    item.shape = check(shape, "Studio's copy of " .. J.label(item) .. " is missing or is not a WAV file it can read.")
    seconds = seconds + shape.seconds
    samples = samples + shape.frames * shape.channels
  end
  -- A background call works through every sound in pure Lua as well as
  -- in REAPER, so it takes only as much as it can finish in time.
  check(way ~= "job" or (seconds <= J.MOST_SECONDS and samples <= J.MOST_SAMPLES), string.format(
    "These sounds are %.1f minutes long in all, more than one call can work through in time: at most "
    .. "20 minutes of sound, and less at a high sample rate or with many channels. Send fewer sounds in each call.",
    seconds / 60))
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
  "time_precise", "SelectProjectInstance", "GetProjectStateChangeCount", "EnumerateFiles",
  "EnumerateSubdirectories", "DeleteTrack", "CountTrackMediaItems", "GetTrackMediaItem",
  "GetActiveTake", "TakeIsMIDI", "GetMediaItemTake_Source", "GetMediaSourceParent", "GetMediaSourceFileName" }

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
-- person's own projects are never opened or changed. Its pan law is set
-- to 0 dB, so a sound in the middle of a track plays at the level it has.
J.ACTION_RENDER = 42230 -- File: Render project, using the most recent render settings, auto-close render dialog
J.ACTION_CLOSE = 40860 -- File: Close current project tab
J.ACTION_QUIT = 40004 -- File: Quit REAPER
J.BLANK = '<REAPER_PROJECT 0.1 "7.0" 0\n  PANLAW 1\n  PANMODE 3\n>\n'
-- The parts of a project's render settings that choose what is rendered
-- (stems, selected items or tracks, razor edits, the render matrix):
-- cleared so a render is always of the master mix. Others are kept.
J.RENDER_SOURCE_BITS = 1 | 2 | 4 | 8 | 16 | 32 | 64 | 128 | 8192 | 16384

-- A background call's own project serves the whole call: it is emptied
-- for each sound, so a call adds one project to REAPER's list of recent
-- ones, not one for every sound.
function J.new_project(name, rate)
  local path = J.folder .. "/" .. name .. ".rpp"
  local project = J.scratch == path and J.project_at(path)
  if project then
    reaper.SelectProjectInstance(project)
    for i = reaper.CountTracks(0) - 1, 0, -1 do reaper.DeleteTrack(reaper.GetTrack(0, i)) end
    check(reaper.CountTracks(0) == 0, "REAPER could not clear its working project. Try again.")
  else
    J.write(path, J.BLANK)
    J.open(path)
    J.scratch = path
  end
  if rate then
    reaper.GetSetProjectInfo(0, "PROJECT_SRATE", rate, true)
    reaper.GetSetProjectInfo(0, "PROJECT_SRATE_USE", 1, true)
  end
  return path
end

-- A track at its full level, panned to the middle with a 0 dB pan law,
-- as is the master it plays through.
local function level(track)
  reaper.SetMediaTrackInfo_Value(track, "D_VOL", 1)
  reaper.SetMediaTrackInfo_Value(track, "D_PAN", 0)
  reaper.SetMediaTrackInfo_Value(track, "D_PANLAW", 1)
end

function J.track(index, name, channels)
  reaper.InsertTrackAtIndex(index, false)
  local track = check(reaper.GetTrack(0, index), "REAPER could not add a track.")
  if name then reaper.GetSetMediaTrackInfo_String(track, "P_NAME", name, true) end
  local lanes = math.max(2, channels + channels % 2)
  reaper.SetMediaTrackInfo_Value(track, "I_NCHAN", lanes)
  level(track)
  local master = reaper.GetMasterTrack(0)
  if reaper.GetMediaTrackInfo_Value(master, "I_NCHAN") < lanes then
    reaper.SetMediaTrackInfo_Value(master, "I_NCHAN", lanes)
  end
  level(master)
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
-- render folder, as a WAV, and check the whole file arrived. One channel
-- is rendered as two and folded here, so the downmix is known.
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
  number(0, "RENDER_CHANNELS", math.max(2, channels), true)
  number(0, "RENDER_TAILFLAG", 0, true)
  number(0, "RENDER_ADDTOPROJ", 0, true)
  number(0, "RENDER_DITHER", 0, true)
  number(0, "RENDER_NORMALIZE", 0, true)
  reaper.Main_OnCommand(J.ACTION_RENDER, 0)
  local shape, why = J.wav(target)
  check(why ~= "big", "The sound REAPER made is bigger than 128 MB, more than Bridge for REAPER sends back. "
    .. "Choose a shorter part and try again.")
  check(shape, "REAPER did not finish writing the sound. Check its render settings and try again.")
  if channels == 1 and shape.channels == 2 then shape = J.fold(target, shape) end
  check(shape.channels == channels, "REAPER rendered an unexpected number of channels.")
  return target, shape
end

-- Render with `take` at `gain`, then hold the result to what was asked.
-- `compare`, when given, is a stretch of the render (`at` and `count`, in
-- frames, the whole render when left out) and the peak the source had
-- over it: the render's peak there must match `peak` times the gain to
-- within 0.1 dB. With `level = false` it only has to be heard, for a
-- change such as a pitch shift that moves the peak. A render that comes
-- out silent where the source isn't is refused at once. `ceiling`, when
-- given, is the loudest the whole render may be: over it, the level asked
-- for is turned down. Either way it is put right with a few more renders
-- at most, and refused if it can't be. Returns the render, its shape, the
-- level it ended at (1 is the source's own) and its peak.
function J.settle(item, take, gain, render, compare, ceiling)
  local wanted = gain
  for _ = 1, 5 do
    reaper.SetMediaItemTakeInfo_Value(take, "D_VOL", gain)
    local made, shape = render()
    local peak = J.peak(made, shape)
    local off
    if compare and compare.peak * wanted >= J.amplitude(-60) then
      local at, count = compare.at or 0, compare.count or shape.frames
      local got = peak
      if at > 0 or count < shape.frames then got = J.peak(made, shape, at, count) end
      check(got > 0, J.label(item) .. " came out of REAPER silent, so nothing was changed. Check that REAPER can read Studio's folder, then try again.")
      if compare.level ~= false then off = got / (compare.peak * wanted) end
    end
    if off and math.abs(J.db(off)) > J.TOLERANCE then
      gain = gain / off
    elseif ceiling and peak > ceiling then
      -- A sample held at full scale hides how far over it went.
      local down = peak >= 0.999 and 0.5 or ceiling / peak
      gain, wanted = gain * down, wanted * down
    else
      return made, shape, wanted, peak
    end
  end
  check(false, J.label(item) .. " came out of REAPER at another level than the one asked for, so nothing was changed.")
end

-- Hand a finished file to Studio: it reads whatever is in back/. A
-- background call that stops part way takes back what it handed over.
J.given = {}

function J.give_back(path, item)
  local back = J.folder .. "/" .. item.back
  J.publish(path, back)
  J.given[#J.given + 1] = back
end

-- The project Studio linked to a sound, and the note saying which copy
-- of the sound it was made from: reopened only while that is still the
-- game's copy.
function J.still_ours(item, kept, note)
  if not item.content or item.content == "" or not J.exists(kept) then return false end
  return J.taken(note) == item.content
end

-- How long an open window's last sign of life counts, in seconds: long
-- enough for REAPER to render a long project without looking closed.
J.OPEN_FOR = 120
-- How often an open window gives one.
J.BEAT = 5

local function open_path(work, item)
  return work .. "/" .. item.asset .. ".open.json"
end

local function read_open(work, item)
  local text = read(open_path(work, item), 4097)
  local ok, value = pcall(J.decode, text and #text <= 4096 and text or "")
  return ok and J.is_object(value) and value or {}
end

-- Note that this window has the sound's project open.
function J.say_open(work, item)
  return (pcall(J.write, open_path(work, item), J.encode({ job = J.id, at = os.time() })))
end

-- Take this window's note away, never another window's.
function J.say_closed(work, item)
  if read_open(work, item).job == J.id then os.remove(open_path(work, item)) end
end

-- Whether another REAPER window has the sound's project open.
function J.open_elsewhere(work, item)
  local note = read_open(work, item)
  return note.job ~= J.id and type(note.at) == "number" and math.abs(os.time() - note.at) <= J.OPEN_FOR
end

-- The copy of the sound Studio last took, from the note beside its
-- project, or nil when there is none to read.
function J.taken(note)
  local text = read(note, 4097)
  local ok, value = pcall(J.decode, text and #text <= 4096 and text or "")
  if ok and J.is_object(value) and type(value.content) == "string" then return value.content end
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

-- The open project saved at `path`, if any.
function J.project_at(path)
  local i = 0
  while true do
    local project, open = reaper.EnumProjects(i)
    if not project then return nil end
    if J.same_file(open, path) then return project end
    i = i + 1
  end
end

-- Projects a background job opened, closed again before it quits.
J.opened = {}

function J.open(path)
  reaper.Main_openProject("noprompt:" .. path)
  local project, open = reaper.EnumProjects(-1)
  check(project and J.same_file(open, path), "REAPER could not open the project. Check the work folder and try again.")
  J.opened[#J.opened + 1] = path
  return project
end

-- The names in a folder as REAPER lists them, read afresh: its files, or
-- with `folders` the folders in it. Gives the names and whether they are
-- all of them, which is false when there are more than `most`.
J.MOST_NAMES = 65536

function J.list(folder, most, folders)
  local enumerate = folders and reaper.EnumerateSubdirectories or reaper.EnumerateFiles
  enumerate(folder, -1)
  local names = {}
  for i = 0, most do
    local name = enumerate(folder, i)
    if not name or name == "" then return names, true end
    if i == most then return names, false end
    names[i + 1] = name
  end
end

-- Files a job made only for itself, removed once REAPER has let go of
-- them: whole paths, and in `J.backups` a folder and the start of the
-- names in it, for the copies REAPER keeps when the person has asked it
-- to (timestamped backups in a Backups folder beside the project).
J.leftovers = {}
J.backups = {}

local function sweep(folder, start)
  for _, name in ipairs(J.list(folder, J.MOST_NAMES)) do
    if name:sub(1, #start) == start then os.remove(folder .. "/" .. name) end
  end
end

-- Save and close each project the job opened, whether REAPER opened it
-- in its own tab or in place of the last, so REAPER quits without asking
-- and doesn't reopen a job's project next time.
function J.finish()
  pcall(function()
    for i = #J.opened, 1, -1 do
      local project = J.project_at(J.opened[i])
      if project then
        reaper.SelectProjectInstance(project)
        if reaper.IsProjectDirty(project) ~= 0 then reaper.Main_SaveProject(project, false) end
        reaper.Main_OnCommand(J.ACTION_CLOSE, 0)
      end
    end
  end)
  for _, path in ipairs(J.leftovers) do os.remove(path) end
  for _, kept in ipairs(J.backups) do pcall(sweep, kept.folder, kept.start) end
  reaper.Main_OnCommand(J.ACTION_QUIT, 0)
end

-- Stop, changing nothing, once the call has taken its share of Studio's
-- time, rather than be stopped part way.
function J.on_time(done, total)
  local now = reaper.time_precise and reaper.time_precise() or J.began
  check(now - J.began <= J.SECONDS, string.format(
    "This call ran out of time after %d of %d sounds, so nothing was changed. Send fewer or shorter sounds in each call.",
    done, total))
end

-- How Studio started this REAPER, from its job: "job" for a hidden
-- background job, "open" for one opened for the person to work in. Gives
-- nil and why when there is no job, or REAPER cannot read it.
function J.way()
  local env = os.getenv("CASHEL_BRIDGE_JOB")
  if not env then return nil, "none" end
  local text = read(normalized(env) .. "/job.json", 2097153)
  local ok, job = pcall(J.decode, text and #text <= 2097152 and text or "")
  if ok and J.is_object(job) and type(job.way) == "string" then return job.way end
  return nil, "unread"
end

-- Run a background job: check everything, do it, say what happened and
-- quit, so a hidden REAPER never waits on a question. It quits only when
-- Studio's job says it started this REAPER for a background job. Run by
-- hand, outside Studio or in a REAPER Studio opened for Edit, it only says
-- how to use it and leaves REAPER and the person's projects as they are.
-- A job REAPER cannot read is named on screen and REAPER stays open: a
-- hidden one is stopped by Studio when its time is up.
function J.run(tool, work)
  local way, why = J.way()
  if way ~= "job" then
    reaper.ShowMessageBox(why == "unread"
      and "REAPER could not read the job Studio handed it, so nothing was changed. Check that REAPER may read Studio's folder."
      or "Start this tool from Studio. It works on the sounds Studio hands it.", J.TITLE, 0)
    return
  end
  J.began = reaper.time_precise and reaper.time_precise() or 0
  local ok, says = pcall(function()
    local job = J.start(tool, "job")
    J.check_reaper()
    return work(job)
  end)
  if ok then
    J.say(says)
  elseif J.folder then
    for _, back in ipairs(J.given) do os.remove(back) end
    J.refuse(problem or "REAPER could not finish the job. Check the sound and try again.")
  end
  J.finish()
end

function J.seconds(value)
  if value >= 10 then return string.format("%.1f s", value) end
  return string.format("%.3f s", value)
end

return J
