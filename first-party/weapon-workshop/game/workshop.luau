-- The weapon workshop in a Cashel game: the one file that knows both the
-- kit's rules and the engine. The behaviours beside it (gun, part, player,
-- bench, find and blaster) are thin and call in here; everything a rule
-- decides is in `rules`, `bench` and `mounts`, which know no engine.
--
-- The kit is the game's own script module `weapon-kit`, so a game keeps
-- its weapons when the plugin updates.

local Rules = require(game.ReplicatedStorage["cashel-weapon_workshop-rules"])
local Bench = require(game.ReplicatedStorage["cashel-weapon_workshop-bench"])(Rules)
local Mounts = require(game.ReplicatedStorage["cashel-weapon_workshop-mounts"])

local Workshop = {
	Rules = Rules,
	Bench = Bench,
	Mounts = Mounts,
	--- The game's own module that holds its weapons.
	KIT = "weapon-kit",
	--- The input action every press comes in on.
	ACTION = "workshop",
	--- The input action an open bench screen presses every second. One that
	--- has started and then stops was shut by the player's own back button.
	HERE = "workshop_here",
	--- The most letters of text the bench keeps on a player's object. The
	--- engine keeps 384 on one object for everything it carries.
	ROOM = 330,
}

local found = game.ReplicatedStorage:FindFirstChild(Workshop.KIT)
local kit = if found then require(found) else nil
--- The kit, opened, or nil in a game that has none yet.
Workshop.book = if type(kit) == "table" then Rules.open(kit) else nil
local book = Workshop.book

-- State a game may not have: a flat one has no `weapon`, and one with no
-- bench in it yet has no bench's. A name written out in a call has to be the
-- game's, or its scripts don't load, so these are read from here.
local THEIRS = {
	weapon = "weapon",
	ammo = "weapon.ammo",
	reserve = "weapon.reserve",
	reloading = "weapon.reloading",
	look = "look",
	yaw = "look.yaw",
	pitch = "look.pitch",
	facing = "facing",
	facing_x = "facing.x",
	facing_y = "facing.y",
	bench = "workshop_bench",
	reach = "workshop_bench.reach",
	near = "workshop_bench.near",
}

-- The same for the workshop's own: a game has a weapon's state only while it
-- has a workshop weapon, and so on, and a maker may take the last one out.
local GUN = {
	gun = "workshop_gun",
	aim_time = "workshop_gun.aim_time",
	aim_walk = "workshop_gun.aim_walk",
	aimed = "workshop_gun.aimed",
	code = "workshop_gun.code",
	done = "workshop_gun.done",
	hip = "workshop_gun.hip",
	id = "workshop_gun.id",
	shown = "workshop_gun.shown",
	steady = "workshop_gun.steady",
	sway = "workshop_gun.sway",
	walk = "workshop_gun.walk",
	zoom = "workshop_gun.zoom",
}
local PART = {
	part = "workshop_part",
	gun = "workshop_part.gun",
	number = "workshop_part.number",
	painted = "workshop_part.painted",
	ahead = "workshop_part.ahead",
	up = "workshop_part.up",
	seen = "workshop_part.seen",
	slot = "workshop_part.slot",
	step = "workshop_part.step",
}
local BLASTER = {
	bloom = "workshop_blaster.bloom",
	burst = "workshop_blaster.burst",
	charge = "workshop_blaster.charge",
	code = "workshop_blaster.code",
	holds = "workshop_blaster.holds",
	loaded = "workshop_blaster.loaded",
	reloading = "workshop_blaster.reloading",
	shot = "workshop_blaster.shot",
	shots = "workshop_blaster.shots",
	spare = "workshop_blaster.spare",
	wait = "workshop_blaster.wait",
}
local ME = {
	me = "workshop",
	aim = "workshop.aim",
	bench = "workshop.bench",
	can = "workshop.can",
	cards = "workshop.cards",
	fit = "workshop.fit",
	gun = "workshop.gun",
	heard = "workshop.heard",
	pace = "workshop.pace",
	quiet = "workshop.quiet",
	ready = "workshop.ready",
	says = "workshop.says",
	scope = "workshop.scope",
	slot = "workshop.slot",
	weapon = "workshop.weapon",
}

-- Whether an object carries `component`, in a game that may not have it.
local function carries(object, component)
	local ok, has = pcall(game.has, object, component)
	return ok and has
end

--------------------------------------------------------------------------------
-- A weapon's stats as the engine's own settings
--------------------------------------------------------------------------------

-- Each stat the `weapon` behaviour has a setting for.
local SETTINGS = {
	damage = "damage",
	pellets = "pellets",
	blast = "blast",
	pierce = "passes",
	knockback = "knockback",
	fires = "fires",
	automatic = "automatic",
	burst_shots = "burst_shots",
	charge_time = "charge_time",
	range = "range",
	full_damage_to = "falloff_from",
	fades_by = "falloff_to",
	least_damage = "falloff_least",
	shot_speed = "speed",
	spread_move = "spread_moving",
	spread_grow = "spread_grows",
	spread_most = "spread_most",
	spread_settle = "spread_settles",
	kick_up = "recoil",
	kick_side = "recoil_side",
	kick_run = "recoil_run",
	kick_settle = "recovery",
	magazine = "magazine",
	spare = "spare",
	reload_time = "reload_time",
	loudness = "loudness",
}
Workshop.SETTINGS = SETTINGS

-- The stats a kit has a say in for each weapon: those the weapon gives and
-- those a part that goes on it changes. The weapon object's own settings
-- stand for the rest, so a kit can be as short as a game wants.
local says_of = {}
-- How loud each weapon is with nothing on it.
local bare_loudness = {}
if book then
	for _, weapon in book.weapons do
		local says = {}
		for id in weapon.stats or {} do
			says[id] = true
		end
		for _, part in book.parts do
			if part.changes and Rules.made_for(weapon, part) then
				for id in part.changes do
					says[id] = true
				end
			end
		end
		says_of[weapon.id] = says
		bare_loudness[weapon.id] = weapon.stats and weapon.stats.loudness or Rules.STAT.loudness.default
	end
end

--- Whether the kit decides `stat` for a weapon.
function Workshop.decides(weapon_id, stat)
	local says = says_of[weapon_id]
	return says ~= nil and says[stat] == true
end

-- Gives an object's setting a value only when it has another, since each
-- change is sent to every player.
local function set(object, key, value, behaviour)
	local now = game.setting(object, key, behaviour)
	if now == value or (type(now) == "number" and type(value) == "number" and math.abs(now - value) < 0.0001) then
		return
	end
	game.set_setting(object, key, value, behaviour)
end

local function has_weapon(gun)
	return carries(gun, THEIRS.weapon)
end

--- Gives a weapon object the stats of its build. `aimed` is how far its
--- sights are up, 0 to 1. `fresh` fills its magazine, for a weapon that has
--- just come into play; any other change never makes rounds from nothing.
function Workshop.give_stats(gun, weapon_id, stats, aimed, fresh)
	if not has_weapon(gun) then
		return
	end
	for id, key in SETTINGS do
		if Workshop.decides(weapon_id, id) then
			set(gun, key, stats[id], "weapon")
		end
	end
	if Workshop.decides(weapon_id, "fire_rate") then
		set(gun, "every", math.clamp(60 / stats.fire_rate, 0.02, 60), "weapon")
	end
	Workshop.give_spread(gun, weapon_id, stats.spread_hip, stats.spread_aim, aimed)
	if Workshop.decides(weapon_id, "magazine") then
		local loaded = game.get(gun, THEIRS.ammo)
		if fresh then
			game.set(gun, THEIRS.ammo, stats.magazine)
			if Workshop.decides(weapon_id, "spare") then
				game.set(gun, THEIRS.reserve, stats.spare)
			end
		elseif stats.magazine > 0 and loaded > stats.magazine then
			-- What no longer fits goes back in the pouch.
			game.set(gun, THEIRS.ammo, stats.magazine)
			game.set(gun, THEIRS.reserve, math.min(99999, game.get(gun, THEIRS.reserve) + loaded - stats.magazine))
		end
	end
