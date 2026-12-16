-- Draw or animate a picture from words: a palette, rows of pixels for
-- each frame, frame durations and tags. When the person has the picture
-- open in Aseprite with Edit in Aseprite, the drawing goes to that window
-- as one step they can undo, and comes to the game when they save there
-- (or at once with `save`). Otherwise it is drawn here, hidden, and
-- comes straight back to the same asset.
local J = require "job"
local S = require "sheet"
local D = require "drawing"

J.start()

-- How long an open window's last sign of life counts, and how long to
-- wait for it to answer, in seconds.
local FRESH, WAIT, GRACE = 3, 4, 3

local function beat(work, asset)
  local text = J.read(J.join(work, asset .. ".open.json"), 4097)
  if not text or #text > 4096 then return nil end
  local ok, value = pcall(json.decode, text)
  if not ok or type(value) ~= "table" or value.asset ~= asset then return nil end
  local age = os.time() - (S.whole(value.at, 0, 1e12) or 0)
  return age >= 0 and age <= FRESH
end

-- Waits up to `seconds` for `path` to appear. A hidden job has no timers,
-- so it checks the clock.
local function wait_for(path, seconds)
  local start, clock = os.time(), os.clock()
  while not app.fs.isFile(path) do
    if os.time() - start > seconds or os.clock() - clock > seconds then return false end
  end
  return true
end

-- Hands the drawing to the open window and returns what it said, or nil
-- when no window took it.
local function to_window(job, item, work)
  local request = J.stage("drawing.json", {
    job = J.id, asset = item.asset, arguments = job.arguments,
    save = job.arguments.save == true,
  })
  local inbox = J.join(work, item.asset .. ".draw-" .. J.id .. ".json")
  local answer = J.join(work, item.asset .. ".drawn-" .. J.id .. ".json")
  J.publish(request, inbox, J.join(J.folder, "previous-drawing.json"))
  if not wait_for(answer, WAIT) then
    -- Take it back unless the window has taken it; whichever rename
    -- wins, the drawing is drawn once.
    if os.rename(inbox, request) then return nil end
    J.check(wait_for(answer, GRACE),
      "Your open Aseprite window took the drawing but hasn't answered. Look there before trying again.")
  end
  local text = J.read(answer, 65537)
  pcall(os.remove, answer)
  local ok, said = pcall(json.decode, text or "")
  J.check(ok and type(said) == "table", "Your open Aseprite window's answer can't be read.")
  if type(said.problem) == "string" then J.check(false, said.problem) end
  return type(said.says) == "string" and said.says or "Drew it in your open Aseprite window."
end

local function hidden(job, item, drawing)
  local source = J.join(J.folder, item.file)
  local width, height = J.dimensions(source)
  local sprite = app.open(source)
  J.check(sprite, "Aseprite could not open the PNG.")
  local aside, with_data = {}, false
  if item.sheet then
    local sheet, why = S.read(J.join(J.folder, item.sheet), width, height)
    J.check(sheet, why)
    local built
    built, aside = S.build(sprite, sheet)
    sprite:close()
    sprite, with_data = built, true
  end
  D.apply(sprite, drawing, D.layer(sprite))
  S.export(sprite, {
    asset = item.asset, back = J.join(J.folder, item.back),
    data = J.join(J.folder, "back/" .. item.asset .. ".json"),
    with_data = with_data, aside = aside,
  })
  sprite:close()
end

local ok = pcall(function()
  local job = J.load("draw_in_aseprite", "job")
  local item = job.objects[1]
  local drawing, why = D.read(job.arguments)
  J.check(drawing, why)
  local save = job.arguments.save
  J.check(save == nil or type(save) == "boolean", "save is true or false.")
  local label = item.name:gsub("%c", " ")
  local says
  local work = job.work and J.normalized(job.work) == J.root .. "/work/" .. J.plugin .. "/" .. job.game
    and app.fs.isDirectory(job.work) and job.work
  if work and beat(work, item.asset) then
    says = to_window(job, item, work)
  end
  if not says then
    hidden(job, item, drawing)
    says = string.format("%s: %s. It's back in the game.", label, D.said(drawing))
  end
  J.said({ says = says })
end)

if not ok then
  local message = J.problem or "Check the drawing and allow Aseprite to read and write this Studio job."
  pcall(J.said, { problem = message })
  error(message, 0)
end
