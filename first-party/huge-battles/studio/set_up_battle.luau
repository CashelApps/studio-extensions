-- Sets up a whole battle in one go: every army lined up where it stands,
-- who leads each, the battle's rules, a player to command with a camera and
-- controls to do it, and the battle's screens. One Undo takes it all back.
local Army = require("./army")
local Forecast = require("./forecast")
local Plan = require("./plan")
local Say = require("./say")
local Screens = require("./screens")
local Setup = require("./setup")
local Stage = require("./stage")
local Window = require("./window")

local KEEP = "Leave it"
local REPLACE = "Replace it"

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

-- What its live view shows: the armies on the person's own ground, from
-- behind the one that is led.
local function seen(model, says: string)
	local fx, fz = Stage.ours(model)
	return Stage.shows(model, Stage.behind(model, model.regiments, fx, fz), { says = says })
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read(a.level)
	if #model.unread > 0 then
		error(`Couldn't read {Say.list(model.unread)} in the scene's file. Check that the game opens, then try again. Nothing changed.`, 0)
	end
	local view_of = Window.one_of(a.stage, { "new" }, "a view of the planner's")
	if view_of then
		a = on_the_page()
	end
	local said = Setup.wanted(a)
	local lead = Setup.lead(a, said)
	local look = Window.one_of(a.look, Screens.LOOKS, "a look for the screens")
	local field, soldiers = Setup.armies(model, said)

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

	local around = Say.given(a.at) or (type(input.handed) == "table" and Say.given(input.handed.object)) or nil
	local edits = {}
	local built = Setup.build(model, a, said, lead, field, soldiers, around, edits)
	local rules, each = built.rules, built.each

	if a.screens ~= false then
		Screens.put(model, look, {}, edits)
	end
	Army.apply(edits, `Set up a battle: {said.name}`)

	local parts = {}
	for _, row in Window.armies(model) do
		table.insert(parts, `{row.name} ({row.regiments_words}, {row.soldiers_words})`)
	end
	local title = `{said.name} is ready`
	local more = `{table.concat(parts, " against ")}. {built.how}`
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