end

--- The spread of a weapon whose sights are `aimed` of the way up.
function Workshop.give_spread(gun, weapon_id, hip, aim, aimed)
	if has_weapon(gun) and (Workshop.decides(weapon_id, "spread_hip") or Workshop.decides(weapon_id, "spread_aim")) then
		set(gun, "spread", math.floor((hip + (aim - hip) * aimed) * 1000 + 0.5) / 1000, "weapon")
	end
end

--- How big the flash of a weapon this loud is: a quiet barrel hides most of it
--- and a loud one grows it. A weapon whose look says no `flash` keeps its own.
function Workshop.give_flash(gun, weapon, loudness)
	local flash = weapon.look and weapon.look.flash
	if type(flash) == "number" and has_weapon(gun) then
		local bare = bare_loudness[weapon.id]
		local share = if bare > 0 then loudness / bare else 1
		set(gun, "flash_size", math.floor(flash * math.clamp(share, 0.1, 2) * 100 + 0.5) / 100, "weapon")
	end
end

--------------------------------------------------------------------------------
-- How a build looks
--------------------------------------------------------------------------------

local function rgb(hex)
	local r, g, b = string.match(hex, "^#(%x%x)(%x%x)(%x%x)")
	if not r then
		return 1, 1, 1
	end
	return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end

--- Paints an object in a finish: `which` of its colours, `main` or
--- `second`. Nil gives the object its own look back. `made` is the object as
--- its own script holds it (`script.Parent`), which is how a material is
--- changed while a game plays, so each object paints itself.
function Workshop.paint(object, finish, which, made)
	local colours = finish and finish.colours or {}
	local colour = colours[which or "main"] or colours.main
	local tinted = pcall(function()
		if colour then
			game.set_tint(object, rgb(colour))
		else
			game.set_tint(object)
		end
	end)
	if not tinted and colour then
		-- A flat object has no material: colour its picture.
		game.set_colour(object, rgb(colour))
	elseif not tinted then
		game.set_colour(object, 1, 1, 1)
	end
	if not tinted then
		return
	end
	-- A material the game no longer has leaves the colours, and says so once.
	local wears = finish and finish.material or ""
	local worn, why = pcall(function()
		if made and made.MaterialVariant ~= wears then
			made.MaterialVariant = wears
		end
		local slots = finish and finish.slots or nil
		if slots or game.setting(object, "material_slots", "object") ~= nil then
			game.set_setting(object, "material_slots", slots, "object")
		end
	end)
	if not worn then
		game.log(`Weapon workshop: the finish {finish and finish.name or "it had"} can't be worn here: {why}`)
	end
	if colours.glow then
		local r, g, b = rgb(colours.glow)
		game.set_glow(object, finish.glow or 1, r, g, b)
	else
		game.set_glow(object)
	end
end

-- A place in a weapon's own space as `game.set_grip` takes one: a point of
-- a model has x to its left and z ahead, where an object has x to its right
-- and its front along -z, so both are half turned.
local function gripped(place)
	local at, turn = place.at, place.turn
	return -at[1], at[2], -at[3], -turn[1], turn[2], -turn[3], turn[4]
end

local HANGS = "workshop"

--------------------------------------------------------------------------------
-- The gun: a weapon object that wears a build
--------------------------------------------------------------------------------

--- The kit's weapon an object is: the one its setting names, else the one
--- whose look is this object.
function Workshop.weapon_of(gun, named)
	if not book then
		return nil
	end
	if named and named ~= "" then
		return book.weapon[named]
	end
	local kind = tostring(game.kind(gun))
	for _, weapon in book.weapons do
		if weapon.look and weapon.look.object == kind then
			return weapon
		end
	end
	return nil
end

-- The build a code gives for this weapon, or nil, and the code again when it
-- is written as `Rules.code` writes that build.
local function read(code, weapon)
	local build = Rules.read_kept(book, code)
	local settled = build and Rules.settle(book, build)
	if settled and Rules.code(book, settled) == code then
		if settled.weapon == weapon.id then
			return settled, code
		end
		return nil, nil
	end
	build = Rules.read_code(book, code)
	return if build and build.weapon == weapon.id then build else nil, nil
end

--- The build a weapon object wears, or nil when it isn't one or hasn't had
--- its first tick yet.
function Workshop.build_of(gun)
	if not book or not carries(gun, GUN.gun) then
		return nil
	end
	local code = game.get(gun, GUN.code)
	if code == "" then
		return nil
	end
	return Rules.read_kept(book, code)
end

--- Gives a weapon object another build. It wears it from its next tick.
function Workshop.wear(gun, build)
	game.set(gun, GUN.code, Rules.code(book, build))
end

-- What a weapon starts play as: a code, a ready-made build's id, `random`,
-- or nothing for as it comes.
local function starts_as(gun, weapon, asked, share)
	if asked == "random" then
		return Bench.roll(book, weapon.id, game.random, share)
	elseif asked and asked ~= "" then
		local ready = book.build[asked]
		if ready and ready.weapon == weapon.id then
			return Rules.ready(book, ready)
		end
		local build = read(asked, weapon)
		if build then
			return build
		end
		game.log(`Weapon workshop: {asked} is no build or code for the {weapon.name}, so it starts as it comes.`)
	end
	return Rules.start(book, weapon.id)
end

-- What a gun shows: its finish's number, then for each of the kit's slots
-- the number of the part seen there, 0 for none.
local function shown_by(gun)
	local out = {}
	for number in string.gmatch(game.get(gun, GUN.shown), "%d+") do
		table.insert(out, tonumber(number))
	end
	return out
end

-- The longer jobs are shared out over the whole game's ticks, so a match that
-- begins with a dozen players and a full weapon each never asks for more in
-- one than an online game may do. Each has a cost, a weapon's or a bench's
-- twice a part's, and waits for the next tick when this one is full. Only one
-- weapon is dressed in a tick, which leaves room for its parts to find their
-- places.
local A_TICK = 6
local function turn(cost, dresses)
	local tick, kept = game.tick(), tonumber(game.kept("workshop.turn")) or 0
	-- What this tick has done so far is kept beside its number, with 8 more
	-- once a weapon was dressed.
	local used = if kept // 16 == tick then kept % 16 else 0
	if used % 8 + cost > A_TICK or (dresses and used >= 8) then
		return false
	end
	game.keep("workshop.turn", tostring(tick * 16 + used + cost + (if dresses then 8 else 0)))
	return true
end

