-- Adds, changes, moves, turns, copies and removes regiments. The planner's
-- map, its table and the pane beside them, the stage and the assistant all
-- come through here.
local Army = require("./army")
local Book = require("game/book")
local Map = require("./map")
local Say = require("./say")
local Screens = require("./screens")
local Window = require("./window")

local ACTIONS = { "change", "add", "copy", "remove", "face_enemy", "turn_left", "turn_right", "turn_round" }

-- Room between a new regiment and the one it goes beside, metres.
local ASIDE = 5

-- Which regiments a press is about: the ones named, the map's cards, a
-- table's row, the ones a person clicked or dragged on the stage, or the
-- object chosen in the scene.
local function meant(model, a, handed)
	local named = Say.given(a.which)
	if named then
		return Army.pick(model, named)
	end
	local ids = {}
	local function card(id)
		local object = type(id) == "string" and Map.object_of(id)
		if object then
			table.insert(ids, object)
		end
	end
	if type(a.cards) == "table" and #a.cards > 0 then
		for _, id in a.cards do
			card(id)
		end
	elseif a.card then
		card(a.card)
	elseif type(a.row) == "table" and type(a.row.object) == "string" then
		table.insert(ids, a.row.object)
	elseif type(a.pointer) == "table" and type(a.pointer.moved) == "table" and #a.pointer.moved > 0 then
		for _, moved in a.pointer.moved do
			table.insert(ids, moved.object)
		end
	elseif type(handed) == "table" and type(handed.object) == "string" then
		table.insert(ids, handed.object)
	end
	if #ids == 0 then
		return {}
	end
	local out = {}
	for _, id in ids do
		for _, r in model.regiments do
			-- A press on the flag is a press on its regiment.
			if r.object == id or `{r.object}_flag` == id then
				table.insert(out, r)
				break
			end
		end
	end
	if #out == 0 then
		error("That regiment isn't in the battle any more. Draw the map again, then pick one.", 0)
	end
	return out
end

-- The words for a kind or a formation the battle knows.
local function known(model, value, which: string, what: string): string?
	local said = Say.given(value)
	if not said then
		return nil
	end
	local name = Book.name(said)
	if not model[which][name] then
		error(`There is no {what} called "{Say.cut(said, 40)}". The battle knows {table.concat(if which == "kinds" then model.kind_order else model.form_order, ", ")}.`, 0)
	end
	return name
end

local function between(value, least: number, most: number, what: string): number?
	local n = Say.whole(value)
	if n and (n < least or n > most) then
		error(`{what} goes from {Say.count(least)} to {Say.count(most)}.`, 0)
	end
	return n
end

-- The settings a press asked for; those it left out stay as they are.
local function asked(model, a)
	local s: any = {}
	s.kind = known(model, a.kind, "kinds", "kind of soldier")
	s.formation = known(model, a.formation, "forms", "formation")
	s.soldiers = between(a.soldiers, 0, 2000, "A regiment's soldiers")
	s.army = between(a.army, 1, Army.MOST, "An army's number")
	s.files = between(a.files, 0, 500, "How many files wide a regiment is")
	s.arrive = between(a.arrive, 0, 4000, "How many seconds a regiment comes after")
	s.per_figure = between(a.per_figure, 1, 100, "How many soldiers a figure stands for")
	if type(a.stands) == "boolean" then
		s.stands = a.stands
	end
	if type(a.general) == "boolean" then
		s.general = a.general
	end
	return s
end

