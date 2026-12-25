-- What plays a live view: the script of a practice ground, over and over.
-- `practice.luau` writes the view's plan in the place of `--PLAN--`. It is
-- a script of the game, kept here as text, and only ever runs in a copy.
return [==[
local PLAN = --PLAN--
local Book = require(game.ReplicatedStorage["cashel-skills_loot-book"])
local Rules = require(game.ReplicatedStorage["cashel-skills_loot-rules"])
local Common = require(game.ReplicatedStorage["cashel-skills_loot-common"])
local Heroes = require(game.ReplicatedStorage["cashel-skills_loot-heroes"])
local Casting = require(game.ReplicatedStorage["cashel-skills_loot-casting"])
local Loot = require(game.ReplicatedStorage["cashel-skills_loot-loot"])
local Looks = require(game.ReplicatedStorage["cashel-skills_loot-looks"])
local Gear = require(game.ReplicatedStorage["cashel-skills_loot-gear"])
local FLAT, tries, Drop = Common.FLAT, Common.tries, Common.Drop
local HEALTH = Common.HEALTH

-- Where a turn round the upright leaves something, as four numbers.
local function round(degrees)
	local half = math.rad(degrees) / 2
	return 0, math.sin(half), 0, math.cos(half)
end

-- One turn after another.
local function after(ax, ay, az, aw, bx, by, bz, bw)
	return aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz
end

local function most_of(object)
	return tries(game.setting, object, "most", "health") or 1
end

-- Moves one of an object's things in some seconds.
local function eased(object, thing, seconds, style, ...)
	tries(game.tween, object, thing, math.max(1, game.ticks(seconds)), style, "Out", 0, 0, false, ...)
end

-- A blow rocks a dummy on its foot, away from where it came, and one with
-- nothing left goes down until the next turn. Flat parts don't follow what
-- holds them, so each goes round the foot itself.
local function rock(dummy, x, z, degrees, seconds, style)
	local post = game.find(dummy.id .. "-post")
	if not post then
		return
	end
	local half = math.rad(degrees) / 2
	local s, c = math.sin(half), math.cos(half)
	if FLAT then
		local fx, fy = game.position_xyz(post)
		local far, up = math.sin(half * 2) * (if x < 0 then -1 else 1), math.cos(half * 2)
		for i, part in ipairs(PLAN.straw) do
			local one = game.find(`{dummy.id}-part-{i}`)
			if one then
				eased(one, "position", seconds, style, fx + part[1] * up + part[2] * far, fy + part[2] * up - part[1] * far)
				eased(one, "rotation", seconds, style, 0, 0, if x < 0 then s else -s, c)
			end
		end
		return
	end
	local tx, ty, tz, tw = after(z * s, 0, -x * s, c, round(dummy.turn))
	eased(post, "rotation", seconds, style, tx, ty, tz, tw)
end

-- What a dummy showed last, in hundredths of a hundredth of its health, and
-- the tick it stands up again after a blow; 0 for none.
local SHOWN, ROCKS = "practice.shown", "practice.rocks"
-- One more than the tick it all began on, as 0 is not begun, and how many
-- steps of getting ready are done.
local BEGUN, READY = "practice.begun", "practice.ready"

-- The bar over a dummy, how it stands, and what a blow did to it.
local function mind(dummy)
	local one, fill = game.find(dummy.id), game.find(dummy.id .. "-fill")
	if not one or not fill then
		return
	end
	local share = math.clamp(game.get(one, HEALTH) / most_of(one), 0, 1)
	local was, rocks = game.get(one, SHOWN) / 10000, game.get(one, ROCKS)
	if share < was - 0.0005 then
		local hx, _, hz = 0, 0, 0
		local hero = PLAN.hero and game.find(PLAN.hero.id)
		if hero then
			hx, _, hz = game.position_xyz(hero)
		end
		local x, _, z = game.position_xyz(one)
		local dx, _, dz = Common.toward(hx, 0, hz, x, 0, z)
		if share <= 0 then
			rock(dummy, dx, dz, 82, 0.55, "Bounce")
			game.set(one, ROCKS, 0)
		else
			rock(dummy, dx, dz, math.clamp(8 + (was - share) * 60, 10, 30), 0.09, "Quad")
			game.set(one, ROCKS, game.tick() + game.ticks(0.1))
		end
	elseif rocks > 0 and game.tick() >= rocks then
		rock(dummy, 1, 0, 0, 0.6, "Elastic")
		game.set(one, ROCKS, 0)
	end
	game.set(one, SHOWN, Common.whole(share * 10000))
	-- The bar runs down after the blow, so the eye can follow it.
	local wide, high, deep = game.size(fill)
	local wanted = math.max(0.001, share * 1.1)
	if math.abs(wide - wanted) > 0.0005 then
		local now = wide + (wanted - wide) * 0.22
		if math.abs(now - wanted) < 0.004 then
			now = wanted
		end
		game.set_size(fill, math.max(0.001, now), high, deep)
		local _, y, z = game.position_xyz(fill)
		local middle = if FLAT then (game.position_xyz(one)) else 0
		game.set_position_xyz(fill, middle + (now - 1.1) / 2, y, z)
	end
end

-- Everyone back where they began, as they began.
local function again()
	for _, dummy in ipairs(PLAN.dummies) do
		local one = game.find(dummy.id)
		if one then
			game.set(one, HEALTH, math.max(1, Common.whole(most_of(one) * dummy.begins)))
			game.set(one, SHOWN, 0)
			game.set(one, ROCKS, 0)
			rock(dummy, 1, 0, 0, 0.35, "Quad")
		end
	end
	local plan = PLAN.hero
	local hero = plan and game.find(plan.id)
	if hero then
		if plan.at then
			if not FLAT then
				tries(game.set_velocity_xyz, hero, 0, 0, 0)
				tries(game.set_rotation, hero, round(plan.turn))
			end
			game.set_position_xyz(hero, plan.at[1], plan.at[2], plan.at[3])
		end
		Heroes.apply(hero, true)
		-- Enough of everything to do it all again.
		for _, bar in ipairs(Rules.bars(Book)) do
			if Common.has(hero, bar) then
				game.set(hero, bar .. ".points", tries(game.setting, hero, "most", bar) or 100)
			end
		end
		if plan.begins and Common.has(hero, "health") then
			game.set(hero, HEALTH, math.max(1, Common.whole(most_of(hero) * plan.begins)))
		end
	end
end

-- Gets everyone ready for the first turn, one thing a tick: a hero dressed
-- all at once is more than a script may do in a tick of a game that plays
-- 120 of them a second. Answers whether that was all.
local function ready(step)
	local plan = PLAN.hero
	local hero = plan and game.find(plan.id)
	if step == 1 then
		for _, dummy in ipairs(PLAN.dummies) do
			local one = game.find(dummy.id)
			if one and dummy.friend and hero then
				game.set(one, Common.Level.master, hero, 0)
			end
		end
		if hero and plan.class then
			Heroes.set_class(hero, plan.class)
		end
		return not hero
	elseif step == 2 then
		for i = 1, 4 do
			game.set(hero, Common.Level[`ranks_{i}`], plan.ranks[i * 2 - 1] or 0, plan.ranks[i * 2] or 0)
		end
		Heroes.set_level(hero, plan.level, true)
		if plan.along then
			local needs = Rules.xp_for(Book, plan.level)
			game.set(hero, Common.Level.xp, math.floor(needs * plan.along), needs)
		end
		return false
	end
	local at = step - 2
	local wears = plan.gear and plan.gear[at]
	local holds = plan.bag and plan.bag[at - #(plan.gear or {})]
	if wears then
		-- Its class may have dressed it in this already.
		for _, place in ipairs(Gear.worn(hero)) do
			if place.id == wears then
				return false
			end
		end
		local slot = Gear.give(hero, wears, 1)
		if type(slot) == "number" then
			Gear.roll(hero, slot, plan.level, PLAN.luck or 0, Book.rarities[1] and Book.rarities[1].id)
			Gear.wear(hero, slot)
		end
		return false
	elseif holds then
		local slot = Gear.give(hero, holds.item, holds.count)
		if type(slot) == "number" then
			Gear.roll(hero, slot, plan.level, PLAN.luck or 0)
		end
		return false
	end
	return true
end

-- What each kind of view does at a moment of its turn.
local PLAYS = {}

-- One ability after another, each on the ground's dummies.
function PLAYS.abilities(phase, turn)
	local one = PLAN.uses[(turn - 1) % #PLAN.uses + 1]
	if phase == game.ticks(PLAN.lead) then
		local hero = game.find(PLAN.hero.id)
		if hero then
			Casting.use(hero, one.id, one.at[1], one.at[2], one.at[3])
		end
	end
end

-- Nothing but whoever stands there.
function PLAYS.stands() end

-- Things laid in a row for good, each with the numbers it was given, and
-- turning slowly so every side of one is seen.
function PLAYS.row(phase, turn)
	if turn == 1 and phase == 1 then
		for i, one in ipairs(PLAN.lays) do
			local copy = Looks.put(one.item, one.at[1], if FLAT then one.at[2] else one.at[2] + 0.3, one.at[3], {})
			if copy then
				game.set_copy(copy, Drop.count, one.count)
				game.set_copy(copy, Drop.least, i)
			end
		end
	end
	for _, one in ipairs(game.objects("rpg_drop")) do
		local lay = PLAN.lays[game.get(one, Drop.least)]
		if lay then
			if turn == 1 and phase == 3 then
				if lay.numbers then
					Gear.set_numbers(one, 1, lay.numbers)
				end
				Loot.landed(one)
			end
			if not FLAT then
				tries(game.set_rotation, one, round(((turn - 1) * PLAN.every + phase / game.ticks(1)) * 36))
			end
		end
	end
end

-- A chest that opens, gives what one roll of a table gives, and shuts.
function PLAYS.loot(phase)
	local lid = game.find("practice-chest-lid")
	local function lift(degrees, seconds, style)
		if FLAT then
			-- Seen from the front an open lid stands over the box, and the
			-- inside shows between them.
			for i, part in ipairs(PLAN.lids) do
				local one = game.find(`practice-chest-lid-{i}`)
				if one then
					eased(one, "position", seconds, style, PLAN.chest[1] + part[1], PLAN.chest[2] + PLAN.lid + part[2] + degrees / 350)
				end
			end
		elseif lid then
			local half = math.rad(-degrees) / 2
			eased(lid, "rotation", seconds, style, math.sin(half), 0, 0, math.cos(half))
		end
	end
	if phase == 1 then
		for _, one in ipairs(game.objects("rpg_drop")) do
			game.despawn(one)
		end
		lift(0, 0.3, "Quad")
	elseif phase == game.ticks(PLAN.lead) then
		lift(105, 0.45, "Back")
		Looks.flash(PLAN.chest[1], PLAN.chest[2] + 0.7, PLAN.chest[3], 1.4, "#ffd98a", 0.5)
	elseif phase == game.ticks(PLAN.lead + 0.25) then
		local found = Rules.roll_table(Book, PLAN.table, PLAN.level, PLAN.luck, game.random)
		for i = 1, math.min(#found, #PLAN.places) do
			local at = PLAN.places[i]
			Loot.lay(found[i], at[1], at[2], at[3], PLAN.level, PLAN.luck)
		end
	end
end

function on_tick()
	local ground = game.find("practice-mat")
	local begun = game.get(ground, BEGUN)
	if begun == 0 then
		local step = game.get(ground, READY) + 1
		game.set(ground, READY, step)
		if ready(step) then
			again()
			game.set(ground, BEGUN, game.tick() + 1)
		end
		return
	end
	local every = game.ticks(PLAN.every)
	local at = game.tick() - begun
	local phase, turn = at % every, at // every + 1
	if phase == 0 and turn > 1 then
		again()
	end
	PLAYS[PLAN.plays](phase, turn)
	for _, dummy in ipairs(PLAN.dummies) do
		mind(dummy)
	end
end
]==]
