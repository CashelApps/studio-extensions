-- What every Toon Looks tool shares: the looks, how a game is read, and
-- the edits that put a look on or take it off. Nothing here names one
-- game: it reads each game's own materials, shapes, world and cameras.
local shaders = require("studio/shaders")

local looks = {}

-- The pack's shaders in a game, by part: the names the Studio gives this
-- plugin's game parts, so taking the parts by hand gives the same files.
looks.SHADER = {
	cel = "cashel-toon_looks-cel",
	ink = "cashel-toon_looks-ink",
	steps = "cashel-toon_looks-steps",
	halftone = "cashel-toon_looks-halftone",
	hatch = "cashel-toon_looks-hatch",
}

-- A built-in shape's own paint is a game material named for its colour.
looks.PAINT = "toon_looks_paint_"

-- A builder's material can have any id, including the prefix above.
-- Only detach or delete a paint with the exact identity we gave it.
local function our_paint(id, material)
	if type(id) ~= "string" or not material or material.shader ~= looks.SHADER.cel then
		return false
	end
	local colour = string.match(id, "^" .. looks.PAINT .. "(%x%x%x%x%x%xff)$")
	return colour ~= nil and material.type == "toon"
		and material.name == "Toon paint #" .. string.sub(colour, 1, 6)
		and type(material.colour) == "string" and string.lower(material.colour) == "#" .. colour
end

-- The panel that holds the look's values.
looks.PANEL = "looks"

-- The most screen effects one world or camera draws on every player's
-- device: the starting numbers, which a browser keeps, so the look is
-- the same for everyone (a Mac or PC graphics chip draws more).
local MOST_EFFECTS = 4
-- The most shapes one press paints, and the most paints it makes, so a
-- huge game's change stays one the Studio checks quickly.
local MOST_PAINTED = 4000
local MOST_PAINTS = 96
-- A world's outline_thickness is a share of half the screen's height, so
-- one pixel at 1080p is 1/540 of it.
local OUTLINE_PIXELS = 540

-- The shade light never reaches, in linear colour: how dark and what hue.
local SHADES = {
	cool = { 0.42, 0.40, 0.62 },
	warm = { 0.62, 0.43, 0.38 },
	neutral = { 0.46, 0.46, 0.48 },
	deep = { 0.22, 0.20, 0.32 },
}

-- The ink's colour, for the lines and the outlines.
local INKS = {
	plum = { "#2a2233ff", { 0.16, 0.13, 0.20 } },
	black = { "#050508ff", { 0.02, 0.02, 0.03 } },
	brown = { "#4a3528ff", { 0.29, 0.21, 0.16 } },
	graphite = { "#2e2c33ff", { 0.18, 0.17, 0.20 } },
	navy = { "#1c2440ff", { 0.11, 0.14, 0.25 } },
}

-- Each look, every value set. `custom` takes the panel's.
looks.PRESETS = {
	anime = {
		bands = 2, softness = 0.04, shade = "cool", rim = 0.35, shine = 0.4,
		ink = true, ink_width = 1, ink_strength = 0.9, ink_colour = "plum", ink_fade = 60, creases = 0.4,
		steps = false, levels = 4, saturation = 1.1, extra = "none",
		outline = true, outline_width = 2,
	},
	cartoon = {
		bands = 3, softness = 0.06, shade = "warm", rim = 0.15, shine = 0.5,
		ink = true, ink_width = 2, ink_strength = 1, ink_colour = "black", ink_fade = 120, creases = 1,
		steps = true, levels = 5, saturation = 1.2, extra = "none",
		outline = true, outline_width = 4,
	},
	comic = {
		bands = 2, softness = 0.02, shade = "deep", rim = 0, shine = 0.6,
		ink = true, ink_width = 2.5, ink_strength = 1, ink_colour = "black", ink_fade = 120, creases = 1,
		steps = true, levels = 3, saturation = 1.35, extra = "halftone",
		outline = true, outline_width = 5,
	},
	storybook = {
		bands = 4, softness = 0.35, shade = "warm", rim = 0.2, shine = 0,
		ink = true, ink_width = 1, ink_strength = 0.5, ink_colour = "brown", ink_fade = 50, creases = 0.3,
		steps = true, levels = 6, saturation = 1.05, extra = "none",
		outline = true, outline_width = 2,
	},
	sketch = {
		bands = 3, softness = 0.1, shade = "neutral", rim = 0, shine = 0.2,
		ink = true, ink_width = 1.5, ink_strength = 0.85, ink_colour = "graphite", ink_fade = 90, creases = 0.8,
		steps = false, levels = 4, saturation = 1, extra = "hatching",
		outline = false, outline_width = 2,
	},
	clay = {
		bands = 5, softness = 0.6, shade = "warm", rim = 0.3, shine = 0.15,
		ink = false, ink_width = 1, ink_strength = 0.8, ink_colour = "plum", ink_fade = 80, creases = 0.5,
		steps = false, levels = 6, saturation = 1.05, extra = "none",
		outline = false, outline_width = 2,
	},
}

