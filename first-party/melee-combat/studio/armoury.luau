-- What the weapon tools share: finding the game's Weapons, what each comes to
-- in a fight, ids nothing else has, drawing one with the forge, and putting
-- one in a fighter's hands.
local Common = require("./common")
local Forge = require("./forge")
local Frames = require("./frames")
local Buttons = require("./buttons")
local Core = Common.Core

local floor = math.floor
local given = Common.given

local Armoury = {}

-- The plugin's own kind of data, as its tools name it.
local KIND = "weapon"
Armoury.KIND = KIND

-- The form that shapes the open Weapon keeps its choices under this name.
Armoury.SHAPE = "weapon_shape"

-- FINDING ONE ----------------------------------------------------------

--- Every Weapon in the game, each `{ id, name, values, own }`.
function Armoury.all()
	local found, cursor = {}, nil
	for _ = 1, 8 do
		local answer = studio.read_data_assets({ kind = KIND, cursor = cursor, limit = 256 })
		for _, one in answer.assets or {} do
			table.insert(found, one)
		end
		cursor = answer.next
		if not cursor then
			break
		end
	end
	return found
end

--- The Weapon called `named`, by its id or its name, or nil.
Armoury.find = Common.weapon

--- The Weapon called `named`, or an error that names the ones there are.
function Armoury.need(named: string?)
	local found = Armoury.find(named)
	if found then
		return found
	end
	local names = {}
	for at, one in Armoury.all() do
		if at <= 12 then
			table.insert(names, one.name)
		end
	end
	if not given(named) then
		error(if names[1] then `Say which Weapon: {Common.list_of(names, "or")}.` else "The game has no Weapon yet. make_weapon makes one.", 0)
	end
	error(`The game has no Weapon called {named}. {if names[1] then `It has {Common.list_of(names)}.` else "make_weapon makes one."}`, 0)
end

--- Which Weapon a press means, by its id: the one it names, the one that is
--- open, or, in the popup, the one on show.
function Armoury.meant(input): string?
	local args, item = input.arguments or {}, (input.handed or {}).item
	return given(args.weapon) or (if type(item) == "table" and item.kind == "data" then given(item.id) else nil)
end

-- IDS ------------------------------------------------------------------

--- An asset's id made from `name` that the game has nothing under. `taken`
--- holds the ones this run has given out.
function Armoury.free_id(name: string, taken: { [string]: any }?): string
	local base = string.gsub(string.lower(name), "[^%w]+", "-")
	base = string.sub(string.gsub(string.gsub(base, "^%-+", ""), "%-+$", ""), 1, 40)
	if not string.find(base, "^%l") then
		base = if base == "" then "weapon" else "weapon-" .. base
	end
	local had = Common.head().assets
	had = if type(had) == "table" then had else {}
	local id, count = base, 1
	while had[id] ~= nil or (taken and taken[id]) do
		count += 1
		id = `{base}-{count}`
	end
	if taken then
		taken[id] = true
	end
	return id
end

--- `name`, or with a number after it when a Weapon has that name already.
function Armoury.free_name(name: string, had: { [string]: any }): string
	local new, count = name, 1
	while had[string.lower(new)] do
		count += 1
		new = `{name} {count}`
	end
	return new
end

-- WHAT ONE COMES TO ----------------------------------------------------

local function tenth(value: number): number
	return floor(value * 10 + 0.5) / 10
end

-- What a style's or a text's moves come to at 1 all round, kept for the next
-- Weapon that fights the same way.
local weighed = {}

local function weigh(style: string, moves: string, pace: number)
	local key = `{style}|{pace}|{moves}`
	if not weighed[key] then
		local set, problems = Core.set_for(style, moves), {}
		if moves ~= "" then
			_, problems = Core.read(moves)
		end
		local rules = Core.rules({ pace = pace })
		local raw = Frames.weigh(set, rules)
		raw.moves = #set.order
		for _, problem in problems do
			if problem.tone ~= "yellow" then
				raw.wrong = problem.words
				break
			end
		end
		weighed[key] = raw
	end
	return weighed[key]
end

--- What a Weapon comes to in the hands of somebody whose own numbers are 1,
--- beside what it holds: how much one opening blow takes from 100 health, how
--- many of those a second, how far it reaches and what its best string takes.
function Armoury.row(weapon)
	local values = weapon.values
	local own = values.style == "own" or Core.STYLES[values.style] == nil
	local style = if own then Core.STYLE_ORDER[1] else values.style
	local raw = weigh(style, given(values.moves) or "", values.pace)
	local shaped = Forge.read(values.shape)
	local kind = shaped and Forge.kind(shaped.kind)
	return {
		id = weapon.id,
		name = weapon.name,
		picture = given(values.picture),
		model = given(values.model),
		kind = kind and kind.name or nil,
		shaped = shaped ~= nil,
		style = if own then "Its holder's own" else Core.STYLES[style].label,
		moves = if given(values.moves) then `{raw.moves} moves of its own` else `{raw.moves} moves`,
		damage = tenth(raw.power * values.power),
		swings = tenth(raw.speed * 60),
		reach = tenth(raw.reach * values.reach),
		throws = tenth(values.knock),
		string = tenth(raw.best.damage * values.power),
		per_second = tenth(raw.power * values.power * raw.speed * 60),
		power = values.power,
		pace = values.pace,
		problem = if raw.wrong then `Its own moves don't read yet. {raw.wrong}` else nil,
	}
end

