-- Show crowds: what the popup's live views show, on a copy of the game that
-- only they play. It aims the view where the crowds of a page are seen
-- best, draws over them which is which, and tries out what the person has
-- set there. Run by itself it only says what it would show.

local cues = require("./core/cues")
local days = require("./core/days")
local game = require("./cashel/game")
local names = require("./core/names")
local plan = require("./core/plan")
local say = require("./core/say")
local settle = require("./core/settle")
local view = require("./core/view")

-- How far round one crowd a view shows, in a 3D game's metres, and how
-- long a day lasts there when it is let run, in minutes.
local NEAR, DAY = 13, 2

local count, people = say.count, say.people

local function about(crowd, hours, hour)
	return math.floor(crowd.people * days.at(hours, hour) + 0.5)
end

-- The crowd a page is about, or the first there is.
local function chosen(by_id, crowds, id)
	return by_id[id or ""] or crowds[1]
end

-- Where a view sees one crowd best, `times` as far round it as others do.
local function on_one(crowd, times)
	return view.crowd(game.pictured(crowd), game.roads(), game.view_reach(NEAR * (times or 1), crowd.unit))
end

local shows = {}

-- Every crowd from above, or one of them from nearer.
function shows.town(args, on)
	local hour = on.at(args.map_hour)
	local all, now = 0, 0
	local rows = {}
	for _, crowd in ipairs(on.crowds) do
		local row = table.clone(crowd)
		row.people = about(crowd, crowd.hours, hour)
		all += crowd.people
		now += row.people
		table.insert(rows, game.pictured(row))
	end
	local one = args.map_shows == "one" and chosen(on.by_id, on.crowds, args.crowd)
	local says = if one
		then string.format("“%s” at %s: %s of %s are about.", one.name, days.clock(hour), count(about(one, one.hours, hour)), people(one.people))
		else string.format("At %s, %s of %s are about. Each name says how many are there.", days.clock(hour), count(now), people(all))
	local stops = {}
	for i, stop in ipairs(on.stops) do
		stops[i] = { at = game.laid(stop.at) }
	end
	local seen = view.town(rows, stops, game.roads(), one and one.id, game.flat() ~= nil)
	if seen.unnamed > 0 and not one then
		says ..= string.format(" %s had no room for a name: see it with One crowd.", if seen.unnamed == 1 then "1 crowd" else count(seen.unnamed) .. " crowds")
	end
	return says, seen
end

-- One crowd at its busiest, as full as the page would make it.
function shows.crowd(args, on)
	local crowd = chosen(on.by_id, on.crowds, args.crowd)
	on.at(days.peak(crowd.hours))
	local says = string.format("“%s” at its busiest: %s.", crowd.name, people(crowd.people))
	if args.pick_full and args.pick_full ~= "" and args.pick_full ~= "now" then
		local was = crowd.people
		crowd.people = plan.many(crowd, args.pick_full)
		on.change:field(crowd.id, "people", crowd.people)
		on.change:show_whole(on.crowds)
		says = string.format("“%s” would have %s at its busiest. It has %s now.", crowd.name, people(crowd.people), count(was))
	end
	return says, on_one(crowd)
end

-- One crowd at an hour of the day the page would give it.
function shows.day(args, on)
	local crowd = chosen(on.by_id, on.crowds, args.crowd)
	local hours, whose = crowd.hours, "as it is"
	if args.day_show == "picked" and args.pick_day and args.pick_day ~= "" then
		hours, whose = days.of(args.pick_day, args.pick_opens, args.pick_closes) or hours, "with the day picked"
	elseif args.day_show == "drawn" and args.pick_curve and args.pick_curve.points then
		hours, whose = days.from_curve(args.pick_curve.points), "with the day drawn"
	end
	if hours ~= crowd.hours then
		on.change:hours(crowd.id, hours)
	end
	local hour = on.at(args.day_hour)
	local says = string.format("“%s” %s: %s of %s are about at %s.", crowd.name, whose, count(about(crowd, hours, hour)), people(crowd.people), days.clock(hour))
	if args.day_runs and on.world.id then
		on.change:day_length(on.world.id, DAY)
		says ..= string.format(" From there a whole day goes by in %d minutes.", DAY)
	end
	return says, on_one(crowd, 1.5)