looks.NAMES = {
	anime = "Anime",
	cartoon = "Bold cartoon",
	comic = "Comic book",
	storybook = "Storybook",
	sketch = "Pencil sketch",
	clay = "Soft clay",
}

-- Each number's range, as the panel's sliders hold it.
local RANGES = {
	bands = { 2, 6 },
	softness = { 0, 1 },
	rim = { 0, 1 },
	shine = { 0, 1 },
	ink_width = { 0.5, 4 },
	ink_strength = { 0, 1 },
	ink_fade = { 10, 400 },
	creases = { 0, 1 },
	levels = { 2, 8 },
	saturation = { 0.5, 2 },
	outline_width = { 1, 10 },
}
local CHOICES = {
	shade = SHADES,
	ink_colour = INKS,
	extra = { none = true, halftone = true, hatching = true },
}
local SWITCHES = { "ink", "steps", "outline" }

-- The look a press asks for: a preset's values, or the panel's own
-- (`custom`), each held to its range. Missing values take the cartoon's.
function looks.settle(arguments)
	local preset = arguments.preset or "custom"
	if preset ~= "custom" and not looks.PRESETS[preset] then
		error("Toon Looks has no look called " .. tostring(preset) .. ": pick anime, cartoon, comic, storybook, sketch, clay or custom.", 0)
	end
	local base = looks.PRESETS[preset] or looks.PRESETS.cartoon
	local given = if preset == "custom" then arguments else {}
	local out = {}
	for key, range in RANGES do
		local value = tonumber(given[key]) or base[key]
		out[key] = math.clamp(value, range[1], range[2])
	end
	-- Bands and colour steps are whole numbers.
	out.bands = math.floor(out.bands + 0.5)
	out.levels = math.floor(out.levels + 0.5)
	for key, choices in CHOICES do
		local value = given[key]
		out[key] = if type(value) == "string" and choices[value] then value else base[key]
	end
	for _, key in SWITCHES do
		local value = given[key]
		out[key] = if type(value) == "boolean" then value else base[key]
	end
	return out, preset
end

-- A number as GLSL writes it.
local function float(n)
	return string.format("%.4f", n)
end

-- A shader's source with its uniforms' starting values set to `values`,
-- since a screen effect keeps the defaults its source writes.
local function baked(source, values)
	for name, value in values do
		local text = if type(value) == "table"
			then string.format("vec3(%s, %s, %s)", float(value[1]), float(value[2]), float(value[3]))
			else float(value)
		local count
		source, count = string.gsub(
			source,
			"(uniform%s+%a+%d?%s+" .. name .. "%s*=%s*)[^;]+;",
			function(head)
				return head .. text .. ";"
			end
		)
		if count ~= 1 then
			error("Toon Looks couldn't set " .. name .. " in its own shader.", 0)
		end
	end
	return source
end

-- The uniforms a material wearing the cel shader takes.
function looks.cel_uniforms(values)
	return {
		bands = values.bands,
		softness = values.softness,
		shade = SHADES[values.shade],
		rim = values.rim,
		shine = values.shine,
	}
