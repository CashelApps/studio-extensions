-- Reads the battle in the open game: for the planner's window, the lists and
-- tables its pages show and the regiment picked; for the assistant, the
-- armies and what is wrong with them in a few lines. `put_back` forgets the
-- places a person tried in the planner and hasn't kept.
local Army = require("./army")
local Book = require("game/book")
local Forecast = require("./forecast")
local Levels = require("./levels")
local Say = require("./say")
local Scene = require("./scene")
local Screens = require("./screens")
local Stage = require("./stage")
local Window = require("./window")

local COMPASS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }

local function way(r): string
	local turn = math.deg(math.atan2(r.fx, -r.fz)) % 360
	return COMPASS[math.floor(turn / 45 + 0.5) % 8 + 1]
end

-- Everything the pane beside the battlefield says about one regiment.
local function closely(model, r, picked)
	local kind = model.kinds[Book.name(r.s.kind)] or model.kinds.swordsmen
	local hw, hd = Army.block(model, r)
	local soldiers = Army.soldiers(model, r)
	local function chips(rows, now: string)
		local out = {}
		for _, row in rows do
			table.insert(out, { id = row.id, name = row.name, color = if row.id == Book.name(now) then "blue" else "gray" })
		end
		return out
	end
	local said = {}
	if r.s.general then
		table.insert(said, "Its general steadies the regiments near it.")
	end
	if r.s.stands then
		table.insert(said, "It stands its ground until it is told to move.")
	end
	if r.s.arrive > 0 then
		table.insert(said, `It comes to the field after {Forecast.long(r.s.arrive)}.`)
	end
	if r.s.per_figure > 1 then
		table.insert(said, `Each figure stands for {r.s.per_figure} soldiers.`)
	end
	local bars = {}
	for _, row in Window.kinds(model) do
		if row.id == Book.name(r.s.kind) then
			bars = row
		end
	end
	return {
		object = r.object, name = r.name, army = Army.name(model, r.s.army), tone = Army.TONES[r.s.army],
		kind = Say.title(r.s.kind), about = bars.about or "", formation = Say.title(r.s.formation),
		formation_about = (Book.formations[Book.name(r.s.formation)] or {}).about or "One of this game's own.",
		soldiers = soldiers, soldiers_words = `{Say.count(soldiers)} soldiers`, worth = math.floor(Window.worth(model, r) + 0.5),
		faces = `Faces {way(r)}`, size = `{math.floor(hw * 2 + 0.5)} m wide, {math.floor(hd * 2 + 0.5)} m deep`,
		place = string.format("%d, %d", math.floor(r.x + 0.5), math.floor(r.z + 0.5)),
		notes = table.concat(said, " "), general = r.s.general, stands = r.s.stands,
		attack = bars.attack or 0, defence = bars.defence or 0, charge = bars.charge or 0, morale = bars.morale or 0,
		speed = bars.speed or 0, reach = bars.reach or 0, shoots = kind.range > 0, reach_words = bars.reach_words or "",
		kinds = chips(Window.kinds(model), r.s.kind), forms = chips(Window.forms(model), r.s.formation),
		-- Whether it is the one chosen in the game's own scene, whose settings
		-- the page can show whole.
		in_scene = r.object == picked,
	}
end

-- How the forecast on the page stands against the battle as it is now.
local function forecast_state(model, kept): string
	local tally = Forecast.kept()
	-- One of another level says nothing of this one.
	if not tally or (tally.scene or model.scene) ~= model.scene then
		return "none"
	end
	local field = Forecast.field(model, Army.START.battle, if type(kept.fc_lead) == "string" then kept.fc_lead else "advance")
	return if Forecast.mark(field) == tally.mark then "ready" else "old"
end

