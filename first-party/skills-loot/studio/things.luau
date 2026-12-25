-- What the book needs in the game: the looks every ability shares, the
-- objects its items and effects are, the state that keeps it all, and what
-- a hero carries. Everything made here is the game's own from then on: it
-- is made once, when it is missing, and never made over.
local Rules = require("game/rules")
local game = require("./game")
local util = require("./util")

local Things = {}

-- What the plugin's own parts are called in a game.
Things.LEVELS = "cashel.skills_loot.levels"
Things.ABILITIES = "cashel.skills_loot.abilities"
Things.TREASURE = "cashel.skills_loot.treasure"
Things.STRIKE = "cashel.skills_loot.strike"
Things.LOOK = "cashel.skills_loot.look"
Things.DROP = "cashel.skills_loot.drop"

---------------------------------------------------------------- making objects

-- Makes an object, `{ id, name, set, does, keeps, holds }`: its settings by
-- key, its behaviours as `{ id, kind, settings }`, the state it carries and
-- the objects inside it. `parent` is an edit's parent.
local function make(edits, node, parent)
	table.insert(edits, { edit = "create_object", object = node.id, name = node.name, parent = parent })
	for _, key in util.keys(node.set) do
		table.insert(edits, {
			edit = "set_setting",
			target = { on = "object", object = node.id, key = key },
			value = node.set[key],
		})
	end
	for _, does in node.does or {} do
		Things.give_behaviour(edits, node.id, does[1], does[2], does[3])
	end
	for _, component in node.keeps or {} do
		table.insert(edits, { edit = "attach_state", object = node.id, component = component })
	end
	for _, child in node.holds or {} do
		make(edits, child, { object = node.id })
	end
end
Things.make = make

--- Gives an object a behaviour with these settings.
function Things.give_behaviour(edits, object, id, kind, settings)
	table.insert(edits, { edit = "attach_behaviour", object = object, behaviour = id, kind = kind })
	if settings and next(settings) ~= nil then
		table.insert(edits, { edit = "configure_behaviour", object = object, behaviour = id, settings = settings })
	end
end

-- A home for what is only ever copied, and the state objects, so the
-- game's list of objects stays tidy.
Things.HOME = "rpg-things"

--------------------------------------------------------------------- shapes

-- A small model as a few plain parts, `{ shape, x, y, wide, high, deep,
-- colour, wears, turn }`, that reads the same flat and in 3D. The person
-- or the assistant puts a picture or a model in its place.
local STEEL, GOLD, GLOSS = "rpg-steel", "rpg-gold", "rpg-gloss"

local function sword(colour)
	return {
		{ "box", 0, 0.14, 0.085, 0.52, 0.022, colour or "#d3dae2", STEEL },
		{ "box", 0, 0.42, 0.06, 0.06, 0.022, colour or "#d3dae2", STEEL, 45 },
		{ "box", 0, -0.13, 0.27, 0.05, 0.06, "#d2a24a", GOLD },
		{ "box", 0, -0.24, 0.05, 0.18, 0.05, "#5a3a26" },
		{ "sphere", 0, -0.35, 0.08, 0.08, 0.08, "#d2a24a", GOLD },
	}
end