-- Puts a copy of each part on the gun that isn't on it yet, two at a time:
-- each then takes a while to find its place, and no more are made than find
-- theirs. Says whether all are on. A part that came off takes itself away
-- when it reads that it is no longer listed.
local function dress(gun, build)
	local room, more = 2, false
	local id = game.get(gun, GUN.id)
	local was, now = shown_by(gun), {}
	local finish = book.finish[build.finish or ""]
	now[1] = if finish then finish.number else 0
	local index_of = {}
	for index, slot in book.slots do
		now[index + 1] = 0
		index_of[slot.id] = index
	end
	for _, on in Rules.fitted(book, build) do
		local index, part = index_of[on.slot], on.part
		local object = part.look and part.look.object
		if index and object then
			now[index + 1] = part.number
			if was[index + 1] ~= part.number and room == 0 then
				now[index + 1], more = 0, true
			elseif was[index + 1] ~= part.number then
				room -= 1
				local ok, why = pcall(function()
					if not game.kind_carries(object, PART.gun) then
						error(`{object} doesn't carry the workshop's part behaviour`, 0)
					end
					local x, y, z = game.world_position_xyz(gun)
					local copy = game.spawn_xyz(object, x, y, z)
					game.set(copy, PART.gun, id)
					game.set(copy, PART.slot, index)
					game.set(copy, PART.number, part.number)
				end)
				if not ok then
					now[index + 1] = 0
					game.log(`Weapon workshop: {part.name} can't be shown: {why}`)
				end
			end
		end
	end
	while #now > 1 and now[#now] == 0 do
		table.remove(now)
	end
	game.set(gun, GUN.shown, table.concat(now, " "))
	return not more
end

-- Where an object is, in either kind of game.
local function place_of(object)
	local ok, x, y, z = pcall(game.world_position_xyz, object)
	if ok and x then
		return x, y, z or 0
	end
	x, y = game.position(object)
	return x, y, 0
end

-- Stops with what to do when a behaviour was put on an object by hand in a
-- game that was never given the text it remembers.
local function remembers(object, field)
	if not pcall(game.get, object, field) then
		error("Weapon workshop: this game isn't ready for its weapons yet. Press Set up on the Weapon workshop's Overview.", 0)
	end
end

-- A new build takes a weapon a few ticks, so none of them is long: its code
-- is read on the first, its stats are given on the next and its looks on
-- those after. Between them `done` has one of these before the code: what is
-- due, for a weapon that has just come into play and for one that has changed.
local FRESH_STATS, FRESH_LOOKS = "*", ":"
local NEW_STATS, NEW_LOOKS = "+", "="

--- One tick of a weapon object. Between changes it reads two texts.
function Workshop.gun_tick(gun, made)
	remembers(gun, GUN.code)
	local code, done = game.get(gun, GUN.code), game.get(gun, GUN.done)
	if code == done then
		return
	end
	local due = string.sub(done, 1, 1)
	local looks = due == FRESH_LOOKS or due == NEW_LOOKS
	if not turn(2, looks) then
		return
	end
	if looks and string.sub(done, 2) ~= code then
		-- It was given another before this one was all on.
		due, done = "", string.sub(done, 2)
	end
	if due == FRESH_STATS or due == NEW_STATS or due == FRESH_LOOKS or due == NEW_LOOKS then
		-- The build its stats are of, even when it was given another since.
		done = string.sub(done, 2)
		local build = if book then Rules.read_kept(book, done) else nil
		if build and (due == FRESH_STATS or due == NEW_STATS) then
			local weapon = book.weapon[build.weapon]
			local stats = Rules.stats(book, build)
			Workshop.give_stats(gun, weapon.id, stats, game.get(gun, GUN.aimed) / 4, due == FRESH_STATS)
			Workshop.give_flash(gun, weapon, stats.loudness)
			game.set(gun, GUN.hip, stats.spread_hip)
			game.set(gun, GUN.steady, stats.spread_aim)
			game.set(gun, GUN.aim_time, stats.aim_time)
			game.set(gun, GUN.zoom, stats.zoom)
			game.set(gun, GUN.sway, stats.sway)
			game.set(gun, GUN.walk, stats.move_speed)
			game.set(gun, GUN.aim_walk, stats.aim_move_speed)
			game.set(gun, GUN.done, (if due == FRESH_STATS then FRESH_LOOKS else NEW_LOOKS) .. done)
			return
		elseif build then
			local finish = book.finish[build.finish or ""]
			if (if finish then finish.number else 0) ~= (shown_by(gun)[1] or 0) then
				Workshop.paint(gun, finish, "main", made)
			end
			if not dress(gun, build) then
				return
			end
		end
		game.set(gun, GUN.done, done)
		if due == NEW_LOOKS then
			game.emit_with("workshop_changed", { code = done, weapon = build and build.weapon or "" }, gun)
		end
		return
	end
	local fresh = done == "-"
	if not book then
		game.set(gun, GUN.done, code)
		game.log("Weapon workshop: this game has no weapon-kit module yet, so its weapons stay as they are.")
		return
	end
	local weapon = Workshop.weapon_of(gun, game.setting(gun, "weapon"))
	if not weapon then
		game.set(gun, GUN.done, code)
		game.log(`Weapon workshop: the kit has no weapon for {tostring(game.kind(gun))}.`)
		return
	end
	if fresh then
		-- A number of its own, for its parts to find it by.
		local id = (tonumber(game.kept("workshop.guns")) or 0) + 1
		game.keep("workshop.guns", tostring(id))
		game.set(gun, GUN.id, id)
	end
	local build, written
	if code ~= "" then
		build, written = read(code, weapon)
		if not build then
			game.log(`Weapon workshop: {code} is no code for the {weapon.name}.`)
		end
	end
	if not build and not fresh then
		build, written = read(done, weapon)
	end
	build = build or starts_as(gun, weapon, game.setting(gun, "build"), game.setting(gun, "luck"))
	code = written or Rules.code(book, build)
	game.set(gun, GUN.code, code)
	game.set(gun, GUN.done, (if fresh then FRESH_STATS else NEW_STATS) .. code)
end

--------------------------------------------------------------------------------
-- A part: a copy that hangs on its gun until it comes off
--------------------------------------------------------------------------------

local FLAT = 9

-- Puts a flat part where its gun shows it: ahead the way the gun faces, as
-- far as the kit has it along the barrel, and as far up.
local function beside(part, gun)
	local x, y = game.position(gun)
	local ahead, across = 1, 0
	if carries(gun, THEIRS.facing) then
		ahead, across = game.get(gun, THEIRS.facing_x), game.get(gun, THEIRS.facing_y)
		if ahead ~= 0 then
			across = 0
		end
	end
	local along = game.get(part, PART.ahead)
	game.set_position(part, x + along * ahead, y + along * across + game.get(part, PART.up))
end

-- The gun a part's copy was made for: what it hangs on, or on its first
-- tick, when it hangs on nothing yet, the one with its number.
local function gun_of(part, step)
	if step > 1 and step ~= FLAT then
		return (game.holder(part))
	end
	local id = game.get(part, PART.gun)
	for _, gun in game.objects(GUN.gun) do
		if game.get(gun, GUN.id) == id then
			return gun
		end
	end
	return nil
end

-- A piece of a weapon that takes a colour of its own paints itself in the
-- finish of the weapon it hangs on, whenever that changes.
local function piece_tick(piece, made)
	local paints = game.setting(piece, "paints")
	if not book or (paints ~= "main" and paints ~= "second") then
		return
	end
	local hangs, gun = pcall(game.holder, piece)
	if not hangs or not gun or not carries(gun, GUN.gun) then
		return
	end
	local shown = game.get(gun, GUN.shown)
	if shown == game.get(piece, PART.seen) then
		return
	end
	local number = shown_by(gun)[1] or 0
	if number ~= game.get(piece, PART.painted) then
		Workshop.paint(piece, book.finish_numbered[number], paints, made)
		game.set(piece, PART.painted, number)
	end
	game.set(piece, PART.seen, shown)
