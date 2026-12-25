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
	local declared = game.state()
	local count = {}
	local carried = {}
	for _, player in game.players() do
		for component in player.state do
			carried[component] = true
		end
	end
	for component in carried do
		local decl = declared[component]
		for field in if decl then decl.fields else {} do
			out[component .. "_" .. field] = true
			count[field] = (count[field] or 0) + 1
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
		return "The game has no object called " .. wanted .. ". The closest are " .. util.join(near)
	end
	return "The game has no object called " .. wanted .. " yet. Add it first"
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

-- Every node of `titles`, in order.
local function in_order(titles): { string }
	local all = {}
	for title in titles do
		table.insert(all, title)
	end
	table.sort(all)
	return all
end

--- Where `object` starts talking: the node `wanted`, or the likeliest one
--- when that is nil. Gives it, the commands its story runs and the
--- dialogue it is in.
function talk.start(game, object, wanted: string?): (string, { string }, string)
	local titles = talk.titles(game)
	local node = wanted
	if not node then
		-- The character's own name is the likeliest node, then the only one.
		local all = in_order(titles)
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
		error("The game's stories have no node called " .. node .. ". Its nodes are " .. util.join(in_order(titles)) .. ".", 0)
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
	return node, commands, owner
end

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
	local controls, pressed = util.control_edits(game, talk_control)
	for _, edit in controls do
		table.insert(edits, edit)
		table.insert(words, "added the Talk control (" .. pressed .. ")")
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
	return { edits = edits, words = words, kept = kept, behaviour = bid, pressed = pressed }
end

return talk
