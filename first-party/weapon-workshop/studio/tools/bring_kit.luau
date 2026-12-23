-- Brings a kit, or one weapon with its parts, from another game or from words
-- somebody wrote: new entries are added, and those the game has already are
-- kept or taken over, as the person says.

local Rules = require("game/rules")
local common = require("../common")
local kit_file = require("../kit_file")
local forms = require("../forms")
local game = require("../game")
local util = require("../util")

local LISTS = { "slots", "weapons", "parts", "finishes", "builds" }

-- What one of each list is called, and more than one where an s won't do.
local CALLED = { weapons = { "weapon" }, parts = { "part" }, finishes = { "finish", "finishes" }, builds = { "ready-made build" } }

-- How many of each list there are, as words: "2 weapons and 5 parts".
local function counted(counts): string?
	local out = {}
	for _, list in LISTS do
		if (counts[list] or 0) > 0 and CALLED[list] then
			table.insert(out, util.count(counts[list], CALLED[list][1], CALLED[list][2]))
		end
	end
	return if #out > 0 then util.join(out) else nil
end

function run(input)
	local arguments = input.arguments or {}
	local file = input.handed and input.handed.file
	local text = if type(file) == "table" and type(file.text) == "string" then file.text else util.given(arguments, "bring_text")
	if not text then
		error("Paste a kit first.", 0)
	end
	local theirs, why = kit_file.from_text(text)
	if not theirs then
		error(`That isn't a weapon kit: {why}`, 0)
	end
	for _, list in LISTS do
		theirs[list] = if type(theirs[list]) == "table" then theirs[list] else {}
	end
	-- One written by hand may leave its numbers out.
	for _, list in { "weapons", "parts", "finishes" } do
		for _, entry in theirs[list] do
			if type(entry) == "table" and entry.number == nil then
				entry.number = common.next_number(theirs, list)
			end
		end
	end
	for _, entry in Rules.check(theirs, 1) do
		if entry.level == "stops" and entry.rule ~= "no_weapons" then
			error(`That kit has a mistake in it: {entry.what} {entry.fix}`, 0)
		end
	end

	local ours, broken = common.read()
	if broken then
		error(`The weapon kit can't be read: {broken}`, 0)
	end
	local kit = if ours then util.copy(ours) else common.blank(theirs.name)
	kit.health = if ours then kit.health else theirs.health or kit.health
	-- Where the game has never numbered one of its own, theirs keep their
	-- numbers, so a code from the other game reads the same here.
	local keeps = {}
	for _, list in { "weapons", "parts", "finishes" } do
		keeps[list] = common.next_number(kit, list) == 1
	end
	local take_over = arguments.bring_over == true
	local added, changed, kept, bare = {}, {}, {}, 0
	local function more_of(counts, list)
		counts[list] = (counts[list] or 0) + 1
	end
	for _, list in LISTS do
		for _, entry in theirs[list] do
			local now, at = nil, nil
			for place, one in kit[list] do
				if one.id == entry.id then
					now, at = one, place
				end
			end
			if now and list == "slots" then
				continue
			elseif now and not take_over then
				more_of(kept, list)
				continue
			end
			entry = util.copy(entry)
			if list ~= "slots" and list ~= "builds" then
				-- A number is what saves and codes keep, so the game's own stays.
				if now then
					entry.number = now.number
				elseif not keeps[list] then
					entry.number = common.next_number(kit, list)
				end
			end
			if entry.look then
				-- The look of another game's object means nothing here, unless
				-- this game has it, or the workshop can draw it again.
				if now and now.look then
					entry.look = now.look
				elseif entry.look.object and not game.object(entry.look.object) and not entry.look.shape then
					entry.look = nil
				end
				if entry.look and entry.look.object and not game.object(entry.look.object) then
					bare += 1
				end
			end
			if entry.material and not game.has_material(entry.material) then
				entry.material = nil
			end
			if now then
				kit[list][at] = entry
				more_of(changed, list)
			else
				table.insert(kit[list], entry)
				more_of(added, list)
			end
		end
	end
	common.take(arguments, common.CORE)
	local more = {}
	local new, newer, same = counted(added), counted(changed), counted(kept)
	if new and newer then
		table.insert(more, `{newer} took the place of the game's own`)
	end
	if same then
		table.insert(more, `{same} the game has already stayed as {if string.match(same, "^1 [^,]*$") and not string.find(same, " and ") then "it was" else "they were"}`)
	end
	if bare > 0 then
		table.insert(more, `{bare} of them {if bare == 1 then "has" else "have"} no model here yet, so press Draw missing models on the Overview`)
	end
	common.join(more, common.save(kit, { reason = "Bring a weapon kit" }))
	local first = if new then `Brought {new}.` elseif newer then `Brought {newer} over the game's own.` else "Nothing in it is new here."
	local shown = { bring_text = "" }
	if #kit.weapons > 0 then
		for key, value in forms.weapon(kit, kit.weapons[#kit.weapons].id) do
			shown[key] = value
		end
	end
	return common.tell(arguments, "share", common.say(first, more), shown)
end
