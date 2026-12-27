-- Draw or animate a picture from words: a palette, rows of pixels for
-- each frame, frame durations and tags. When the person has the picture
-- open in Aseprite with Edit in Aseprite, the drawing goes to that window
-- as one step they can undo, and comes to the game when they save there
-- (or at once with `save`). Otherwise it is drawn here, hidden, and
-- comes straight back to the same asset.
-- Aseprite keeps one Lua state for every script it runs, so each run
-- loads its own copy of these, never one another script left behind.
for _, name in ipairs({ "cashel_aseprite_job", "cashel_aseprite_sheet", "cashel_aseprite_drawing" }) do
  package.loaded[name] = nil
end
local J = require "cashel_aseprite_job"
local S = require "cashel_aseprite_sheet"
local D = require "cashel_aseprite_drawing"

J.start()

-- How new an open window's last sign of life is while it takes drawings;
-- how long it has to
-- take a drawing, about two ticks of its half-second timer; and how long
-- it then has to draw it and answer. In seconds.
local FRESH, CLAIM, GRACE = 3, 1.2, 3
-- Drawing on the game's copy instead would make Studio refuse the next
-- save from that window.
local BUSY = "The picture is open in an Aseprite window that isn't answering, so nothing was drawn. "
  .. "Answer any question it shows, or close the picture there, then draw again. "
  .. "If Aseprite stopped by itself, wait two minutes and try again."

-- Waits up to `seconds` until `done()` is true. A hidden job has no
-- timers and Aseprite's scripts no sleep, so it reads the clock: kept
-- short, as the window takes a drawing on its next tick.
local function wait_until(done, seconds)
  local clock, start = os.clock(), os.time()
  while not done() do
    if os.clock() - clock > seconds or os.time() - start > seconds + 1 then return done() end
  end
  return true
end

-- Hands the drawing to the open window and returns what it said, or nil
-- when no window took it.
local function to_window(item, work)
  -- Only which job it is: the window reads the drawing from this job's
  -- own file, so it draws only what Studio asked for.
  local request = J.stage("drawing.json", { job = J.id, asset = item.asset })
  local inbox = J.join(work, item.asset .. ".draw-" .. J.id .. ".json")
  local answer = J.join(work, item.asset .. ".drawn-" .. J.id .. ".json")
  J.publish(request, inbox, J.join(J.folder, "previous-drawing.json"))
  local function taken() return not app.fs.isFile(inbox) or app.fs.isFile(answer) end
  if not wait_until(taken, CLAIM) then
    -- Take it back unless the window has taken it; whichever rename
    -- wins, the drawing is drawn once.
    if os.rename(inbox, request) then return nil end
  end
  J.check(wait_until(function() return app.fs.isFile(answer) end, GRACE),
    "Your open Aseprite window took the drawing but hasn't answered. Look there before trying again.")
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
  local aside, with_data, layout = {}, false, nil
  if item.sheet then
    local sheet, why = S.read(J.join(J.folder, item.sheet), width, height)
    J.check(sheet, why)
    local built
    built, aside = S.build(sprite, sheet)
    sprite:close()
    sprite, with_data, layout = built, true, sheet.layout
  end
  D.apply(sprite, drawing, D.layer(sprite))
  S.export(sprite, {
    asset = item.asset, back = J.join(J.folder, item.back),
    data = J.join(J.folder, "back/" .. item.asset .. ".json"),
    with_data = with_data, aside = aside, most_side = item.most_side, layout = layout,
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
  local age = work and J.open_age(work, item.asset)
  if age then
    says = age <= FRESH and to_window(item, work)
    J.check(says, BUSY)
  else
    hidden(job, item, drawing)
    says = string.format("%s: %s. It goes straight to the game.", label, D.said(drawing))
  end
  J.said({ says = says })
end)

if not ok then
  local message = J.problem or "Check the drawing and allow Aseprite to read and write this Studio job."
  pcall(J.said, { problem = message })
  error(message, 0)
end
