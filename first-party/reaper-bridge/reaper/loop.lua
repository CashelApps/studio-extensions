-- Make seamless loops in the background: the end of the part that loops
-- is blended into its start with a crossfade that keeps the level even,
-- for changing sounds and steady ones alike, so the sound runs on without
-- a click and the middle of the blend is neither louder nor quieter.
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

J.run("make_loop", function(job)
  local args = job.arguments
  local crossfade = J.number(args, "crossfade", 0.25, 0.005, 30, "Choose crossfade from 0.005 to 30 seconds.")
  local start = J.number(args, "start", nil, 0, 86400, "Choose start in seconds from the beginning of the sound.")
  local stop = J.number(args, "end", nil, 0, 86400, "Choose end in seconds from the beginning of the sound.")
  J.check((start == nil and stop == nil) or #job.objects == 1,
    "Give start or end for one sound at a time. Leave them out to loop several whole sounds.")
  local lines = {}
  for index, item in ipairs(job.objects) do
    J.on_time(index - 1, #job.objects)
    local shape = item.shape
    local rate = shape.rate
    -- The part that loops starts and ends on whole samples.
    J.check((stop or 0) <= shape.seconds + 0.001,
      "Choose start and end inside the sound, which is " .. J.seconds(shape.seconds) .. " long.")
    local first = math.floor((start or 0) * rate + 0.5)
    local last = math.min(shape.frames, math.floor((stop or shape.seconds) * rate + 0.5))
    J.check(first < last, "Choose start and end inside the sound, which is " .. J.seconds(shape.seconds) .. " long.")
    local span = last - first
    local fade = math.max(1, math.floor(crossfade * rate + 0.5))
    J.check(fade <= span // 3, string.format(
      "%s: the crossfade can be at most a third of the part that loops (%s). Choose a shorter one.",
      J.label(item), J.seconds(span / 3 / rate)))
    -- REAPER renders the part that loops as it is, at the level it went
    -- in; the crossfade is then laid in sample by sample.
    J.new_project("loop", rate)
    local _, take = J.place(J.track(0, nil, shape.channels), item.path, 0, first / rate, span / rate)
    local made, made_shape = J.settle(item, take, 1, function()
      return J.render(item.asset, 0, span / rate, rate, shape.channels)
    end, { at = 0, count = span, peak = J.peak(item.path, shape, first, span) })
    J.check(math.abs(made_shape.frames - span) <= 1,
      "REAPER rendered " .. J.label(item) .. " at another length than asked for.")
    local looped, turned, likeness = J.loop(made, made_shape, fade, span)
    J.give_back(made, item)
    local line = string.format("%s: loops every %s with a %s crossfade (was %s long).",
      J.label(item), J.seconds(looped.seconds), J.seconds(fade / rate), J.seconds(shape.seconds))
    if turned < -0.05 then
      line = line .. string.format(" Turned down %.1f dB so the crossfade doesn't clip.", -turned)
    end
    -- The loop's ends are left where they were asked for, so a loop cut to
    -- the beat stays on it.
    -- Undo takes back the whole call, so a call of several sounds says so.
    if likeness < J.OUT_OF_STEP then
      local move = "with end or start moved by part of one cycle of its tone, at most half a cycle (5 ms for a "
        .. "100 Hz hum)"
      if #job.objects == 1 then
        line = line .. " Its end and start are out of step, so the middle of the crossfade dips. To fix it, undo "
          .. "this change in Studio, then loop it again " .. move .. "."
      else
        line = line .. string.format(" Its end and start are out of step, so the middle of the crossfade dips. "
          .. "To fix it, undo this change in Studio, which takes back all %d sounds this call looped, then loop "
          .. "this one again on its own %s, and loop the others again as before.", #job.objects, move)
      end
    end
    lines[#lines + 1] = line
  end
  return table.concat(lines, " ")
end)
