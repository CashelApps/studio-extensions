-- Edit a sound in a REAPER project linked to Studio. Each save renders
-- the project's master mix and sends it back to the same sound, and any
-- render made to the linked file goes back the same way.
local function helpers()
  local _, script = reaper.get_action_context()
  if not (type(script) == "string" and script:match("[/\\]")) then script = debug.getinfo(1, "S").source:sub(2) end
  return dofile(script:match("^(.*[/\\])") .. "cashel_job.lua")
end
local loaded, J = pcall(helpers)
if not loaded then
  reaper.ShowMessageBox("Bridge for REAPER could not load its own files. Check that REAPER may read the "
    .. "plugin's folder, then open the sound again from Studio.", "Bridge for REAPER", 0)
  return
end

local function message(text)
  reaper.ShowMessageBox(text, J.TITLE, 0)
end

-- How many projects from before, made when the sound changed in Studio,
-- are kept beside the linked one.
local KEEP = 3

-- Point the project's render at this job, as a WAV of the master mix,
-- keeping the person's own choices of length, rate, channels and the
-- rest of their render settings.
local function aim(project, item)
  local function get(key)
    local _, value = reaper.GetSetProjectInfo_String(project, key, "", false)
    return value or ""
  end
  local folder = J.folder .. "/render"
  if not J.same_file(get("RENDER_FILE"), folder) then
    reaper.GetSetProjectInfo_String(project, "RENDER_FILE", folder, true)
  end
  if get("RENDER_PATTERN") ~= item.asset then
    reaper.GetSetProjectInfo_String(project, "RENDER_PATTERN", item.asset, true)
  end
  -- A WAV's settings start with "evaw", which reads "ZXZhd" in base64.
  local format = get("RENDER_FORMAT")
  if format:sub(1, 5) ~= "ZXZhd" and format ~= "evaw" then
    reaper.GetSetProjectInfo_String(project, "RENDER_FORMAT", "evaw", true)
  end
  local settings = math.tointeger(reaper.GetSetProjectInfo(project, "RENDER_SETTINGS", 0, false)) or 0
  if settings & J.RENDER_SOURCE_BITS ~= 0 then
    reaper.GetSetProjectInfo(project, "RENDER_SETTINGS", settings & ~J.RENDER_SOURCE_BITS, true)
  end
  if reaper.GetSetProjectInfo(project, "RENDER_ADDTOPROJ", 0, false) ~= 0 then
    reaper.GetSetProjectInfo(project, "RENDER_ADDTOPROJ", 0, true)
  end
end

-- What the bridge keeps beside a sound's project: a fingerprint of the
-- project as it was when its last save went to Studio, the copy of the
-- sound it was made from, and the projects kept from before. Anything
-- unexpected in it is dropped.
local function hex(value)
  return type(value) == "string" and #value == 24 and value:match("^[0-9a-f]+$") ~= nil
end

