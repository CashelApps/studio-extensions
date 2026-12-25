-- The show tool: lays out what one of the window's live views plays, on a
-- copy of the game the Studio throws away. An ability is used on straw
-- dummies again and again, an item lies as it drops at each rarity, a chest
-- gives what a loot table holds, a class uses all it knows, the game's own
-- screens open in a look. What the open forms say counts, saved or not.
local Begin = require("./begin")
local Change = require("./change")
local Heroes = require("./heroes")
local Looks = require("./screens/looks")
local Practice = require("./practice")
local Rules = require("game/rules")
local Things = require("./things")
local Trials = require("./trials")
local Unsaved = require("./unsaved")
local Write = require("./screens/write")
local game = require("./game")
local util = require("./util")

-- How much of its reach an ability is shown at, and how near and far that
-- may be, so a view is neither cramped nor mostly floor.
local SHARE, NEAR, FAR = 0.6, 2.4, 5.5

-- What the page's forms are on, for each kind of view.
local SECTION = { ability = "abilities", item = "items", loot = "loot", class = "classes" }

-- The share of the hero's own health its dummies have: enough to last a few
-- hits, and little enough for each to show.
local TOUGH = 0.5
local AS_TOUGH = "on straw dummies with half as much health"

-- How a hero with nothing to aim at stands, turned to whoever looks.
local FACING = 160

-- How long before an ability is used or a chest opens, and how long after
-- it is over the next turn begins.
local LEAD, REST = 0.9, 2.2

local function health_of(B, class: string?, level: number, tough: number): number
	local sheet = Rules.sheet(B, { level = level, class = class })
	return math.max(1, Rules.driven(B, sheet, "max_health", 100) * tough)
end

-- In a flat game who stands lower in the picture is nearer, and so is made
-- last to be drawn over the others.
local function in_front(spots)
	table.sort(spots, function(a, b)
		return a[2] > b[2]
	end)
end

-- Where the dummies stand for an ability, each `{ x, y }` from its user:
-- `y` is away from the viewer in 3D and up the picture in a flat game.
-- Answers them and where it is aimed.
local function places(ability, used, flat: boolean, side_on: boolean)
	local far = math.clamp(used.reach * SHARE, NEAR, FAR)
	local radius = math.max(used.radius, 0.5)
	local kind = ability.kind
	if side_on then
		-- On one line, as everyone in such a game stands on the ground.
		if kind == "around" then
			local out = math.clamp(radius * 0.7, 1.3, 4)
			return { { out, 0 }, { -out, 0 } }, { out, 0 }
		end
		local many = if kind == "chain" then math.clamp(used.jumps + 1, 2, 4) elseif kind == "area" or used.radius > 0 or used.pierces > 0 then 3 else 1
		local gap = math.clamp(if used.radius > 0 then used.radius * 0.7 else 1.5, 1.2, 2.2)
		local out = {}
		for i = 1, many do
			table.insert(out, { far + (i - 1) * gap, 0 })
		end
		return out, { out[if kind == "area" and many > 1 then 2 else 1][1], 0 }
	end
	if kind == "around" then
		local out = math.clamp(radius * 0.72, 1.4, 5)
		local all = {}
		for _, degrees in { 8, 82, 160, 236, 305 } do
			local angle = math.rad(degrees)
			table.insert(all, { math.cos(angle) * out, math.sin(angle) * out })
		end
		return all, { out, 0 }
	elseif kind == "cone" then
		far = math.clamp(used.reach * 0.7, 1.8, FAR)
		local half = math.rad(math.min(ability.angle, 150)) / 2 * 0.62
		local all = {}
		for _, side in { 0, 1, -1 } do
			table.insert(all, { math.cos(half * side) * far, math.sin(half * side) * far })
		end
		return all, { far, 0 }
	elseif kind == "chain" then
		local gap = math.clamp((if used.radius > 0 then used.radius else used.reach * 0.6) * 0.6, 1.5, 2.6)
		far = math.clamp(used.reach * 0.6, NEAR, 6)
		local all = {}
		for i = 1, math.clamp(used.jumps + 1, 2, 5) do
			table.insert(all, { far + (i - 1) * gap * 0.75, (if i % 2 == 0 then 1 else -1) * gap * 0.4 })
		end
		return all, all[1]
	elseif kind == "area" then
		far = math.clamp(used.reach * SHARE, radius + 1.2, FAR)
		local out = math.clamp(radius * 0.55, 0.8, 3)
		return { { far + out, out * 0.2 }, { far - out * 0.6, out * 0.85 }, { far - out * 0.5, -out * 0.8 } }, { far, 0 }
	elseif kind == "dash" then
		return { { far * 0.55, 0 }, { far + 0.6, 0.5 } }, { far, 0 }
	elseif kind == "summon" then
		return { { 5, 0.9 }, { 5.4, -1 } }, { 5, 0 }
	elseif kind == "shot" and used.shots > 1 then
		local all = {}
		local fan = math.rad(ability.spread)
		local many = math.min(used.shots, 5)
		for i = 1, many do
			local angle = (i - (many + 1) / 2) * fan
			if math.abs(math.sin(angle) * far) < 4.5 then
				table.insert(all, { math.cos(angle) * far, math.sin(angle) * far })
			end
		end
		return all, { far, 0 }
	elseif used.radius > 0 then
		local out = math.clamp(radius * 0.6, 0.9, 2.4)
		return { { far, 0 }, { far + out * 0.6, out }, { far + out * 0.7, -out * 0.9 } }, { far, 0 }
	elseif used.pierces > 0 then
		local all = {}
		for i = 0, math.min(used.pierces, 3) do
			table.insert(all, { far * 0.7 + i * 1.6, 0 })
		end
		return all, { far, 0 }
	end
	return { { far, 0 } }, { far, 0 }
