-- Puts the battle's screens in the game: army strength, a map of the
-- field, cards for the player's regiments, orders, signs over regiments and
-- how it ended. They replace themselves and leave the rest of the HUD be.
local Army = require("./army")
local Say = require("./say")
local Scene = require("./scene")
local Screens = require("./screens")
local Window = require("./window")

function run(input)
	local a = input.arguments or {}
	local model = Army.read()
	Army.need_battle(model)
	if a.remove == true then
		local edits = {}
		if not Screens.take(edits) then
			return { says = "The game's HUD has none of the battle's screens." }
		end
		Army.apply(edits, "Take the battle's screens out")
		Say.show({ banner_status = "success", banner_title = "Took the battle's screens out of the HUD.", banner_more = "" })
		return { says = "Took the battle's screens out of the HUD." }
	end
	if #model.regiments == 0 then
		error("The battle has no regiments to show. Set one up first.", 0)
	end
	local look = Window.one_of(a.look, Screens.LOOKS, "a look for the screens")
	local edits = {}
	Army.take_parts(model)
	Army.set_battle(model, {}, edits)
	if #model.commanders > 0 then
		Scene.controls(edits, model.three_d, false)
	end
	local changed, had, style = Screens.put(model, look, { map = a.show_map, signs = a.show_signs, pace = a.show_pace, begin = a.show_begin }, edits)
	local title = string.gsub(style, "_", "-")
	if #edits == 0 or not changed then
		return { says = `The battle's screens are already there, in the {title} look.` }
	end
	Army.apply(edits, if had then "Change the battle's screens" else "Put the battle's screens in")
	local words = if had then `Changed the battle's screens to the {title} look.` else `Put the battle's screens in the HUD, in the {title} look.`
	local why = Screens.wordless()
	if why then
		words ..= ` {why}`
	end
	Window.show(model, "success", words, if #model.commanders == 0 then "Nobody commands an army, so they show the battle without orders to give." else "Press Play to see them.", {
		battle = (model.battle :: any).object,
	})
	return { says = words }
end