--- A row's numbers in one line of words.
function Armoury.words(row): string
	return `{Core.plain(row.damage)} damage a blow, {Core.plain(row.swings)} blows a second, reaches {Core.plain(row.reach)} m`
end

-- DRAWING ONE ----------------------------------------------------------

-- What a make answered, or an error with why.
local function drawn(answer, name: string)
	if answer.made and answer.accepted ~= false then
		return answer
	end
	error(`The forge couldn't draw {name}: {answer.problem or answer.text or "the Studio gave no reason"}`, 0)
end

--- Draws a Weapon the forge has a choice for, and answers the edits that put
--- what was drawn in the game, and the fields that show and hold it. In a
--- flat game that is one picture, tip up, which is what the hand holds; in a
--- 3D one a model, and a picture for lists. `ids` holds the ids to draw them
--- as: `model` and `picture`.
function Armoury.forge(chosen, name: string, deep: boolean, ids)
	local L = Forge.layout(chosen, name)
	local places = Forge.places(L)
	local picture = drawn(studio.draw_game_picture({
		asset = ids.picture, name = if deep then `{name}, picture` else name, recipe = Forge.picture(L, not deep), seed = chosen.seed,
	}), name)
	local edits = {}
	for _, edit in picture.add or {} do
		table.insert(edits, edit)
	end
	local values = {
		picture = ids.picture, grip = places.grip, forward = places.forward, edge_from = places.edge_from, edge_to = places.edge_to,
		shape = Forge.words(chosen), size = 1,
	}
	if deep then
		local model = drawn(studio.make_game_model({ asset = ids.model, name = name, recipe = Forge.model(L), seed = chosen.seed }), name)
		table.insert(edits, model.add)
		values.model = ids.model
	else
		-- A flat game's places are on the picture, from its middle.
		local wide, x, y = string.match(picture.text or "", "forged: (%S+) (%S+) (%S+)")
		wide = tonumber(wide)
		if not wide then
			error(`The forge drew {name} and couldn't tell how big it is. Try once more.`, 0)
		end
		local function on(place)
			return Forge.tidy({ tonumber(x) + place[1] / wide, tonumber(y) + place[2] / wide, 0 })
		end
		values.grip, values.edge_from, values.edge_to = on(places.grip), on(places.edge_from), on(places.edge_to)
		values.size = floor(wide * 1000 + 0.5) / 1000
	end
	return edits, values
end

-- HANDING ONE OVER -----------------------------------------------------

--- The edits that have a fighter hold a Weapon from the start. `f` is one of
--- `Common.fighter`'s, and `weapon` the Weapon's id.
function Armoury.hand_over(f, weapon: string)
	return { Common.configure(f.id, f.at, { weapon = { data = weapon } }) }
end

--- The edit that takes the Weapon out of its hands again: a setting with no
--- value goes back to its default, which holds none.
function Armoury.let_go(object: string, behaviour: string)
	return { edit = "set_setting", target = { on = "behaviour", object = object, behaviour = behaviour, key = "weapon" } }
end

--- The edits that add `weapons` to what a player's fighter changes between
--- with a button, and what that button is in words.
function Armoury.carry(f, weapons: { any })
	if (tonumber(f.node.player) or 0) == 0 then
		error(`Nobody plays {f.name}, so no button changes what it holds. Give it one Weapon to hold, or have a script hand another over with take_up.`, 0)
	end
	local words, has = {}, {}
	for word in string.gmatch(f.settings.carries or "", "[^,]+") do
		word = string.match(word, "^%s*(.-)%s*$")
		table.insert(words, word)
		has[string.match(word, "^[%w_%-]+") or ""] = true
	end
	for _, weapon in weapons do
		if not has[weapon.id] then
			table.insert(words, weapon.id)
		end
	end
	if #words > 8 then
		error(`{f.name} can carry eight at most. Take one off its Carries setting first.`, 0)
	end
	local edits = {}
	local chosen, more, pressed = Buttons.plan(Common.head().inputs or {}, f.settings, nil, { switch = true })
	for _, edit in more do
		-- Only the button that changes weapons is wanted here.
		if edit.action == chosen.switch then
			table.insert(edits, edit)
		end
	end
	table.insert(edits, Common.configure(f.id, f.at, { carries = { text = table.concat(words, ", ") }, switch = { text = chosen.switch } }))
	return edits, Buttons.words(pressed.switch)
end

--- The fighter `named`, or the first a person plays, or the first there is.
function Armoury.holder(named: string?)
	if not given(named) then
		local first = nil
		for _, f in Common.fighters() do
			if f.player > 0 then
				first = f.id
				break
			end
			first = first or f.id
		end
		if first == nil then
			error("The game has no fighter yet. Make the player one first with make_fighter, then give it a Weapon.", 0)
		end
		named = first
	end
	return Common.fighter(named)
end

--- Puts a Weapon's choices in the form that shapes it, so it opens on what
--- the Weapon is.
function Armoury.show_shape(id: string, chosen)
	local state = Forge.form(chosen)
	state.filled = true
	studio.write_panel({ part = `{Armoury.SHAPE}@{id}`, state = state })
end

--- Whether that form shows what the Weapon is. One of a copy, or of a Weapon
--- that came from another game, still shows what every form starts as.
function Armoury.shape_shown(id: string): boolean
	local state = studio.read_panel({ part = `{Armoury.SHAPE}@{id}` })
	return type(state) == "table" and state.filled == true
end

return Armoury
