-- Changes one level of the game: what it is called, where it comes among
-- the others and how often a player should win it. It also takes a level
-- out, with its scene and all that is in it, once the person says so.
local Army = require("./army")
local Forecast = require("./forecast")
local Levels = require("./levels")
local Say = require("./say")
local Scene = require("./scene")
local Screens = require("./screens")
local Stage = require("./stage")
local Window = require("./window")

local REMOVE, KEEP = "Remove it", "Keep it"

-- The level the Levels page has open, from behind the player's army.
local function seen(model)
	if #model.regiments == 0 then
		return { says = "The game has no battle yet. Set one up on the New battle page." }
	end
	local fx, fz = Stage.ours(model)
	local with, against = Levels.strength(model)
	return Stage.shows(model, Stage.behind(model, model.regiments, fx, fz), {
		says = `{Levels.named(model.level or 1, Scene.name(model.scene))}: {Say.some(with, "soldier")} against {Say.count(against)}.`,
	})
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read(a.level)
	if Window.one_of(a.stage, { "level" }, "a view of the planner's") then
		return seen(model)
	end
	Army.need_battle(model)
	local levels, scene = Army.levels(), model.scene
	local name = Scene.name(scene)
	local edits, words, kept = {}, {}, Levels.kept()

	if a.remove == true then
		if #levels < 2 then
			error(`{name} is the game's only level. Delete its scene in the Scenes list to take it out.`, 0)
		end
		local answer = studio.ask_person({
			key = "remove", question = `Remove {name}? Its scene goes with everything in it. Undo brings it back.`, choices = { REMOVE, KEEP },
		})
		if answer ~= REMOVE then
			return { says = `Kept {name}.` }
		end
		local at = model.level or 1
		table.insert(edits, { edit = "delete_scene", scene = scene })
		Scene.move(scene, nil)
		Army.sort_levels()
		Levels.start_first(edits)
		local next_one = Army.read(levels[math.min(at, #levels)].scene)
		local by_hand = Screens.refresh(next_one, edits)
		Army.apply(edits, `Remove the level {name}`)
		Levels.keep(kept)
		Forecast.forget()
		Window.show(next_one, "success", `Removed {name}.`, by_hand or "", { unit = "", moves = {} })
		return { says = `Removed {name}. The game has {Say.some(#levels, "level")} now.{if by_hand then ` {by_hand}` else ""}`, page = "levels" }
	end

	local called = Say.given(a.name)
	if called and called ~= name then
		if (utf8.len(called) or #called) > 60 then
			error("A level's name holds up to 60 letters.", 0)
		end
		table.insert(edits, { edit = "rename_scene", scene = scene, name = called })
		Scene.rename(scene, called)
		for _, level in levels do
			level.name = if level.scene == scene then called else level.name
		end
		table.insert(words, `{name} is called {called} now.`)
		name = called
	end

	local at = Say.whole(a.at)
	if a.move == "earlier" or a.move == "later" then
		at = (model.level or 1) + (if a.move == "later" then 1 else -1)
	end
	if at then
		at = math.max(1, math.min(#levels, at :: number))
		if at ~= model.level then
			-- The scene takes the place of the level that has it now.
			for i, one in Scene.all() do
				if one.id == levels[at].scene then
					table.insert(edits, { edit = "move_scene", scene = scene, at = i - 1 })
					Scene.move(scene, i)
					break
				end
			end
			Army.sort_levels()
			Levels.start_first(edits)
			table.insert(words, `{name} is level {model.level} of {#levels} now.`)
		end
	end

	local wins = Say.whole(a.wins)
	if wins or a.follow_climb == true then
		if wins and (wins < 3 or wins > 98) then
			error("How often a player should win is a number from 3 to 98, out of 100 battles.", 0)
		end
		local of = kept.of[scene] or {}
		of.aim = if a.follow_climb == true then nil else wins
		kept.of[scene] = of
		Levels.keep(kept)
		table.insert(words, if of.aim then `{name} should be won {of.aim} times in 100. Tune it to make it so.` else `{name} gets harder with the others again.`)
	end
	if #words == 0 then
		return { says = `{name} is already like that.` }
	end
	if #edits > 0 then
		local by_hand = Screens.refresh(model, edits)
		if by_hand then
			table.insert(words, by_hand)
		end
		Army.apply(edits, string.sub(words[1], 1, -2))
	end
	local said = table.concat(words, " ")
	Window.show(model, "success", said, "", { lv_rename = "" })
	return { says = said, level = scene, number = model.level, page = "levels" }
end