end

-- The screen effects a look draws, in the order they draw, with their
-- sources.
local function effects_of(values)
	local out = {}
	if values.steps then
		table.insert(out, {
			part = "steps",
			source = baked(shaders.steps, {
				levels = values.levels,
				softness = values.softness,
				saturation = values.saturation,
			}),
		})
	end
	if values.extra == "halftone" then
		table.insert(out, { part = "halftone", source = shaders.halftone })
	elseif values.extra == "hatching" then
		table.insert(out, { part = "hatch", source = shaders.hatch })
	end
	if values.ink then
		table.insert(out, {
			part = "ink",
			source = baked(shaders.ink, {
				width = values.ink_width,
				strength = values.ink_strength,
				ink = INKS[values.ink_colour][2],
				fade = values.ink_fade,
				creases = values.creases,
			}),
		})
	end
	return out
end

-- A reserved name alone doesn't make a file ours. Match the complete
-- bundled text or the text baked with settings from recent presses.
-- Undo rewinds game files independently of the plugin's store.
local HISTORY = 8
local function previous_looks()
	local kept = studio.read_store({ key = "recent-looks" })
	return if type(kept) == "table" then kept else {}
end

function looks.save_settings(values)
	local recent = { values }
	for i, entry in previous_looks() do
		if type(i) == "number" and i >= 1 and i < HISTORY and type(entry) == "table" then
			table.insert(recent, (looks.settle(entry)))
		end
	end
	studio.write_store({ key = "recent-looks", value = recent })
end

local function source_text(source)
	return (string.gsub(string.gsub(source, "\r\n", "\n"), "\n$", ""))
end

local function check_shaders(read)
	local known = {}
	for part, source in shaders do
		known[part] = { [source_text(source)] = true }
	end
	local function remember(values)
		for _, effect in effects_of(values) do
			known[effect.part][source_text(effect.source)] = true
		end
	end
	for _, preset in looks.PRESETS do
		remember(preset)
	end
	for i, last in previous_looks() do
		if type(i) == "number" and i >= 1 and i <= HISTORY and type(last) == "table" then
			remember(looks.settle(last))
		end
	end
	local function preserve(path)
		error("Toon Looks left " .. path .. " unchanged. Save the custom shader under a different name, update its references and free this name before trying again.", 0)
	end
	for part, shader in looks.SHADER do
		local wgsl = "shaders/" .. shader .. ".wgsl"
		if read.shaders[wgsl] then
			preserve(wgsl)
		end
		local path = "shaders/" .. shader .. ".glsl"
		if read.shaders[path] then
			local page = studio.read_game_file({ path = path, limit = 400 })
			if not page or not page.content or page.next_offset or not known[part][source_text(page.content)] then
				preserve(path)
			end
		end
	end
end

-- Whether an id is one of the pack's shaders.
local function ours(id)
	for _, shader in looks.SHADER do
		if shader == id then
			return true
		end
	end
	return false
end

-- A screen effect list's ids, trimmed.
local function split(list)
	local out = {}
	if type(list) ~= "string" then
		return out
	end
	for id in string.gmatch(list, "[^,]+") do
		id = string.match(id, "^%s*(.-)%s*$")
		if id ~= "" then
			table.insert(out, id)
		end
	end
	return out
end

-- Whether a built-in shape can wear the pack's paint without changing
-- anything else about it: a solid shape with no material, model or
-- ground of its own, that no script of its own recolours.
local function paintable(node)
	local shape = node.shape
	if type(shape) ~= "string" or shape == "none" then
		return false
	end
	if node.material ~= nil or node.material_slots ~= nil or node.script ~= nil then
		return false
	end
	if type(node.bind) == "table" and next(node.bind) ~= nil then
		return false
	end
	for _, ground in { "min_height", "max_height", "decoration", "ground_cover" } do
		if node[ground] ~= nil then
			return false
		end
	end
	local colour = if type(node.colour) == "string" then string.lower(node.colour) else "#ffffffff"
	if not string.match(colour, "^#%x%x%x%x%x%x%x%x$") then
		return false
	end
	-- See-through shapes keep their own plain look.
	if string.sub(colour, 8, 9) ~= "ff" then
		return false
	end
	return true, colour
