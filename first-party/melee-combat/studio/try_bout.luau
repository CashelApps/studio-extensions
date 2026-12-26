-- The try-bout tool: two sides fight by the plugin's own rules, with no
-- game, so a style or a Weapon can be weighed against another in a moment.
-- They fight ten times, each time starting elsewhere in what they know and
-- taking turns to move first, and the popup shows one of the winner's bouts.
-- The same sides always fight the same ten.
local Bouts = require("./bouts")
local Common = require("./common")
local Frames = require("./frames")
local Core = Common.Core

-- How often the chart has a point, in seconds, the most of the story the
-- popup tells, how often they fight and how many throws each knows.
local EVERY, TOLD, BOUTS, TURNS = 0.5, 14, 10, 10

local WORDS = {
	hit = "lands",
	blocked = "is blocked with",
	parried = "is parried with",
	dodged = "misses, dodged, with",
	broken = "breaks the guard with",
}

-- One bout: who is left, and what happened with `who` 1 for the first side
-- whichever of them moved first. Every other one the second side does.
local function fight(one, two, seconds, nth)
	local a, b = table.clone(one), table.clone(two)
	a.health, b.health, a.x, b.x = 100, 100, 0, 4
	local swapped
	a.routine, b.routine, swapped = Bouts.routines(a, b, nth, TURNS)
	local told = if swapped then Frames.bout(b, a, seconds) else Frames.bout(a, b, seconds)
	if swapped then
		for _, news in ipairs(told) do
			news.who = 3 - news.who
		end
	end
	return { a, b, nth = nth, told = told, won = if a.health == b.health then 0 elseif a.health > b.health then 1 else 2 }
end

function run(input)
	local args = input.arguments or {}
	local one = Bouts.side(Common.given(args.one) or "sword", Common.given(args.one_feel) or "balanced", args.one_moves, args.one_weapon)
	local two = Bouts.side(Common.given(args.two) or "fists", Common.given(args.two_feel) or "balanced", nil, args.two_weapon)
	if one.name == two.name then
		one.name, two.name = one.name .. " (first)", two.name .. " (second)"
	end
	local seconds = math.clamp(tonumber(args.seconds) or 40, 5, 60)
	local bouts, wins = {}, { [0] = 0, 0, 0 }
	for nth = 1, BOUTS do
		bouts[nth] = fight(one, two, seconds, nth)
		wins[bouts[nth].won] += 1
	end
	local winner = if wins[1] == wins[2] then 0 elseif wins[1] > wins[2] then 1 else 2
	local shown = bouts[1]
	for _, bout in ipairs(bouts) do
		if bout.won == winner then
			shown = bout
			break
		end
	end
	local told = shown.told
	one, two = shown[1], shown[2]

	local sides = { one, two }
	local rate = one.rules.rate
	local last = if #told > 0 then told[#told].at else 0
	local over = one.health <= 0 or two.health <= 0
	local long = if over then last / rate else seconds
	-- Their health as it went, a point every half second.
	local rows, health, at = {}, { 100, 100 }, 1
	for i = 0, math.ceil(long / EVERY) do
		while told[at] and told[at].at <= i * EVERY * rate do
			if told[at].health then
				health[3 - told[at].who] = told[at].health
			end
			at += 1
		end
		rows[i + 1] = { at = i * EVERY, one = math.max(0, health[1]), two = math.max(0, health[2]) }
	end
	local count = { {}, {} }
	local story = {}
	for _, news in ipairs(told) do
		if WORDS[news.what] then
			local mine = count[news.who]
			mine[news.what] = (mine[news.what] or 0) + 1
			mine.most = math.max(mine.most or 0, news.combo or 0)
		end
	end
	for i = #told, 1, -1 do
		local news = told[i]
		if WORDS[news.what] and news.move and #story < TOLD then
			table.insert(story, 1, {
				at = string.format("%.1f s", news.at / rate),
				who = sides[news.who].name,
				words = sides[news.who].name .. " " .. WORDS[news.what] .. " " .. news.move
					.. (if (news.points or 0) > 0 then ", " .. Core.plain(math.floor(news.points * 10 + 0.5) / 10) .. " damage" else ""),
				tone = if news.who == 1 then "blue" else "orange",
			})
		end
	end
	local scores = {}
	for i, who in ipairs(sides) do
		local mine = count[i]
		scores[i] = {
			side = who.name,
			health = math.max(0, math.floor(who.health + 0.5)),
			damage = math.floor(who.done + 0.5),
			landed = (mine.hit or 0) + (mine.broken or 0),
			blocked = mine.blocked or 0,
			parried = mine.parried or 0,
			dodged = mine.dodged or 0,
			combo = mine.most or 0,
		}
	end
	local title = if winner == 0 then "Evenly matched" else sides[winner].name .. " wins " .. wins[winner] .. " of " .. BOUTS
	local more = (if winner == 0 then "Each wins " .. wins[1] .. " of " .. BOUTS .. ". " else "")
		.. "This bout " .. (if over then "ended after " else "was stopped after ") .. string.format("%.1f", long) .. " seconds, with "
		.. math.floor(math.max(one.health, two.health) + 0.5) .. " health left."
	Common.show(Common.PANEL, Common.said({
		bout_health = rows,
		bout_sides = {
			{ field = "one", label = one.name, colour = "#2f7de1" },
			{ field = "two", label = two.name, colour = "#e2703a" },
		},
		bout_scores = scores,
		bout_story = story,
		bout_nth = shown.nth,
	}, "bout", if winner == 0 then "info" else "success", title, more))
	return {
		winner = if winner == 0 then "" else sides[winner].name,
		wins = { one = wins[1], two = wins[2], bouts = BOUTS },
		seconds = long,
		health = rows,
		scores = scores,
		story = story,
		says = title .. ". " .. more,
	}
end
