-- A stand-in for the parts of Aseprite's Lua API the Aseprite bridge's
-- scripts use, for scripts/test_aseprite_bridge.py. No Aseprite is
-- needed: pictures are lists of pixel values, kept in files that start
-- with a real PNG header (so the scripts' size checks read them) and go
-- on with the stand-in's own JSON. Numbers read from JSON are floats, as
-- in Aseprite.
--
-- lua aseprite_standin.lua <plugin's aseprite folder> <script> <report> <actions>

local folder, script, report_path, actions_text = arg[1], arg[2], arg[3], arg[4]
package.path = folder .. "/?.lua"

---------------------------------------------------------------- json
-- Lists made here or read from JSON keep being lists when written back,
-- even when empty.
local LIST = {}
local function list(t) return setmetatable(t or {}, LIST) end

local report = { alerts = list(), transactions = list(), exports = list(), sizes = list(), saved = list(),
                 log = list(), images = 0, pixels = 0 }

json = {}
local function encode(value, out)
  local t = type(value)
  if t == "nil" then out[#out + 1] = "null"
  elseif t == "boolean" then out[#out + 1] = tostring(value)
  elseif t == "number" then
    if value % 1 == 0 and value > -2^53 and value < 2^53 then
      out[#out + 1] = string.format("%d", value)
    else
      out[#out + 1] = string.format("%.17g", value)
    end
  elseif t == "string" then
    out[#out + 1] = '"' .. value:gsub('[%c"\\]', function(c)
      return string.format("\\u%04x", c:byte())
    end) .. '"'
  elseif t == "table" then
    local n = #value
    local count = 0
    for _ in pairs(value) do count = count + 1 end
    if count == n and (n > 0 or getmetatable(value) == LIST) then
      out[#out + 1] = "["
      for i = 1, n do
        if i > 1 then out[#out + 1] = "," end
        encode(value[i], out)
      end
      out[#out + 1] = "]"
    else
      local keys = {}
      for key in pairs(value) do keys[#keys + 1] = tostring(key) end
      table.sort(keys)
      out[#out + 1] = "{"
      for i, key in ipairs(keys) do
        if i > 1 then out[#out + 1] = "," end
        encode(key, out)
        out[#out + 1] = ":"
        encode(value[key] == nil and value[tonumber(key)] or value[key], out)
      end
      out[#out + 1] = "}"
    end
  else
    error("can't encode " .. t)
  end
end
function json.encode(value)
  local out = {}
  encode(value, out)
  return table.concat(out)
end

function json.decode(text)
  local at = 1
  local function space() at = text:find("[^ \t\r\n]", at) or #text + 1 end
  local value
  local function str()
    local out = {}
    at = at + 1
    while true do
      local c = text:sub(at, at)
      if c == "" then error("unfinished string") end
      if c == '"' then at = at + 1; break end
      if c == "\\" then
        local e = text:sub(at + 1, at + 1)
        if e == "u" then
          local code = tonumber(text:sub(at + 2, at + 5), 16)
          out[#out + 1] = utf8.char(code)
          at = at + 6
        else
          out[#out + 1] = ({ n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" })[e] or e
          at = at + 2
        end
      else
        out[#out + 1] = c
        at = at + 1
      end
    end
    return table.concat(out)
  end
  function value()
    space()
    local c = text:sub(at, at)
    if c == "{" then
      local t = {}
      at = at + 1
      space()
      if text:sub(at, at) == "}" then at = at + 1; return t end
      while true do
        space()
        local key = str()
        space()
        assert(text:sub(at, at) == ":", "expected :")
        at = at + 1
        t[key] = value()
        space()
        local d = text:sub(at, at)
        at = at + 1
        if d == "}" then return t end
        assert(d == ",", "expected ,")
      end
    elseif c == "[" then
      local t = list()
      at = at + 1
      space()
      if text:sub(at, at) == "]" then at = at + 1; return t end
      while true do
        t[#t + 1] = value()
        space()
        local d = text:sub(at, at)
        at = at + 1
        if d == "]" then return t end
        assert(d == ",", "expected ,")
      end
    elseif c == '"' then
      return str()
    elseif text:sub(at, at + 3) == "true" then at = at + 4; return true
    elseif text:sub(at, at + 4) == "false" then at = at + 5; return false
    elseif text:sub(at, at + 3) == "null" then at = at + 4; return nil
    else
      local number = text:match("^-?%d+%.?%d*[eE]?[-+]?%d*", at)
      assert(number and #number > 0, "unexpected " .. c)
      at = at + #number
      return tonumber(number) + 0.0
    end
  end
  local result = value()
  space()
  assert(at > #text, "trailing text")
  return result
end

---------------------------------------------------------------- values
ColorMode = { RGB = 0, GRAY = 1, INDEXED = 2, TILEMAP = 4 }
AniDir = { FORWARD = 0, REVERSE = 1, PING_PONG = 2, PING_PONG_REVERSE = 3 }
local DIRECTION_WORDS = { [0] = "forward", "reverse", "pingpong", "pingpong_reverse" }
SpriteSheetType = { HORIZONTAL = 1, VERTICAL = 2, ROWS = 3, COLUMNS = 4, PACKED = 5 }
SpriteSheetDataFormat = { JSON_HASH = 1, JSON_ARRAY = 2 }
BlendMode = { NORMAL = 0, SRC = 1 }

function Point(x, y) return { x = x or 0, y = y or 0 } end
function ImageSpec(from)
  return { width = from.width, height = from.height, colorMode = from.colorMode,
           transparentColor = from.transparentColor }
end
function Rectangle(x, y, w, h) return { x = x, y = y, width = w, height = h } end

local function alpha_of(mode, v, transparent)
  if mode == ColorMode.RGB then return (v >> 24) & 255 end
  if mode == ColorMode.GRAY then return (v >> 8) & 255 end
  return v == transparent and 0 or 255
end

---------------------------------------------------------------- images
local ImageMeta = {}
ImageMeta.__index = ImageMeta
local function new_image(w, h, mode, fill)
  local px = {}
  for i = 1, w * h do px[i] = fill or 0 end
  return setmetatable({ width = w, height = h, colorMode = mode or ColorMode.RGB, pixels = px,
                        spec = { width = w, height = h, colorMode = mode or ColorMode.RGB } }, ImageMeta)
end
function ImageMeta:clear(v)
  -- With no colour, the image's own transparent colour.
  assert(v == nil or type(v) == "number", "the stand-in clears the whole image")
  for i = 1, self.width * self.height do self.pixels[i] = v or self.transparent or 0 end
end
function ImageMeta:getPixel(x, y) return self.pixels[y * self.width + x + 1] end
function ImageMeta:drawPixel(x, y, v)
  assert(x >= 0 and y >= 0 and x < self.width and y < self.height, "pixel outside the image")
  self.pixels[y * self.width + x + 1] = v
end
function ImageMeta:clone()
  local copy = new_image(self.width, self.height, self.colorMode)
  for i, v in ipairs(self.pixels) do copy.pixels[i] = v end
  return copy
end
function ImageMeta:drawImage(src, pos, opacity, blend)
  pos = pos or Point(0, 0)
  for y = 0, src.height - 1 do
    for x = 0, src.width - 1 do
      local tx, ty = pos.x + x, pos.y + y
      if tx >= 0 and ty >= 0 and tx < self.width and ty < self.height then
        local v = src:getPixel(x, y)
        if blend == BlendMode.SRC or alpha_of(src.colorMode, v, 0) > 0 then
          self:drawPixel(tx, ty, v)
        end
      end
    end
  end
end

local render
-- Counts the images a script makes, and their pixels, so a test sees
-- what a drawing holds at once.
local function made(image)
  report.images = report.images + 1
  report.pixels = report.pixels + image.width * image.height
  return image
end
local image_of
function Image(a, b, c)
  return made(image_of(a, b, c))
end
function image_of(a, b, c)
  if type(a) == "number" then return new_image(a, b, c) end
  if getmetatable(a) == ImageMeta then
    if b then
      local part = new_image(b.width, b.height, a.colorMode)
      for y = 0, b.height - 1 do
        for x = 0, b.width - 1 do
          part:drawPixel(x, y, a:getPixel(b.x + x, b.y + y))
        end
      end
      return part
    end
    return a:clone()
  end
  if a.frames then return render(a, 1) end
  -- A spec: a new image of its size and colours, its transparent colour
  -- kept for clear().
  local image = new_image(a.width, a.height, a.colorMode)
  image.transparent = a.transparentColor
  return image
end

---------------------------------------------------------------- palettes
local PaletteMeta = {}
PaletteMeta.__index = PaletteMeta
PaletteMeta.__len = function(p) return #p.colors end
local function new_palette(colors)
  local copy = {}
  for i, c in ipairs(colors or {}) do copy[i] = { c[1], c[2], c[3], c[4] } end
  return setmetatable({ colors = copy }, PaletteMeta)
end
function PaletteMeta:getColor(i)
  local c = self.colors[i + 1]
  return { red = c[1], green = c[2], blue = c[3], alpha = c[4] }
end

---------------------------------------------------------------- sprites
local sprites = {}
local SpriteMeta = {}
local LayerMeta = {}
LayerMeta.__index = LayerMeta
function LayerMeta:cel(n) return self.cels[n] end

local function check_open(s)
  if rawget(s, "closed") then error("using a closed sprite", 2) end
end

SpriteMeta.__index = function(s, key)
  if key == "isValid" then return not rawget(s, "closed") end
  check_open(s)
  if key == "spec" then
    return { width = s.width, height = s.height, colorMode = s.colorMode,
             transparentColor = s.transparentColor }
  end
  return SpriteMeta[key]
end

local function new_sprite(w, h, mode)
  local s = setmetatable({ width = w, height = h, colorMode = mode or ColorMode.RGB,
                           frames = {}, layers = {}, tags = {}, slices = {},
                           palettes = { new_palette({ { 0, 0, 0, 0 } }) },
                           transparentColor = 0, filename = "", isModified = false }, SpriteMeta)
  s.frames[1] = { frameNumber = 1, duration = 0.1 }
  local layer = setmetatable({ name = "Layer 1", isImage = true, isTilemap = false,
                               isEditable = true, isVisible = true, sprite = s, cels = {} }, LayerMeta)
  s.layers[1] = layer
  sprites[#sprites + 1] = s
  return s
end
-- A new sprite opens in its own tab and becomes the active one.
function Sprite(w, h, mode)
  local s = new_sprite(w, h, mode)
  app.sprite = s
  app.layer = s.layers[#s.layers]
  return s
end

function SpriteMeta:newEmptyFrame(n)
  assert(n == #self.frames + 1, "frames are added at the end here")
  self.frames[n] = { frameNumber = n, duration = 0.1 }
  return self.frames[n]
end
function SpriteMeta:newCel(layer, frame, image, pos)
  assert(not layer.cels[frame], "a cel is there already")
  assert(frame >= 1 and frame <= #self.frames, "no such frame")
  local cel = { image = image or new_image(self.width, self.height, self.colorMode),
                position = pos or Point(0, 0), frameNumber = frame, layer = layer }
  layer.cels[frame] = cel
  return cel
end
function SpriteMeta:deleteCel(cel) cel.layer.cels[cel.frameNumber] = nil end
function SpriteMeta:newTag(from, to)
  assert(from >= 1 and to >= from and to <= #self.frames, "tag outside the frames")
  local tag = { name = "Tag", fromFrame = from, toFrame = to, aniDir = AniDir.FORWARD, repeats = 0 }
  self.tags[#self.tags + 1] = tag
  return tag
end
function SpriteMeta:deleteTag(tag)
  for i, t in ipairs(self.tags) do
    if t == tag then table.remove(self.tags, i); return end
  end
end
function SpriteMeta:newSlice(r)
  local slice = { name = "Slice", bounds = r }
  self.slices[#self.slices + 1] = slice
  return slice
end
function SpriteMeta:setPalette(p) self.palettes = { new_palette(p.colors) } end

function render(s, n)
  local out = new_image(s.width, s.height, s.colorMode, s.colorMode == ColorMode.INDEXED and s.transparentColor or 0)
  for _, layer in ipairs(s.layers) do
    local cel = layer.cels[n]
    if layer.isVisible and cel then
      for y = 0, cel.image.height - 1 do
        for x = 0, cel.image.width - 1 do
          local tx, ty = cel.position.x + x, cel.position.y + y
          local v = cel.image:getPixel(x, y)
          if tx >= 0 and ty >= 0 and tx < s.width and ty < s.height
             and alpha_of(s.colorMode, v, s.transparentColor) > 0 then
            out:drawPixel(tx, ty, v)
          end
        end
      end
    end
  end
  return out
end

-- A stand-in PNG: a real PNG signature and IHDR (with no checked CRC),
-- then the stand-in's JSON.
local function write_png(path, image, s)
  local mode = ({ [ColorMode.RGB] = "rgb", [ColorMode.GRAY] = "gray", [ColorMode.INDEXED] = "indexed" })[image.colorMode]
  local head = "\137PNG\r\n\26\n" .. string.pack(">I4", 13) .. "IHDR"
    .. string.pack(">I4I4BBBBB", image.width, image.height, 8, 6, 0, 0, 0) .. string.pack(">I4", 0)
  local body = json.encode({ mode = mode, pixels = image.pixels,
    palette = s and s.palettes[1].colors or nil, transparent = s and s.transparentColor or nil })
  local file = assert(io.open(path, "wb"))
  file:write(head, "csDT", body)
  file:close()
end

local function read_file(path)
  local file = io.open(path, "rb")
  if not file then return nil end
  local text = file:read("a")
  file:close()
  return text
end

local function saved_doc(s)
  local layers = {}
  for i, layer in ipairs(s.layers) do
    local cels = {}
    for n, cel in pairs(layer.cels) do
      cels[#cels + 1] = { frame = n, x = cel.position.x, y = cel.position.y,
                          w = cel.image.width, h = cel.image.height, pixels = cel.image.pixels }
    end
    table.sort(cels, function(a, b) return a.frame < b.frame end)
    layers[i] = { name = layer.name, visible = layer.isVisible, cels = cels }
  end
  local frames, tags, slices = {}, {}, {}
  for i, f in ipairs(s.frames) do frames[i] = math.floor(f.duration * 1000 + 0.5) end
  for i, t in ipairs(s.tags) do
    tags[i] = { name = t.name, from = t.fromFrame, to = t.toFrame,
                direction = DIRECTION_WORDS[t.aniDir], ["repeat"] = t.repeats }
  end
  for i, sl in ipairs(s.slices) do
    slices[i] = { name = sl.name, bounds = sl.bounds, center = sl.center, pivot = sl.pivot }
  end
  return { width = s.width, height = s.height, mode = s.colorMode, frames = frames, layers = layers,
           tags = tags, slices = slices, palette = s.palettes[1].colors, transparent = s.transparentColor }
end

function SpriteMeta:saveAs(path)
  check_open(self)
  local file = assert(io.open(path, "wb"))
  file:write("STANDIN-ASEPRITE", json.encode(saved_doc(self)))
  file:close()
  self.filename = path
  self.isModified = false
  report.saved[#report.saved + 1] = path
  return true
end
function SpriteMeta:saveCopyAs(path)
  check_open(self)
  if path:match("%.png$") then
    assert(#self.frames == 1, "the stand-in saves one frame as a PNG")
    write_png(path, render(self, 1), self)
  else
    local file = assert(io.open(path, "wb"))
    file:write("STANDIN-ASEPRITE", json.encode(saved_doc(self)))
    file:close()
  end
  return true
end
function SpriteMeta:close()
  rawset(self, "closed", true)
  if app.sprite == self then app.sprite = nil end
end

local function open(path)
  local text = read_file(path)
  if not text then return nil end
  if text:sub(1, 8) == "\137PNG\r\n\26\n" then
    local w, h = string.unpack(">I4I4", text, 17)
    local data = json.decode(text:sub(38))
    local mode = ({ rgb = ColorMode.RGB, gray = ColorMode.GRAY, indexed = ColorMode.INDEXED })[data.mode]
    local s = new_sprite(w, h, mode)
    local image = new_image(w, h, mode)
    for i, v in ipairs(data.pixels) do image.pixels[i] = math.tointeger(v) end
    s:newCel(s.layers[1], 1, image, Point(0, 0))
    if data.palette then
      local colors = {}
      for i, c in ipairs(data.palette) do
        colors[i] = { math.tointeger(c[1]), math.tointeger(c[2]), math.tointeger(c[3]), math.tointeger(c[4]) }
      end
      s.palettes = { new_palette(colors) }
    end
    s.transparentColor = math.tointeger(data.transparent or 0)
    s.filename = path
    return s
  elseif text:sub(1, 16) == "STANDIN-ASEPRITE" then
    local doc = json.decode(text:sub(17))
    local s = new_sprite(math.tointeger(doc.width), math.tointeger(doc.height), math.tointeger(doc.mode))
    s.layers = {}
    for i = 2, #doc.frames do s:newEmptyFrame(i) end
    for i, ms in ipairs(doc.frames) do s.frames[i].duration = ms / 1000 end
    for i, l in ipairs(doc.layers) do
      local layer = setmetatable({ name = l.name, isImage = true, isTilemap = false, isEditable = true,
                                   isVisible = l.visible, sprite = s, cels = {} }, LayerMeta)
      s.layers[i] = layer
      for _, c in ipairs(l.cels) do
        local image = new_image(math.tointeger(c.w), math.tointeger(c.h), s.colorMode)
        for k, v in ipairs(c.pixels) do image.pixels[k] = math.tointeger(v) end
        s:newCel(layer, math.tointeger(c.frame), image, Point(math.tointeger(c.x), math.tointeger(c.y)))
      end
    end
    for _, t in ipairs(doc.tags) do
      local tag = s:newTag(math.tointeger(t.from), math.tointeger(t.to))
      tag.name, tag.repeats = t.name, math.tointeger(t["repeat"])
      for k, word in pairs(DIRECTION_WORDS) do if word == t.direction then tag.aniDir = k end end
    end
    s.filename = path
    return s
  end
  return nil
end

---------------------------------------------------------------- app
local handlers, timers = {}, {}
local function shell_quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

app = {
  params = { job = os.getenv("STANDIN_PARAM_JOB") },
  sprite = nil,
  layer = nil,
  fs = {
    joinPath = function(a, b) return a .. "/" .. b end,
    isFile = function(p) return os.execute("test -f " .. shell_quote(p)) == true end,
    isDirectory = function(p) return os.execute("test -d " .. shell_quote(p)) == true end,
    listFiles = function(p)
      local names, list = {}, io.popen("ls -1A " .. shell_quote(p))
      for name in list:lines() do names[#names + 1] = name end
      list:close()
      return names
    end,
  },
  pixelColor = {
    rgba = function(r, g, b, a) return r | (g << 8) | (b << 16) | ((a or 255) << 24) end,
    graya = function(v, a) return v | ((a or 255) << 8) end,
  },
  events = { on = function(_, name, fn) handlers[name] = fn end },
  command = {},
}
function app.open(path)
  local s = open(path)
  if s then
    app.sprite = s
    app.layer = s.layers[#s.layers]
  end
  return s
end
function app.alert(message) report.alerts[#report.alerts + 1] = message end
function app.transaction(label, fn)
  report.transactions[#report.transactions + 1] = label
  return fn()
end
function app.refresh() end

function app.command.SpriteSize(p)
  local s = app.sprite
  report.sizes[#report.sizes + 1] = { scale = p.scale, method = p.method, ui = p.ui }
  local t = math.tointeger(p.scale)
  for _, layer in ipairs(s.layers) do
    for _, cel in pairs(layer.cels) do
      local old = cel.image
      local big = new_image(old.width * t, old.height * t, old.colorMode)
      for y = 0, big.height - 1 do
        for x = 0, big.width - 1 do big:drawPixel(x, y, old:getPixel(x // t, y // t)) end
      end
      cel.image, cel.position = big, Point(cel.position.x * t, cel.position.y * t)
    end
  end
  s.width, s.height = s.width * t, s.height * t
end

function app.command.ExportSpriteSheet(p)
  local s = app.sprite
  local recorded = {}
  for key, value in pairs(p) do recorded[key] = value end
  report.exports[#report.exports + 1] = recorded
  -- By rows, `columns` to a row; or by columns, `rows` to a column.
  local by_rows = p.type == SpriteSheetType.ROWS
  assert(p.ui == false and (by_rows or p.type == SpriteSheetType.COLUMNS)
    and p.dataFormat == SpriteSheetDataFormat.JSON_ARRAY)
  local n, w, h = #s.frames, s.width, s.height
  local across = by_rows and p.columns or p.rows
  assert(math.type(across) == "integer" and across >= 1)
  local columns, rows = across, math.ceil(n / across)
  if not by_rows then columns, rows = rows, across end
  local sheet = new_image(columns * w, rows * h, s.colorMode, s.colorMode == ColorMode.INDEXED and s.transparentColor or 0)
  local frames = list()
  for i = 1, n do
    local x, y = ((i - 1) % columns) * w, ((i - 1) // columns) * h
    if not by_rows then x, y = ((i - 1) // rows) * w, ((i - 1) % rows) * h end
    sheet:drawImage(render(s, i), Point(x, y), 255, BlendMode.SRC)
    frames[i] = { filename = "sprite " .. (i - 1) .. ".aseprite", frame = { x = x, y = y, w = w, h = h },
                  rotated = false, trimmed = false, spriteSourceSize = { x = 0, y = 0, w = w, h = h },
                  sourceSize = { w = w, h = h }, duration = math.floor(s.frames[i].duration * 1000 + 0.5) }
  end
  write_png(p.textureFilename, sheet, s)
  local tags = {}
  for i, t in ipairs(s.tags) do
    tags[i] = { name = t.name, from = t.fromFrame - 1, to = t.toFrame - 1,
                direction = DIRECTION_WORDS[t.aniDir], color = "#000000ff" }
    if t.repeats > 0 then tags[i]["repeat"] = tostring(t.repeats) end
  end
  local slices = {}
  for i, sl in ipairs(s.slices) do
    local b = sl.bounds
    local key = { frame = 0, bounds = { x = b.x, y = b.y, w = b.width, h = b.height } }
    if sl.center then key.center = { x = sl.center.x, y = sl.center.y, w = sl.center.width, h = sl.center.height } end
    if sl.pivot then key.pivot = { x = sl.pivot.x, y = sl.pivot.y } end
    slices[i] = { name = sl.name, color = "#0000ffff", keys = { key } }
  end
  local meta = { app = "https://www.aseprite.org/", version = "1.3", image = p.textureFilename,
                 format = "RGBA8888", size = { w = sheet.width, h = sheet.height }, scale = "1" }
  -- Aseprite lists tags and slices when asked, even when there are none.
  if p.listTags then meta.frameTags = list(tags) end
  if p.listSlices then meta.slices = list(slices) end
  local file = assert(io.open(p.dataFilename, "wb"))
  file:write(json.encode({ frames = frames, meta = meta }))
  file:close()
end

local TimerMeta = {}
TimerMeta.__index = TimerMeta
function TimerMeta:start() self.running = true end
function TimerMeta:stop() self.running = false end
function Timer(t)
  local timer = setmetatable({ interval = t.interval, ontick = t.ontick, running = false }, TimerMeta)
  timers[#timers + 1] = timer
  return timer
end

---------------------------------------------------------------- run
local function state(s)
  if rawget(s, "closed") then return nil end
  local doc = saved_doc(s)
  doc.filename = s.filename
  local shown = {}
  for i = 1, #s.frames do shown[i] = render(s, i).pixels end
  doc.shown = shown
  return doc
end

local ran, why = pcall(dofile, script)
report.ran = ran
report.error = not ran and tostring(why) or nil

local function sleep(seconds) os.execute("sleep " .. seconds) end
local actions = json.decode(actions_text or "[]")
for _, action in ipairs(actions) do
  if action.act == "save" then
    -- The person saves the linked document with Ctrl+S.
    local s = app.sprite
    s:saveAs(s.filename)
    handlers.aftercommand({ name = "SaveFile" })
  elseif action.act == "saveas" then
    -- The person saves the document under another name with Save As.
    local s = app.sprite
    s:saveAs(action.path)
    handlers.aftercommand({ name = "SaveFileAs" })
  elseif action.act == "paint" then
    local s = app.sprite
    local cel = s.layers[#s.layers].cels[math.tointeger(action.frame or 1)]
    cel.image:drawPixel(math.tointeger(action.x), math.tointeger(action.y), math.tointeger(action.value))
    s.isModified = true
  elseif action.act == "frames" then
    -- The person adds empty frames at the end.
    local s = app.sprite
    for _ = 1, math.tointeger(action.count) do s:newEmptyFrame(#s.frames + 1) end
  elseif action.act == "tag" then
    local s = app.sprite
    local tag = s:newTag(math.tointeger(action.from), math.tointeger(action.to))
    tag.name = action.name
    tag.aniDir = AniDir[action.dir or "FORWARD"]
    tag.repeats = math.tointeger(action.repeats or 0)
  elseif action.act == "wide" then
    -- The person's drawing on frame 1 reaches past the picture's edges, by
    -- one pixel on every side.
    local s = app.sprite
    local cel = s.layers[#s.layers].cels[1]
    cel.image = new_image(s.width + 2, s.height + 2, s.colorMode, math.tointeger(action.value))
    cel.position = Point(-1, -1)
  elseif action.act == "link" then
    -- The person adds a frame linked to frame 1: the two cels are one.
    local s = app.sprite
    local n = s:newEmptyFrame(#s.frames + 1).frameNumber
    local cels = s.layers[#s.layers].cels
    local both = { image = cels[1].image, position = cels[1].position }
    both.image.id = 7
    for _, frame in ipairs({ 1, n }) do
      cels[frame] = setmetatable({ frameNumber = frame, layer = s.layers[#s.layers] }, {
        __index = both, __newindex = function(_, key, value) both[key] = value end,
      })
    end
  elseif action.act == "choose" then
    app.layer = app.sprite.layers[math.tointeger(action.layer)]
  elseif action.act == "layer" then
    local s = app.sprite
    local layer = setmetatable({ name = "Layer " .. (#s.layers + 1), isImage = true, isTilemap = false,
                                 isEditable = action.editable ~= false, isVisible = true, sprite = s,
                                 cels = {} }, LayerMeta)
    s.layers[#s.layers + 1] = layer
  elseif action.act == "tick" then
    -- The window idles: its timers tick every interval, for `seconds`.
    local stop = os.time() + action.seconds
    while os.time() < stop do
      for _, timer in ipairs(timers) do
        if timer.running then timer.ontick() end
      end
      sleep(0.1)
    end
  elseif action.act == "wait" then
    -- Waits until a file appears, ticking, so a test needs no fixed sleep.
    local stop = os.time() + (action.seconds or 10)
    while os.time() < stop and os.execute("test -e " .. shell_quote(action.path)) ~= true do
      for _, timer in ipairs(timers) do
        if timer.running then timer.ontick() end
      end
      sleep(0.1)
    end
  elseif action.act == "close" then
    app.sprite:close()
    for _, timer in ipairs(timers) do
      if timer.running then timer.ontick() end
    end
  end
end

report.sprites = list()
for _, s in ipairs(sprites) do report.sprites[#report.sprites + 1] = state(s) or { closed = true } end
report.timers = list()
for i, timer in ipairs(timers) do report.timers[i] = { interval = timer.interval, running = timer.running } end
local file = assert(io.open(report_path, "wb"))
file:write(json.encode(report))
file:close()
