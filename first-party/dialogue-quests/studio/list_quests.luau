-- List quests: every quest of the game and of the editor, how each
-- stands, and what is said of it on the popup's Quests page, which reads
-- this as it is open.

local board = require("./cashel/board")
local build = require("./cashel/build")
local desk = require("./cashel/desk")
local game = require("./game")
local json = require("./json")
local place = require("./cashel/place")
local quest = require("./core/quest")
local screens = require("./screens")

local STANDS = {
	game = { words = "In the game", tone = "green", icon = "circleCheck" },
	changed = { words = "Drawing changed", tone = "yellow", icon = "pencil" },
	drawn = { words = "Only drawn", tone = "neutral", icon = "dashed" },
	old = { words = "From version 1", tone = "neutral", icon = "history" },
}

-- "3 steps", "1 ending".
local function some(n: number, noun: string): string
	return n .. " " .. noun .. (if n == 1 then "" else "s")
end

function run(input)
	local doc = board.read()
	local list, by, old = build.quests(game)
	local ctx = place.new(game, by, old)
	local out = {}
	local function add(id: string, q, stands: string, problems)
		local endings = desk.endings(q)
		local branches = 0
		for _, step in q.steps do
			if step.kind == "choice" or step.kind == "race" then
				branches += 1
			end
		end
		local how = STANDS[stands]
		local who = q.start.who
		local counted = some(#q.steps - #endings, "step") .. (if branches > 0 then ", " .. some(branches, "choice") else "") .. ", " .. some(#endings, "ending")
		table.insert(out, {
			id = id,
			title = q.title,
			about = q.about or "",
			who = if who then ctx.called(who) else "",
			given = if who and q.start.by == "talk"
				then "Given by " .. ctx.called(who)
				elseif who then "Starts near " .. ctx.called(who)
				elseif q.start.by == "asked" then "Starts when something asks for it"
				else "Starts by itself",
			stands = stands,
			stands_words = how.words,
			tone = how.tone,
			icon = how.icon,
			counts = counted,
			wrong = problems[1] or "",
			in_game = stands ~= "drawn",
			only_drawn = stands == "drawn",
			waits = stands ~= "game" and #problems == 0,
			opens = true,
		})
	end
	local waiting = 0
	for _, entry in list do
		local one = board.of(doc, entry)
		local stands = "game"
		local shown = entry.quest
		local problems = {}
		if one then
			local loose, _, _, wrong = board.quest(one, entry)
			local q, more = quest.read(loose)
			for _, problem in more do
				table.insert(wrong, problem)
			end
			place.settle(q, ctx)
			if json.encode(q) ~= json.encode(entry.quest) then
				stands = "changed"
				waiting += 1
				shown = q
				problems = (desk.words(wrong))
			end
		end
		add(entry.id, shown, stands, problems)
	end
	for _, one in doc.graphs do
		if not board.entry_of(one, list) then
			local loose, _, _, wrong = board.quest(one)
			local q, more = quest.read(loose)
			for _, problem in more do
				table.insert(wrong, problem)
			end
			for _, problem in quest.check(q) do
				table.insert(wrong, problem)
			end
			waiting += 1
			add(one.id, q, "drawn", (desk.words(wrong)))
		end
	end
	local ids = {}
	for id in old do
		table.insert(ids, id)
	end
	table.sort(ids)
	local titles = {}
	for _, one in game.missions() do
		titles[one.id] = type(one.mission) == "table" and one.mission.title or nil
	end
	for _, id in ids do
		table.insert(out, {
			id = id,
			title = titles[id] or id,
			about = "The kit made it before it had the quest editor. It goes on working as it is.",
			who = "",
			given = "",
			stands = "old",
			stands_words = STANDS.old.words,
			tone = STANDS.old.tone,
			icon = STANDS.old.icon,
			counts = "",
			wrong = "",
			in_game = true,
			only_drawn = false,
			waits = false,
			opens = false,
		})
	end
	local lines = {}
	for _, one in out do
		table.insert(
			lines,
			"- " .. one.title .. " (" .. one.id .. "): " .. string.lower(one.stands_words) .. (if one.counts ~= "" then ", " .. one.counts else "")
				.. (if one.wrong ~= "" then ". " .. one.wrong else "")
		)
	end
	local look = screens.look_of(game)
	return {
		says = if #out == 0 then "The game has no quests yet." else some(#out, "quest") .. ":\n" .. table.concat(lines, "\n"),
		quests = out,
		none = #out == 0,
		waiting = waiting,
		-- The look the players' screens have, for the popup's looks.
		look = look or "",
		look_words = if look
			then "In the game now: the " .. screens.called(look) .. " look" .. (if screens.restyled(game)
				then ", under your game's own colours and lettering. Those stay over any look you pick."
				else ".")
			else "The game has none of these screens yet.",
	}
end
