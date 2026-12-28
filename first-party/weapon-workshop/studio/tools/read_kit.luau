-- The game's weapon kit as the workshop's pages list it: its weapons, parts,
-- finishes and ready-made builds with what each does in words, what is wrong
-- with it, and what the game still needs for players to use it.

local Rules = require("game/rules")
local bench_screen = require("../bench_screen")
local checking = require("../checking")
local common = require("../common")
local forms = require("../forms")
local game = require("../game")
local holding = require("../holding")
local lettering = require("../lettering")
local rating = require("../rating")
local shaping = require("../shaping")
local standing = require("../standing")
local util = require("../util")

-- The most weapons told with their figures: a longer list is quicker to open
-- one by one.
local MOST_FIGURED = 40

-- What a game needs before a player can use the workshop, in order.
local STEPS = { "kit", "gun", "parts", "player", "bench", "screen" }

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
		older = found ~= nil and options.made ~= bench_screen.MADE,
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

-- The weapons a game brought with it, for a page that has none of its own
-- yet: whether there are any, what they are called and what pressing the
-- button does to them.
local function guns(fresh: boolean, flat: boolean)
	local names = {}
	for _, object in if fresh then holding.guns(flat) else {} do
		-- One built into the player's body, or a flat game's shooter, has no
		-- name of its own.
		local name = if object.player then "the player's own" else object.name
		if not util.has(names, name) then
			table.insert(names, name)
		end
	end
	local one = #names == 1
	return {
		any = #names > 0,
		none = #names == 0,
		count = #names,
		title = if #names == 0
			then ""
			elseif one then "Your game has a weapon already"
			else `Your game has {#names} weapons already`,
		names = util.capital(util.join(names)),
		button = if one then "Make it customisable" else "Make them customisable",
	}
end

-- Whether the colours the Colours page has open differ from the kit's own.
local function finish_changed(kit, arguments): boolean
	local finish = common.find(kit, "finishes", util.given(arguments, "f_id"))
	if not finish then
		return false
	end
	local kept = forms.finish(kit, finish.id)
	local now = table.clone(kept)
	for key in kept do
		if arguments[key] ~= nil then
			now[key] = arguments[key]
		end
	end
	return not util.same(forms.read_finish(finish, kept), forms.read_finish(finish, now))
end

-- The one thing the Weapons page asks for next, or nothing: models to draw, a
-- game that isn't ready for players yet, or a mistake in the kit.
local function note(out)
	local told = { any = false, draw = false, finish = false, fix = false, title = "", words = "" }
	local function say(kind: string, title: string, words: string)
		told.any, told[kind], told.title, told.words = true, true, title, words
	end
	if not out.going then
		return told
	end
	local what = if out.flat then "picture" else "model"
	if out.undrawn > 0 and out.can_shape then
		say("draw", if out.undrawn == 1 then `1 {what} isn't drawn yet` else `{out.undrawn} {what}s aren't drawn yet`, "")
	elseif not out.ready then
		local left = {}
		for _, id in STEPS do
			local step = out.steps[id]
			if not step.done then
				table.insert(left, step.why)
			end
		end
		say("finish", "Players can't use the workshop yet", table.concat(left, ". ") .. ".")
	elseif out.stop_count > 0 then
		for _, problem in out.problems do
			if problem.level == LEVELS.stops then
				say("fix", problem.what, problem.fix)
				break
			end
		end
	end
	return told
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
	-- The ready-made builds of the weapon that is open.
	out.builds = {}
	local open_weapon = common.find(kit, "weapons", util.given(arguments, "w_id"))
	for _, build in if open_weapon then kit.builds else {} do
		if build.weapon == open_weapon.id then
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
				line = if #names > 0 then util.capital(string.lower(util.join(names))) else "No parts on it",
			})
		end
	end
	out.no_builds = #out.builds == 0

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
	out.finish_unsaved = finish_changed(kit, arguments)

	out.guns = guns(out.fresh, out.flat)
	out.note = note(out)
	out.screen = screen()
	return out
end