end

--- One tick of a part's copy, or of a piece of a weapon.
function Workshop.part_tick(part, made)
	local step, slot = game.get(part, PART.step), game.get(part, PART.slot)
	-- One that is on only looks at its weapon now and then, each part of a
	-- weapon on a tick of its own.
	if step ~= FLAT and (step >= 2 or slot == 0) and (game.tick() + slot) % 4 ~= 0 then
		return
	end
	if slot == 0 then
		-- The part as the game placed it, to look at or pick up, or a piece of
		-- a weapon.
		piece_tick(part, made)
		return
	end
	if step < 2 and not turn(1) then
		return
	end
	local gun = gun_of(part, step)
	if not gun or not carries(gun, GUN.gun) then
		game.despawn(part)
		return
	end
	local number, shown = game.get(part, PART.number), game.get(gun, GUN.shown)
	if step >= 2 and shown == game.get(part, PART.seen) then
		if step == FLAT then
			beside(part, gun)
		end
		return
	end
	local wears = shown_by(gun)
	if wears[slot + 1] ~= number then
		game.despawn(part)
		return
	end
	local id, look = book.slots[slot].id, book.part_numbered[number].look
	local finish = book.finish_numbered[wears[1] or 0]
	if step ~= FLAT and step >= 2 and not book.carried[id] then
		-- It hangs on the weapon itself, so only a new finish changes it.
		if look.paint and tonumber(string.match(game.get(part, PART.seen), "^%d+")) ~= wears[1] then
			if not turn(1) then
				return
			end
			Workshop.paint(part, finish, look.paint, made)
		end
		game.set(part, PART.seen, shown)
		return
	elseif step >= 2 and not turn(1) then
		if step == FLAT then
			beside(part, gun)
		end
		return
	end
	local build = Workshop.build_of(gun)
	if not build then
		game.despawn(part)
		return
	end
	local place = Mounts.part(book, build, id)
	if step == 0 then
		-- Where it hangs is asked for first; its nudge there on the next
		-- tick, once it does.
		if pcall(game.hang, part, gun, place and place.point or HANGS) then
			if place and place.size ~= 1 then
				local x, y, z = game.size(part)
				game.set_size(part, x * place.size, y * place.size, z * place.size)
			end
			game.set(part, PART.step, 1)
			return
		end
		-- Nothing hangs in a flat game: it is put beside its gun each tick.
		step = FLAT
	end
	if step == FLAT then
		game.set(part, PART.ahead, if place then math.clamp(-place.at[3], -100, 100) else 0)
		game.set(part, PART.up, if place then math.clamp(place.at[2], -100, 100) else 0)
		beside(part, gun)
	else
		if place then
			game.set_grip(part, gripped(place))
		end
		step = 2
	end
	if look.paint then
		Workshop.paint(part, finish, look.paint, made)
	end
	game.set(part, PART.step, step)
	game.set(part, PART.seen, shown)
end

--------------------------------------------------------------------------------
-- The player: what they own, what they hold, and the bench they stand at
--------------------------------------------------------------------------------

-- Away from a bench, near one, at work, and the moment the bench is laid
-- out for a player who asked for it.
local CLOSED, NEAR, OPEN, OPENING = 0, 1, 2, 3
Workshop.CLOSED, Workshop.NEAR, Workshop.OPEN, Workshop.OPENING = CLOSED, NEAR, OPEN, OPENING

-- What the game remembers about a player for the workshop is text, which it
-- keeps and gives back as it is; a number or a table is written out and
-- read again each time.
local function key(player, what)
	return `workshop.{player}.{what}`
end

-- Reads `component.field` a setting names, or nil when it names none.
local function counted(object, field)
	if type(field) ~= "string" or field == "" then
		return nil
	end
	local ok, value = pcall(game.get, object, field)
	return if ok and type(value) == "number" then value else nil
end

local SAVE = "weapon-workshop"

--- What a player owns, as `{ [id] = true }`.
function Workshop.owned(player)
	local out = {}
	for id in string.gmatch(game.kept(key(player, "owned")) or "", "%S+") do
		out[id] = true
	end
	return out
end

-- Whether a player owns a thing, as the rules ask it.
local function owns(player)
	local list = ` {game.kept(key(player, "owned")) or ""} `
	return function(id)
		return string.find(list, ` {id} `, 1, true) ~= nil
	end
end

--- Gives a player a part or a finish of the kit for good. Says whether it
--- was new to them.
function Workshop.give(player, id)
	local owned = Workshop.owned(player)
	if owned[id] or not book or not (book.part[id] or book.finish[id]) then
		return false
	end
	local list = {}
	for had in owned do
		table.insert(list, had)
	end
	table.insert(list, id)
	table.sort(list)
	game.keep(key(player, "owned"), table.concat(list, " "))
	return true
end

-- Who presses, as the rules read one. With no level or money of the
-- game's to read, those two never lock anything.
local function holder_of(body, player)
	return {
		level = counted(body, game.setting(body, "level_from")) or math.huge,
		money = counted(body, game.setting(body, "money_from")) or math.huge,
		owned = owns(player),
	}
end

--- The workshop weapon a character has in hand, else the first it carries,
--- else the character itself when it is one, as in a flat game.
function Workshop.gun_of(body)
	local ok, held = pcall(game.in_hand, body)
	if ok and held and carries(held, GUN.gun) then
		return held, true
	end
	if carries(body, GUN.gun) then
		return body, true
	end
	local carried
	ok, carried = pcall(game.carried, body)
	if ok and carried then
		for _, thing in carried do
			if carries(thing, GUN.gun) then
				return thing, false
			end
		end
	end
	return nil, false
end

local function save(body, player)
	if not game.setting(body, "remembers") then
		return
	end
	-- An online match keeps no saves of its own, and says so with an error.
	pcall(function()
		game.save_set(SAVE, `{player}.owned`, game.kept(key(player, "owned")) or "")
		game.save_set(SAVE, `{player}.builds`, game.kept(key(player, "builds")) or "")
	end)
end

local function load(body, player)
	if not game.setting(body, "remembers") then
		return
	end
	pcall(function()
		for _, what in { "owned", "builds" } do
			local text = game.save_get(SAVE, `{player}.{what}`)
			if text and text ~= "" and not game.kept(key(player, what)) then
				game.keep(key(player, what), text)
			end
		end
	end)
end

-- The builds a player keeps: for each weapon its id and a code.
local function builds_of(player)
	local out = {}
	for weapon, code in string.gmatch(game.kept(key(player, "builds")) or "", "(%S+)=(%S+)") do
		out[weapon] = code
	end
	return out
end

local function keep_build(player, weapon_id, code)
	local builds = builds_of(player)
	builds[weapon_id] = code
	local list = {}
	for weapon, kept in builds do
		table.insert(list, `{weapon}={kept}`)
	end
	table.sort(list)
	game.keep(key(player, "builds"), table.concat(list, " "))
end

-- Text -----------------------------------------------------------------------

local TEXTS = { "fit", "view", "cards", "marks", "bars", "facts", "spray", "code", "says", "note" }

