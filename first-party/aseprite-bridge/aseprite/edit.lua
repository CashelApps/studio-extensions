-- Edit the linked document locally. Only an explicit save can send a PNG.
local folder = app.params["job"]
if not folder or folder == "" then folder = os.getenv("CASHEL_BRIDGE_JOB") end
local function normalized(path)
  return type(path) == "string" and path:gsub("\\", "/"):gsub("/+$", "") or ""
end

local root, id = normalized(folder):match("^(.*)/jobs/([0-9a-f]+)$")
local env = os.getenv("CASHEL_BRIDGE_JOB")
if not root or #id ~= 24 or not (root:match("^/") or root:match("^%a:/"))
   or (env and env ~= "" and normalized(env) ~= normalized(folder)) then
  error("Start this tool from Studio with its assigned job folder.", 0)
end

local join = app.fs.joinPath
local invalid = "The picture hand-off is incomplete. Start the tool again from Studio."
local problem
local function check(ok, reason)
  if not ok then
    problem = reason or invalid
    error(problem, 0)
  end
end

local function read(path, limit)
  local file = io.open(path, "rb")
  if not file then return nil end
  local text = file:read(limit)
  file:close()
  return text
end

-- Write only in the fresh job folder. Never open a previous work
-- folder note for writing, since it may be a link to another file.
local function stage_note(content)
  local path = join(folder, "saving-note.json")
  local data = json.encode({ content = content })
  local file = assert(io.open(path, "wb"))
  local written = file:write(data)
  local closed = file:close()
  check(written and closed, "Could not finish saving the picture's version note.")
  return path
end

-- Only publish complete files. On Windows, rename may require moving
-- the destination aside first. Restore it even if Aseprite throws.
local function publish(path, destination, previous)
  if os.rename(path, destination) then return end
  check(app.fs.isFile(destination) and not app.fs.isFile(previous)
    and os.rename(destination, previous), "Could not move the previous file safely.")
  local ok, moved = pcall(os.rename, path, destination)
  if not ok or not moved then
    pcall(os.rename, previous, destination)
    check(false, "Could not replace the file. Check file access and try again.")
  end
  pcall(os.remove, previous)
end

local function plain(value)
  return type(value) == "string" and #value <= 64 and value:match("^[%w_%-]+$")
end

local function load_job(tool, way)
  local text = read(join(folder, "job.json"), 2097153)
  check(text and #text <= 2097152)
  local job = json.decode(text)
  check(type(job) == "table" and job.layout == 1 and job.job == id
    and job.plugin == "cashel.aseprite-bridge" and job.tool == tool and job.way == way
    and plain(job.game) and type(job.arguments) == "table" and type(job.objects) == "table")
  check(#job.objects == 1, "Choose exactly one picture and start this tool again.")
  local item = job.objects[1]
  check(type(item) == "table" and item.kind == "image" and plain(item.asset))
  local key = item.asset:lower()
  check(key ~= "con" and key ~= "prn" and key ~= "aux" and key ~= "nul"
    and not key:match("^com%d$") and not key:match("^lpt%d$"))
  check(item.link == job.game .. "/" .. item.asset and type(item.name) == "string"
    and item.file == "out/" .. item.asset .. ".png" and item.back == "back/" .. item.asset .. ".png"
    and (item.content == nil or type(item.content) == "string"))
  check(app.fs.isFile(join(folder, item.file)), "Studio's PNG is missing. Start the tool again.")
  return job
end

local function dimensions(path)
  local header = read(path, 24)
  check(header and #header == 24 and header:sub(1, 8) == "\137PNG\r\n\26\n"
    and header:sub(13, 16) == "IHDR", "Aseprite could not read a complete PNG header.")
  local width, height = string.unpack(">I4I4", header, 17)
  check(width > 0 and height > 0)
  return width, height
end

local function still_ours(item, kept, note)
  if not item.content or item.content == "" or not app.fs.isFile(kept) then return false end
  local text = read(note, 4097)
  if not text or #text > 4096 then return false end
  local ok, value = pcall(json.decode, text)
  return ok and type(value) == "table" and value.content == item.content
end

local function open_picture(work, item)
  local base = join(work, item.asset)
  local kept, note = base .. ".aseprite", base .. ".studio.json"
  local sprite
  if still_ours(item, kept, note) then
    sprite = app.open(kept)
    check(sprite, "Aseprite could not open the saved layered file. Check it before retrying.")
  else
    local source = join(folder, item.file)
    dimensions(source)
    sprite = app.open(source)
    check(sprite and #sprite.frames == 1, "Aseprite could not open the PNG as a single canvas.")
    local staged = stage_note(item.content)
    if app.fs.isFile(kept) then
      local previous = base .. "-previous-" .. id .. ".aseprite"
      check(not app.fs.isFile(previous) and os.rename(kept, previous),
        "Could not preserve the previous layered file. Check the work folder and retry.")
      app.alert("The picture changed in Studio. Your previous layered file is beside this one.")
    end
    check(sprite:saveAs(kept) ~= false and app.fs.isFile(kept)
      and normalized(sprite.filename) == normalized(kept),
      "Could not save the layered file. Allow Aseprite to write in Studio's work folder.")
    publish(staged, note, join(folder, "previous-note.json"))
  end
  return { sprite = sprite, kept = kept, asset = item.asset, back = join(folder, item.back) }
end

local function export(sprite, entry)
  local path = join(folder, "saving-" .. entry.asset .. ".png")
  if app.fs.isFile(path) then check(os.remove(path)) end
  if #sprite.frames == 1 then
    check(sprite:saveCopyAs(path) ~= false)
  else
    -- A PNG sequence would create extra, unlinked files. Render just
    -- the first frame with its palette and retain the animation locally.
    local image = Image(sprite)
    check(image:saveAs{ filename = path, palette = sprite.palettes[1] } ~= false)
  end
  local width, height = dimensions(path)
  check(width == sprite.width and height == sprite.height)
  publish(path, entry.back, join(folder, "previous-" .. entry.asset .. ".png"))
end

local linked, exporting = {}, false
local ok = pcall(function()
  local job = load_job("edit_in_aseprite", "open")
  local expected = root .. "/work/cashel.aseprite-bridge/" .. job.game
  check(normalized(job.work) == expected and app.fs.isDirectory(job.work))
  for _, item in ipairs(job.objects) do
    linked[#linked + 1] = open_picture(job.work, item)
  end
end)

if not ok then
  app.alert(problem or "Check the PNG and allow Aseprite to read and write this Studio job.")
  return
end

app.events:on("aftercommand", function(ev)
  if exporting or (ev.name ~= "SaveFile" and ev.name ~= "SaveFileAs") then return end
  local saved = app.sprite
  if not saved or saved.isModified then return end
  for _, entry in ipairs(linked) do
    local valid, same = pcall(function() return saved == entry.sprite end)
    if valid and same then
      if normalized(saved.filename) ~= normalized(entry.kept) then
        if ev.name == "SaveFileAs" then
          app.alert("This copy is separate. Save the original linked file to update Studio.")
        end
        return
      end
      exporting = true
      local sent = pcall(export, saved, entry)
      exporting = false
      if not sent then
        app.alert("Your Aseprite file is saved. Studio could not receive the PNG. Check file access and save again.")
      end
      return
    end
  end
end)