-- Where a new regiment of `army` goes: off the right of its line, looking
-- the way it looks. The first of an army stands across from the others.
local function beside(model, r)
	local hw, hd = Army.block(model, r)
	local n, x, z, fx, fz = 0, 0, 0, 0, 0
	for _, other in model.regiments do
		if other.s.army == r.s.army then
			n += 1
			fx += other.fx
			fz += other.fz
		end
	end
	if n == 0 then
		local far, count = 0, 0
		for _, other in model.regiments do
			count += 1
			x += other.x
			z += other.z
			fx -= other.fx
			fz -= other.fz
		end
		if count == 0 then
			r.x, r.z, r.fx, r.fz = 0, 0, 0, -1
			return
		end
		local long = math.sqrt(fx * fx + fz * fz)
		r.fx, r.fz = if long > 0.1 then fx / long else 0, if long > 0.1 then fz / long else 1
		for _, other in model.regiments do
			far = math.max(far, math.abs((other.x - x / count) * r.fx + (other.z - z / count) * r.fz))
		end
		r.x, r.z = x / count - r.fx * (far + 80), z / count - r.fz * (far + 80)
		return
	end
	local long = math.sqrt(fx * fx + fz * fz)
	r.fx, r.fz = if long > 0.1 then fx / long else 0, if long > 0.1 then fz / long else -1
	local rx, rz = -r.fz, r.fx
	local right, front = -1e9, 0
	for _, other in model.regiments do
		if other.s.army == r.s.army then
			local w, d = Army.block(model, other)
			local reach = math.abs(other.fx * rx + other.fz * rz) * d + math.abs(-other.fz * rx + other.fx * rz) * w
			local at = other.x * rx + other.z * rz + reach
			if at > right then
				right, front = at, other.x * r.fx + other.z * r.fz + d
			end
		end
	end
	local u, v = right + ASIDE + hw, front - hd
	r.x, r.z = rx * u + r.fx * v, rz * u + r.fz * v
end

