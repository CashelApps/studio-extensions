-- Putting a battle on the field: the armies asked for in words, lined up
-- facing each other, the battle's rules, and somebody to command with a
-- camera and controls to do it. Setting up a battle and adding a level both
-- build theirs here.
local Army = require("./army")
local Plan = require("./plan")
local Say = require("./say")
local Scene = require("./scene")
local Window = require("./window")

local Setup = {}

-- The armies asked for, in words: a ready-made battle's or the person's.
function Setup.wanted(a)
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

local function set(edits, object: string, key: string, value)
	table.insert(edits, { edit = "set_setting", target = { on = "object", object = object, key = key }, value = value })
end

-- Stands who commands from above behind the led army, and their camera
-- further back: far enough to see its own line, with the enemy past it.
local function stand_behind(model, edits, commander: string, camera: string?, led, reach: number)
	local x, z, fx, fz = led.x, led.z, led.fx, led.fz
	if not model.three_d then
		set(edits, commander, "position", { vector = { x, -z } })
		if camera then
			set(edits, camera, "position", { vector = { x, -z } })
			set(edits, camera, "view_height", { number = math.max(40, math.min(400, reach * 1.3)) })
		end
		return
	end
	local y = Army.ground_y(model, x, z, 0)
	set(edits, commander, "position", { vector3 = { x, y, z } })
	if camera then
		local far = math.max(38, math.min(130, led.half * 1.25))
		local tilt = math.rad(29)
		set(edits, camera, "position", {
			vector3 = { x - fx * far * math.cos(tilt), y + far * math.sin(tilt), z - fz * far * math.cos(tilt) },
		})
		set(edits, camera, "rotation", { vector3 = { -math.deg(tilt), Army.turn_of(fx, fz), 0 } })
		set(edits, camera, "far", { number = math.max(1000, reach * 6) })
	end
end

-- Looks at the battle from above and behind the led army: a player with no
-- body of their own, and a camera that circles them.
local function look_down(model, edits, led, reach: number, first: number): string
	local function make(id: string, name: string): string
		id = Army.free(id)
		table.insert(edits, { edit = "create_object", object = id, name = name, parent = Army.home(model, edits) })
		return id
	end
	local commander = make("commander", "Commander")
	set(edits, commander, "player", { int = first })
	set(edits, commander, "body", { text = "none" })
	set(edits, commander, "visible", { bool = false })
	local camera = make("battle_camera", "Battle camera")
	set(edits, camera, "camera", { bool = true })
	set(edits, camera, "body", { text = "none" })
	stand_behind(model, edits, commander, camera, led, reach)
	local settings: any = { follows = { text = `player_{first}` } }
	if model.three_d then
		settings.drag = { text = "battle_turn" }
		settings.min_distance, settings.max_distance = { number = 10 }, { number = math.max(90, math.min(420, reach * 2.2)) }
		settings.min_polar_angle, settings.max_polar_angle = { number = 8 }, { number = 80 }
		settings.zoom_speed = { number = 1.4 }
	else
		set(edits, commander, "size", { vector = { 1, 1 } })
		set(edits, camera, "visible", { bool = false })
		settings.dead_zone, settings.look_ahead, settings.lag = { vector = { 0, 0 } }, { number = 0 }, { number = 0.08 }
	end
	table.insert(edits, { edit = "attach_behaviour", object = camera, behaviour = "view", kind = if model.three_d then "camera.orbit" else "camera" })
	table.insert(edits, { edit = "configure_behaviour", object = camera, behaviour = "view", settings = settings })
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

-- The middle of a battle, between its outermost regiments.
function Setup.middle(model): (number, number)
	local x1, x2, z1, z2 = 1e9, -1e9, 1e9, -1e9
	for _, r in model.regiments do
		x1, x2 = math.min(x1, r.x), math.max(x2, r.x)
		z1, z2 = math.min(z1, r.z), math.max(z2, r.z)
	end
	if x1 > x2 then
		return 0, 0
	end
	return (x1 + x2) / 2, (z1 + z2) / 2
end

-- Moves a whole battle as it is, with whoever commands it and their camera,
-- until its middle is at a place, and turns it there by `turn` degrees, to
-- the right as a map has it. Everyone keeps their height over the ground.
function Setup.move(model, x: number, z: number, turn: number, edits)
	local mx, mz = Setup.middle(model)
	local c, n = math.cos(math.rad(turn)), math.sin(math.rad(turn))
	local function to(px: number, pz: number): (number, number)
		local dx, dz = px - mx, pz - mz
		-- To the decimetre, so the game has it back as it is here.
		return math.floor((x + dx * c - dz * n) * 10 + 0.5) / 10, math.floor((z + dx * n + dz * c) * 10 + 0.5) / 10
	end
	for _, r in model.regiments do
		local over = r.y - Army.ground_y(model, r.x, r.z, r.y)
		r.x, r.z = to(r.x, r.z)
		r.fx, r.fz = r.fx * c - r.fz * n, r.fx * n + r.fz * c
		r.y = over + Army.ground_y(model, r.x, r.z, r.y - over)
	end
	if not model.three_d then
		Army.face_enemies(model.regiments)
	end
	for _, r in model.regiments do
		for _, edit in Army.place_edits(model, r) do
			table.insert(edits, edit)
		end
		if not model.three_d and r.s.fits then
			table.insert(edits, Army.flat_size(model, r))
		end
	end
	local others = { Army.own(model, "battle_camera") }
	for _, commander in model.commanders do
		table.insert(others, commander.object)
	end
	for _, id in others do
		local object = Army.look_up(id)
		if not object or (object.parent and object.parent.kind == "object") then
			continue
		end
		local at = object.position
		if model.three_d then
			local over = at[2] - Army.ground_y(model, at[1], at[3], at[2])
			local px, pz = to(at[1], at[3])
			set(edits, id, "position", { vector3 = { px, over + Army.ground_y(model, px, pz, at[2] - over), pz } })
			if turn ~= 0 then
				local was = object.rotation or { 0, 0, 0 }
				set(edits, id, "rotation", { vector3 = { was[1], (was[2] - turn + 180) % 360 - 180, was[3] } })
			end
		else
			local px, pz = to(at[1], -at[2])
			set(edits, id, "position", { vector = { px, -pz } })
		end
	end
