-- Puts something of the workshop in the world near the player's start: a
-- bench to work at, or a part or finish to find.

local common = require("../common")
local game = require("../game")
local placing = require("../placing")
local shaping = require("../shaping")
local util = require("../util")

function run(input)
	local arguments = input.arguments or {}
	local kit = common.need()
	local what = arguments.what or "bench"
	local flat = common.flat()
	local edits, taken = {}, {}

	if what == "bench" then
		common.take(arguments, common.CORE)
		shaping.bench(kit, edits, taken, game.count_of(common.KINDS.table), util.given(arguments, "style"))
		common.apply(edits, "Add a workshop bench")
		return common.tell(arguments, "overview", "A workshop bench stands near where the player starts. Move it wherever it belongs, and copy it for more.")
	end

	-- A part or a finish to find.
	local id = util.given(arguments, "gives")
	local list = if what == "finish" then "finishes" else "parts"
	local entry = common.need_entry(kit, list, id)
	common.take(arguments, common.CORE)
	common.take(arguments, { "find" })
	local object = common.object_id(`find_{entry.id}`, taken)
	local settings
	if flat then
		local start = placing.start()
		settings = { shape = "ball", size = { 0.6, 0.6 }, colour = "#ffd86b", body = "fixed", sensor = true, position = { start[1] + 2, start[2] } }
	else
		local spot = placing.near(2)
		settings = { position = { spot.at[1], spot.at[2] + 0.9, spot.at[3] }, body = "static", sensor = true }
		if what == "finish" then
			settings.shape = "sphere"
			settings.scale = { 0.24, 0.24, 0.24 }
			settings.colour = string.sub(entry.colours and entry.colours.main or "#ffd86b", 1, 7)
		end
	end
	common.join(edits, common.create({ id = object, name = `Find: {entry.name}`, settings = settings }))
	local shape = entry.look and entry.look.object and game.object(entry.look.object)
	if not flat and what ~= "finish" then
		local model = shape and shape.bind.model
		if model then
			table.insert(edits, { edit = "bind_asset", object = object, slot = "model", asset = model })
			table.insert(edits, common.set(object, "scale", { 1.6, 1.6, 1.6 }))
		else
			table.insert(edits, common.set(object, "shape", "box"))
			table.insert(edits, common.set(object, "scale", { 0.22, 0.22, 0.22 }))
		end
	end
	common.join(edits, common.behave({ id = object, behaviours = {} }, common.KINDS.find, "find", { gives = entry.id }))
	-- A part nobody has to find would be theirs already.
	local more = {}
	if not (entry.unlock and entry.unlock.find) then
		kit = util.copy(kit)
		local now = common.need_entry(kit, list, entry.id)
		now.unlock = now.unlock or {}
		now.unlock.find = true
		common.join(more, common.save(kit, { edits = edits, reason = `Hide {entry.name} in the world` }))
		table.insert(more, 1, "Players don't own it until they find it")
	else
		common.apply(edits, `Hide {entry.name} in the world`)
	end
	return common.tell(arguments, if what == "finish" then "finishes" else "parts", common.say(`{entry.name} lies near where the player starts. Move it where they should find it.`, more))
end
