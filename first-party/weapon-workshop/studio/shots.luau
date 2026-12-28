-- What a shot looks like: the flash at the muzzle, the streak or the dart that
-- flies, the case thrown out and the mark left behind. Each is a plain template
-- object among the weapon models, in the weapon's style, so a maker can recolour
-- it or put a model of their own on it. Weapons of one style share them. A flash
-- is a model the workshop draws; one the Studio has no time for glows as a plain
-- round one.

local common = require("./common")
local game = require("./game")
local shapes = require("./shapes")

local shots = {}

-- How each kind of weapon shows its shots: the pieces it has, and how big its
-- flash is beside a rifle's. A weapon with a `flies` fires copies of it, at the
-- weapon's own shot speed.
local KINDS = {
	pistol = { flash = "flash", tracer = "streak", case = "case", impact = "mark", size = 0.8 },
	compact = { flash = "flash", tracer = "streak", case = "case", impact = "mark", size = 0.85 },
	rifle = { flash = "flash", tracer = "streak", case = "case", impact = "mark", size = 1 },
	marksman = { flash = "flash", tracer = "streak", case = "case", impact = "mark", size = 1.4 },
	shotgun = { flash = "flash", tracer = "streak", case = "shell", impact = "mark", size = 1.5 },
	launcher = { flash = "flash", flies = "round", impact = "scorch", size = 1.8 },
	ray = { flash = "glow", flies = "bolt_of_light", impact = "ember", size = 1 },
	foam = { flash = "puff", flies = "dart", size = 1 },
	crossbow = { flies = "bolt", impact = "stuck_bolt" },
}

-- A lamp for as long as a flash shows.
local function lit(settings, colour: string, brightness: number)
	settings.light = "point"
	settings.light_colour = colour
	settings.intensity = brightness
	settings.range = 6
	return settings
end

-- The brass a spent case is made of, one material for every style.
local BRASS = "shot_brass"
local BRASS_LOOK = { name = "Case brass", colour = "#eeae46", metalness = 0.15, roughness = 0.35 }

-- The shape and size of a case `wide` across and `long`, standing up: it tumbles
-- end over end as it flies.
local function cased(soft: string, wide: number, long: number)
	if soft == "box" then
		return { shape = "box", scale = { wide, long, wide } }
	end
	return { shape = "capsule", scale = { wide, long / 2, wide } }
end

-- Every piece: its name and how it is built in a style, with `shape` for the
-- numbers of one that is drawn. All face forward along -z, and a mark lies flat
-- with its top facing out of what it is on.
local PIECES = {
	flash = {
		name = "Muzzle flash",
		shape = function(style)
			return shapes.flash(style)
		end,
		build = function(style, soft)
			local wide = if style.id == "field" then 0.05 else 0.1
			return lit({
				shape = soft, scale = { wide, wide, wide * 2 + 0.2 }, colour = "#fff1c9", glow_strength = 55, glow_colour = "#ffa63d",
			}, "#ffb866", 90)
		end,
	},
	glow = {
		name = "Muzzle glow",
		shape = function(style)
			return shapes.flash(style, true)
		end,
		build = function(style, soft)
			return lit({ shape = soft, scale = { 0.1, 0.1, 0.16 }, colour = "#ffffff", glow_strength = 35, glow_colour = style.glow }, style.glow, 60)
		end,
	},
	puff = {
		name = "Muzzle puff",
		build = function(_, soft)
			return { shape = soft, scale = { 0.09, 0.09, 0.12 }, colour = "#f4f7fbb0" }
		end,
	},
	streak = {
		name = "Shot streak",
		build = function(style)
			local wide = if style.id == "field" or style.id == "sci_fi" then 0.012 else 0.03
			return { shape = "box", scale = { wide, wide, 1.4 }, colour = "#fff1c9", glow_strength = 30, glow_colour = "#ffcf7a" }
		end,
	},
	case = {
		name = "Spent case",
		build = function(style, soft)
			local wide = if style.id == "field" or style.id == "sci_fi" then 0.007 else 0.011
			local settings = cased(soft, wide, wide * 4)
			settings.material = BRASS
			return settings
		end,
	},
	shell = {
		name = "Spent shell",
		build = function(style, soft)
			local wide = if style.id == "field" or style.id == "sci_fi" then 0.014 else 0.017
			local settings = cased(soft, wide, wide * 3)
			settings.colour = "#b9402f"
			return settings
		end,
	},
	mark = {
		name = "Shot mark",
		build = function(_, soft)
			return { shape = soft, scale = { 0.055, 0.006, 0.055 }, colour = "#22201e" }
		end,
	},
	scorch = {
		name = "Scorch mark",
		build = function(_, soft)
			return { shape = soft, scale = { 1.1, 0.012, 1.1 }, colour = "#24211f" }
		end,
	},
	ember = {
		name = "Ember mark",
		build = function(style, soft)
			return { shape = soft, scale = { 0.09, 0.008, 0.09 }, colour = "#2a2d35", glow_strength = 0.35, glow_colour = style.glow }
		end,
	},
	stuck_bolt = {
		name = "Stuck bolt",
		build = function(style)
			return { shape = "box", scale = { 0.014, 0.3, 0.014 }, colour = style.second }
		end,
	},
	round = {
		name = "Launcher round",
		falls = 0.6,
		build = function(style, soft)
			return { shape = soft, scale = { 0.075, 0.075, 0.17 }, colour = style.main }
		end,
	},
	bolt_of_light = {
		name = "Bolt of light",
		falls = 0,
		build = function(style, soft)
			return { shape = soft, scale = { 0.045, 0.045, 0.6 }, colour = "#ffffff", glow_strength = 30, glow_colour = style.glow }
		end,
	},
	dart = {
		name = "Foam dart",
		falls = 0.35,
		build = function(style, soft)
			return { shape = soft, scale = { 0.04, 0.04, 0.14 }, colour = style.main }
		end,
	},
	bolt = {
		name = "Bolt",
		falls = 0.5,
		build = function(style)
			return { shape = "box", scale = { 0.014, 0.014, 0.42 }, colour = style.second }
		end,
	},
}