end

-- How long an ability goes on for, what it leaves behind no longer than
-- `most`.
local function takes(used, most: number): number
	local kind = used.entry.kind
	local lasts = if used.lasts > 0 then used.lasts elseif kind == "summon" then most else 0
	return used.cast + (if kind == "area" or kind == "summon" then math.min(lasts, most) else 0)
end

-- Why a hero can't pay for an ability even with a full bar, or nil when it can.
local function short_of(B, sheet, used): string?
	local cost = math.floor(used.cost + 0.5)
	if cost <= 0 or not used.bar or not table.find(Rules.bars(B), used.bar) then
		return nil
	end
	local most = math.floor(Rules.driven(B, sheet, "max_bar", 100, used.bar) + 0.5)
	return if cost > most then `it costs {cost} {used.bar} and its bar holds {most}` else nil
end

-- An ability on straw dummies.
local function show_ability(ground, B, id: string, level: number?)
	local ability = B.by.abilities[id]
	if not ability then
		error("Pick an ability first.", 0)
	end
	local user, class = Unsaved.user_of(B, ability)
	user.level = math.clamp(level or user.level, 1, B.levels.most)
	local sheet = Rules.sheet(B, user)
	local used = Rules.ability(B, sheet, id)
	local friends = ability.targets == "friends"
	local spots, aim = {}, { 1, 0 }
	if ability.kind == "self" then
		if used.radius > 0 then
			local out = math.clamp(used.radius * 0.6, 1.4, 3)
			spots = if ground.side_on then { { out, 0 }, { -out, 0 } } else { { out, 0.7 }, { -out * 0.8, 0.9 } }
		end
		friends = true
	elseif ability.kind == "own" or Rules.peaceful(B) then
		-- Nobody is struck: where it goes is all there is to show.
		aim = { math.min(used.reach, 5) * 0.7, 0 }
	else
		spots, aim = places(ability, used, ground.flat, ground.side_on)
	end
	-- The middle of it all is the middle of the picture, where in a flat game
	-- a dummy stands up from its foot.
	local tall = if ground.flat then 2.6 else 0.7
	local wide = if #spots == 0 then math.clamp(used.radius, 1, 4) else 1
	local left, right, near, away = -wide, math.max(wide, if #spots == 0 then aim[1] + 1 else 0), -wide * 0.8, wide * 0.8
	for _, spot in spots do
		left, right = math.min(left, spot[1] - 0.9), math.max(right, spot[1] + 0.9)
		near, away = math.min(near, spot[2] - 0.7), math.max(away, spot[2] + tall)
	end
	local cx, cy = (left + right) / 2, (near + away) / 2
	if ground.side_on then
		cy = 0
	end
	local z = if ground.flat then 1 else -1
	if ground.flat then
		in_front(spots)
	end
	ground:mat(right - left + 0.8, away - near + 0.8)
	ground:hero(-cx, -cy * z, { class = user.class, level = user.level, ranks = user.ranks, begins = if ability.heals then 0.35 else nil })
	local health = health_of(B, user.class, user.level, if friends then 1 else TOUGH)
	for i, spot in spots do
		ground:dummy(spot[1] - cx, (spot[2] - cy) * z, { health = health, friend = friends, begins = if ability.heals then 0.3 else 1, turn = -28 + (i * 37 % 23) - 8 })
	end
	local at
	if ground.flat then
		at = { aim[1] - cx, (aim[2] - cy) + (if ground.side_on then 1 else 0), 0 }
	else
		at = { aim[1] - cx, 1, -(aim[2] - cy) }
	end
	local plan = { plays = "abilities", every = LEAD + takes(used, 8) + REST, lead = LEAD, uses = { { id = id, at = at } } }
	local who = `A level {user.level} {if class then class.name else "hero"}`
	local short = short_of(B, sheet, used)
	if short then
		return plan, `{who} can't use {ability.name} yet: {short}.`
	end
	return plan, `{who} uses {ability.name}{if #spots == 0 then "" elseif friends then (if ability.heals then " on hurt friends" else " beside friends") else " " .. AS_TOUGH}, over and over.`
end

-- The numbers of a piece at one rarity, the same each time it is laid out.
local function piece(B, item, rarity, level: number)
	local seed = rarity.n * 7919 + #item.id * 131
	local only = table.clone(B)
	only.rarities = { rarity }
	return Rules.roll_gear(only, item.id, level, 0, nil, function()
		seed = (seed * 48271) % 2147483647
		return seed / 2147483647
	end)
end

-- Where the pieces of a row stand and which of `lines` lines each name is
-- written on, so that no name touches the next: the pieces no nearer each
-- other than `APART`, and further where their names are long. The Studio
-- writes a name as big in a near view as in a far one, so `LETTER` and
-- `PLATE`, a letter's width and its plate's edges, are what they come to where
-- a full row fills a page's view.
local MOST_LAID, APART = 8, 1.25
local LETTER, PLATE, CLEAR, ONE_LINE = 0.19, 0.16, 0.2, 8
local function spread(count: number, names, lines: number)
	local at, halves = {}, {}
	local left, right = 0, 0
	for i = 1, count do
		local name = if names[i] then names[i].name else ""
		halves[i] = ((utf8.len(name) or #name) * LETTER + PLATE) / 2
		local x = if i == 1 then 0 else at[i - 1] + APART
		if i > lines then
			x = math.max(x, at[i - lines] + halves[i - lines] + halves[i] + CLEAR)
		end
		at[i] = x
		local out = math.max(APART / 2, halves[i])
		left, right = math.min(left, x - out), math.max(right, x + out)
	end
	for i = 1, count do
		at[i] -= (left + right) / 2
	end
	return at, right - left
end

-- Items as they drop, side by side: `lays` is `{ item, count, numbers }`
-- for each, `names` what is written by it. Names stand before their pieces,
-- where no light falls on them, and over them in a game seen from the side.
-- More than fit on a line take two, and the view leaves the foot of the
-- picture free for the Studio's own buttons.
local function lay_out(ground, lays, names)
	local count, lines = #lays, 1
	local across, wide = spread(count, names, 1)
	if wide > ONE_LINE and count > 2 then
		lines = 2
		across, wide = spread(count, names, 2)
	end
	wide = math.max(wide + 0.4, 2.6)
	ground:aside()
	if not ground.flat then
		ground:mat(wide, 1.9, 2, if lines == 1 then 0.75 else 1.85)
	elseif ground.side_on then
		ground:mat(wide, 2.2, if lines == 1 then 1.65 else 2.25)
	else
		ground:mat(wide, 2.2, nil, if lines == 1 then 0.3 else 1.15)
	end
	local drawings = {}
	for i, one in lays do
		local x, line = across[i], (i - 1) % lines
		one.at = if ground.flat then { x, if ground.side_on then 0.45 else 0.2, 0 } else { x, 0.12, -0.15 }
		if names[i] then
			local at
			if not ground.flat then
				at = { x, 0.05 - line * 0.75, 0.7 }
			elseif ground.side_on then
				at = { x, 1.42 + line * 0.6, 0 }
			else
				at = { x, -0.75 - line * 0.6, 0 }
			end
			table.insert(drawings, { kind = "label", at = at, text = names[i].name, colour = names[i].colour })
		end
	end
	return { plays = "row", every = 6, lead = 0, lays = lays }, drawings
end

-- A piece of gear at every rarity it comes in, or one of anything else.
local function show_item(ground, B, id: string, level: number?)
	local item = B.by.items[id]
	if not item then
		error("Pick an item first.", 0)
	end
	level = math.max(1, level or math.max(5, item.needs_level))
	local lays, names = {}, {}
	if item.gear then
		for _, rarity in B.rarities do
			if (item.rarity == nil or item.rarity == rarity.id) and #lays < MOST_LAID then
				table.insert(lays, { item = id, count = 1, numbers = piece(B, item, rarity, level) })
				table.insert(names, rarity)
			end
		end
	end
	if #lays == 0 then
		table.insert(lays, { item = id, count = 1 })
	end
	local plan, drawings = lay_out(ground, lays, names)
	return plan, if #lays > 1 then `{item.name} as it drops at each rarity.` else `{item.name} as it drops.`, drawings
end

-- Every rarity side by side, each on the first piece of gear that can be it.
local function show_rarities(ground, B, level: number?)
	local lays, names = {}, {}
	for _, rarity in B.rarities do
		if #lays < MOST_LAID then
			for _, item in B.items do
				if item.gear and (item.rarity == nil or item.rarity == rarity.id) then
					table.insert(lays, { item = item.id, count = 1, numbers = piece(B, item, rarity, math.max(1, level or 5)) })
					table.insert(names, rarity)
					break
				end
			end
		end
	end
	if #lays == 0 then
		error("The book needs a rarity and a piece of gear to show it on.", 0)
	end
	local plan, drawings = lay_out(ground, lays, names)
	return plan, "Gear of each rarity as it drops.", drawings
end

-- A chest that opens again and again on what one roll of a table gives.
local function show_loot(ground, B, id: string, level: number?, luck: number?)
	local loot = B.by.loot[id]
	if not loot then
		error("Pick a loot table first.", 0)
	end
	level = math.max(1, level or 10)
	local places = {}
	local flat, side_on = ground.flat, ground.side_on
	ground:aside()
	-- From the middle out, a row before a row.
	for row = 0, if side_on then 0 else 2 do
		for i = 0, if side_on then 6 else 4 do
			local out = math.ceil(i / 2) * (if i % 2 == 1 then -1 else 1) * 1.05
			if side_on then
				table.insert(places, { 1.7 + i * 1, 0.45, 0 })
			elseif flat then
				table.insert(places, { out, -0.5 - row * 0.9, 0 })
			else
				table.insert(places, { out, 0.12, 0.25 + row * 0.9 })
			end
		end
	end
	if side_on then
		ground:mat(10.4, 2, 1.9)
		for _, at in places do
			at[1] -= 3.9
		end
		ground:chest(-3.9, 0)
	else
		ground:mat(5.6, 3.6, 1.6, 0.6)
		ground:chest(0, if flat then 0.6 else -0.9)
	end
	local plan = { plays = "loot", every = 5, lead = LEAD, table = id, level = level, luck = luck or 0, places = places }
	local fortune = if luck and luck > 0 then ` for a finder with {Rules.written(luck)}% luck` else ""
	return plan, `A chest with {loot.name} of level {level} in it, opened again and again{fortune}.`
end

-- The first class a player may be.
local function first_class(B): string?
	for _, class in B.classes do
		if class.playable then
			return class.id
		end
	end
	return nil
end

-- A hero of a class that uses all it knows, one after another. Past so many
-- its abilities are counted, not named.
local NAMED = 6
local function show_class(ground, B, how)
	local class = B.by.classes[how.class or ""]
	local hero = Heroes.build(B, how)
	local sheet = Rules.sheet(B, hero)
	-- `outward` is whether any of it goes from the hero to somewhere else.
	local uses, outward, far = {}, false, 4
	local every, heals = 0, false
	for _, id in sheet.known do
		local used = Rules.ability(B, sheet, id)
		local entry = used.entry
		local shows = entry.kind ~= "own" or used.radius > 0
		if shows and not short_of(B, sheet, used) then
			table.insert(uses, { id = id, name = entry.name })
			every = math.max(every, takes(used, 2.5))
			heals = heals or entry.heals
			if entry.kind ~= "self" and entry.kind ~= "own" and entry.targets ~= "friends" then
				outward = true
				local reach = if entry.kind == "around" then used.radius * 0.72 elseif entry.kind == "cone" then used.reach * 0.75 else used.reach * SHARE
				far = math.min(far, math.max(1.9, reach))
			end
		end
	end
	local z = if ground.flat then 1 else -1
	-- In a game where nobody is hurt there is nobody to strike.
	local fights = outward and not Rules.peaceful(B)
	local spots = if not fights then {} elseif ground.side_on then { { far, 0 }, { far + 1.6, 0 } } else { { far, 0 }, { far + 0.7, 1.35 }, { far + 0.7, -1.35 } }
	local cx, cy = if outward then (far + 0.7) / 2 else 0, 0
	ground:mat(if outward then far + 3.4 else 4, if not outward then 3 elseif ground.flat then 5.8 else 4.4)
	if ground.flat and fights and not ground.side_on then
		cy = 1.1
		in_front(spots)
	end
	ground:hero(-cx, -cy, { class = hero.class, level = hero.level, ranks = hero.ranks, gear = how.gear, begins = if heals then 0.5 else nil, turn = if outward then nil else FACING })
	for i, spot in spots do
		ground:dummy(spot[1] - cx, spot[2] * z - cy, { health = health_of(B, hero.class, hero.level, TOUGH), begins = 1, turn = -28 + (i * 37 % 23) - 8 })
	end
	for _, one in uses do
		local x = if outward then far - cx else 2
		one.at = if ground.flat then { x, if ground.side_on then 1 else -cy, 0 } else { x, 1, 0 }
	end
	local names = {}
	for _, one in uses do
		table.insert(names, one.name)
		one.name = nil
	end
	local who = `A level {hero.level} {if class then class.name else "hero"}`
	local plan = { plays = if #uses > 0 then "abilities" else "stands", every = LEAD + every + 1.8, lead = LEAD, uses = uses }
	if #uses == 0 then
		return plan, if #sheet.known == 0 then `{who}, who knows no ability yet.` else `{who}, whose abilities have nothing to show here.`
	end
	local what = if #names > NAMED then `its {#names} abilities` else util.listed(names)
	local again = if #names > 1 then "one after another" else "over and over"
	return plan, `{who} uses {what}, {again}{if #spots > 0 then ", " .. AS_TOUGH else ""}.`
end

-- The game's own screens, by what the window calls them. The HUD is there
-- without opening anything.
local SCREENS = { hero = "rpg_hero", skills = "rpg_skills" }
-- How far on the hero is whose screens are shown, and the points it keeps
-- to spend, so a page has something to show in every part of it.
local FAR_ON, KEEPS, BAG, ALONG = 9, 2, 10, 0.4

-- What a hero of a class wears, one for each worn slot, and has in its bag.
local function kit(B, class: string?)
	local gear, bag, worn = {}, {}, {}
	local entry = B.by.classes[class or ""]
	local function fits(item): boolean
		return #item.classes == 0 or class == nil or table.find(item.classes, class) ~= nil
	end
	local function wear(item)
		if item and item.gear and item.kind ~= "" and not worn[item.kind] and fits(item) then
			worn[item.kind] = true
			table.insert(gear, item.id)
			return true
		end
		return false
	end
	for _, id in if entry then entry.items else {} do
		wear(B.by.items[id])
	end
	for _, item in B.items do
		if not wear(item) and #bag < BAG and not table.find(gear, item.id) then
			table.insert(bag, { item = item.id, count = if item.gear then 1 elseif item.kind == "coin" then 240 else 3 })
		end
	end
	return gear, bag
end

-- The screens in a look, over the game itself: its player is a hero who has
-- come a little way. A game that starts on a scene with no player in it, such
-- as its title, shows them over the practice ground. `args` is what
-- add_screens takes, and `screen` which to open.
local function show_screens(args, book, like)
	local own = Practice.first_player() ~= nil
	local ground = if own then Practice.over(book, like) else Practice.open(book, like)
	local B = ground.B
	local class = nil
	if own then
		local _, levels = game.behaviour_of(ground.player, Things.LEVELS)
		class = levels and util.given(levels.settings.class)
	end
	class = class or first_class(B)
	local level = math.min(FAR_ON, B.levels.most)
	local hero = Heroes.build(B, { class = class, level = level, keeps = KEEPS })
	local gear, bag = kit(B, class)
	local how = { class = class, level = level, ranks = hero.ranks, gear = gear, bag = bag, along = ALONG, turn = FACING }
	local object
	if own then
		object = ground:own_hero(how)
	else
		ground:mat(6, 4)
		object = ground:hero(0, 0, how)
	end
	Begin.controls(ground.edits, { "rpg", "use", "eat", "wear", "drop", "skill_1", "skill_2", "skill_3", "skill_4" })

	local last = Write.last() or {}
	last.look = Looks.suits(args.look, last.look, args.book)
	last.leave = args.leave_out or last.leave
	last.corner = util.given(args.buttons_at) or last.corner
	last.lift = args.lift or last.lift
	last.redo = args.redo == true
	Write.edits(ground.edits, B, object, last)
	local screen = SCREENS[args.screen or "hero"]
	if screen and (screen ~= "rpg_skills" or #B.skills > 0) then
		-- Opened by the HUD as it begins, as a press on its button would. From
		-- then on whoever is looking opens and shuts what they like.
		local opens = `<div v-if="me.rpg.level > 0 && game.seconds < 1.5" c-every="0.1" @every="open('{screen}')"></div>`
		local hud = nil
		for _, edit in ground.edits do
			if edit.edit == "replace_screen" and edit.screen == "hud" then
				hud = edit
			end
		end
		if not hud then
			hud = { edit = "replace_screen", screen = "hud", source = game.screen("hud") or "" }
			table.insert(ground.edits, hud)
		end
		hud.source ..= opens .. "\n"
	end
	local name = Looks.by[last.look].name
	return ground, { plays = "stands", every = 3600, luck = 60 }, `The {if args.screen == "hud" then "HUD" elseif screen == "rpg_skills" then "skills screen" else "hero screen"} in the {name} look, over {if own then "the game as it is" else "a practice ground"}.`
end

function run(input)
	local args, handed = input.arguments or {}, input.handed or {}
	-- It clears the scene it runs in, so only a view may have it do so.
	if handed.trying ~= true then
		return { says = "This plays in the window's live views, on a copy of the game, so nothing changed here. Open Skills and Loot to watch it, or use try_book for the numbers." }
	end
	-- A game with no book yet shows what a starting one would give it.
	local starts = util.given(args.book) ~= nil and Begin.open() == nil
	local book, like
	local id = util.given(args.id)
	if starts then
		book, like = Begin.book(args.book)
	else
		local about = if args.tried then nil else SECTION[args.of]
		local _, open, wrote, unread = Unsaved.book(Unsaved.panels(), Change.open():given())
		book = Unsaved.into(wrote, unread, about)
		-- What a page tries is what is picked on it, not what is open on another.
		id = id or (about and open[about])
	end
	if args.of == "screens" then
		local ground, plan, says = show_screens(args, book, like)
		return { objects = ground:finish(plan), says = says }
	end
	local ground = Practice.open(book, like)
	local B = ground.B
	local plan, says, drawings
	if args.of == "ability" then
		plan, says = show_ability(ground, B, id or "", args.level)
	elseif args.of == "item" then
		plan, says, drawings = show_item(ground, B, id or "", args.level)
	elseif args.of == "rarities" then
		plan, says, drawings = show_rarities(ground, B, args.level)
	else
		local chosen = if args.tried then Trials.chosen(B) else {}
		if args.of == "loot" then
			plan, says = show_loot(ground, B, id or chosen.table or "", args.level or chosen.loot_level, chosen.luck)
		else
			local class = id or chosen.class or (if starts then first_class(B) else nil)
			if class and not B.by.classes[class] then
				error("Pick a class first.", 0)
			end
			plan, says = show_class(ground, B, { class = class, level = args.level or chosen.level or 10, gear = chosen.gear })
		end
	end
	return { objects = ground:finish(plan), says = says, drawings = drawings, look = ground:look(plan.plays == "row") }
end
