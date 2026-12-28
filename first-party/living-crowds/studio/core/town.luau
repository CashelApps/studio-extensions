-- A town's daily life: a few groups of people who keep different hours, so
-- that its streets fill and empty through the day as a real town's do. Each
-- group is { id, label, people, day }, and a day is a list of blocks
-- { from, doing, role } in order, `from` the minute of the day it starts.
-- A role is where a person goes: `home`, `work` and `out` are places of
-- their own, and `eat` is wherever there is something to eat.

local town = {}

local function at(hour, minute)
	return hour * 60 + (minute or 0)
end

-- What each kind of person does with a day.
local DAYS = {
	day = {
		label = "Day workers",
		blocks = {
			{ at(6, 45), "getting up", "home" },
			{ at(8), "at work", "work" },
			{ at(12, 15), "having lunch", "eat" },
			{ at(13), "at work", "work" },
			{ at(17, 15), "out for the evening", "out" },
			{ at(19, 30), "at home", "home" },
			{ at(22, 45), "asleep", "home" },
		},
	},
	early = {
		label = "The early shift",
		blocks = {
			{ at(4), "getting up", "home" },
			{ at(4, 45), "at work", "work" },
			{ at(9), "having breakfast", "eat" },
			{ at(9, 45), "at work", "work" },
			{ at(13), "out and about", "out" },
			{ at(15, 30), "at home", "home" },
			{ at(18, 30), "having supper", "eat" },
			{ at(19, 30), "at home", "home" },
			{ at(21), "asleep", "home" },
		},
	},
	late = {
		label = "The late shift",
		blocks = {
			{ at(1), "asleep", "home" },
			{ at(9), "getting up", "home" },
			{ at(11), "out and about", "out" },
			{ at(13, 30), "having lunch", "eat" },
			{ at(14, 30), "at work", "work" },
			{ at(22, 30), "at home", "home" },
		},
	},
	night = {
		label = "The night shift",
		blocks = {
			{ at(6), "at home", "home" },
			{ at(7), "asleep", "home" },
			{ at(15), "getting up", "home" },
			{ at(17), "out and about", "out" },
			{ at(19), "having supper", "eat" },
			{ at(20, 30), "at work", "work" },
		},
	},
	home = {
		label = "People at home by day",
		blocks = {
			{ at(7, 30), "getting up", "home" },
			{ at(10), "out shopping", "out" },
			{ at(12, 30), "having lunch", "eat" },
			{ at(13, 30), "at home", "home" },
			{ at(15, 30), "out for a walk", "out" },
			{ at(17, 30), "at home", "home" },
			{ at(22), "asleep", "home" },
		},
	},
	visitor = {
		label = "Visitors",
		blocks = {
			{ at(8, 45), "getting up", "home" },
			{ at(10), "seeing the sights", "out" },
			{ at(13), "having lunch", "eat" },
			{ at(14), "seeing the sights", "out" },
			{ at(18, 45), "having supper", "eat" },
			{ at(20), "out for the evening", "out" },
			{ at(23, 15), "asleep", "home" },
		},
	},
}

-- How a town lives: the groups its people are in, each a kind of day, the
-- share of everybody it has, and how many minutes later it does everything,
-- so that neighbours don't all shut their doors at one moment.
town.RHYTHMS = {
	{
		id = "working",
		label = "Working town",
		about = "Most people work days, with a rush each morning and evening.",
		groups = { { "day", 0.14, -35 }, { "day", 0.14, -10 }, { "day", 0.14, 15 }, { "day", 0.14, 40 }, { "early", 0.1, 0 }, { "late", 0.08, 0 }, { "night", 0.04, 0 }, { "home", 0.22, 0 } },
	},
	{
		id = "market",
		label = "Market town",
		about = "Up before dawn, thick with people by mid-morning and quiet at dusk.",
		groups = { { "early", 0.15, -30 }, { "early", 0.15, 0 }, { "early", 0.15, 30 }, { "day", 0.1, -20 }, { "day", 0.1, 20 }, { "home", 0.15, -20 }, { "home", 0.15, 25 }, { "late", 0.05, 0 } },
	},
	{
		id = "village",
		label = "Quiet village",
		about = "Few have far to go, and somebody is always at their door.",
		groups = { { "day", 0.17, -20 }, { "day", 0.17, 20 }, { "early", 0.16, 0 }, { "home", 0.16, -40 }, { "home", 0.16, 0 }, { "home", 0.16, 45 }, { "night", 0.02, 0 } },
	},
	{
		id = "late",
		label = "City that stays up",
		about = "Slow mornings, with the streets fullest after dark.",
		groups = { { "late", 0.15, -40 }, { "late", 0.15, 0 }, { "late", 0.15, 45 }, { "night", 0.1, -30 }, { "night", 0.1, 30 }, { "day", 0.1, -15 }, { "day", 0.1, 25 }, { "home", 0.15, 30 } },
	},
	{
		id = "holiday",
		label = "Holiday resort",
		about = "Nearly everybody is out all day, and a few look after them.",
		groups = { { "visitor", 0.18, -45 }, { "visitor", 0.18, -10 }, { "visitor", 0.18, 25 }, { "visitor", 0.18, 60 }, { "day", 0.1, 0 }, { "early", 0.08, 0 }, { "late", 0.1, 0 } },
	},
}

