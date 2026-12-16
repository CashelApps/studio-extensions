-- Edit the linked document locally. Only an explicit save can send a PNG,
-- or a drawing from Studio the assistant asked to save.
--
-- A picture cut into animation frames opens as those frames, with their
-- durations, tags and slices, and every save sends the whole sheet with
-- its frame data, so the game's animations follow the file. While the
-- picture is open here, Draw in Aseprite hands its drawings to this
-- window through Studio's work folder.
local J = require "job"
local S = require "sheet"
local D = require "drawing"

J.start()

local function still_ours(item, kept, note)
  if not item.content or item.content == "" or not app.fs.isFile(kept) then return false end
  local text = J.read(note, 4097)
  if not text or #text > 4096 then return false end
  local ok, value = pcall(json.decode, text)
  return ok and type(value) == "table" and value.content == item.content
end

-- The picture Studio sent: its frames cut from the sheet when it came
-- with frame data Aseprite can keep, otherwise one canvas.
local function fresh(item)
  local source = J.join(J.folder, item.file)
  local width, height = J.dimensions(source)
  local sprite = app.open(source)
  J.check(sprite and #sprite.frames == 1, "Aseprite could not open the PNG as a single canvas.")
  if not item.sheet then return sprite, {}, nil end
  local sheet, why = S.read(J.join(J.folder, item.sheet), width, height)
  if not sheet then return sprite, {}, why end
  local built, aside = S.build(sprite, sheet)
  sprite:close()
  return built, aside, nil
end

local function open_picture(work, item)
  local base = J.join(work, item.asset)
  local kept, note = base .. ".aseprite", base .. ".studio.json"
  local sprite, aside, flat
  if still_ours(item, kept, note) then
    sprite = app.open(kept)
    J.check(sprite, "Aseprite could not open the saved layered file. Check it before retrying.")
  else
    sprite, aside, flat = fresh(item)
    local staged = J.stage("saving-note.json", { content = item.content })
    if app.fs.isFile(kept) then
      local previous = base .. "-previous-" .. J.id .. ".aseprite"
      J.check(not app.fs.isFile(previous) and os.rename(kept, previous),
        "Could not preserve the previous layered file. Check the work folder and retry.")
      app.alert("The picture changed in Studio. Your previous layered file is beside this one.")
    end
    J.check(sprite:saveAs(kept) ~= false and app.fs.isFile(kept)
      and J.normalized(sprite.filename) == J.normalized(kept),
      "Could not save the layered file. Allow Aseprite to write in Studio's work folder.")
    J.publish(staged, note, J.join(J.folder, "previous-note.json"))
  end
  if flat then
    app.alert(flat .. " Saving sends the picture without frame data, and the game keeps its animations.")
  end
  return {
    sprite = sprite, kept = kept, asset = item.asset, name = item.name,
    back = J.join(J.folder, item.back),
    data = J.join(J.folder, "back/" .. item.asset .. ".json"),
    with_data = item.sheet ~= nil and not flat, aside = aside or {},
  }
end

local linked, exporting, work = {}, false, nil
local ok = pcall(function()
  local job = J.load("edit_in_aseprite", "open")
  work = J.work(job)
  for _, item in ipairs(job.objects) do
    linked[#linked + 1] = open_picture(work, item)
  end
end)

if not ok then
  app.alert(J.problem or "Check the PNG and allow Aseprite to read and write this Studio job.")
  return
end

local function send(entry)
  exporting = true
  local sent = pcall(S.export, entry.sprite, entry)
  exporting = false
  return sent
end

app.events:on("aftercommand", function(ev)
  if exporting or (ev.name ~= "SaveFile" and ev.name ~= "SaveFileAs") then return end
  local saved = app.sprite
  if not saved or saved.isModified then return end
  for _, entry in ipairs(linked) do
    local valid, same = pcall(function() return saved == entry.sprite end)
    if valid and same then
      if J.normalized(saved.filename) ~= J.normalized(entry.kept) then
        if ev.name == "SaveFileAs" then
          app.alert("This copy is separate. Save the original linked file to update Studio.")
        end
        return
      end
      if not send(entry) then
        app.alert("Your Aseprite file is saved. Studio could not receive the PNG. Check file access and save again.")
      end
      return
    end
  end
end)

-- Drawings from Studio. This window says it is open by writing
-- `<asset>.open.json` in the work folder every second; Draw in Aseprite
-- then leaves its drawing there as `<asset>.draw-<job>.json`. The window
-- takes it by renaming it into its own job folder (so it is drawn once,
-- even when the drawing job gives up at the same moment), draws it as one
-- step, and answers with `<asset>.drawn-<job>.json`.
local MOST_REQUEST = J.MOST_JOB_BYTES

local function answer(entry, rid, value)
  local staged = J.stage("drawn-" .. rid .. ".json", value)
  J.publish(staged, J.join(work, entry.asset .. ".drawn-" .. rid .. ".json"),
    J.join(J.folder, "previous-drawn.json"))
end

local function draw(entry, rid, claimed)
  local text = J.read(claimed, MOST_REQUEST + 1)
  pcall(os.remove, claimed)
  J.problem = nil
  local done, why = pcall(function()
    J.check(text and #text <= MOST_REQUEST, "The drawing is larger than 2 MB.")
    local request = json.decode(text)
    J.check(type(request) == "table" and request.job == rid and request.asset == entry.asset,
      "The drawing was meant for another picture.")
    local drawing, reason = D.read(request.arguments)
    J.check(drawing, reason)
    local sprite = entry.sprite
    local layer = D.layer(sprite)
    app.transaction("Draw from Studio", function() D.apply(sprite, drawing, layer) end)
    app.refresh()
    local label = entry.name:gsub("%c", " ")
    if request.save == true then
      J.check(sprite:saveAs(entry.kept) ~= false, "Drew it, but Aseprite could not save the file.")
      J.check(send(entry), "Drew it and saved it, but Studio could not receive the PNG.")
      return string.format("%s: %s in your open Aseprite window and saved it, so it's back in the game.",
        label, D.said(drawing))
    end
    return string.format("%s: %s in your open Aseprite window, as one step to undo there. Save there to bring it to the game.",
      label, D.said(drawing))
  end)
  if done then
    answer(entry, rid, { says = why })
  else
    answer(entry, rid, { problem = J.problem or "Aseprite could not draw it. Check the picture is open and unlocked." })
  end
end

local function inbox(entry)
  local prefix = entry.asset .. ".draw-"
  for _, name in ipairs(app.fs.listFiles(work)) do
    if name:sub(1, #prefix) == prefix then
      local rid = name:sub(#prefix + 1):match("^([0-9a-f]+)%.json$")
      if rid and #rid == 24 then
        local claimed = J.join(J.folder, "drawing-" .. rid .. ".json")
        if os.rename(J.join(work, name), claimed) then
          pcall(draw, entry, rid, claimed)
        end
      end
    end
  end
end

local function alive(entry)
  local valid, open = pcall(function() return entry.sprite.isValid end)
  return valid and open
end

local beats, timer = 0, nil
timer = Timer {
  interval = 0.5,
  ontick = function()
    local open = 0
    for _, entry in ipairs(linked) do
      local beat = J.join(work, entry.asset .. ".open.json")
      if alive(entry) then
        open = open + 1
        if beats % 2 == 0 then
          pcall(function()
            local staged = J.stage("open.json", { asset = entry.asset, job = J.id, at = os.time() })
            J.publish(staged, beat, J.join(J.folder, "previous-open.json"))
          end)
        end
        if not exporting then pcall(inbox, entry) end
      elseif not entry.closed then
        entry.closed = true
        pcall(os.remove, beat)
      end
    end
    beats = beats + 1
    if open == 0 then timer:stop() end
  end,
}
timer:start()
