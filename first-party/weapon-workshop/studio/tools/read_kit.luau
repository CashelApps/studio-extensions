-- The game's weapon kit as the workshop's pages list it: its weapons, parts,
-- finishes and ready-made builds with what each does in words, what is wrong
-- with it, and what the game still needs for players to use it.

local Rules = require("game/rules")
local bench_screen = require("../bench_screen")
local checking = require("../checking")
local common = require("../common")
local forms = require("../forms")
local game = require("../game")
local lettering = require("../lettering")
local rating = require("../rating")
local shaping = require("../shaping")
local standing = require("../standing")
local util = require("../util")

-- The most weapons told with their figures: a longer list is quicker to open
-- one by one.
local MOST_FIGURED = 40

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

-- What a game needs before a player can use the workshop, by step.
local function steps(kit)
	local gun, bench = game.count_of(common.KINDS.gun), game.count_of(common.KINDS.table)
	local player, playable = game.count_of(common.KINDS.player), game.count_with("player>0")
	local opens = player > 0 and game.scenes_say('"opens": "anywhere"')
	local screen = bench_screen.find(game)
	local rows = {
		{ id = "kit", done = kit ~= nil and #kit.weapons > 0, name = "Weapons",
			why = if kit and #kit.weapons > 0 then util.count(#kit.weapons, "weapon") .. " in the kit" else "Bring one the game has, or shape a new one" },
		{ id = "gun", done = gun > 0, name = "Weapon objects",
			why = if gun == 1 then "1 object in the game wears its parts" elseif gun > 1 then util.count(gun, "object") .. " in the game wear their parts" else "No object in the game is one of the kit's weapons" },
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
		{ id = "screen", done = screen ~= nil, name = "The workshop screen",
			why = if screen then `Players work in the {bench_screen.LOOKS[screen.options.look].name} look` else "Pick a look and add it" },
	}
	local by_id, done = {}, 0
	for _, row in rows do
		by_id[row.id] = { done = row.done, name = row.name, why = row.why, mark = if row.done then "Ready" else "To do" }
		done += if row.done then 1 else 0
	end
	return by_id, done, #rows
end

-- What the workshop's screen is like in this game, and what its players can
-- do with it, for the page that changes them.
local function screen()
	local found = bench_screen.find(game)
	local options = if found then found.options else {}
	local out = {
		there = found ~= nil,
		look = options.look or "",
		look_name = if found then bench_screen.LOOKS[options.look].name else "",
		accent = if found then options.colours and options.colours.accent or bench_screen.LOOKS[options.look].accent else "",
		level = options.level or "No levels: nothing waits for one",
		money = if options.money then `{options.money}, shown as {options.money_name or "money"}` else "No money: nothing costs any",
		level_kept = options.level ~= nil,
		money_kept = options.money ~= nil,
		player = false,
	}
	local held, look = lettering.held(), bench_screen.LOOKS[options.look or "field"]
	out.font_look = found ~= nil and options.font == nil
	out.font_game = options.font == lettering.GAME
	out.font_named = options.font ~= nil and not out.font_game
	out.font_words = if out.font_named then `Set in {options.font} now` else ""
	out.font_own = `{look.family}, a free font that goes with {look.name}`
	out.font_held = #held > 0
	out.font_theirs = "Whatever its other screens are set in"
	local settings = {}
	for _, player in game.players() do
		local _, on = game.behaviour_of(player, common.KINDS.player)
		if on and not out.player then
			out.player, settings = true, on.settings
		end
	end
	local opens, keeps = settings.opens or "bench", settings.keeps or "with_weapon"
	for _, word in { "bench", "anywhere", "never" } do
		out["opens_" .. word] = out.player and opens == word
	end
	for _, word in { "with_weapon", "with_player" } do
		out["keeps_" .. word] = out.player and keeps == word
	end
	-- Each as the player's behaviour starts it when nobody set it.
	for name, usual in { aims = true, walking = true, remembers = false } do
		local on = settings[name]
		if on == nil then
			on = usual
		end
		out[name] = out.player and on
		out[name .. "_off"] = out.player and not on
	end
	return out
end

-- How `weapon` shoots as it starts and how many parts go on it, in words, put
-- in its `row`.
local function figured(book, weapon, row)
	local stats = Rules.stats(book, Rules.start(book, weapon.id))
	local words = rating.words(Rules.figures(stats, book.health), stats)
	for _, name in { "kill", "a_second", "reach", "rounds" } do
		row[name] = words[name]
	end
	local fits = 0
	for _, slot in Rules.every_slot(book, weapon) do
		fits += #Rules.parts_for(book, weapon, slot)
	end
	row.fits = fits
end

function run(input)
	local arguments = input.arguments or {}
	local kit, why = common.read()
	local rows, done, all = steps(kit)
	local out = {
		steps = rows,
		steps_done = done,
		steps_all = all,
		steps_left = all - done,
		ready = done == all,
		state = if why then "broken" elseif not kit then "none" elseif #kit.weapons == 0 then "empty" else "ready",
		why = why or "",
		fresh = not why and (not kit or #kit.weapons == 0),
		going = kit ~= nil and #kit.weapons > 0,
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
		local row = {
			id = weapon.id,
			name = weapon.name or weapon.id,
			line = weapon.about or util.join(slots),
			slots = table.concat(slots, ", "),
			picked = weapon.id == arguments.w_id,
			shown = weapon.look ~= nil and weapon.look.object ~= nil,
		}
		-- A kit with a mistake in it still lists: that weapon goes without.
		if #out.weapons < MOST_FIGURED then
			pcall(figured, book, weapon, row)
		end
		table.insert(out.weapons, row)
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
	-- What the fitting room can put up: each weapon as it starts, then the
	-- ready-made builds of it.
	out.fittings = {}
	local open_build, open_weapon = util.given(arguments, "b_id"), util.given(arguments, "b_weapon")
	for _, weapon in kit.weapons do
		table.insert(out.fittings, {
			weapon = weapon.id,
			build = "",
			name = weapon.name or weapon.id,
			line = "As it starts",
			picked = not open_build and weapon.id == open_weapon,
		})
		for _, build in kit.builds do
			if build.weapon == weapon.id then
				local names = {}
				for _, slot in kit.slots do
					local part = build.parts and book.part[build.parts[slot.id]]
					if part then
						table.insert(names, part.name)
					end
				end
				table.insert(out.fittings, {
					weapon = weapon.id,
					build = build.id,
					name = build.name or build.id,
					line = `{weapon.name or weapon.id}{if #names > 0 then " with " .. string.lower(util.join(names)) else ""}`,
					picked = build.id == open_build,
				})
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

	-- What it says how to draw and the game has no model or picture of.
	local undrawn = 0
	for _, list in { kit.weapons, kit.parts } do
		for _, entry in list do
			if shaping.missing(entry) then
				undrawn += 1
			end
		end
	end
	out.undrawn = undrawn
	out.can_shape = shaping.can()
	out.has_stand = standing.find() ~= nil
	local weapon, part = common.find(kit, "weapons", arguments.w_id), common.find(kit, "parts", arguments.p_id)
	out.weapon_shaped = weapon ~= nil and weapon.look ~= nil and weapon.look.shape ~= nil
	out.part_shaped = part ~= nil and part.look ~= nil and part.look.shape ~= nil

	out.screen = screen()
	return out
end
