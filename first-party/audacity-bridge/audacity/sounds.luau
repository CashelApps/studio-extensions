-- The jobs Audacity does hidden, in a copy of its own: trim, normalise,
-- loop and variations. Studio runs this in its safety box. `studio.send`
-- asks Audacity for one command and `studio.measure` reads one of the job's
-- own sounds; there is nothing else here to reach.
--
-- Nothing changes in the game unless `run` returns `says`. A `problem`
-- returned for one sound leaves every sound in the call as it was.

local MOST_SOUNDS = 16
local MOST_MINUTES = 20
-- Quieter than this is silence: there is nothing to turn up.
local SILENT = -90
-- As loud as a sound may come back, a hair under full scale.
local FULL = -0.1
-- More than a job can take a sound past full scale: 12 dB louder, which is
-- 4 times, and a change of pitch can raise its peaks a little as well.
local ROOM = 8

local Problem = {}

-- Stops the job with words for the person.
local function check(ok, words)
  if not ok then
    error(setmetatable({ words = words }, Problem), 0)
  end
  return ok
end

local function send(command, with, file)
  return studio.send({ command = command, with = with or {}, file = file }).answer
end

local function selected(track)
  send("SelectTracks", { Track = track, TrackCount = 1, Mode = "Set" })
end

local function selected_time(from, to)
  send("SelectTime", { Start = from, End = to, RelativeTo = "ProjectStart" })
end

local function label(sound)
  return sound.name ~= "" and sound.name or sound.asset
end

local function number(args, key, usual, least, most, words)
  local value = args[key]
  if value == nil then
    return usual
  end
  check(type(value) == "number" and value >= least and value <= most, words)
  return value
end

-- `sound` alone in Audacity's project, at its own rate, all of it selected.
local function load(sound)
  check(sound.seconds and sound.seconds > 0, label(sound) .. " has nothing in it to work on.")
  check(sound.channels <= 2, label(sound) .. " has " .. sound.channels .. " channels. Audacity's jobs take one or two.")
  send("SelectAll")
  send("RemoveTracks")
  send("SetProject", { Rate = sound.rate })
  -- Audacity can ask a question of its own when a sound comes into a
  -- project with no tracks, so there is one, taken away again after.
  send("NewMonoTrack")
  send("Import2", nil, sound.file)
  selected(0)
  send("RemoveTracks")
  local clips = send("GetInfo", { Type = "Clips", Format = "JSON" })
  local whole = type(clips) == "table" and #clips == 1 and clips[1]
  check(
    whole and math.abs(whole["end"] - whole.start - sound.seconds) < 0.01 and math.abs(whole.start) < 0.001,
    "Audacity read " .. label(sound) .. " differently from Studio, so nothing was changed."
  )
  send("SelectAll")
end

-- Writes what is in the project to the file that comes back as `sound`,
-- and measures it.
local function export(sound, seconds)
  send("SelectAll")
  send("Export2", { NumChannels = sound.channels }, sound.back)
  local made = studio.measure({ file = sound.back })
  if seconds then
    check(
      math.abs(made.seconds - seconds) < 0.02,
      string.format("Audacity made %s %.2f s long instead of %.2f s, so nothing was changed.", label(sound), made.seconds, seconds)
    )
  end
  return made
end

-- As `export`, turned down when it would pass full scale: a sound's file
-- can't hold more, so the tops would be cut off.
local function export_whole(sound, seconds)
  local made = export(sound, seconds)
  if made.peak <= FULL then
    return made, false
  end
  -- The file it came to is cut off, so it doesn't tell how far over it
  -- goes. Turned down by more than any job turns a sound up, it does. All
  -- of the project goes down as one, as two blended tracks have to.
  send("Amplify", { Ratio = 1 / ROOM, AllowClipping = true })
  local over = export(sound, seconds).peak
  send("SelectAll")
  send("Amplify", { Ratio = 10 ^ ((FULL - over) / 20), AllowClipping = true })
  return export(sound, seconds), true
end

-- The part of `sound` between the times the call gives, in seconds.
local function part(sound, args)
  local from = args.start or 0
  local to = math.min(args["end"] or sound.seconds, sound.seconds)
  check(
    from < sound.seconds and to > from,
    string.format("%s is %.2f s long. Choose a start and an end inside it, the start first.", label(sound), sound.seconds)
  )
  return from, to
end

-- Leaves only `from` to `to` of the sound that is loaded: its end goes
-- first, so the times of what is left still hold.
local function keep(sound, from, to)
  if to < sound.seconds then
    selected_time(to, sound.seconds)
    send("Delete")
  end
  if from > 0 then
    selected_time(0, from)
    send("Delete")
  end
  send("SelectAll")
end

local jobs = {}

