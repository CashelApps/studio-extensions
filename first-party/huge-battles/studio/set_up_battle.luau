-- Sets up a whole battle in one go: every army lined up where it stands,
-- who leads each, the battle's rules, a player to command with a camera and
-- controls to do it, and the battle's screens. One Undo takes it all back.
local Army = require("./army")
local Book = require("game/book")
local Forecast = require("./forecast")
local Plan = require("./plan")
local Say = require("./say")
local Scene = require("./scene")
local Screens = require("./screens")
local Stage = require("./stage")
local Window = require("./window")

local KEEP = "Leave it"
local REPLACE = "Replace it"

-- The armies asked for, in words: a ready-made battle's or the person's.
local function wanted(a)
	local ready = Window.one_of(a.ready, Plan.ready_order, "a ready-made battle")
	if ready then
		local said = Plan.ready[ready]
		return {
			name = said.name, armies = said.armies, styles = said.styles, plans = said.plans, sides = {}, gap = said.gap,
			per_figure = said.per_figure,
		}
	end
	local out: any = { name = "Your battle", armies = {}, styles = {}, plans = {}, sides = {}, gap = Say.number(a.gap) or 90 }
	for army = 1, Army.MOST do
		out.armies[army] = Say.given(a[`army_{army}`]) or ""
		out.styles[army] = Window.one_of(a[`style_{army}`], Plan.style_order, "a way to line up")
		out.plans[army] = Window.one_of(a[`plan_{army}`], Window.PLAN_ORDER, "a battle plan")
		out.sides[army] = Say.whole(a[`side_{army}`])
	end
	local named = 0
	for army = 1, Army.MOST do
		named += if out.armies[army] ~= "" then 1 else 0
	end
	if named < 2 then
		error('A battle needs at least two armies. Pick a ready-made one, or write two, such as "3 spearmen, 2 archers, heavy cavalry, swordsmen general".', 0)
	end
	return out
end

-- What the New battle page asks for: a ready-made battle, or the armies the
-- person wrote.
local function on_the_page()
	local kept = Say.kept()
	local a: any = { replace = true, view = kept.new_view }
	if kept.new_from ~= "own" then
		a.ready = kept.new_ready
		return a
	end
	a.lead, a.gap = kept.new_lead, kept.new_gap
	for army = 1, Army.MOST do
		for _, part in { "army", "style", "plan", "side" } do
			a[`{part}_{army}`] = kept[`new_{part}_{army}`]
		end
	end
	return a
end

-- What its live view shows: both armies on the person's own ground, from
-- behind the one that is led.
local function seen(model, says: string)
	local list = {}
	Stage.names(model, list)
	local fx, fz = Stage.ours(model)
	return { drawings = list, look = Stage.over(model, model.regiments, fx, fz, 26), says = says }
end

