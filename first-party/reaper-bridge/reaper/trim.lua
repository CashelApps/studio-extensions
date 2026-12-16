-- Trim sounds in the background: cut the quiet lead-in and tail, or keep
-- the part between two times, with a short fade at each cut.
local _, script = reaper.get_action_context()
if not (type(script) == "string" and script:match("[/\\]")) then script = debug.getinfo(1, "S").source:sub(2) end
local J = dofile(script:match("^(.*[/\\])") .. "cashel_job.lua")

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
    local shape = item.shape
    local from, to
    if start or stop then
      from, to = start or 0, math.min(stop or shape.seconds, shape.seconds)
      J.check(from < to and (stop or 0) <= shape.seconds + 0.001,
        "Choose start and end inside the sound, which is " .. J.seconds(shape.seconds) .. " long.")
    else
      local threshold, first, last = J.amplitude(silence), nil, nil
      J.levels(item.path, shape, function(frame, level)
        if level >= threshold then
          first = first or frame
          last = frame
        end
      end)
      J.check(first, J.label(item) .. " is quieter than " .. silence .. " dB all through, so there is nothing to keep.")
      from = math.max(0, first / shape.rate - pad)
      to = math.min(shape.seconds, (last + 1) / shape.rate + pad)
    end
    local length = to - from
    if from < 1 / shape.rate and to > shape.seconds - 1 / shape.rate then
      lines[#lines + 1] = J.label(item) .. " has no quiet start or end to cut, so it was left as it is."
    else
      local edge = math.min(fade, length / 2)
      J.new_project("trim-" .. index, shape.rate)
      local track = J.track(0, nil, shape.channels)
      local clip = J.place(track, item.path, 0, from, length)
      J.fades(clip, from > 0 and edge or 0, to < shape.seconds and edge or 0)
      local made = J.render(item.asset, 0, length, shape.rate, shape.channels)
      J.give_back(made, item)
      lines[#lines + 1] = string.format("%s: kept %s to %s, now %s long (was %s).", J.label(item),
        J.seconds(from), J.seconds(to), J.seconds(length), J.seconds(shape.seconds))
    end
  end
  return table.concat(lines, " ")
end)