function jobs.trim_sound(sounds, args)
  local below = number(args, "silence_db", -50, -90, -10, "Choose silence_db from -90 to -10 dB.")
  local pad = number(args, "pad", 0.01, 0, 1, "Choose pad from 0 to 1 second.")
  local fade = number(args, "fade", 0.005, 0, 1, "Choose fade from 0 to 1 second.")
  local exact = args.start ~= nil or args["end"] ~= nil
  check(not exact or #sounds == 1, "Give start and end for one sound at a time.")
  local lines = {}
  for _, sound in ipairs(sounds) do
    local from, to
    if exact then
      from, to = part(sound, args)
    else
      local heard = studio.measure({ file = sound.file, below = below })
      check(
        heard.starts,
        string.format("%s is quieter than %g dB all through. Lower silence_db if it should be kept.", label(sound), below)
      )
      from = math.max(0, heard.starts - pad)
      to = math.min(sound.seconds, heard.ends + pad)
    end
    if from <= 0 and to >= sound.seconds then
      table.insert(lines, label(sound) .. " had nothing to trim.")
    else
      load(sound)
      keep(sound, from, to)
      local length = to - from
      local faded = math.min(fade, length / 2)
      if faded > 0 and from > 0 then
        selected_time(0, faded)
        send("FadeIn")
      end
      if faded > 0 and to < sound.seconds then
        selected_time(length - faded, length)
        send("FadeOut")
      end
      export(sound, length)
      table.insert(lines, string.format("%s: kept %.2f s to %.2f s of %.2f s.", label(sound), from, to, sound.seconds))
    end
  end
  return table.concat(lines, " ")
end

function jobs.normalise_sound(sounds, args)
  local to = args.to or "peak"
  check(to == "peak" or to == "loudness", "Choose peak or loudness for to.")
  local loudness = to == "loudness"
  local level
  if loudness then
    level = number(args, "level", -16, -40, -5, "For loudness, choose a level from -40 to -5 LUFS.")
  else
    level = number(args, "level", -1, -40, 0, "For peak, choose a level from -40 to 0 dB.")
  end
  local lines = {}
  for _, sound in ipairs(sounds) do
    local was = studio.measure({ file = sound.file })
    check(was.peak > SILENT, label(sound) .. " is silent, so there is nothing to turn up.")
    check(
      not loudness or sound.seconds >= 0.4,
      label(sound) .. " is shorter than 0.4 seconds, too short to measure its loudness. Normalise it to a peak instead."
    )
    load(sound)
    if loudness then
      -- Audacity can't measure the loudness of a very quiet sound, so it is
      -- turned up first.
      send("Normalize", { PeakLevel = -1, ApplyVolume = true, RemoveDcOffset = false, StereoIndependent = false })
      send("LoudnessNormalization", { LUFSLevel = level, NormalizeTo = 0, StereoIndependent = false, DualMono = true })
      local made = export(sound, sound.seconds)
      if made.peak > -1 then
        -- Louder than it can go and stay clean.
        send("Normalize", { PeakLevel = -1, ApplyVolume = true, RemoveDcOffset = false, StereoIndependent = false })
        made = export(sound, sound.seconds)
        table.insert(
          lines,
          string.format("%s: held at -1 dB peak, so it is quieter than %g LUFS.", label(sound), level)
        )
      else
        table.insert(lines, string.format("%s: %g LUFS, with its peak at %.1f dB.", label(sound), level, made.peak))
      end
    else
      send("Normalize", { PeakLevel = level, ApplyVolume = true, RemoveDcOffset = false, StereoIndependent = false })
      local made = export(sound, sound.seconds)
      table.insert(lines, string.format("%s: peak now %.1f dB, was %.1f dB.", label(sound), made.peak, was.peak))
    end
  end
  return table.concat(lines, " ")
end

function jobs.make_loop(sounds, args)
  local blend = number(args, "crossfade", 0.25, 0.005, 30, "Choose a crossfade from 0.005 to 30 seconds.")
  local kind = args.kind or "changing"
  check(kind == "changing" or kind == "steady", "Choose changing or steady for kind.")
  check((args.start == nil and args["end"] == nil) or #sounds == 1, "Give start and end for one sound at a time.")
  local lines = {}
  for _, sound in ipairs(sounds) do
    local from, to = part(sound, args)
    local length = to - from
    check(
      blend <= length / 3 + 0.0001,
      string.format("%s has %.2f s to loop, so its crossfade can be at most %.3f s.", label(sound), length, length / 3)
    )
    load(sound)
    keep(sound, from, to)
    -- The last of it goes on a track of its own under the first of it, and
    -- fades out as that fades in: where the loop ends is then where its
    -- start goes on from.
    selected_time(length - blend, length)
    send("Cut")
    send(sound.channels == 2 and "NewStereoTrack" or "NewMonoTrack")
    selected_time(0, 0)
    selected(1)
    send("Paste")
    send("SelectTracks", { Track = 0, TrackCount = 2, Mode = "Set" })
    selected_time(0, blend)
    send("CrossfadeTracks", { type = kind == "steady" and "ConstantGain" or "ConstantPower1", direction = "InOut" })
    local made, turned = export_whole(sound, length - blend)
    table.insert(
      lines,
      string.format(
        "%s loops every %.2f s, with %g s blended.%s",
        label(sound),
        made.seconds,
        blend,
        turned and " It was turned down so the blend doesn't clip." or ""
      )
    )
  end
  return table.concat(lines, " ")
end

function jobs.make_variations(sounds, args)
  local by_id = {}
  for _, sound in ipairs(sounds) do
    by_id[sound.asset] = sound
  end
  local source = check(by_id[args.asset], "Name the sound to vary as asset, and the copies to fill as assets.")
  local copies = {}
  for _, id in ipairs(args.assets or {}) do
    local copy = by_id[id]
    check(copy and copy ~= source, "List each copy in assets once, and never the sound you start from.")
    by_id[id] = nil
    table.insert(copies, copy)
  end
  check(#copies >= 1, "Name from 1 to 15 sounds to fill as assets, each a copy made first.")
  local pitch = number(args, "pitch", 2, 0, 12, "Choose pitch from 0 to 12 semitones.")
  local speed = number(args, "speed", 0, 0, 50, "Choose speed from 0 to 50 percent.")
  local volume = number(args, "volume", 2, 0, 12, "Choose volume from 0 to 12 decibels.")
  check(pitch > 0 or speed > 0 or volume > 0, "Choose some change of pitch, speed or volume.")
  check(studio.measure({ file = source.file }).peak > SILENT, label(source) .. " is silent, so its variations would be too.")
  local count = #copies
  -- Copy `at` goes up when it is odd and down when it is even, in even
  -- steps out to the whole range. Speed and volume take the next steps
  -- round, so the highest copy isn't always the fastest and loudest.
  local function spread(at, range)
    at = (at - 1) % count + 1
    return (at % 2 == 1 and 1 or -1) * math.ceil(at / 2) / math.ceil(count / 2) * range
  end
  local lines = {}
  for at, copy in ipairs(copies) do
    local higher, faster, louder = spread(at, pitch), spread(at + 1, speed), spread(at + 2, volume)
    -- It is made from the sound itself, and comes back as the copy.
    local made = table.clone(source)
    made.name, made.asset, made.back = copy.name, copy.asset, copy.back
    load(made)
    if higher ~= 0 then
      send("ChangePitch", { Percentage = (2 ^ (higher / 12) - 1) * 100, SBSMS = false })
    end
    if faster ~= 0 then
      send("SelectAll")
      send("ChangeSpeedAndPitch", { Percentage = faster })
    end
    if louder ~= 0 then
      send("SelectAll")
      send("Amplify", { Ratio = 10 ^ (louder / 20), AllowClipping = true })
    end
    local _, turned = export_whole(made)
    local changes = {}
    if higher ~= 0 then
      table.insert(changes, string.format("pitch %+.1f semitones", higher))
    end
    if faster ~= 0 then
      table.insert(changes, string.format("speed %+.0f%%", faster))
    end
    if louder ~= 0 then
      table.insert(changes, string.format("volume %+.1f dB", louder))
    end
    table.insert(
      lines,
      string.format(
        "%s: %s%s.",
        label(copy),
        table.concat(changes, ", "),
        turned and ", then turned down so it doesn't clip" or ""
      )
    )
  end
  return string.format("Made %d variation%s of %s. ", count, count == 1 and "" or "s", label(source))
    .. table.concat(lines, " ")
end

function run(input)
  local worked, said = pcall(function()
    local job = check(jobs[input.tool], "This version of the bridge has no job called that.")
    local sounds = input.objects
    check(#sounds >= 1, "Choose a sound first.")
    check(#sounds <= MOST_SOUNDS, "Name at most " .. MOST_SOUNDS .. " sounds in one call.")
    local seconds = 0
    for _, sound in ipairs(sounds) do
      seconds = seconds + (sound.seconds or 0)
    end
    check(
      seconds <= MOST_MINUTES * 60,
      string.format("These come to %.0f minutes of sound. Send at most %d in one call.", seconds / 60, MOST_MINUTES)
    )
    return job(sounds, input.arguments)
  end)
  if worked then
    return { says = said }
  end
  if getmetatable(said) == Problem then
    return { problem = said.words }
  end
  error(said, 0)
end
