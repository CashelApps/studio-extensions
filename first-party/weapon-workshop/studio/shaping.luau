-- Making a weapon, a part or a workbench that the game didn't have: its model
-- drawn by the workshop's own recipe, the object that wears it, and its entry
-- in the kit with stats, places for parts and the eye it is aimed by. A flat
-- game takes a picture of the same shape from the side in place of the model
-- and the object. What it was drawn from stays in the entry, so it can be
-- drawn again with a slider moved.

local Rules = require("game/rules")
local common = require("./common")
local game = require("./game")
local json = require("./json")
local palettes = require("./palettes")
local placing = require("./placing")
local recipe = require("./recipe")
local shapes = require("./shapes")
local shots = require("./shots")
local util = require("./util")

local shaping = {}

-- Which colour of a finish a drawn part takes, by its slot. The rest take
-- the second.
local PAINT = { magazine = "main", stock = "main", charm = "main" }

-- What this run has drawn so far, for a reason worth reading when the
-- Studio's limit on them is met, and whether a run has met it.
local made, spent = 0, false

--- Whether this Studio can draw what this game's weapons and parts are shown
--- by: models, or pictures in a flat game.
function shaping.can(): boolean
	return type(if common.flat() then studio.draw_game_picture else studio.make_game_model) == "function"
end

--- How many drawings this run has made.
function shaping.drawn(): number
	return made
end

--- How many of the eight drawings the Studio makes in a run a weapon takes: a
--- model for each of its colours, or one picture in a flat game. The first of
--- a style in the game takes one more, for its muzzle flash.
function shaping.cost(): number
	return if common.flat() then 1 else 2
end

-- Runs `make`, one of the Studio's makers, on `source` to make the asset
-- `asset`, and adds that to `edits`. With `later` it gives nil when the run
-- has no time or drawings left for another, which happens on a slow computer.
local function draw_by(make, edits, asset: string, name: string, source: string, seed: number, later: boolean?)
	if spent and later then
		return nil
	end
	local ok, answer = pcall(make, { asset = asset, name = name, recipe = source, seed = seed })
	if not ok and later and made > 0 then
		spent = true
		return nil
	elseif not ok then
		local why = string.gsub(tostring(answer), "%.$", "")
		error(`{name} couldn't be shaped: {why}.{if made > 0 then " Shape fewer at once." else ""}`, 0)
	end
	if not answer.made and later and string.find(answer.problem or "", "time limit", 1, true) then
		return nil
	elseif not answer.made then
		error(`{name} couldn't be shaped: {answer.problem or "the Studio gave no reason"}`, 0)
	end
	made += 1
	if answer.add[1] then
		common.join(edits, answer.add)
	else
		table.insert(edits, answer.add)
	end
	return answer
end

-- The numbers of a shape as its recipe reads them, on one line.
local function numbers(layout): string
	return (string.gsub(json.encode(layout, function(a, b)
		return a < b
	end), "\n%s*", ""))
end

-- Draws `layout` as the model `asset`. Nil as `draw_by` has it.
local function draw(edits, asset: string, name: string, layout, later: boolean?)
	return draw_by(studio.make_game_model, edits, asset, name, recipe.model(numbers(layout)), layout.seed, later)
end

-- Draws `layout` from the side as the picture `asset`, in `tones` where a
-- finish would colour it. Gives what the kit says of the picture: its asset,
-- how many metres it is across and down, where its middle is from the place it
-- is held or fitted, how many views it holds and how many dots one is across
-- and down. Nil as `draw_by` has it.
local function side_view(edits, asset: string, name: string, layout, tones, later: boolean?)
	layout.tones = tones
	local answer = draw_by(studio.draw_game_picture, edits, asset, name, recipe.picture(numbers(layout)), layout.seed, later)
	if not answer then
		return nil
	end
	local said = {}
	for number in string.gmatch(string.match(answer.text or "", "side on: ([%d%.%- ]+)") or "", "%S+") do
		table.insert(said, tonumber(number))
	end
	if #said < 7 then
		error(`{name} couldn't be shaped: its picture came back without its measures.`, 0)
	end
	local function short(value)
		return math.floor(value * 10000 + 0.5) / 10000
	end
	return { picture = asset, wide = short(said[1]), tall = short(said[2]), mid = { short(said[3]), short(said[4]) }, views = said[5], dots = { said[6], said[7] } }
end

-- Puts the picture `seen` in an entry's look.
local function show(look, seen)
	for name, value in seen do
		look[name] = value
	end
