-- Takes a weapon, a part, a finish, a ready-made build or a slot out of the
-- kit, with every mention of it, and the models the workshop drew for it.

local common = require("../common")
local forms = require("../forms")
local game = require("../game")
local util = require("../util")

local LISTS = { weapon = "weapons", part = "parts", finish = "finishes", build = "builds", slot = "slots" }
local PAGES = { weapon = "weapons", part = "parts", finish = "finishes", build = "fitting", slot = "parts" }

-- `list` without `value`, or nil when that leaves it empty.
local function without(list, value)
	if type(list) ~= "table" then
		return list
	end
	local out = {}
	for _, item in list do
		if item ~= value then
			table.insert(out, item)
		end
	end
	return if #out > 0 then out else nil
end

-- Takes the parts `gone` says off everything that has them on.
local function strip(kit, gone)
	for _, weapon in kit.weapons do
		for slot, part in weapon.starts or {} do
			if gone(slot, part) then
				weapon.starts[slot] = nil
			end
		end
	end
	for _, build in kit.builds do
		for slot, part in build.parts or {} do
			if gone(slot, part) then
				build.parts[slot] = nil
			end
		end
	end
end

-- The edits that delete the objects drawn for `entry`, and whether any stay
-- because something else in the game still uses them.
local function clear(entry)
	local edits, stay = {}, false
	local look = entry.look
	if not look or not look.shape or not look.object or not game.object(look.object) then
		return edits, look ~= nil and look.object ~= nil and game.object(look.object) ~= nil
	end
	for _, object in game.objects() do
		for _, behaviour in object.behaviours do
			-- These two name an entry of the kit, never an object.
			if behaviour.kind ~= common.KINDS.gun and behaviour.kind ~= common.KINDS.find then
				for _, value in behaviour.settings do
					stay = stay or (value == look.object and object.id ~= look.object)
				end
			end
		end
	end
	if not stay then
		table.insert(edits, { edit = "delete_objects", objects = { look.object } })
	end
	return edits, stay
end

function run(input)
	local arguments = input.arguments or {}
	local kit = util.copy(common.need())
	local kind = arguments.kind or "part"
	local list = LISTS[kind]
	if not list then
		error("Take out a weapon, a part, a finish, a build or a slot. Nothing changed.", 0)
	end
	local entry, at = common.need_entry(kit, list, util.given(arguments, "id"))
	table.remove(kit[list], at)
	local more, edits = {}, {}

	if kind == "weapon" then
		local kept = {}
		for _, build in kit.builds do
			if build.weapon ~= entry.id then
				table.insert(kept, build)
			end
		end
		local lost = #kit.builds - #kept
		if lost > 0 then
			table.insert(more, `{util.count(lost, "ready-made build")} of it went too`)
		end
		kit.builds = kept
		local only = {}
		for _, part in kit.parts do
			if part.fits and #part.fits == 1 and part.fits[1] == entry.id then
				table.insert(only, part.name or part.id)
			end
			part.fits, part.needs, part.blocks = without(part.fits, entry.id), without(part.needs, entry.id), without(part.blocks, entry.id)
		end
		if #only > 0 then
			table.insert(more, `{util.join(only)} {if #only == 1 then "was" else "were"} made for it alone and {if #only == 1 then "goes" else "go"} on every weapon now`)
		end
	elseif kind == "part" then
		strip(kit, function(_, part)
			return part == entry.id
		end)
		for _, part in kit.parts do
			part.needs, part.blocks = without(part.needs, entry.id), without(part.blocks, entry.id)
		end
	elseif kind == "finish" then
		for _, weapon in kit.weapons do
			if weapon.finish == entry.id then
				weapon.finish = nil
			end
		end
		for _, build in kit.builds do
			if build.finish == entry.id then
				build.finish = nil
			end
		end
	elseif kind == "slot" then
		local kept = {}
		for _, part in kit.parts do
			part.adds = without(part.adds, entry.id)
			if part.slot ~= entry.id then
				table.insert(kept, part)
			end
		end
		if #kept < #kit.parts then
			error(
				`{util.count(#kit.parts - #kept, "part")} still {if #kit.parts - #kept == 1 then "goes" else "go"} in {entry.name or entry.id}. Move them to another slot or take them out first. Nothing changed.`,
				0
			)
		end
		strip(kit, function(slot)
			return slot == entry.id
		end)
		for _, weapon in kit.weapons do
			weapon.slots = without(weapon.slots, entry.id) or {}
			if weapon.mounts then
				weapon.mounts[entry.id] = nil
			end
		end
	end

	if kind == "weapon" or kind == "part" then
		local stay
		edits, stay = clear(entry)
		if stay then
			table.insert(more, `Its object {entry.look.object} is still in the game, as {if entry.look.shape then "something else uses it" else "the workshop didn't make it"}`)
			-- It goes on as the plain weapon it was.
			local object = game.object(entry.look.object)
			local on = object and game.behaviour_of(object, if kind == "weapon" then common.KINDS.gun else common.KINDS.part)
			if on then
				table.insert(edits, { edit = "detach_behaviour", object = object.id, behaviour = on })
			end
		end
	end
	local says = common.save(kit, { edits = edits, reason = `Take out {entry.name or entry.id}` })
	for _, line in says do
		table.insert(more, line)
	end

	-- The page moves on to the next one down, so nothing shows what is gone.
	local next_one = kit[list][math.min(at or 1, #kit[list])]
	local shown
	if kind == "weapon" and next_one then
		shown = forms.weapon(kit, next_one.id)
	elseif kind == "part" then
		shown = forms.part(kit, next_one and next_one.id, nil)
	elseif kind == "finish" then
		shown = forms.finish(kit, next_one and next_one.id)
	elseif kind == "build" then
		shown = { b_id = "", b_name = "", b_about = "" }
	elseif kind == "weapon" then
		shown = { w_id = "" }
	end
	return common.tell(arguments, PAGES[kind], common.say(`{entry.name or entry.id} is out of the kit.`, more), shown)
end