end

-- One crowd doing the reaction the page would add, again and again.
function shows.reaction(args, on)
	local crowd = chosen(on.by_id, on.crowds, if args.cue_crowd and args.cue_crowd ~= "" then args.cue_crowd else args.crowd)
	local cue, why = cues.make({
		reaction = args.reaction,
		reach = args.reach,
		lasts = args.lasts,
		spreads = args.spreads,
	})
	if cue == nil then
		error(why, 0)
	end
	on.at(days.peak(crowd.hours))
	local thing = args.at_object and args.at_object ~= "" and game.object(args.at_object, {})
	local seen = on_one(crowd)
	local at = if thing then game.laid(thing.position) else seen.middle
	if cue.move then
		on.change:teach(crowd, cue.does, cue.move)
	end
	on.change:rehearse(crowd, cue, game.stood(at), game.scene(game.object(crowd.id)))
	if cue.reach > 0 then
		seen = view.reach(seen, at, cue.reach, game.unit())
	end
	return string.format("“%s” %s, then goes back to what it was doing. It repeats here so you can watch it.", crowd.name, cues.words(cue.does)), seen
end

-- Where cars come and go round the player.
function shows.traffic(args, on)
	local why = game.no_traffic()
	if why then
		return why
	end
	local near = args.appear_near or 90
	local far = math.max(args.appear_far or near + 130, near + 20)
	local holder = game.traffic()
	local says = string.format("Cars appear between the two rings, %g to %g metres from the player.", near, far)
	if holder then
		on.change:configure(holder.id, "traffic", {
			most = { "int", args.most_cars or 24 },
			near = { "number", near },
			far = { "number", far },
		})
	else
		says ..= " Press Use these for the traffic to have them drive."
	end
	return says, view.traffic(game.start(), near, far)
end

-- The town's homes, workplaces and places to go, with the people who would
-- live there.
function shows.homes(args, on)
	local why = game.no_town()
	if why then
		return why
	end
	local words = { home = args.town_homes, work = args.town_work, out = args.town_out, eat = args.town_food }
	local hour = on.at(args.town_hour)
	local made = settle.make(game, {
		people = args.town_people or 200,
		rhythm = args.town_rhythm,
		names = args.town_names or names.LISTS[1].id,
		words = words,
		leave = args.town_leave_out,
		minutes = args.town_minutes,
	}, on.crowds, "Living Crowds shows the town with its people", on.change)
	local says = string.format("%s and where they live, work and go, at %s.", people(args.town_people or 200), days.clock(hour))
	says ..= " Blue rings are homes, yellow work, green places to go and pink places to eat."
	local seen = view.homes(made.places)
	if seen and seen.unnamed > 0 then
		says ..= string.format(" %s more have no room for a name here.", count(seen.unnamed))
	end
	return says, seen
end

function run(input)
	local args = input.arguments or {}
	local show = shows[args.shows or "town"]
	if show == nil then
		error("`shows` is one of town, crowd, day, reaction, traffic and homes.", 0)
	end
	local crowds, by_id, stops = game.crowds()
	if #crowds == 0 and show ~= shows.traffic and show ~= shows.homes then
		return { says = "This game has no crowds to show yet.", drawings = {} }
	end
	local world, change = game.world(), game.changes()
	local on = { crowds = crowds, by_id = by_id, stops = stops, world = world, change = change }
	-- Has the view start at `hour`, or at the game's own, and says which.
	function on.at(hour)
		if hour == nil or world.id == nil then
			return world.hour
		end
		change:hour(world.id, hour)
		return hour
	end
	local says, seen = show(args, on)
	seen = game.staged(seen)
	if game.trying(input) then
		change:apply("Living Crowds shows its crowds")
	end
	-- With nothing to show, no drawings has a page say why in these words.
	return { says = says, look = seen and seen.look, drawings = if seen then seen.drawings else {} }
end
