-- The fit-weapon tool: makes a Weapon of a model or a picture the game has,
-- or fits one again. It measures what is there, so the hand closes on the
-- handle, the tip points ahead and the sharp side leads, with nothing to set
-- by hand. Every number it finds is an ordinary field to change after.
local Common = require("./common")
local Armoury = require("./armoury")
local Fitting = require("./fitting")
local Core = Common.Core

local given = Common.given

-- One of the game's assets by its id or its name.
local function shown_as(named: string)
	local all = Fitting.shown()
	if all[named] then
		return all[named]
	end
	for _, one in all do
		if string.lower(one.name) == string.lower(named) then
			return one
		end
	end
	error(`The game has no model or picture called {named}. Bring it in from the Assets tab first.`, 0)
end

function run(input)
	local args, handed = input.arguments or {}, input.handed or {}
	local style = given(args.style)
	if style and style ~= "own" and not Core.STYLES[style] then
		error(`There is no style called {style}. Pick {Common.list_of(Core.STYLE_ORDER, "or")}.`, 0)
	end
	local item = if type(handed.item) == "table" then handed.item else {}
	local asset = given(args.model) or (if item.kind ~= "data" then given(item.id) else nil)
	local deep = Common.outline().deep

	local weapon = nil
	local meant = Armoury.meant(input)
	if meant then
		weapon = Armoury.need(meant)
	elseif not asset then
		weapon = Armoury.need(nil)
	end
	if not asset then
		asset = given(if deep then weapon.values.model else weapon.values.picture)
		if not asset then
			error(`{weapon.name} has no {if deep then "model" else "picture"} yet. Name one of the game's to fit.`, 0)
		end
	end
	local one = shown_as(asset)
	if deep ~= (one.model == true) then
		error(if deep
			then `{one.name} isn't a model, and a 3D game's fighter holds a model.`
			else `{one.name} isn't a picture, and a flat game's fighter holds a picture.`, 0)
	end

	-- A new one is named after what it is shown with.
	local name = given(args.name)
	if not weapon then
		local had = {}
		for _, other in Armoury.all() do
			had[string.lower(other.name)] = other
		end
		name = Armoury.free_name(name or one.name, had)
		style = style or Fitting.style_of(name .. " " .. one.name)
	else
		style = style or weapon.values.style
	end

	studio.show_progress({ done = 0.2, words = `Measuring {one.name}` })
	local values, long, sure = Fitting.fit(one.id, style, deep, args.other_end == true)
	values[if deep then "model" else "picture"] = one.id
	values.style = style
	if weapon and given(weapon.values.shape) and one.id ~= weapon.values.model and one.id ~= weapon.values.picture then
		-- It isn't the forge's any more, so nothing reshapes it by mistake.
		values.shape = ""
	end
	local made = studio.edit_data_assets({
		edits = { if weapon then { asset = weapon.id, name = name or weapon.name, values = values } else { kind = Armoury.KIND, name = name, values = values } },
	})
	local id = made.assets[1]
	local to = given(args.to)
	local first
	if to then
		local f = Common.fighter(to)
		studio.apply_game_edits({ edits = Armoury.hand_over(f, id), reason = `Give {f.name} {name or weapon.name}` })
		first = `{name or weapon.name} fits the hand now, and {f.name} holds it.`
	else
		first = if weapon then `{name or weapon.name} fits the hand now.` else `Made {name} from {one.name}, fitted to the hand.`
	end
	local more = `It is {Core.plain(math.floor(long * 100 + 0.5) / 100)} m long in the hand`
		.. (if values.size ~= 1 then `, drawn at {Core.plain(values.size)} times its own size` else "")
		.. (if style == "own" then "." else `, and fights like {string.lower(Core.STYLES[style].label)}.`)
		.. (if sure or args.other_end then "" else " Which end is the tip was a guess: if it is held by the wrong end, fit it again with other_end.")
	Common.show(Common.PANEL, Common.said({ weapon = id }, "forged", if sure or args.other_end then "success" else "warning", first, more))
	return { weapon = id, name = name or weapon.name, fitted = values, long = long, sure = sure, says = `{first} {more}` }
end
