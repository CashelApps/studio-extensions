-- Gets a game ready for the workshop in one press, as far as it isn't yet:
-- its weapons become the kit's (or a first one is shaped), the player can
-- carry, aim and open the workshop, there is a bench to work at and the
-- workshop's screen is in the game. Pressed on a chosen object, it makes that
-- one a workshop weapon, and gets the rest ready too when no player can open
-- the workshop yet.

local Rules = require("game/rules")
local bench_screen = require("../bench_screen")
local common = require("../common")
local forms = require("../forms")
local game = require("../game")
local holding = require("../holding")
local lettering = require("../lettering")
local screens = require("../screens")
local shapes = require("../shapes")
local shaping = require("../shaping")
local util = require("../util")

-- Parts to start with, likeliest first.
local FIRST = { "dot", "quiet", "foregrip", "box_mag", "frame_stock", "brake", "light", "scope", "charm" }

-- The Studio draws eight models a run.
local MOST_DRAWN = 8

-- Whether `object` is a weapon a player holds or fires, so set-up can take it
-- without being asked: not a fist, a turret or a thing that is thrown.
local function held(object, held_ids, flat): boolean
	if game.behaviour_of(object, common.KINDS.gun) then
		return false
	end
	if flat then
		return object.player and game.behaviour_of(object, "shooter") ~= nil
	end
	local on, weapon = game.behaviour_of(object, "weapon")
	if not on then
		return false
	end
	local kind = weapon.settings.kind or "hitscan"
	if kind ~= "hitscan" and kind ~= "projectile" then
		return false
	end
	return held_ids[object.id] or object.player or game.behaviour_of(object, "holdable") ~= nil
end

local function chosen_objects(input, arguments, flat)
	local ids = util.words(arguments.objects)
	if not ids and input.handed and type(input.handed.object) == "string" then
		ids = { input.handed.object }
	end
	local out = {}
	if ids then
		for _, id in ids do
			local object = game.object(id)
			if not object then
				error(`The game has no object called {id}.`, 0)
			end
			table.insert(out, object)
		end
		return out, true
	end
	local held_ids = {}
	for _, object in game.objects() do
		local _, pack = game.behaviour_of(object, "pack")
		for _, name in { "holds_1", "holds_2", "holds_3" } do
			if pack and type(pack.settings[name]) == "string" then
				held_ids[pack.settings[name]] = true
			end
		end
	end
	for _, object in game.objects() do
		if held(object, held_ids, flat) then
			table.insert(out, object)
		end
	end
	return out, false
end