end

-- What the game holds that a look touches: its space, its materials, its
-- shaders, its worlds and cameras with screen effects, its shapes and
-- what already wears the pack's paint.
function looks.read_game()
	local game = studio.read_game_json({ path = "game.json" })
	local files = {}
	for _, file in studio.list_game_files({}).files or {} do
		files[file.path] = true
	end
	local read = {
		space = game.space,
		materials = game.materials or {},
		shaders = files,
		worlds = {},
		viewers = {},
		shapes = {},
		painted = {},
		stuck = {},
		scripted = 0,
	}
	local function look_at(nodes)
		for _, node in nodes do
			if node.world == true then
				table.insert(read.worlds, node)
			elseif type(node.screen_effect) == "string" and node.screen_effect ~= "" then
				table.insert(read.viewers, node)
			end
			local wears = nil
			if our_paint(node.material, read.materials[node.material]) then
				wears = node.material
				table.insert(read.painted, node)
			end
			-- A painted shape is read as it would be without the paint, so
			-- one recoloured since gets the paint of its new colour.
			local bare = node
			if wears then
				bare = table.clone(node)
				bare.material = nil
			end
			local can, colour = paintable(bare)
			if can then
				table.insert(read.shapes, { id = node.id, colour = colour, wears = wears })
			elseif wears then
				-- Given a script, a bind, ground or a see-through colour
				-- since it was painted: it goes back to its plain look.
				table.insert(read.stuck, node)
			elseif node.script ~= nil and type(node.shape) == "string" and node.shape ~= "none" and node.material == nil then
				read.scripted += 1
			end
		end
	end
	for _, scene in game.scenes or {} do
		local file = "scenes/" .. scene .. ".json"
		if files[file] then
			look_at(studio.read_game_json({ path = file, flat = true }))
		end
	end
	return read
end

-- The keys a toon material ignores (the Studio's own list of which kind
-- reads which key): a material turning toon leaves them off, and gets
-- them back when the look comes off.
local TOON_IGNORES = {
	"metalness", "roughness", "metallic_roughness_map", "matcap", "specular", "shininess",
	"shade_colour_factor", "shading_shift_factor", "shading_toony_factor", "gi_equalization_factor",
	"parametric_rim_colour_factor", "parametric_rim_fresnel_power_factor", "parametric_rim_lift_factor",
	"rim_lighting_mix_factor", "matcap_factor", "clearcoat", "clearcoat_roughness",
	"specular_intensity", "specular_colour", "sheen", "sheen_colour", "sheen_roughness",
	"anisotropy", "anisotropy_rotation", "anisotropy_map",
	"clearcoat_map", "clearcoat_roughness_map", "clearcoat_normal_map", "clearcoat_normal_scale",
	"iridescence", "iridescence_ior", "iridescence_thickness_range",
	"iridescence_map", "iridescence_thickness_map",
	"subsurface", "subsurface_colour", "subsurface_radius",
}

-- The values game.json writes for every material, whether set or not: a
-- kept key at its default needs no keeping.
local DEFAULTS = { metalness = 0, roughness = 0.8 }

-- What the store keeps of the materials, spread over a few keys, since one
-- key holds at most 16 KB and a plugin's store 64 KB a game.
local MATERIAL_KEYS = { "materials-1", "materials-2", "materials-3" }
local KEY_BYTES = 14000
local MOST_ENTRY_BYTES = 1000

-- About how many bytes `value` takes as JSON, never fewer: a string's
-- bytes and quotes, with room for every character JSON escapes; a
-- number's digits with room for a ".0"; a table's braces, keys, colons
-- and commas.
local function size(value)
	local kind = type(value)
	if kind == "string" then
		local _, escaped = string.gsub(value, '[%c"\\]', "")
		return #value + 2 + escaped * 5
	elseif kind == "number" then
		return #tostring(value) + 2
	elseif kind == "table" then
		local bytes = 2
		for k, v in value do
			bytes += size(if type(k) == "string" then k else tostring(k)) + size(v) + 2
		end
		return bytes
	end
	return 5