local MODELS = {
	sword = sword,
	axe = function(colour)
		return {
			{ "box", 0, -0.05, 0.05, 0.72, 0.05, "#6b4528" },
			{ "box", 0.12, 0.2, 0.2, 0.2, 0.04, colour or "#c3cbd3", STEEL },
			{ "box", 0.21, 0.2, 0.05, 0.3, 0.03, "#e4e9ee", STEEL },
			{ "sphere", 0, -0.42, 0.075, 0.075, 0.075, "#d2a24a", GOLD },
		}
	end,
	hammer = function(colour)
		return {
			{ "box", 0, -0.08, 0.055, 0.66, 0.055, "#6b4528" },
			{ "box", 0, 0.27, 0.38, 0.2, 0.2, colour or "#9aa4ad", STEEL },
			{ "box", 0, 0.27, 0.1, 0.23, 0.23, "#d2a24a", GOLD },
		}
	end,
	bow = function(colour)
		local wood = colour or "#8a5a33"
		return {
			{ "box", 0.13, 0, 0.05, 0.24, 0.05, "#5a3a26" },
			{ "box", 0.085, 0.2, 0.045, 0.22, 0.04, wood, nil, 25 },
			{ "box", 0.085, -0.2, 0.045, 0.22, 0.04, wood, nil, -25 },
			{ "box", -0.02, 0.36, 0.035, 0.17, 0.035, wood, nil, 40 },
			{ "box", -0.02, -0.36, 0.035, 0.17, 0.035, wood, nil, -40 },
			{ "box", -0.075, 0, 0.012, 0.84, 0.012, "#efe6d2" },
		}
	end,
	staff = function(colour)
		return {
			{ "box", 0, -0.1, 0.05, 0.86, 0.05, "#7a5636" },
			{ "box", 0, 0.32, 0.12, 0.04, 0.07, "#d2a24a", GOLD },
			{ "sphere", 0, 0.42, 0.17, 0.17, 0.17, colour or "#6fb7ff", GLOSS },
		}
	end,
	gun = function(colour)
		return {
			{ "box", 0.05, 0.08, 0.5, 0.13, 0.08, colour or "#4a525c", STEEL },
			{ "box", 0.36, 0.09, 0.16, 0.06, 0.05, "#23282e", STEEL },
			{ "box", -0.12, -0.08, 0.1, 0.24, 0.07, "#23282e", nil, -12 },
			{ "box", 0.02, 0.17, 0.2, 0.04, 0.05, "#7fe8ff", GLOSS },
		}
	end,
	head = function(colour)
		return {
			{ "sphere", 0, 0.03, 0.44, 0.4, 0.44, colour or "#8a5f3c" },
			{ "box", 0, -0.09, 0.48, 0.07, 0.48, "#5f3f27" },
			{ "sphere", 0, 0.22, 0.07, 0.07, 0.07, "#d2a24a", GOLD },
		}
	end,
	chest = function(colour)
		return {
			{ "box", 0, 0, 0.4, 0.5, 0.2, colour or "#9aa6b2", STEEL },
			{ "box", -0.27, 0.13, 0.16, 0.2, 0.18, colour or "#9aa6b2", STEEL, 20 },
			{ "box", 0.27, 0.13, 0.16, 0.2, 0.18, colour or "#9aa6b2", STEEL, -20 },
			{ "box", 0, -0.19, 0.42, 0.07, 0.22, "#5f3f27" },
			{ "box", 0, -0.19, 0.08, 0.08, 0.24, "#d2a24a", GOLD },
		}
	end,
	hand = function(colour)
		local hide = colour or "#7a5033"
		return {
			{ "box", 0, -0.12, 0.26, 0.18, 0.16, "#5f3f27" },
			{ "box", 0, 0.05, 0.24, 0.2, 0.14, hide },
			{ "box", -0.08, 0.2, 0.06, 0.14, 0.1, hide },
			{ "box", 0, 0.22, 0.06, 0.16, 0.1, hide },
			{ "box", 0.08, 0.2, 0.06, 0.14, 0.1, hide },
			{ "box", 0.16, 0.06, 0.06, 0.14, 0.1, hide, nil, -30 },
		}
	end,
	feet = function(colour)
		local hide = colour or "#7a5033"
		return {
			{ "box", -0.13, 0.05, 0.15, 0.32, 0.17, hide },
			{ "box", -0.09, -0.15, 0.24, 0.12, 0.17, "#4a3020" },
			{ "box", 0.15, 0.05, 0.15, 0.32, 0.17, hide },
			{ "box", 0.19, -0.15, 0.24, 0.12, 0.17, "#4a3020" },
		}
	end,
	ring = function(colour)
		local band = {}
		for i = 0, 9 do
			local angle = i / 10 * math.pi * 2
			table.insert(band, { "sphere", math.cos(angle) * 0.15, math.sin(angle) * 0.15 - 0.04, 0.095, 0.095, 0.075, "#e2e6ea", STEEL })
		end
		table.insert(band, { "box", 0, 0.17, 0.12, 0.12, 0.1, colour or "#6fb7ff", GLOSS, 45 })
		return band
	end,
	potion = function(colour)
		return {
			{ "sphere", 0, -0.06, 0.32, 0.32, 0.32, colour or "#d9433f", GLOSS },
			{ "box", 0, 0.13, 0.1, 0.13, 0.1, "#dfeaf0", GLOSS },
			{ "box", 0, 0.22, 0.12, 0.06, 0.12, "#8a5a33" },
			{ "sphere", -0.07, 0.01, 0.07, 0.09, 0.05, "#ffffff", GLOSS },
		}
	end,
	coin = function(colour)
		return {
			{ "sphere", 0, 0, 0.3, 0.3, 0.06, colour or "#f0b73e", GOLD },
			{ "sphere", 0, 0, 0.2, 0.2, 0.085, "#ffd975", GOLD },
		}
	end,
	key = function(colour)
		local metal = colour or "#d2a24a"
		local out = {}
		for i = 0, 7 do
			local angle = i / 8 * math.pi * 2
			table.insert(out, { "sphere", math.cos(angle) * 0.1, math.sin(angle) * 0.1 + 0.16, 0.075, 0.075, 0.06, metal, GOLD })
		end
		table.insert(out, { "box", 0, -0.09, 0.06, 0.32, 0.05, metal, GOLD })
		table.insert(out, { "box", 0.07, -0.21, 0.1, 0.05, 0.05, metal, GOLD })
		table.insert(out, { "box", 0.06, -0.12, 0.08, 0.05, 0.05, metal, GOLD })
		return out
	end,
	gem = function(colour)
		return {
			{ "box", 0, 0, 0.26, 0.26, 0.2, colour or "#8d6bff", GLOSS, 45 },
			{ "box", 0, 0, 0.15, 0.15, 0.24, "#ffffff", GLOSS, 45 },
		}
	end,
	can = function(colour)
		local tin = colour or "#6fa8c8"
		return {
			{ "box", 0, -0.06, 0.3, 0.32, 0.26, tin, STEEL },
			{ "box", 0, 0.11, 0.33, 0.04, 0.29, "#e4e9ee", STEEL },
			{ "box", 0.25, 0.03, 0.06, 0.34, 0.06, tin, STEEL, -48 },
			{ "box", 0.38, 0.16, 0.14, 0.05, 0.12, "#e4e9ee", STEEL, 42 },
			{ "box", -0.2, 0, 0.04, 0.24, 0.05, "#8a5a33" },
			{ "box", -0.07, 0.22, 0.26, 0.04, 0.05, "#8a5a33", nil, 18 },
		}
	end,
	rod = function(colour)
		return {
			{ "box", 0.02, 0.02, 0.035, 0.86, 0.035, colour or "#a5713f", nil, -28 },
			{ "box", -0.17, -0.32, 0.06, 0.2, 0.06, "#4a3020", nil, -28 },
			{ "sphere", -0.05, -0.2, 0.13, 0.13, 0.08, "#cfd6de", STEEL },
			{ "box", 0.23, 0.12, 0.012, 0.52, 0.012, "#efe6d2" },
			{ "sphere", 0.23, -0.17, 0.1, 0.1, 0.1, "#e0463f", GLOSS },
		}
	end,
	fish = function(colour)
		local scales = colour or "#7fb4c8"
		return {
			{ "box", -0.24, 0, 0.17, 0.17, 0.04, scales, GLOSS, 45 },
			{ "box", 0.02, 0.12, 0.14, 0.1, 0.03, scales, GLOSS, 20 },
			{ "sphere", 0.04, 0, 0.46, 0.25, 0.14, scales, GLOSS },
			{ "sphere", 0.05, -0.05, 0.38, 0.12, 0.15, "#f3ead8", GLOSS },
			{ "sphere", 0.19, 0.04, 0.05, 0.05, 0.16, "#23282e" },
		}
	end,
	pie = function(colour)
		return {
			{ "box", 0, -0.11, 0.4, 0.12, 0.4, "#c9904e" },
			{ "sphere", 0, -0.02, 0.44, 0.18, 0.44, "#e2ad66" },
			{ "sphere", 0, 0.04, 0.3, 0.12, 0.3, colour or "#a8486a", GLOSS },
			{ "box", 0, 0.08, 0.34, 0.05, 0.05, "#e2ad66", nil, 0 },
		}
	end,
	sprout = function(colour)
		local leaf = colour or "#6fc36a"
		return {
			{ "box", 0, -0.2, 0.24, 0.2, 0.24, "#b5673f" },
			{ "box", 0, -0.09, 0.28, 0.06, 0.28, "#c97a4e" },
			{ "box", 0, 0.05, 0.035, 0.26, 0.035, "#4f8f4a" },
			{ "sphere", -0.09, 0.15, 0.2, 0.1, 0.1, leaf, nil, -28 },
			{ "sphere", 0.09, 0.2, 0.2, 0.1, 0.1, leaf, nil, 28 },
		}
	end,
	turret = function(colour)
		return {
			{ "box", 0, -0.38, 0.62, 0.12, 0.62, "#2b3138", STEEL },
			{ "box", 0, -0.18, 0.2, 0.3, 0.2, "#59636e", STEEL },
			{ "box", 0, 0.12, 0.44, 0.32, 0.42, colour or "#4a525c", STEEL },
			{ "box", 0.32, 0.14, 0.4, 0.08, 0.1, "#23282e", STEEL },
			{ "sphere", 0, 0.32, 0.14, 0.14, 0.14, "#7fe8ff", GLOSS },
		}
	end,
	box = function(colour)
		return {
			{ "box", 0, 0, 0.36, 0.3, 0.3, colour or "#8a5a33" },
			{ "box", 0, 0, 0.08, 0.32, 0.32, "#d2a24a", GOLD },
		}
	end,
}
Things.MODELS = MODELS

