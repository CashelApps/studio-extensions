-- Shapes one or more new parts, or draws one of the kit's shaped parts again
-- with other sliders. A kind the kit has but nothing has drawn yet is drawn,
-- rather than put in the kit a second time.

local common = require("../common")
local forms = require("../forms")
local shapes = require("../shapes")
local shaping = require("../shaping")
local util = require("../util")

local MOST = 8

-- A part of the kit that is shaped as `kind`, in `style` when one is asked
-- for, and isn't drawn yet. `done` holds what this run has drawn already.
local function waiting(kit, kind: string, style: string?, done)
	for _, part in kit.parts do
		local shape = part.look and part.look.shape
		if shape and shape.kind == kind and (style == nil or shape.style == style) and not done[part.id] and shaping.missing(part) then
			return part
		end
	end
	return nil
end

function run(input)
	local arguments = input.arguments or {}
	local flat = common.flat()
	local kit = util.copy(common.need())
	if not flat and not shaping.can() then
		error("This Studio can't draw models, so it can't shape a part. Update Cashel Studio, or add a part and pick one of the game's objects as its look.", 0)
	end
	local id = util.given(arguments, "id")
	local edits, taken = {}, {}
	common.take(arguments, common.CORE)

	if id then
		local entry = common.need_entry(kit, "parts", id)
		local was = entry.look and entry.look.shape
		if not was then
			error(`{entry.name} wasn't shaped here, so the workshop can't draw it again.`, 0)
		end
		shaping.part(kit, {
			kind = util.given(arguments, "kind") or was.kind,
			style = util.given(arguments, "style") or was.style,
			seed = tonumber(arguments.seed) or was.seed,
			length = arguments.length or was.length,
			size = arguments.size or was.size,
			wear = arguments.wear or was.wear,
		}, edits, taken, entry)
		local says = common.save(kit, { edits = edits, reason = `Draw {entry.name} again` })
		return common.tell(arguments, "parts", common.say(`{entry.name} is drawn again.`, says), forms.part(kit, id))
	end

	local kinds = util.words(arguments.kinds) or util.words(arguments.kind)
	if not kinds then
		error("Pick at least one kind of part to shape.", 0)
	end
	if #kinds > MOST then
		error(`The workshop draws up to {MOST} parts at once, and {#kinds} were asked for.`, 0)
	end
	local names, left, first, seen = {}, {}, nil, {}
	local style = util.given(arguments, "style")
	-- A name, a slot or what it is made for asks for a part of its own.
	local own = util.given(arguments, "name") or util.given(arguments, "slot") or util.words(arguments.fits)
	for _, kind in kinds do
		local had = not own and shaping.can() and waiting(kit, kind, style, seen) or nil
		local was = if had then had.look.shape else {}
		local part, done = shaping.part(kit, {
			kind = kind,
			name = if #kinds == 1 then util.given(arguments, "name") else nil,
			style = style or was.style,
			seed = tonumber(arguments.seed) or was.seed or studio.random(1, 9999),
			length = arguments.length or was.length,
			size = arguments.size or was.size,
			wear = arguments.wear or was.wear,
			slot = util.given(arguments, "slot"),
			fits = util.words(arguments.fits),
			later = true,
		}, edits, taken, had)
		seen[part.id] = true
		if shaping.can() and not done then
			table.insert(left, part.name)
		end
		first = first or part.id
		table.insert(names, part.name)
	end
	-- A part for a slot no weapon has would never be seen.
	local more = { shaping.left(left) }
	local open = {}
	for _, weapon in kit.weapons do
		for _, slot in weapon.slots or {} do
			open[slot] = true
		end
	end
	for _, kind in kinds do
		local slot = util.given(arguments, "slot") or shapes.part_kind(kind).slot
		if not open[slot] then
			table.insert(more, `No weapon has the {slot} slot yet, so turn it on for one`)
			break
		end
	end
	common.join(more, common.save(kit, { edits = edits, reason = `Shape {util.count(#names, "part")}` }))
	return common.tell(
		arguments,
		"parts",
		common.say(`{util.join(names)} {if #names == 1 then "is" else "are"} in the kit.`, more),
		forms.part(kit, first)
	)
end
