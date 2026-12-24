-- The words the workshop's objects remember, such as a weapon's build code
-- and what a player's bench shows. A plugin's behaviour can bring numbers,
-- yes or no and points to a game by itself, but not text, so the tools give
-- the game these fields first and each behaviour brings its own beside them.

local game = require("./game")

local states = {}

-- For each behaviour: the shared state it reads, its name and its fields,
-- each with what a person reads, the most characters and where it starts.
local WORDS = {
	gun = {
		key = "workshop_gun",
		label = "Workshop weapon",
		fields = {
			code = { "Its build, as a code. Give it another and it changes", 120, "" },
			done = { "The build it wears now", 120, "-" },
			shown = { "The parts to be seen on it", 120, "" },
		},
	},
	player = {
		key = "workshop",
		label = "Workshop",
		fields = {
			fit = { "The part in each slot", 64, "" },
			view = { "The parts to show on it", 64, "" },
			cards = { "How each part of the open slot stands", 200, "" },
			marks = { "How each finish and ready-made build stands", 200, "" },
			bars = { "Its ratings, now and next", 64, "" },
			facts = { "Its figures, now and next", 120, "" },
			spray = { "Where its shots climb", 80, "" },
			code = { "Its share code", 120, "" },
			says = { "What the bench says", 120, "" },
			note = { "What a part asks for", 120, "" },
		},
	},
	part = {
		key = "workshop_part",
		label = "Workshop part",
		fields = {
			seen = { "What the weapon showed when it was put on", 120, "" },
		},
	},
	blaster = {
		key = "workshop_blaster",
		label = "Flat weapon",
		fields = {
			code = { "The build it was loaded for", 120, "" },
		},
	},
}

-- A field as an edit takes it, from how game.json writes it: there its kind's
-- parts sit beside its label, and its start is a plain value.
local function as_edit(field)
	local kind = {}
	for name, value in field do
		if name ~= "label" and name ~= "default" and name ~= "type" then
			kind[name] = value
		end
	end
	kind.kind = field.type
	local tag = if field.type == "choice" then "text" else field.type
	return { label = field.label, kind = kind, default = { [tag] = field.default } }
end

local given = {}

--- Edits that give the game the text the behaviours `ids` remember, for what
--- it doesn't have yet. A field the game has stays as it is.
function states.edits(ids: { string })
	local edits = {}
	for _, id in ids do
		local words = WORDS[id]
		if words and not given[id] then
			given[id] = true
			local has = game.declared(words.key)
			local fields, missing = {}, false
			for field, now in if has then has.fields else {} do
				fields[field] = as_edit(now)
			end
			for field, about in words.fields do
				if fields[field] == nil then
					missing = true
					fields[field] = {
						label = about[1],
						kind = { kind = "text", max_chars = about[2] },
						default = { text = about[3] },
					}
				end
			end
			if missing then
				table.insert(edits, {
					edit = if has then "alter_state" else "declare_state",
					component = words.key,
					declaration = { label = if has then has.label else words.label, fields = fields },
				})
			end
		end
	end
	return edits
end

--- The behaviours of `ids` that the game holds without the text they need,
--- so nothing they are on works until a tool has given it.
function states.lacking(ids: { string }): { string }
	local out = {}
	for _, id in ids do
		local words = WORDS[id]
		local has = words and game.declared(words.key)
		if has then
			for field in words.fields do
				if has.fields[field] == nil then
					table.insert(out, id)
					break
				end
			end
		end
	end
	return out
end

return states