-- Looks at the battle from above and behind the led army: a player with no
-- body of their own, and a camera that circles them.
local function look_down(model, edits, led, reach: number, first: number): string
	local commander = "commander"
	local fx, fz = led.fx, led.fz
	local x, z = led.x, led.z
	local y = Army.ground_y(model, x, z, 0)
	local function set(object: string, key: string, value)
		table.insert(edits, { edit = "set_setting", target = { on = "object", object = object, key = key }, value = value })
	end
	local function make(id: string, name: string): string
		if Army.exists(id) then
			id = Army.new_id(id)
		end
		table.insert(edits, { edit = "create_object", object = id, name = name, parent = Army.home(model, edits) })
		return id
	end
	commander = make(commander, "Commander")
	set(commander, "player", { int = first })
	set(commander, "body", { text = "none" })
	set(commander, "visible", { bool = false })
	local camera = make("battle_camera", "Battle camera")
	set(camera, "camera", { bool = true })
	set(camera, "body", { text = "none" })
	if model.three_d then
		set(commander, "position", { vector3 = { x, y, z } })
		-- Far enough back to see its own line, with the enemy past it.
		local far = math.max(38, math.min(130, led.half * 1.25))
		local tilt = math.rad(38)
		set(camera, "position", {
			vector3 = { x - fx * far * math.cos(tilt), y + far * math.sin(tilt), z - fz * far * math.cos(tilt) },
		})
		set(camera, "rotation", { vector3 = { -math.deg(tilt), Army.turn_of(fx, fz), 0 } })
		set(camera, "far", { number = math.max(1000, reach * 6) })
		table.insert(edits, { edit = "attach_behaviour", object = camera, behaviour = "view", kind = "camera.orbit" })
		table.insert(edits, {
			edit = "configure_behaviour", object = camera, behaviour = "view",
			settings = {
				follows = { text = `player_{first}` }, drag = { text = "battle_turn" }, min_distance = { number = 10 },
				max_distance = { number = math.max(90, math.min(420, reach * 2.2)) },
				min_polar_angle = { number = 8 }, max_polar_angle = { number = 80 }, zoom_speed = { number = 1.4 },
			},
		})
	else
		set(commander, "position", { vector = { x, -z } })
		set(commander, "size", { vector = { 1, 1 } })
		set(camera, "position", { vector = { x, -z } })
		set(camera, "visible", { bool = false })
		set(camera, "view_height", { number = math.max(40, math.min(400, reach * 1.3)) })
		table.insert(edits, { edit = "attach_behaviour", object = camera, behaviour = "view", kind = "camera" })
		table.insert(edits, {
			edit = "configure_behaviour", object = camera, behaviour = "view",
			settings = { follows = { text = `player_{first}` }, dead_zone = { vector = { 0, 0 } }, look_ahead = { number = 0 }, lag = { number = 0.08 } },
		})
	end
	return commander
end

