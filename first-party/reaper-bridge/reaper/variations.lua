-- Make variations in the background: each copy is the sound played a
-- little higher or lower, faster or slower, louder or quieter, spread
-- evenly so no two are the same.
local _, script = reaper.get_action_context()
if not (type(script) == "string" and script:match("[/\\]")) then script = debug.getinfo(1, "S").source:sub(2) end
local J = dofile(script:match("^(.*[/\\])") .. "cashel_job.lua")

J.run("make_variations", function(job)
  local source, copies = J.pick(job, "Name the sound to vary as asset, and the copies to fill as assets.")
  local args = job.arguments
  local pitch = J.number(args, "pitch", 2, 0, 12, "Choose pitch from 0 to 12 semitones.")
  local speed = J.number(args, "speed", 0, 0, 50, "Choose speed from 0 to 50 percent.")
  local volume = J.number(args, "volume", 2, 0, 12, "Choose volume from 0 to 12 decibels.")
  J.check(pitch > 0 or speed > 0 or volume > 0, "Choose some change of pitch, speed or volume.")
  local shape = source.shape
  local peak = J.peak(source.path, shape)
  J.check(peak >= J.amplitude(-90), J.label(source) .. " is silent, so its variations would be too.")
  local count = #copies
  local half = math.ceil(count / 2)
  -- Copy j goes up for odd j and down for even j, in even steps out to
  -- the full range; volume and speed take the next settings round, so
  -- the highest copy isn't always the loudest or fastest.
  local function spread(j, range)
    return (j % 2 == 1 and 1 or -1) * math.ceil(j / 2) / half * range
  end
  local lines = {}
  for j, copy in ipairs(copies) do
    local semitones = spread(j, pitch)
    local faster = spread(j % count + 1, speed)
    local gain = math.min(J.amplitude(spread((j + 1) % count + 1, volume)), 0.98 / peak)
    local rate = 1 + faster / 100
    local length = shape.seconds / rate
    J.new_project("variation-" .. j, shape.rate)
    local clip, take = J.place(J.track(0, nil, shape.channels), source.path, 0, 0, length)
    reaper.SetMediaItemTakeInfo_Value(take, "D_PLAYRATE", rate)
    reaper.SetMediaItemTakeInfo_Value(take, "B_PPITCH", 0)
    reaper.SetMediaItemTakeInfo_Value(take, "D_PITCH", semitones)
    reaper.SetMediaItemTakeInfo_Value(take, "D_VOL", gain)
    reaper.UpdateItemInProject(clip)
    local made = J.render(copy.asset, 0, length, shape.rate, shape.channels)
    J.give_back(made, copy)
    lines[#lines + 1] = string.format("%s: pitch %+.1f semitones, speed %+.0f%%, volume %+.1f dB.",
      J.label(copy), semitones, faster, J.db(gain))
  end
  return string.format("Made %d variation%s of %s. ", count, count == 1 and "" or "s", J.label(source))
    .. table.concat(lines, " ")
end)