function run(input)
	local arguments = input.arguments or {}
	local flat = common.flat()
	-- A game with no level says so before anything is made.
	common.scene()
	local kit, why = common.read()
	if why then
		error(`The weapon kit can't be read: {why}`, 0)
	end
	kit = if kit then util.copy(kit) else common.blank(util.given(arguments, "name"))
	local first = #kit.weapons == 0
	local objects, asked = chosen_objects(input, arguments, flat)
	-- Whether to get the rest of the game ready: the player, a bench and the
	-- screen.
	local whole = not asked or (arguments.player ~= false and game.count_of(common.KINDS.player) == 0)
	local edits, taken, did, more = {}, {}, {}, {}
	local parts = table.clone(common.CORE)
	if flat then
		table.insert(parts, "blaster")
	end
	common.take(arguments, parts)

	local can = shaping.can()
	-- A gun built into a player's body becomes a thing in their hand.
	local built_in, whose = nil, nil
	if not flat and can then
		local rest = {}
		for _, object in objects do
			local on, weapon = nil, nil
			if object.player then
				on, weapon = holding.built_in(object)
			end
			if on then
				built_in, whose = built_in or weapon, whose or object.name
				holding.put_away(edits, object, on)
			else
				table.insert(rest, object)
			end
		end
		objects = rest
	end

	-- The game's own weapons.
	local names = {}
	for _, object in objects do
		if game.behaviour_of(object, common.KINDS.gun) then
			if asked then
				table.insert(more, `{object.name} is a workshop weapon already`)
			end
			continue
		end
		local entry = holding.from_object(kit, object)
		for _, id in entry.slots do
			if not common.find(kit, "slots", id) then
				for _, slot in shapes.SLOTS do
					if slot.id == id then
						table.insert(kit.slots, { id = id, name = slot.name })
					end
				end
			end
		end
		if object.player and entry.look then
			-- The player is the weapon's holder and never its look.
			entry.look = nil
		end
		table.insert(kit.weapons, entry)
		if flat then
			holding.flat(edits, taken, object, entry)
			if can and shaping.drawn() < 2 then
				-- A picture of it for the bench, of a kind that fires as it does.
				shaping.weapon(kit, {
					kind = holding.kind_for(entry.stats),
					style = util.given(arguments, "style"), seed = studio.random(1, 9999), later = true,
				}, edits, taken, entry)
			end
		else
			if not game.behaviour_of(object, "weapon") then
				common.join(edits, common.behave(object, "weapon", "weapon", common.settings_of(Rules.base(entry))))
				if not object.player then
					common.join(edits, common.behave(object, "holdable", "holdable", nil))
				end
			end
			common.join(edits, common.behave(object, common.KINDS.gun, "workshop", { weapon = entry.id }))
		end
		table.insert(names, entry.name)
	end
	if #names > 0 then
		table.insert(did, `{util.join(names)} {if #names == 1 then "takes" else "take"} parts and finishes now.`)
	end

	-- Or a first one shaped for it.
	local kind = forms.chosen(arguments.shape) or (built_in and holding.kind_for(common.stats_of(built_in.settings)))
	local bench_wanted = arguments.opens ~= "anywhere" and arguments.opens ~= "never" and whole and game.count_of(common.KINDS.table) == 0
	if #kit.weapons == 0 and not kind and not asked and (can or flat) then
		kind = "rifle"
	end
	if kind then
		if not flat and not can then
			error("This Studio can't draw models, so it can't shape a weapon. Update Cashel Studio, or choose one of the game's own objects and press Make it customisable.", 0)
		end
		local weapon = shaping.weapon(kit, {
			kind = kind, style = util.given(arguments, "style"), name = util.given(arguments, "weapon_name"),
			seed = tonumber(arguments.seed) or studio.random(1, 9999), settings = built_in and built_in.settings,
		}, edits, taken)
		table.insert(did, if built_in then `The gun built into {whose} is {weapon.name} now, a thing in its hand with the numbers it had.`
			elseif can then `{weapon.name} is shaped.`
			else `{weapon.name} is in the kit.`)
		for _, line in holding.give(edits, weapon, flat, taken) do
			table.insert(did, line .. ".")
		end
	end
	if #kit.weapons == 0 then
		error("No object in the game is a weapon a player holds. Choose one and press Make it customisable, or shape a new one.", 0)
	end

	-- Somewhere to work, drawn before the parts: they can wait for a second
	-- press and it can't.
	if bench_wanted then
		shaping.bench(kit, edits, taken, 0, util.given(arguments, "style"))
	end

	-- Its letters too: a game with no font shows no words on its screens.
	local screen, letters = nil, nil
	if whole and not bench_screen.find(game) then
		screen = {
			look = util.given(arguments, "look") or screens.look_for(shaping.style(kit, util.given(arguments, "style"))),
			font = if #lettering.held() > 0 then lettering.GAME else nil,
			flat = flat,
		}
		letters = screens.letters(screen)
	end

	-- A few parts, so there is something to put on.
	if #kit.parts == 0 and arguments.parts ~= false and (can or flat) then
		local open = {}
		for _, weapon in kit.weapons do
			for _, slot in weapon.slots do
				open[slot] = true
			end
		end
		local first_shape = kit.weapons[1].look and kit.weapons[1].look.shape
		local made, left = {}, {}
		for _, part in FIRST do
			local shape = shapes.part_kind(part)
			if open[shape.slot] and #made < 5 and (not can or shaping.drawn() < MOST_DRAWN) then
				if first_shape and first_shape.kind == "ray" and part == "box_mag" then
					shape = shapes.part_kind("cell")
				end
				local entry, done = shaping.part(kit, {
					kind = shape.id, style = util.given(arguments, "style"), seed = studio.random(1, 9999), later = true,
				}, edits, taken)
				table.insert(made, string.lower(entry.name))
				if can and not done then
					table.insert(left, entry.name)
				end
			end
		end
		if #made > 0 then
			table.insert(did, `There {if #made == 1 then "is" else "are"} {util.count(#made, "part")} to try on it: {util.join(made)}.`)
		end
		table.insert(more, shaping.left(left))
	end
	if #kit.finishes == 0 then
		shaping.first_finishes(kit, shaping.style(kit, util.given(arguments, "style")), 3)
	end

	-- The player.
	if whole or arguments.player == true then
		local players = game.players()
		local settings = {}
		if arguments.opens then
			settings.opens = arguments.opens
		end
		local before = game.count_of(common.KINDS.player)
		for _, player in players do
			common.join(edits, holding.player(player, settings))
		end
		if #players > 0 then
			common.join(edits, common.controls(if flat then { "workshop", "workshop_here", "fire", "reload" } else { "workshop", "workshop_here", "aim", "fire", "reload" }))
			if not flat then
				holding.eyes(edits)
			end
			if before < #players then
				table.insert(did, `The player can open the workshop{if flat then "" else " and aim down sights"}.`)
			end
		else
			table.insert(more, "The game has no player yet, so set up again once it has one")
		end
	end

	-- How their body holds a weapon, where their model has moves for it.
	if not flat then
		local moved = 0
		for _, weapon in kit.weapons do
			local object = weapon.look and weapon.look.object and game.object(weapon.look.object)
			local on, now = nil, nil
			if object then
				on, now = game.behaviour_of(object, "weapon")
			end
			local moves = common.gun_moves(weapon.class)
			if on and moves and (now.settings.clips or "") == "" then
				common.join(edits, common.behave(object, "weapon", on, { clips = moves }))
				moved += 1
			end
		end
		if moved > 0 then
			table.insert(did, `The player's body holds, aims and reloads {if moved == 1 then "it" else "them"} with its own moves.`)
		end
		local _, without = common.gun_moves()
		if without then
			table.insert(more, `{without}'s model has no moves for holding a gun, so seen from outside its arm hangs at its side: ask your assistant to add them, then set up again`)
		end
	end

	if bench_wanted then
		table.insert(did, "A workshop bench stands near where they start.")
	end

	common.join(more, common.save(kit, { edits = edits, reason = "Set up the weapon workshop" }))

	-- The screen last, as it is drawn from the finished kit.
	if screen then
		common.join(more, screens.add(kit, screen, nil, letters))
		table.insert(did, "The workshop's screen is in the game.")
	end

	if #did == 0 then
		return common.tell(arguments, "overview", common.say("Everything was set up already.", more))
	end
	local shown = forms.weapon(kit, kit.weapons[#kit.weapons].id)
	local book = first and common.book(kit)
	if book then
		-- The first time, no page opens empty: a part, a finish and the weapon
		-- as it starts are up on theirs.
		for _, fields in {
			kit.parts[1] and forms.part(kit, kit.parts[1].id) or {},
			kit.finishes[1] and forms.finish(kit, kit.finishes[1].id) or {},
			forms.build(kit, book, nil, Rules.start(book, shown.w_id)),
		} do
			for key, value in fields do
				shown[key] = value
			end
		end
	end
	return common.tell(arguments, "overview", common.say(table.concat(did, " "), more), shown)
end
