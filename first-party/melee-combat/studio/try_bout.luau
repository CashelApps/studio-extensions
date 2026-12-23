-- The try-bout tool: two sides fight by the plugin's own rules, with no
-- game, so a style can be weighed against another in a moment. The same
-- sides always fight the same bout.
local Common = require("./common")
local Frames = require("./frames")
local Core = Common.Core

-- How often the chart has a point, in seconds, and the most of the story
-- the popup tells.
local EVERY, TOLD = 0.5, 14

local WORDS = {
	hit = "lands",
	blocked = "is blocked with",
	parried = "is parried with",
	dodged = "misses, dodged, with",
	broken = "breaks the guard with",
}

local function side(style, feel, moves)
	local f = Common.meant({ style = style, moves = moves })
	if Common.FEELS[feel] == nil then
		error("There is no feel called " .. feel .. ". Pick " .. Common.list_of(Common.FEEL_ORDER, "or") .. ".", 0)
	end
	local rules = Core.rules(Common.felt({}, feel))
	local reach = 9
	for _, link in ipairs(f.set.start) do
		if #link.when == 0 then
			reach = math.min(reach, f.set.moves[link.to].reach)
		end
	end
	return {
		name = f.name,
		set = f.set,
		rules = rules,
		health = 100,
		-- Close enough for its shortest opening, then a string, a guard and
		-- a step back.
		routine = "come " .. Core.plain(math.floor(reach * 8) / 10) .. ", light, light, heavy, wait 0.3, parry 0.7, heavy, light, wait 0.2, dodge back, wait 0.3, special, guard 0.5",
	}
end

function run(input)
	local args = input.arguments or {}
	local one = side(Common.given(args.one) or "sword", Common.given(args.one_feel) or "balanced", args.one_moves)
	local two = side(Common.given(args.two) or "fists", Common.given(args.two_feel) or "balanced")
	if one.name == two.name then
		one.name, two.name = one.name .. " (first)", two.name .. " (second)"
	end
	one.x, two.x = 0, 4
	local seconds = math.clamp(tonumber(args.seconds) or 40, 5, 60)
	local told = Frames.bout(one, two, seconds)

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
	local winner = if one.health == two.health then nil elseif one.health > two.health then one else two
	local title = if winner == nil then "A draw" else winner.name .. " wins"
	local more = (if over then "After " else "Ahead after ") .. string.format("%.1f", long) .. " seconds, with "
		.. math.floor(math.max(one.health, two.health) + 0.5) .. " health left."
	Common.show(Common.PANEL, Common.said({
		bout_health = rows,
		bout_sides = {
			{ field = "one", label = one.name, colour = "#2f7de1" },
			{ field = "two", label = two.name, colour = "#e2703a" },
		},
		bout_scores = scores,
		bout_story = story,
	}, "bout", if winner == nil then "info" else "success", title, more))
	return {
		winner = if winner == nil then "" else winner.name,
		seconds = long,
		health = rows,
		scores = scores,
		story = story,
		says = title .. ". " .. more,
	}
end
