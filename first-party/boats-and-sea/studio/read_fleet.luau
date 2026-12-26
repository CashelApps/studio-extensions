-- The Dockyard's Fleet and Checks pages: every boat in the game, who sails
-- it and how it lies, the race, and what would stop them being sailed. It
-- reads and changes nothing.

local kit = require("./shared")
local checks = require("./checks")
local Dock = require("./dock")

-- How each state shows on the page.
local BADGES = { ok = "success", warn = "warning", bad = "error" }

function run(_input)
	local seen = checks.look()
	local boats, names = {}, {}
	for _, boat in seen.boats do
		table.insert(names, boat.name)
		table.insert(boats, {
			id = boat.id, name = boat.name, design = boat.design,
			kind = if boat.d then Dock.title(boat.d) else boat.design,
			helm = checks.helm(boat, seen.races or {}),
			state = boat.state, tone = boat.tone, badge = BADGES[boat.tone],
			about = `{if boat.d then Dock.title(boat.d) else boat.design}. At the helm: {checks.helm(boat, seen.races or {})}`,
		})
	end
	local stops, looks = 0, 0
	for _, p in seen.problems do
		if p.tone == "Fix this" then
			stops += 1
		elseif p.tone == "Worth a look" then
			looks += 1
		end
	end
	-- The page's rows hand on what to fix and where, so each says both, with
	-- no words where a problem has none.
	local told, rows = {}, {}
	for _, p in seen.problems do
		table.insert(told, `{p.tone}: {p.words}. {p.why}`)
		local row = table.clone(p)
		row.fix, row.object = p.fix or "", p.object or ""
		table.insert(rows, row)
	end
	-- Boats of the game's own with a Hull are named too: the Dockyard's
	-- checks look at them, though it didn't build them.
	local own = {}
	for _, hull in seen.hulls or {} do
		if hull.floats and not hull.ours then
			table.insert(own, hull.name)
		end
	end
	table.sort(own)
	local others = if #own > 0 then ` {table.concat(own, " and ")} {if #own == 1 then "floats" else "float"} with a Hull of {if #own == 1 then "its" else "their"} own.` else ""
	local race = (seen.races or {})[1]
	local count = stops + looks
	return {
		says = (if #boats == 0 then (if #own == 0 then "There are no boats in the game yet." else "The Dockyard has built no boats here yet.") else `{#boats} {if #boats == 1 then "boat" else "boats"}: {table.concat(names, ", ")}.`)
			.. others
			.. (if #told > 0 then " " .. table.concat(told, " ") else (if #boats > 0 then " All shipshape." else "")),
		boats = boats, any = #boats > 0, none = #boats == 0, count = #boats,
		problems = rows, trouble = #seen.problems > 0, fine = #seen.problems == 0 and #boats > 0, todo = if count > 0 then count else nil,
		summary = if stops > 0 then `{stops} {if stops == 1 then "thing stops" else "things stop"} the boats being sailed` elseif looks > 0 then `{looks} {if looks == 1 then "thing is" else "things are"} worth a look` else "All shipshape",
		tone = if stops > 0 then "error" elseif looks > 0 then "warning" else "success",
		water = #seen.waters > 0, dry = #seen.waters == 0 and not seen.flat, flat = seen.flat,
		race = race ~= nil, race_says = if race then `{race.name}: {math.max(#race.marks - 1, 0)} buoys, {race.laps} {if race.laps == 1 then "lap" else "laps"}, {if #race.boats > 0 then #race.boats .. " boats" else "every boat"}.` else "",
	}
end
