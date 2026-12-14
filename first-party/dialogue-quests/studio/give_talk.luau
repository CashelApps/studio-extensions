-- Make them talk: a character starts a conversation at a node of the
-- game's stories, when a player presses Talk near them or comes near.

local game = require("./game")
local util = require("./util")
local yarn = require("./yarn")
local talk = require("./talk")

function run(input)
	local arguments = input.arguments or {}
	local who = util.given(arguments, "object") or util.given(arguments, "talk_character")
	if not who then
		error("Say which character talks: pick them in the Objects tab, or type their name.", 0)
	end
	local object, near = talk.find(game, who)
	if not object then
		error(talk.missing(who, near), 0)
	end

	local titles = talk.titles(game)
	local node = util.given(arguments, "talk_node")
	if not node then
		-- The character's own name is the likeliest node, then the only one.
		local all = {}
		for title in titles do
			table.insert(all, title)
		end
		table.sort(all)
		for _, title in all do
			if string.lower(title) == string.lower(object.name) or string.lower(title) == string.lower(object.id) then
				node = title
			end
		end
		if not node and #all == 1 then
			node = all[1]
		end
		if not node then
			if #all == 0 then
				error("The game has no stories yet: import a Yarn story first, or make a quest.", 0)
			end
			error("Say which node " .. object.name .. " starts at: the game's nodes are " .. util.join(all) .. ".", 0)
		end
	end
	local owner = titles[node]
	if not owner then
		local all = {}
		for title in titles do
			table.insert(all, title)
		end
		table.sort(all)
		error("The game's stories have no node called " .. node .. ". Its nodes are " .. util.join(all) .. ".", 0)
	end

	-- The commands that node's story runs come with it.
	local commands = {}
	for _, dialogue in game.dialogues() do
		if dialogue.id == owner then
			for _, info in yarn.outline(dialogue.text) do
				for _, name in info.commands do
					if not util.has(commands, name) then
						table.insert(commands, name)
					end
				end
			end
		end
	end
	table.sort(commands)

	local given = talk.give(game, object, node, {
		starts = util.given(arguments, "talk_starts"),
		commands = commands,
	})
	if #given.edits == 0 then
		local says = object.name .. " already starts talking at " .. node .. "."
		util.show({ talk_said = says })
		return { says = says }
	end
	local reason = "Make " .. object.name .. " talk"
	studio.apply_game_edits({ edits = given.edits, reason = reason })
	local starts = util.given(arguments, "talk_starts")
	local says = object.name .. " starts talking at " .. node .. " (in " .. owner .. ")"
	if starts == "when_near" then
		says ..= ", as soon as a player comes near"
	elseif starts == "on_press" then
		says ..= ", when a player presses Talk near them"
	end
	says ..= "."
	if #given.words > 0 then
		says ..= " Also " .. util.join(given.words) .. "."
	end
	util.show({ talk_said = says })
	return { says = says }
end
