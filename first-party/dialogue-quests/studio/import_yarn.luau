-- Import: a Yarn Spinner story (Yarn 1, 2 or 3, or the Yarn editor's
-- JSON) made one of the game's dialogue files, with what Cashel reads
-- differently fixed and said, and a character to start it when named.

local game = require("./game")
local util = require("./util")
local yarn = require("./yarn")
local talk = require("./talk")

function run(input)
	local arguments = input.arguments or {}
	local raw = arguments.yarn_text
	if type(raw) ~= "string" or util.trim(raw) == "" then
		error(
			"Paste a Yarn story into Import, or hand the assistant the .yarn file: it can import files longer than the box holds.",
			0
		)
	end
	local converted, why = yarn.convert(raw, talk.player_fields(game))
	if not converted then
		error(why, 0)
	end

	local name = util.given(arguments, "yarn_name")
	local id = util.snake(name or converted.nodes[1] or "story", 48)
	local replaced = false
	for _, dialogue in game.dialogues() do
		if dialogue.id == id then
			if name ~= id then
				error("A story called " .. id .. " already exists. Choose a different file id, or enter "
					.. id .. " exactly to replace it.", 0)
			end
			replaced = true
		end
	end

	-- A node's title names it across all the game's stories.
	local clashes = {}
	for title, owner in talk.titles(game) do
		if owner ~= id and util.has(converted.nodes, title) then
			table.insert(clashes, title .. " (in " .. owner .. ")")
		end
	end
	table.sort(clashes)
	if #clashes > 0 then
		error(
			"The game's other stories already have nodes called "
				.. util.join(clashes)
				.. ". Rename those nodes in one of them, or import this one under the same name to replace it.",
			0
		)
	end

	local edits = { { edit = "set_dialogue", dialogue = id, text = converted.text } }
	local said = {}
	local character_words = nil
	local who = util.given(arguments, "yarn_character")
	if who then
		local object, near = talk.find(game, who)
		if not object then
			error(talk.missing(who, near), 0)
		end
		local start = util.given(arguments, "yarn_start") or converted.nodes[1]
		if not util.has(converted.nodes, start) then
			error(
				"The story has no node called " .. start .. ". Its nodes are " .. util.join(converted.nodes) .. ".",
				0
			)
		end
		local given = talk.give(game, object, start, {
			starts = util.given(arguments, "yarn_starts"),
			commands = converted.commands,
		})
		for _, edit in given.edits do
			table.insert(edits, edit)
		end
		character_words = object.name .. " starts it at " .. start
		for _, words in given.words do
			table.insert(said, words)
		end
	end

	local reason = "Import the Yarn story " .. id
	studio.apply_game_edits({ edits = edits, reason = reason })

	local lines = {}
	table.insert(
		lines,
		string.format(
			"%s %s, %d node%s.",
			if replaced then "Replaced the story" else "Imported the story",
			id,
			#converted.nodes,
			if #converted.nodes == 1 then "" else "s"
		)
	)
	if character_words then
		table.insert(lines, character_words .. ".")
	end
	if #converted.changes > 0 then
		table.insert(lines, "Fixed for Cashel: " .. table.concat(converted.changes, "; ") .. ".")
	end
	if #said > 0 then
		table.insert(lines, util.join(said) .. ".")
	end
	if #converted.commands > 0 and not who then
		table.insert(
			lines,
			"It runs the commands "
				.. util.join(converted.commands)
				.. ": list them in the commands of the character who tells it, and a script hears each as an event."
		)
	end
	local says = table.concat(lines, " ")
	util.show({ import_said = says })
	return { says = says, dialogue = id, nodes = converted.nodes, commands = converted.commands }
end
