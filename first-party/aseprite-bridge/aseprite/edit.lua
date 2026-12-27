-- Edit the linked document locally. Only an explicit save can send a PNG,
-- or a drawing from Studio the assistant asked to save.
--
-- A picture cut into animation frames opens as those frames, with their
-- durations, tags and slices, and every save sends the whole sheet with
-- its frame data, so the game's animations follow the file. While the
-- picture is open here, Draw in Aseprite hands its drawings to this
-- window through Studio's work folder.
-- Aseprite keeps one Lua state for every script it runs, so each run
-- loads its own copy of these: a second picture opened here keeps its own
-- job folder, apart from this one's.
for _, name in ipairs({ "cashel_aseprite_job", "cashel_aseprite_sheet", "cashel_aseprite_drawing" }) do
  package.loaded[name] = nil
end
local J = require "cashel_aseprite_job"
local S = require "cashel_aseprite_sheet"
local D = require "cashel_aseprite_drawing"

J.start()

local function still_ours(item, kept, note)
  if not item.content or item.content == "" or not app.fs.isFile(kept) then return false end
  local text = J.read(note, 4097)
  if not text or #text > 4096 then return false end
  local ok, value = pcall(json.decode, text)
  return ok and type(value) == "table" and value.content == item.content
end

-- The picture Studio sent: its frames cut from the sheet when it came
-- with frame data Aseprite can keep, otherwise one canvas. Returns the
-- sprite, the slices kept aside, why it opens as one picture (or nil)
-- and how the sheet lays out its frames (S.read).
local function fresh(item)
  local source = J.join(J.folder, item.file)
  local width, height = J.dimensions(source)
  local sprite = app.open(source)
  J.check(sprite and #sprite.frames == 1, "Aseprite could not open the PNG as a single canvas.")
  if not item.sheet then return sprite, {}, nil, nil end
  local sheet, why = S.read(J.join(J.folder, item.sheet), width, height)
  if not sheet then return sprite, {}, why, nil end
  local built, aside = S.build(sprite, sheet)
  sprite:close()
  return built, aside, nil, sheet.layout
end

-- How the sheet Studio sent lays out its frames, for a layered file
-- opened again: nil when it came without frame data or its data can't
-- be read.
local function sent_layout(item)
  if not item.sheet then return nil end
  local ok, width, height = pcall(J.dimensions, J.join(J.folder, item.file))
  if not ok then return nil end
  local sheet = S.read(J.join(J.folder, item.sheet), width, height)
  return sheet and sheet.layout
end

local function open_picture(work, game, item)
  local base = J.join(work, item.asset)
  local kept, note = base .. ".aseprite", base .. ".studio.json"
  local age, opener = J.open_age(work, item.asset)
  J.check(not age or opener == J.id,
    "This picture is still open in another Aseprite window, so it wasn't opened again. Go on there, or close it first. "
    .. "If Aseprite stopped by itself, wait two minutes and try again.")
  local sprite, aside, flat, layout
  if still_ours(item, kept, note) then
    sprite = app.open(kept)
    J.check(sprite, "Aseprite could not open the saved layered file. Check it before retrying.")
    layout = sent_layout(item)
  else
    sprite, aside, flat, layout = fresh(item)
    local staged = J.stage("saving-note.json", { content = item.content })
    if app.fs.isFile(kept) then
      local previous = base .. "-previous-" .. J.id .. ".aseprite"
      J.check(not app.fs.isFile(previous) and os.rename(kept, previous),
        "Could not preserve the previous layered file. Check the work folder and retry.")
      app.alert("Your earlier layered file doesn't match the picture Studio has now, so it is kept beside this one, with -previous- in its name.")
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
    sprite = sprite, kept = kept, asset = item.asset, name = item.name, game = game,
    back = J.join(J.folder, item.back), most_side = item.most_side,
    data = J.join(J.folder, "back/" .. item.asset .. ".json"),
    with_data = item.sheet ~= nil and not flat, aside = aside or {}, layout = layout,
  }
end

