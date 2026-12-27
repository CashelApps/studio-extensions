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
-- project as it was when its last save went to Studio, the sound Studio
-- had then, and the copy of the sound the project was made from. Anything
-- unexpected in it is dropped.
local function hex(value)
  return type(value) == "string" and #value == 24 and value:match("^[0-9a-f]+$") ~= nil
end

local function recall(path)
  local record = {}
  local text = J.read(path, 65537)
  local ok, value = pcall(J.decode, text or "")
  if not (text and #text <= 65536 and ok and J.is_object(value)) then return record end
  if type(value.sent) == "string" and value.sent:match("^%x+$") then record.sent = value.sent end
  if type(value.over) == "string" and #value.over <= 4096 then record.over = value.over end
  if hex(value.media) then record.media = value.media end
  return record
end

local function keep(linked)
  pcall(J.write, linked.mine, J.encode(linked.record))
end

-- The fingerprint of the person's linked project, read a block at a time
-- whatever its size, or a plain refusal when it is there but can't be
-- read, which REAPER couldn't open either.
local function linked_hash(path, item)
  local hash = J.hash_file(path)
  return J.check(hash, "Bridge for REAPER could not read the REAPER project for " .. J.label(item) .. ". Another "
    .. "program, such as a virus checker or a file sync app, may be holding it, or its permissions may not let "
    .. "REAPER read it. Close that program or allow access, then open the sound again from Studio.")
end

-- Every copy of the sound a REAPER project in the work folder names, or
-- nil when one of them can't be read, or there are more of them, or
-- bigger, than the bridge reads. Projects in the folders just inside it
-- count too, as when the person saved one with Save As into a folder of
-- its own. Each project is looked through for names of copies and let go.
-- Only projects count towards the caps; other files, such as REAPER's
-- timestamped backups, are passed over.
local MOST_PROJECTS = 1024
local MOST_PROJECT_TOTAL = 256 * 1024 * 1024

local function named_in(work)
  local named, count, total = {}, 0, 0
  local function look(folder)
    local names, all = J.list(folder, J.MOST_NAMES)
    if not all then return false end
    for _, name in ipairs(names) do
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
    return true
  end
  if not look(work) then return nil end
  local folders, all = J.list(work, J.MOST_NAMES, true)
  if not all then return nil end
  for _, name in ipairs(folders) do
    -- The bridge's own copies of each sound hold no projects.
    if name:sub(-6) ~= "-media" and not look(work .. "/" .. name) then return nil end
  end
  return named
end

-- Remove every copy of the sound in the media folder that no project
-- uses, as when the person deleted an older project. The projects are the
-- person's work, so the bridge never removes one. A copy stays while the
-- linked project, one kept from before or any other REAPER project in the
-- work folder names it: the person may have copied an item across from an
-- older project, or saved a copy with Save As, which REAPER starts in the
-- project's folder. Every copy stays if one of those projects can't be
-- read, or there are more than the bridge reads. Only the bridge's own
-- copies are looked at.
local function prune(record, media, work)
  local named = named_in(work)
  if not named then return end
  for _, name in ipairs(J.list(media, J.MOST_NAMES)) do
    local id = name:match("^(%x+)%.wav$") or name:match("^(%x+)%.wav%.reapeaks$")
    if id and hex(id) and id ~= record.media and not named[id] then os.remove(media .. "/" .. name) end
  end
end

local linked, held
local ok, unsent = pcall(function()
  local job = J.start("edit_in_reaper", "open")
  J.check_reaper()
  J.check(#job.objects == 1, "Choose exactly one sound and start this tool again.")
  local item = job.objects[1]
  reaper.RecursiveCreateDirectory(job.work, 0)
  -- Two windows on one project would each save over the other's work.
  J.check(not J.open_elsewhere(job.work, item), "This sound is still open in another REAPER window, so it was "
    .. "not opened again. Go on there, or close it first. If REAPER stopped by itself, wait two minutes and try again.")
  held = { work = job.work, item = item }
  J.say_open(job.work, item)
  local base = job.work .. "/" .. item.asset
  local kept, note, mine = base .. ".rpp", base .. ".studio.json", base .. ".bridge.json"
  local media = base .. "-media"
  local record = recall(mine)
  local project, moved, unsent
  local fresh = not J.still_ours(item, kept, note)
  if not fresh then
    -- A save made as the project closed never reached Studio: the project
    -- differs from the one last sent, so it is sent now. So is one that was
    -- sent but not taken, as when Studio had closed: the sound is still the
    -- one Studio had before it.
    local hash = linked_hash(kept, item)
    unsent = record.sent ~= nil and (hash ~= record.sent or record.over == item.content)
    project = J.open(kept)
  else
    if J.exists(kept) then
      local previous = base .. "-previous-" .. J.id .. ".rpp"
      J.check(not J.exists(previous) and os.rename(kept, previous),
        "Could not keep the previous REAPER project. Check the work folder and try again.")
      moved = true
    end
    -- The project's own copy of the sound, kept with it in the work
    -- folder, since the job's folder goes when REAPER closes.
    reaper.RecursiveCreateDirectory(media, 0)
    local sound = media .. "/" .. J.id .. ".wav"
    J.copy(item.path, sound)
    record.media, record.sent, record.over = J.id, nil, nil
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
  local hash = linked_hash(kept, item)
  if not unsent then record.sent, record.over = hash, nil end
  if moved then pcall(prune, record, media, job.work) end
  linked = { item = item, kept = kept, note = note, mine = mine, record = record, project = project,
    target = J.folder .. "/render/" .. item.asset .. ".wav", hash = hash, mono = item.shape.channels == 1,
    count = reaper.GetProjectStateChangeCount(project), size = -1, steady = 0, next = 0, beat = 0, told = false }
  keep(linked)
  if moved then
    message("The sound changed in Studio since you last edited it here, so this is a new project made "
      .. "from Studio's copy. Your previous REAPER project is beside it, with -previous- in its name.")
  end
  return unsent
end)

local function let_go()
  if held then pcall(J.say_closed, held.work, held.item) end
end

if not ok then
  let_go()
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
-- the save is remembered as sent, with the sound Studio had before it. A
-- save sent again as the project opened (`again`) is not sent a third time.
local function render(project, again)
  local before = J.taken(linked.note)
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
    linked.record.sent, linked.record.over = linked.hash, not again and before or nil
    keep(linked)
    return true
  end
  return false
end

-- A project saved under another name is the person's own. It still names
-- this job's folder as the place to render to, which Studio clears away
-- once REAPER closes, so REAPER's usual place is put back.
local function stop_aiming()
  local i = 0
  while true do
    local project = reaper.EnumProjects(i)
    if not project then return end
    if project == linked.project then
      local _, folder = reaper.GetSetProjectInfo_String(project, "RENDER_FILE", "", false)
      if folder and folder ~= "" and J.same_file(folder, J.folder .. "/render") then
        reaper.GetSetProjectInfo_String(project, "RENDER_FILE", "", true)
      end
      return
    end
    i = i + 1
  end
end

-- The project is gone from REAPER's tabs. A save it had that never went
-- is said plainly, and goes the next time the sound is opened.
local function gone()
  hand_over(true)
  let_go()
  stop_aiming()
  if linked.told then return end
  linked.told = true
  local hash = J.hash_file(linked.kept)
  if hash and hash ~= linked.record.sent then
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
        .. "is yours and its saves stay in REAPER. Save it once more before you close it: it then renders to a folder "
        .. "of yours, not to Studio's, which Studio clears away. To send changes again, open the sound again from Studio.")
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
    if now >= linked.beat then
      linked.beat = now + J.BEAT
      J.say_open(held.work, held.item)
    end
    -- A save leaves the project clean after a change. The file is read
    -- only then, and a render runs only when what was saved isn't what
    -- Studio last got, so a save after one that didn't go tries again.
    local count = reaper.GetProjectStateChangeCount(project)
    if reaper.IsProjectDirty(project) == 0 and count ~= linked.count then
      linked.count = count
      local hash, why = J.hash_file(linked.kept)
      if hash and hash ~= linked.record.sent then
        linked.hash = hash
        local rendered = pcall(render, project)
        if not rendered then
          message("Your REAPER project is saved, but REAPER could not render it for Studio. Save again to retry.")
        end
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
  local sent_ok, sent = pcall(render, linked.project, true)
  if sent_ok and sent then
    message("Your last save of " .. J.label(linked.item) .. " had not reached Studio, so it was sent now.")
  end
end

reaper.atexit(function()
  pcall(hand_over, true)
  let_go()
end)
watch()
