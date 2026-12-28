-- The parts of setting a game up, shared by the tools that need them: the
-- book itself, the state and looks every ability shares, and an object for
-- every item and effect the book names. Each adds edits only for what the
-- game lacks, so any of them may run again at any time.
local Rules = require("game/rules")
local Things = require("./things")
local Writing = require("./writing")
local game = require("./game")
local util = require("./util")

local Begin = {}

-- The books a game may begin with, and what their items and effects are.
local BOOKS = {
	fantasy = function()
		return require("./books/fantasy"), require("./books/fantasy_things")
	end,
	sci_fi = function()
		return require("./books/sci_fi"), require("./books/sci_fi_things")
	end,
	cosy = function()
		return require("./books/cosy"), require("./books/cosy_things")
	end,
	empty = function()
		return { stats = {}, items = {} }, {}
	end,
}

local HEAD = [[
-- This game's role-playing book: its stats, classes, skills, abilities,
-- rarities, items and loot. Skills and Loot's window edits it, and so may
-- you: change any line, keep your own notes, and press Check in the window.
-- `n` is each thing's number in saved heroes and gear, so leave those be.
return {
	version = 1,
}
]]

--- The game's book, ready to change, or nil when it has none yet.
function Begin.open()
	return Writing.open(game.module)
end

--- The game's book, or a new one begun from `kind`. Answers it, what its
--- items and effects are like, and whether it is new.
function Begin.book(kind: string)
	local there = Begin.open()
	if there then
		return there, {}, false
	end
	local start = BOOKS[kind]
	if not start then
		error(`There is no starting book called "{kind}". Pick one of {util.listed(util.keys(BOOKS))}.`, 0)
	end
	local from, things = start()
	local text = HEAD
	if game.flat() then
		text = string.gsub(text, "\tversion = 1,\n", "\tversion = 1,\n\tflat = true, -- played on a flat plane\n")
	end
	local book = Writing.open(function(name)
		return if name == Writing.MAIN then text else nil
	end)
	-- An empty book is written too, so the game has one to add to.
	book.changed[Writing.MAIN] = true
	if from.levels then
		book:write("levels", from.levels)
	end
	for _, section in Rules.SECTIONS do
		for _, entry in from[section.name] or {} do
			book:write(section.name, entry)
		end
	end
	book:number_all()
	book:make_room()
	return book, things, true
end

--- The plugin's own parts, copied into the game: the ids it gave them.
function Begin.parts()
	local ok, answer = pcall(studio.take_own_parts, studio.object())
	if ok and type(answer) == "table" and type(answer.ids) == "table" then
		return answer.ids
	end
	local said = if type(answer) == "string" then answer else "The Studio didn't give its parts to the game."
	error("Skills and Loot couldn't put its parts in the game. " .. said, 0)
end