-- The settings of a built-in shape that a model takes the place of.
local ROUND = { "shape", "scale", "colour", "glow_strength", "glow_colour" }

-- The object that draws `piece` in `style`, made when the game has none.
-- `draw` is `shots.give`'s.
local function object_for(edits, taken, piece: string, style, draw): string
	local id = `shot_{piece}_{style.id}`
	if game.object(id) or taken[id] then
		return id
	end
	taken[id] = true
	local made = PIECES[piece]
	local settings = made.build(style, if style.id == "pixel" then "box" else "sphere")
	settings.template = true
	local asset = made.shape and `shot-{string.gsub(piece, "_", "-")}-{string.gsub(style.id, "_", "-")}`
	local drawn = asset and draw(edits, asset, made.name, made.shape(style))
	if drawn then
		for _, name in ROUND do
			settings[name] = nil
		end
	end
	if made.falls then
		settings.body = "dynamic"
		settings.sensor = true
		settings.gravity_scale = made.falls
	end
	if settings.material == BRASS and not taken[BRASS] and not game.has_material(BRASS) then
		taken[BRASS] = true
		table.insert(edits, { edit = "set_material", material = BRASS, definition = BRASS_LOOK })
	end
	common.join(edits, common.create({ id = id, name = made.name, parent = common.models(edits, taken), settings = settings }))
	if drawn then
		table.insert(edits, { edit = "bind_asset", object = id, slot = "model", asset = asset })
	end
	if made.falls then
		common.join(edits, common.behave({ id = id, behaviours = {} }, "projectile", "fly", { lifetime = 5 }))
	end
	return id
end

--- Gives the `weapon` settings of a new weapon of `kind` its shots' looks, in
--- the style `style_id`, adding the objects they need to `edits`. One that
--- says how its shots look keeps them, and `fired` is false for one whose
--- way of firing is settled. `draw(edits, asset, name, layout)` draws a shape
--- as the model `asset` and says whether it could. Gives how big its flash is,
--- or nil for none.
function shots.give(settings, kind: string, style_id: string, edits, taken, fired: boolean, draw): number?
	local how = KINDS[kind]
	if not how then
		return nil
	end
	for _, name in { "flash", "tracer", "case", "impact", "object" } do
		if (settings[name] or "") ~= "" then
			return nil
		end
	end
	local style = shapes.style(style_id)
	for _, name in { "flash", "tracer", "case", "impact" } do
		if how[name] then
			settings[name] = object_for(edits, taken, how[name], style, draw)
		end
	end
	if how.flies and fired then
		settings.kind = "projectile"
		settings.object = object_for(edits, taken, how.flies, style, draw)
	elseif how.flies then
		-- It keeps landing its shots at once, and what would fly is only drawn.
		settings.tracer = object_for(edits, taken, how.flies, style, draw)
		settings.tracer_speed = 120
	end
	if how.impact then
		settings.impact_lasts = 20
		settings.marks_kept = 40
	end
	if how.flash then
		settings.flash_size = how.size
	end
	return how.flash and how.size
end

return shots