end

--- Whether an entry of the kit says how it is drawn and the game has no
--- drawing of it.
function shaping.missing(entry): boolean
	local look = entry.look
	if not look or not look.shape then
		return false
	elseif common.flat() then
		return not look.picture or (look.views ~= nil and not common.has_asset(look.picture))
	end
	return not (look.object and game.object(look.object))
end

-- What the kit remembers of a shape: only what isn't as it starts.
local function remembered(options)
	local out = { kind = options.kind, style = options.style, seed = options.seed }
	for name, slider in shapes.SLIDERS do
		local value = tonumber(options[name])
		if value and math.abs(value - slider.value) > 1e-6 then
			out[name] = shapes.slider(name, value)
		end
	end
	if options.size and options.size ~= 1 then
		out.size = shapes.slider("bulk", options.size)
	end
	if options.wood then
		out.wood = true
	end
	return out
end

--- The style new shapes are drawn in: the one asked for, else the one the
--- kit's newest shape has, else realistic.
function shaping.style(kit, wanted: string?): string
	if wanted then
		return shapes.style(wanted).id
	end
	for _, list in { "weapons", "parts" } do
		local entries = kit[list]
		for at = #entries, 1, -1 do
			local shape = entries[at].look and entries[at].look.shape
			if shape and shape.style then
				return shape.style
			end
		end
	end
	return shapes.STYLES[1].id
end

local function with_slots(kit, ids)
	for _, id in ids do
		local has = false
		for _, slot in kit.slots do
			has = has or slot.id == id
		end
		if not has then
			for _, slot in shapes.SLOTS do
				if slot.id == id then
					table.insert(kit.slots, { id = slot.id, name = slot.name })
				end
			end
		end
	end
end

-- The object `id` with the model `asset` on it, made when the game has none.
local function wear(edits, taken, id: string, name: string, asset: string, options)
	if not game.object(id) then
		common.join(edits, common.create({
			id = id,
			name = name,
			parent = options.parent or common.models(edits, taken),
			settings = if options.child then { parent_bone = "workshop" } else { template = true },
		}))
		taken[id] = true
	end
	table.insert(edits, { edit = "bind_asset", object = id, slot = "model", asset = asset })
end

--- Finishes for a kit that has none: the style's own colours and two more.
function shaping.first_finishes(kit, style: string, seed: number)
	if #kit.finishes > 0 then
		return
	end
	local look = shapes.style(style)
	table.insert(kit.finishes, {
		id = "factory",
		number = common.next_number(kit, "finishes"),
		name = "Factory",
		colours = { main = look.main, second = look.second },
	})
	for _, idea in palettes.ideas(kit.finishes, 2, seed) do
		table.insert(kit.finishes, {
			id = common.new_id(kit, "finishes", idea.name),
			number = common.next_number(kit, "finishes"),
			name = idea.name,
			colours = { main = idea.main, second = idea.second },
		})
	end
end