-- The object everything the plugin makes sits under, made first by whichever
-- step needs it first.
local function in_home(edits)
	for place = 1, math.min(2, #edits) do
		if edits[place].edit == "create_object" and edits[place].object == Things.HOME then
			return { object = Things.HOME }
		end
	end
	if not game.object(Things.HOME) then
		-- A game just made has no scene to put anything in.
		local scene = game.first_scene()
		if game.flat() then
			-- A 2D object with no look of its own draws as a white box.
			table.insert(edits, 1, { edit = "set_setting", target = { on = "object", object = Things.HOME, key = "visible" }, value = false })
		end
		table.insert(edits, 1, { edit = "create_object", object = Things.HOME, name = "Skills and Loot", parent = { scene = scene or "main" } })
		if not scene then
			table.insert(edits, 1, { edit = "create_scene", scene = "main", name = "Main" })
		end
	end
	return { object = Things.HOME }
end

--- Adds the state, looks, materials and particles every ability shares.
--- Answers how many things it made.
function Begin.shared(edits, B, ids): number
	local flat = game.flat()
	local made = 0
	for name, declaration in Things.boards() do
		if not game.declares(name) then
			table.insert(edits, { edit = "declare_state", component = name, declaration = declaration })
		end
	end
	Begin.stats(edits, B)
	for _, id in util.keys(Things.EMITTERS) do
		if not game.has_file(`particles/{id}.json`) and not game.has_in("particles", id) then
			table.insert(edits, { edit = "set_particle_emitter", emitter = id, definition = Things.EMITTERS[id] })
		end
	end
	local materials = Things.materials(flat, ids)
	for _, id in util.keys(materials) do
		if not game.has_file(`materials/{id}.json`) and not game.has_in("materials", id) then
			table.insert(edits, { edit = "set_material", material = id, definition = materials[id] })
		end
	end
	local home = in_home(edits)
	for _, node in Things.looks(flat) do
		if not game.object(node.id) then
			Things.make(edits, node, home)
			made += 1
		end
	end
	for id, component in { ["rpg-hits"] = "rpg_hits", ["rpg-labels"] = "rpg_labels" } do
		if not game.object(id) then
			Things.make(edits, {
				id = id,
				name = if id == "rpg-hits" then "Numbers over hits" else "Names over drops",
				set = { visible = false },
				keeps = { component },
			}, home)
		end
	end
	return made
end

-- A state's field as an edit declares it. The game's file writes the kind's
-- own words beside the label and the default as a plain value.
local function declared(field)
	local kind = {}
	for key, value in field do
		if key ~= "label" and key ~= "default" then
			kind[if key == "type" then "kind" else key] = value
		end
	end
	local value = if kind.kind == "choice" then "text" else kind.kind
	return { label = field.label, kind = kind, default = { [value] = field.default } }
end

-- Whether a number the game keeps in its `stats` is one the plugin made.
local function is_ours(kind): boolean
	for key, value in Things.STAT_KIND do
		if kind[key] ~= value then
			return false
		end
	end
	return true
end

--- Keeps the `stats` state in step with the book's stats. What else the game
--- keeps there stays as it is.
function Begin.stats(edits, B)
	local wanted = Things.stats_state(B)
	if not game.declares("stats") then
		if next(wanted.fields) ~= nil then
			table.insert(edits, { edit = "declare_state", component = "stats", declaration = wanted })
			return true
		end
		return false
	end
	local has = game.main().state.stats
	local fields, changed = {}, false
	for id, written in has.fields or {} do
		local field = declared(written)
		if not is_ours(field.kind) then
			if wanted.fields[id] then
				error(`The game already keeps a {id} of its own in its stats state, so a stat of the book can't be called that. Give the stat another id, such as hero_{id}.`, 0)
			end
			fields[id] = field
		elseif wanted.fields[id] then
			fields[id] = field
		else
			changed = true
		end
	end
	for id, field in wanted.fields do
		if not fields[id] then
			fields[id] = field
			changed = true
		end
	end
	if changed then
		table.insert(edits, { edit = "alter_state", component = "stats", declaration = { label = has.label, fields = fields } })
	end
	return changed
end

--- Makes an object for every item and lasting effect the book names and
--- the game lacks. `how` says what some are like, by id. Answers the ids
--- it made.
function Begin.things(edits, B, how): { string }
	local flat = game.flat()
	local home = in_home(edits)
	local made = {}
	local begun = {}
	local function add(node): boolean
		if game.object(node.id) or begun[node.id] then
			return false
		end
		begun[node.id] = true
		Things.make(edits, node, home)
		table.insert(made, node.id)
		return true
	end
	local effects, items = (how and how.effects) or {}, (how and how.items) or {}
	local function effect(id)
		if util.given(id) then
			local like = effects[id]
			local buff = B.by.buffs[id]
			local name = (like and like.name) or (buff and util.given(buff.name)) or id
			local settings = if like then util.with(like, nil) else { lasts = 6 }
			settings.name = nil
			add(Things.effect(id, name, settings))
		end
	end
	for _, ability in B.abilities do
		effect(ability.effect)
	end
	for _, buff in B.buffs do
		effect(buff.id)
	end
	for _, item in B.items do
		if items[item.id] and items[item.id].gives then
			effect(items[item.id].gives)
		end
		add(Things.item(item, items[item.id], flat))
	end
	for _, id in util.keys(how and how.helpers) do
		if add(Things.helper(id, how.helpers[id], flat)) then
			-- It fights as anything else with levels does.
			Things.hero(edits, B, { id = id, name = id, behaviours = {}, state = {} }, util.with({ pack = false, bars = false }, how.helpers[id].fights))
		end
	end
	return made
end

-------------------------------------------------------------------- controls

local KEYS = {
	skill_1 = { "Ability 1", { "key:1", "pad:west" }, { "key:z" } },
	skill_2 = { "Ability 2", { "key:2", "pad:north" }, { "key:x" } },
	skill_3 = { "Ability 3", { "key:3", "pad:east" }, { "key:c" } },
	skill_4 = { "Ability 4", { "key:4", "pad:right_bumper" }, { "key:v" } },
	skill_5 = { "Ability 5", { "key:5", "pad:left_bumper" }, { "key:b" } },
	skill_6 = { "Ability 6", { "key:6" }, { "key:n" } },
	skill_7 = { "Ability 7", { "key:7" }, {} },
	skill_8 = { "Ability 8", { "key:8" }, {} },
	use = { "Use", { "key:e", "pad:south" }, { "key:g" } },
	eat = { "Drink a potion", { "key:q", "pad:up" }, { "key:h" } },
	-- Pressed by the screens' own buttons, so they need no key.
	wear = { "Wear or take off", {}, {} },
	drop = { "Drop", {}, {} },
	rpg = { "Character screens", {}, {} },
}

--- Declares the controls in `wanted` the game lacks, each on keys nothing
--- else in it uses.
function Begin.controls(edits, wanted: { string }): { string }
	local taken = {}
	local main = game.main()
	if type(main.inputs) ~= "table" then
		main.inputs = {}
	end
	local inputs = main.inputs
	for _, input in inputs do
		for _, binding in (type(input) == "table" and input.bindings) or {} do
			taken[binding] = true
		end
	end
	local made = {}
	for _, id in wanted do
		if inputs[id] == nil and KEYS[id] then
			local label, first, spare = table.unpack(KEYS[id])
			local bindings, key = {}, false
			for _, list in { first, spare } do
				for _, binding in list do
					local is_key = string.sub(binding, 1, 4) == "key:"
					if not taken[binding] and not (is_key and key) then
						taken[binding] = true
						key = key or is_key
						table.insert(bindings, binding)
					end
				end
			end
			local definition = { label = label, bindings = bindings }
			table.insert(edits, { edit = "set_input", action = id, definition = definition })
			inputs[id] = definition
			table.insert(made, id)
		end
	end
	return made
end

return Begin
