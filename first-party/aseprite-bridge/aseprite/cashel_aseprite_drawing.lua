-- A drawing in words: a palette of one-letter colours, rows of letters
-- for frames, and tags that name runs of frames as animations. Read and
-- checked whole before a pixel changes, then drawn into a sprite as one
-- step the person can undo.
local J = require "cashel_aseprite_job"
local S = require "cashel_aseprite_sheet"

local D = {}

D.MOST_COLOURS = 64
D.MOST_ENTRIES = 256
D.MOST_ROWS = 256
D.MOST_ROW_CHARS = 256
D.MOST_CHARS = 262144

local function hex(colour)
  if type(colour) ~= "string" then return nil end
  local digits = colour:match("^#(%x+)$")
  if not digits or (#digits ~= 6 and #digits ~= 8) then return nil end
  local a = #digits == 8 and tonumber(digits:sub(7, 8), 16) or 255
  return { r = tonumber(digits:sub(1, 2), 16), g = tonumber(digits:sub(3, 4), 16),
           b = tonumber(digits:sub(5, 6), 16), a = a, text = colour:lower() }
end

local function sorted_keys(map)
  local keys = {}
  for key in pairs(map) do keys[#keys + 1] = key end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  return keys
end

local function list(value)
  if value == nil then return {} end
  if type(value) ~= "table" then return nil end
  local count = 0
  for _ in pairs(value) do count = count + 1 end
  return count == #value and value or nil
end

-- The drawing `arguments` give, checked whole, or nil and why in words.
function D.read(arguments)
  if type(arguments) ~= "table" then return nil, "Give the drawing's palette, frames or tags." end
  local colours, palette = {}, arguments.palette
  if palette ~= nil and type(palette) ~= "table" then
    return nil, "palette maps one letter or sign to a colour, such as {\"k\": \"#1a1c2c\"}."
  end
  local keys = sorted_keys(palette or {})
  if #keys > D.MOST_COLOURS then return nil, "Use at most 64 colours in palette." end
  for _, key in ipairs(keys) do
    if type(key) ~= "string" or #key ~= 1 or key == "." or key == " "
       or key:byte() < 33 or key:byte() > 126 then
      return nil, "Each palette key is one letter, digit or sign; . clears a pixel and a space leaves it."
    end
    colours[key] = hex(palette[key])
    if not colours[key] then
      return nil, string.format("Colour %s isn't #rrggbb or #rrggbbaa.", key)
    end
  end
  local entries = list(arguments.frames)
  if not entries or #entries > D.MOST_ENTRIES then
    return nil, "frames is a list of at most 256 drawings, each with its frame and rows."
  end
  local drawing, chars, largest = { colours = colours, frames = {}, tags = {} }, 0, 1
  for i, entry in ipairs(entries) do
    if type(entry) ~= "table" then return nil, string.format("Drawing %d isn't an object.", i) end
    local frame = entry.frame == nil and 1 or S.whole(entry.frame, 1, S.MOST_FRAMES)
    local x = entry.x == nil and 0 or S.whole(entry.x, 0, 65535)
    local y = entry.y == nil and 0 or S.whole(entry.y, 0, 65535)
    local ms = entry.duration ~= nil and S.whole(entry.duration, 1, 65535)
    if not frame then return nil, string.format("Drawing %d's frame is a whole number from 1 to 1,024.", i) end
    if not x or not y then return nil, string.format("Drawing %d's x and y are whole numbers from 0.", i) end
    if entry.duration ~= nil and not ms then
      return nil, string.format("Drawing %d's duration is 1 to 65,535 milliseconds.", i)
    end
    local rows = list(entry.rows)
    if not rows or #rows > D.MOST_ROWS then
      return nil, string.format("Drawing %d's rows are a list of at most 256 lines.", i)
    end
    local width = 0
    for r, row in ipairs(rows) do
      if type(row) ~= "string" or #row > D.MOST_ROW_CHARS then
        return nil, string.format("Drawing %d's row %d is a line of at most 256 letters.", i, r)
      end
      for c = 1, #row do
        local key = row:sub(c, c)
        if key ~= "." and key ~= " " and not colours[key] then
          return nil, string.format("Drawing %d's row %d uses %q, which isn't in palette.", i, r, key)
        end
      end
      chars = chars + #row
      if #row > width then width = #row end
    end
    if chars > D.MOST_CHARS then return nil, "The rows hold more than 262,144 letters in all." end
    drawing.frames[i] = { frame = frame, x = x, y = y, rows = rows, width = width, ms = ms or nil }
    if frame > largest then largest = frame end
  end
  local tags = list(arguments.tags)
  if not tags or #tags > S.MOST_TAGS then return nil, "tags is a list of at most 64 tags." end
  for i, tag in ipairs(tags) do
    local from = type(tag) == "table" and S.whole(tag.from, 1, S.MOST_FRAMES)
    local to = type(tag) == "table" and S.whole(tag.to, 1, S.MOST_FRAMES)
    if not from or not to or from > to then
      return nil, string.format("Tag %d runs from one frame to a later one, counted from 1.", i)
    end
    if type(tag.name) ~= "string" or #tag.name < 1 or #tag.name > 64 or tag.name:match("%c") then
      return nil, string.format("Tag %d needs a name of 1 to 64 letters.", i)
    end
    local direction = tag.direction == nil and "forward" or tag.direction
    if direction ~= "forward" and direction ~= "reverse" and direction ~= "pingpong"
       and direction ~= "pingpong_reverse" then
      return nil, string.format("Tag %d plays forward, reverse, pingpong or pingpong_reverse.", i)
    end
    local plays = tag["repeat"] == nil and 0 or S.whole(tag["repeat"], 0, S.MOST_REPEATS)
    if not plays then return nil, string.format("Tag %d's repeat is 0 (for ever) to 65,535.", i) end
    drawing.tags[i] = { name = tag.name, from = from, to = to, direction = direction, plays = plays }
  end
  if #drawing.frames == 0 and #drawing.tags == 0 then
    return nil, "Give rows to draw or tags to set."
  end
  drawing.largest = largest
  return drawing
end

-- The pixel value each colour has in `sprite`, and the value that clears
-- a pixel; or nil and why.
local function values(sprite, colours)
  local mode, pc, out = sprite.colorMode, app.pixelColor, {}
  if mode == ColorMode.RGB then
    for key, c in pairs(colours) do out[key] = pc.rgba(c.r, c.g, c.b, c.a) end
    return out, pc.rgba(0, 0, 0, 0)
  elseif mode == ColorMode.GRAY then
    for _, key in ipairs(sorted_keys(colours)) do
      local c = colours[key]
      if c.r ~= c.g or c.g ~= c.b then
        return nil, "The picture is greyscale, and " .. c.text .. " isn't a grey. Change it to RGB in Aseprite first."
      end
      out[key] = pc.graya(c.r, c.a)
    end
    return out, pc.graya(0, 0)
  elseif mode == ColorMode.INDEXED then
    local palette = sprite.palettes[1]
    for _, key in ipairs(sorted_keys(colours)) do
      local c = colours[key]
      for index = 0, #palette - 1 do
        local p = palette:getColor(index)
        if p.red == c.r and p.green == c.g and p.blue == c.b and p.alpha == c.a then
          out[key] = index
          break
        end
      end
      if not out[key] then
        return nil, "The picture keeps its own palette, and " .. c.text .. " isn't in it. Use its colours, or change it to RGB in Aseprite first."
      end
    end
    return out, sprite.transparentColor
  end
  return nil, "Draw on an RGB, greyscale or indexed picture."
end

-- The layer drawings go on: the one the person has chosen in `sprite`,
-- when they can draw on it, otherwise the top layer they can.
function D.layer(sprite)
  local function usable(layer)
    return layer and layer.isImage and not layer.isTilemap and layer.isEditable
  end
  local chosen = app.layer
  if usable(chosen) and chosen.sprite == sprite then return chosen end
  for i = #sprite.layers, 1, -1 do
    if usable(sprite.layers[i]) then return sprite.layers[i] end
  end
  return nil
end

-- The rectangle a drawing on `cel` needs, by its left, top, width and
-- height: the picture, and whatever the person keeps past its edges.
local function room(sprite, cel)
  local left, top, right, bottom = 0, 0, sprite.width, sprite.height
  if cel then
    local at = cel.position
    left, top = math.min(left, at.x), math.min(top, at.y)
    right = math.max(right, at.x + cel.image.width)
    bottom = math.max(bottom, at.y + cel.image.height)
  end
  return { left = left, top = top, width = right - left, height = bottom - top }
end

-- Which image `cel` shows, the same for frames linked to each other: nil
-- when Aseprite doesn't say.
local function shown(cel)
  local told, id = pcall(function() return cel.image.id end)
  return told and id or nil
end

-- Draws `drawing` into `sprite` on `layer`, adding frames as needed, then
-- sets its durations and tags. Checks everything before changing any.
-- Each frame drawn on gets one new image, however many drawings land on
-- it, and only a drawing with rows makes one; as the frames hold no more
-- pixels in all than a sheet may, neither do the images.
function D.apply(sprite, drawing, layer)
  J.check(layer, "This picture has no unlocked layer to draw on.")
  local colour, clear = values(sprite, drawing.colours)
  J.check(colour, clear)
  local frames = math.max(#sprite.frames, drawing.largest)
  for _, tag in ipairs(drawing.tags) do
    J.check(tag.to <= frames,
      string.format("Tag %s ends at frame %d, past the last frame, %d.", tag.name, tag.to, frames))
  end
  J.check(sprite.width * sprite.height * frames <= S.MOST_PIXELS,
    string.format("%d frames of %d by %d pixels would hold more than 67 million pixels in all.",
      frames, sprite.width, sprite.height))
  local drawn, order = {}, {}
  for _, entry in ipairs(drawing.frames) do
    J.check(entry.x + entry.width <= sprite.width and entry.y + #entry.rows <= sprite.height,
      string.format("Frame %d's rows run past the %d by %d picture.", entry.frame,
        sprite.width, sprite.height))
    if #entry.rows > 0 and not drawn[entry.frame] then
      drawn[entry.frame] = true
      order[#order + 1] = entry.frame
    end
  end
  local rooms, held = {}, 0
  for _, frame in ipairs(order) do
    rooms[frame] = room(sprite, frame <= #sprite.frames and layer:cel(frame) or nil)
    held = held + rooms[frame].width * rooms[frame].height
  end
  J.check(held <= S.MOST_PIXELS,
    "The layer holds too much past the picture's edges to draw on. Trim it, or choose another layer.")
  while #sprite.frames < frames do sprite:newEmptyFrame(#sprite.frames + 1) end
  -- One image for each frame drawn on, holding what its cel showed. Linked
  -- frames show one image, so what is drawn on one shows on them all, as
  -- it does when a person draws.
  local images, linked = {}, {}
  for _, frame in ipairs(order) do
    local cel = layer:cel(frame)
    local id = cel and shown(cel)
    local image = id and linked[id]
    if not image then
      local at = rooms[frame]
      local spec = ImageSpec(sprite.spec)
      spec.width, spec.height = at.width, at.height
      image = Image(spec)
      image:clear()
      if cel then
        image:drawImage(cel.image, Point(cel.position.x - at.left, cel.position.y - at.top), 255, BlendMode.SRC)
      end
      if id then linked[id] = image end
    end
    images[frame] = image
  end
  for _, entry in ipairs(drawing.frames) do
    local image, at = images[entry.frame], rooms[entry.frame]
    for r, row in ipairs(entry.rows) do
      for c = 1, #row do
        local key = row:sub(c, c)
        if key ~= " " then
          image:drawPixel(entry.x + c - 1 - at.left, entry.y + r - 1 - at.top, key == "." and clear or colour[key])
        end
      end
    end
    if entry.ms then sprite.frames[entry.frame].duration = entry.ms / 1000 end
  end
  for _, frame in ipairs(order) do
    local cel, place = layer:cel(frame), Point(rooms[frame].left, rooms[frame].top)
    if cel then
      cel.image = images[frame]
      cel.position = place
    else
      sprite:newCel(layer, frame, images[frame], place)
    end
  end
  for _, tag in ipairs(drawing.tags) do S.tag(sprite, tag) end
end

-- What a drawing did, in words.
function D.said(drawing)
  local parts = {}
  local drawn = {}
  for _, entry in ipairs(drawing.frames) do drawn[entry.frame] = true end
  local count = 0
  for _ in pairs(drawn) do count = count + 1 end
  if count > 0 then parts[#parts + 1] = string.format("drew on %d frame%s", count, count == 1 and "" or "s") end
  if #drawing.tags > 0 then
    local names = {}
    for _, tag in ipairs(drawing.tags) do names[#names + 1] = tag.name end
    parts[#parts + 1] = "tagged " .. table.concat(names, ", ")
  end
  return table.concat(parts, " and ")
end

return D
