-- The tune-moves tool: a character's style, which moves it has and any
-- number of theirs, in one change with one Undo. A number a setting of its
-- own holds goes there and the rest go in Fine tuning, so a caller never
-- needs to know which is which.
local kit = require("./shared")
local Moves = kit.Moves

-- The runner's own settings, beside its switches; the others are written
-- in Fine tuning.
local OWN = {
	slide_boost = { 1, 3 }, slide_grip = { 0, 3 }, slide_steer = { 0, 360 },
	vault_when = { "running", "jump" }, vault_height = { 0.3, 4 }, vault_depth = { 0.2, 6 },
	wall_time = { 0.1, 10 }, wall_speed = { 0.3, 4 }, wall_jump = { 0, 5 }, wall_climb = { 0, 8 },
	zipline_speed = { 0.2, 8 }, zipline_grab = { "touch", "jump" },
	grapple_way = { "pull", "swing" }, grapple_to = { "anything", "points" },
	grapple_reach = { 2, 200 }, grapple_speed = { 0.3, 10 },
	rail_top = { 0.3, 10 },
	roll_drop = { 0.2, 50 },
	dash_speed = { 1, 12 }, dash_rest = { 0, 20 },
	carry_loss = { 0, 10 }, flow_speed = { 1, 3 },
}
-- Every number in Fine tuning is one of the rules' own, or the control a
-- move is on.
local KEYS = { slide_key = "slide", grapple_key = "grapple", dash_key = "dash" }
-- The start of the names each move's numbers have.
local FAMILY = {
	slide = "slide_", vault = "vault_", wall_run = "wall_", zipline = "zipline_",
	grapple = "grapple_", rail = "rail_", roll = "roll_", dash = "dash_",
}

local function known(key)
	return OWN[key] ~= nil or KEYS[key] ~= nil or Moves.settings[key] ~= nil
end