end

-- What a material turning toon must keep to go back as it was: its kind
-- when not standard, and the keys the toon kind ignores. Nil when it needs
-- nothing kept.
local function remembered(material)
	local entry, keys = {}, {}
	if material.type ~= nil and material.type ~= "standard" then
		entry.type = material.type
	end
	for _, key in TOON_IGNORES do
		local value = material[key]
		if value ~= nil and value ~= DEFAULTS[key] then
			keys[key] = value
		end
	end
	if next(keys) ~= nil then
		entry.keys = keys
	end
	return if next(entry) == nil then nil else entry
end

local outlines_of, same_outlines

-- Whether the game wears any of the pack: a material or paint wearing the
-- cel shader, or one of the pack's shaders.
function looks.wears(read)
	for _, material in read.materials do
		if material.shader == looks.SHADER.cel then
			return true
		end
	end
	for _, shader in looks.SHADER do
		if read.shaders["shaders/" .. shader .. ".glsl"] then
			return true
		end
	end
	-- Outlines alone need no shaders. An Undo may leave a stale record,
	-- so count only a change still visible on the same world.
	local previous = studio.read_store({ key = "outlines" }) or {}
	for _, world in read.worlds do
		local entry = previous[world.id]
		if entry and same_outlines(outlines_of(world), entry.now) and not same_outlines(entry.was, entry.now) then
			return true
		end
	end
	return false
end

-- What the store kept for the look the game wears. A game that wears
-- none starts afresh, so what an Undo left in the store is never used.
local function kept_for(read)
	local kept = { materials = {}, outlines = {} }
	if not looks.wears(read) then
		return kept
	end
	for _, key in MATERIAL_KEYS do
		for id, entry in studio.read_store({ key = key }) or {} do
			kept.materials[id] = entry
		end
	end
	kept.outlines = studio.read_store({ key = "outlines" }) or {}
	return kept
end

-- Whether a game material can turn toon: a lit or plain one with no
-- shader, screen or see-through colour of its own.
local function convertible(material)
	local kind = material.type or "standard"
	if kind ~= "standard" and kind ~= "lambert" and kind ~= "phong" and kind ~= "toon" then
		return false
	end
	if material.shader ~= nil or material.screen ~= nil or material.uniforms ~= nil then
		return false
	end
	local colour = type(material.colour) == "string" and string.lower(material.colour) or ""
	return string.sub(colour, 8, 9) == "ff" or #colour == 7
end

local function setting(object, key, value)
	local edit = { edit = "set_setting", target = { on = "object", object = object, key = key } }
	if value ~= nil then
		edit.value = value
	end
	return edit
end

-- Copies a decoded table one level down, so an edit never shares it.
local function copy(t)
	local out = {}
	for k, v in t do
		out[k] = v
	end
	return out
end

-- A world's outlines, with false for a key it doesn't set.
function outlines_of(world)
	return {
		outline = if world.outline == nil then false else world.outline,
		outline_thickness = world.outline_thickness or false,
		outline_colour = if type(world.outline_colour) == "string" then string.lower(world.outline_colour) else false,
	}
end

-- Whether two worlds' outlines draw the same.
function same_outlines(a, b)
	local function near(x, y)
		if type(x) == "number" and type(y) == "number" then
			return math.abs(x - y) < 1e-6
		end
		return x == y
	end
	return a.outline == b.outline
		and near(a.outline_thickness, b.outline_thickness)
		and (if type(a.outline_colour) == "string" then string.lower(a.outline_colour) else a.outline_colour)
			== (if type(b.outline_colour) == "string" then string.lower(b.outline_colour) else b.outline_colour)
end