-- The most groups any town has.
town.MOST_GROUPS = 8
-- What eating meets, a need every person of a town with food has.
town.MEAL = "hunger"

function town.rhythm(id)
	for _, rhythm in ipairs(town.RHYTHMS) do
		if rhythm.id == id then
			return rhythm
		end
	end
	return nil
end

function town.names()
	local names = {}
	for _, rhythm in ipairs(town.RHYTHMS) do
		table.insert(names, rhythm.id)
	end
	return names
end

-- What a block is where the town `has` no such place: somebody with no
-- workplace is out instead, and with nowhere to go they stay in.
local function fitted(doing, role, before, has)
	if role == "eat" and not has.eat then
		-- Lunch is had at the desk, or in the kitchen.
		role = before or "home"
		doing = nil
	end
	if role == "work" and not has.work then
		role = "out"
		doing = "out and about"
	end
	if role == "out" and not has.out then
		role = "home"
		doing = "at home"
	end
	return doing, role
end

-- One kind of day, `later` minutes later, in a town that `has` those places.
local function day_of(kind, later, has)
	local blocks = {}
	local before
	for _, block in ipairs(DAYS[kind].blocks) do
		local doing, role = fitted(block[2], block[3], before, has)
		table.insert(blocks, { from = (block[1] + later) % 1440, doing = doing, role = role })
		before = block[3]
	end
	table.sort(blocks, function(a, b)
		return a.from < b.from
	end)
	-- A block that only goes on with the last one says nothing new.
	local day = {}
	for _, block in ipairs(blocks) do
		local last = day[#day]
		if last and last.role == block.role and (block.doing == nil or block.doing == last.doing) then
			continue
		end
		block.doing = block.doing or (if block.role == "home" then "at home" else "at work")
		table.insert(day, block)
	end
	return day
end

-- `people` shared out among a rhythm's groups, everybody placed. `has` says
-- which of `work`, `out` and `eat` the town has places for.
function town.groups(rhythm, people, has)
	local groups, left = {}, people
	for i, group in ipairs(rhythm.groups) do
		local exact = people * group[2]
		local whole = math.floor(exact + 1e-6)
		left -= whole
		table.insert(groups, { index = i, people = whole, over = exact - whole, kind = group[1], label = DAYS[group[1]].label, day = day_of(group[1], group[3], has) })
	end
	-- Whoever is left over goes where the shares fall furthest short.
	local short = table.clone(groups)
	table.sort(short, function(a, b)
		return if a.over == b.over then a.index < b.index else a.over > b.over
	end)
	for i = 1, left do
		short[(i - 1) % #short + 1].people += 1
	end
	local some = {}
	for _, group in ipairs(groups) do
		if group.people > 0 then
			table.insert(some, group)
		end
	end
	return some
end

-- What a day has somebody doing at `minute`.
function town.doing(day, minute)
	local now = day[#day]
	for _, block in ipairs(day) do
		if block.from <= minute then
			now = block
		end
	end
	return now
end

-- How many of everybody are at home, at work, out and eating at each hour.
function town.hours(groups)
	local rows = {}
	for hour = 0, 24 do
		local row = { hour = hour, home = 0, work = 0, out = 0, eat = 0 }
		for _, group in ipairs(groups) do
			local role = town.doing(group.day, hour * 60 % 1440).role
			row[role] += group.people
		end
		table.insert(rows, row)
	end
	return rows
end

-- A minute of the day as a clock shows it.
function town.clock(minute)
	return string.format("%d:%02d", math.floor(minute / 60) % 24, minute % 60)
end

-- A day in a line: "6:10 getting up, 7:25 at work, …".
function town.words(day)
	local parts = {}
	for _, block in ipairs(day) do
		table.insert(parts, town.clock(block.from) .. " " .. block.doing)
	end
	return table.concat(parts, ", ")
end

-- What to look at in a town of `people` with these many places, worst
-- first, each { level, title, words }.
function town.check(people, places, world)
	local findings = {}
	local function find(level, title, words)
		table.insert(findings, { level = level, title = title, words = words })
	end
	if places.home == 0 then
		find("error", "Nobody has a home", "Type a word your houses' names have, or right-click one in the scene and choose Give it a part in the town.")
		return findings
	end
	if world.day == nil then
		find("warning", "The clock stands still", "This game has no World object to keep the time on, so a town's day takes 24 hours of play. Add a sky first.")
	end
	if people / places.home > 12 then
		find("warning", "The homes are crowded", string.format("About %.0f people share each home. Add homes, or make the town smaller.", people / places.home))
	end
	if places.work == 0 then
		find("info", "Nobody has work to go to", "They are out by day instead. Type a word your workplaces' names have, such as shop or mill.")
	end
	if places.out == 0 then
		find("info", "There is nowhere to go", "Free time is spent at home. A square, a park or a pub brings people out in the evening.")
	end
	if places.eat == 0 then
		find("info", "There is nowhere to eat", "Meals are had at home or at work. A stall or a café draws a lunchtime crowd.")
	end
	return findings
end

return town
