-- Story map: the game's conversations, who talks and where they start,
-- its quests, and anything that would stop them working, written into the
-- popup: the Overview's To fix table (its count beside the page's name)
-- and story tree, and the tables on Who talks and Quests. It reads the
-- game and changes nothing.

local game = require("./game")
local util = require("./util")
local yarn = require("./yarn")

local QUEST_TALK = "cashel.dialogue_quests.quest_talk"
local MOST_FILES = 20
local MOST_NODES = 60
local MOST_ROWS = 64

local function starts_words(value: any): string
	if value == "when_near" then
		return "Comes near"
	end
	return "Presses Talk"
end

-- Whether one of the game's problems is about its stories: the Studio's
-- notes on them name their dialogue, a story, a conversation, a beat or a
-- node, or a <<command>>.
local function story_words(problem: string): boolean
	local lower = string.lower(problem)
	for _, word in { "dialogue", "stor", "conversation", "beat", "node", "<<" } do
		if string.find(lower, word, 1, true) then
			return true
		end
	end
	return false
end

function run(input)
	local dialogues = game.dialogues()
	local missions = game.missions()
	local objects = game.objects()

	-- Every node, where it is, and every jump to one.
	local nodes = {}
	local order = {}
	local jumped = {}
	local tree = {}
	local node_count = 0
	for f, dialogue in dialogues do
		local outline = yarn.outline(dialogue.text)
		local children = {}
		for node_index, info in outline do
			node_count += 1
			if not nodes[info.title] then
				table.insert(order, info.title)
			end
			nodes[info.title] = { dialogue = dialogue.id, info = info }
			for _, target in info.jumps do
				jumped[target] = jumped[target] or {}
				table.insert(jumped[target], info.title)
			end
			if f <= MOST_FILES and #children < MOST_NODES then
				-- Yarn node groups share a title. Each branch still needs
				-- its own row id in the popup.
				local row_id = dialogue.id .. "/" .. node_index
				local bits = {}
				if #info.speakers > 0 then
					table.insert(bits, util.join(info.speakers))
				end
				table.insert(bits, info.lines .. (if info.lines == 1 then " line" else " lines"))
				if info.options > 0 then
					table.insert(bits, info.options .. (if info.options == 1 then " choice" else " choices"))
				end
				local leads = {}
				for _, target in info.jumps do
					table.insert(leads, {
						id = row_id .. "/" .. target,
						label = "→ " .. target,
					})
				end
				table.insert(children, {
					id = row_id,
					label = info.title,
					description = table.concat(bits, " · "),
					children = if #leads > 0 then leads else nil,
				})
			end
		end
		if f <= MOST_FILES then
			table.insert(tree, {
				id = dialogue.id,
				label = dialogue.id,
				description = #outline .. (if #outline == 1 then " node" else " nodes"),
				children = children,
			})
		end
	end

	-- What the engine finds wrong with the stories, as the Studio reads
	-- the game: a story that doesn't compile stops every conversation, a
	-- start node no story has, a command a character doesn't list, a jump
	-- to no node, or no screen showing them.
	local problems = {}
	-- The popup's To fix table: each problem with the area it is in.
	local rows = {}
	local function found(area: string, problem: string)
		table.insert(problems, problem)
		if #rows < MOST_ROWS then
			local plain = string.gsub(problem, "%*%*", "")
			table.insert(rows, { area = area, what = util.cut(plain, 400) })
		end
	end
	local read = studio.read_game({})
	for _, problem in (read and read.problems) or {} do
		if type(problem) == "string" and story_words(problem) then
			found("Story", problem)
		end
	end

	-- Who talks, and who hands out quests.
	local talks = {}
	local talk_count = 0
	local started = {}
	local givers = {}
	for _, object in objects do
		if not object.template then
			local _, dialogue = game.behaviour_of(object, "dialogue")
			if dialogue then
				talk_count += 1
				local story = dialogue.settings.story
				local node = if type(story) == "string" and util.trim(story) ~= "" then util.trim(story) else nil
				if node then
					started[node] = true
				end
				if #talks < MOST_ROWS then
					table.insert(talks, {
						who = object.name,
						node = node or "Numbered lines",
						story = if node and nodes[node] then nodes[node].dialogue else "",
						starts = starts_words(dialogue.settings.starts),
					})
				end
			end
			local _, mission = game.behaviour_of(object, "mission")
			if mission and type(mission.settings.mission) == "string" then
				givers[mission.settings.mission] = {
					object = object,
					quest_talk = game.behaviour_of(object, QUEST_TALK) ~= nil,
					talks = dialogue ~= nil,
				}
			end
		end
	end

	-- Quests: every mission, with its giver.
	local quests = {}
	local mission_ids = {}
	for _, entry in missions do
		mission_ids[entry.id] = true
	end
	for _, entry in missions do
		local mission = entry.mission
		local giver = givers[entry.id]
		if type(mission) ~= "table" then
			found("Quest", "The quest **" .. entry.id .. "** isn't readable JSON.")
		else
			local steps = if type(mission.steps) == "table" then #mission.steps else 0
			local follows = if type(mission["then"]) == "string" then mission["then"] else ""
			if #quests < MOST_ROWS then
				table.insert(quests, {
					quest = entry.id,
					title = if type(mission.title) == "string" then mission.title else entry.id,
					giver = if giver then giver.object.name else "",
					steps = steps,
					next = follows,
				})
			end
			local chained = false
			for _, other in missions do
				if type(other.mission) == "table" and other.mission["then"] == entry.id then
					chained = true
				end
			end
			if not giver and not chained then
				found("Quest", "No one hands out the quest **" .. entry.id .. "**.")
			end
			if follows ~= "" and not mission_ids[follows] then
				found("Quest", "The quest **" .. entry.id .. "** leads to " .. follows .. ", which the game doesn't have.")
			end
			if giver and giver.quest_talk and not giver.talks then
				found("Talk", "**" .. giver.object.name .. "** hands out " .. entry.id .. " in conversation, but doesn't talk.")
			end
		end
	end

	-- Nodes no one reaches.
	local unreached = {}
	for _, title in order do
		if not started[title] and not jumped[title] then
			table.insert(unreached, title)
		end
	end
	if #unreached > 0 then
		table.sort(unreached)
		found(
			"Story",
			"No character starts at, and no node jumps to, "
				.. util.join(unreached)
				.. ": give a character that node in Who talks, or <<jump>> to it."
		)
	end

	-- The screens that show it.
	local hud = game.hud() or ""
	if #missions > 0 and not string.find(hud, "mission", 1, true) then
		found("Screens", "No screen shows the player's quests yet: add the quest tracker in Screens.")
	end

	local summary = string.format(
		"**%d** %s, **%d** %s · **%d** %s · **%d** %s",
		#dialogues,
		if #dialogues == 1 then "story" else "stories",
		node_count,
		if node_count == 1 then "node" else "nodes",
		talk_count,
		if talk_count == 1 then "character talks" else "characters talk",
		#missions,
		if #missions == 1 then "quest" else "quests"
	)
	util.show({
		map_summary = summary,
		map_talks = talks,
		map_quests = quests,
		map_tree = tree,
		problems = rows,
		problem_count = math.min(#problems, 9999),
	})
	local plain = string.gsub(summary, "%*", "")
	local says = plain
		.. ". "
		.. (if #problems == 0
			then "Nothing stops them working."
			else #problems .. (if #problems == 1 then " thing needs" else " things need") .. " fixing: " .. string.gsub(
				table.concat(problems, " "),
				"%*",
				""
			))
	return { says = says, problems = problems }
end
