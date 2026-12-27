-- Render stems in the background: each named track of a music's REAPER
-- project, soloed in place, through the master mix, so every stem has
-- the same length and lines up with the others. Each fills a copy of the
-- music the assistant made first.
local function helpers()
  local _, script = reaper.get_action_context()
  if not (type(script) == "string" and script:match("[/\\]")) then script = debug.getinfo(1, "S").source:sub(2) end
  return dofile(script:match("^(.*[/\\])") .. "cashel_job.lua")
end
local loaded, J = pcall(helpers)
if not loaded then
  -- Said on screen, and REAPER stays open: it can't tell from here whether
  -- Studio started it for a hidden job, which Studio stops when its time is up.
  reaper.ShowMessageBox("Bridge for REAPER could not load its own files. Check that REAPER may read the "
    .. "plugin's folder, then try again from Studio.", "Bridge for REAPER", 0)
  return
end

local function key(name)
  return (name:gsub("^%s+", ""):gsub("%s+$", ""):lower())
end

J.run("render_stems", function(job)
  local song, targets = J.pick(job, "Name the music as asset, and the sounds to fill with stems as assets.")
  local names = job.arguments.tracks
  J.check(J.is_array(names) and #names == #targets,
    "Give tracks: one REAPER track name for each sound in assets, in the same order.")
  for _, name in ipairs(names) do
    J.check(type(name) == "string" and #name >= 1 and #name <= 128, "Write each track name as it reads in REAPER.")
  end
  local base = job.work .. "/" .. song.asset
  J.check(J.still_ours(song, base .. ".rpp", base .. ".studio.json"), "There is no REAPER project for "
    .. J.label(song) .. " that matches the game's copy. Open it with Edit in REAPER, save it there, then make stems.")
  -- Work on a copy beside the person's project, so its own media paths
  -- still hold and the project itself is never changed.
  -- The copy, and what REAPER may keep of it (a backup, its undo history
  -- and timestamped copies), are removed before REAPER quits.
  -- One left by a job Studio had to stop goes first, once its job is gone.
  local start = song.asset .. "-stems-"
  for _, left in ipairs(J.list(job.work, J.MOST_NAMES)) do
    local ours = left:sub(1, #start) == start and left:sub(#start + 1) or ""
    local id, ending = ours:match("^(%x+)%.rpp(.*)$")
    if id and #id == 24 and (ending == "" or ending == "-bak" or ending == "-UNDO")
      and not J.exists(J.root .. "/jobs/" .. id) then
      os.remove(job.work .. "/" .. left)
    end
  end
  local name = start .. J.id
  local copy = job.work .. "/" .. name .. ".rpp"
  J.copy(base .. ".rpp", copy, "Could not read the REAPER project for " .. J.label(song) .. ". Close any program "
    .. "that may be holding it, such as a virus checker or a file sync app, then try again.")
  for _, path in ipairs({ copy, copy .. "-bak", copy .. "-UNDO" }) do J.leftovers[#J.leftovers + 1] = path end
  J.backups[#J.backups + 1] = { folder = job.work .. "/Backups", start = name .. "-" }
  J.open(copy)
  local all, named = {}, {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local track = reaper.GetTrack(0, i)
    local _, name = reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "", false)
    all[#all + 1] = track
    local list = named[key(name or "")] or {}
    list[#list + 1] = track
    named[key(name or "")] = list
  end
  local picks = {}
  for j, name in ipairs(names) do
    local list = named[key(name)]
    J.check(list, 'The project has no track named "' .. J.words(name) .. '".')
    J.check(#list == 1, string.format('The project has %d tracks named "%s". Rename them so each stem has one.',
      #list, J.words(name)))
    picks[j] = list[1]
  end
  -- REAPER renders silence for a sound file it can't find, and a job in
  -- the background has nobody to ask, so a missing one stops it here.
  for _, track in ipairs(all) do
    for i = 0, reaper.CountTrackMediaItems(track) - 1 do
      local take = reaper.GetActiveTake(reaper.GetTrackMediaItem(track, i))
      local source = take and not reaper.TakeIsMIDI(take) and reaper.GetMediaItemTake_Source(take)
      while source and reaper.GetMediaSourceParent(source) do source = reaper.GetMediaSourceParent(source) end
      local file = source and reaper.GetMediaSourceFileName(source) or ""
      local _, on = reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "", false)
      J.check(file == "" or J.exists(file), 'The track "' .. J.words(on or "") .. '" uses a sound file that is '
        .. "missing. Open the music with Edit in REAPER, find or remove the file, save it there, then make stems.")
    end
  end
  local length = reaper.GetProjectLength(0)
  J.check(length > 0, "The REAPER project for " .. J.label(song) .. " is empty.")
  local shape = song.shape
  local lines = {}
  for j, target in ipairs(targets) do
    J.on_time(j - 1, #targets)
    for _, track in ipairs(all) do reaper.SetMediaTrackInfo_Value(track, "I_SOLO", 0) end
    reaper.SetMediaTrackInfo_Value(picks[j], "I_SOLO", 2)
    local made, made_shape = J.render(target.asset, 0, length, shape.rate, shape.channels)
    local silent = J.peak(made, made_shape) < J.amplitude(-90)
    J.give_back(made, target)
    if silent then
      lines[#lines + 1] = string.format('%s from "%s" is silent: check the track is not muted.',
        J.label(target), J.words(names[j]))
    else
      lines[#lines + 1] = string.format('%s from "%s".', J.label(target), J.words(names[j]))
    end
  end
  return string.format("Rendered %d stem%s of %s, each %s long. ", #targets, #targets == 1 and "" or "s",
    J.label(song), J.seconds(length)) .. table.concat(lines, " ")
    .. " REAPER leaves out an effect whose plugin is missing here and doesn't say so, so listen to them."
end)
