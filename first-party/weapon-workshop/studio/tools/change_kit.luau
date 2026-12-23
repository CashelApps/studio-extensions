-- Writes many of the kit's entries at once: the assistant's way to make a
-- whole armoury, or to change one number of twenty parts, in one step. Each
-- entry is found by its id and only what is given of it changes; one with a
-- new id is added.

local Rules = require("game/rules")
local common = require("../common")
local util = require("../util")

local LISTS = { "slots", "weapons", "parts", "finishes", "builds" }

-- What is changed key by key. Anything else given replaces what was there.
local INSIDE = { stats = true, changes = true, mounts = true, unlock = true, look = true, starts = true, colours = true, parts = true }

local NONE = "none"

local function over(now, given, deep: number)
	for key, value in given do
		if value == NONE then
			now[key] = nil
		elseif type(value) == "table" and value[1] == nil and next(value) ~= nil and type(now[key]) == "table" and deep < 3 and (INSIDE[key] or deep > 0) then
			over(now[key], value, deep + 1)
		else
			now[key] = util.copy(value)
		end
	end
end

function run(input)
	local arguments = input.arguments or {}
	local kit, why = common.read()
	if why then
		error(`The weapon kit can't be read: {why}`, 0)
	end
	kit = if kit then util.copy(kit) else common.blank(nil)
	local added, changed, gone = {}, {}, {}

	-- Out first, so an id can be used again in the same step.
	local remove = arguments.remove or {}
	for _, list in LISTS do
		for _, id in remove[list] or {} do
			local entry, at = common.need_entry(kit, list, id)
			table.remove(kit[list], at)
			table.insert(gone, entry.name or entry.id)
		end
	end
	for _, name in { "name", "health" } do
		if arguments[name] ~= nil then
			kit[name] = arguments[name]
		end
	end
	for _, list in LISTS do
		for at, given in arguments[list] or {} do
			if type(given) ~= "table" or type(given.id) ~= "string" then
				error(`{list} {at} has no id.`, 0)
			end
			local now
			for _, entry in kit[list] do
				if entry.id == given.id then
					now = entry
				end
			end
			given = util.copy(given)
			-- Numbers are the kit's to give: saves and codes keep them.
			given.number = nil
			if now then
				over(now, given, 0)
				table.insert(changed, now.name or now.id)
			else
				now = { id = given.id }
				if list ~= "slots" and list ~= "builds" then
					now.number = common.next_number(kit, list)
				end
				over(now, given, 0)
				if not now.name then
					local name = string.gsub(given.id, "_", " ")
					now.name = string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
				end
				if list == "weapons" then
					now.stats, now.slots, now.starts = now.stats or {}, now.slots or {}, now.starts or {}
				elseif list == "builds" then
					now.parts = now.parts or {}
				end
				table.insert(kit[list], now)
				table.insert(added, now.name)
			end
		end
	end
	if #added + #changed + #gone == 0 and arguments.name == nil and arguments.health == nil then
		error("Give at least one entry to add, change or remove.", 0)
	end

	common.take(arguments, common.CORE)
	local edits = {}
	for _, weapon in kit.weapons do
		common.join(edits, common.follow_weapon(weapon, nil))
	end
	local more = {}
	for _, pair in { { added, "Added" }, { changed, "Changed" }, { gone, "Took out" } } do
		local names = pair[1]
		if #names > 0 then
			table.insert(more, `{pair[2]} {if #names > 12 then util.count(#names, "entry", "entries") else util.join(names)}`)
		end
	end
	common.join(more, common.save(kit, { edits = edits, reason = util.given(arguments, "reason") or "Change the weapon kit" }))
	local bare, flat = 0, common.flat()
	for _, list in { "weapons", "parts" } do
		for _, entry in kit[list] do
			if not entry.look or not (if flat then entry.look.picture else entry.look.object) then
				bare += 1
			end
		end
	end
	if bare > 0 then
		table.insert(more, `{util.count(bare, "weapon or part", "weapons and parts")} {if bare == 1 then "has" else "have"} no {if flat then "picture" else "model"}: give each a look.shape and run draw_missing, or a {if flat then "look.picture" else "look.object"} of the game's own`)
	end
	local first = `The kit has {util.count(#kit.weapons, "weapon")} and {util.count(#kit.parts, "part")}.`
	local answer = common.tell(arguments, "overview", common.say(first, more))
	local problems = {}
	for _, entry in Rules.check(kit, 12) do
		if entry.rule ~= "no_weapons" then
			table.insert(problems, `{entry.what} {entry.fix}`)
		end
	end
	answer.look_at = if #problems > 0 then problems else nil
	return answer
end
