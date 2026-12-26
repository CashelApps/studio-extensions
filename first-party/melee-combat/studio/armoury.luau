-- What the weapon tools share: finding the game's Weapons, what each comes to
-- in a fight, ids nothing else has, drawing one with the forge, and putting
-- one in a fighter's hands.
local Common = require("./common")
local Forge = require("./forge")
local Frames = require("./frames")
local Buttons = require("./buttons")
local Weapons = require("game/weapons")
local Core = Common.Core

local abs, floor, max = math.abs, math.floor, math.max
local given = Common.given

local Armoury = {}

-- The plugin's own kind of data, as its tools name it.
local KIND = "weapon"
Armoury.KIND = KIND

-- The form that shapes the open Weapon keeps its choices under this name.
Armoury.SHAPE = "weapon_shape"

-- What the name of a picture the forge drew of a 3D Weapon ends with.
local DRAWN = ", picture"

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
	local own = Armoury.own_style(weapon)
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

--- Whether `weapon` is fought in its holder's own style, so its numbers here
--- are only what a style could make of it.
function Armoury.own_style(weapon): boolean
	return weapon.values.style == "own" or Core.STYLES[weapon.values.style] == nil
end

-- How far each number a Weapon keeps goes, as `game/weapon.json` has it.
local RANGE = { power = { 0, 100 }, pace = { 0.25, 4 }, reach = { 0.1, 10 }, knock = { 0, 10 } }

-- `value` in the range of `key` and to two places, with whether it fits.
local function kept(key: string, value: number): (number, boolean)
	local least, most = RANGE[key][1], RANGE[key][2]
	return floor(math.clamp(value, least, most) * 100 + 0.5) / 100, value >= least - 0.005 and value <= most + 0.005
end

--- The power, pace, reach and knock back that make `weapon` come to what
--- `asked` says a row of it should, with the names of those that can't go so
--- far. `swings` is set first, as damage a second hangs on it.
function Armoury.come_to(weapon, asked): ({ [string]: number }, { string })
	local values, had, short = {}, weapon.values, {}
	local style = if Armoury.own_style(weapon) then Core.STYLE_ORDER[1] else had.style
	local moves = given(had.moves) or ""
	local function fit(key: string, value: number, called: string)
		local now, fits = kept(key, value)
		values[key] = now
		if not fits then
			table.insert(short, called)
		end
	end
	if asked.swings and tenth(weigh(style, moves, had.pace).speed * 60) ~= tenth(asked.swings) then
		-- Moves last whole ticks, so the nearest pace is looked for: the first
		-- that is quick enough, or the one before it.
		local function at(step: number): number
			return weigh(style, moves, step / 100).speed * 60
		end
		local low, high = RANGE.pace[1] * 100, RANGE.pace[2] * 100
		if at(low) > asked.swings + 0.05 or at(high) < asked.swings - 0.05 then
			table.insert(short, "blows a second")
		end
		while low < high do
			local half = (low + high) // 2
			if at(half) >= asked.swings then
				high = half
			else
				low = half + 1
			end
		end
		if low > RANGE.pace[1] * 100 and asked.swings - at(low - 1) < at(low) - asked.swings then
			low -= 1
		end
		values.pace = low / 100
	end
	local raw = weigh(style, moves, values.pace or had.pace)
	-- What a move set has none of, no share of it brings about.
	local function share(key: string, wanted: number, whole: number, called: string)
		if whole > 0 then
			fit(key, wanted / whole, called)
		elseif wanted > 0 then
			table.insert(short, called)
		end
	end
	if asked.damage then
		share("power", asked.damage, raw.power, "damage")
	elseif asked.per_second then
		share("power", asked.per_second, raw.power * raw.speed * 60, "damage")
	elseif asked.string then
		share("power", asked.string, raw.best.damage, "damage")
	end
	if asked.reach then
		share("reach", asked.reach, raw.reach, "reach")
	end
	if asked.throws then
		fit("knock", asked.throws, "throw")
	end
	return values, short
end

