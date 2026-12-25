-- Lines a whole army up another way where it stands, and sets how far it
-- starts from the enemy.
local Army = require("./army")
local Plan = require("./plan")
local Say = require("./say")
local Screens = require("./screens")
local Stage = require("./stage")
local Window = require("./window")

local function move(model, r, x: number, z: number, edits)
	r.y = Army.ground_y(model, x, z, r.y)
	r.x, r.z = x, z
	for _, edit in Army.place_edits(model, r) do
		table.insert(edits, edit)
	end
end

-- What the planner's view of a line-up shows: the army from above and behind
-- it, with an arrow from where each regiment stood.
local function seen(model, own, was, says: string)
	local list = {}
	local fx, fz = own[1].fx, own[1].fz
	for i, r in own do
		if was then
			Stage.went(model, list, was[i], r)
		end
	end
	local _, _, look_x, look_z = Army.front_of(model, own)
	Stage.names(model, list)
	local all = table.clone(own)
	for _, before in was or {} do
		table.insert(all, before)
	end
	return { says = says, drawings = list, look = Stage.over(model, all, look_x or fx, look_z or fz, 48) }
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read()
	local view = Window.one_of(a.stage, { "line_up" }, "a view of the planner's")
	if view then
		if #model.regiments == 0 then
			return { says = "The game has no battle yet. Set one up on the New battle page." }
		end
		local kept = Say.kept()
		a = { army = kept.line_army, style = kept.line_style, gap = if kept.line_far == true then kept.line_gap else nil }
		if a.style == "as_it_is" then
			a.style = nil
		end
	end
	Army.need_battle(model)
	local edits, words = {}, nil
	local style = Window.one_of(a.style, Plan.style_order, "a way to line up")
	local gap = Say.number(a.gap)
	if gap and (gap < 5 or gap > 4000) then
		error("An army starts from 5 to 4,000 metres from its enemy.", 0)
	end
	local army = Say.whole(a.army)
	if not army or army < 1 or army > Army.MOST then
		error("Say which army to line up: 1, 2, 3 or 4.", 0)
	end
	local own, foes = {}, {}
	local s = model.battle and model.battle.s or Army.START.battle
	for _, r in model.regiments do
		if r.s.army == army then
			table.insert(own, r)
		elseif s[`side_{r.s.army}`] ~= s[`side_{army}`] then
			table.insert(foes, r)
		end
	end
	if #own == 0 then
		if view then
			return { says = `{Army.name(model, army)} has no regiments. Pick another army.` }
		end
		error(`{Army.name(model, army)} has no regiments.`, 0)
	end
	if not (style or gap) then
		if view then
			return seen(model, own, nil, "Pick a way to line up and the army tries it here.")
		end
		error("Say how it should stand: a `style`, a `gap` to the enemy in metres, or both.", 0)
	end
	local was = {}
	for i, r in own do
		was[i] = { x = r.x, y = r.y, z = r.z, fx = r.fx, fz = r.fz, s = table.clone(r.s) }
	end
	local x, z, fx, fz = Army.front_of(model, own)
	if gap then
		if #foes == 0 then
			error(`{Army.name(model, army)} has no enemy to stand off from.`, 0)
		end
		-- The nearest of them, straight ahead.
		local near = 1e9
		for _, r in foes do
			local hw, hd = Army.block(model, r)
			local reach = math.abs(r.fx * fx + r.fz * fz) * hd + math.abs(-r.fz * fx + r.fx * fz) * hw
			near = math.min(near, (r.x - x) * fx + (r.z - z) * fz - reach)
		end
		x += fx * (near - gap)
		z += fz * (near - gap)
	end
	if style then
		local units = {}
		for _, r in own do
			local unit = Plan.unit(model, r.s)
			unit.r = r
			table.insert(units, unit)
		end
		Plan.line_up(units, style)
		Plan.stand(units, x, z, fx, fz)
		for _, unit in units do
			unit.r.fx, unit.r.fz = unit.fx, unit.fz
			move(model, unit.r, unit.x, unit.z, edits)
		end
		words = `{Army.name(model, army)} stands in a {string.lower(Plan.styles[style].name)}`
		if gap then
			words ..= `, {Say.count(gap)} m from the enemy`
		end
	else
		local ox, oz = Army.front_of(model, own)
		for _, r in own do
			move(model, r, r.x + x - ox, r.z + z - oz, edits)
		end
		words = `{Army.name(model, army)} starts {Say.count(gap :: number)} m from the enemy`
	end
	local by_hand = Screens.refresh(model, edits)
	Army.apply(edits, words :: string)
	if by_hand then
		words = `{words}. {string.sub(by_hand, 1, -2)}`
	end
	local problem = Window.problems(model)[1]
	Window.show(model, if problem then problem.status else "success", `{words}.`, if problem then `{problem.title}. {problem.text}` else "", {
		moves = Stage.forget(Say.kept().moves, own),
	})
	local says = if problem then `{words}. {problem.title}. {problem.text}` else `{words}.`
	if view then
		return seen(model, own, was, says)
	end
	return { says = says, page = "field" }
end