-- The names that share the start of one nobody knows.
local function near(key)
	local start, out = string.match(key, "^(%a+)") or key, {}
	for _, list in { OWN, KEYS, Moves.settings } do
		for name in list do
			if string.sub(name, 1, #start) == start and not table.find(out, name) then
				table.insert(out, name)
			end
		end
	end
	table.sort(out)
	return out
end

local function checked(key, value)
	local own = OWN[key]
	if own and type(own[1]) == "string" then
		if not table.find(own, value) then
			error(`{key} is {own[1]} or {own[2]}, not {tostring(value)}.`, 0)
		end
	elseif own then
		if type(value) ~= "number" or value < own[1] or value > own[2] then
			error(`{key} is a number from {own[1]} to {own[2]}, not {tostring(value)}.`, 0)
		end
	else
		local like = KEYS[key] or Moves.settings[key]
		if type(value) ~= type(like) then
			local a = if type(like) == "number" then "a number" elseif type(like) == "boolean" then "true or false" else "a word"
			error(`{key} is {a}, such as {tostring(like)}, not {tostring(value)}.`, 0)
		elseif type(value) == "string" and not string.match(value, "^[%w_%.%-]+$") then
			error(`{key} is one word, not "{value}".`, 0)
		end
	end
	return value
end

local function written(value)
	return if type(value) == "number" then kit.figure(value, 4) else tostring(value)
end

function run(input)
	local args = input.arguments or {}
	local object = kit.character(input)
	local runner = object and kit.on(object.id, kit.RUNNER)
	if not runner then
		error(if object then `{object.name} has no parkour yet: give_parkour gives it the moves.`
			else "No character has parkour yet: give_parkour gives one the moves.", 0)
	end
	local id, now, edits = object.id, runner.settings, {}
	local fine = kit.fine(now.fine)
	local settings, words, refit = {}, {}, false

	local function clear(key)
		if now[key] ~= nil and settings[key] == nil then
			table.insert(edits, {
				edit = "set_setting",
				target = { on = "behaviour", object = id, behaviour = runner.behaviour, key = key },
			})
		end
		if fine[key] ~= nil then
			fine[key], refit = nil, true
		end
	end

	local style = kit.given(args.style)
	if style then
		if not kit.has(kit.STYLES, style) then
			error(`There's no {style} style. Pick {kit.join(kit.STYLES)}.`, 0)
		end
		settings.style = { text = style }
		table.insert(words, `the {style} style`)
	end
	for _, list in { { args.on or {}, "on" }, { args.off or {}, "off" } } do
		for _, move in list[1] do
			if not kit.has(kit.MOVES, move) then
				error(`There's no {move} move. The moves are {kit.join(kit.MOVES)}.`, 0)
			end
			settings[move] = { text = list[2] }
			table.insert(words, `{string.lower(kit.MOVE_NAMES[move])} {list[2]}`)
		end
	end

	-- Numbers put back to the style's own.
	for _, what in args.reset or {} do
		if what == "all" then
			for key in OWN do
				clear(key)
			end
			for _, move in kit.MOVES do
				clear(move)
			end
			if next(fine) ~= nil then
				fine, refit = {}, true
			end
			table.insert(words, "every number back to its style's")
		elseif FAMILY[what] then
			for _, list in { OWN, Moves.settings, KEYS } do
				for key in list do
					if string.sub(key, 1, #FAMILY[what]) == FAMILY[what] then
						clear(key)
					end
				end
			end
			table.insert(words, `{string.lower(kit.MOVE_NAMES[what])} back to its style's own numbers`)
		else
			error(`reset takes the moves ({kit.join(kit.MOVES)}) or all, not {what}.`, 0)
		end
	end

	local names = {}
	for key in args.settings or {} do
		table.insert(names, key)
	end
	table.sort(names)
	for _, key in names do
		local value = args.settings[key]
		if kit.has(kit.MOVES, key) then
			settings[key] = { text = if value == true or value == "on" then "on" else "off" }
		elseif not known(key) then
			local like = near(key)
			error(`There's no setting {key}.`
				.. (if #like > 0 then ` Near it are {kit.join(like)}.` else " docs/tuning.md lists them."), 0)
		elseif OWN[key] then
			settings[key] = kit.value(checked(key, value))
		else
			fine[key], refit = checked(key, value), true
		end
		table.insert(words, `{key} {written(value)}`)
	end
	if refit then
		local list = {}
		for key, value in fine do
			table.insert(list, `{key}={written(value)}`)
		end
		table.sort(list)
		settings.fine = { text = table.concat(list, ", ") }
		if #settings.fine.text > 400 then
			error("That is more fine tuning than one character holds: put fewer numbers in.", 0)
		end
	end
	if next(settings) == nil and #edits == 0 then
		error("Say what to change: a style, moves to turn on or off, settings, or what to reset.", 0)
	end

	if next(settings) ~= nil then
		table.insert(edits, { edit = "configure_behaviour", object = id, behaviour = runner.behaviour, settings = settings })
	end
	studio.apply_game_edits({ edits = edits, reason = `Tune {object.name}'s parkour: {kit.join(words)}` })

	-- What that makes it, in metres.
	local after = table.clone(now)
	for _, edit in edits do
		if edit.edit == "set_setting" then
			after[edit.target.key] = nil
		end
	end
	for key, value in settings do
		after[key] = value.text or value.number
		if value.bool ~= nil then
			after[key] = value.bool
		end
	end
	local walker = nil
	for _, one in kit.carriers(kit.WALK) do
		if one.id == id then
			walker = one
		end
	end
	local t = kit.tuned(object, walker, after)
	local r = Moves.reaches(t)
	local says = `{object.name} ({id}) has {kit.join(words)} now. `
		.. `It clears a {kit.figure(r.jump_over)} m gap from a run`
		.. (if t.vault then `, vaults up to {kit.figure(r.vault_up)} m` else "")
		.. (if t.wall_run then `, runs {kit.figure(r.wall_along)} m along a wall and gets up a {kit.figure(r.edge_up)} m one` else "")
		.. (if t.grapple then `, and its rope reaches {kit.figure(r.grapple, 1)} m` else "")
		.. "."
	kit.show({
		who = id, who_name = object.name, style = kit.given(after.style) or "arcade",
		said_status = "success", said_title = `Tuned {object.name}`,
		said_more = string.gsub(kit.join(words), "^%l", string.upper) .. ".",
	})
	return { object = id, says = says }
end