--- A row's numbers in one line of words.
function Armoury.words(row): string
	local swings = Core.plain(row.swings)
	return `{Core.plain(row.damage)} damage a blow, {swings} {if swings == "1" then "blow" else "blows"} a second, reaches {Core.plain(row.reach)} m`
end

-- WHAT THE FORGE DREW ---------------------------------------------------

-- What tells one file from another, short enough to keep in words.
local function mark(content: any): string?
	return if type(content) == "string" then string.sub(string.gsub(content, "^%l+%d+:", ""), 1, 16) else nil
end

-- What a Weapon keeps of the last time the forge drew it, in words: the files
-- it drew and the places it gave. From these a later drawing can tell what
-- somebody changed since.
local PLACES = { "grip", "forward", "edge_from", "edge_to" }
local function recorded(edits, ids, values): string
	local words = {}
	for _, part in { "model", "picture" } do
		for _, edit in edits do
			local file = edit.asset ~= nil and edit.asset == ids[part] and mark((edit.record or {}).content)
			if file then
				table.insert(words, `{part} {file}`)
			end
		end
	end
	for _, key in PLACES do
		table.insert(words, `{key} {table.concat(Forge.tidy(values[key]), " ")}`)
	end
	table.insert(words, `size {Core.plain(values.size)}`)
	return table.concat(words, ", ")
end

local function record_of(values): { [string]: any }
	local out = {}
	for key, value in string.gmatch(values.forged or "", "([%l_]+) ([^,]+)") do
		if table.find(PLACES, key) then
			local x, y, z = string.match(value, "^(%S+) (%S+) (%S+)$")
			out[key] = { tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0 }
		else
			out[key] = if key == "size" then tonumber(value) else value
		end
	end
	return out
end

--- Whether what a Weapon shows as its "model" or its "picture" is still just
--- what the forge drew: not one somebody brought in, took of it in its viewer
--- or changed since.
function Armoury.drew(weapon, part: string): boolean
	local id, file = given(weapon.values[part]), record_of(weapon.values)[part]
	local held = Common.head().assets
	local shown = id and type(held) == "table" and held[id]
	return file ~= nil and type(shown) == "table" and mark(shown.content) == file
end

--- `p` turned by `a` round the line through `at` along the unit way `k`.
function Armoury.turned(p, at, k, a: number)
	local cos, sin = math.cos(a), math.sin(a)
	local v = { p[1] - at[1], p[2] - at[2], p[3] - at[3] }
	local along = (v[1] * k[1] + v[2] * k[2] + v[3] * k[3]) * (1 - cos)
	local c = { k[2] * v[3] - k[3] * v[2], k[3] * v[1] - k[1] * v[3], k[1] * v[2] - k[2] * v[1] }
	local out = {}
	for i = 1, 3 do
		out[i] = at[i] + v[i] * cos + c[i] * sin + k[i] * along
	end
	return Forge.tidy(out)
end

local function far(a, b): number
	return max(abs(a[1] - b[1]), abs(a[2] - b[2]), abs(a[3] - b[3]))
end

-- How far round its length somebody has turned a Weapon's sharp side since the
-- forge drew it, or nil when that isn't all they did to it.
local function turned_since(now, was): number?
	local before = Weapons.lie({ grip = now.grip, forward = now.forward, edge_from = was.edge_from, edge_to = was.edge_to })
	local after = Weapons.lie(now)
	local k, u, v = after.ahead, before.lead, after.lead
	local a = math.atan2(
		(u[2] * v[3] - u[3] * v[2]) * k[1] + (u[3] * v[1] - u[1] * v[3]) * k[2] + (u[1] * v[2] - u[2] * v[1]) * k[3],
		u[1] * v[1] + u[2] * v[2] + u[3] * v[3]
	)
	for _, key in { "edge_from", "edge_to" } do
		if far(Armoury.turned(was[key], now.grip, k, a), now[key]) > 0.002 then
			return nil
		end
	end
	return if abs(a) > 0.001 then a else nil
end

