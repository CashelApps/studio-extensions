-- The game's weapon kit as the workshop's pages list it: its weapons, parts,
-- finishes and ready-made builds with what each does in words, what is wrong
-- with it, and what the game still needs for players to use it.

local Rules = require("game/rules")
local bench_screen = require("../bench_screen")
local checking = require("../checking")
local common = require("../common")
local forms = require("../forms")
local game = require("../game")
local shaping = require("../shaping")
local standing = require("../standing")
local util = require("../util")

local LEVELS = { stops = "Fix", look = "Look at" }

local function unlock_words(unlock): string
	local out = {}
	if unlock then
		if unlock.level then
			table.insert(out, `Level {unlock.level}`)
		end
		if unlock.price then
			table.insert(out, `Costs {unlock.price}`)
		end
		if unlock.find then
			table.insert(out, "Must be found")
		end
	end
	return if #out > 0 then table.concat(out, ", ") else "Free from the start"
end

local function options(list, none: string?)
	local out = {}
	if none then
		table.insert(out, { value = forms.NONE, label = none })
	end
	for _, entry in list or {} do
		table.insert(out, { value = entry.id, label = entry.name or entry.id })
	end
	return out
end

-- What a game needs before a player can use the workshop, one row a step.
local function steps(kit)
	local gun, bench = game.count_of(common.KINDS.gun), game.count_of(common.KINDS.table)
	local player, playable = game.count_of(common.KINDS.player), game.count_with("player>0")
	local opens = player > 0 and game.scenes_say('"opens": "anywhere"')
	local screen = bench_screen.find(game) ~= nil
	local rows = {
		{ id = "kit", done = kit ~= nil and #kit.weapons > 0, name = "Weapons",
			why = if kit and #kit.weapons > 0 then util.count(#kit.weapons, "weapon") .. " in the kit" else "Bring one the game has, or shape a new one" },
		{ id = "gun", done = gun > 0, name = "Weapon objects",
			why = if gun > 0 then util.count(gun, "object") .. " in the game wear their parts" else "No object in the game is one of the kit's weapons" },
		{ id = "parts", done = kit ~= nil and #kit.parts > 0, name = "Parts",
			why = if kit and #kit.parts > 0 then util.count(#kit.parts, "part") .. " to put on them" else "Shape a few, or add your own" },
		{ id = "player", done = player > 0, name = "The player",
			why = if player > 0 then "Can open the workshop and aim down sights"
				elseif playable > 0 then "Can't open the workshop yet"
				else "The game has no player character" },
		{ id = "bench", done = bench > 0 or opens, name = "Somewhere to work",
			why = if bench > 0 then util.count(bench, "workshop bench", "workshop benches")
				elseif opens then "Players open the workshop anywhere"
				else "Add a bench, or let players open it anywhere" },
		{ id = "screen", done = screen, name = "The workshop screen",
			why = if screen then "Players see the bench when they open it" else "Pick a look and add it" },
	}
	local done = 0
	for _, row in rows do
		row.icon = if row.done then "circleCheck" else "more"
		row.color = if row.done then "success" else "secondary"
		done += if row.done then 1 else 0
	end
	return rows, done
end

function run(input)
	local arguments = input.arguments or {}
	local kit, why = common.read()
	local rows, done = steps(kit)
	local out = {
		steps = rows,
		steps_done = done,
		steps_all = #rows,
		steps_left = #rows - done,
		ready = done == #rows,
		state = if why then "broken" elseif not kit then "none" elseif #kit.weapons == 0 then "empty" else "ready",
		why = why or "",
		flat = common.flat(),
	}
	kit = kit or common.blank(nil)
	local book = Rules.open(kit)

	out.name = kit.name or "Weapon kit"
	out.health = book.health
	out.weapon_count, out.part_count = #kit.weapons, #kit.parts
	out.finish_count, out.build_count = #kit.finishes, #kit.builds
	local summary = { util.count(#kit.weapons, "weapon") }
	for _, count in { { #kit.parts, "part" }, { #kit.finishes, "finish", "finishes" }, { #kit.builds, "ready-made build" } } do
		if count[1] > 0 then
			table.insert(summary, util.count(count[1], count[2], count[3]))
		end
	end
	out.summary = util.join(summary)

	-- Its lists.
	out.weapons = {}
	for _, weapon in kit.weapons do
		local slots = {}
		for _, slot in weapon.slots or {} do
			table.insert(slots, if book.slot[slot] then book.slot[slot].name else slot)
		end
		table.insert(out.weapons, {
			id = weapon.id,
			name = weapon.name or weapon.id,
			line = weapon.about or util.join(slots),
			slots = table.concat(slots, ", "),
			picked = weapon.id == arguments.w_id,
			shown = weapon.look ~= nil and weapon.look.object ~= nil,
		})
	end
	local only = forms.chosen(arguments.parts_in)
	local find = string.lower(util.given(arguments, "parts_find") or "")
	out.parts = {}
	for _, part in kit.parts do
		local chips = {}
		for _, chip in Rules.chips(part, nil) do
			table.insert(chips, chip.text)
		end
		local line = table.concat(chips, ", ")
		local slot = if book.slot[part.slot] then book.slot[part.slot].name else tostring(part.slot)
		local wanted = (not only or part.slot == only)
			and (find == "" or string.find(string.lower(`{part.name} {part.id} {slot} {line}`), find, 1, true) ~= nil)
		if wanted and #out.parts < 200 then
			table.insert(out.parts, {
				id = part.id,
				name = part.name or part.id,
				slot = slot,
				line = if line == "" then if part.for_looks then "Only for looks" else "Changes nothing yet" else line,
				unlock = unlock_words(part.unlock),
				picked = part.id == arguments.p_id,
				shown = part.look ~= nil and part.look.object ~= nil,
			})
		end
	end
	out.no_parts = #out.parts == 0
	out.finishes = {}
	for _, finish in kit.finishes do
		table.insert(out.finishes, {
			id = finish.id,
			name = finish.name or finish.id,
			line = unlock_words(finish.unlock),
			picked = finish.id == arguments.f_id,
		})
	end
	out.builds = {}
	for _, build in kit.builds do
		local weapon = book.weapon[build.weapon]
		local names = {}
		for _, slot in kit.slots do
			local part = build.parts and book.part[build.parts[slot.id]]
			if part then
				table.insert(names, part.name)
			end
		end
		table.insert(out.builds, {
			id = build.id,
			name = build.name or build.id,
			line = `{if weapon then weapon.name else build.weapon}{if #names > 0 then " with " .. string.lower(util.join(names)) else ""}`,
			picked = build.id == arguments.b_id,
		})
	end

	-- What the pages' lists to pick from hold.
	out.weapon_options = options(kit.weapons)
	out.slot_options = options(kit.slots)
	out.slot_filter = options(kit.slots, "Every slot")
	out.finish_options = options(kit.finishes, "As it is made")
	local fits, seen = {}, {}
	local function fit(value, label, about)
		if value and not seen[value] then
			seen[value] = true
			table.insert(fits, { value = value, label = label, description = about })
		end
	end
	for _, weapon in kit.weapons do
		fit(weapon.id, weapon.name or weapon.id, "This weapon")
	end
	for _, weapon in kit.weapons do
		fit(weapon.class, `Every {weapon.class} weapon`, "By class")
		for _, tag in weapon.tags or {} do
			fit(tag, `Tagged {tag}`, "By tag")
		end
	end
	out.fits_options = fits
	out.material_options = { { value = forms.NONE, label = "Its own" } }
	local materials = game.main().materials
	if type(materials) == "table" then
		local ids = {}
		for id, material in materials do
			table.insert(ids, if type(id) == "string" then id else material.id)
		end
		table.sort(ids)
		for at, id in ids do
			if at <= 200 then
				table.insert(out.material_options, { value = id, label = id })
			end
		end
	end

	-- What is wrong with it.
	out.problems = {}
	local stops = 0
	if out.state == "ready" then
		for _, entry in checking.all(kit, 40) do
			stops += if entry.level == "stops" then 1 else 0
			table.insert(out.problems, { level = LEVELS[entry.level], where = entry.where, what = entry.what, fix = entry.fix })
		end
	end
	out.problem_count = #out.problems
	out.stop_count = stops
	out.sound = out.state == "ready" and #out.problems == 0

	-- Models it says how to draw and the game doesn't have.
	local undrawn = 0
	for _, list in { kit.weapons, kit.parts } do
		for _, entry in list do
			local look = entry.look
			if look and look.shape and not (look.object and game.object(look.object)) then
				undrawn += 1
			end
		end
	end
	out.undrawn = if common.flat() then 0 else undrawn
	out.can_shape = shaping.can()
	out.has_stand = standing.find() ~= nil
	local open_weapon, open_part = common.find(kit, "weapons", arguments.w_id), common.find(kit, "parts", arguments.p_id)
	out.weapon_shaped = open_weapon ~= nil and open_weapon.look ~= nil and open_weapon.look.shape ~= nil
	out.part_shaped = open_part ~= nil and open_part.look ~= nil and open_part.look.shape ~= nil

	local found = bench_screen.find(game)
	out.has_screen = found ~= nil
	out.screen_look = if found then bench_screen.LOOKS[found.options.look].name else ""
	return out
end