local function recall(path)
  local record = { previous = J.array() }
  local text = J.read(path, 65537)
  local ok, value = pcall(J.decode, text or "")
  if not (text and #text <= 65536 and ok and J.is_object(value)) then return record end
  if type(value.sent) == "string" and value.sent:match("^%x+$") then record.sent = value.sent end
  if hex(value.media) then record.media = value.media end
  if J.is_array(value.previous) then
    for _, entry in ipairs(value.previous) do
      if J.is_object(entry) and hex(entry.id) and (entry.media == nil or hex(entry.media)) then
        record.previous[#record.previous + 1] = { id = entry.id, media = entry.media }
      end
    end
  end
  return record
end

local function keep(linked)
  pcall(J.write, linked.mine, J.encode(linked.record))
end

-- The person's linked project, read whole, or a plain refusal when it is
-- too big for the bridge or can't be read.
local function linked_text(path, item)
  local text, why = J.read_project(path)
  if text then return text end
  if why == "big" then
    J.check(false, string.format("The REAPER project for %s is over %d MB, more than Bridge for REAPER reads. "
      .. "Make it smaller, for example by removing tracks, items or plugins it no longer uses, then open the "
      .. "sound again from Studio.", J.label(item), J.MOST_PROJECT_BYTES // 1048576))
  end
  J.check(false, "Bridge for REAPER could not read the REAPER project for " .. J.label(item) .. ". Another "
    .. "program, such as a virus checker or a file sync app, may be holding it, or its permissions may not let "
    .. "REAPER read it. Close that program or allow access, then open the sound again from Studio.")
end

-- Every copy of the sound a REAPER project in the work folder names, or
-- nil when one of them can't be read, or there are more of them, or
-- bigger, than the bridge reads. Projects in the folders just inside it
-- count too, as when the person saved one with Save As into a folder of
-- its own. Each project is looked through for names of copies and let go.
local MOST_PROJECTS = 1024
local MOST_PROJECT_TOTAL = 256 * 1024 * 1024
local MOST_NAMES = 4096

local function named_in(work)
  local named, count, total = {}, 0, 0
  local function look(folder)
    reaper.EnumerateFiles(folder, -1)
    for i = 0, MOST_NAMES - 1 do
      local name = reaper.EnumerateFiles(folder, i)
      if not name or name == "" then return true end
      if name:lower():sub(-4) == ".rpp" then
        count = count + 1
        if count > MOST_PROJECTS then return false end
        local text = J.read_project(folder .. "/" .. name)
        -- false: removed since the folder was listed.
        if text == nil then return false end
        if text then
          total = total + #text
          if total > MOST_PROJECT_TOTAL then return false end
          for id in text:gmatch("%f[%x](%x+)%.[wW][aA][vV]") do
            if #id == 24 then named[id:lower()] = true end
          end
        end
      end
    end
    return false
  end
  if not look(work) then return nil end
  reaper.EnumerateSubdirectories(work, -1)
  for i = 0, MOST_NAMES - 1 do
    local name = reaper.EnumerateSubdirectories(work, i)
    if not name or name == "" then return named end
    -- The bridge's own copies of each sound hold no projects.
    if name:sub(-6) ~= "-media" and not look(work .. "/" .. name) then return nil end
  end
  return nil
end

-- Remove the oldest projects from before, then every copy of the sound in
-- the media folder that no project still uses, so the work folder doesn't
-- grow with every change. A copy stays while the linked project, one
-- kept from before or any other REAPER project in the work folder names
-- it: the person may have copied an item across from an older project, or
-- saved a copy with Save As, which REAPER starts in the project's folder.
-- Every copy stays if one of those projects can't be read, or there are
-- more than the bridge reads. Only the bridge's own copies are looked at.
local function prune(record, media, base, work)
  local previous = record.previous
  if #previous <= KEEP then return end
  while #previous > KEEP do
    local old = table.remove(previous, 1)
    local project = base .. "-previous-" .. old.id .. ".rpp"
    os.remove(project)
    os.remove(project .. "-bak")
  end
  local used = { [record.media or ""] = true }
  for _, entry in ipairs(previous) do used[entry.media or ""] = true end
  local named = named_in(work)
  if not named then return end
  reaper.EnumerateFiles(media, -1)
  local names, i = {}, 0
  while #names < MOST_NAMES do
    local name = reaper.EnumerateFiles(media, i)
    if not name or name == "" then break end
    names[#names + 1] = name
    i = i + 1
  end
  for _, name in ipairs(names) do
    local id = name:match("^(%x+)%.wav$") or name:match("^(%x+)%.wav%.reapeaks$")
    if id and hex(id) and not used[id] and not named[id] then os.remove(media .. "/" .. name) end
  end
end

local linked
local ok, unsent = pcall(function()
  local job = J.start("edit_in_reaper", "open")
  J.check_reaper()
  J.check(#job.objects == 1, "Choose exactly one sound and start this tool again.")
  local item = job.objects[1]
  reaper.RecursiveCreateDirectory(job.work, 0)
  local base = job.work .. "/" .. item.asset
  local kept, note, mine = base .. ".rpp", base .. ".studio.json", base .. ".bridge.json"
  local media = base .. "-media"
  local record = recall(mine)
  local project, moved, unsent
  local fresh = not J.still_ours(item, kept, note)
  if not fresh then
    -- A save made as the project closed never reached Studio: the project
    -- differs from the one last sent, so it is sent now.
    unsent = record.sent ~= nil and J.hash(linked_text(kept, item)) ~= record.sent
    project = J.open(kept)
  else
    if J.exists(kept) then
      local previous = base .. "-previous-" .. J.id .. ".rpp"
      J.check(not J.exists(previous) and os.rename(kept, previous),
        "Could not keep the previous REAPER project. Check the work folder and try again.")
      record.previous[#record.previous + 1] = { id = J.id, media = record.media }
      moved = true
    end
    -- The project's own copy of the sound, kept with it in the work
    -- folder, since the job's folder goes when REAPER closes.
    reaper.RecursiveCreateDirectory(media, 0)
    local sound = media .. "/" .. J.id .. ".wav"
    J.copy(item.path, sound)
    record.media, record.sent = J.id, nil
    J.write(kept, J.BLANK)
    project = J.open(kept)
    local shape = item.shape
    reaper.GetSetProjectInfo(project, "PROJECT_SRATE", shape.rate, true)
    reaper.GetSetProjectInfo(project, "PROJECT_SRATE_USE", 1, true)
    J.place(J.track(0, J.label(item), shape.channels), sound, 0, 0, shape.seconds)
    reaper.GetSetProjectInfo(project, "RENDER_BOUNDSFLAG", 1, true)
    reaper.GetSetProjectInfo(project, "RENDER_SRATE", shape.rate, true)
    -- A mono sound renders as two channels and is folded back to one
    -- before it goes, so REAPER's own downmix never changes its level.
    reaper.GetSetProjectInfo(project, "RENDER_CHANNELS", math.max(2, shape.channels), true)
    reaper.GetSetProjectInfo(project, "RENDER_TAILFLAG", 0, true)
  end
  aim(project, item)
  reaper.Main_SaveProject(project, false)
  J.check(reaper.IsProjectDirty(project) == 0,
    "Could not save the REAPER project. Allow REAPER to write in Studio's work folder.")
  if fresh then J.write(note, J.encode({ content = item.content or "" })) end
  local text = linked_text(kept, item)
  if not unsent then record.sent = J.hash(text) end
  pcall(prune, record, media, base, job.work)
  linked = { item = item, kept = kept, mine = mine, record = record, project = project,
    target = J.folder .. "/render/" .. item.asset .. ".wav", text = text, mono = item.shape.channels == 1,
    count = reaper.GetProjectStateChangeCount(project), size = -1, steady = 0, next = 0, told = false }
  keep(linked)
  if moved then
    message("The sound changed in Studio since you last edited it here, so this is a new project made "
      .. "from Studio's copy. Your previous REAPER project is beside it, with -previous- in its name. "
      .. "The newest " .. KEEP .. " are kept.")
  end
  return unsent
end)

if not ok then
  message(J.problem() or "Check the sound and allow REAPER to read and write this Studio job.")
  return
end

-- Hand a finished render to Studio, whether this script or the person
-- made it. A render is finished when it reads as a whole WAV file and
-- its size held still between two looks; at the end it goes at once. A
-- mono sound's two-channel render goes back as one channel when both
-- channels are the same.
local function hand_over(now)
  local shape = J.wav(linked.target)
  if not shape then
    linked.size, linked.steady = -1, 0
    return true
  end
  if not now then
    if shape.bytes ~= linked.size then
      linked.size, linked.steady = shape.bytes, 0
      return true
    end
    linked.steady = linked.steady + 1
    if linked.steady < 2 then return true end
  end
  linked.size, linked.steady = -1, 0
  return pcall(function()
    if linked.mono and shape.channels == 2 then J.fold(linked.target, shape, true) end
    J.give_back(linked.target, linked.item)
  end)
end

local function ours()
  return J.project_at(linked.kept)
end

-- Render the saved project and send it. True once it has gone, and then
-- the save is remembered as sent.
local function render(project)
  local current = reaper.EnumProjects(-1)
  if current ~= project then reaper.SelectProjectInstance(project) end
  aim(project, linked.item)
  os.remove(linked.target)
  reaper.Main_OnCommand(J.ACTION_RENDER, 0)
  if current ~= project then reaper.SelectProjectInstance(current) end
  local shape, why = J.wav(linked.target)
  if why == "big" then
    message("Your REAPER project is saved, but its render is bigger than 128 MB, more than Bridge for REAPER "
      .. "sends to Studio. Make it shorter, then save again.")
  elseif not shape then
    message("Your REAPER project is saved, but REAPER did not render a sound. In File > Render, check the "
      .. "bounds cover your sound, then save again.")
  elseif not hand_over(true) then
    message("Your REAPER project is saved. Studio could not receive the sound. Check file access and save again.")
  else
    linked.record.sent = J.hash(linked.text)
    keep(linked)
    return true
  end
  return false
end

-- The project is gone from REAPER's tabs. A save it had that never went
-- is said plainly, and goes the next time the sound is opened.
local function gone()
  hand_over(true)
  if linked.told then return end
  linked.told = true
  local text = J.read_project(linked.kept)
  if text and J.hash(text) ~= linked.record.sent then
    message("Your last save of " .. J.label(linked.item) .. " was not sent to Studio, because the project closed "
      .. "before it could go. Open the sound again with Edit in REAPER to send it.")
    return
  end
  local i = 0
  while true do
    local project, path = reaper.EnumProjects(i)
    if not project then return end
    if project == linked.project and type(path) == "string" and path ~= "" then
      message("This project is no longer the one linked to Studio. If you saved it under another name, that copy "
        .. "is yours and its saves stay in REAPER. To send changes again, open the sound again from Studio.")
      return
    end
    i = i + 1
  end
end

local function watch()
  local now = reaper.time_precise()
  if now >= linked.next then
    linked.next = now + 0.4
    local project = ours()
    if not project then
      gone()
      return
    end
    -- A save leaves the project clean after a change. The file is read
    -- only then, and a render runs only when what was saved is new.
    local count = reaper.GetProjectStateChangeCount(project)
    if reaper.IsProjectDirty(project) == 0 and count ~= linked.count then
      linked.count = count
      local text, why = J.read_project(linked.kept)
      if text and text ~= linked.text then
        linked.text = text
        local rendered = pcall(render, project)
        if not rendered then
          message("Your REAPER project is saved, but REAPER could not render it for Studio. Save again to retry.")
        end
      elseif why == "big" then
        message(string.format("Your REAPER project is saved, but it is over %d MB, more than Bridge for REAPER "
          .. "reads, so it was not sent to Studio. Make it smaller, for example by removing tracks, items or "
          .. "plugins it no longer uses, then save again.", J.MOST_PROJECT_BYTES // 1048576))
      elseif why then
        message("Your REAPER project is saved, but Bridge for REAPER could not read it, so it was not sent to "
          .. "Studio. Another program, such as a virus checker or a file sync app, may be holding it. Save again "
          .. "to retry.")
      end
    end
    hand_over(false)
  end
  reaper.defer(watch)
end

if unsent then
  local sent_ok, sent = pcall(render, linked.project)
  if sent_ok and sent then
    message("Your last save of " .. J.label(linked.item) .. " had not reached Studio, so it was sent now.")
  end
end

reaper.atexit(function() pcall(hand_over, true) end)
watch()