--- Moves what the forge has just given a Weapon, `new`, the way somebody moved
--- what it gave `weapon` the last time: a grip, a direction, a sharp edge and a
--- size set by hand stay set when it is drawn again. Answers whether a place
--- was.
function Armoury.keep_moved(weapon, new, deep: boolean): boolean
	local was, now, moved = record_of(weapon.values), weapon.values, false
	for _, key in PLACES do
		if was[key] == nil then
			return false
		end
	end
	-- A flat game's places are shares of its picture, which may be drawn at
	-- another size now.
	local scale = if deep or not was.size then 1 else was.size / new.size
	local turn = turned_since(now, was)
	if far(now.forward, was.forward) > 0.0006 then
		new.forward, moved = now.forward, true
	end
	for _, key in { "grip", "edge_from", "edge_to" } do
		if key ~= "grip" and turn then
			new[key], moved = Armoury.turned(new[key], new.grip, Weapons.lie(new).ahead, turn), true
		elseif far(now[key], was[key]) > 0.0006 then
			local to = {}
			for i = 1, 3 do
				to[i] = new[key][i] + (now[key][i] - was[key][i]) * scale
			end
			new[key], moved = Forge.tidy(to), true
		end
	end
	if deep then
		new.size = now.size
	elseif was.size and abs(now.size - was.size) > 0.002 then
		new.size = floor(new.size * now.size / was.size * 1000 + 0.5) / 1000
	end
	return moved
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
--- as, `model` and `picture`. With no `picture`, a 3D one's stays as it is.
function Armoury.forge(chosen, name: string, deep: boolean, ids)
	local L = Forge.layout(chosen, name)
	local places = Forge.places(L)
	local picture = if ids.picture
		then drawn(studio.draw_game_picture({
			asset = ids.picture, name = if deep then name .. DRAWN else name, recipe = Forge.picture(L, not deep), seed = chosen.seed,
		}), name)
		else {}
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
		values.size, values.wide = floor(wide * 1000 + 0.5) / 1000, 1
	end
	values.forged = recorded(edits, ids, values)
	return edits, values
end

-- HANDING ONE OVER -----------------------------------------------------

--- The edits that have a fighter hold a Weapon from the start. `f` is one of
--- `Common.fighter`'s, and `weapon` the Weapon's id.
function Armoury.hand_over(f, weapon: string)
	return { Common.configure(f.id, f.at, { weapon = { data = weapon } }) }
end

--- One just like a Weapon that knows only these moves, for a practice pair to
--- hold. Answers its id.
function Armoury.knowing(weapon, moves: string): string
	local values = table.clone(weapon.values)
	values.moves = moves
	local had = {}
	for _, one in Armoury.all() do
		had[string.lower(one.name)] = one.id
	end
	local name = Armoury.free_name(if #weapon.name <= 40 then `{weapon.name}, to practise` else "To practise", had)
	return studio.edit_data_assets({ edits = { { kind = Armoury.KIND, name = name, values = values } } }).assets[1]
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
	local here, has, count, words = {}, {}, 0, {}
	for _, one in Armoury.all() do
		here[one.id] = true
	end
	for _, one in
		Core.carried(f.settings.carries, function(id)
			return here[id]
		end)
	do
		has[one.weapon] = true
		count += 1
	end
	for word in string.gmatch(f.settings.carries or "", "[^,]+") do
		table.insert(words, string.match(word, "^%s*(.-)%s*$"))
	end
	for _, weapon in weapons do
		if not has[weapon.id] then
			table.insert(words, Core.carry_word(weapon.id))
			count += 1
		end
	end
	if count > 8 then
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
	state.drawn_as = `Drawn now: {Forge.words(chosen)}.`
	studio.write_panel({ part = `{Armoury.SHAPE}@{id}`, state = state })
end

--- Whether that form shows what the Weapon is. One of a copy, or of a Weapon
--- that came from another game, still shows what every form starts as.
function Armoury.shape_shown(id: string): boolean
	local state = studio.read_panel({ part = `{Armoury.SHAPE}@{id}` })
	return type(state) == "table" and type(state.drawn_as) == "string"
end

return Armoury