--- Shapes a weapon of `options` ({ kind, style, name, seed and the sliders,
--- and `settings`, those of a `weapon` it takes over from, whose numbers it
--- keeps }) into `kit`, adding its edits to `edits`. `entry` is the weapon to draw
--- again, which keeps its stats, its parts and its objects. Gives the entry,
--- and whether it is drawn: with `later` in the options one the kit has already
--- is left as it was when this run can't draw another. In a flat game whose
--- Studio can't draw pictures it has stats and slots and no look.
function shaping.weapon(kit, options, edits, taken, entry)
	local kind = shapes.weapon_kind(options.kind)
	if not kind then
		local ids = {}
		for _, other in shapes.WEAPONS do
			table.insert(ids, other.id)
		end
		error(`There is no kind of weapon called {tostring(options.kind)}. Kinds: {table.concat(ids, ", ")}.`, 0)
	end
	options = table.clone(options)
	options.style = shaping.style(kit, options.style)
	options.seed = math.floor(tonumber(options.seed) or 1)
	local fresh = entry == nil
	if not entry then
		local name = options.name or common.new_name(kit, "weapons", kind.name)
		local id = common.new_id(kit, "weapons", name)
		entry = {
			id = id,
			number = common.next_number(kit, "weapons"),
			name = name,
			class = kind.class,
			about = kind.about,
			stats = util.copy(kind.stats),
			slots = shapes.slots(kind.id),
			starts = {},
		}
		for stat, value in if options.settings then common.said_stats(options.settings) else {} do
			entry.stats[stat] = value
		end
		table.insert(kit.weapons, entry)
	end
	with_slots(kit, shapes.slots(kind.id))
	options.name = entry.name
	local layout, places = shapes.weapon(options)
	local flat = common.flat()
	local later = options.later and not fresh
	local look = entry.look or {}
	if flat then
		if shaping.can() then
			local style = shapes.style(options.style)
			local asset = if look.views then look.picture else common.asset_id(entry.id, taken)
			local seen = side_view(edits, asset, entry.name, layout, { style.main, style.second }, later)
			if not seen then
				return entry, false
			end
			show(look, seen)
		end
	else
		-- A new weapon's objects take ids of their own; one drawn again keeps
		-- them.
		look.object = look.object or common.object_id(entry.id, taken, true)
		look.second = look.second or common.object_id(`{look.object}_second`, taken)
		local body = table.clone(layout)
		body.piece = "body"
		local second = table.clone(layout)
		second.piece = "second"
		local base = string.gsub(look.object, "_", "-")
		local before = #edits
		if not (draw(edits, base, entry.name, body, later) and draw(edits, `{base}-second`, `{entry.name}, second colour`, second, later)) then
			for at = #edits, before + 1, -1 do
				table.remove(edits, at)
			end
			return entry, false
		end
		taken[look.object], taken[look.second] = nil, nil
		wear(edits, taken, look.object, entry.name, base, {})
		wear(edits, taken, look.second, `{entry.name}'s second colour`, `{base}-second`, { child = true, parent = look.object })
	end
	look.eye = places.eye
	look.shape = remembered(options)
	entry.look = look

	-- Places the shape knows are put right; any others stay as they are.
	entry.mounts = entry.mounts or {}
	for slot, place in places.mounts do
		entry.mounts[slot] = place
	end
	if fresh then
		shaping.first_finishes(kit, options.style, options.seed)
		entry.finish = kit.finishes[1].id
	end
	if flat then
		return entry, look.views ~= nil
	elseif fresh then
		local object = { id = look.object, behaviours = {} }
		local settings = common.settings_of(Rules.base(entry), options.settings)
		for name, value in options.settings or {} do
			if settings[name] == nil then
				settings[name] = value
			end
		end
		settings.muzzle = places.muzzle
		settings.aim = "aim"
		settings.clips = settings.clips or common.gun_moves(entry.class)
		look.flash = shots.give(settings, kind.id, options.style, edits, taken, options.settings == nil, function(into, asset, name, numbers_of)
			return draw(into, asset, name, numbers_of, true) ~= nil
		end)
		common.join(edits, common.behave(object, "weapon", "weapon", settings))
		common.join(edits, common.behave(object, "holdable", "holdable", { hand_position = { 0, 0, 0 } }))
		common.join(edits, common.behave(object, common.KINDS.gun, "workshop", { weapon = entry.id }))
		common.join(edits, common.behave({ id = look.second, behaviours = {} }, common.KINDS.part, "workshop", { paints = "second" }))
	else
		local object = game.object(look.object)
		local on = object and game.behaviour_of(object, "weapon")
		if on then
			table.insert(edits, { edit = "configure_behaviour", object = look.object, behaviour = on, settings = { muzzle = places.muzzle } })
		end
	end
	return entry, true
end