local linked, exporting, work = {}, false, nil
local ok = pcall(function()
  local job = J.load("edit_in_aseprite", "open")
  work = J.work(job)
  for _, item in ipairs(job.objects) do
    linked[#linked + 1] = open_picture(work, job.game, item)
  end
end)

if not ok then
  app.alert(J.problem or "Check the PNG and allow Aseprite to read and write this Studio job.")
  return
end

-- Sends `entry`'s picture to Studio. Returns whether it went, and why
-- not in words when the bridge knows.
local function send(entry)
  exporting = true
  J.problem = nil
  local sent = pcall(S.export, entry.sprite, entry)
  exporting = false
  return sent, not sent and J.problem or nil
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
      local sent, why = send(entry)
      if not sent then
        app.alert("Your Aseprite file is saved, but Studio didn't receive it. "
          .. (why or "Check file access and save again."))
      end
      return
    end
  end
end)

-- Drawings from Studio. This window says it is open by writing
-- `<asset>.open.json` in the work folder every second; Draw in Aseprite
-- then leaves a note there, `<asset>.draw-<job>.json`, naming its job.
-- The window takes it by renaming it into its own job folder (so it is
-- drawn once, even when the drawing job gives up at the same moment),
-- reads the drawing from that job's own file in Studio's jobs folder,
-- draws it as one step, and answers with `<asset>.drawn-<job>.json`. A
-- note no Studio job stands behind is dropped unread.
local MOST_REQUEST = 4096

local function answer(entry, rid, value)
  local staged = J.stage("drawn-" .. rid .. ".json", value)
  J.publish(staged, J.join(work, entry.asset .. ".drawn-" .. rid .. ".json"),
    J.join(J.folder, "previous-drawn.json"))
end

-- The Draw in Aseprite job `rid`, read from its own job file: Studio's,
-- for this game and this picture. Its arguments are the drawing.
local function drawing_job(entry, folder, rid)
  local read, job = pcall(J.load_at, folder, rid, "draw_in_aseprite", "job")
  J.problem = nil
  J.check(read and job.game == entry.game and job.objects[1].asset == entry.asset,
    "The drawing wasn't one Studio started for this picture, so it wasn't drawn.")
  return job
end

local function draw(entry, rid, claimed, folder)
  local plain = app.fs.isFile(claimed)
  local text = plain and J.read(claimed, MOST_REQUEST + 1)
  pcall(os.remove, claimed)
  J.problem = nil
  local done, why = pcall(function()
    J.check(plain, "The drawing's note isn't a plain file, so it wasn't read.")
    J.check(text and #text <= MOST_REQUEST, "The drawing's note can't be read.")
    local read, request = pcall(json.decode, text)
    J.check(read and type(request) == "table" and request.job == rid and request.asset == entry.asset,
      "The drawing was meant for another picture.")
    local job = drawing_job(entry, folder, rid)
    local drawing, reason = D.read(job.arguments)
    J.check(drawing, reason)
    local save = job.arguments.save == true
    local sprite = entry.sprite
    -- Saved as a copy somewhere else, it is no longer the picture Studio
    -- linked: its saves don't reach the game, and saving the linked file
    -- over would lose what the person keeps there.
    J.check(J.normalized(sprite.filename) == J.normalized(entry.kept),
      "The picture open in Aseprite was saved as a copy somewhere else, so the drawing wasn't drawn. Close it, or open the picture again with Edit in Aseprite, then draw again.")
    -- Saving now would send changes the person hasn't saved themselves.
    J.check(not (save and sprite.isModified),
      "The picture open in Aseprite has changes that aren't saved, so the drawing wasn't drawn or saved. Save or undo them there, or draw without save.")
    local layer = D.layer(sprite)
    app.transaction("Draw from Studio", function() D.apply(sprite, drawing, layer) end)
    app.refresh()
    local label = entry.name:gsub("%c", " ")
    if save then
      -- This save is the drawing's own: sent once, below.
      exporting = true
      local wrote, saved = pcall(function() return sprite:saveAs(entry.kept) end)
      exporting = false
      J.check(wrote and saved ~= false, "Drew it, but Aseprite could not save the file.")
      local sent, problem = send(entry)
      J.check(sent, "Drew it and saved it, but Studio didn't receive it. "
        .. (problem or "Check file access and save again."))
      return string.format("%s: %s in your open Aseprite window and saved it, which hands it to the game.",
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
      if rid and #rid == 24 and rid ~= J.id then
        local note = J.join(work, name)
        local folder = J.join(J.join(J.root, "jobs"), rid)
        if not app.fs.isDirectory(folder) then
          -- No Studio job stands behind it: nobody waits for an answer.
          pcall(os.remove, note)
        else
          local claimed = J.join(J.folder, "drawing-" .. rid .. ".json")
          if os.rename(note, claimed) then
            pcall(draw, entry, rid, claimed, folder)
          end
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
