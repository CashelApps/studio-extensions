-- Trim sounds in the background: cut the quiet lead-in and tail, or keep
-- the part between two times, with a short fade at each cut.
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

J.run("trim_sound", function(job)
  local args = job.arguments
  local silence = J.number(args, "silence_db", -50, -90, -10, "Choose silence_db from -90 to -10 decibels.")
  local pad = J.number(args, "pad", 0.01, 0, 1, "Choose pad from 0 to 1 second.")
  local fade = J.number(args, "fade", 0.005, 0, 1, "Choose fade from 0 to 1 second.")
  local start = J.number(args, "start", nil, 0, 86400, "Choose start in seconds from the beginning of the sound.")
  local stop = J.number(args, "end", nil, 0, 86400, "Choose end in seconds from the beginning of the sound.")
  J.check((start == nil and stop == nil) or #job.objects == 1,
    "Give start or end for one sound at a time. Leave them out to cut silence from several sounds.")
  local lines = {}
  for index, item in ipairs(job.objects) do
    J.on_time(index - 1, #job.objects)
    local shape = item.shape
    local rate, frames = shape.rate, shape.frames
    -- Cuts fall on whole samples, so what is kept is the source's own.
    local first, last
    if start or stop then
      J.check((stop or 0) <= shape.seconds + 0.001,
        "Choose start and end inside the sound, which is " .. J.seconds(shape.seconds) .. " long.")
      first = math.floor((start or 0) * rate + 0.5)
      last = math.min(frames, math.floor((stop or shape.seconds) * rate + 0.5))
      J.check(first < last, "Choose start and end inside the sound, which is " .. J.seconds(shape.seconds) .. " long.")
    else
      local threshold, loud_first, loud_last = J.amplitude(silence), nil, nil
      J.levels(item.path, shape, function(frame, level)
        if level >= threshold then
          loud_first = loud_first or frame
          loud_last = frame
        end
      end)
      J.check(loud_first, J.label(item) .. " is quieter than " .. silence .. " dB all through, so there is nothing to keep.")
      local margin = math.floor(pad * rate + 0.5)
      first = math.max(0, loud_first - margin)
      last = math.min(frames, loud_last + 1 + margin)
    end
    if first == 0 and last == frames then
      if start or stop then
        lines[#lines + 1] = "The start and end given cover the whole of " .. J.label(item) .. ", so it was left as it is."
      else
        lines[#lines + 1] = J.label(item) .. " has no quiet start or end to cut, so it was left as it is."
      end
    else
      local from, to, length = first / rate, last / rate, (last - first) / rate
      local edge = math.floor(math.min(fade, length / 2) * rate + 0.5)
      local fade_in = first > 0 and edge or 0
      local fade_out = last < frames and edge or 0
      J.new_project("trim", rate)
      local track = J.track(0, nil, shape.channels)
      local clip, take = J.place(track, item.path, 0, from, length)
      J.fades(clip, fade_in / rate, fade_out / rate)
      -- The part between the fades must come out at the level it went in.
      local inside = (last - first) - fade_in - fade_out
      local compare = inside > 0 and { at = fade_in, count = inside,
        peak = J.peak(item.path, shape, first + fade_in, inside) } or nil
      local made = J.settle(item, take, 1, function()
        return J.render(item.asset, 0, length, rate, shape.channels)
      end, compare)
      J.give_back(made, item)
      lines[#lines + 1] = string.format("%s: kept %s to %s, now %s long (was %s).", J.label(item),
        J.seconds(from), J.seconds(to), J.seconds(length), J.seconds(shape.seconds))
    end
  end
  return table.concat(lines, " ")
end)
