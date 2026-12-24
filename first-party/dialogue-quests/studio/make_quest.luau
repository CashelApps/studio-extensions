-- Make quest: a quest someone hands out, from the popup's short form: its
-- steps one after another, a line each. It is an ordinary quest of the
-- kit, drawn in the quest editor too, so branches and other endings are
-- added there or by write_quest.

local build = require("./cashel/build")
local desk = require("./cashel/desk")
local game = require("./game")
local quest = require("./core/quest")
local util = require("./util")
local words = require("./core/words")

-- The quest called `wanted`, by its id or its title.
local function find(list, old, wanted: string): string?
	local id = quest.id_of(wanted)
	for _, entry in list do
		if entry.id == id or string.lower(entry.quest.title) == string.lower(wanted) then
			return entry.id
		end
	end
	return if old[id] then id else nil
end

function run(input)
	local arguments = input.arguments or {}
	local title = util.given(arguments, "quest_title")
	if not title then
		error("Give the quest a title, such as Mara's Lamp.", 0)
	end
	local giver = util.given(arguments, "quest_giver")
	if not giver then
		error("Say who hands the quest out: a character's object id or name.", 0)
	end
	local lines = words.lines(util.given(arguments, "quest_steps"))
	if #lines == 0 then
		error("Give the quest at least one step, one a line, such as: talk mara, collect lamp 3, deliver lamp to mara.", 0)
	end

	local list, _, old = build.quests(game)
	local wanted = util.given(arguments, "quest_id")
	local id = quest.id_of(wanted or title)
	local needs = {}
	local after = util.given(arguments, "quest_after")
	if after then
		local before = find(list, old, after)
		if not before then
			error('The game has no quest called "' .. after .. '" for this one to follow.', 0)
		elseif before == id then
			error("A quest can't follow itself.", 0)
		end
		table.insert(needs, "quest " .. before .. " done")
	end

	local steps = {}
	local used = { done = true }
	for n, line in lines do
		local task, why = words.read_task(line)
		if not task then
			error("Step " .. n .. " (" .. line .. "): " .. why .. ".", 0)
		end
		local step = quest.id_of(task["do"] .. " " .. (task.object or task.item or ""), 20)
		if used[step] then
			step ..= "_" .. n
		end
		used[step] = true
		table.insert(steps, {
			id = step,
			kind = "objective",
			tasks = { task },
		})
	end
	table.insert(steps, {
		id = "done",
		kind = "ending",
		title = "Done",
		lines = util.given(arguments, "quest_thanks"),
		changes = util.given(arguments, "quest_rewards"),
	})
	return desk.make(game, {
		{
			-- Only the exact id, given as such, replaces a quest.
			id = wanted,
			title = title,
			about = util.given(arguments, "quest_says"),
			start = {
				by = "talk",
				who = giver,
				needs = needs,
				offer = util.given(arguments, "quest_offer"),
			},
			steps = steps,
		},
	})
end
