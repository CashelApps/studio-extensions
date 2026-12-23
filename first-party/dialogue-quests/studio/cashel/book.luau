-- The game's quests, kept where they are used: each quest's dialogue
-- file starts with the quest itself, in comment lines the story skips.
-- So a quest goes where the game's files go, and nothing else has to
-- hold it for the kit to open it again.

local json = require("../json")
local progress = require("./progress")

local book = {}

local MARK = "//! "
local CHUNK = 160

--- The dialogue file of the quest `id`.
function book.dialogue(id: string): string
	return "quest_" .. id
end

--- The object that holds the quest `id` as the game plays.
function book.object(id: string): string
	return "quest_" .. id
end

--- The lines a quest's dialogue file starts with: a note for whoever
--- opens it, then the quest with its number and the graph it is drawn in.
function book.header(entry): { string }
	local out = {
		"// A quest of the Dialogue and Quest Kit. Change it in the kit's quest editor",
		"// or ask the assistant: this file is written again each time it is built.",
	}
	local text = json.encode({ kit = 2, number = entry.number, graph = entry.graph, quest = entry.quest })
	local at = 1
	while at <= #text do
		local stop = math.min(at + CHUNK - 1, #text)
		-- Never between the bytes of one character, nor beside a space,
		-- which an editor may take away.
		while stop < #text and stop > at do
			local after = string.byte(text, stop + 1)
			if (after >= 0x80 and after < 0xC0) or after == 32 or string.byte(text, stop) == 32 then
				stop -= 1
			else
				break
			end
		end
		table.insert(out, MARK .. string.sub(text, at, stop))
		at = stop + 1
	end
	return out
end

--- What `header` wrote at the top of `text`: `{number, graph, quest}`, or
--- nil when it isn't a quest's file.
function book.read(text: string)
	local parts = {}
	for line in string.gmatch(text, "([^\r\n]*)") do
		if string.sub(line, 1, #MARK) == MARK then
			table.insert(parts, string.sub(line, #MARK + 1))
		elseif string.sub(line, 1, 6) == "title:" then
			break
		end
	end
	if #parts == 0 then
		return nil
	end
	local ok, value = pcall(json.decode, table.concat(parts))
	if
		not ok
		or type(value) ~= "table"
		or value.kit ~= 2
		or type(value.number) ~= "number"
		or type(value.quest) ~= "table"
	then
		return nil
	end
	return value
end

--- Every quest of the game: a list in number order of `{id, number,
--- graph, quest, layout}`, the same by id, and the ids of the quests the
--- kit's first version made.
function book.load(game)
	local list = {}
	local by = {}
	for _, dialogue in game.dialogues() do
		local id = string.match(dialogue.id, "^quest_(.+)$")
		local stored = id and book.read(dialogue.text)
		if stored and type(stored.quest.steps) == "table" and stored.quest.id == id then
			local entry = {
				id = id,
				number = stored.number,
				graph = stored.graph,
				quest = stored.quest,
				layout = progress.layout(stored.quest, stored.number),
				text = dialogue.text,
			}
			table.insert(list, entry)
			by[id] = entry
		end
	end
	table.sort(list, function(a, b)
		return a.number < b.number
	end)
	local old = {}
	local state = game.main().state
	if type(state) == "table" then
		for component, declaration in state do
			local id = string.match(component, "^quest_(.+)$")
			local fields = type(declaration) == "table" and declaration.fields
			if id and not by[id] and type(fields) == "table" and fields.status and fields.step then
				old[id] = true
			end
		end
	end
	return list, by, old
end

--- The lowest number no quest of `list` has.
function book.free_number(list): number
	local taken = {}
	for _, entry in list do
		taken[entry.number] = true
	end
	local n = 1
	while taken[n] do
		n += 1
	end
	return n
end

return book
