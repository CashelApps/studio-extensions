-- The make-weapon tool: the forge. It shapes one of ten kinds of weapon from
-- whatever is chosen of it, draws it, and makes it a Weapon in the Assets
-- tab. Named for a Weapon the forge made before, it changes only what is
-- asked and draws it again. One change, which one Undo takes back. The form
-- beside an open Weapon and the sliders in its view run it too.
local Common = require("./common")
local Forge = require("./forge")
local Armoury = require("./armoury")
local Core = Common.Core

local given = Common.given

-- What the streak behind a glowing blade is: its glow, and nearly solid.
local PLAIN_STREAK = "#80bdff00"
local function streak_of(chosen): string
	return if chosen and chosen.glow ~= "none" then chosen.glow .. "d0" else PLAIN_STREAK
end

-- The same number, for all a file may have rounded it.
local function same(a, b): boolean
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 0.0051
end

local FIGHTS = { "power", "pace", "reach", "knock" }

function run(input)
	-- A form sends "" for whatever was left alone.
	local args = {}
	for key, value in input.arguments or {} do
		if value ~= "" then
			args[key] = value
		end
	end
	local only = given(args.only)
	if only then
		-- One slider or colour of the view. The rest of what it sends says how
		-- the Weapon is, and none of it was asked for.
		if args[only] == nil then
			error(`Give {only} a value to change it to.`, 0)
		end
		args = { form = true, weapon = args.weapon, [only] = args[only] }
	end
	if args.style and args.style ~= "own" and not Core.STYLES[args.style] then
		error(`There is no style called {args.style}. Pick {Common.list_of(Core.STYLE_ORDER, "or")}.`, 0)
	end
	local moves = given(args.moves)
	if moves then
		local _, problems = Core.read(moves)
		if problems[1] and problems[1].tone ~= "yellow" then
			error("These moves don't read yet. " .. problems[1].words, 0)
		end
	end

	-- WHICH: one named or open, one of the same name, or a new one.
	local had, all = {}, Armoury.all()
	for _, one in all do
		had[string.lower(one.name)] = one
	end
	local name = given(args.name)
	local meant = Armoury.meant(input)
	meant = if meant then Armoury.need(meant) else nil
	local weapon = if args.another then nil else meant or (name and had[string.lower(name)])
	-- What it was shaped like: its own shape, or for another one that of the
	-- Weapon it is like.
	local like = weapon or meant
	local before = like and Forge.read(like.values.shape)
	-- What the hand holds, and whether it is something the forge didn't draw.
	local outline = Common.outline()
	local deep = outline.deep
	local main = if deep then "model" else "picture"
	local shows = weapon and given(weapon.values[main])
	local own_model = weapon
		and (shows and not (before and Armoury.drew(weapon, main)) or not before and (given(weapon.values.model) or given(weapon.values.picture)))
	if args.read then
		if weapon == nil or before == nil then
			error(`{if weapon then weapon.name else "This"} has no shape of the forge's to read. Choose one here and press Draw it to have it drawn.`, 0)
		end
		Armoury.show_shape(weapon.id, before)
		return { weapon = weapon.id, shape = weapon.values.shape, says = `The form shows how {weapon.name} is shaped: {Forge.words(before)}.` }
	elseif own_model and (only or not args.kind and not args.form) then
		error(
			`{weapon.name} has a {main} of its own, which the forge didn't make or somebody changed since. Name a kind to draw a new one in its place, or change it in its own viewer.`,
			0
		)
	end
	if args.form then
		-- What the form showed: this Weapon, or, on one nobody has read into
		-- it yet, the plain sword every form starts as.
		local shown = if like and (only or Armoury.shape_shown(like.id)) then before else nil
		args = Forge.touched(args, shown or Forge.choose({}))
	end
	local chosen = Forge.choose(args, before)
	local kind = Forge.kind(chosen.kind)
	if weapon then
		name = name or weapon.name
	else
		name = Armoury.free_name(name or like and like.name or kind.name, had)
	end

	local to = given(args.to)
	local holder = to and Common.fighter(to)

	-- DRAWN AS: over what the forge drew for it before, unless another Weapon
	-- shows that too. Whatever somebody brought in stays in the game as it is,
	-- and so does a picture they chose for a 3D one's lists.
	local ids, taken = {}, {}
	for part, ending in { model = "", picture = if deep then "-picture" else "" } do
		local old = weapon and given(weapon.values[part])
		local ours = old and Armoury.drew(weapon, part)
		local shared = false
		for _, other in all do
			shared = shared or old and other.id ~= weapon.id and other.values[part] == old
		end
		if part == main or part == "picture" and (ours or not old) then
			ids[part] = if ours and not shared then old else Armoury.free_id(name .. ending, taken)
		end
	end
	studio.show_progress({ done = 0.1, words = `Drawing {name}` })
	local edits, values = Armoury.forge(chosen, name, deep, ids)
	local kept = false
	if weapon and before and not own_model then
		if before.kind == chosen.kind then
			kept = Armoury.keep_moved(weapon, values, deep)
		elseif deep then
			values.size = weapon.values.size
		end
	end

	-- HOW IT FIGHTS: what its shape comes to, unless somebody set it by hand.
	local fights, fought = Forge.fights(chosen), weapon and before and Forge.fights(before)
	for _, key in FIGHTS do
		if tonumber(args[key]) then
			values[key] = tonumber(args[key])
		elseif not weapon or not fought or same(weapon.values[key], fought[key]) then
			values[key] = fights[key]
		end
	end
	if args.style then
		values.style = args.style
	elseif not weapon or not before or before.kind ~= chosen.kind then
		values.style = kind.style
	end
	if moves then
		values.moves = moves
	end
	if not weapon or weapon.values.streak == streak_of(before) then
		values.streak = streak_of(chosen)
	end

	studio.apply_game_edits({ edits = edits, reason = if weapon then `Reshape {name}` else `Make {name}` })
	local made = studio.edit_data_assets({
		edits = { if weapon then { asset = weapon.id, name = name, values = values } else { kind = Armoury.KIND, name = name, values = values } },
	})
	local id = made.assets[1]
	if holder then
		studio.apply_game_edits({ edits = Armoury.hand_over(holder, id), reason = `Give {holder.name} {name}` })
	end
	Armoury.show_shape(id, chosen)

	-- WHAT TO SAY.
	local now = if weapon then table.clone(weapon.values) else { moves = "", power = 1, pace = 1, reach = 1, knock = 1 }
	for key, value in values do
		now[key] = value
	end
	local row = Armoury.row({ id = id, name = name, values = now })
	local first = `{if weapon then "Reshaped" else "Made"} {name}, {if kind.id == "axe" then "an" elseif kind.id == "claws" then "a pair of" else "a"} {string.lower(kind.name)}{if holder then `, and {holder.name} holds it` else ""}.`
	local more = `{Armoury.words(row)}. It is made of: {(string.gsub(values.shape, "_", " "))}.{if kept then " The grip or the edge you moved is still moved." else ""}`
	Common.show(Common.PANEL, Common.said({ weapon = id }, "forged", "success", first, more))
	return { weapon = id, name = name, model = values.model, picture = now.picture, shape = values.shape, row = row, says = `{first} {more}` }
end
