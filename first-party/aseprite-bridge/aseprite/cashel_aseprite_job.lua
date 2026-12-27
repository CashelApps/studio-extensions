-- What every script of this bridge shares: the Studio job folder it was
-- started for, plain-word checks, and safe ways to read and publish files.
-- Nothing here writes outside the job folder except by renaming a finished
-- file into place.
local M = {}

M.invalid = "The picture hand-off is incomplete. Start the tool again from Studio."
M.plugin = "cashel.aseprite-bridge"
-- The largest job file read.
M.MOST_JOB_BYTES = 2097152

function M.normalized(path)
  return type(path) == "string" and path:gsub("\\", "/"):gsub("/+$", "") or ""
end

-- Stops the script with `reason`, kept as M.problem for its last words.
function M.check(ok, reason)
  if not ok then
    M.problem = reason or M.invalid
    error(M.problem, 0)
  end
end

-- The job folder this script was started for, checked before anything
-- else: Studio's own jobs folder, a fresh 24-letter job id, and the same
-- folder Studio named in its setting when it gave one.
function M.start()
  local folder = app.params["job"]
  if not folder or folder == "" then folder = os.getenv("CASHEL_BRIDGE_JOB") end
  local root, id = M.normalized(folder):match("^(.*)/jobs/([0-9a-f]+)$")
  local env = os.getenv("CASHEL_BRIDGE_JOB")
  if not root or #id ~= 24 or not (root:match("^/") or root:match("^%a:/"))
     or (env and env ~= "" and M.normalized(env) ~= M.normalized(folder)) then
    error("Start this tool from Studio with its assigned job folder.", 0)
  end
  M.folder, M.root, M.id = folder, root, id
  M.join = app.fs.joinPath
  return M
end

-- Up to `limit` bytes of the plain file at `path`, or nil. Anything else
-- (a folder, a pipe that would never end, a device) is never opened.
function M.read(path, limit)
  if not app.fs.isFile(path) then return nil end
  local file = io.open(path, "rb")
  if not file then return nil end
  local text = file:read(limit)
  file:close()
  return text
end

-- Writes `value` as JSON to a new file in the job folder only. Never open
-- a work folder file for writing, since it may be a link to another file:
-- stage it here and publish it.
function M.stage(name, value)
  local path = M.join(M.folder, name)
  local file = assert(io.open(path, "wb"))
  local written = file:write(type(value) == "string" and value or json.encode(value))
  local closed = file:close()
  M.check(written and closed, "Could not finish writing in the Studio job folder.")
  return path
end

-- Only publish complete files. On Windows, rename may require moving the
-- destination aside first. Restore it even if Aseprite throws.
function M.publish(path, destination, previous)
  if os.rename(path, destination) then return end
  M.check(app.fs.isFile(destination) and not app.fs.isFile(previous)
    and os.rename(destination, previous), "Could not move the previous file safely.")
  local ok, moved = pcall(os.rename, path, destination)
  if not ok or not moved then
    pcall(os.rename, previous, destination)
    M.check(false, "Could not replace the file. Check file access and try again.")
  end
  pcall(os.remove, previous)
end

-- What the script says back to Studio: a line for the person, or why it
-- couldn't do the job.
function M.said(value)
  local path = M.join(M.folder, "said.json")
  local file = assert(io.open(path, "wb"))
  local written = file:write(json.encode(value))
  local closed = file:close()
  assert(written and closed)
end

function M.plain(value)
  return type(value) == "string" and #value <= 64 and value:match("^[%w_%-]+$")
end

-- The job file in `folder`, Studio's job `id`, checked whole: this
-- plugin, this tool, run this way, and exactly one picture with its files
-- where Studio puts them.
function M.load_at(folder, id, tool, way)
  local text = M.read(M.join(folder, "job.json"), M.MOST_JOB_BYTES + 1)
  M.check(text and #text <= M.MOST_JOB_BYTES)
  local job = json.decode(text)
  M.check(type(job) == "table" and job.layout == 1 and job.job == id
    and job.plugin == M.plugin and job.tool == tool and job.way == way
    and M.plain(job.game) and type(job.arguments) == "table" and type(job.objects) == "table")
  M.check(#job.objects == 1, "Choose exactly one picture and start this tool again.")
  local item = job.objects[1]
  M.check(type(item) == "table" and item.kind == "image" and M.plain(item.asset))
  local key = item.asset:lower()
  M.check(key ~= "con" and key ~= "prn" and key ~= "aux" and key ~= "nul"
    and not key:match("^com%d$") and not key:match("^lpt%d$"))
  M.check(item.link == job.game .. "/" .. item.asset and type(item.name) == "string"
    and item.file == "out/" .. item.asset .. ".png" and item.back == "back/" .. item.asset .. ".png"
    and (item.content == nil or type(item.content) == "string")
    and (item.sheet == nil or item.sheet == "out/" .. item.asset .. ".json")
    and (item.most_side == nil or M.whole(item.most_side, 1, 65535)))
  M.check(app.fs.isFile(M.join(folder, item.file)), "Studio's PNG is missing. Start the tool again.")
  return job
end

-- This script's own job file ([`M.load_at`]).
function M.load(tool, way)
  return M.load_at(M.folder, M.id, tool, way)
end

-- `value` as a whole number from `least` to `most`, or nil. JSON numbers
-- may arrive as floats.
function M.whole(value, least, most)
  if type(value) ~= "number" or value ~= value or value % 1 ~= 0
     or value < least or value > most then
    return nil
  end
  return math.tointeger(value)
end

-- The PNG at `path` as frame data names it in `meta.picture`, so Studio
-- reads a picture and its frame data only as one save's pair: its size in
-- bytes, and its last 32 bytes as lowercase hex.
function M.picture_named(path)
  M.check(app.fs.isFile(path), "Aseprite could not finish saving the PNG.")
  local file = io.open(path, "rb")
  M.check(file, "Aseprite could not read back the PNG it saved.")
  local size = file:seek("end")
  file:seek("set", math.max(0, size - 32))
  local tail = file:read(32) or ""
  file:close()
  local ends = tail:gsub(".", function(c) return string.format("%02x", c:byte()) end)
  return { bytes = math.tointeger(size), ends = ends }
end

-- The work folder Studio keeps for this plugin and game.
function M.work(job)
  local expected = M.root .. "/work/" .. M.plugin .. "/" .. job.game
  M.check(M.normalized(job.work) == expected and app.fs.isDirectory(job.work))
  return job.work
end

-- How long an open window's last sign of life counts, in seconds: long
-- enough for a window held up by a dialog, which stops its timer.
M.OPEN_FOR = 120

-- How many seconds ago a window last said it has `asset` open, and the
-- job that opened it. Nil when none does.
function M.open_age(work, asset)
  local text = M.read(M.join(work, asset .. ".open.json"), 4097)
  if not text or #text > 4096 then return nil end
  local ok, value = pcall(json.decode, text)
  if not ok or type(value) ~= "table" or value.asset ~= asset then return nil end
  local at = M.whole(value.at, 0, 1e12)
  local age = at and os.time() - at
  if not age or math.abs(age) > M.OPEN_FOR then return nil end
  return age, value.job
end

function M.dimensions(path)
  local header = M.read(path, 24)
  M.check(header and #header == 24 and header:sub(1, 8) == "\137PNG\r\n\26\n"
    and header:sub(13, 16) == "IHDR", "Aseprite could not read a complete PNG header.")
  local width, height = string.unpack(">I4I4", header, 17)
  M.check(width > 0 and height > 0)
  return width, height
end

return M
