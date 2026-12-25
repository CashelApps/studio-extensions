-- Reads the battle in the open game: for the planner's window, every table
-- its pages show and the regiment picked on the map; for the assistant, the
-- armies and what is wrong with them in a few lines. `draw` puts the map
-- on the planner's board, as it is now.
local Army = require("./army")
local Book = require("game/book")
local Forecast = require("./forecast")
local Map = require("./map")
local Plan = require("./plan")
local Say = require("./say")
local Scene = require("./scene")
local Screens = require("./screens")
local Window = require("./window")

local COMPASS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }

-- The ready-made battles, as the first page's cards.
local READY = {}
for _, id in Plan.ready_order do
	local ready = Plan.ready[id]
	local regiments = 0
	for _, words in ready.armies do
		for one in string.gmatch(words, "[^,]+") do
			regiments += tonumber(string.match(one, "^%s*(%d+)")) or 1
		end
	end
	table.insert(READY, { id = id, name = ready.name, about = `{ready.about} {regiments} regiments.`, press = `Set up {ready.name}`, picture = `pictures/battle-{string.gsub(id, "_", "-")}.png` })
end

local function way(r): string
	local turn = math.deg(math.atan2(r.fx, -r.fz)) % 360
	return COMPASS[math.floor(turn / 45 + 0.5) % 8 + 1]
end

-- The first card picked on the board.
local function picked_card(kept): string?
	local board = kept[Map.BOARD]
	local chosen = type(board) == "table" and board.chosen
	if type(chosen) == "table" then
		chosen = chosen[1]
	end
	return if type(chosen) == "string" then chosen else nil
end

-- Everything the pane beside the map says about one regiment.
local function closely(model, r, card: string?, in_scene: boolean)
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
		object = r.object, card = card or "", name = r.name, army = Army.name(model, r.s.army), tone = Army.TONES[r.s.army],
		kind = Say.title(r.s.kind), about = bars.about or "", formation = Say.title(r.s.formation),
		formation_about = (Book.formations[Book.name(r.s.formation)] or {}).about or "One of this game's own.",
		soldiers = soldiers, soldiers_words = `{Say.count(soldiers)} soldiers`, worth = math.floor(Window.worth(model, r) + 0.5),
		faces = `Faces {way(r)}`, size = `{math.floor(hw * 2 + 0.5)} m wide, {math.floor(hd * 2 + 0.5)} m deep`,
		place = string.format("%d, %d", math.floor(r.x + 0.5), math.floor(r.z + 0.5)),
		notes = table.concat(said, " "), general = r.s.general, stands = r.s.stands, in_scene = in_scene,
		attack = bars.attack or 0, defence = bars.defence or 0, charge = bars.charge or 0, morale = bars.morale or 0,
		speed = bars.speed or 0, reach = bars.reach or 0, shoots = kind.range > 0, reach_words = bars.reach_words or "",
		kinds = chips(Window.kinds(model), r.s.kind), forms = chips(Window.forms(model), r.s.formation),
	}
end

-- How the forecast on the page stands against the battle as it is now.
local function forecast_state(model, kept): string
	local tally = Forecast.kept()
	if not tally then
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
	local state = "none"
	if #model.regiments > 0 then
		local map = Map.kept()
		if not map or type(kept.map_cards) ~= "table" or #kept.map_cards == 0 then
			state = "undrawn"
		else
			state = if map.mark == Window.mark(model) then "ready" else "changed"
		end
	end
	local moved = 0
	if state == "ready" or state == "changed" then
		local _, n = Map.moves(kept)
		moved = n
	end
	local card = picked_card(kept)
	local object = card and Map.object_of(card)
	local unit = nil
	for _, r in model.regiments do
		if r.object == object or (not object and (r.object == a.picked or `{r.object}_flag` == a.picked)) then
			unit = closely(model, r, if r.object == object then card else nil, r.object == a.picked)
			break
		end
	end
	local rows = {}
	for i, problem in problems do
		rows[i] = {
			title = problem.title, text = problem.text, status = problem.status,
			color = if problem.status == "error" then "red" else "yellow",
		}
	end
	return {
		state = state, map_shown = state == "ready" or state == "changed", some = #model.regiments > 0, battle = model.battle and model.battle.object or "",
		title = if #armies == 0 then "No battle yet" else `{Say.some(#model.regiments, "regiment")}, {Say.count(soldiers)} soldiers`,
		armies = armies, units = Window.units(model, 300), unit = unit, picked = unit ~= nil,
		kinds = Window.kinds(model), forms = Window.forms(model), ready = READY,
		problems = rows, well = #rows == 0 and #armies > 0, problem_words = if #rows == 0 then "Nothing in the way" else Say.some(#rows, "thing") .. " to look at",
		moved = moved, has_moved = moved > 0, moved_words = `{Say.some(moved, "regiment")} moved on the map`,
		forecast = forecast_state(model, kept), screens = Screens.has(),
		look_down = if model.three_d then "3D" else "2D",
	}
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read()
	if #model.unread > 0 then
		error(`Couldn't read {Say.list(model.unread)} in the scene's file. Check that the game opens, then try again.`, 0)
	end
	if a.window == true then
		return window(model, a)
	end
	if a.draw == true then
		if #model.regiments == 0 then
			error("The game has no battle to draw yet. Set one up first.", 0)
		end
		Window.show(model, "info", "", "", { battle = model.battle and model.battle.object or "" })
		return { says = `Drew the battle: {Say.some(#model.regiments, "regiment")}.`, page = "field" }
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
		screens = Screens.has(), players = Scene.players(),
	}
end
