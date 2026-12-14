-- Making a character talk: the dialogue behaviour on it, starting at a
-- story's node, with the commands its story runs, and the game's Talk
-- control. Shared by Make them talk, Import and Make quest.

local util = require("./util")
local yarn = require("./yarn")

local talk = {}

--- The most commands one character's story may run (the dialogue
--- behaviour's own limit).
talk.MOST_COMMANDS = 32

--- Every node title of the game's stories: {[title] = dialogue id}.
function talk.titles(game): { [string]: string }
	local out = {}
	for _, dialogue in game.dialogues() do
		for _, node in yarn.outline(dialogue.text) do
			out[node.title] = dialogue.id
		end
	end
	return out
end

--- The story variables the game's players give its stories, which need
--- no `<<declare>>`: `$<component>_<field>` for each declared component a
--- player carries, and `$<field>` where only one has that field.
function talk.player_fields(game): { [string]: boolean }
	local out = {}
	local declared = game.main().state
	if type(declared) ~= "table" then
		return out
	end
	local count = {}
	local carried = {}
	for _, player in game.players() do
		for component in player.state do
			carried[component] = true
		end
	end
	for component in carried do
		local decl = declared[component]
		local fields = type(decl) == "table" and decl.fields
		if type(fields) == "table" then
			for field in fields do
				out[component .. "_" .. field] = true
				count[field] = (count[field] or 0) + 1
			end
		end
	end
	for field, n in count do
		if n == 1 then
			out[field] = true
		end
	end
	return out
end

--- The object `wanted` names, by its id or its name (any case), or nil
--- and the closest few names.
function talk.find(game, wanted: string)
	local exact = game.object(wanted)
	if exact then
		return exact, nil
	end
	local lower = string.lower(wanted)
	local match = nil
	for _, object in game.objects() do
		if string.lower(object.name) == lower or string.lower(object.id) == lower then
			if match then
				error("More than one object matches " .. wanted .. ". Use an exact object id such as "
					.. match.id .. " or " .. object.id .. ".", 0)
			end
			match = object
		end
	end
	if match then
		return match, nil
	end
	local near = {}
	for _, object in game.objects() do
		if not object.template then
			local name = string.lower(object.name)
			if string.find(name, lower, 1, true) or string.find(lower, name, 1, true) then
				table.insert(near, object.name .. " (" .. object.id .. ")")
			end
		end
	end
	if #near == 0 then
		for _, object in game.objects() do
			if not object.template and not object.player and #near < 6 then
				table.insert(near, object.name .. " (" .. object.id .. ")")
			end
		end
	end
	return nil, near
end

--- Words for "no object called `wanted`", naming the near ones.
function talk.missing(wanted: string, near: { string }?): string
	if near and #near > 0 then
		return "The game has no object called " .. wanted .. ". Did you mean " .. util.join(near) .. "?"
	end
	return "The game has no object called " .. wanted .. " yet. Add the character first."
end

local function split_words(text: any): { string }
	local out = {}
	if type(text) == "string" then
		for word in string.gmatch(text, "[^%s]+") do
			table.insert(out, word)
		end
	end
	return out
end

local function free_behaviour_id(object, wanted: string): string
	if not object.behaviours[wanted] then
		return wanted
	end
	for n = 2, 99 do
		local id = wanted .. "_" .. n
		if not object.behaviours[id] then
			return id
		end
	end
	if not object.behaviours[wanted .. "_kit"] then
		return wanted .. "_kit"
	end
	error("No free behaviour id for " .. wanted .. " on " .. object.id .. ".", 0)
end
talk.free_behaviour_id = free_behaviour_id

--- The edits that make `object` start its conversation at `node`.
--- `options`: `starts` ("on_press" or "when_near"), `commands` (names its
--- story runs), `keep_story` (leave a different story it already starts,
--- and say how to reach `node` from it). Gives {edits, words, kept}, where
--- `kept` names the story it kept.
function talk.give(game, object, node: string, options)
	options = options or {}
	local edits = {}
	local words = {}
	local bid, existing = game.behaviour_of(object, "dialogue")
	local settings = {}
	local kept = nil
	local talk_control = "talk"
	if existing then
		talk_control = if type(existing.settings.talk) == "string" and existing.settings.talk ~= ""
			then existing.settings.talk
			else "talk"
		local story = existing.settings.story
		if options.keep_story and type(story) == "string" and util.trim(story) ~= "" and story ~= node then
			kept = story
		end
	else
		bid = free_behaviour_id(object, "talk")
		table.insert(edits, { edit = "attach_behaviour", object = object.id, behaviour = bid, kind = "dialogue" })
	end
	if not kept then
		settings.story = node
		if options.starts then
			settings.starts = options.starts
		end
	end
	-- Its commands: the ones it lists already, then the new ones.
	local commands = split_words(existing and existing.settings.commands)
	local added = {}
	for _, name in options.commands or {} do
		if not util.has(commands, name) then
			table.insert(commands, name)
			table.insert(added, name)
		end
	end
	if #commands > talk.MOST_COMMANDS then
		error(
			string.format(
				"%s's story would run %d commands, and a character's story may run at most %d. Use fewer, or give the commands to another character.",
				object.name,
				#commands,
				talk.MOST_COMMANDS
			),
			0
		)
	end
	if #added > 0 then
		settings.commands = table.concat(commands, " ")
	end
	if next(settings) ~= nil then
		table.insert(edits, { edit = "configure_behaviour", object = object.id, behaviour = bid, settings = settings })
	end
	for _, edit in util.control_edits(game, talk_control) do
		table.insert(edits, edit)
		table.insert(words, "added the Talk control (E, Enter or the pad's left button)")
	end
	if kept then
		table.insert(
			words,
			string.format(
				"%s still starts at %s: add <<jump %s>> where it should lead here",
				object.name,
				kept,
				node
			)
		)
	end
	return { edits = edits, words = words, kept = kept, behaviour = bid }
end

return talk
