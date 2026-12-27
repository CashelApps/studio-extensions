-- The two jobs that read the project the person has open in Audacity, and
-- change nothing in it: bring its mix back to the sound it was opened on,
-- and render its tracks as stems. Studio runs this in its safety box, and
-- lets it ask Audacity only for commands that select, list and export.

local SILENT = -90

local Problem = {}

local function check(ok, words)
  if not ok then
    error(setmetatable({ words = words }, Problem), 0)
  end
  return ok
end

local function send(command, with, file)
  return studio.send({ command = command, with = with or {}, file = file }).answer
end

local function label(sound)
  return sound.name ~= "" and sound.name or sound.asset
end

-- A track's name as people compare them.
local function key(name)
  return string.lower((string.match(name, "^%s*(.-)%s*$")))
end

-- The project's sound tracks, each with its place among all of them, and
-- when the last of them ends. Audacity tells a time in six digits, so one
-- may end up to that much later.
local function sound_tracks()
  local all = send("GetInfo", { Type = "Tracks", Format = "JSON" })
  local tracks = {}
  for at, track in ipairs(type(all) == "table" and all or {}) do
    if track.kind == "wave" then
      track.at = at - 1
      table.insert(tracks, track)
    end
  end
  check(#tracks > 0, "The project in front in Audacity has no sound in it.")
  local finish = 0
  for _, track in ipairs(tracks) do
    finish = math.max(finish, track["end"])
  end
  check(finish > 0, "The project in front in Audacity has no sound in it.")
  return tracks, finish
end

-- The first few tracks by name, so the person can tell which project it
-- was. Each name is cut short and kept on one line.
local function named(tracks)
  local names = {}
  for at = 1, math.min(#tracks, 6) do
    local name = string.gsub(tracks[at].name, '[%c"]', " ")
    if utf8.len(name) > 40 then
      name = string.sub(name, 1, utf8.offset(name, 41) - 1) .. "..."
    end
    table.insert(names, '"' .. name .. '"')
  end
  return table.concat(names, ", ") .. (#tracks > 6 and string.format(" and %d more", #tracks - 6) or "")
end

-- Selects from the project's start, as Audacity's own export goes and not
-- from its first sound, to just past `finish`: Audacity ends what it writes
-- where the sound does, so nothing is added and nothing is lost.
local function select_all_of_it(finish)
  send("SelectTime", { Start = 0, End = finish * 1.00001 + 0.01, RelativeTo = "ProjectStart" })
end

local jobs = {}

function jobs.bring_from_audacity(sounds, args)
  check(#sounds == 1, "Bring back one sound at a time.")
  local sound = sounds[1]
  -- Audacity names a track after the file it was opened on.
  local opened_as = string.match(sound.back, "([^/]+)%.%w+$")
  local tracks, finish = sound_tracks()
  local ours, channels = false, 1
  for _, track in ipairs(tracks) do
    ours = ours or key(track.name) == key(opened_as)
    channels = math.max(channels, track.channels)
  end
  check(
    ours or args.any_project == true,
    string.format(
      'The project in front in Audacity has no track named "%s", so it may not be %s. Bring its window to the front, or name one of its tracks "%s", then try again.',
      opened_as,
      label(sound),
      opened_as
    )
  )
  send("SelectAll")
  select_all_of_it(finish)
  send("Export2", { NumChannels = math.min(channels, 2) }, sound.back)
  local made = studio.measure({ file = sound.back })
  check(made.peak > SILENT, "What Audacity mixed is silent. Check that its tracks aren't muted.")
  return string.format(
    "Brought %s back from Audacity: %.2f s, %s, at %d samples a second, with its peak at %.1f dB.%s%s",
    label(sound),
    made.seconds,
    made.channels == 2 and "stereo" or "mono",
    made.rate,
    made.peak,
    ours and "" or string.format(" It came from the project in front, with the tracks %s: check that is the one you meant. Undo in Studio takes it back.", named(tracks)),
    made.peak > -0.1 and " It reaches full scale, so its loudest parts may be cut off: turn it down in Audacity." or ""
  )
end

function jobs.render_stems(sounds, args)
  local by_id = {}
  for _, sound in ipairs(sounds) do
    by_id[sound.asset] = sound
  end
  local names = args.tracks or {}
  local targets = args.assets or {}
  check(#targets >= 1 and #names == #targets, "Give tracks: one Audacity track name for each sound in assets, in the same order.")
  local tracks, finish = sound_tracks()
  for _, track in ipairs(tracks) do
    check(track.solo ~= 1, "The track " .. named({ track }) .. ' is on Solo in Audacity. Turn Solo off, then try again.')
  end
  local picked = {}
  for at, name in ipairs(names) do
    local target = check(by_id[targets[at]], "List each sound in assets once.")
    by_id[targets[at]] = nil
    local found
    for _, track in ipairs(tracks) do
      if key(track.name) == key(name) then
        check(not found, 'The project has more than one track named "' .. name .. '". Rename them so each stem has one.')
        found = track
      end
    end
    check(found, 'The project in front in Audacity has no track named "' .. name .. '".')
    check(found.mute ~= 1, 'The track "' .. name .. '" is muted in Audacity. Unmute it, then try again.')
    table.insert(picked, { target = target, track = found, name = name })
  end
  local length = finish
  for _, stem in ipairs(picked) do
    send("SelectTracks", { Track = stem.track.at, TrackCount = 1, Mode = "Set" })
    select_all_of_it(finish)
    send("Export2", { NumChannels = math.min(stem.track.channels, 2) }, stem.target.back)
    length = math.max(length, studio.measure({ file = stem.target.back }).seconds)
  end
  local lines = {}
  for _, stem in ipairs(picked) do
    -- Audacity ends a stem where its track does. Stems that loop together
    -- have to be as long as each other, so each goes on to the project's end.
    local made = studio.lengthen({ file = stem.target.back, seconds = length })
    table.insert(
      lines,
      string.format('%s from "%s"%s.', label(stem.target), stem.name, made.peak <= SILENT and ", which is silent" or "")
    )
  end
  return string.format("Rendered %d stem%s, each %.2f s long. ", #lines, #lines == 1 and "" or "s", length)
    .. table.concat(lines, " ")
end

function run(input)
  local worked, said = pcall(function()
    local job = check(jobs[input.tool], "This version of the bridge has no job called that.")
    return job(input.objects, input.arguments)
  end)
  if worked then
    return { says = said }
  end
  if getmetatable(said) == Problem then
    return { problem = said.words }
  end
  error(said, 0)
end
