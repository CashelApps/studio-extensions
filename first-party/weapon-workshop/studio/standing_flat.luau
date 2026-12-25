-- The weapon on its stand in a flat game: its side-on picture with its
-- parts' pictures laid on it, in its finish's colours. A picture the workshop
-- drew holds a row of views (`side_on.luau`), so each thing is a white shape
-- for each colour, coloured by its object, with its light and shade over them.
-- An object of a flat game goes nowhere with the one it is in, so every one
-- has its own place in the scene.

local Rules = require("game/rules")
local Mounts = require("game/mounts")
local common = require("./common")
local json = require("./json")
local placing = require("./placing")
local shapes = require("./shapes")
local target = require("./target")

local flat = {}

-- How many tiles the weapon is across with all that is on it, how far above
-- the player's start it stands, and the layer it is drawn from.
local WIDE, ABOVE, LAYER = 4, 3, 40

-- The board behind it: how far past the weapon it goes, in tiles, and a grey
-- that both dark and light weapons stand out from.
local ROUND, BOARD = 0.4, "#87949b"

-- The names of the views of a picture, in the order it holds them.
local VIEWS = { "whole", "shade", "main", "second" }

local function short(value: number): number
	local out = math.floor(value * 10000 + 0.5) / 10000
	return if out == 0 then 0 else out
end

-- How a scene cuts a picture into its views: each a still animation of one
-- frame, in the form Phaser writes a sheet.
local function cut(look): string
	local stills = {}
	for at = 1, look.views do
		table.insert(stills, { key = VIEWS[at], frames = { at - 1 }, frameRate = 1, ["repeat"] = -1 })
	end
	return (string.gsub(json.encode({ frameWidth = look.dots[1], frameHeight = look.dots[2], anims = stills }), "\n%s*", ""))
end

-- What `build` is made of from the back to the front, each with its middle in
-- metres ahead of and above the weapon's hold, and what couldn't be shown.
local function things(book, build)
	local weapon = book.weapon[build.weapon]
	local behind, front, says = {}, {}, {}
	local function add(list, id: string, entry, place, paint)
		local look = entry.look or {}
		if not look.picture or not common.has_asset(look.picture) then
			table.insert(says, `{entry.name} has no picture to show`)
			return
		end
		local size = if place then place.size else 1
		local mid = look.mid or { 0, 0 }
		table.insert(list, {
			id = id,
			name = entry.name,
			look = look,
			paint = paint,
			x = (if place then -place.at[3] else 0) + mid[1] * size,
			y = (if place then place.at[2] else 0) + mid[2] * size,
			wide = (look.wide or 0.3) * size,
			tall = (look.tall or look.wide or 0.3) * size,
		})
	end
	add(front, "weapon", weapon, nil, { "main", "second" })
	for _, slot in Rules.open_slots(book, build) do
		local part = book.part[build.parts[slot.id] or ""]
		local place = part and Mounts.part(book, build, slot.id)
		if part and place then
			local paint = part.look and part.look.paint or "second"
			add(if shapes.INSIDE[slot.id] then behind else front, slot.id, part, place, { paint })
		end
	end
	for _, thing in front do
		table.insert(behind, thing)
	end
	return behind, says
end

-- How many tiles a metre of `list` is on the stand, its middle in metres, and
-- how many metres it is up and across.
local function room(list)
	local left, right, low, high = math.huge, -math.huge, math.huge, -math.huge
	for _, thing in list do
		left, right = math.min(left, thing.x - thing.wide / 2), math.max(right, thing.x + thing.wide / 2)
		low, high = math.min(low, thing.y - thing.tall / 2), math.max(high, thing.y + thing.tall / 2)
	end
	return WIDE / math.max(0.05, right - left, (high - low) * 1.6), (left + right) / 2, (low + high) / 2, right - left, high - low
end

--- Where a new stand goes in a flat game.
function flat.spot(): { number }
	local start = placing.start()
	return { short(start[1]), short(start[2] + ABOVE) }
end

--- Edits that make the board `parent` at `middle` with what shows `build` on
--- it, and what couldn't be shown. Nil and why when nothing can. With `shot`
--- (its `stats`, what they were `before` and how `far` off it is shot at) the
--- target hangs beside it, and what that shows comes last, in words.
function flat.show(book, build, parent: string, middle: { number }, shot)
	local list, says = things(book, build)
	if #list == 0 then
		return nil, `{book.weapon[build.weapon].name} has no picture to show yet. Shape it one, or choose its picture on the Weapons page`
	end
	local scale, cx, cy, wide, tall = room(list)
	local finish = book.finish[build.finish or ""]
	local colours = finish and finish.colours or {}
	local own = book.weapon[build.weapon].look or {}
	local style = shapes.style(own.shape and own.shape.style)
	local edits, layer = common.create({
		id = parent,
		name = "Weapon stand",
		settings = {
			position = middle,
			size = { short(wide * scale + ROUND * 2), short(tall * scale + ROUND * 2) },
			colour = BOARD,
			layer = LAYER - 1,
		},
	}), LAYER
	for _, thing in list do
		local look = thing.look
		local function piece(id: string, view: string?, colour: string)
			local settings = {
				position = { short(middle[1] + (thing.x - cx) * scale), short(middle[2] + (thing.y - cy) * scale) },
				size = { short(thing.wide * scale), short(thing.tall * scale) },
				colour = colour,
				layer = layer,
			}
			if view then
				settings.sprite_animations = cut(look)
				settings.sprite_animation = view
			end
			layer += 1
			common.join(edits, common.create({ id = id, name = thing.name, parent = parent, settings = settings }))
			table.insert(edits, { edit = "bind_asset", object = id, slot = "sprite", asset = look.picture })
		end
		local id = `{parent}_{thing.id}`
		if look.views and look.dots then
			for place, which in thing.paint do
				if which ~= "none" then
					piece(`{id}-{which}`, VIEWS[place + 2], colours[which] or colours.main or style[which] or style.main)
				end
			end
			piece(id, "shade", "#ffffff")
		else
			piece(id, nil, "#ffffff")
		end
	end
	if shot then
		local more, words = target.show_flat(parent, {
			stats = shot.stats,
			before = shot.before,
			far = shot.far,
			edge = middle[1] + wide * scale / 2 + ROUND,
			up = middle[2],
			layer = layer,
		})
		return common.join(edits, more), nil, says, words.says
	end
	return edits, nil, says
end

--- Where in the weapon's space a part of `build` in `slot` is when its
--- picture's middle is at `at` on a stand whose middle is `middle`.
function flat.placed(book, build, slot: string, at: { number }, middle: { number }, now): { number }
	local list = things(book, build)
	local scale, cx, cy = room(list)
	local look = book.part[build.parts[slot]].look or {}
	local mid = look.mid or { 0, 0 }
	return {
		now.at[1],
		(at[2] - middle[2]) / scale + cy - mid[2] * now.size,
		-((at[1] - middle[1]) / scale + cx - mid[1] * now.size),
	}
end

return flat
