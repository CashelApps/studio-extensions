-- Batch resize. Validate the entire hand-off before changing any picture.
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

local function write(path, value)
  local data = json.encode(value)
  local file = assert(io.open(path, "wb"))
  local written = file:write(data)
  local closed = file:close()
  assert(written and closed)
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

local function resize(sprite, item, width, height, times)
  check(sprite.width == width and sprite.height == height and #sprite.frames == 1,
    "Scale a single PNG or a sprite sheet on one canvas.")
  app.sprite = sprite
  app.command.SpriteSize { ui = false, scale = times, method = "nearest" }
  local w, h = width * times, height * times
  check(sprite.width == w and sprite.height == h, "Aseprite did not finish resizing the picture.")
  local path = join(folder, item.back)
  check(sprite:saveCopyAs(path) ~= false, "Aseprite could not save the enlarged PNG.")
  local saved_w, saved_h = dimensions(path)
  check(saved_w == w and saved_h == h, "The saved PNG has the wrong dimensions.")
  local label = item.name:gsub("%c", " ")
  return string.format("%s: %d by %d pixels to %d by %d.", label, width, height, w, h)
end

local ok = pcall(function()
  local job = load_job("scale_pixel_art", "job")
  local times = job.arguments.times
  if times == nil then times = 2 end
  check(type(times) == "number" and times >= 2 and times <= 8 and times % 1 == 0,
    "Choose a whole number from 2 to 8 for times.")
  local lines = {}
  for _, item in ipairs(job.objects) do
    local path = join(folder, item.file)
    local width, height = dimensions(path)
    local w, h = width * times, height * times
    -- Check before opening or allocating a larger canvas. A factor of
    -- eight uses 64 times as many pixels, even for a sparse sprite sheet.
    check(w <= 32767 and h <= 32767 and w * h <= 67108864,
      "The enlarged PNG would be too large. Try a smaller factor or split the sheet.")
    local sprite = app.open(path)
    check(sprite, "Aseprite could not open the PNG.")
    local resized, line = pcall(resize, sprite, item, width, height, times)
    sprite:close()
    check(resized, problem or "Aseprite could not finish resizing the PNG.")
    lines[#lines + 1] = line
  end
  write(join(folder, "said.json"), { says = table.concat(lines, " ") })
end)

if not ok then
  local message = problem or "Check the PNG and allow Aseprite to read and write this Studio job."
  pcall(write, join(folder, "said.json"), { problem = message })
  error(message, 0)
end