local function window(model, a)
	local kept = Say.kept()
	local armies = Window.armies(model)
	local problems = Window.problems(model)
	local soldiers = 0
	for _, row in armies do
		soldiers += row.soldiers
	end
	-- The regiment picked in the list or on the grass, else the one chosen in
	-- the game's own scene.
	local chosen = Stage.chosen(model, kept.unit)
	if #chosen == 0 then
		chosen = Stage.chosen(model, a.picked)
	end
	local whole = nil
	if #chosen > 1 or string.match(tostring(kept.unit), "^army:") then
		for _, row in armies do
			if chosen[1] and tonumber(row.army) == chosen[1].s.army then
				whole = row
			end
		end
	end
	local unit = if #chosen == 1 and not whole then closely(model, chosen[1], a.picked) else nil
	-- Places tried and not kept, those of regiments that are still here.
	local pending = {}
	for _, one in if type(kept.moves) == "table" then kept.moves else {} do
		for _, r in model.regiments do
			if type(one) == "table" and r.object == one.object then
				table.insert(pending, r.name)
			end
		end
	end
	local kinds, forms = Window.kinds(model), Window.forms(model)
	local rows = {}
	for i, problem in problems do
		rows[i] = {
			title = problem.title, text = problem.text, status = problem.status,
			color = if problem.status == "error" then "red" else "yellow",
		}
	end
	local levels = {}
	for i, level in Army.levels() do
		levels[i] = { id = level.scene, name = `{i}. {Say.cut(level.name, 60)}`, color = if level.scene == model.scene then "blue" else "default" }
	end
	return {
		many_levels = #levels > 1, levels = levels, level_name = Levels.named(model.level or 1, Scene.name(model.scene)),
		some = #model.regiments > 0, battle = model.battle and model.battle.object or "",
		title = if #armies == 0 then "No battle yet" else `{Say.some(#model.regiments, "regiment")}, {Say.count(soldiers)} soldiers`,
		armies = armies, units = Window.units(model, 300), army_list = Window.army_list(model),
		unit = unit, whole = whole, picked = if unit then "one" elseif whole then "army" else "none",
		kinds = kinds, kind_list = Window.kind_list(model), kind = Window.picked(kinds, kept.pick_kind),
		forms = forms, form_list = Window.form_list(model), form = Window.picked(forms, kept.pick_form),
		problems = rows, well = #rows == 0 and #armies > 0, problem_words = if #rows == 0 then "Nothing in the way" else Say.some(#rows, "thing") .. " to look at",
		waiting = #pending > 0, waiting_words = `{Say.some(#pending, "regiment")} moved, not kept yet`,
		waiting_names = `{Say.list(pending, 4)}. Make it keeps {if #pending == 1 then "it" else "them"} there.`,
		forecast = forecast_state(model, kept), screens = Screens.has(),
		look_down = if model.three_d then "3D" else "2D",
	}
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read(a.level)
	if #model.unread > 0 then
		error(`Couldn't read {Say.list(model.unread)} in the scene's file. Check that the game opens, then try again.`, 0)
	end
	if a.window == true then
		return window(model, a)
	end
	if a.put_back == true then
		local shows: any = { moves = {}, lv_x = "", lv_z = "", banner_title = "", level = model.scene }
		if Say.given(a.level) and Say.kept().level ~= model.scene then
			shows.unit = ""
			Say.show(shows)
			return { says = `{Scene.name(model.scene)} is open in the planner.` }
		end
		Say.show(shows)
		return { says = "Back where it stands in the game." }
	end
	if #model.regiments == 0 then
		return { says = "The game has no battle yet. set_up_battle makes one.", armies = {}, regiments = {}, problems = {} }
	end
	local armies, regiments, problems = {}, {}, {}
	for _, row in Window.armies(model) do
		table.insert(armies, {
			army = tonumber(row.army), name = row.name, side = row.side, led_by = row.led, regiments = row.regiments, soldiers = row.soldiers,
			worth = row.worth, kinds = row.kinds,
		})
	end
	for i, r in model.regiments do
		if i <= 60 then
			local hw, hd = Army.block(model, r)
			table.insert(regiments, {
				id = r.object, army = r.s.army, kind = r.s.kind, soldiers = Army.soldiers(model, r), formation = r.s.formation,
				x = math.floor(r.x * 10 + 0.5) / 10, z = math.floor(r.z * 10 + 0.5) / 10, faces = way(r),
				wide = math.floor(hw * 2 + 0.5), deep = math.floor(hd * 2 + 0.5), notes = Window.note(r),
			})
		end
	end
	for _, problem in Window.problems(model) do
		table.insert(problems, `{problem.title}. {problem.text}`)
	end
	local own = {}
	for _, name in model.own_kind_order do
		table.insert(own, name)
	end
	local words = {}
	for _, row in armies do
		table.insert(words, `{row.name}: {Say.some(row.regiments, "regiment")}, {Say.count(row.soldiers)} soldiers, worth {row.worth} ({row.kinds}), {row.led_by}`)
	end
	return {
		says = table.concat(words, ". ") .. (if #problems > 0 then `. To look at: {problems[1]}` else ". Nothing is in its way."),
		battle = model.battle and model.battle.object, armies = armies, regiments = regiments,
		more_regiments = math.max(0, #model.regiments - 60), problems = problems, own_kinds = own, own_formations = model.own_form_order,
		screens = Screens.has(), players = Army.standing(model, Scene.players),
	}
end