-- Words in an item's id or name, and the model each means.
local WORDS = {
	{ "sword", { "sword", "blade", "sabre", "saber", "dagger", "knife", "katana", "rapier", "spear", "breaker" } },
	{ "axe", { "axe", "cleaver", "scythe" } },
	{ "hammer", { "hammer", "mace", "maul", "club" } },
	{ "bow", { "bow", "sling" } },
	{ "rod", { "fishing" } },
	{ "can", { "watering", "bucket" } },
	{ "staff", { "staff", "wand", "rod", "sceptre", "scepter", "orb" } },
	{ "gun", { "gun", "rifle", "pistol", "blaster", "launcher", "cannon", "shotgun", "laser" } },
	{ "head", { "helmet", "helm", "cap", "hat", "hood", "crown", "visor", "mask" } },
	{ "chest", { "shirt", "armour", "armor", "vest", "robe", "plate", "jacket", "coat", "suit", "tunic" } },
	{ "hand", { "glove", "gauntlet", "mitt" } },
	{ "feet", { "boot", "shoe", "sandal", "greaves" } },
	{ "ring", { "ring", "amulet", "necklace", "charm", "pendant", "band" } },
	{ "potion", { "potion", "elixir", "flask", "tonic", "medkit", "stim", "juice", "vial", "honey" } },
	{ "pie", { "pie", "bread", "cake", "loaf", "stew", "cheese" } },
	{ "fish", { "fish", "trout", "salmon", "carp" } },
	{ "sprout", { "seed", "sprout", "herb", "flower", "sapling" } },
	{ "key", { "key", "keycard" } },
	{ "coin", { "coin", "gold", "credit", "money", "cash", "token" } },
	{ "gem", { "gem", "crystal", "shard", "ruby", "emerald", "sapphire", "core", "star" } },
}
local BY_KIND = { weapon = "sword", head = "head", chest = "chest", body = "chest", hand = "hand", hands = "hand", feet = "feet", ring = "ring", neck = "ring", potion = "potion", key = "key", coin = "coin" }