-- Which way a person said to look: a compass word or degrees.
local COMPASS = {
	north = { 0, -1 }, south = { 0, 1 }, east = { 1, 0 }, west = { -1, 0 },
	north_east = { 1, -1 }, north_west = { -1, -1 }, south_east = { 1, 1 }, south_west = { -1, 1 },
}
local function facing(value): (number?, number?)
	local said = Say.given(value) or (type(value) == "number" and tostring(value)) or nil
	if not said then
		return nil, nil
	end
	local way = COMPASS[Book.name(said)]
	if way then
		local long = math.sqrt(way[1] ^ 2 + way[2] ^ 2)
		return way[1] / long, way[2] / long
	end
	local degrees = tonumber(said)
	if not degrees then
		error('Say which way it faces as north, east, south, west or a turn in degrees, such as "90". North is into the picture, away from you.', 0)
	end
	local turn = math.rad(degrees)
	return -math.sin(turn), -math.cos(turn)
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read()
	Army.need_read(model)
	local pointer = if type(a.pointer) == "table" then a.pointer else nil
	local action = Window.one_of(a.action, ACTIONS, "something to do with a regiment") or "change"
	if action ~= "add" then
		Army.need_battle(model)
	end
	local edits, words = {}, nil
	local settings = asked(model, a)
	local x, z = Say.number(a.x), Say.number(a.z)
	local fx, fz = facing(a.facing)
	local percent = between(a.percent, 5, 1000, "A regiment's new size, per cent of the old one,")

	if action == "add" then
		if not settings.kind then
			error(`Say which kind of soldier: {table.concat(model.kind_order, ", ")}.`, 0)
		end
		Army.take_parts(model)
		if not model.battle then
			Army.set_battle(model, {}, edits)
		end
		local many = between(a.count, 1, 40, "How many regiments to add") or 1
		settings.army = settings.army or 1
		if not settings.per_figure and model.regiments[1] then
			settings.per_figure = model.regiments[1].s.per_figure
		end
		local name = Say.given(a.name)
		local made
		for i = 1, many do
			local r: any = { s = Army.filled("regiment", settings), name = if many == 1 then name else nil }
			r.s.general = i == 1 and settings.general == true
			beside(model, r)
			if x and z then
				-- In a row from the place given, to its right.
				local hw = Army.block(model, r)
				r.fx, r.fz = fx or r.fx, fz or r.fz
				local out = (i - 1) * (hw * 2 + ASIDE)
				r.x, r.z = x - r.fz * out, z + r.fx * out
			elseif fx then
				r.fx, r.fz = fx, fz
			end
			r.y = Army.ground_y(model, r.x, r.z, 0)
			made = Army.make(model, r, edits)
		end
		local kind = string.gsub(settings.kind, "_", " ")
		words = if many == 1 then `Added {made.name} to {Army.name(model, settings.army)}` else `Added {many} regiments of {kind} to {Army.name(model, settings.army)}`
	else
		local units = meant(model, a, input.handed)
		if #units == 0 then
			if pointer then
				return { says = "Click one regiment's banner, then drag it by its arrows." }
			end
			error("Pick a regiment first: press its card on the map, or say which, such as \"blue archers\".", 0)
		end
		local who = if #units == 1 then units[1].name else `{#units} regiments`
		if action == "remove" then
			for _, r in units do
				Army.remove(model, r, edits)
			end
			words = `Removed {who}`
		elseif action == "copy" then
			for _, r in units do
				local new: any = { s = table.clone(r.s), fx = r.fx, fz = r.fz }
				if r.ranks then
					new.figure, new.own_colours = r.ranks.s.figure, not r.ranks.s.coloured
				end
				new.s.general = false
				-- Behind the one it copies, looking the same way.
				local _, hd = Army.block(model, r)
				local back = hd * 2 + ASIDE * 1.6
				new.x, new.z = r.x - r.fx * back, r.z - r.fz * back
				new.y = Army.ground_y(model, new.x, new.z, r.y)
				Army.make(model, new, edits)
			end
			words = `Copied {who}`
		else
			local moved = {}
			if pointer and type(pointer.moved) == "table" then
				for _, one in pointer.moved do
					moved[one.object] = one
				end
			end
			if (x or z) and #units > 1 then
				error("A place is for one regiment at a time. Use arrange_army to line up a whole army.", 0)
			end
			local figure = Say.given(a.figure)
			if figure and not Army.exists(figure) then
				error(`There is no object "{Say.cut(figure, 60)}" to look like.`, 0)
			end
			local own_colours = if type(a.own_colours) == "boolean" then a.own_colours else nil
			local name = Say.given(a.name)
			if name and #units == 1 and name ~= units[1].name then
				table.insert(edits, { edit = "rename_object", object = units[1].object, name = Say.cut(name, 60) })
				units[1].name = Say.cut(name, 60)
			end
			for _, r in units do
				local own = table.clone(settings)
				if percent then
					own.soldiers = math.max(1, math.min(2000, math.floor(Army.soldiers(model, r) * percent / 100 + 0.5)))
				end
				Army.change(model, r, own, edits, figure, own_colours)
				local place = moved[r.object]
				local to_x, to_z = x or r.x, z or r.z
				if place and place.position then
					to_x = place.position[1]
					to_z = if model.three_d then place.position[3] else -place.position[2]
				end
				local look_x, look_z = fx or r.fx, fz or r.fz
				if place and place.rotation and model.three_d then
					local turn = math.rad(place.rotation[2] or 0)
					look_x, look_z = -math.sin(turn), -math.cos(turn)
				end
				if action == "face_enemy" then
					look_x, look_z = Window.enemy_way(model, r)
				elseif action == "turn_round" then
					look_x, look_z = -r.fx, -r.fz
				elseif action == "turn_left" or action == "turn_right" then
					local turn = math.rad(if action == "turn_left" then -45 else 45)
					look_x, look_z = r.fx * math.cos(turn) - r.fz * math.sin(turn), r.fx * math.sin(turn) + r.fz * math.cos(turn)
				end
				if math.abs(to_x - r.x) > 0.005 or math.abs(to_z - r.z) > 0.005 or math.abs(look_x - r.fx) > 1e-4 or math.abs(look_z - r.fz) > 1e-4 then
					if to_x ~= r.x or to_z ~= r.z then
						r.y = Army.ground_y(model, to_x, to_z, r.y)
					end
					r.x, r.z, r.fx, r.fz = to_x, to_z, look_x, look_z
					for _, edit in Army.place_edits(model, r) do
						table.insert(edits, edit)
					end
				end
			end
			if #edits == 0 then
				if pointer then
					return { says = `{who} stands where it was.` }
				end
				words = if action ~= "change" and not model.three_d then "In a flat game each army already faces the other" else `{who} is already like that`
				return { says = words .. "." }
			end
			words = if action == "face_enemy" then `{who} now faces the enemy`
				elseif action == "turn_left" then `Turned {who} to the left`
				elseif action == "turn_right" then `Turned {who} to the right`
				elseif action == "turn_round" then `Turned {who} round`
				else `Changed {who}`
		end
	end

	local by_hand = Screens.refresh(model, edits)
	Army.apply(edits, words :: string)
	if by_hand then
		words = `{words}. {string.sub(by_hand, 1, -2)}`
	end
	-- What is worth knowing now, such as two regiments inside each other.
	local problem = Window.problems(model)[1]
	Window.show(model, if problem then problem.status else "success", `{words}.`, if problem then `{problem.title}. {problem.text}` else "", { battle = model.battle and model.battle.object or "" })
	return { says = if problem then `{words}. {problem.title}. {problem.text}` else `{words}.` }
end