end

-- The army the player is to lead in a battle `said`, or 0 to only watch.
function Setup.lead(a, said): number
	local lead = Say.whole(a.lead) or 1
	if lead < 0 or lead > Army.MOST or (lead > 0 and (said.armies[lead] or "") == "") then
		error("Pick which army the player leads: one that is in the battle, or 0 to only watch.", 0)
	end
	return lead
end

-- Every army read from its words, before anything changes, so a wrong word
-- changes nothing: a list of `{army, side, units, style}`, and how many
-- soldiers they are.
function Setup.armies(model, said): (any, number)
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
	return field, soldiers
end

-- Builds the battle in the scene `model` is of, as edits. `a` is what the
-- tool was asked, `around` an object to set it up round. Answers `{each,
-- how, rules}`: how many soldiers a figure stands for, who commands in
-- words, and the battle's rules.
function Setup.build(model, a, said, lead: number, field, soldiers: number, around: string?, edits): any
	local view = Window.one_of(a.view, { "auto", "above", "player", "none" }, "a way to watch") or "auto"
	-- Where the middle of the field is.
	local reach = Plan.field(field, 0, 0, math.max(10, math.min(2000, said.gap)))
	-- The first army looks north until the whole field is turned.
	local turn = math.rad(Say.number(a.turn) or 0)
	if turn ~= 0 then
		local c, n = math.cos(turn), math.sin(turn)
		for _, army in field do
			for _, unit in army.units do
				unit.x, unit.z = unit.x * c - unit.z * n, unit.x * n + unit.z * c
				unit.fx, unit.fz = unit.fx * c - unit.fz * n, unit.fx * n + unit.fz * c
			end
		end
	end
	local ours = nil
	for _, army in field do
		if army.army == lead then
			ours = army
		end
	end
	local led = nil
	if ours then
		-- Its middle, which way it looks and how wide it is.
		local fx, fz = ours.units[1].fx, ours.units[1].fz
		for _, unit in ours.units do
			if not unit.lean then
				fx, fz = unit.fx, unit.fz
			end
		end
		-- Across its front and along the way it looks.
		local u1, u2, v1, v2 = 1e9, -1e9, 1e9, -1e9
		for _, unit in ours.units do
			local u, v = unit.x * -fz + unit.z * fx, unit.x * fx + unit.z * fz
			u1, u2, v1, v2 = math.min(u1, u), math.max(u2, u), math.min(v1, v), math.max(v2, v)
		end
		local u, v = (u1 + u2) / 2, (v1 + v2) / 2
		led = { x = -fz * u + fx * v, z = fx * u + fz * v, fx = fx, fz = fz, half = ours.hw, deep = ours.deep }
	end
	local players = Army.standing(model, Scene.players)
	local had_commander = model.commanders[1]
	if view == "auto" then
		view = if had_commander then "kept" elseif lead == 0 then "none" elseif #players > 0 then "player" else "above"
	end
	local x, z = Say.number(a.x), Say.number(a.z)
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

	-- The old battle goes first, so the new one can have its names; all but
	-- the regiments whose banners the new ones carry on.
	local late: any = {}
	for i = #model.regiments, 1, -1 do
		Army.remove(model, model.regiments[i], edits, late)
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
		local called = rules[`name_{n}`]
		if called and (utf8.len(called) or #called) > 40 then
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
					if not Army.own_figure(model, army.army, unit.s.kind) then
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
	table.move(late, 1, #late, #edits + 1, edits)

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
		-- One with no body of their own looks on from behind the new army.
		if led and had_commander.object == Army.own(model, "commander") then
			local at = { x = led.x + cx, z = led.z + cz, fx = led.fx, fz = led.fz, half = led.half }
			stand_behind(model, edits, had_commander.object, Army.own(model, "battle_camera"), at, reach)
		end
		Scene.controls(edits, model.three_d, false)
	elseif view == "above" then
		-- One view and one player at a time: the game's own step aside.
		for _, id in players do
			table.insert(edits, { edit = "set_setting", target = { on = "object", object = id, key = "player" }, value = { int = 0 } })
		end
		for _, id in Army.standing(model, Scene.cameras) do
			table.insert(edits, { edit = "set_setting", target = { on = "object", object = id, key = "camera" }, value = { bool = false } })
		end
		local at = { x = (led :: any).x + cx, z = (led :: any).z + cz, fx = (led :: any).fx, fz = (led :: any).fz, half = (led :: any).half }
		local object = look_down(model, edits, at, reach, 1)
		Scene.controls(edits, model.three_d, true)
		command(model, edits, object, { army = lead, bounds = math.max(120, math.floor(reach * 1.5)), pan_speed = math.max(30, math.floor(reach * 0.35)) })
		how = `You lead {Army.name(model, lead)} from above.`
		local world = Army.standing(model, Scene.worlds)[1]
		if model.three_d and world and #Army.standing(model, Scene.shadows) == 0 then
			Scene.shadows_reach(world, edits, math.floor(math.max(160, math.min(400, reach * 1.6)) / 10) * 10)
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
	return { each = each, how = how, rules = rules }
end

return Setup
