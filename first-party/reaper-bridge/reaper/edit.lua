-- Edit a sound in a REAPER project linked to Studio. Each save renders
-- the project's master mix and sends it back to the same sound, and any
-- render made to the linked file goes back the same way.
local _, script = reaper.get_action_context()
if not (type(script) == "string" and script:match("[/\\]")) then script = debug.getinfo(1, "S").source:sub(2) end
local J = dofile(script:match("^(.*[/\\])") .. "cashel_job.lua")

local function message(text)
  reaper.ShowMessageBox(text, J.TITLE, 0)
end

-- Point the project's render at this job, as a WAV of the master mix,
-- keeping the person's own choices of length, rate and channels.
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
  for _, key in ipairs({ "RENDER_SETTINGS", "RENDER_ADDTOPROJ" }) do
    if reaper.GetSetProjectInfo(project, key, 0, false) ~= 0 then
      reaper.GetSetProjectInfo(project, key, 0, true)
    end
  end
end

local linked
local ok = pcall(function()
  local job = J.start("edit_in_reaper", "open")
  J.check_reaper()
  J.check(#job.objects == 1, "Choose exactly one sound and start this tool again.")
  local item = job.objects[1]
  reaper.RecursiveCreateDirectory(job.work, 0)
  local base = job.work .. "/" .. item.asset
  local kept, note = base .. ".rpp", base .. ".studio.json"
  local project, moved
  local fresh = not J.still_ours(item, kept, note)
  if not fresh then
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
    local media = base .. "-media"
    reaper.RecursiveCreateDirectory(media, 0)
    local sound = media .. "/" .. J.id .. ".wav"
    J.copy(item.path, sound)
    J.write(kept, J.BLANK)
    project = J.open(kept)
    local shape = item.shape
    reaper.GetSetProjectInfo(project, "PROJECT_SRATE", shape.rate, true)
    reaper.GetSetProjectInfo(project, "PROJECT_SRATE_USE", 1, true)
    J.place(J.track(0, J.label(item), shape.channels), sound, 0, 0, shape.seconds)
    reaper.GetSetProjectInfo(project, "RENDER_BOUNDSFLAG", 1, true)
    reaper.GetSetProjectInfo(project, "RENDER_SRATE", shape.rate, true)
    reaper.GetSetProjectInfo(project, "RENDER_CHANNELS", shape.channels, true)
    reaper.GetSetProjectInfo(project, "RENDER_TAILFLAG", 0, true)
  end
  aim(project, item)
  reaper.Main_SaveProject(project, false)
  J.check(reaper.IsProjectDirty(project) == 0,
    "Could not save the REAPER project. Allow REAPER to write in Studio's work folder.")
  if fresh then J.write(note, J.encode({ content = item.content or "" })) end
  linked = { item = item, kept = kept, target = J.folder .. "/render/" .. item.asset .. ".wav",
    text = J.read(kept), count = reaper.GetProjectStateChangeCount(project), size = -1, steady = 0,
    next = 0, told = false }
  if moved then
    message("The sound changed in Studio since you last edited it here, so this is a new project made "
      .. "from Studio's copy. Your previous REAPER project is beside it, with -previous- in its name.")
  end
end)

if not ok then
  message(J.problem() or "Check the sound and allow REAPER to read and write this Studio job.")
  return
end

-- Hand a finished render to Studio, whether this script or the person
-- made it. A render is finished when it reads as a whole WAV file and
-- its size held still between two looks; at the end it goes at once.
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
  return pcall(J.give_back, linked.target, linked.item)
end

local function ours()
  local i = 0
  while true do
    local project, path = reaper.EnumProjects(i)
    if not project then return nil end
    if J.same_file(path, linked.kept) then return project end
    i = i + 1
  end
end

local function render(project)
  local current = reaper.EnumProjects(-1)
  if current ~= project then reaper.SelectProjectInstance(project) end
  aim(project, linked.item)
  os.remove(linked.target)
  reaper.Main_OnCommand(J.ACTION_RENDER, 0)
  if current ~= project then reaper.SelectProjectInstance(current) end
  if not J.wav(linked.target) then
    message("Your REAPER project is saved, but REAPER did not render a sound. In File > Render, check the "
      .. "bounds cover your sound, then save again.")
  elseif not hand_over(true) then
    message("Your REAPER project is saved. Studio could not receive the sound. Check file access and save again.")
  end
end

local function watch()
  local now = reaper.time_precise()
  if now >= linked.next then
    linked.next = now + 0.4
    local project = ours()
    if not project then
      -- Saved under another name, or closed: that copy is the person's own.
      hand_over(true)
      if not linked.told then
        linked.told = true
        message("This project is no longer the one linked to Studio, so its saves stay in REAPER. "
          .. "To keep sending changes, open the sound again from Studio.")
      end
      return
    end
    -- A save leaves the project clean after a change. The file is read
    -- only then, and a render runs only when what was saved is new.
    local count = reaper.GetProjectStateChangeCount(project)
    if reaper.IsProjectDirty(project) == 0 and count ~= linked.count then
      linked.count = count
      local text = J.read(linked.kept)
      if text and text ~= linked.text then
        linked.text = text
        local rendered = pcall(render, project)
        if not rendered then
          message("Your REAPER project is saved, but REAPER could not render it for Studio. Save again to retry.")
        end
      end
    end
    hand_over(false)
  end
  reaper.defer(watch)
end

reaper.atexit(function() pcall(hand_over, true) end)
watch()