-- Gives `object` the behaviour that commands `army`.
local function command(model, edits, object: string, settings)
	table.insert(edits, { edit = "attach_behaviour", object = object, behaviour = "commander", kind = Army.COMMANDER })
	table.insert(edits, Army.configure(object, "commander", settings))
	local s = table.clone(Army.START.commander)
	for key, value in settings do
		s[key] = value
	end
	table.insert(model.commanders, { object = object, name = object, behaviour = "commander", s = s, x = 0, z = 0 })
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read()
	if #model.unread > 0 then
		error(`Couldn't read {Say.list(model.unread)} in the scene's file. Check that the game opens, then try again. Nothing changed.`, 0)
	end
	local view_of = Window.one_of(a.stage, { "new" }, "a view of the planner's")
	if view_of then
		a = on_the_page()
	end
	local said = wanted(a)
	local lead = Say.whole(a.lead) or 1
	if lead < 0 or lead > Army.MOST or (lead > 0 and (said.armies[lead] or "") == "") then
		error("Pick which army the player leads: one that is in the battle, or 0 to only watch.", 0)
	end
	local view = Window.one_of(a.view, { "auto", "above", "player", "none" }, "a way to watch") or "auto"
	local look = Window.one_of(a.look, Screens.LOOKS, "a look for the screens")

	-- Read every army before anything changes, so a wrong word changes nothing.
	local field, soldiers = {}, 0
	for army = 1, Army.MOST do
		if (said.armies[army] or "") ~= "" then
			local list = Plan.read_army(model, said.armies[army])
			local units = {}
			for _, s in list do
				s.army = army
				local unit = Plan.unit(model, s)
				soldiers += unit.soldiers
				table.insert(units, unit)
			end
			table.insert(field, { army = army, side = said.sides[army] or army, units = units, style = said.styles[army] or "line" })
		end
	end
	local sides, first_side = false, field[1].side
	for _, army in field do
		if army.side < 1 or army.side > Army.MOST then
			error("An army's side is a number from 1 to 4. Armies with the same number fight together.", 0)
		end
		sides = sides or army.side ~= first_side
	end
	if not sides then
		error("Every army is on the same side, so there is nobody to fight. Give one of them another side.", 0)
	end

	if #model.regiments > 0 and a.replace ~= true then
		local answer = studio.ask_person({
			key = "replace",
			question = `The game already has a battle with {Say.some(#model.regiments, "regiment")}. Replace it with {said.name}?`,
			choices = { REPLACE, KEEP },
		})
		if answer ~= REPLACE then
			return { says = "Left the battle as it is." }
		end
	end
	Army.take_parts(model)

	-- Where the middle of the field is.
	local reach = Plan.field(field, 0, 0, math.max(10, math.min(2000, said.gap)))
	local ours = nil
	for _, army in field do
		if army.army == lead then
			ours = army
		end
	end
	local led = nil
	if ours then
		-- The middle of its front, which way it looks and how wide it is.
		local fx, fz = ours.units[1].fx, ours.units[1].fz
		for _, unit in ours.units do
			if not unit.lean then
				fx, fz = unit.fx, unit.fz
			end
		end
		local x1, x2, z1, z2 = 1e9, -1e9, 1e9, -1e9
		for _, unit in ours.units do
			x1, x2, z1, z2 = math.min(x1, unit.x), math.max(x2, unit.x), math.min(z1, unit.z), math.max(z2, unit.z)
		end
		led = { x = (x1 + x2) / 2, z = (z1 + z2) / 2, fx = fx, fz = fz, half = ours.hw, deep = ours.deep }
	end
	local players = Scene.players()
	local had_commander = model.commanders[1]
	if view == "auto" then
		view = if had_commander then "kept" elseif lead == 0 then "none" elseif #players > 0 then "player" else "above"
	end
	local x, z = Say.number(a.x), Say.number(a.z)
	local around = Say.given(a.at) or (type(input.handed) == "table" and Say.given(input.handed.object)) or nil
	if around and not (x and z) then
		local object = Army.look_up(around)
		if not object then
			error(`There is no object "{Say.cut(around, 60)}" to set the battle up round.`, 0)
		end
		x, z = object.position[1], if model.three_d then object.position[3] else -object.position[2]
	elseif not (x and z) and view == "player" and led and players[1] then
		-- The player's own object stands just behind the army it leads.
		local object = Army.look_up(players[1])
		if object then
			local px, pz = object.position[1], if model.three_d then object.position[3] else -object.position[2]
			local back = led.deep / 2 + 6
			x, z = px + led.fx * back - led.x, pz + led.fz * back - led.z
		end
	end
	local cx, cz = x or 0, z or 0

	local edits = {}
	-- The old battle goes first, so the new one can have its names.
	for i = #model.regiments, 1, -1 do
		Army.remove(model, model.regiments[i], edits)
	end
	local rules: any = {}
	for _, army in field do
		local n = army.army
		local plan = said.plans[n]
		if n == lead then
			plan = "none"
		elseif not plan or (plan == "none" and (lead == 0 or a.ready == nil)) then
			plan = "advance"
		end
		rules[`plan_{n}`], rules[`side_{n}`] = plan, army.side
		rules[`name_{n}`] = Say.given(a[`name_{n}`])
		if rules[`name_{n}`] and #rules[`name_{n}`] > 40 then
			error("An army's name holds up to 40 letters.", 0)
		end
	end
	local waits = Window.one_of(a.starts, { "at_once", "on_begin" }, "a way to start")
	rules.starts = waits or if lead > 0 and a.screens ~= false then "on_begin" else "at_once"
	Army.set_battle(model, rules, edits)

	local each = Say.whole(a.per_figure) or 0
	if each < 1 then
		each = said.per_figure or 1
		if model.three_d then
			local plain = 0
			for _, army in field do
				for _, unit in army.units do
					if not Army.own_figure(army.army, unit.s.kind) then
						plain += unit.soldiers
					end
				end
			end
			each = math.max(each, Army.each_stands_for(plain, soldiers - plain))
		end
	end
	for _, army in field do
		for _, unit in army.units do
			local r: any = { s = unit.s, x = unit.x + cx, z = unit.z + cz, fx = unit.fx, fz = unit.fz }
			r.s.per_figure = math.min(100, each)
			r.y = Army.ground_y(model, r.x, r.z, 0)
			Army.make(model, r, edits)
		end
		local group = Army.look_up(model.groups[army.army])
		local name = Army.name(model, army.army)
		if group and group.name ~= name then
			table.insert(edits, { edit = "rename_object", object = group.id, name = name })
		end
	end

	-- Who commands, and from where.
	local how
	if lead == 0 then
		how = "Nobody leads: it plays out by itself."
	elseif had_commander then
		for _, commander in model.commanders do
			if commander.s.army ~= lead then
				table.insert(edits, Army.configure(commander.object, commander.behaviour, { army = lead }))
				commander.s.army = lead
			end
		end
		how = `The player leads {Army.name(model, lead)}, as before.`
		Scene.controls(edits, model.three_d, false)
	elseif view == "above" then
		-- One view and one player at a time: the game's own step aside.
		for _, id in players do
			table.insert(edits, { edit = "set_setting", target = { on = "object", object = id, key = "player" }, value = { int = 0 } })
		end
		for _, id in Scene.cameras() do
			table.insert(edits, { edit = "set_setting", target = { on = "object", object = id, key = "camera" }, value = { bool = false } })
		end
		local at = { x = (led :: any).x + cx, z = (led :: any).z + cz, fx = (led :: any).fx, fz = (led :: any).fz, half = (led :: any).half }
		local object = look_down(model, edits, at, reach, 1)
		Scene.controls(edits, model.three_d, true)
		command(model, edits, object, { army = lead, bounds = math.max(120, math.floor(reach * 1.5)), pan_speed = math.max(30, math.floor(reach * 0.35)) })
		how = `You lead {Army.name(model, lead)} from above.`
		if model.three_d and Scene.shadows_reach(edits, math.floor(math.max(160, math.min(400, reach * 1.6)) / 10) * 10) then
			how ..= " The sun's shadows now reach the far side of the field."
		end
		if #players > 0 then
			how ..= ` The player's {Say.list(players, 2)} stepped aside for it: set its Controlled by player back to 1 to walk about again.`
		end
	elseif view == "player" then
		if #players == 0 then
			error("The game has no player to lead from. Pick the view from above, or make a player first.", 0)
		end
		Scene.controls(edits, model.three_d, false)
		-- It walks as it always has; the battle only listens for orders.
		command(model, edits, players[1], { army = lead, pan_speed = 0 })
		how = `{players[1]} leads {Army.name(model, lead)}.`
	else
		how = `Nobody commands {Army.name(model, lead)} yet: put the Commander behaviour on the player's object.`
	end

	if a.screens ~= false then
		Screens.put(model, look, {}, edits)
	end
	Army.apply(edits, `Set up a battle: {said.name}`)

	local parts = {}
	for _, row in Window.armies(model) do
		table.insert(parts, `{row.name} ({row.regiments_words}, {row.soldiers_words})`)
	end
	local title = `{said.name} is ready`
	local more = `{table.concat(parts, " against ")}. {how}`
	if each > 1 then
		more ..= ` Each figure stands for {each} soldiers.`
	end
	more ..= if rules.starts == "on_begin" then " Press Play, place your regiments, then Begin battle." else " Press Play to watch it."
	local why = a.screens ~= false and Screens.wordless()
	if why then
		more ..= ` {why}`
	end
	Forecast.forget()
	local values: any = { battle = model.battle.object, unit = "", moves = {}, new_lead = tostring(lead), new_gap = said.gap }
	for army = 1, Army.MOST do
		values[`new_army_{army}`] = said.armies[army] or ""
		values[`new_style_{army}`] = said.styles[army] or "line"
		-- The army the player leads has no plan of its own to show.
		local plan = rules[`plan_{army}`]
		values[`new_plan_{army}`] = if plan == nil or plan == "none" then "advance" else plan
		values[`new_side_{army}`] = tostring(rules[`side_{army}`] or army)
	end
	Window.show(model, "success", title, more, values)
	if view_of then
		local shown = seen(model, `{title}. {more}`)
		shown.page = "field"
		return shown
	end
	return { says = `{title}. {more}`, page = "field" }
end
