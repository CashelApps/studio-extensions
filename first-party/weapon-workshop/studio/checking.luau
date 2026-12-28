-- What is wrong with a game's workshop: the kit's own mistakes, as the rules
-- find them, and where the game and the kit no longer agree.

local Rules = require("game/rules")
local common = require("./common")
local game = require("./game")
local states = require("./states")

local checking = {}

local function add(out, level: string, rule: string, where: string, what: string, fix: string)
	table.insert(out, { level = level, rule = rule, where = where, what = what, fix = fix })
end

-- Whether the kit has a part or a finish `id`.
local function given(book, id): boolean
	return book.part[id] ~= nil or book.finish[id] ~= nil
end

--- Each thing wrong, `{ level, rule, where, what, fix }`, those that stop the
--- workshop from working first, at most `most`.
function checking.all(kit, most: number)
	local out = Rules.check(kit, most)
	for _, entry in out do
		if entry.level == "stops" and entry.rule ~= "no_weapons" then
			-- The rest reads the kit by id, which only helps once it is right.
			return out
		end
	end
	local book = Rules.open(kit)
	local stops, looks = {}, {}
	for _, list in { "weapons", "parts" } do
		for _, entry in kit[list] do
			local look = entry.look
			for _, key in { "object", "second" } do
				if look and look[key] and not game.object(look[key]) then
					local fix = if look.shape then "Press Draw them on the Weapons page." else "Choose another object for it, or put that one back."
					add(looks, "look", "no_object", entry.id, `{entry.name or entry.id} looks like the object {look[key]}, which the game doesn't have.`, fix)
					break
				end
			end
		end
	end
	for _, object in game.objects() do
		local _, gun = game.behaviour_of(object, common.KINDS.gun)
		local named = gun and gun.settings.weapon
		if named and named ~= "" and not book.weapon[named] then
			add(stops, "stops", "no_weapon", object.id, `{object.name} is a weapon called {named}, which the kit doesn't have.`, "Choose one of the kit's weapons for it, or take its Workshop weapon behaviour off.")
		end
		local _, find = game.behaviour_of(object, common.KINDS.find)
		if find and not given(book, find.settings.gives or "") then
			local gives = find.settings.gives or ""
			add(stops, "stops", "no_find", object.id,
				if gives == "" then `{object.name} gives no part or finish yet.` else `{object.name} gives {gives}, which the kit doesn't have.`,
				"Choose a part or a finish for it to give, or delete it.")
		end
		local _, player = game.behaviour_of(object, common.KINDS.player)
		for _, name in { "level_from", "money_from" } do
			local from = player and player.settings[name]
			local component = from and string.match(from, "^([%w_]+)%.[%w_]+$")
			if from and from ~= "" and not (component and game.declares(component)) then
				add(stops, "stops", "no_state", object.id,
					`{object.name} keeps its {if name == "level_from" then "level" else "money"} in {from}, which the game doesn't declare.`,
					"Name a field of the game's shared state on the Players' screen page, such as hero.level.")
			end
		end
	end
	if #states.lacking({ "gun", "player", "part", "blaster" }) > 0 then
		add(stops, "stops", "no_memory", "game", "The game doesn't have all its weapons need to remember, so they can't change in play.", "Press Finish setting up on the Weapons page (set_up) to give it back.")
	end
	local all = {}
	for _, list in { stops, out, looks } do
		for _, entry in list do
			if #all < most then
				table.insert(all, entry)
			end
		end
	end
	return all
end

return checking
