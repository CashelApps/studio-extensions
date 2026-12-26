-- Adds a level to the game: a scene of its own, copied from one the game
-- has, with the same battle or another one, somewhere else on the ground.
-- Everything stands in it as it did there, and the two are the person's to
-- change apart. One Undo takes the level out again.
local Army = require("./army")
local Forecast = require("./forecast")
local Levels = require("./levels")
local Plan = require("./plan")
local Say = require("./say")
local Scene = require("./scene")
local Screens = require("./screens")
local Setup = require("./setup")
local Stage = require("./stage")
local Window = require("./window")

local ARMIES = { "same", "ready", "own" }
local PLACES = { "first", "after", "last" }

-- What the Add a level page asks for.
local function on_the_page()
	local kept = Say.kept()
	local a: any = { name = kept.lv_name, turn = kept.lv_turn, x = kept.lv_x, z = kept.lv_z, comes = kept.lv_comes }
	if kept.lv_armies == "ready" then
		a.ready = kept.lv_ready
	elseif kept.lv_armies == "own" then
		a.army_1, a.army_2, a.plan_2 = kept.lv_army_1, kept.lv_army_2, kept.lv_plan_2
	end
	return a
end

-- Every object that stands in the scene by itself, with what each is called.
local function roots(scene: string): { any }
	local out, ask = {}, { under = scene, limit = 200, fields = {} } :: any
	while true do
		local answer = studio.query_objects(ask)
		for _, object in answer.objects or {} do
			if object.parent and object.parent.kind == "scene" then
				table.insert(out, { id = object.id, name = object.name or object.id })
			end
		end
		if not answer.next then
			return out
		end
		ask = table.clone(ask)
		ask.cursor = answer.next
	end
end

function run(input)
	local a = input.arguments or {}
	local view = Window.one_of(a.stage, { "level" }, "a view of the planner's")
	local from = Army.read(Say.given(a.from) or a.level)
	if view then
		if #from.regiments == 0 then
			return { says = "The game has no battle yet. Set one up on the New battle page: that is the first level." }
		end
		local x, z = Stage.spot(from, a.pointer)
		if x then
			return { says = "Done.", sets = { lv_x = math.floor(x + 0.5), lv_z = math.floor(z :: number + 0.5) } }
		end
		a = on_the_page()
	end
	Army.need_battle(from)
	local levels = Army.levels()
	if #levels == 0 or not from.battle then
		error("A level starts from one with a battle. Set one up first.", 0)
	end

	-- Its armies, read before anything changes: another battle, or the same.
	local whose = Window.one_of(a.armies, ARMIES, "armies for the level")
	local own = Say.given(a.army_1) or Say.given(a.army_2)
	local said, lead, field, soldiers = nil, 0, nil, 0
	if whose ~= "same" and (Say.given(a.ready) or own) then
		if not Say.whole(a.lead) and from.commanders[1] then
			a = table.clone(a)
			a.lead = from.commanders[1].s.army
		end
		said = Setup.wanted(a)
		if (said.armies[Say.whole(a.lead) or 1] or "") == "" then
			a.lead = 1
		end
		lead = Setup.lead(a, said)
		field, soldiers = Setup.armies(from, said)
	end

	-- Where it comes among the levels, and what it is called.
	local at = Say.whole(a.at)
	if not at then
		local comes = Window.one_of(a.comes, PLACES, "a place among the levels") or "last"
		at = if comes == "first" then 1 elseif comes == "after" and from.level then from.level + 1 else #levels + 1
	end
	at = math.max(1, math.min(#levels + 1, at :: number))
	local name = Say.given(a.name) or `Level {#levels + 1}`
	if (utf8.len(name) or #name) > 60 then
		error("A level's name holds up to 60 letters.", 0)
	end
	-- Beside the level it comes before, or after the last.
	local order, slot = Scene.all(), #Scene.all() + 1
	for i, one in order do
		if levels[at] and one.id == levels[at].scene then
			slot = i
		elseif not levels[at] and one.id == levels[#levels].scene then
			slot = i + 1
		end
	end

	studio.show_progress({ done = 0.3, words = "Copying the ground" })
	local id, edits = Scene.free(name), {}
	local objects = roots(from.scene)
	table.insert(edits, { edit = "create_scene", scene = id, name = name, at = slot - 1 })
	Scene.describe(from.scene, "level", edits)
	Scene.add(id, name, slot)
	Scene.describe(id, "level", edits)
	local picked, copies = {}, {}
	for i, object in objects do
		picked[i], copies[i] = object.id, Army.copied(object.id, id)
	end
	table.insert(edits, { edit = "duplicate_objects", objects = picked })
	table.insert(edits, { edit = "reparent_objects", objects = copies, parent = { scene = id } })
	for i, object in objects do
		table.insert(edits, { edit = "rename_object", object = copies[i], name = object.name })
	end
	local model = Army.copy(from, id)
	Levels.start_first(edits)

	-- The battle in it: somewhere else on the ground, and facing another way.
	local mx, mz = Setup.middle(model)
	local x, z, turn = Say.number(a.x) or mx, Say.number(a.z) or mz, Say.number(a.turn) or 0
	local how = "the same armies"
	if said then
		local ask: any = table.clone(a)
		ask.x, ask.z, ask.turn = x, z, turn
		Setup.build(model, ask, said, lead, field, soldiers, nil, edits)
		how = if Say.given(a.ready) then `the armies of {said.name}` else "its own armies"
	elseif x ~= mx or z ~= mz or turn ~= 0 then
		Setup.move(model, x, z, turn, edits)
	end
	local by_hand = if Screens.has() then Screens.refresh(model, edits) else nil
	if not Screens.has() and a.screens ~= false then
		Screens.put(model, nil, {}, edits)
	end
	Army.apply(edits, `Add a level: {name}`)

	local with, against = Levels.strength(model)
	local title = `{name} is level {model.level} of {#Army.levels()}`
	local more = `It has {how}: {Say.some(with, "soldier")} against {Say.count(against)}. Tune the levels to find how many the enemy needs for it to be as hard as it should.`
	if by_hand then
		more ..= ` {by_hand}`
	end
	Forecast.forget()
	Window.show(model, "success", title, more, { unit = "", moves = {}, lv_name = "", lv_x = "", lv_z = "", lv_turn = 0 })
	if view then
		local fx, fz = Stage.ours(model)
		return Stage.shows(model, Stage.behind(model, model.regiments, fx, fz), {
			says = `{title}. {Say.some(with, "soldier")} against {Say.count(against)}.`, page = "levels",
		})
	end
	-- The page a person pressed it on shows the rest.
	local says = if input.caller == "person" and not by_hand then `{title}.` else `{title}. {more}`
	return { says = says, level = id, number = model.level, page = "levels" }
end
