-- Moves whole armies: puts what was dragged on the planner's map into the
-- game, lines an army up another way where it stands, or sets how far it
-- starts from the enemy.
local Army = require("./army")
local Map = require("./map")
local Plan = require("./plan")
local Say = require("./say")
local Screens = require("./screens")
local Window = require("./window")

local function move(model, r, x: number, z: number, edits)
	r.y = Army.ground_y(model, x, z, r.y)
	r.x, r.z = x, z
	for _, edit in Army.place_edits(model, r) do
		table.insert(edits, edit)
	end
end

-- Which way an army looks and where the middle of its front is.
local function front_of(model, list)
	local fx, fz = 0, 0
	for _, r in list do
		fx += r.fx
		fz += r.fz
	end
	local long = math.sqrt(fx * fx + fz * fz)
	fx, fz = if long > 0.1 then fx / long else list[1].fx, if long > 0.1 then fz / long else list[1].fz
	local left, right, front = 1e9, -1e9, -1e9
	for _, r in list do
		local hw, hd = Army.block(model, r)
		local u, v = r.x * -fz + r.z * fx, r.x * fx + r.z * fz
		left, right = math.min(left, u - hw), math.max(right, u + hw)
		front = math.max(front, v + hd)
	end
	local u = (left + right) / 2
	return -fz * u + fx * front, fx * u + fz * front, fx, fz
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read()
	Army.need_battle(model)
	local edits, words = {}, nil
	local style = Window.one_of(a.style, Plan.style_order, "a way to line up")
	local gap = Say.number(a.gap)
	if a.moves == true then
		local moves, n = Map.moves(Say.kept())
		if n == 0 then
			return { says = "Nothing on the map was moved. Drag a regiment's card, or an army's frame, then press this." }
		end
		local done = 0
		for _, r in model.regiments do
			local to = moves[r.object]
			if to then
				move(model, r, to.x, to.z, edits)
				done += 1
			end
		end
		if done == 0 then
			error("The regiments moved on the map aren't in the game any more. Draw it again.", 0)
		end
		if not model.three_d then
			Army.face_enemies(model.regiments)
		end
		words = `Moved {Say.some(done, "regiment")} in the game`
	elseif style or gap then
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
			error(`{Army.name(model, army)} has no regiments.`, 0)
		end
		local x, z, fx, fz = front_of(model, own)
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
		local units = {}
		for _, r in own do
			local unit = Plan.unit(model, r.s)
			unit.r = r
			table.insert(units, unit)
		end
		if style then
			Plan.line_up(units, style)
			Plan.stand(units, x, z, fx, fz)
			for _, unit in units do
				unit.r.fx, unit.r.fz = unit.fx, unit.fz
				move(model, unit.r, unit.x, unit.z, edits)
			end
			words = `{Army.name(model, army)} stands in a {string.lower(Plan.styles[style].name)}`
		else
			local ox, oz = front_of(model, own)
			for _, r in own do
				move(model, r, r.x + x - ox, r.z + z - oz, edits)
			end
			words = `{Army.name(model, army)} starts {Say.count(gap :: number)} m from the enemy`
		end
	else
		error("Say what to do: `moves` to use what was dragged on the map, or an `army` with a `style` or a `gap`.", 0)
	end
	local by_hand = Screens.refresh(model, edits)
	Army.apply(edits, words :: string)
	if by_hand then
		words = `{words}. {string.sub(by_hand, 1, -2)}`
	end
	local problem = Window.problems(model)[1]
	Window.show(model, if problem then problem.status else "success", `{words}.`, if problem then `{problem.title}. {problem.text}` else "")
	return { says = if problem then `{words}. {problem.title}. {problem.text}` else `{words}.`, page = "field" }
end