--- Shapes a part of `options` ({ kind, style, name, seed, length, size,
--- wear }) into `kit`. `entry` is the part to draw again. Gives the entry, and
--- whether it is drawn: with `later` in the options it is left for Draw
--- missing models when this run can't draw another.
function shaping.part(kit, options, edits, taken, entry)
	local kind = shapes.part_kind(options.kind)
	if not kind then
		local ids = {}
		for _, other in shapes.PARTS do
			table.insert(ids, other.id)
		end
		error(`There is no kind of part called {tostring(options.kind)}. Kinds: {table.concat(ids, ", ")}.`, 0)
	end
	options = table.clone(options)
	options.style = shaping.style(kit, options.style)
	options.seed = math.floor(tonumber(options.seed) or 1)
	if not entry then
		local name = options.name or common.new_name(kit, "parts", kind.name)
		entry = {
			id = common.new_id(kit, "parts", name),
			number = common.next_number(kit, "parts"),
			name = name,
			slot = options.slot or kind.slot,
			about = kind.about,
			changes = util.copy(kind.changes),
			for_looks = kind.for_looks,
			fits = options.fits,
		}
		with_slots(kit, { kind.slot })
		table.insert(kit.parts, entry)
	end
	options.name = entry.name
	local layout, places = shapes.part(options)
	local look = entry.look or {}
	if common.flat() then
		look.shape = remembered(options)
		entry.look = look
		if not shaping.can() then
			return entry, false
		end
		local style = shapes.style(options.style)
		look.paint = look.paint or PAINT[entry.slot] or "second"
		layout.over = entry.slot == "side" or nil
		local asset = if look.views then look.picture else common.asset_id(entry.id, taken)
		local seen = side_view(edits, asset, entry.name, layout, { style[look.paint] or style.second, style.second }, options.later)
		if seen then
			show(look, seen)
		end
		return entry, seen ~= nil
	end
	local fresh = look.object == nil
	local object = look.object or common.object_id(entry.id, taken, true)
	taken[object] = nil
	local asset = string.gsub(object, "_", "-")
	if not draw(edits, asset, entry.name, layout, options.later) then
		look.shape = remembered(options)
		entry.look = look
		return entry, false
	end
	look.object = object
	wear(edits, taken, look.object, entry.name, asset, {})
	if fresh then
		look.paint = PAINT[entry.slot] or "second"
		common.join(edits, common.behave({ id = look.object, behaviours = {} }, common.KINDS.part, "workshop", nil))
	end
	look.eye = places.eye
	look.shape = remembered(options)
	entry.look = look
	return entry, true
end

--- What to say of the parts named in `left`, which this run had no time to
--- draw, or nil when there are none.
function shaping.left(left): string?
	if #left == 0 then
		return nil
	end
	return `{util.join(left)} {if #left == 1 then "has its" else "have their"} stats and no {if common.flat() then "picture" else "model"} yet: press Draw them on the Overview page`
end

-- A bench of plain boxes, for a Studio that draws no models or a run with no
-- time left for one.
local BOXES = {
	{ "top", { 0, 0.9, 0 }, { 1.5, 0.06, 0.7 }, "#8a6a48" },
	{ "left", { -0.68, 0.435, 0 }, { 0.07, 0.87, 0.62 }, "#4b4f55" },
	{ "right", { 0.68, 0.435, 0 }, { 0.07, 0.87, 0.62 }, "#4b4f55" },
	{ "board", { 0, 1.3, 0.33 }, { 1.5, 0.7, 0.03 }, "#5d6b5a" },
}

--- A workbench near the player's start, facing them, as a new object of the
--- game players can work at. `count` is how many the game has, so another
--- stands beside the last.
function shaping.bench(kit, edits, taken, count: number, style: string?): string
	local id = common.object_id("workshop_bench", taken, true)
	local look = shapes.bench({ style = shaping.style(kit, style), seed = 1 })
	local asset = string.gsub(id, "_", "-")
	if common.flat() then
		local start = placing.start()
		local seen = shaping.can() and side_view(edits, asset, "Workshop bench", look, { look.main, look.main }, true)
		common.join(edits, common.create({
			id = id,
			name = "Workshop bench",
			settings = {
				shape = "box",
				size = if seen then { seen.wide, seen.tall } else { 1.6, 0.9 },
				colour = if seen then "#ffffff" else "#8a6a48",
				position = { start[1] + 3 + 2 * count, start[2] },
			},
		}))
		if seen then
			table.insert(edits, { edit = "bind_asset", object = id, slot = "sprite", asset = asset })
		end
	else
		local spot = placing.near(count)
		local settings = { position = spot.at, rotation = { 0, spot.turn, 0 } }
		local drawn = shaping.can() and draw(edits, asset, "Workshop bench", look, true) ~= nil
		if drawn then
			settings.body = "static"
			settings.collider = "hulls"
		end
		common.join(edits, common.create({ id = id, name = "Workshop bench", settings = settings }))
		if drawn then
			table.insert(edits, { edit = "bind_asset", object = id, slot = "model", asset = asset })
		else
			for _, piece in BOXES do
				common.join(edits, common.create({
					id = common.object_id(`{id}_{piece[1]}`, taken),
					name = `Bench {piece[1]}`,
					parent = id,
					settings = { shape = "box", position = piece[2], scale = piece[3], colour = piece[4], body = "static" },
				}))
			end
		end
	end
	common.join(edits, common.behave({ id = id, behaviours = {} }, common.KINDS.table, "bench", nil))
	return id
end

return shaping