-- The edits that set a world's outlines to `to`.
local function outlines_back(edits, id, to)
	table.insert(edits, setting(id, "outline", if to.outline == false then nil else { bool = to.outline }))
	table.insert(edits, setting(id, "outline_thickness", if to.outline_thickness == false then nil else { number = to.outline_thickness }))
	table.insert(edits, setting(id, "outline_colour", if to.outline_colour == false then nil else { colour = to.outline_colour }))
end

-- A screen effect list without the pack's own.
local function own_effects(list)
	local own = {}
	for _, id in split(list) do
		if not ours(id) then
			table.insert(own, id)
		end
	end
	return own
end

-- The edits that put a look on the game `read`, with what the store
-- keeps so it can come off, and what to tell the person.
function looks.put_on(read, values)
	check_shaders(read)
	local edits = {}
	local notes = {}
	local was = kept_for(read)
	local kept = { materials = {}, outlines = {} }
	local kept_bytes = 0
	local unremembered = 0
	local uniforms = looks.cel_uniforms(values)
	local cel = looks.SHADER.cel

	-- The game's own materials turn toon, keeping their colours and
	-- pictures; those already toon by this pack take the new values.
	local turned, left = 0, {}
	-- Reserve space for the original values of materials already wearing
	-- the look. An earlier id added later must never evict their backups.
	local ids = {}
	for id in read.materials do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local first = read.materials[a].shader == cel
		local second = read.materials[b].shader == cel
		if first ~= second then
			return first
		end
		return a < b
	end)
	for _, id in ids do
		local material = read.materials[id]
		if our_paint(id, material) then
			-- The pack's own paints are made below, for the shapes that wear them.
			continue
		elseif string.sub(id, 1, #looks.PAINT) == looks.PAINT and material.shader ~= cel then
			table.insert(left, (material.name or id) .. " (your own paint)")
			continue
		elseif material.shader == cel or convertible(material) then
			-- What it needs to go back as it was: what the store kept when
			-- it already wears the look, or what it is now.
			local entry = if material.shader == cel then was.materials[id] else remembered(material)
			local bytes = if entry == nil then 0 else size(id) + size(entry)
			-- Each key closes with less than one entry's room left, so
			-- this much always fits across the keys.
			if bytes > MOST_ENTRY_BYTES or kept_bytes + bytes > (KEY_BYTES - MOST_ENTRY_BYTES) * #MATERIAL_KEYS then
				-- Past what the store can keep to take it off again.
				unremembered += 1
				continue
			end
			kept.materials[id] = entry
			kept_bytes += bytes
			local definition = copy(material)
			for _, key in TOON_IGNORES do
				definition[key] = nil
			end
			definition.type = "toon"
			definition.shader = cel
			definition.uniforms = uniforms
			table.insert(edits, { edit = "set_material", material = id, definition = definition })
			turned += 1
		elseif material.shader ~= nil and not ours(material.shader) then
			table.insert(left, (material.name or id) .. " (its own shader)")
		elseif material.type == "mtoon" or material.type == "matcap" or material.type == "basic" then
			table.insert(left, (material.name or id) .. " (" .. material.type .. ")")
		elseif material.screen ~= nil then
			table.insert(left, (material.name or id) .. " (shows a screen)")
		elseif material.uniforms == nil then
			table.insert(left, (material.name or id) .. " (see-through)")
		end
	end

	-- Built-in shapes wear one paint for each colour, so alike shapes
	-- still draw together. A paint no shape wears any more goes.
	local used, paints, painted, unpainted, conflicts = {}, 0, 0, 0, 0
	for _, shape in read.shapes do
		local paint = looks.PAINT .. string.sub(shape.colour, 2)
		local existing = read.materials[paint]
		if existing and not our_paint(paint, existing) then
			conflicts += 1
			if shape.wears then
				table.insert(edits, setting(shape.id, "material", nil))
			end
		elseif painted >= MOST_PAINTED or (not used[paint] and paints >= MOST_PAINTS) then
			unpainted += 1
			if shape.wears then
				table.insert(edits, setting(shape.id, "material", nil))
			end
		else
			if not used[paint] then
				used[paint] = true
				paints += 1
				table.insert(edits, {
					edit = "set_material",
					material = paint,
					definition = {
						name = "Toon paint " .. string.sub(shape.colour, 1, 7),
						colour = shape.colour,
						type = "toon",
						shader = cel,
						uniforms = uniforms,
					},
				})
			end
			if shape.wears ~= paint then
				table.insert(edits, setting(shape.id, "material", { material = paint }))
			end
			painted += 1
		end
	end
	for _, node in read.stuck do
		table.insert(edits, setting(node.id, "material", nil))
	end
	for id, material in read.materials do
		if our_paint(id, material) and not used[id] then
			table.insert(edits, { edit = "remove_material", material = id })
		end
	end

	-- The screen effects go on every world, and on each camera that draws
	-- its own list (a camera's list takes the world's place), after the
	-- game's own effects.
	local wanted = effects_of(values)
	local dropped = {}
	local function effects_on(node)
		local own = own_effects(node.screen_effect)
		local room = MOST_EFFECTS - #own
		local list = table.clone(own)
		-- With too little room, the ink lines go first, then the steps.
		local keep = {}
		for _, part in { "ink", "steps", "halftone", "hatch" } do
			for _, effect in wanted do
				if effect.part == part and room > 0 then
					keep[part] = true
					room -= 1
				end
			end
		end
		for _, effect in wanted do
			if keep[effect.part] then
				table.insert(list, looks.SHADER[effect.part])
			else
				dropped[effect.part] = true
			end
		end
		local text = table.concat(list, ",")
		table.insert(edits, setting(node.id, "screen_effect", if text == "" then nil else { text = text }))
	end
	for _, effect in wanted do
		table.insert(edits, 1, {
			edit = "replace_shader",
			shader = looks.SHADER[effect.part],
			source = effect.source,
			language = "glsl",
		})
	end
	local needs_cel = turned > 0 or paints > 0
	if needs_cel then
		table.insert(edits, 1, { edit = "replace_shader", shader = cel, source = shaders.cel, language = "glsl" })
	end
	for _, world in read.worlds do
		effects_on(world)
		-- A world's outlines as they were before the look, kept while it
		-- wears one, and as this press leaves them, so taking the look off
		-- leaves outlines the person changed since.
		local previous = was.outlines[world.id]
		local current = outlines_of(world)
		local before = if previous and same_outlines(current, previous.now) then previous.was else current
		local now = before
		if values.outline then
			now = {
				outline = true,
				outline_thickness = values.outline_width / OUTLINE_PIXELS,
				outline_colour = INKS[values.ink_colour][1],
			}
		end
		kept.outlines[world.id] = { was = before, now = now }
		if not same_outlines(current, now) then
			outlines_back(edits, world.id, now)
		end
	end
	for _, viewer in read.viewers do
		effects_on(viewer)
	end
	-- A pack effect this look no longer draws goes, once nothing names it.
	for part, shader in looks.SHADER do
		local drawn = part == "cel" and needs_cel
		for _, effect in wanted do
			drawn = drawn or effect.part == part
		end
		if not drawn and read.shaders["shaders/" .. shader .. ".glsl"] then
			table.insert(edits, { edit = "remove_shader", shader = shader })
		end
	end

	if #read.worlds == 0 and #wanted > 0 then
		table.insert(notes, "The game has no world object yet, so the ink lines and colour steps go on once it has one and the look is pressed again.")
	end
	if next(dropped) then
		table.insert(notes, "A world or camera already draws its own screen effects, so some of the look's didn't fit in its four.")
	end
	if #left > 0 then
		table.sort(left)
		table.insert(notes, "Kept as they are: " .. table.concat(left, ", ") .. ".")
	end
	if unremembered > 0 then
		table.insert(notes, if unremembered == 1
			then "1 more material kept its own look, past what Toon Looks can keep to take the look off again."
			else string.format("%d more materials kept their own look, past what Toon Looks can keep to take the look off again.", unremembered))
	end
	if #read.stuck > 0 then
		table.insert(notes, if #read.stuck == 1
			then "1 painted shape went back to its plain look, as it now runs a script, is bound, sits on ground or is see-through."
			else string.format("%d painted shapes went back to their plain look, as they now run a script, are bound, sit on ground or are see-through.", #read.stuck))
	end
	if unpainted > 0 then
		table.insert(notes, string.format("%d more shapes kept their plain look, past what one press paints.", unpainted))
	end
	if conflicts > 0 then
		table.insert(notes, "Skipped painting " .. conflicts .. " shape(s) because a material already has the paint id. Your material is unchanged.")
	end
	if read.scripted > 0 then
		table.insert(notes, if read.scripted == 1
			then "1 shape that runs its own script kept its plain look, so the script can still recolour it."
			else string.format("%d shapes that run their own scripts kept their plain look, so the scripts can still recolour them.", read.scripted))
	end
	return edits, kept, {
		turned = turned,
		painted = painted,
		effects = #wanted,
		notes = notes,
	}
end

-- The edits that take the look off the game `read`, putting back what
-- the store kept.
function looks.take_off(read)
	check_shaders(read)
	local edits = {}
	if not looks.wears(read) then
		return edits, 0
	end
	local kept = kept_for(read)
	local kept_materials = kept.materials
	local kept_outlines = kept.outlines
	local cel = looks.SHADER.cel
	local count = 0
	for _, node in read.painted do
		table.insert(edits, setting(node.id, "material", nil))
		count += 1
	end
	for id, material in read.materials do
		if our_paint(id, material) then
			table.insert(edits, { edit = "remove_material", material = id })
		elseif material.shader == cel then
			local definition = copy(material)
			local was = kept_materials[id] or {}
			definition.type = was.type
			for key, value in was.keys or {} do
				definition[key] = value
			end
			definition.shader = nil
			definition.uniforms = nil
			table.insert(edits, { edit = "set_material", material = id, definition = definition })
			count += 1
		end
	end
	-- The game's own effects stay, as the person has them now.
	local function effects_back(node)
		local text = table.concat(own_effects(node.screen_effect), ",")
		if text ~= (node.screen_effect or "") then
			table.insert(edits, setting(node.id, "screen_effect", if text == "" then nil else { text = text }))
		end
	end
	for _, world in read.worlds do
		effects_back(world)
		-- Outlines the person changed since the look went on stay.
		local kept_world = kept_outlines[world.id]
		if kept_world and same_outlines(outlines_of(world), kept_world.now)
			and not same_outlines(kept_world.now, kept_world.was) then
			outlines_back(edits, world.id, kept_world.was)
		end
	end
	for _, viewer in read.viewers do
		effects_back(viewer)
	end
	for _, shader in looks.SHADER do
		if read.shaders["shaders/" .. shader .. ".glsl"] then
			table.insert(edits, { edit = "remove_shader", shader = shader })
		end
	end
	return edits, count
end

-- Writes what a run keeps so the look can come off again: the materials
-- spread over their keys in order, each under KEY_BYTES, and the outlines.
function looks.keep(kept)
	local ids = {}
	for id in kept.materials do
		table.insert(ids, id)
	end
	table.sort(ids)
	local chunks, at, bytes = { {} }, 1, 0
	for _, id in ids do
		local entry = kept.materials[id]
		local more = size(id) + size(entry)
		if bytes + more > KEY_BYTES and at < #MATERIAL_KEYS then
			at += 1
			chunks[at] = {}
			bytes = 0
		end
		chunks[at][id] = entry
		bytes += more
	end
	for n, key in MATERIAL_KEYS do
		local chunk = chunks[n]
		studio.write_store({ key = key, value = if chunk == nil or next(chunk) == nil then nil else chunk })
	end
	studio.write_store({ key = "outlines", value = if next(kept.outlines) == nil then nil else kept.outlines })
end

-- The panel's values with `said` shown under them.
function looks.show(values, said)
	local state = table.clone(values)
	state.said = said
	studio.write_panel({ part = looks.PANEL, state = state })
end

return looks
