-- Normalise sounds in the background: to a peak level, or to a loudness
-- in LUFS held under -1 dB true peak. What comes out is measured and set
-- right once more if REAPER's mix moved it.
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

local CEILING = -1

local function loudness_gain(path, level)
  local source = J.check(reaper.PCM_Source_CreateFromFile(path), "REAPER could not read the sound.")
  local gain = reaper.CalculateNormalization(source, 0, level, 0, 0)
  local ceiling = reaper.CalculateNormalization(source, 3, CEILING, 0, 0)
  if reaper.PCM_Source_Destroy then reaper.PCM_Source_Destroy(source) end
  local finite = function(x) return type(x) == "number" and x > 0 and x < math.huge end
  J.check(finite(gain) and finite(ceiling), "REAPER could not measure the sound's loudness.")
  return gain, ceiling
end

J.run("normalise_sound", function(job)
  local args = job.arguments
  local to = args.to
  if to == nil or to == J.null then to = "peak" end
  J.check(to == "peak" or to == "loudness", 'Choose "peak" or "loudness" for to.')
  local level
  if to == "peak" then
    level = J.number(args, "level", -1, -40, 0, "For a peak, choose a level from -40 to 0 dB.")
  else
    level = J.number(args, "level", -16, -40, -5, "For loudness, choose a level from -40 to -5 LUFS.")
  end
  local lines = {}
  for index, item in ipairs(job.objects) do
    J.on_time(index - 1, #job.objects)
    local shape = item.shape
    -- Loudness in LUFS is measured over 0.4-second blocks, so a shorter
    -- sound has none to measure.
    J.check(to == "peak" or shape.seconds >= 0.4, J.label(item) .. " is shorter than 0.4 seconds, too short to "
      .. "measure its loudness. Normalise it to a peak instead.")
    local peak = J.peak(item.path, shape)
    J.check(peak >= J.amplitude(-90), J.label(item) .. " is silent, so it can't be normalised.")
    J.new_project("normalise-" .. index, shape.rate)
    local track = J.track(0, nil, shape.channels)
    local _, take = J.place(track, item.path, 0, 0, shape.seconds)
    local gain, held
    if to == "peak" then
      gain = J.amplitude(level) / peak
    else
      local ceiling
      gain, ceiling = loudness_gain(item.path, level)
      if ceiling < gain then gain, held = ceiling, true end
    end
    J.check(gain <= J.amplitude(60), J.label(item) .. " is too quiet to raise that far. Record or make it louder first.")
    reaper.SetMediaItemTakeInfo_Value(take, "D_VOL", gain)
    local made, made_shape = J.render(item.asset, 0, shape.seconds, shape.rate, shape.channels)
    local off
    if to == "peak" then
      local got = J.peak(made, made_shape)
      off = got > 0 and J.amplitude(level) / got or 1
    elseif not held then
      off = loudness_gain(made, level)
    else
      off = 1
    end
    if math.abs(J.db(off)) > 0.05 then
      gain = gain * off
      reaper.SetMediaItemTakeInfo_Value(take, "D_VOL", gain)
      made, made_shape = J.render(item.asset, 0, shape.seconds, shape.rate, shape.channels)
    end
    local now = J.db(J.peak(made, made_shape))
    J.give_back(made, item)
    if to == "peak" then
      lines[#lines + 1] = string.format("%s: peak was %.1f dB, now %.1f dB.", J.label(item), J.db(peak), now)
    elseif held then
      lines[#lines + 1] = string.format(
        "%s: changed by %+.1f dB and held at -1 dB true peak, so it is quieter than %g LUFS. Peak now %.1f dB.",
        J.label(item), J.db(gain), level, now)
    else
      lines[#lines + 1] = string.format("%s: changed by %+.1f dB to %g LUFS. Peak now %.1f dB.",
        J.label(item), J.db(gain), level, now)
    end
  end
  return table.concat(lines, " ")
end)
