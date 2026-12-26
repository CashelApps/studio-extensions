-- Adds, changes, moves, turns, copies and removes regiments. The planner's
-- live views, its lists and the pane beside them, and the assistant all come
-- through here.
local Army = require("./army")
local Book = require("game/book")
local Say = require("./say")
local Screens = require("./screens")
local Stage = require("./stage")
local Window = require("./window")

local ACTIONS = { "change", "add", "copy", "remove", "face_enemy", "turn_left", "turn_right", "turn_round" }

-- Room between a new regiment and the one it goes beside, metres.
local ASIDE = 5

-- Which regiments a press is about: the ones named, a table's row, or the
-- object chosen in the scene.
local function meant(model, a, handed)
	local named = Say.given(a.which)
	if named then
		return Army.pick(model, named)
	end
	local id
	if type(a.row) == "table" and type(a.row.object) == "string" then
		id = a.row.object
	elseif type(handed) == "table" and type(handed.object) == "string" then
		id = handed.object
	else
		return {}
	end
	-- A press on the flag is a press on its regiment.
	local found = Stage.chosen(model, id)
	if #found == 0 then
		error("That regiment isn't in the battle any more. Pick another one.", 0)
	end
	return found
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

-- The battlefield as the planner's live view shows it: the game's own
-- armies, with the places a person gave regiments tried out until they are
-- kept.
local function field_view(model, pointer)
	local kept = Say.kept()
	local fx, fz = Stage.ours(model)
	local chosen = Stage.chosen(model, kept.unit)
	local look
	if kept.field_look == "close" and #chosen == 1 then
		look = Stage.at(model, chosen[1], math.max(Army.block(model, chosen[1])) * 1.4 + 4, 20)
	else
		look = Stage.over(model, if kept.field_look == "close" and #chosen > 0 then chosen else model.regiments, fx, fz, if kept.field_look == "above" then 90 else 30)
	end
	local was = Stage.move(model, kept.moves)
	local sets = Stage.order(model, kept, Stage.stroke(pointer))
	if sets then
		return Stage.shows(model, look, { says = "Done.", sets = sets })
	end
	local edits, list = {}, {}
	local words = "Click a regiment to pick it. Then drag it, or drag over open ground to draw its new line."
	local moved = Stage.keep(model, was, edits)
	-- Names only when asked for: the soldiers' colours and the list beside
	-- the view already say who is who.
	if kept.field_names and kept.field_look ~= "close" then
		Stage.names(model, list)
		if kept.field_look == "above" then
			Stage.grounds(model, list)
		end
	end
	-- A few arrows say where they went; a whole army's would only cross.
	if moved <= 4 then
		for _, r in model.regiments do
			if was[r.object] then
				Stage.went(model, list, was[r.object], r)
			end
		end
	end
	if #chosen <= 12 then
		for _, r in chosen do
			Stage.outline(model, list, r)
		end
	end
	if moved > 0 then
		Screens.refresh(model, edits)
		local said = `Moved {Say.some(moved, "regiment")}`
		Army.apply(edits, said)
		local problem = Window.problems(model)[1]
		Window.show(model, if problem then problem.status else "success", `{said}.`, if problem then `{problem.title}. {problem.text}` else "", { moves = {} })
		words = `{Say.some(moved, "regiment")} would stand here. Make it keeps {if moved == 1 then "it" else "them"} there.`
	elseif #chosen == 1 then
		words = `{chosen[1].name} is picked. Drag it to move it, or drag over open ground to draw its new line.`
	elseif #chosen > 1 then
		words = "The whole army is picked. Drag any of it to move it all, or drag over open ground to draw its new front."
	end
	return Stage.shows(model, look, { says = words, drawings = if #list > 0 then list else nil })
end

-- What the Soldiers and the Formations pages try out: a new regiment of the
-- kind picked, or the formation picked on a regiment the battle has.
local function trial_of(model, view: string, pointer)
	local kept = Say.kept()
	if view == "recruit" then
		local x, z = Stage.spot(model, pointer)
		return {
			action = "add", kind = Window.picked(Window.kinds(model), kept.pick_kind).id, army = kept.add_army,
			formation = kept.add_form, count = kept.add_count, soldiers = kept.add_soldiers, x = x, z = z,
		}, nil
	end
	local x, z = Stage.spot(model, pointer)
	local other = x and Stage.under(model, x, z :: number, 1)
	if other then
		return nil, { unit = other.object }
	end
	local chosen = Stage.chosen(model, kept.unit)[1] or model.regiments[1]
	return { which = chosen and chosen.object, formation = Window.picked(Window.forms(model), kept.pick_form).id }, nil
end

-- What a live view shows of the regiments a try-out made or changed: the
-- soldiers themselves from close by. Which ones is in the words under it.
local function seen(model, view: string, units, says: string)
	local widest = 1
	for _, r in units do
		-- Every formation in turn fits, so picking another one keeps still.
		local own = table.clone(r)
		own.s = table.clone(r.s)
		for _, form in if view == "formation" then model.form_order else { r.s.formation } do
			own.s.formation = form
			widest = math.max(widest, Army.block(model, own))
		end
	end
	local look
	if #units == 1 then
		look = Stage.at(model, units[1], widest * 1.2, if view == "formation" then 38 else 16)
	else
		look = Stage.over(model, units, -units[1].fx, -units[1].fz, 22)
	end
	return Stage.shows(model, look, { says = says })
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read(a.level)
	Army.need_read(model)
	local view = Window.one_of(a.stage, { "field", "recruit", "formation" }, "a view of the planner's")
	if view and view ~= "recruit" and #model.regiments == 0 then
		return { says = "The game has no battle yet. Set one up on the New battle page.", drawings = {} }
	elseif view == "field" then
		return field_view(model, a.pointer)
	elseif view then
		local asked_for, sets = trial_of(model, view, a.pointer)
		if sets then
			return { says = "Done.", sets = sets }
		end
		a = asked_for
	end
	local action = Window.one_of(a.action, ACTIONS, "something to do with a regiment") or "change"
	if action ~= "add" then
		Army.need_battle(model)
	end
	local edits, words, touched = {}, nil, nil
	local placed = false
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
		touched = {}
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
			table.insert(touched, made)
		end
		local kind = string.gsub(settings.kind, "_", " ")
		words = if many == 1 then `Added {made.name} to {Army.name(model, settings.army)}` else `Added {many} regiments of {kind} to {Army.name(model, settings.army)}`
	else
		local units = meant(model, a, input.handed)
		if #units == 0 then
			error("Pick a regiment first, or say which, such as \"blue archers\".", 0)
		end
		touched = units
		placed = (action ~= "change" and action ~= "copy") or x ~= nil or z ~= nil or fx ~= nil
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
			if (x or z) and #units > 1 then
				error("A place is for one regiment at a time. Use arrange_army to line up a whole army.", 0)
			end
			local asked = Say.given(a.figure)
			local figure = asked and (Army.own(model, asked) or if Army.exists(asked) then asked else nil)
			if asked and not figure then
				error(`There is no object "{Say.cut(asked, 60)}" to look like.`, 0)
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
				local to_x, to_z = x or r.x, z or r.z
				local look_x, look_z = fx or r.fx, fz or r.fz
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
				if view then
					return seen(model, view, units, `{who} already stands like this.`)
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
	local values: any = { battle = model.battle and model.battle.object or "" }
	if placed then
		-- They stand where this put them, not where the planner had them wait.
		values.moves = Stage.forget(Say.kept().moves, touched)
	end
	Window.show(model, if problem then problem.status else "success", `{words}.`, if problem then `{problem.title}. {problem.text}` else "", values)
	local says = if problem then `{words}. {problem.title}. {problem.text}` else `{words}.`
	if view then
		return seen(model, view, touched, says)
	end
	return { says = says }
end
