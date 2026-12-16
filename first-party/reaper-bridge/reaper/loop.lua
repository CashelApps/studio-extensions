-- Make seamless loops in the background: the end of the part that loops
-- is crossfaded into its start, so the sound runs on without a click.
local _, script = reaper.get_action_context()
if not (type(script) == "string" and script:match("[/\\]")) then script = debug.getinfo(1, "S").source:sub(2) end
local J = dofile(script:match("^(.*[/\\])") .. "cashel_job.lua")

J.run("make_loop", function(job)
  local args = job.arguments
  local crossfade = J.number(args, "crossfade", 0.25, 0.005, 30, "Choose crossfade from 0.005 to 30 seconds.")
  local start = J.number(args, "start", nil, 0, 86400, "Choose start in seconds from the beginning of the sound.")
  local stop = J.number(args, "end", nil, 0, 86400, "Choose end in seconds from the beginning of the sound.")
  J.check((start == nil and stop == nil) or #job.objects == 1,
    "Give start or end for one sound at a time. Leave them out to loop several whole sounds.")
  local lines = {}
  for index, item in ipairs(job.objects) do
    local shape = item.shape
    local from, to = start or 0, math.min(stop or shape.seconds, shape.seconds)
    J.check(from < to and (stop or 0) <= shape.seconds + 0.001,
      "Choose start and end inside the sound, which is " .. J.seconds(shape.seconds) .. " long.")
    local span = to - from
    J.check(crossfade <= span / 3, string.format(
      "%s: the crossfade can be at most a third of the part that loops (%s). Choose a shorter one.",
      J.label(item), J.seconds(span / 3)))
    local length = span - crossfade
    J.new_project("loop-" .. index, shape.rate)
    -- The body plays from the start and fades in; the seam is the last
    -- part, laid over the start and fading out, so the loop's end runs
    -- straight on into its beginning.
    local body = J.place(J.track(0, "body", shape.channels), item.path, 0, from, length)
    J.fades(body, crossfade, 0)
    local seam = J.place(J.track(1, "seam", shape.channels), item.path, 0, from + length, crossfade)
    J.fades(seam, 0, crossfade)
    local made = J.render(item.asset, 0, length, shape.rate, shape.channels)
    J.give_back(made, item)
    lines[#lines + 1] = string.format("%s: loops every %s with a %s crossfade (was %s long).",
      J.label(item), J.seconds(length), J.seconds(crossfade), J.seconds(shape.seconds))
  end
  return table.concat(lines, " ")
end)
