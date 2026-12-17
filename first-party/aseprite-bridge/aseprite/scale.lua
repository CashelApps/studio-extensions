-- Batch resize. Validate the entire hand-off before changing any picture.
-- A sheet's frame data is enlarged with it, so its animations still line
-- up.
-- Aseprite keeps one Lua state for every script it runs, so each run
-- loads its own copy of these, never one another script left behind.
for _, name in ipairs({ "cashel_aseprite_job", "cashel_aseprite_sheet" }) do
  package.loaded[name] = nil
end
local J = require "cashel_aseprite_job"
local S = require "cashel_aseprite_sheet"

J.start()

local function resize(sprite, item, width, height, times)
  J.check(sprite.width == width and sprite.height == height and #sprite.frames == 1,
    "Scale a single PNG or a sprite sheet on one canvas.")
  app.sprite = sprite
  app.command.SpriteSize { ui = false, scale = times, method = "nearest" }
  local w, h = width * times, height * times
  J.check(sprite.width == w and sprite.height == h, "Aseprite did not finish resizing the picture.")
  local path = J.join(J.folder, item.back)
  J.check(sprite:saveCopyAs(path) ~= false, "Aseprite could not save the enlarged PNG.")
  local saved_w, saved_h = J.dimensions(path)
  J.check(saved_w == w and saved_h == h, "The saved PNG has the wrong dimensions.")
  local label = item.name:gsub("%c", " ")
  return string.format("%s: %d by %d pixels to %d by %d.", label, width, height, w, h)
end

local ok = pcall(function()
  local job = J.load("scale_pixel_art", "job")
  local times = job.arguments.times
  if times == nil then times = 2 end
  J.check(type(times) == "number" and times >= 2 and times <= 8 and times % 1 == 0,
    "Choose a whole number from 2 to 8 for times.")
  times = math.tointeger(times)
  local lines = {}
  for _, item in ipairs(job.objects) do
    local path = J.join(J.folder, item.file)
    local width, height = J.dimensions(path)
    local w, h = width * times, height * times
    -- Check before opening or allocating a larger canvas. A factor of
    -- eight uses 64 times as many pixels, even for a sparse sprite sheet,
    -- and the game would keep a larger picture smaller, its pixels and
    -- frames no longer lined up.
    local most = S.most_side(item)
    J.check(w <= most and h <= most and w * h <= S.MOST_PIXELS, string.format(
      "%s would be %d by %d pixels, larger than the %d pixels a side the game keeps of it. Choose a smaller times.",
      (item.name:gsub("%c", " ")), w, h, most))
    -- Its frame data first, so nothing is resized when it can't be read.
    local data
    if item.sheet then
      local text = J.read(J.join(J.folder, item.sheet), S.MOST_BYTES + 1)
      J.check(text and #text <= S.MOST_BYTES, "Studio's frame data is missing. Start the tool again.")
      data = S.scaled(text, times)
    end
    local sprite = app.open(path)
    J.check(sprite, "Aseprite could not open the PNG.")
    local resized, line = pcall(resize, sprite, item, width, height, times)
    sprite:close()
    J.check(resized, J.problem or "Aseprite could not finish resizing the PNG.")
    if data then
      -- Named for the picture just saved, so Studio reads them as a pair.
      data.meta.picture = J.picture_named(J.join(J.folder, item.back))
      J.stage("back/" .. item.asset .. ".json", data)
      line = line .. " Its frames were enlarged with it."
    end
    lines[#lines + 1] = line
  end
  J.said({ says = table.concat(lines, " ") })
end)

if not ok then
  local message = J.problem or "Check the PNG and allow Aseprite to read and write this Studio job."
  pcall(J.said, { problem = message })
  error(message, 0)
end
