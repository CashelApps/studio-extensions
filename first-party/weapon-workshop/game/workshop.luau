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
	return game.has(gun, "weapon")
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
		local loaded = game.get(gun, "weapon.ammo")
		if fresh then
			game.set(gun, "weapon.ammo", stats.magazine)
			if Workshop.decides(weapon_id, "spare") then
				game.set(gun, "weapon.reserve", stats.spare)
			end
		elseif stats.magazine > 0 and loaded > stats.magazine then
			-- What no longer fits goes back in the pouch.
			game.set(gun, "weapon.ammo", stats.magazine)
			game.set(gun, "weapon.reserve", math.min(99999, game.get(gun, "weapon.reserve") + loaded - stats.magazine))
		end
	end
end

--- The spread of a weapon whose sights are `aimed` of the way up.
function Workshop.give_spread(gun, weapon_id, hip, aim, aimed)
	if has_weapon(gun) and (Workshop.decides(weapon_id, "spread_hip") or Workshop.decides(weapon_id, "spread_aim")) then
		set(gun, "spread", math.floor((hip + (aim - hip) * aimed) * 1000 + 0.5) / 1000, "weapon")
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
--- `second`. Nil gives the object its own look back.
function Workshop.paint(object, finish, which)
	local colours = finish and finish.colours or {}
	local colour = colours[which or "main"] or colours.main
	local tinted = pcall(function()
		if colour then
			set(object, "material_tint", colour, "object")
		else
			game.set_setting(object, "material_tint", nil, "object")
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
	game.set_setting(object, "material", finish and finish.material or nil, "object")
	game.set_setting(object, "material_slots", finish and finish.slots or nil, "object")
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

--- The build a code gives for this weapon, or nil.
local function read(code, weapon)
	local build = Rules.read_code(book, code)
	if build and (not weapon or build.weapon == weapon.id) then
		return build
	end
	return nil
end

--- The build a weapon object wears, or nil when it isn't one or hasn't had
--- its first tick yet.
function Workshop.build_of(gun)
	if not book or not game.has(gun, "workshop_gun") then
		return nil
	end
	local code = game.get(gun, "workshop_gun.code")
	if code == "" then
		return nil
	end
	return (Rules.read_code(book, code))
end

--- Gives a weapon object another build. It wears it from its next tick.
function Workshop.wear(gun, build)
	game.set(gun, "workshop_gun.code", Rules.code(book, build))
end

-- What a weapon starts play as: a code, a ready-made build's id, `random`,
-- or nothing for as it comes.
local function starts_as(gun, weapon, asked, share)
	if asked == "random" then
		return Bench.roll(book, weapon.id, game.random, share)
	elseif asked and asked ~= "" then
		local ready = book.build[asked]
		if ready and ready.weapon == weapon.id then
			return (Rules.settle(book, { weapon = weapon.id, parts = table.clone(ready.parts or {}), finish = ready.finish or weapon.finish }))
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
	for number in string.gmatch(game.get(gun, "workshop_gun.shown"), "%d+") do
		table.insert(out, tonumber(number))
	end
	return out
end

-- Puts a copy of each part on the gun that isn't on it yet. A part that
-- came off takes itself away when it reads that it is no longer listed.
local function dress(gun, build)
	local id = game.get(gun, "workshop_gun.id")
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
			if was[index + 1] ~= part.number then
				local ok, why = pcall(function()
					if not game.kind_carries(object, "workshop_part.gun") then
						error(`{object} doesn't carry the workshop's part behaviour`, 0)
					end
					local x, y, z = game.world_position_xyz(gun)
					local copy = game.spawn_xyz(object, x, y, z)
					game.set(copy, "workshop_part.gun", id)
					game.set(copy, "workshop_part.slot", index)
					game.set(copy, "workshop_part.number", part.number)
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
	game.set(gun, "workshop_gun.shown", table.concat(now, " "))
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

-- The pieces of a weapon that take a colour of their own: the objects inside
-- it with the part behaviour and a colour chosen. A script can't ask what is
-- inside an object, so on its first tick a weapon looks for the ones at its
-- own place and gives them its number to be known by.
local function pieces_of(gun, fresh)
	local id, out = game.get(gun, "workshop_gun.id"), {}
	local x, y, z
	for _, piece in game.objects("workshop_part") do
		local whose = game.get(piece, "workshop_part.gun")
		if game.get(piece, "workshop_part.slot") == 0 and (whose == id or (fresh and whose == 0)) then
			local paints = game.setting(piece, "paints")
			if paints == "main" or paints == "second" then
				if whose ~= id then
					if not x then
						x, y, z = place_of(gun)
					end
					local px, py, pz = place_of(piece)
					if math.abs(px - x) + math.abs(py - y) + math.abs(pz - z) < 0.02 then
						game.set(piece, "workshop_part.gun", id)
						whose = id
					end
				end
				if whose == id then
					table.insert(out, { object = piece, paints = paints })
				end
			end
		end
	end
	return out
end

-- Stops with what to do when a behaviour was put on an object by hand in a
-- game that was never given the text it remembers.
local function remembers(object, field)
	if not pcall(game.get, object, field) then
		error("Weapon workshop: this game isn't ready for its weapons yet. Press Set up on the Weapon workshop's Overview.", 0)
	end
end

--- One tick of a weapon object. Between changes it reads two texts.
function Workshop.gun_tick(gun)
	remembers(gun, "workshop_gun.code")
	local code, done = game.get(gun, "workshop_gun.code"), game.get(gun, "workshop_gun.done")
	if code == done then
		return
	end
	local fresh = done == "-"
	if not book then
		game.set(gun, "workshop_gun.done", code)
		game.log("Weapon workshop: this game has no weapon-kit module yet, so its weapons stay as they are.")
		return
	end
	local weapon = Workshop.weapon_of(gun, game.setting(gun, "weapon"))
	if not weapon then
		game.set(gun, "workshop_gun.done", code)
		game.log(`Weapon workshop: the kit has no weapon for {tostring(game.kind(gun))}.`)
		return
	end
	if fresh then
		-- A number of its own, for its parts to find it by.
		local id = (game.kept("workshop.guns") or 0) + 1
		game.keep("workshop.guns", id)
		game.set(gun, "workshop_gun.id", id)
	end
	local before = if fresh then nil else read(done, weapon)
	local build
	if code ~= "" then
		build = read(code, weapon)
		if not build then
			game.log(`Weapon workshop: {code} is no code for the {weapon.name}.`)
		end
	end
	build = build or before or starts_as(gun, weapon, game.setting(gun, "build"), game.setting(gun, "luck"))
	code = Rules.code(book, build)

	local stats = Rules.stats(book, build)
	local aimed = game.get(gun, "workshop_gun.aimed") / 4
	Workshop.give_stats(gun, weapon.id, stats, aimed, fresh)
	game.set(gun, "workshop_gun.hip", stats.spread_hip)
	game.set(gun, "workshop_gun.steady", stats.spread_aim)
	game.set(gun, "workshop_gun.aim_time", stats.aim_time)
	game.set(gun, "workshop_gun.zoom", stats.zoom)
	game.set(gun, "workshop_gun.sway", stats.sway)
	game.set(gun, "workshop_gun.walk", stats.move_speed)
	game.set(gun, "workshop_gun.aim_walk", stats.aim_move_speed)

	local finish = book.finish[build.finish or ""]
	local pieces = pieces_of(gun, fresh)
	if finish or (before and before.finish) then
		Workshop.paint(gun, finish, "main")
		for _, piece in pieces do
			Workshop.paint(piece.object, finish, piece.paints)
		end
	end
	dress(gun, build)
	game.set(gun, "workshop_gun.code", code)
	game.set(gun, "workshop_gun.done", code)
	if not fresh then
		game.emit_with("workshop_changed", { code = code, weapon = weapon.id }, gun)
	end
end

--------------------------------------------------------------------------------
-- A part: a copy that hangs on its gun until it comes off
--------------------------------------------------------------------------------

local FLAT = 9

-- Puts a flat part where its gun shows it: ahead the way the gun faces, as
-- far as the kit has it along the barrel, and as far up.
local function beside(part, gun, place)
	local x, y = game.position(gun)
	local ahead, across = 1, 0
	if game.has(gun, "facing") then
		ahead, across = game.get(gun, "facing.x"), game.get(gun, "facing.y")
		if ahead ~= 0 then
			across = 0
		end
	end
	local at = if place then place.at else { 0, 0, 0 }
	game.set_position(part, x - at[3] * ahead, y - at[3] * across + at[2])
end

-- The gun a part's copy was made for: what it hangs on, or on its first
-- tick, when it hangs on nothing yet, the one with its number.
local function gun_of(part, step)
	if step > 1 and step ~= FLAT then
		return (game.holder(part))
	end
	local id = game.get(part, "workshop_part.gun")
	for _, gun in game.objects("workshop_gun") do
		if game.get(gun, "workshop_gun.id") == id then
			return gun
		end
	end
	return nil
end

--- One tick of a part's copy.
function Workshop.part_tick(part)
	if game.get(part, "workshop_part.slot") == 0 then
		-- The part as the game placed it, to look at or pick up, or a piece of
		-- a weapon, which paints it.
		return
	end
	local step = game.get(part, "workshop_part.step")
	local gun = gun_of(part, step)
	if not gun or not game.has(gun, "workshop_gun") then
		game.despawn(part)
		return
	end
	local slot, number = game.get(part, "workshop_part.slot"), game.get(part, "workshop_part.number")
	local shown = game.get(gun, "workshop_gun.shown")
	if step ~= FLAT and step >= 2 and shown == game.get(part, "workshop_part.seen") then
		return
	end
	local build = Workshop.build_of(gun)
	if not build or shown_by(gun)[slot + 1] ~= number then
		game.despawn(part)
		return
	end
	local place = Mounts.part(book, build, book.slots[slot].id)
	if step == 0 then
		-- Where it hangs is asked for first; its nudge there on the next
		-- tick, once it does.
		if not pcall(game.hang, part, gun, place and place.point or HANGS) then
			-- Nothing hangs in a flat game: it is put beside its gun each tick.
			game.set(part, "workshop_part.step", FLAT)
			beside(part, gun, place)
			return
		end
		if place and place.size ~= 1 then
			local x, y, z = game.size(part)
			game.set_size(part, x * place.size, y * place.size, z * place.size)
		end
		game.set(part, "workshop_part.step", 1)
	elseif step == FLAT and shown == game.get(part, "workshop_part.seen") then
		beside(part, gun, place)
	else
		if step == FLAT then
			beside(part, gun, place)
		elseif place then
			game.set_grip(part, gripped(place))
		end
		local look = book.part_numbered[number].look
		if look.paint then
			Workshop.paint(part, book.finish[build.finish or ""], look.paint)
		end
		if step ~= FLAT then
			game.set(part, "workshop_part.step", 2)
		end
		game.set(part, "workshop_part.seen", shown)
	end
end

--------------------------------------------------------------------------------
-- The player: what they own, what they hold, and the bench they stand at
--------------------------------------------------------------------------------

local CLOSED, NEAR, OPEN = 0, 1, 2
Workshop.CLOSED, Workshop.NEAR, Workshop.OPEN = CLOSED, NEAR, OPEN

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
		owned = Workshop.owned(player),
	}
end

--- The workshop weapon a character has in hand, else the first it carries,
--- else the character itself when it is one, as in a flat game.
function Workshop.gun_of(body)
	local ok, held = pcall(game.in_hand, body)
	if ok and held and game.has(held, "workshop_gun") then
		return held, true
	end
	if game.has(body, "workshop_gun") then
		return body, true
	end
	local carried
	ok, carried = pcall(game.carried, body)
	if ok and carried then
		for _, thing in carried do
			if game.has(thing, "workshop_gun") then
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
	if game.kept(key(player, "loaded")) then
		return
	end
	game.keep(key(player, "loaded"), true)
	if game.setting(body, "remembers") then
		pcall(function()
			local owned = game.save_get(SAVE, `{player}.owned`)
			local builds = game.save_get(SAVE, `{player}.builds`)
			if owned and owned ~= "" then
				game.keep(key(player, "owned"), owned)
			end
			if builds and builds ~= "" then
				game.keep(key(player, "builds"), builds)
			end
		end)
	end
end

-- The builds a player keeps, one code for each weapon.
local function builds_of(player)
	local out = {}
	for code in string.gmatch(game.kept(key(player, "builds")) or "", "%S+") do
		local build = Rules.read_code(book, code)
		if build then
			out[build.weapon] = code
		end
	end
	return out
end

local function keep_build(player, build)
	local builds = builds_of(player)
	builds[build.weapon] = Rules.code(book, build)
	local list = {}
	for _, code in builds do
		table.insert(list, code)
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

-- Puts what the bench shows on the player's object, where their screen
-- reads it.
local function show(body, build, session, holder)
	local view = Bench.view(book, build, session, holder)
	local packed = Bench.pack(book, build, view)
	packed.code = view.code
	local room = Workshop.ROOM
	if game.has(body, "workshop_gun") then
		-- In a flat game the weapon's own texts are on the same object.
		room -= 3 * #packed.code + #game.get(body, "workshop_gun.shown")
	end
	for _, text in packed do
		room -= #text
	end
	packed.note = clipped(view.note, math.min(72, room))
	packed.says = clipped(view.says, math.min(96, room - #packed.note))
	-- Shorter ones first, so the object never holds too much on the way.
	for _, name in TEXTS do
		if #packed[name] <= #game.get(body, "workshop." .. name) then
			put(body, "workshop." .. name, packed[name])
		end
	end
	for _, name in TEXTS do
		put(body, "workshop." .. name, packed[name])
	end
	local weapon = 0
	for index, entry in book.weapons do
		if entry.id == build.weapon then
			weapon = index
		end
	end
	put(body, "workshop.weapon", weapon)
	put(body, "workshop.slot", session.slot)
end

-- Opening and closing ----------------------------------------------------------

--- Shuts a player's bench.
function Workshop.shut(body)
	local player = game.player(body)
	game.keep(key(player, "bench"), nil)
	game.keep(key(player, "here"), nil)
	put(body, "workshop.bench", CLOSED)
	blank(body)
end

--- Opens the bench for a player, for the weapon in their hand. Says
--- whether it opened.
function Workshop.open(body)
	local player = game.player(body)
	local gun = Workshop.gun_of(body)
	local build = gun and Workshop.build_of(gun)
	if not build then
		Workshop.tell(body, "Hold a weapon to work on it.")
		return false
	end
	local session = Bench.open(book, build)
	game.keep(key(player, "bench"), session)
	put(body, "workshop.bench", OPEN)
	show(body, build, session, holder_of(body, player))
	game.emit_with("workshop_opened", { weapon = build.weapon }, body)
	return true
end

--- Shows a player a line of text for a few seconds.
function Workshop.tell(body, text)
	if game.get(body, "workshop.bench") == OPEN then
		return
	end
	put(body, "workshop.says", clipped(text, 96))
	game.keep(key(game.player(body), "until"), game.tick() + 180)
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
	for _, bench in around(body, FAR, "workshop_bench") do
		if apart(body, bench) <= game.get(bench, "workshop_bench.reach") then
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

-- One tick of the bench: the key that opens it, and what its screen sends.
local function bench_tick(body, player)
	local state = game.get(body, "workshop.bench")
	local ok, args = pcall(game.pressed_with, body, Workshop.ACTION)
	if not ok then
		return
	end
	local pressed = game.pressed(body, Workshop.ACTION)
	local act = if args and #args > 0 then args else nil

	if state ~= OPEN then
		-- Looked for a few times a second, not every tick.
		if pressed or (game.tick() + player) % 10 == 0 then
			local near = in_reach(body)
			put(body, "workshop.bench", if near and game.setting(body, "opens") == "bench" then NEAR else CLOSED)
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
	local heard, here = pcall(game.pressed, body, Workshop.HERE)
	local last = game.kept(key(player, "here"))
	if heard and here then
		game.keep(key(player, "here"), game.time())
	elseif last and game.time() - last > SILENT then
		Workshop.shut(body)
		return
	end
	local session = game.kept(key(player, "bench"))
	local gun = Workshop.gun_of(body)
	local build = gun and Workshop.build_of(gun)
	if not session or not build then
		Workshop.shut(body)
		return
	end
	local holder = holder_of(body, player)
	-- What a player can pay for or has reached may change while it is open.
	local mark = `{build.weapon} {holder.level} {holder.money} {game.get(gun, "workshop_gun.code")}`
	if not act and session.mark == mark then
		if game.tick() % 30 == 0 and not in_reach(body) then
			Workshop.shut(body)
		end
		return
	end
	if session.weapon and session.weapon ~= build.weapon then
		session = Bench.open(book, build)
	end
	if act then
		local made, now, effect = Bench.act(book, build, session, holder, act)
		session = now
		if effect.buy then
			session = pay(body, player, session, effect.buy)
			holder = holder_of(body, player)
		end
		if effect.changed then
			build = made
			Workshop.wear(gun, build)
			keep_build(player, build)
			save(body, player)
		end
	end
	session.weapon = build.weapon
	session.mark = `{build.weapon} {holder.level} {holder.money} {Rules.code(book, build)}`
	game.keep(key(player, "bench"), session)
	show(body, build, session, holder)
end

--------------------------------------------------------------------------------
-- Aiming: sights up, view closer, steadier and slower
--------------------------------------------------------------------------------

local WALKS = {
	{ kind = "character.move", keys = { "walk_speed", "run_speed" } },
	{ kind = "platformer.move", keys = { "run_speed" } },
	{ kind = "topdown.move", keys = { "speed" } },
}

-- Walks at `share` percent of the character's own speed, or gives it back.
local function walk(body, player, share)
	local at = key(player, "walk")
	local was = game.kept(at)
	if (was and was.share or 100) == share then
		return
	end
	local own = was and was.own or {}
	for _, move in WALKS do
		for _, name in move.keys do
			local id = `{move.kind}/{name}`
			pcall(function()
				if own[id] == nil then
					own[id] = game.setting(body, name, move.kind)
				end
				if share == 100 then
					game.set_setting(body, name, nil, move.kind)
				elseif own[id] then
					game.set_setting(body, name, own[id] * share / 100, move.kind)
				end
			end)
		end
	end
	game.keep(at, if share == 100 then nil else { share = share, own = own })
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

-- Brings a gun held in front of a first-person camera up to the eye.
local function pose(body, player, gun, up)
	local at = key(player, "pose")
	local rest = game.kept(at)
	if up <= 0 then
		if rest and rest.gun == game.get(gun, "workshop_gun.id") then
			game.set_grip(gun, table.unpack(rest.grip))
		end
		if rest then
			game.keep(at, nil)
		end
		return
	end
	if rest and rest.gun ~= game.get(gun, "workshop_gun.id") then
		rest = nil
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
		rest = { gun = game.get(gun, "workshop_gun.id"), grip = { x, y, z, qx, qy, qz, qw }, eye = eye }
		game.keep(at, rest)
	end
	local grip, eye = rest.grip, rest.eye
	-- The camera's axes, as a point has them: x to the left, z ahead.
	local tx, ty, tz = eye[1], -eye[2], game.setting(body, "eye_distance") + eye[3]
	local function to(from, goal)
		return from + (goal - from) * up
	end
	-- Its turn goes level with the view the short way round.
	local s = if grip[7] < 0 then -1 else 1
	local qx, qy, qz, qw = to(grip[4] * s, 0), to(grip[5] * s, 0), to(grip[6] * s, 0), to(grip[7] * s, 1)
	local n = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
	game.set_grip(gun, to(grip[1], tx), to(grip[2], ty), to(grip[3], tz), qx / n, qy / n, qz / n, qw / n)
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

local function aim_tick(body, player, dt)
	local aim = game.get(body, "workshop.aim")
	local gun, in_hand = Workshop.gun_of(body)
	local worn = gun and in_hand and game.get(gun, "workshop_gun.done") ~= "-"
	local wants = false
	if worn and game.setting(body, "aims") then
		local ok, held = pcall(game.held, body, game.setting(body, "aim_control"))
		wants = ok and held and game.get(body, "workshop.bench") ~= OPEN
			and not (game.has(gun, "weapon") and game.get(gun, "weapon.reloading") > 0)
	end
	if game.setting(body, "walking") then
		if worn then
			walk(body, player, game.get(gun, if aim >= 0.5 then "workshop_gun.aim_walk" else "workshop_gun.walk"))
		else
			walk(body, player, 100)
		end
	end
	if not wants and aim == 0 then
		return
	end

	local time = if worn then math.max(dt, game.get(gun, "workshop_gun.aim_time")) else 0.15
	local now = math.clamp(aim + (if wants then dt else -dt) / time, 0, 1)
	now = math.floor(now * 1000 + 0.5) / 1000
	if now ~= aim then
		game.set(body, "workshop.aim", now)
		if (now >= THROUGH) ~= (aim >= THROUGH) then
			game.set(body, "workshop.scope", now >= THROUGH and worn and scoped(gun))
		end
	end
	local up, was_up = now * now * (3 - 2 * now), aim * aim * (3 - 2 * aim)

	if worn then
		local step = math.floor(up * 4 + 0.5)
		if step ~= game.get(gun, "workshop_gun.aimed") then
			game.set(gun, "workshop_gun.aimed", step)
			local build = Workshop.build_of(gun)
			if build then
				Workshop.give_spread(gun, build.weapon, game.get(gun, "workshop_gun.hip"), game.get(gun, "workshop_gun.steady"), step / 4)
			end
		end
	end

	-- The rest is what a player sees through a 3D camera.
	pcall(function()
		if now ~= aim then
			local at = key(player, "view")
			local wide = game.kept(at)
			if not wide then
				wide = game.camera_field_of_view(player)
				game.keep(at, wide)
			end
			local zoom = if worn then 1 + (game.get(gun, "workshop_gun.zoom") - 1) * up else 1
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
	if worn and game.has(body, "look") then
		local sway = game.get(gun, "workshop_gun.sway")
		local seconds = game.time()
		local yaw, pitch = drift(sway, up, seconds)
		local was_yaw, was_pitch = drift(sway, was_up, seconds - dt)
		if yaw ~= was_yaw then
			game.set(body, "look.yaw", wrapped(game.get(body, "look.yaw") + yaw - was_yaw))
		end
		if pitch ~= was_pitch then
			game.set(body, "look.pitch", math.clamp(game.get(body, "look.pitch") + pitch - was_pitch, -9000, 9000))
		end
	end
end

--- One tick of a player's character.
function Workshop.player_tick(body, dt)
	local player = game.player(body)
	if not book or player == 0 then
		return
	end
	remembers(body, "workshop.fit")
	load(body, player)

	-- A weapon newly in hand: take its sights down, and give it the
	-- player's own build when they keep one for it.
	local gun = Workshop.gun_of(body)
	local id = gun and game.get(gun, "workshop_gun.id") or 0
	if id ~= (game.kept(key(player, "gun")) or 0) then
		game.keep(key(player, "gun"), id)
		if id ~= 0 and game.setting(body, "keeps") == "with_player" then
			local build = Workshop.build_of(gun)
			local own = build and builds_of(player)[build.weapon]
			if own then
				game.set(gun, "workshop_gun.code", own)
			end
		end
	end

	bench_tick(body, player)
	aim_tick(body, player, dt)

	local off = game.kept(key(player, "until"))
	if off and game.tick() >= off then
		game.keep(key(player, "until"), nil)
		if game.get(body, "workshop.bench") ~= OPEN then
			put(body, "workshop.says", "")
		end
	end
end

--------------------------------------------------------------------------------
-- Parts lying in the world
--------------------------------------------------------------------------------

--- A player touched a part to find: it is theirs from then on.
function Workshop.found(thing, body)
	if not book or not game.has(body, "workshop") or game.player(body) == 0 then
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
	if game.get(bench, "workshop_bench.reach") ~= reach then
		game.set(bench, "workshop_bench.reach", reach)
	end
	local near = false
	for _, body in around(bench, reach, "workshop") do
		near = near or game.player(body) ~= 0
	end
	if near ~= game.get(bench, "workshop_bench.near") then
		game.set(bench, "workshop_bench.near", near)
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
	if game.has(body, "facing") then
		fx, fy = game.get(body, "facing.x"), game.get(body, "facing.y")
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
	local build = Workshop.build_of(body)
	if not build then
		return
	end
	local B = "workshop_blaster."
	local wait = math.max(0, game.get(body, B .. "wait") - dt)
	local reloading = game.get(body, B .. "reloading")
	local burst = game.get(body, B .. "burst")
	local player = game.player(body)
	local itself = game.setting(body, "by_itself")
	local control = game.setting(body, "fire_control")
	local pressed, held = itself, itself
	if not itself and player ~= 0 and not (game.has(body, "workshop") and game.get(body, "workshop.bench") == OPEN) then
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
	local code = game.get(body, "workshop_gun.done")
	local new = code ~= game.get(body, B .. "code")

	local idle = wait == 0 and reloading == 0 and burst == 0 and not (pressed or held or reload or new)
	if idle then
		put(body, B .. "wait", 0)
		put(body, B .. "charge", 0)
		return
	end
	local stats = Rules.stats(book, build)
	local loaded, spare = game.get(body, B .. "loaded"), game.get(body, B .. "spare")
	if new then
		if game.get(body, B .. "code") == "" then
			loaded, spare = stats.magazine, stats.spare
		elseif loaded > stats.magazine then
			loaded, spare = stats.magazine, spare + loaded - stats.magazine
		end
		game.set(body, B .. "code", code)
		game.set(body, B .. "holds", stats.magazine)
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

	local charge = game.get(body, B .. "charge")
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
			local since = (game.tick() - game.get(body, B .. "shot")) * dt
			local bloom = math.max(0, game.get(body, B .. "bloom") - since * stats.spread_settle)
			if fire(body, player, build, stats, bloom) then
				game.set(body, B .. "bloom", math.min(45, bloom + stats.spread_grow))
				game.set(body, B .. "shot", game.tick())
				game.set(body, B .. "shots", (game.get(body, B .. "shots") + 1) % 1000000)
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
	put(body, B .. "wait", wait)
	put(body, B .. "reloading", reloading)
	put(body, B .. "burst", burst)
	put(body, B .. "charge", charge)
	put(body, B .. "loaded", loaded)
	put(body, B .. "spare", spare)
end

return Workshop