-- As much of `text` as fits in `room` bytes, never half a letter.
local function clipped(text, room)
	if #text <= room then
		return text
	end
	local at = math.max(0, room - 3)
	while at > 0 do
		local byte = string.byte(text, at + 1)
		if byte < 128 or byte >= 192 then
			break
		end
		at -= 1
	end
	return if room < 3 then "" else string.sub(text, 1, at) .. "…"
end

local function put(body, field, value)
	if game.get(body, field) ~= value then
		game.set(body, field, value)
	end
end

local function blank(body)
	for _, name in TEXTS do
		put(body, "workshop." .. name, "")
	end
end

-- What the bench shows is worked out a pane at a time, one each tick, so it
-- stays inside what a script may do in a tick of an online game.
local PANES = { b = "build", c = "cards", m = "marks", r = "ratings", f = "facts", s = "spray" }
local ALL = "bcmrfs"

-- Puts a pane of what the bench shows on the player's object, where their
-- screen reads it. The cards, the ratings and the facts may take a few ticks:
-- `sofar` is what the ones before gave, and what it answers is to be handed
-- to the next, or nothing once the pane is up.
local function show(body, build, session, holder, letter, sofar)
	local pane = PANES[letter]
	local from = #sofar + 1
	if pane == "ratings" then
		-- Two digits each.
		from = #sofar // 2 + 1
	elseif pane == "facts" and sofar ~= "" then
		from = sofar
	end
	local view = Bench.view(book, build, session, holder, pane, from)
	if pane == "facts" and view.more then
		return view.more
	end
	local packed = Bench.pack(book, build, view, pane)
	if pane == "cards" or pane == "ratings" then
		local field = if pane == "cards" then "cards" else "bars"
		packed[field] = sofar .. packed[field]
		if view.more then
			return packed[field]
		elseif pane == "cards" then
			put(body, ME.slot, session.slot)
		elseif view.alike then
			packed[field] ..= packed[field]
		end
	elseif pane == "build" then
		-- Spaces read the same as dashes, and a long code can go on to a second line at one.
		packed.code = string.gsub(view.code, "%-", " ")
		local room = Workshop.ROOM
		if carries(body, GUN.gun) then
			-- In a flat game the weapon's own texts are on the same object.
			room -= 3 * #view.code + 1 + #game.get(body, GUN.shown)
		end
		for _, text in packed do
			room -= #text
		end
		-- The other panes take the same room whatever they say.
		local showing = book.slots[session.slot]
		local cards = showing and #book.parts_in[showing.id] or 0
		room -= math.max(cards, #game.get(body, ME.cards)) + #book.finishes + #book.builds
		room -= 4 * #book.ratings + 11 * #Bench.FACTS + 10 + 4 * Bench.SPRAY
		packed.note = clipped(view.note, math.min(72, room))
		packed.says = clipped(view.says, math.min(96, room - #packed.note))
		put(body, ME.weapon, table.find(book.weapons, view.weapon) or 0)
		-- Shorter ones first, so the object never holds too much on the way.
		for name, text in packed do
			if #text <= #game.get(body, "workshop." .. name) then
				put(body, "workshop." .. name, text)
			end
		end
	end
	for name, text in packed do
		put(body, "workshop." .. name, text)
	end
	return nil
end

-- Opening and closing ----------------------------------------------------------

-- Of what is still to be done, the first: keeping the player's new build.
local KEEPS = "k"

-- Keeps a player's build of the weapon they changed.
local function keeps(body, player, gun)
	local code = game.get(gun, GUN.code)
	local build = Rules.read_kept(book, code)
	if build then
		keep_build(player, build.weapon, code)
		save(body, player)
	end
end

--- Shuts a player's bench.
function Workshop.shut(body)
	local player = game.player(body)
	local gun = Workshop.gun_of(body)
	if gun and string.sub(game.kept(key(player, "due")) or "", 1, 1) == KEEPS then
		keeps(body, player, gun)
	end
	game.keep(key(player, "bench"), nil)
	game.keep(key(player, "due"), nil)
	put(body, ME.bench, CLOSED)
	-- The bench's screen looks a few times a second whether it is still open,
	-- so it keeps what it shows until it has gone: opening clears it. `says`
	-- also shows on the game's own screen, so it goes now.
	put(body, ME.says, "")
end

--- Opens the bench for a player, for the weapon in their hand: it is laid
--- out over the next few ticks, then their screen opens. Says whether it
--- opens.
function Workshop.open(body)
	local player = game.player(body)
	local gun = Workshop.gun_of(body)
	local build = gun and Workshop.build_of(gun)
	if not build then
		Workshop.tell(body, "Hold a weapon to work on it.")
		return false
	end
	blank(body)
	game.keep(key(player, "bench"), Bench.write(Bench.open(book, build)))
	game.keep(key(player, "due"), "")
	put(body, ME.heard, 0)
	put(body, ME.bench, OPENING)
	game.emit_with("workshop_opened", { weapon = build.weapon }, body)
	return true
end

--- Shows a player a line of text for a few seconds.
function Workshop.tell(body, text)
	if game.get(body, ME.bench) >= OPEN then
		return
	end
	put(body, ME.says, clipped(text, 96))
	put(body, ME.quiet, game.tick() + 180)
end

-- What carries a component near an object, in a flat game or a 3D one. A
-- game that has no such thing yet has none near.
local function around(object, distance, component)
	local x, y, z = game.world_position_xyz(object)
	local ok, near = pcall(game.nearby_xyz, x, y, z, distance, component)
	if not ok then
		ok, near = pcall(game.nearby, x, y, distance, component)
	end
	return if ok then near else {}
end

local function apart(a, b)
	local ax, ay, az = game.world_position_xyz(a)
	local bx, by, bz = game.world_position_xyz(b)
	return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2)
end

local FAR = 20

-- How many seconds an open screen may be silent before it counts as shut.
local SILENT = 2.5

-- Whether the player may open the bench where they stand.
local function in_reach(body)
	local where = game.setting(body, "opens")
	if where == "anywhere" then
		return true
	elseif where == "never" then
		return false
	end
	for _, bench in around(body, FAR, THEIRS.bench) do
		if apart(body, bench) <= game.get(bench, THEIRS.reach) then
			return true
		end
	end
	return false
end

-- Takes the money for what a press asked to buy.
local function pay(body, player, session, buy)
	local field = game.setting(body, "money_from")
	local money = counted(body, field)
	if money then
		if money < buy.price then
			return session
		end
		game.set(body, field, money - buy.price)
	end
	Workshop.give(player, buy.id)
	save(body, player)
	game.emit_with("workshop_bought", { id = buy.id, kind = buy.kind, price = buy.price }, body)
	return Bench.bought(session, buy)
end

-- What each press changes of what the bench shows, in the order it is
-- worked out; any other changes all of it.
local CHANGES = { look = "brfs", look_off = "brfs", look_finish = "b", look_build = "brfs", rest = "brfs", slot = "cbrfs" }

-- One tick of the bench: the key that opens it, and what its screen sends.
local function bench_tick(body, player, gun, dt)
	local state = game.get(body, ME.bench)
	local ok, args = pcall(game.pressed_with, body, Workshop.ACTION)
	if not ok then
		return
	end
	local pressed = game.pressed(body, Workshop.ACTION)
	local act = if args and #args > 0 then args else nil

	if state < OPEN then
		-- Looked for a few times a second, not every tick.
		if pressed or (game.tick() + player) % 10 == 0 then
			local near = in_reach(body)
			put(body, ME.bench, if near and game.setting(body, "opens") == "bench" then NEAR else CLOSED)
			if pressed and near and (not act or act[1] == "open") then
				Workshop.open(body)
			end
		end
		return
	end

	if (pressed and not act) or (act and act[1] == "close") then
		Workshop.shut(body)
		return
	end
	-- An open screen says it is there each second, once it has begun.
	local tick, last = game.tick(), game.get(body, ME.heard)
	local heard, here = pcall(game.pressed, body, Workshop.HERE)
	if heard and here then
		game.set(body, ME.heard, tick)
	elseif last > 0 and (tick - last) * dt > SILENT then
		Workshop.shut(body)
		return
	end
	if not gun or game.get(gun, GUN.code) == "" then
		Workshop.shut(body)
		return
	end

	-- `due` is what is still to be worked out, then what it was worked out
	-- for: another weapon in hand, or a player who can pay for or has reached
	-- more than before, makes all of it due again.
	local holder = holder_of(body, player)
	local code = game.get(gun, GUN.code)
	local seen = `{code} {holder.level} {holder.money}`
	local due = string.split(game.kept(key(player, "due")) or "", "|")
	local left, sofar = due[1], due[3] or ""
	if due[2] ~= seen then
		left, sofar = (if string.sub(left, 1, 1) == KEEPS then KEEPS else "") .. ALL, ""
	end
	if not act and left == "" then
		if tick % 30 == 0 and not in_reach(body) then
			Workshop.shut(body)
		end
		return
	end

	if not act and not turn(2) then
		return
	end
	if not act and string.sub(left, 1, 1) == KEEPS then
		keeps(body, player, gun)
		game.keep(key(player, "due"), `{string.sub(left, 2)}|{seen}`)
		return
	end

	local session = Bench.read(game.kept(key(player, "bench")))
	local build = Rules.read_kept(book, code)
	if not session or not build then
		Workshop.shut(body)
		return
	end
	session.code = code
	if act then
		-- A press this tick, what it shows from the next one.
		local made, now, effect = Bench.act(book, build, session, holder, act)
		if effect.buy then
			now = pay(body, player, now, effect.buy)
			seen = ""
		end
		if act[1] == "slot" then
			Bench.follow(book, build, now)
		end
		if effect.changed then
			local new = Rules.code(book, made)
			game.set(gun, GUN.code, new)
			seen = ""
		end
		game.keep(key(player, "bench"), Bench.write(now))
		-- What was still due stays due.
		for pane in string.gmatch(CHANGES[act[1]] or ALL, ".") do
			left = (string.gsub(left, pane, "")) .. pane
		end
		if effect.changed and string.sub(left, 1, 1) ~= KEEPS then
			left = KEEPS .. left
		end
		game.keep(key(player, "due"), `{left}|{seen}`)
		return
	end
	if due[2] ~= seen and Bench.follow(book, build, session) then
		game.keep(key(player, "bench"), Bench.write(session))
		sofar = ""
	end
	local more = show(body, build, session, holder, string.sub(left, 1, 1), sofar)
	if not more then
		left = string.sub(left, 2)
	end
	game.keep(key(player, "due"), `{left}|{seen}|{more or ""}`)
	if left == "" and state == OPENING then
		put(body, ME.bench, OPEN)
	end
end

--------------------------------------------------------------------------------
-- Aiming: sights up, view closer, steadier and slower
--------------------------------------------------------------------------------

local WALKS = {
	{ kind = "character.move", keys = { "walk_speed", "run_speed" } },
	{ kind = "platformer.move", keys = { "run_speed" } },
	{ kind = "topdown.move", keys = { "speed" } },
}

-- Walks at `share` percent of the character's own speeds, or gives them back
-- at 100. Its own are kept as text from the first change to the last.
local function walk(body, player, share)
	if share == game.get(body, ME.pace) then
		return
	end
	local at = key(player, "walks")
	local own = {}
	for name, value in string.gmatch(game.kept(at) or "", "(%S+)=(%S+)") do
		own[name] = tonumber(value)
	end
	local list = {}
	for _, move in WALKS do
		for _, name in move.keys do
			local id = `{move.kind}/{name}`
			pcall(function()
				local speed = own[id] or game.setting(body, name, move.kind)
				table.insert(list, `{id}={speed}`)
				game.set_setting(body, name, if share == 100 then nil else speed * share / 100, move.kind)
			end)
		end
	end
	game.keep(at, if share == 100 then nil else table.concat(list, " "))
	game.set(body, ME.pace, share)
end

-- A little drift, in hundredths of a degree, for sights held up `up` of the
-- way, `seconds` into the game. Each tick adds the difference from the last
-- one, so it goes back to nothing as the sights come down.
local function drift(sway, up, seconds)
	local size = sway * up * 100
	return math.floor(size * (math.sin(seconds * 1.1) * 0.7 + math.sin(seconds * 2.3 + 1) * 0.3) + 0.5),
		math.floor(size * 0.8 * (math.sin(seconds * 1.7 + 2) * 0.7 + math.sin(seconds * 2.9) * 0.3) + 0.5)
end

local function wrapped(yaw)
	return (yaw + 18000) % 36000 - 18000
end

-- Where the eye goes on the sights of a gun's build, in the gun's own space.
local function eye_of(gun)
	local build = Workshop.build_of(gun)
	if not build then
		return nil
	end
	local best
	for _, on in Rules.fitted(book, build) do
		local eye = on.part.look and on.part.look.eye
		if eye and not best then
			local place = Mounts.of(book, build, on.slot)
			if place and not place.point then
				best = Mounts.within(place, { at = eye, turn = { 0, 0, 0, 1 }, size = 1 }).at
			end
		end
	end
	local weapon = book.weapon[build.weapon]
	return best or (weapon.look and weapon.look.eye)
end

-- Brings a gun held in front of a first-person camera up to the eye. Where
-- it was held, and where its eye goes, is kept as text while its sights are
-- up: the gun's number, seven numbers for the hold and three for the eye.
local function pose(body, player, gun, up)
	local at, id = key(player, "pose"), game.get(gun, GUN.id)
	local rest
	for number in string.gmatch(game.kept(at) or "", "%S+") do
		rest = rest or {}
		table.insert(rest, tonumber(number))
	end
	if rest and rest[1] ~= id then
		rest = nil
	end
	if up <= 0 then
		if rest then
			game.set_grip(gun, table.unpack(rest, 2, 8))
		end
		game.keep(at, nil)
		return
	end
	if not rest then
		if game.setting(body, "in_view", "pack") ~= true then
			return
		end
		local eye = eye_of(gun)
		local x, y, z, qx, qy, qz, qw = game.grip(gun)
		if not eye or not x then
			return
		end
		rest = { id, x, y, z, qx, qy, qz, qw, eye[1], eye[2], eye[3] }
		game.keep(at, table.concat(rest, " "))
	end
	-- The camera's axes, as a point has them: x to the left, z ahead.
	local tx, ty, tz = rest[9], -rest[10], game.setting(body, "eye_distance") + rest[11]
	local function to(from, goal)
		return from + (goal - from) * up
	end
	-- Its turn goes level with the view the short way round.
	local s = if rest[8] < 0 then -1 else 1
	local qx, qy, qz, qw = to(rest[5] * s, 0), to(rest[6] * s, 0), to(rest[7] * s, 0), to(rest[8] * s, 1)
	local n = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
	game.set_grip(gun, to(rest[2], tx), to(rest[3], ty), to(rest[4], tz), qx / n, qy / n, qz / n, qw / n)
end

-- How far up the sights are when a player looks through a scope.
local THROUGH = 0.95

-- Whether the sight on a weapon is one to look through: its part's look has
-- `overlay`, which the HUD draws as a scope over the whole screen.
local function scoped(gun)
	local build = Workshop.build_of(gun)
	for _, id in (if build then build.parts else {}) do
		local part = book.part[id]
		if part and part.look and part.look.overlay then
			return true
		end
	end
	return false
end

-- What this game lets a player do, asked once as they begin: asking for a
-- control or a state the game hasn't got takes long, so it isn't tried again
-- each tick.
local AIMS, LOOKS = 1, 2
local function able(body)
	local aims = pcall(game.held, body, game.setting(body, "aim_control"))
	return (if aims then AIMS else 0) + (if carries(body, THEIRS.look) then LOOKS else 0)
end

local function aim_tick(body, player, dt, worn)
	local aim, gun = game.get(body, ME.aim), worn
	local can = game.get(body, ME.can)
	local wants = false
	if worn and can % 2 == AIMS and game.setting(body, "aims") then
		local ok, held = pcall(game.held, body, game.setting(body, "aim_control"))
		wants = ok and held and game.get(body, ME.bench) < OPEN
			and not (carries(gun, THEIRS.weapon) and game.get(gun, THEIRS.reloading) > 0)
	end
	-- At an open bench it waits: a new pace takes as long to set as a pane of
	-- the screen takes to work out, and nobody walks off with the screen up.
	if game.setting(body, "walking") and game.get(body, ME.bench) < OPEN then
		if worn then
			walk(body, player, game.get(gun, if aim >= 0.5 then GUN.aim_walk else GUN.walk))
		else
			walk(body, player, 100)
		end
	end
	if not wants and aim == 0 then
		return
	end

	local time = if worn then math.max(dt, game.get(gun, GUN.aim_time)) else 0.15
	local now = math.clamp(aim + (if wants then dt else -dt) / time, 0, 1)
	now = math.floor(now * 1000 + 0.5) / 1000
	if now ~= aim then
		game.set(body, ME.aim, now)
		if (now >= THROUGH) ~= (aim >= THROUGH) then
			game.set(body, ME.scope, now >= THROUGH and worn and scoped(gun))
		end
	end
	local up, was_up = now * now * (3 - 2 * now), aim * aim * (3 - 2 * aim)

	if worn then
		local step = math.floor(up * 4 + 0.5)
		if step ~= game.get(gun, GUN.aimed) then
			game.set(gun, GUN.aimed, step)
			local build = Workshop.build_of(gun)
			if build then
				Workshop.give_spread(gun, build.weapon, game.get(gun, GUN.hip), game.get(gun, GUN.steady), step / 4)
			end
		end
	end

	-- The rest is what a player sees through a 3D camera.
	pcall(function()
		if now ~= aim then
			local at = key(player, "view")
			local wide = tonumber(game.kept(at))
			if not wide then
				wide = game.camera_field_of_view(player)
				game.keep(at, tostring(wide))
			end
			local zoom = if worn then 1 + (game.get(gun, GUN.zoom) - 1) * up else 1
			local half = math.tan(math.rad(wide) / 2) / zoom
			game.set_camera_field_of_view(player, math.clamp(math.deg(math.atan(half)) * 2, 1, 120))
			if now == 0 then
				game.keep(at, nil)
			end
		end
		if worn and now ~= aim then
			pose(body, player, gun, up)
		end
	end)
	if worn and can >= LOOKS then
		local sway = game.get(gun, GUN.sway)
		local seconds = game.time()
		local yaw, pitch = drift(sway, up, seconds)
		local was_yaw, was_pitch = drift(sway, was_up, seconds - dt)
		if yaw ~= was_yaw then
			game.set(body, THEIRS.yaw, wrapped(game.get(body, THEIRS.yaw) + yaw - was_yaw))
		end
		if pitch ~= was_pitch then
			game.set(body, THEIRS.pitch, math.clamp(game.get(body, THEIRS.pitch) + pitch - was_pitch, -9000, 9000))
		end
	end
end

--- One tick of a player's character. While nothing happens it only reads a
--- few numbers.
function Workshop.player_tick(body, dt)
	local player = game.player(body)
	if not book or player == 0 then
		return
	end
	if not game.get(body, ME.ready) then
		remembers(body, ME.fit)
		load(body, player)
		game.set(body, ME.can, able(body))
		game.set(body, ME.ready, true)
	end

	-- A weapon newly in hand: give it the player's own build when they keep
	-- one for it.
	local gun, in_hand = Workshop.gun_of(body)
	local id = if gun then game.get(gun, GUN.id) else 0
	if id ~= game.get(body, ME.gun) then
		game.set(body, ME.gun, id)
		if id ~= 0 and game.setting(body, "keeps") == "with_player" then
			local build = Workshop.build_of(gun)
			local own = build and builds_of(player)[build.weapon]
			if own then
				game.set(gun, GUN.code, own)
			end
		end
	end

	bench_tick(body, player, gun, dt)
	aim_tick(body, player, dt, if in_hand and id ~= 0 then gun else nil)

	local quiet = game.get(body, ME.quiet)
	if quiet > 0 and game.tick() >= quiet then
		game.set(body, ME.quiet, 0)
		if game.get(body, ME.bench) < OPEN then
			put(body, ME.says, "")
		end
	end
end

--------------------------------------------------------------------------------
-- Parts lying in the world
--------------------------------------------------------------------------------

--- A player touched a part to find: it is theirs from then on.
function Workshop.found(thing, body)
	if not book or not carries(body, ME.me) or game.player(body) == 0 then
		return false
	end
	local id = game.setting(thing, "gives")
	local part = book.part[id] or book.finish[id]
	if not part then
		game.log(`Weapon workshop: the kit has no part or finish called {id}.`)
		return false
	end
	local player = game.player(body)
	local new = Workshop.give(player, id)
	Workshop.tell(body, if new then `Found: {part.name}` else `You have the {part.name} already.`)
	if new then
		save(body, player)
		game.emit_with("workshop_found", { id = id }, body)
	end
	return new
end

--------------------------------------------------------------------------------
-- A bench to work at
--------------------------------------------------------------------------------

--- One tick of a bench: it lights up while somebody who can use it is near.
function Workshop.bench_tick(bench)
	if game.tick() % 10 ~= 0 then
		return
	end
	local reach = game.setting(bench, "reach")
	if game.get(bench, THEIRS.reach) ~= reach then
		game.set(bench, THEIRS.reach, reach)
	end
	local near = false
	for _, body in around(bench, reach, ME.me) do
		near = near or game.player(body) ~= 0
	end
	if near ~= game.get(bench, THEIRS.near) then
		game.set(bench, THEIRS.near, near)
		if game.setting(bench, "lights_up") then
			-- Its edge in the game's own colour, only where it isn't hidden.
			pcall(function()
				local r, g, b = rgb(string.sub(game.setting(bench, "light"), 1, 7))
				game.set_highlight(bench, near, r, g, b, 1, r, g, b, 0, true)
			end)
		end
	end
end

--------------------------------------------------------------------------------
-- The weapon of a flat game
--------------------------------------------------------------------------------

-- Which way a body fires, or nil when it has nothing to fire at.
local function way(body, player, range)
	local aims = game.setting(body, "aims")
	local x, y = game.position(body)
	if aims == "at_pointer" and player ~= 0 then
		local _, px, py = game.pick(player)
		if px and (px ~= x or py ~= y) then
			return px - x, py - y
		end
	elseif aims == "at_nearest_player" then
		for _, other in game.nearby(x, y, range) do
			if other ~= body and game.player(other) ~= 0 then
				local ox, oy = game.position(other)
				if ox ~= x or oy ~= y then
					return ox - x, oy - y
				end
			end
		end
		return nil
	end
	local fx, fy = 1, 0
	if carries(body, THEIRS.facing) then
		fx, fy = game.get(body, THEIRS.facing_x), game.get(body, THEIRS.facing_y)
	end
	return if fx == 0 and fy == 0 then 1 else fx, fy
end

local function fire(body, player, build, stats, bloom)
	local shot = game.setting(body, "shot")
	if not shot then
		return false
	end
	local dx, dy = way(body, player, stats.range)
	if not dx then
		return false
	end
	local heading = math.atan2(dy, dx)
	local x, y = game.position(body)
	local off = game.setting(body, "muzzle")
	local wide = math.min(stats.spread_most, stats.spread_hip + bloom)
	local speed = math.clamp(stats.shot_speed, 0.5, 200)
	for _ = 1, stats.pellets do
		local angle = heading + math.rad((game.random() * 2 - 1) * wide)
		local cx, cy = math.cos(angle), math.sin(angle)
		local copy = game.spawn(shot, x + math.cos(heading) * off, y + math.sin(heading) * off)
		game.set_velocity(copy, cx * speed, cy * speed)
		pcall(function()
			game.set_setting(copy, "amount", math.clamp(math.floor(stats.damage + 0.5), 0, 999), "damage")
			game.set_setting(copy, "lifetime", math.clamp(stats.range / speed, 0.05, 60), "projectile")
			game.set_setting(copy, "stops_at_targets", stats.pierce == 0, "projectile")
		end)
		local finish = book.finish[build.finish or ""]
		local glow = finish and finish.colours and finish.colours.glow
		if glow then
			game.set_colour(copy, rgb(glow))
		end
	end
	return true
end

--- One tick of a flat game's weapon: the same stats, firing copies of a
--- shot the way the body faces, at the pointer, or at the nearest player.
function Workshop.blaster_tick(body, dt)
	local code = if book and carries(body, GUN.gun) then game.get(body, GUN.done) else ""
	local due = string.sub(code, 1, 1)
	-- Nothing to fire until its first build is on.
	if code == "" or code == "-" or due == FRESH_STATS or due == FRESH_LOOKS then
		return
	elseif due == NEW_STATS or due == NEW_LOOKS then
		code = string.sub(code, 2)
	end
	local wait = math.max(0, game.get(body, BLASTER.wait) - dt)
	local reloading = game.get(body, BLASTER.reloading)
	local burst = game.get(body, BLASTER.burst)
	local player = game.player(body)
	local itself = game.setting(body, "by_itself")
	local control = game.setting(body, "fire_control")
	local pressed, held = itself, itself
	if not itself and player ~= 0 and not (carries(body, ME.me) and game.get(body, ME.bench) >= OPEN) then
		local ok, down = pcall(game.pressed, body, control)
		pressed = ok and down
		ok, down = pcall(game.held, body, control)
		held = ok and down
	end
	local reload = false
	if player ~= 0 then
		local ok, down = pcall(game.pressed, body, game.setting(body, "reload_control"))
		reload = ok and down
	end
	local new = code ~= game.get(body, BLASTER.code)
	local loaded, charge = game.get(body, BLASTER.loaded), game.get(body, BLASTER.charge)

	-- Most ticks only count down, which takes no stats.
	if not new then
		if wait == 0 and reloading == 0 and burst == 0 and not (pressed or held or reload) then
			put(body, BLASTER.wait, 0)
			put(body, BLASTER.charge, 0)
			return
		elseif reloading > dt then
			put(body, BLASTER.wait, wait)
			put(body, BLASTER.reloading, reloading - dt)
			return
		elseif wait > 0 and reloading == 0 and charge == 0 and not reload
			and (loaded > 0 or game.get(body, BLASTER.holds) == 0) then
			put(body, BLASTER.wait, wait)
			return
		end
	end
	local build = Workshop.build_of(body)
	if not build then
		return
	end
	local stats = Rules.stats(book, build)
	local spare = game.get(body, BLASTER.spare)
	if new then
		if game.get(body, BLASTER.code) == "" then
			loaded, spare = stats.magazine, stats.spare
		elseif loaded > stats.magazine then
			loaded, spare = stats.magazine, spare + loaded - stats.magazine
		end
		game.set(body, BLASTER.code, code)
		game.set(body, BLASTER.holds, stats.magazine)
		burst = 0
	end

	local counts = stats.magazine > 0
	if reloading > 0 then
		reloading = math.max(0, reloading - dt)
		if reloading == 0 then
			local more = math.min(stats.magazine - loaded, if game.setting(body, "endless") then math.huge else spare)
			loaded += more
			if not game.setting(body, "endless") then
				spare -= more
			end
		end
	elseif counts and loaded < stats.magazine and (reload or (loaded == 0 and (held or itself)))
		and (spare > 0 or game.setting(body, "endless")) then
		reloading, burst = math.max(dt, stats.reload_time), 0
	end

	local wants = if stats.fires == "burst" then pressed or (held and stats.automatic)
		elseif stats.fires == "charge" then false
		else pressed or (held and stats.automatic)
	if stats.fires == "charge" and reloading == 0 then
		-- Held to charge, and it goes when it is full.
		if held and wait == 0 then
			charge = math.min(1, charge + dt / math.max(dt, stats.charge_time))
			wants = charge >= 1
		else
			charge = 0
		end
	end
	if burst == 0 and wants and wait == 0 and reloading == 0 then
		burst = if stats.fires == "burst" then stats.burst_shots else 1
	end
	if burst > 0 and wait == 0 and reloading == 0 then
		if counts and loaded == 0 then
			burst = 0
		else
			local since = (game.tick() - game.get(body, BLASTER.shot)) * dt
			local bloom = math.max(0, game.get(body, BLASTER.bloom) - since * stats.spread_settle)
			if fire(body, player, build, stats, bloom) then
				game.set(body, BLASTER.bloom, math.min(45, bloom + stats.spread_grow))
				game.set(body, BLASTER.shot, game.tick())
				game.set(body, BLASTER.shots, (game.get(body, BLASTER.shots) + 1) % 1000000)
				if counts then
					loaded -= 1
				end
				charge = 0
				burst -= 1
				wait = 60 / stats.fire_rate
				if burst == 0 and stats.fires == "burst" then
					wait += 0.2
				end
				local sound = game.setting(body, "sound")
				if sound then
					game.play(sound)
				end
				game.emit_with("workshop_fired", { loaded = loaded }, body)
			else
				-- Nothing in reach: look again in a moment.
				burst, wait = 0, 0.1
			end
		end
	end
	put(body, BLASTER.wait, wait)
	put(body, BLASTER.reloading, reloading)
	put(body, BLASTER.burst, burst)
	put(body, BLASTER.charge, charge)
	put(body, BLASTER.loaded, loaded)
	put(body, BLASTER.spare, spare)
end

return Workshop
