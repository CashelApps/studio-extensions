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
  -- A hidden REAPER that can't load its helpers stops, so Studio isn't left waiting.
  if os.getenv("CASHEL_BRIDGE_JOB") then reaper.Main_OnCommand(40004, 0) end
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
  local copy = base .. "-stems-" .. J.id .. ".rpp"
  J.copy(base .. ".rpp", copy)
  J.leftovers[#J.leftovers + 1] = copy
  J.leftovers[#J.leftovers + 1] = copy .. "-bak"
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
end)
