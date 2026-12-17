-- A picture cut into animation frames, with its frame data beside it:
-- Studio sends `out/<asset>.json` (sprite sheet data: each frame's
-- rectangle and duration, its tags and slices), and what is saved comes
-- back as `back/<asset>.json` before the picture, so its frames, tags and
-- durations come in as the picture's animations. Every number read is
-- checked before Aseprite is asked to make anything.
local J = require "cashel_aseprite_job"

local S = {}

-- The most bytes of frame data read, frames a sheet may list, and pixels
-- the frames may hold in all.
S.MOST_BYTES = 1048576
S.MOST_FRAMES = 1024
S.MOST_PIXELS = 67108864
-- The widest and tallest sheet the game keeps as it is, when Studio's job
-- doesn't say (its entry's `most_side` does: the most the game keeps of
-- the picture, or the most size the person set for it).
S.MOST_SIDE = 2048
S.MOST_TAGS = 64
S.MOST_REPEATS = 65535

local DIRECTIONS = {
  forward = "FORWARD",
  reverse = "REVERSE",
  pingpong = "PING_PONG",
  pingpong_reverse = "PING_PONG_REVERSE",
}

S.whole = J.whole

local function rect(value, most)
  if type(value) ~= "table" then return nil end
  local x, y = S.whole(value.x, 0, most), S.whole(value.y, 0, most)
  local w, h = S.whole(value.w, 1, most), S.whole(value.h, 1, most)
  if not (x and y and w and h) then return nil end
  return { x = x, y = y, w = w, h = h }
end

-- A tag's repeat count, as sheet data writes it (a string or a number,
-- such as "3", 3 or 3.0); 0, none or a count that isn't whole plays for
-- ever, as the game plays it.
function S.repeats(value)
  if type(value) == "string" and value:match("^%s*%d+%.?%d*%s*$") then
    value = tonumber(value)
  end
  return S.whole(value, 0, S.MOST_REPEATS) or 0
end

-- How `frames`, each `w` by `h` and none trimmed, are laid out: in rows
-- of `columns` from the top left, or in columns of `rows`, with no gaps,
-- as Aseprite lays out a sheet by rows or by columns. Nil for any other
-- layout, which a save can't keep.
local function laid(frames, w, h)
  for _, f in ipairs(frames) do
    if f.px ~= 0 or f.py ~= 0 or f.w ~= w or f.h ~= h then return nil end
  end
  local count = #frames
  local function fits(across, by_rows)
    for i, f in ipairs(frames) do
      local col, row = (i - 1) % across, (i - 1) // across
      if not by_rows then col, row = row, col end
      if f.x ~= col * w or f.y ~= row * h then return false end
    end
    return true
  end
  local columns = 0
  while columns < count and frames[columns + 1].y == 0 do columns = columns + 1 end
  if columns > 0 and fits(columns, true) then
    return { count = count, w = w, h = h, columns = columns }
  end
  local rows = 0
  while rows < count and frames[rows + 1].x == 0 do rows = rows + 1 end
  if rows > 0 and fits(rows, false) then
    return { count = count, w = w, h = h, rows = rows }
  end
  return nil
end

