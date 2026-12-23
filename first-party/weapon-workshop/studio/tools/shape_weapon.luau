-- Shapes a new weapon: draws its model, makes the object that is held, gives
-- it stats, slots and finishes, and, when asked, shapes a few parts to go on
-- it and puts it in the player's hands. With an `id` it draws one of the
-- kit's shaped weapons again with other sliders.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local holding = require("../holding")
local shapes = require("../shapes")
local shaping = require("../shaping")
local util = require("../util")

-- The Studio draws eight models a run and a weapon is two of them.
local MOST_PARTS = 6

local SLIDERS = { "length", "bulk", "barrel", "rake", "wear" }

function run(input)
	local arguments = input.arguments or {}
	local flat = common.flat()
	local kit, why = common.read()
	if why then
		error(`The weapon kit can't be read: {why}`, 0)
	end
	kit = if kit then util.copy(kit) else common.blank(nil)
	if not flat and not shaping.can() then
		error("This Studio can't draw models, so it can't shape a weapon. Update Cashel Studio, or make one of the game's own objects customisable on the Overview.", 0)
	end

	local id = util.given(arguments, "id")
	local entry = if id then common.need_entry(kit, "weapons", id) else nil
	local was = entry and entry.look and entry.look.shape
	if entry and not was then
		error(`{entry.name} wasn't shaped here, so the workshop can't draw it again.`, 0)
	end
	local options = {
		kind = util.given(arguments, "kind") or (was and was.kind) or "rifle",
		style = util.given(arguments, "style") or (was and was.style),
		name = util.given(arguments, "name"),
		seed = tonumber(arguments.seed) or (was and was.seed) or studio.random(1, 9999),
		wood = if arguments.wood == nil then was and was.wood else arguments.wood,
		drawn = not flat,
	}
	for _, slider in SLIDERS do
		options[slider] = arguments[slider] or (was and was[slider])
	end

	common.take(arguments, common.CORE)
	local edits, taken, more = {}, {}, {}
	local weapon = shaping.weapon(kit, options, edits, taken, entry)

	local parts = util.words(arguments.parts) or {}
	if entry then
		parts = {}
	end
	if #parts > MOST_PARTS and not flat then
		error(`The workshop draws up to {MOST_PARTS} parts with a weapon at once, and {#parts} were asked for. Shape the rest on the Parts page.`, 0)
	end
	local names, had, left = {}, {}, {}
	for _, kind in parts do
		local shape = shapes.part_kind(kind)
		-- One of the same the kit has already goes on this weapon too.
		local same = shape and common.find(kit, "parts", shape.name)
		if same and same.slot == shape.slot and util.has(weapon.slots, shape.slot) and Rules.made_for(weapon, same) then
			table.insert(had, string.lower(same.name))
			continue
		end
		if shape and not util.has(weapon.slots, shape.slot) then
			table.insert(more, `{weapon.name} has no place for a {string.lower(shape.name)}, so it wasn't shaped`)
		else
			local part, done = shaping.part(kit, { kind = kind, style = options.style, seed = options.seed, drawn = not flat, later = true }, edits, taken)
			if not flat and not done then
				table.insert(left, part.name)
			end
			table.insert(names, string.lower(part.name))
		end
	end

	if not entry and arguments.give ~= false then
		common.join(more, holding.give(edits, weapon, flat, taken))
	end
	common.join(more, common.save(kit, { edits = edits, reason = `Shape {weapon.name}` }))
	local first = if entry then `{weapon.name} is drawn again.`
		elseif flat then `{weapon.name} is in the kit. This is a flat game, so it has its stats and slots and no model.`
		else `{weapon.name} is ready.`
	table.insert(more, shaping.left(left))
	if #had > 0 then
		table.insert(more, 1, `The kit's {util.join(had)} {if #had == 1 then "goes" else "go"} on it too`)
	end
	if #names > 0 then
		table.insert(more, 1, `It came with {util.join(names)}`)
	end
	return common.tell(arguments, "weapons", common.say(first, more), forms.weapon(kit, weapon.id))
end