--- Which model suits an item, by the words in its id and name, else by its
--- kind.
function Things.model_for(item): string
	local words = string.lower(item.id .. " " .. (item.name or ""))
	for _, row in WORDS do
		for _, word in row[2] do
			-- Whole words only, so `spring` is no ring.
			if string.find(" " .. string.gsub(words, "[^%a]", " ") .. " ", "%A" .. word .. "e?s?%A") then
				return row[1]
			end
		end
	end
	return BY_KIND[item.kind or ""] or "box"
end

local COLOURS = { red = "#d9433f", blue = "#3f7fe0", green = "#4fb35a", gold = "#f0b73e", purple = "#9a5be0", white = "#e8ecf0", black = "#33363c", yellow = "#f2cf4a", orange = "#f08a3a" }

-- The parts of a model as objects inside `of`.
local function parts_of(of: string, model: string, colour: string?, flat: boolean, layer: number?)
	local out = {}
	for i, part in MODELS[model](colour) do
		local shape, x, y, wide, high, deep, paint, wears, turn = table.unpack(part, 1, 9)
		local set
		if flat then
			set = {
				shape = if shape == "sphere" then "ball" else "box",
				position = { x, y },
				size = { wide, high },
				colour = paint,
				layer = (layer or 4) + (if i > #MODELS[model](colour) // 2 then 1 else 0),
				body = "none",
			}
			if turn then
				set.rotation = turn
			end
		else
			set = {
				shape = shape,
				position = { x, y, 0 },
				scale = { wide, high, deep },
				colour = paint,
				body = "none",
			}
			if wears then
				set.material = wears
				if wears == GLOSS then
					set.material_tint = paint
				end
			end
			if turn then
				set.rotation = { 0, 0, turn }
			end
		end
		table.insert(out, { id = `{of}-part-{i}`, name = `Part {i}`, set = set })
	end
	return out
end
Things.parts_of = parts_of

------------------------------------------------------------ items and effects

-- What each kind of item is used as, in the engine's own words.
local USED = { weapon = "weapon", tool = "tool", potion = "medicine", food = "food", coin = "material" }

-- The settings an item type needs to keep a piece's own numbers.
local function numbers()
	local out = {}
	for i, name in Rules.NUMBERS do
		out[`number_{i}`] = name
	end
	return out
end

--- The object of one of the book's items, as the start tool makes it.
--- `how` may give it a `model`, a `colour`, and what using one does:
--- `health`, `restores` and `restores_by`, `gives` (an effect), `stack`.
function Things.item(item, how, flat: boolean)
	how = how or {}
	local colour = how.colour
	if not colour then
		for word, shade in COLOURS do
			if string.find(" " .. string.gsub(string.lower(item.id), "[^%a]", " ") .. " ", ` {word} `, 1, true) then
				colour = shade
			end
		end
	end
	local gear = item.gear ~= false
	local settings = {
		use = how.use or USED[item.kind or ""] or (if gear then "clothing" else "material"),
		stack = how.stack or (if gear then 1 elseif item.kind == "coin" then 9999 else 20),
		weight = how.weight or (if gear then 1 else 0.1),
	}
	if gear then
		settings = util.with(settings, numbers())
		if util.given(item.kind) then
			settings.worn_on = item.kind
		end
	end
	for _, key in { "health", "restores", "restores_by", "gives" } do
		if how[key] ~= nil then
			settings[key] = how[key]
		end
	end
	-- A template is only ever in play as a copy, and each copy brings the
	-- parts it is drawn with.
	local set = if flat
		then { template = true, sensor = true, body = "fixed", size = { 0.7, 0.7 }, visible = false }
		else { template = true, sensor = true, body = "static", collider = "sphere", collider_size = { 1, 1, 1 } }
	return {
		id = item.id,
		name = util.given(item.name) or item.id,
		set = set,
		does = { { "item", "item", settings }, { "drop", Things.DROP, nil } },
		holds = parts_of(item.id, how.model or Things.model_for(item), colour, flat),
	}
end

--- The object of a lasting effect an ability gives. `how` is its settings:
--- `lasts`, `stat` and `a_second`, `scales` and `by`, `damage_type`.
function Things.effect(id: string, name: string, how)
	return {
		id = id,
		name = name,
		set = { visible = false },
		does = { { "effect", "effect", how or { lasts = 6 } } },
	}
end

--- The object an ability summons, before `Things.hero` makes a fighter of
--- it. `how` gives its `model` and `colour`.
function Things.helper(id: string, how, flat: boolean)
	return {
		id = id,
		name = how.name or id,
		set = if flat
			then { template = true, body = "fixed", size = { 0.9, 0.9 }, visible = false }
			else { template = true, body = "static", collider = "box", collider_size = { 0.6, 0.9, 0.6 } },
		holds = parts_of(id, how.model or "box", how.colour, flat, 5),
	}
end

---------------------------------------------------------------- shared looks

--- The game's own objects every ability shows itself with, as the start
--- tool makes them: each a template anyone may restyle.
function Things.looks(flat: boolean)
	if flat then
		return {
			{ id = "rpg-ring", name = "Ring", set = { template = true, shape = "ball", size = { 1, 1 }, colour = "#ffffff", layer = 1, body = "none" }, does = { { "look", Things.LOOK } } },
			{ id = "rpg-area", name = "Struck ground", set = { template = true, shape = "ball", size = { 1, 1 }, colour = "#ffffff", layer = 1, body = "none" }, does = { { "strike", Things.STRIKE } } },
			{ id = "rpg-flash", name = "Flash", set = { template = true, shape = "ball", size = { 1, 1 }, colour = "#ffffff", layer = 8, body = "none", particle_emitter = "rpg-sparks", light = "point", light_colour = "#ffd9a0", range = 4, intensity = 0.7 }, does = { { "look", Things.LOOK } } },
			{ id = "rpg-fall", name = "What comes down", set = { template = true, shape = "ball", size = { 1, 1 }, colour = "#ffffff", layer = 8, body = "none", particle_emitter = "rpg-trail", light = "point", light_colour = "#ffd9a0", range = 4, intensity = 0.7 }, does = { { "look", Things.LOOK } } },
			{ id = "rpg-line", name = "Bolt", set = { template = true, shape = "box", size = { 1, 0.14 }, colour = "#ffffff", layer = 8, body = "none" }, does = { { "look", Things.LOOK } } },
			{ id = "rpg-beam", name = "Beam over a rare drop", set = { template = true, shape = "ball", size = { 1.5, 1.5 }, colour = "#ffffff40", layer = 0, body = "none", particle_emitter = "rpg-motes" }, does = { { "look", Things.LOOK } } },
			{ id = "rpg-shot", name = "Shot", set = { template = true, shape = "ball", size = { 0.36, 0.36 }, colour = "#ffffff", layer = 7, body = "none", particle_emitter = "rpg-trail", light = "point", light_colour = "#ffd9a0", range = 3, intensity = 0.6 }, does = { { "strike", Things.STRIKE } } },
		}
	end
	return {
		-- They are light, so nothing is in their shadow.
		{ id = "rpg-ring", name = "Ring", set = { template = true, shape = "plane", material = "rpg-ring", body = "none", cast_shadow = false }, does = { { "look", Things.LOOK } } },
		{ id = "rpg-area", name = "Struck ground", set = { template = true, shape = "plane", material = "rpg-ring", body = "none", cast_shadow = false }, does = { { "strike", Things.STRIKE } } },
		{ id = "rpg-flash", name = "Flash", set = { template = true, shape = "sphere", material = "rpg-glow", body = "none", cast_shadow = false, particle_emitter = "rpg-sparks" }, does = { { "look", Things.LOOK } } },
		{ id = "rpg-fall", name = "What comes down", set = { template = true, shape = "sphere", material = "rpg-glow", body = "none", cast_shadow = false, particle_emitter = "rpg-trail" }, does = { { "look", Things.LOOK } } },
		{ id = "rpg-line", name = "Bolt", set = { template = true, shape = "box", material = "rpg-glow", scale = { 1, 0.08, 0.08 }, body = "none", cast_shadow = false }, does = { { "look", Things.LOOK } } },
		{ id = "rpg-beam", name = "Beam over a rare drop", set = { template = true, shape = "capsule", material = "rpg-beam", scale = { 0.5, 2.4, 0.5 }, body = "none", cast_shadow = false, particle_emitter = "rpg-motes" }, does = { { "look", Things.LOOK } } },
		{ id = "rpg-shot", name = "Shot", set = { template = true, shape = "sphere", material = "rpg-glow", scale = { 0.4, 0.4, 0.4 }, body = "none", cast_shadow = false, particle_emitter = "rpg-trail" }, does = { { "strike", Things.STRIKE } } },
	}
end

-- What the looks are drawn with. `shaders` are the ids the game gave the
-- plugin's three shaders when it took them.
function Things.materials(flat: boolean, shaders)
	if flat then
		return {}
	end
	return {
		-- Bare metal is black where there is nothing bright to mirror, so what
		-- drops in a cave glows a little: far too faint to see by day.
		["rpg-steel"] = { name = "Steel", colour = "#cfd6deff", metalness = 0.75, roughness = 0.34, emissive = "#8fa0b4ff", emissive_nits = 0.3 },
		["rpg-gold"] = { name = "Gold", colour = "#e6b04aff", metalness = 0.75, roughness = 0.3, emissive = "#e09a2cff", emissive_nits = 0.9 },
		["rpg-gloss"] = { name = "Glass and gems", colour = "#ffffffff", roughness = 0.12, clearcoat = 0.6 },
		["rpg-ring"] = { name = "Ring on the ground", colour = "#ffffff80", type = "basic", shader = shaders.ring, uniforms = { tint = { 1, 0.6, 0.25 }, progress = 0.5, form = { 0, 1 } }, double_sided = true },
		["rpg-glow"] = { name = "Ability light", colour = "#ffffff80", type = "basic", shader = shaders.glow, uniforms = { tint = { 1, 0.75, 0.4 }, progress = 0 } },
		["rpg-beam"] = { name = "Beam over a rare drop", colour = "#ffffff80", type = "basic", shader = shaders.beam, uniforms = { tint = { 1, 0.65, 0.25 } } },
	}
end

Things.EMITTERS = {
	["rpg-sparks"] = {
		name = "Sparks as an ability strikes",
		rate = 0,
		burst_count = 14,
		burst_interval = 0,
		duration = 0.1,
		lifetime = { 0.25, 0.55 },
		speed = { 2, 5 },
		spread_angle = { 180, 180 },
		acceleration = { 0, -5, 0 },
		drag = 2,
		shape = "sphere",
		size = { { 0, 0.14 }, { 1, 0 } },
		transparency = { { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } },
		colour = { { 0, "#fff3d0ff" }, { 1, "#ffb35aff" } },
		light_emission = 1,
		light_influence = 0,
		brightness = 3,
	},
	["rpg-trail"] = {
		name = "Sparks behind a shot",
		rate = 36,
		lifetime = { 0.18, 0.4 },
		speed = { 0, 0.5 },
		spread_angle = { 180, 180 },
		drag = 1,
		shape = "sphere",
		size = { { 0, 0.2 }, { 1, 0 } },
		transparency = { { 0, 0.35 }, { 1, 1 } },
		colour = { { 0, "#ffeccaff" }, { 1, "#ffa95aff" } },
		light_emission = 1,
		light_influence = 0,
		brightness = 2,
	},
	["rpg-motes"] = {
		name = "Motes over a rare drop",
		rate = 7,
		lifetime = { 1, 1.8 },
		speed = { 0.4, 0.9 },
		spread_angle = { 12, 12 },
		acceleration = { 0, 0.4, 0 },
		shape = "disc",
		size = { { 0, 0 }, { 0.2, 0.07 }, { 1, 0 } },
		transparency = { { 0, 0.2 }, { 1, 1 } },
		colour = "#fff2ceff",
		light_emission = 1,
		light_influence = 0,
		brightness = 2.5,
	},
}

---------------------------------------------------------------------- state

local function whole(label, least, most, start)
	return { label = label, kind = { kind = "int", min = least, max = most }, default = { int = start or 0 } }
end

local MANY = 1000000000
local function three(label)
	return { label = label, kind = { kind = "vector3", min = -MANY, max = MANY, step = 0.001 }, default = { vector3 = { 0, 0, 0 } } }
end

--- The state that shows hits and names drops, for the HUD.
function Things.boards()
	local hits = { next = whole("Last shown", 0, 64) }
	for n = 1, 16 do
		hits[`at_{n}`] = three(`Where number {n} is`)
		hits[`hit_{n}`] = three(`Number {n}: when, how much, whose`)
	end
	for n = 1, 6 do
		hits[`foe_{n}`] = three(`Bar {n}: whose, when, how full`)
	end
	local labels = { next = whole("Last shown", 0, 64) }
	for n = 1, 12 do
		labels[`drop_{n}`] = three(`Label {n}: what, how rare, when`)
	end
	return {
		rpg_hits = { label = "Hits to show", fields = hits },
		rpg_labels = { label = "Drops to name", fields = labels },
	}
end

--- What kind of number a hero's stat is.
Things.STAT_KIND = { kind = "number", min = -1000000, max = 1000000, step = 0.01 }

--- A hero's stats, one number for each of the book's.
function Things.stats_state(B)
	local fields = {}
	for _, stat in B.stats do
		fields[stat.id] = {
			label = if stat.name ~= "" then stat.name else stat.id,
			kind = Things.STAT_KIND,
			default = { number = math.clamp(if stat.steps then 0 else stat.start, -1000000, 1000000) },
		}
	end
	return { label = "Stats", fields = fields }
end

--------------------------------------------------------------------- heroes

-- How many of each kind a hero wears.
local WEARS = { ring = 2 }
-- Head to toe, as a character screen lists them.
local ORDER = { "head", "neck", "chest", "body", "hand", "hands", "weapon", "tool", "shield", "legs", "feet", "ring" }

--- The worn slots the book's gear asks for, `weapon, head, chest`.
function Things.worn(B): { string }
	local kinds = {}
	for _, item in B.items do
		if item.gear and item.kind ~= "" then
			kinds[item.kind] = true
		end
	end
	local out = {}
	local function add(kind)
		for _ = 1, WEARS[kind] or 1 do
			table.insert(out, kind)
		end
		kinds[kind] = nil
	end
	for _, kind in ORDER do
		if kinds[kind] then
			add(kind)
		end
	end
	for _, kind in util.keys(kinds) do
		add(kind)
	end
	return out
end

-- A slot kind list as the pack's `worn` setting has it, with what is
-- missing from it added.
local function with_worn(has: string?, wants: { string }): (string, boolean)
	local out, left = {}, {}
	for word in string.gmatch(has or "", "[%w_]+") do
		table.insert(out, word)
		left[word] = (left[word] or 0) + 1
	end
	local grew = false
	for _, kind in wants do
		if (left[kind] or 0) > 0 then
			left[kind] -= 1
		else
			table.insert(out, kind)
			grew = true
		end
	end
	return table.concat(out, ", "), grew
end

-- A behaviour's id on an object that nothing there has yet.
local function free_id(object, wanted: string): string
	local id, n = wanted, 2
	while object.behaviours[id] do
		id = `{wanted}_{n}`
		n += 1
	end
	return id
end

--- Gives an object everything a hero has and it lacks. `how`: `class`,
--- `level`, `varies`, `tough`, `fierce`, `slots`, `aims`, `by_itself`, `sees`, `every`,
--- `clips`, `saves`, `abilities` (false for
--- none), `pack` (false for none), `health` (its most, with no stat for
--- it). Answers what it gave, in words.
function Things.hero(edits, B, object, how): { string }
	local said = {}
	local function has(kind)
		return game.behaviour_of(object, kind)
	end
	-- What is given is noted on the object too, so whatever reads it later
	-- in the same run sees it as it will be.
	local function give(id, kind, settings, words)
		id = free_id(object, id)
		Things.give_behaviour(edits, object.id, id, kind, settings)
		object.behaviours[id] = { kind = kind, settings = settings or {} }
		if words then
			table.insert(said, words)
		end
	end
	local function change(id, settings)
		local has, new = object.behaviours[id].settings, {}
		for key, value in settings do
			if has[key] ~= value then
				new[key] = value
			end
		end
		if next(new) ~= nil then
			table.insert(edits, { edit = "configure_behaviour", object = object.id, behaviour = id, settings = new })
			object.behaviours[id].settings = util.with(has, new)
		end
	end
	-- The settings `how` says out of `keys`. One already there keeps what
	-- the person set; a new one begins with what `how.first` says.
	local function settings_of(keys, new: boolean)
		local out = {}
		for _, key in keys do
			if how[key] ~= nil then
				out[key] = how[key]
			elseif new and how.first and how.first[key] ~= nil then
				out[key] = how.first[key]
			end
		end
		return out
	end
	if not has("health") and (how.health or not Rules.peaceful(B)) then
		give("health", "health", { most = how.health or 100, safe_time = if object.player then 0.3 else 0 }, "health")
	end
	if not has("status") then
		give("status", "status", nil, nil)
	end
	-- The bars its stats and abilities use, each under its own name.
	if how.bars ~= false then
		for _, bar in Rules.bars(B) do
			local there = false
			for _, one in object.behaviours do
				if one.kind == "stat" and one.settings.name == bar then
					there = true
				end
			end
			if not there then
				give(string.gsub(bar, "[^%w_]", "_"), "stat", { name = bar, most = 100, start = 100, rises = 1, rises_after = 0 }, `{if string.find(bar, "^[aeiouAEIOU]") then "an" else "a"} {bar} bar`)
			end
		end
	end
	if how.pack ~= false then
		local id, pack = has("pack")
		local wants = Things.worn(B)
		if not id then
			local worn = with_worn(nil, wants)
			give("pack", "pack", { slots = 24, worn = worn, picks_up = "on_touch" }, "a pack with worn slots")
		else
			local worn, grew = with_worn(pack.settings.worn, wants)
			if grew then
				change(id, { worn = worn })
				table.insert(said, "worn slots")
			end
		end
	end
	local levels = has(Things.LEVELS)
	local settings = settings_of({ "class", "level", "varies", "tough", "fierce", "saves" }, not levels)
	if levels then
		change(levels, settings)
	else
		give("levels", Things.LEVELS, settings, "levels")
	end
	if how.abilities ~= false then
		local abilities = has(Things.ABILITIES)
		local casts = settings_of({ "slots", "aims", "by_itself", "sees", "every", "clips" }, not abilities)
		if abilities then
			change(abilities, casts)
		else
			give("abilities", Things.ABILITIES, casts, "abilities")
		end
	end
	Things.keep_stats(edits, B, object)
	return said
end

--- Has a hero keep its stats where the game's scripts read them, once the
--- book has a stat to keep.
function Things.keep_stats(edits, B, object)
	if not object.state.stats and (#B.stats > 0 or game.declares("stats")) then
		table.insert(edits, { edit = "attach_state", object = object.id, component = "stats" })
		object.state.stats = true
	end
end

return Things