-- Reads the frame data at `path`, written for a `width` by `height`
-- picture. Returns the frames (each its rectangle, where it sits in its
-- untrimmed frame and its milliseconds), the untrimmed frame size, the
-- tags, the slices and how the frames are laid out (`layout`, nil when
-- a save can't lay them out the same way); or nil and why it opens as
-- one picture.
function S.read(path, width, height)
  local text = J.read(path, S.MOST_BYTES + 1)
  if not text or #text > S.MOST_BYTES then
    return nil, "Its frame data is missing or larger than 1 MB, so it opens as one picture."
  end
  local ok, data = pcall(json.decode, text)
  if not ok or type(data) ~= "table" or type(data.frames) ~= "table"
     or type(data.meta) ~= "table" then
    return nil, "Its frame data can't be read, so it opens as one picture."
  end
  local size = data.meta.size
  if type(size) ~= "table" or S.whole(size.w, 0, 65535) ~= width
     or S.whole(size.h, 0, 65535) ~= height then
    return nil, "Its frame data was made for another size of picture, so it opens as one picture."
  end
  local count = #data.frames
  if count < 1 or count > S.MOST_FRAMES then
    return nil, "Its frame data lists no frames or more than 1,024, so it opens as one picture."
  end
  local frames, fw, fh = {}, nil, nil
  for i = 1, count do
    local f = data.frames[i]
    local r = type(f) == "table" and rect(f.frame, 65535)
    if not r or r.x + r.w > width or r.y + r.h > height or f.rotated == true then
      return nil, "Its frame data has a frame outside the picture, so it opens as one picture."
    end
    local px, py, sw, sh = 0, 0, r.w, r.h
    if f.spriteSourceSize ~= nil or f.sourceSize ~= nil then
      local placed = rect(f.spriteSourceSize, 65535)
      local source = type(f.sourceSize) == "table" and f.sourceSize or {}
      sw, sh = S.whole(source.w, 1, 65535), S.whole(source.h, 1, 65535)
      if not placed or not sw or not sh or placed.w ~= r.w or placed.h ~= r.h
         or placed.x + placed.w > sw or placed.y + placed.h > sh then
        return nil, "Its frame data has a trimmed frame that doesn't fit, so it opens as one picture."
      end
      px, py = placed.x, placed.y
    end
    if fw and (sw ~= fw or sh ~= fh) then
      return nil, "Its frames aren't all one size, so it opens as one picture."
    end
    fw, fh = sw, sh
    local ms = f.duration == nil and 100 or S.whole(f.duration, 1, 65535)
    if not ms then
      return nil, "Its frame data has a frame shorter than 1 or longer than 65,535 milliseconds, so it opens as one picture."
    end
    frames[i] = { x = r.x, y = r.y, w = r.w, h = r.h, px = px, py = py, ms = ms }
  end
  if fw * fh * count > S.MOST_PIXELS then
    return nil, "Its frames hold more than 67 million pixels in all, so it opens as one picture."
  end
  local tags = {}
  if type(data.meta.frameTags) == "table" then
    for _, t in ipairs(data.meta.frameTags) do
      if #tags >= S.MOST_TAGS then break end
      local from = type(t) == "table" and S.whole(t.from, 0, count - 1)
      local to = type(t) == "table" and S.whole(t.to, 0, count - 1)
      if from and to and from <= to and type(t.name) == "string" and #t.name <= 256 then
        tags[#tags + 1] = { name = t.name, from = from + 1, to = to + 1,
                            direction = DIRECTIONS[t.direction] and t.direction or "forward",
                            plays = S.repeats(t["repeat"]) }
      end
    end
  end
  local slices = {}
  if type(data.meta.slices) == "table" then
    for _, s in ipairs(data.meta.slices) do
      if type(s) == "table" and type(s.name) == "string" and type(s.keys) == "table" then
        slices[#slices + 1] = s
      end
    end
  end
  return { frames = frames, width = fw, height = fh, tags = tags, slices = slices,
           layout = laid(frames, fw, fh) }
end

-- Sets `tag` (`name`, `from` and `to` counted from 1, `direction` and
-- `plays`) on `sprite`, in place of a tag of the same name.
function S.tag(sprite, tag)
  for _, old in ipairs(sprite.tags) do
    if old.name == tag.name then
      sprite:deleteTag(old)
      break
    end
  end
  local made = sprite:newTag(tag.from, tag.to)
  made.name = tag.name
  made.aniDir = AniDir[DIRECTIONS[tag.direction] or "FORWARD"]
  made.repeats = tag.plays or 0
  return made
end

-- A slice Aseprite can keep: one key, on the first frame. Others are kept
-- aside and written back unchanged.
local function slice(sprite, s)
  local key = s.keys[1]
  if #s.keys ~= 1 or type(key) ~= "table" or (key.frame ~= nil and key.frame ~= 0) then
    return false
  end
  local bounds = rect(key.bounds, 65535)
  if not bounds then return false end
  local made = sprite:newSlice(Rectangle(bounds.x, bounds.y, bounds.w, bounds.h))
  made.name = s.name
  local center = rect(key.center, 65535)
  if center then made.center = Rectangle(center.x, center.y, center.w, center.h) end
  if type(key.pivot) == "table" then
    local x, y = S.whole(key.pivot.x, -65535, 65535), S.whole(key.pivot.y, -65535, 65535)
    if x and y then made.pivot = Point(x, y) end
  end
  return true
end

-- A new sprite with `sheet`'s frames cut from `source`, the picture it was
-- read for, each with its duration, then its tags and slices. Returns it
-- and the slices kept aside.
function S.build(source, sheet)
  local whole = Image(source)
  local sprite = Sprite(sheet.width, sheet.height, source.colorMode)
  sprite:setPalette(source.palettes[1])
  if source.colorMode == ColorMode.INDEXED then
    sprite.transparentColor = source.transparentColor
  end
  local layer = sprite.layers[1]
  for i, f in ipairs(sheet.frames) do
    if i > #sprite.frames then sprite:newEmptyFrame(i) end
    local old = layer:cel(i)
    if old then sprite:deleteCel(old) end
    sprite:newCel(layer, i, Image(whole, Rectangle(f.x, f.y, f.w, f.h)), Point(f.px, f.py))
    sprite.frames[i].duration = f.ms / 1000
  end
  for _, tag in ipairs(sheet.tags) do S.tag(sprite, tag) end
  local aside = {}
  for _, s in ipairs(sheet.slices) do
    if not slice(sprite, s) then aside[#aside + 1] = s end
  end
  return sprite, aside
end

-- The most pixels on a side Studio keeps `entry`'s picture at.
function S.most_side(entry)
  return entry.most_side or S.MOST_SIDE
end

-- How many columns a sheet of `count` frames of `w` by `h` pixels needs to
-- stay within `most` pixels a side, as near square as fits, or nil.
function S.columns(count, w, h, most)
  local columns = math.ceil(math.sqrt(count))
  if columns * w > most then columns = most // w end
  if columns < 1 then return nil end
  local rows = math.ceil(count / columns)
  if rows * h > most then return nil end
  return math.tointeger(columns)
end

-- `text`, frame data as Aseprite writes it, with `picture` in its `meta`
-- (J.picture_named), the rest of it byte for byte as Aseprite wrote it;
-- or nil when it has no `meta` object to put it in.
local function naming(text, picture)
  local named = string.format('"picture": {"bytes": %d, "ends": "%s"}', picture.bytes, picture.ends)
  -- The last `"meta": {`: its quotes can't be inside a string, where
  -- Aseprite writes each one as \".
  local at, open
  local from = 1
  while true do
    local s, e = text:find('"meta"%s*:%s*{', from)
    if not s then break end
    at, open, from = s, e, e + 1
  end
  if not at then return nil end
  local empty = text:find("^%s*}", open + 1)
  return text:sub(1, open) .. named .. (empty and "" or ", ") .. text:sub(open + 1)
end

local function remove(path)
  if app.fs.isFile(path) then J.check(os.remove(path), "Could not clear an old file in the Studio job folder.") end
end

-- How `sprite`'s frames are laid out in its sheet, within `most` pixels
-- a side: as `layout` (S.read) laid out the sheet Studio sent while the
-- frames are as many and the same size, so frame data other objects keep
-- for the picture still finds its frames; otherwise in rows as near
-- square as fits. Returns the sheet type, its columns and its rows, or
-- nil when no sheet fits.
function S.layout(sprite, layout, most)
  local count, w, h = #sprite.frames, sprite.width, sprite.height
  if layout and layout.count == count and layout.w == w and layout.h == h then
    local across = layout.columns or layout.rows
    local wide, high = across, math.ceil(count / across)
    if layout.rows then wide, high = high, wide end
    if wide * w <= most and high * h <= most then
      if layout.columns then return SpriteSheetType.ROWS, layout.columns, 0 end
      return SpriteSheetType.COLUMNS, 0, layout.rows
    end
  end
  local columns = S.columns(count, w, h, most)
  if columns then return SpriteSheetType.ROWS, columns, 0 end
  return nil
end

-- Saves `sprite` as one sheet with its frame data: `entry.back` and
-- `entry.data`, the data first, so Studio reads both as one change.
local function export_sheet(sprite, entry)
  local most = S.most_side(entry)
  local kind, columns, rows = S.layout(sprite, entry.layout, most)
  J.check(kind, string.format(
    "Its %d frames of %d by %d pixels don't fit in one sheet of %d by %d, the most the game keeps of this picture. Use fewer or smaller frames.",
    #sprite.frames, sprite.width, sprite.height, most, most))
  local png = J.join(J.folder, "saving-" .. entry.asset .. ".png")
  local data = J.join(J.folder, "saving-" .. entry.asset .. ".json")
  remove(png)
  remove(data)
  -- Aseprite exports the active sprite: this one, for the export only.
  local shown = app.sprite
  app.sprite = sprite
  app.command.ExportSpriteSheet {
    ui = false, recent = false, askOverwrite = false,
    type = kind, columns = columns, rows = rows, width = 0, height = 0,
    bestFit = false, textureFilename = png, dataFilename = data,
    dataFormat = SpriteSheetDataFormat.JSON_ARRAY,
    borderPadding = 0, shapePadding = 0, innerPadding = 0,
    trimSprite = false, trim = false, trimByGrid = false, extrude = false,
    ignoreEmpty = false, mergeDuplicates = false, openGenerated = false,
    layer = "", tag = "", splitLayers = false, splitTags = false, splitGrid = false,
    listLayers = false, listTags = true, listSlices = true, fromTilesets = false,
  }
  if shown and shown ~= sprite then pcall(function() app.sprite = shown end) end
  local width, height = J.dimensions(png)
  local text = J.read(data, S.MOST_BYTES + 1)
  J.check(text and #text <= S.MOST_BYTES, "Aseprite's frame data is missing or larger than 1 MB.")
  local written = json.decode(text)
  J.check(type(written) == "table" and type(written.frames) == "table"
    and #written.frames == #sprite.frames and type(written.meta) == "table"
    and type(written.meta.size) == "table" and written.meta.size.w == width
    and written.meta.size.h == height, "Aseprite's frame data doesn't match its sheet.")
  -- Named for the picture beside it, so Studio never reads it with a
  -- picture from another save.
  local picture = J.picture_named(png)
  if entry.aside and #entry.aside > 0 then
    local slices = type(written.meta.slices) == "table" and written.meta.slices or {}
    local named = {}
    for _, s in ipairs(slices) do named[s.name] = true end
    for _, s in ipairs(entry.aside) do
      if not named[s.name] then slices[#slices + 1] = s end
    end
    written.meta.slices = slices
    written.meta.picture = picture
    text = json.encode(written)
  else
    text = naming(text, picture)
  end
  local read, check = pcall(json.decode, text or "")
  J.check(read and type(check) == "table" and type(check.meta) == "table"
    and type(check.meta.picture) == "table" and check.meta.picture.bytes == picture.bytes
    and check.meta.picture.ends == picture.ends, "Aseprite's frame data can't name its picture.")
  J.check(#text <= S.MOST_BYTES, "Aseprite's frame data is larger than 1 MB.")
  remove(data)
  data = J.stage("saving-" .. entry.asset .. ".json", text)
  J.publish(data, entry.data, J.join(J.folder, "previous-" .. entry.asset .. ".json"))
  J.publish(png, entry.back, J.join(J.folder, "previous-" .. entry.asset .. ".png"))
end

-- Saves `sprite` for Studio: one flat picture when it is one frame with
-- no tags and Studio sent no frame data, otherwise a sheet of every frame
-- with its frame data. `entry` names the asset, `back` and `data` (where
-- the picture and its data go), `with_data`, the slices kept `aside` and
-- the `layout` of the sheet Studio sent (S.read), kept while it can be.
function S.export(sprite, entry)
  if entry.with_data or #sprite.frames > 1 or #sprite.tags > 0 then
    return export_sheet(sprite, entry)
  end
  -- A picture with no frame data clears any data an earlier save left,
  -- so it is never read with the wrong picture.
  remove(entry.data)
  local path = J.join(J.folder, "saving-" .. entry.asset .. ".png")
  remove(path)
  J.check(sprite:saveCopyAs(path) ~= false, "Aseprite could not save the PNG.")
  local width, height = J.dimensions(path)
  J.check(width == sprite.width and height == sprite.height, "The saved PNG has the wrong size.")
  J.publish(path, entry.back, J.join(J.folder, "previous-" .. entry.asset .. ".png"))
end

local function times_rect(r, times)
  if type(r) ~= "table" then return r end
  local out = {}
  for key, value in pairs(r) do
    out[key] = type(value) == "number" and math.tointeger(value * times) or value
  end
  return out
end

-- The frame data `text`, for a picture made `times` bigger, as a table to
-- write: every rectangle, size, centre and pivot times `times`.
function S.scaled(text, times)
  local data = json.decode(text)
  J.check(type(data) == "table" and type(data.frames) == "table" and type(data.meta) == "table",
    "Studio's frame data can't be read. Start the tool again.")
  for _, f in ipairs(data.frames) do
    J.check(type(f) == "table", "Studio's frame data can't be read. Start the tool again.")
    for _, key in ipairs({ "frame", "spriteSourceSize", "sourceSize" }) do
      f[key] = times_rect(f[key], times)
    end
  end
  data.meta.size = times_rect(data.meta.size, times)
  if type(data.meta.slices) == "table" then
    for _, s in ipairs(data.meta.slices) do
      if type(s) == "table" and type(s.keys) == "table" then
        for _, key in ipairs(s.keys) do
          if type(key) == "table" then
            key.bounds = times_rect(key.bounds, times)
            key.center = times_rect(key.center, times)
            key.pivot = times_rect(key.pivot, times)
          end
        end
      end
    end
  end
  return data
end

return S
