-- The Cashel layer under the battle rules: it reads the regiments in play
-- into the plain tables `battle` works on, writes back what changed, and
-- lays the battle's flat ground over the game's, in 3D and in a flat game
-- seen from above. Everything a battle is lives in the regiments' and the
-- battle's shared state, so a save, a rollback and a player who joins late
-- see the same one.
local Book = require(game.ReplicatedStorage["cashel-huge_battles-book"])
local Battle = require(game.ReplicatedStorage["cashel-huge_battles-core"])

local Field = {}

local abs, floor, max, min, sqrt = math.abs, math.floor, math.max, math.min, math.sqrt

local REGIMENT = "cashel.huge_battles.regiment"
local BATTLE = "cashel.huge_battles.battle"
local GROUND = "cashel.huge_battles.ground"
Field.REGIMENT, Field.BATTLE, Field.GROUND = REGIMENT, BATTLE, GROUND

-- The battle's phases, by number.
Field.WAITING, Field.FIGHTING, Field.OVER = 0, 1, 2
-- The most armies a battle holds.
Field.ARMIES = 4

local MODE, ORDER = {}, {}
for i, name in Battle.modes do
	MODE[name] = i
end
for i, name in Battle.orders do
	ORDER[name] = i
end

-- The ready-made kinds and formations with every number filled in, once, as
-- the script loads.
local KINDS, FORMATIONS = {}, {}
for i, name in Book.kind_order do
	KINDS[i] = Book.kind(name)
end
for i, name in Book.formation_order do
	FORMATIONS[i] = Book.formation(name)
end

-- How each of the book's shapes is drawn: the engine's `ranks.shape`.
local SHAPES = { block = 1, wedge = 2, ring = 3, hollow = 4, scatter = 5 }
-- What the ranks are drawn doing in each mode.
local DOING = { fighting = 1, fleeing = 3 }

-- The names of the shared values each part keeps, put together here. A game
-- has them only once something in it carries the part, and until then the
-- engine refuses a script that writes one out in a call, so a script asks by
-- `Field.Battle.phase`. A part's own name is its `part`.
local function names(part: string, fields: string)
	local all = { part = part }
	for field in string.gmatch(fields, "%S+") do
		all[field] = part .. "." .. field
	end
	return table.freeze(all)
end
local OfBattle = names("battle", "phase winner time seed steps pace news news_before")
local OfRegiment =
	names("regiment", "men heart doing foes goal face heading speed home via wear clocks place luck score block")
local OfGround = names("battle_ground", "on")
local OfRanks = names("ranks", "count files shape spread doing against beat")
Field.Battle, Field.Regiment = OfBattle, OfRegiment
Field.Commander = names("commander", "land")

-- Every object with a part; none when nothing in the game carries it.
function Field.with_part(part: string)
	local taken, list = pcall(game.objects, part)
	return if taken then list else {}
end

-- The game's battle, if it has one.
function Field.battle()
	local taken, battle = pcall(game.first_object, OfBattle.part)
	return if taken then battle else nil
end

-- Whether an object has a part, in a game where nothing may.
function Field.has(object, part: string): boolean
	local taken, has = pcall(game.has, object, part)
	return taken and has
end

-- One number from several small ones. Each has room for `size` values;
-- 2^53 is as far as a number counts exactly.
local function pack(values, sizes): number
	local out = 0
	for i = #sizes, 1, -1 do
		out = out * sizes[i] + max(0, min(sizes[i] - 1, floor(values[i] + 0.5)))
	end
	return out
end

-- What changes, in one number: volleys left, files, files asked for,
-- formation, running, slipping away, the side its foe is on, how often it has
-- run and whether it wants a way round the walls. Read and written ten times a
-- second for every regiment there is, so it is spelled out.
local function pack_live(r): number
	return min(1023, r.ammo) + 1024 * (min(1023, r.files) + 1024 * (min(1023, floor(r.want_files)) + 1024 * (
		r.form + 64 * (r.run + 2 * (r.slip + 2 * (r.foe_side + 4 * (min(15, r.routs) + 16 * r.seek))))
	)))
end

local function read_live(p: number)
	local ammo, files, want_files = p % 1024, floor(p / 1024) % 1024, floor(p / 1048576) % 1024
	p = floor(p / 1073741824)
	return ammo, files, want_files, p % 64, floor(p / 64) % 2, floor(p / 128) % 2, floor(p / 256) % 4, floor(p / 1024) % 16, floor(p / 16384) % 2
end

-- What doesn't: kind, army, side, general, stands its ground, seconds until
-- it arrives, whether it is drawn as ranks, soldiers to each figure, whether
-- a flat object stretches to its block, and how far apart its ranks are set to
-- stand, in centimetres.
local function pack_made(r): number
	return r.kind + 128 * (r.army + 8 * (r.side + 8 * ((if r.general then 1 else 0) + 2 * (
		(if r.stance == "stand" then 1 else 0) + 2 * (min(4095, r.arrive) + 4096 * ((if r.ranked then 1 else 0) + 2 * (min(255, r.per_figure) + 256 * ((if r.fits then 1 else 0) + 2 * min(8191, r.gap)))))
	))))
end

local function read_made(p: number)
	local kind, army, side = p % 128, floor(p / 128) % 8, floor(p / 1024) % 8
	p = floor(p / 8192)
	return kind, army, side, p % 2 == 1, floor(p / 2) % 2 == 1, floor(p / 4) % 4096, floor(p / 16384) % 2 == 1, floor(p / 32768) % 256, floor(p / 8388608) % 2 == 1, floor(p / 16777216)
end

-- Two times in one number, in thousandths of a second: how long it has stood
-- still, ten seconds more than it is so that the time it still needs to form
-- up fits, and how long out of a fight. And its run-up in ten-thousandths with
-- what is left of its charge landing in thousandths.
local CLOCK, FORMING = 4000000, 10
local RUN_UP = 100000
local function two(a: number, b: number, size: number): number
	return max(0, min(size - 1, floor(a + 0.5))) + size * max(0, min(1000000, floor(b + 0.5)))
end

-- What a battle's screens can tell the player of, the most telling last,
-- and how one line of it packs: what happened, the kind and the army.
local NEWS = { rallied = 1, arrived = 2, destroyed = 3, broke = 4, general_fell = 5 }
local STORY = { 16, 128, 8 }

local PLAIN = { kinds = KINDS, formations = FORMATIONS, kind_names = Book.kind_order, formation_names = Book.formation_order }

-- The book a battle plays by: the ready-made kinds and formations, then the
-- game's own, each by its number.
function Field.book(battle)
	local own_kinds = battle and game.setting(battle, "own_kinds", BATTLE) or ""
	local own_formations = battle and game.setting(battle, "own_formations", BATTLE) or ""
	if own_kinds == "" and own_formations == "" then
		return PLAIN
	end
	local book = table.clone(PLAIN)
	if own_kinds ~= "" then
		local own, order = Book.kinds_from(own_kinds)
		book.kinds, book.kind_names = table.clone(KINDS), table.clone(Book.kind_order)
		for _, name in order do
			local at = table.find(Book.kind_order, name) or #book.kinds + 1
			book.kinds[at], book.kind_names[at] = Book.kind(name, own), name
		end
	end
	if own_formations ~= "" then
		local own, order = Book.formations_from(own_formations)
		book.formations, book.formation_names = table.clone(FORMATIONS), table.clone(Book.formation_order)
		for _, name in order do
			local at = table.find(Book.formation_order, name) or #book.formations + 1
			book.formations[at], book.formation_names[at] = Book.formation(name, own), name
		end
	end
	return book
end

-- A formation by its name, its number or "next"; nil when there is none.
function Field.formation(book, name, now: number?): (any, number?)
	local at
	if name == "next" then
		at = (now or 0) % #book.formations + 1
	elseif type(name) == "number" then
		at = name
	else
		at = table.find(book.formation_names, Book.name(tostring(name)))
	end
	if not at or not book.formations[at] then
		return nil
	end
	return book.formations[at], at
end

-- Whether the battle is on a flat game's plane, seen from above. The battle
-- finds out what kind of game it is in on its first tick and keeps it, so
-- nobody takes a level at height 0 for a flat one.
function Field.flat(battle): boolean
	local world = game.setting(battle, "world", BATTLE)
	if world ~= "auto" then
		return world == "two_d"
	end
	local _, plane = game.get(battle, OfBattle.steps)
	if plane == 0 then
		-- Only a 3D object looks at anything.
		return not pcall(game.looked_at, battle, battle)
	end
	return plane == 2
end

-- The way an object faces, on the battle's ground.
local function facing(object): (number, number)
	local x, y, z, w = game.rotation(object)
	return -2 * (x * z + w * y), 2 * (x * x + y * y) - 1
end

-- The turn that faces (fx, fz), about the world's up.
local function turn_to(fx: number, fz: number): (number, number)
	local c = sqrt(max(0, (1 - fz) * 0.5))
	if c < 1e-4 then
		return 1, 0
	end
	local y = -fx / (2 * c)
	local long = sqrt(y * y + c * c)
	return y / long, c / long
end

-- Where an army of a flat game looks, whose objects have no turn to read: at
-- the middle of all the others.
local function ahead(b, army: number): (number, number)
	local middles = b.middles
	if not middles then
		middles = {}
		b.middles = middles
		local all = Field.with_part(OfRegiment.part)
		local xs, ys = game.positions(all)
		for i, object in all do
			local own = game.setting(object, "army", REGIMENT)
			local m = middles[own] or { 0, 0, 0 }
			m[1] += xs[i]
			m[2] -= ys[i]
			m[3] += 1
			middles[own] = m
		end
	end
	local ox, oz, n = 0, 0, 0
	for other, m in middles do
		if other ~= army then
			ox += m[1]
			oz += m[2]
			n += m[3]
		end
	end
	local m = middles[army]
	if n == 0 or not m then
		return 1, 0
	end
	local dx, dz = ox / n - m[1] / m[3], oz / n - m[2] / m[3]
	local long = max(1e-6, sqrt(dx * dx + dz * dz))
	return dx / long, dz / long
end

-- What a regiment is, from its settings, when it first joins the battle.
local function join(b, book, battle, object, x: number, y: number, z: number)
	local function said(key)
		return game.setting(object, key, REGIMENT)
	end
	local words = said("kind")
	local kind = table.find(book.kind_names, words) or table.find(book.kind_names, Book.name(words))
	if not kind then
		game.log(`huge battles: there is no kind of soldier called "{words}"; {game.kind(object)} fights as swordsmen`)
		kind = 2
	end
	words = said("formation")
	local form = table.find(book.formation_names, words) or table.find(book.formation_names, Book.name(words)) or 1
	local army = said("army")
	local fx, fz
	if b.flat then
		fx, fz = ahead(b, army)
	else
		fx, fz = facing(object)
	end
	local r = Battle.add(b, {
		id = object + 1,
		k = book.kinds[kind],
		f = book.formations[form],
		army = army,
		side = game.setting(battle, `side_{army}`, BATTLE) or army,
		soldiers = if said("soldiers") > 0 then said("soldiers") else nil,
		general = said("general"),
		stance = if said("stands") then "stand" else "engage",
		arrive = floor(said("arrive")),
		files = said("files"),
		x = x,
		y = y,
		z = z,
		fx = fx,
		fz = fz,
	})
	r.kind, r.form = kind, form
	-- Only ranks have this setting. An object can carry their shared values
	-- without them, in a game that draws its regiments its own way.
	local apart = game.setting(object, "side_gap", OfRanks.part)
	r.ranked = apart ~= nil
	r.gap = if apart then floor(apart * 100 + 0.5) else 0
	r.per_figure = said("per_figure")
	r.fits = b.flat and said("fits")
	return r
end

-- How fast the battle runs now, `dt` seconds a tick: its own speed times
-- what the players set. 0 holds it still, and orders still go through. It
-- takes a tick to look and a tick to step, and a step of a third of a second
-- is as long as a big battle has room for, so it is never faster than that.
function Field.pace(battle, dt: number): number
	return min(1 / (6 * dt), game.setting(battle, "speed", BATTLE) * game.get(battle, OfBattle.pace) * 0.01)
end

-- A regiment as the battle's rules have it, with what only this layer knows:
-- its object, its kind and formation by number, how it is drawn and which
-- player has picked it.
local BLANK = table.clone(Battle.blank)
BLANK.object, BLANK.kind, BLANK.form = 0, 1, 1
BLANK.ranked, BLANK.per_figure, BLANK.fits, BLANK.gap, BLANK.picked = false, 1, false, 0, 0

-- The battle and its regiments, read from shared state into the tables the
-- battle rules work on. Regiments that haven't joined yet do, unless it
-- wants only those that `joined` and how many are `new`.
function Field.load(battle, list, book, dt: number?, joined: boolean?)
	local get = game.get
	local seed = get(battle, OfBattle.seed)
	local b = Battle.new(nil, if seed > 0 then seed else max(1, game.setting(battle, "seed", BATTLE)))
	for _, row in Battle.rules do
		b.rules[row[1]] = game.setting(battle, row[1], BATTLE)
	end
	b.rules.speed = Field.pace(battle, dt or 1 / 60)
	b.time = get(battle, OfBattle.time)
	b.steps, b.plane = get(battle, OfBattle.steps)
	b.phase = if get(battle, OfBattle.phase) == Field.OVER then "over" else "fighting"
	b.winner = get(battle, OfBattle.winner)
	b.book = book
	b.object = battle
	b.new = 0

	local xs, ys, zs = game.positions(list)
	b.flat = Field.flat(battle)
	if b.flat then
		-- Up the screen is away: the battle's z runs the other way.
		zs = table.create(#list, 0)
		for i, y in ys do
			zs[i] = -y
			ys[i] = 0
		end
	end
	local many = game.get_many
	local strength, start = many(list, OfRegiment.men)
	local morale, tired = many(list, OfRegiment.heart)
	local mode, order = many(list, OfRegiment.doing)
	local target, foe = many(list, OfRegiment.foes)
	local goal_x, goal_z = many(list, OfRegiment.goal)
	local face_x, face_z = many(list, OfRegiment.face)
	local fx, fz = many(list, OfRegiment.heading)
	local vx, vz = many(list, OfRegiment.speed)
	local home_x, home_z = many(list, OfRegiment.home)
	local via_x, via_z = many(list, OfRegiment.via)
	local hurt, shock = many(list, OfRegiment.wear)
	local clocks, charge = many(list, OfRegiment.clocks)
	local fortune, load = many(list, OfRegiment.luck)
	local kills, picked = many(list, OfRegiment.score)
	local live, made = many(list, OfRegiment.block)

	local kinds, formations = book.kinds, book.formations
	for i, object in list do
		if made[i] == 0 then
			if joined then
				b.new += 1
			else
				local r = join(b, book, battle, object, xs[i], ys[i], zs[i])
				r.object = object
			end
		else
			local ammo, files, want_files, form, run, slip, foe_side, routs, seek = read_live(live[i])
			local kind, army, side, general, stands, arrive, ranked, per_figure, fits, gap = read_made(made[i])
			local stood, run_up = clocks[i] % CLOCK, charge[i] % RUN_UP
			local r = table.clone(BLANK)
			r.object = object
			r.id = object + 1
			r.kind = kind
			r.army = army
			r.side = side
			r.k = kinds[kind] or KINDS[2]
			r.form = form
			r.f = formations[form] or FORMATIONS[1]
			r.general = general
			r.stance = if stands then "stand" else "engage"
			r.arrive = arrive
			r.ranked = ranked
			r.per_figure = per_figure
			r.fits = fits
			r.gap = gap
			r.x = xs[i]
			r.z = zs[i]
			r.y = ys[i]
			r.fx = fx[i]
			r.fz = fz[i]
			r.vx = vx[i]
			r.vz = vz[i]
			r.momentum = run_up / 10000
			r.strength = strength[i]
			r.start = start[i]
			r.hurt = hurt[i]
			r.morale = morale[i]
			r.fortune = fortune[i]
			r.tired = tired[i]
			r.shock = shock[i]
			r.load = load[i]
			r.ammo = ammo
			r.stood = stood / 1000 - FORMING
			r.foe = foe[i]
			r.foe_side = foe_side
			r.impact = floor(charge[i] / RUN_UP) / 1000
			r.kills = kills[i]
			r.picked = picked[i]
			r.routs = routs
			r.calm = floor(clocks[i] / CLOCK) / 1000
			r.mode = Battle.modes[mode[i]] or "waiting"
			r.order = Battle.orders[order[i]] or "hold"
			r.target = target[i]
			r.goal_x = goal_x[i]
			r.goal_z = goal_z[i]
			r.run = run
			r.slip = slip
			r.face_x = face_x[i]
			r.face_z = face_z[i]
			r.files = files
			r.want_files = want_files
			r.home_x = home_x[i]
			r.home_z = home_z[i]
			r.via_x = via_x[i]
			r.via_z = via_z[i]
			r.seek = seek
			local long = sqrt(r.fx * r.fx + r.fz * r.fz)
			if long < 0.5 then
				-- Something else wrote a facing that is no way at all.
				r.fx, r.fz = 0, -1
			elseif abs(long - 1) > 1e-3 then
				r.fx, r.fz = r.fx / long, r.fz / long
			end
			b.regiments[#b.regiments + 1] = r
			Battle.shape(r)
		end
	end
	return b
end

-- Writes regiments back to shared state, where they stand and face too.
-- `after` says that only the battle's own rules changed them, so that it
-- writes no more than that: "looked" is a look round, "ordered" one with a
-- general's orders in it and "stepped" a step.
function Field.store(b, after: string?)
	local set = game.set_many
	local n = #b.regiments
	local list = table.create(n)
	local function column()
		return table.create(n)
	end
	local morale, tired, target, foe, hurt, shock = column(), column(), column(), column(), column(), column()
	local clocks, charge, fortune, load = column(), column(), column(), column()
	for i, r in b.regiments do
		list[i] = r.object
		morale[i], tired[i] = r.morale, r.tired
		target[i], foe[i] = r.target, r.foe
		hurt[i], shock[i] = r.hurt, min(1000, r.shock)
		clocks[i], charge[i] = two((r.stood + FORMING) * 1000, r.calm * 1000, CLOCK), two(r.momentum * 10000, r.impact * 1000, RUN_UP)
		fortune[i], load[i] = r.fortune, max(-1, r.load)
	end
	set(list, OfRegiment.heart, morale, tired)
	set(list, OfRegiment.foes, target, foe)
	set(list, OfRegiment.wear, hurt, shock)
	set(list, OfRegiment.clocks, clocks, charge)
	set(list, OfRegiment.luck, fortune, load)
	if after == "looked" then
		return
	end
	local mode, order, goal_x, goal_z, face_x, face_z = column(), column(), column(), column(), column(), column()
	local via_x, via_z, live, made = column(), column(), column(), column()
	for i, r in b.regiments do
		mode[i], order[i] = MODE[r.mode], ORDER[r.order]
		goal_x[i], goal_z[i] = r.goal_x, r.goal_z
		face_x[i], face_z[i] = r.face_x, r.face_z
		via_x[i], via_z[i] = r.via_x or 0, r.via_z or 0
		live[i], made[i] = pack_live(r), pack_made(r)
	end
	set(list, OfRegiment.doing, mode, order)
	set(list, OfRegiment.goal, goal_x, goal_z)
	set(list, OfRegiment.face, face_x, face_z)
	set(list, OfRegiment.via, via_x, via_z)
	set(list, OfRegiment.block, live, made)
	if after == "ordered" then
		return
	end
	local strength, start, fx, fz, vx, vz = column(), column(), column(), column(), column(), column()
	local x, z, kills, picked = column(), column(), column(), column()
	for i, r in b.regiments do
		strength[i], start[i] = r.strength, r.start
		fx[i], fz[i] = r.fx, r.fz
		vx[i], vz[i] = r.vx, r.vz
		x[i], z[i] = r.x, r.z
		kills[i], picked[i] = r.kills, r.picked or 0
	end
	set(list, OfRegiment.men, strength, start)
	set(list, OfRegiment.heading, fx, fz)
	set(list, OfRegiment.speed, vx, vz)
	set(list, OfRegiment.place, x, z)
	set(list, OfRegiment.score, kills, picked)
	if after then
		return
	end
	local home_x, home_z = column(), column()
	for i, r in b.regiments do
		home_x[i], home_z[i] = r.home_x, r.home_z
	end
	set(list, OfRegiment.home, home_x, home_z)
end

-- Turns each regiment's object the way it faces and has its ranks drawn as
-- the battle has them.
function Field.show(b)
	local list, counts, files, shapes, spreads, doing, against = {}, {}, {}, {}, {}, {}, {}
	for _, r in b.regiments do
		if not b.flat then
			local y, w = turn_to(r.fx, r.fz)
			game.set_rotation(r.object, 0, y, 0, w)
		elseif r.fits then
			-- A flat object doesn't turn, so it takes the ground its block
			-- covers across and up the picture.
			local fx, fz = abs(r.fx), abs(r.fz)
			if r.arrive > b.time or r.mode == "gone" then
				game.set_size(r.object, 0.001, 0.001)
			else
				game.set_size(r.object, 2 * (fx * r.hd + fz * r.hw), 2 * (fx * r.hw + fz * r.hd))
			end
		end
		if r.ranked then
			local i = #list + 1
			local each = max(1, r.per_figure)
			list[i] = r.object
			counts[i] = if r.arrive > b.time or r.mode == "gone" then 0 else math.ceil(r.strength / each)
			files[i] = max(1, floor(r.files / sqrt(each) + 0.5))
			shapes[i] = SHAPES[r.f.shape] or 1
			-- Against how far apart they are set to stand, whichever formation
			-- that was for. A battle kept before that was noted has them set
			-- for a spread of 1. A centimetre is as close as the setting says.
			local apart = r.k.file * sqrt(each) * 100
			local gap = if r.gap > 0 then r.gap else apart
			local want = apart * r.f.spread
			spreads[i] = if abs(want - gap) <= 1 then 100 else floor(want / gap * 100 + 0.5)
			doing[i] = DOING[r.mode] or 0
			against[i] = if r.mode == "fighting" then r.foe else 0
		end
	end
	if #list > 0 then
		local set = game.set_many
		set(list, OfRanks.count, counts)
		set(list, OfRanks.files, files)
		set(list, OfRanks.shape, shapes)
		set(list, OfRanks.spread, spreads)
		set(list, OfRanks.doing, doing)
		set(list, OfRanks.against, against)
	end
end

-- Has the regiments that shot in this step drawn letting fly.
local function volley(b)
	local fired = {}
	for _, event in b.events do
		if event.name == "volley" then
			fired[event.id] = true
		end
	end
	local volleys = {}
	for _, r in b.regiments do
		if r.ranked and fired[r.id] then
			volleys[#volleys + 1] = r.object
		end
	end
	if #volleys > 0 then
		local beats = game.get_many(volleys, OfRanks.beat)
		for i, beat in beats do
			beats[i] = (beat + 1) % 1000000
		end
		game.set_many(volleys, OfRanks.beat, beats)
	end
end

-- Puts the regiments where the battle has them, on the ground.
function Field.place(b, dt: number)
	local n = #b.regiments
	local list, xs, ys, zs = table.create(n), table.create(n), table.create(n), table.create(n)
	local going = dt * b.rules.speed
	for i, r in b.regiments do
		r.x += r.vx * going
		r.z += r.vz * going
		list[i] = r.object
		xs[i] = r.x
		if b.flat then
			ys[i] = -r.z
		else
			ys[i], zs[i] = r.y, r.z
		end
	end
	if b.flat then
		game.set_positions(list, xs, ys)
	else
		game.set_positions(list, xs, ys, zs)
	end
end

-- The ground under each regiment: how high it stands and how a slope slows
-- it.
local function stand_on(b)
	if b.flat then
		return
	end
	for _, r in b.regiments do
		if r.mode ~= "gone" then
			local height, slope = game.terrain_at(r.x, r.z)
			if height then
				Battle.stand(r, height, slope)
			end
		end
	end
end

-- The places that slow or hide the regiments in them.
local function zones(b)
	for _, object in Field.with_part(OfGround.part) do
		if not game.get(object, OfGround.on) then
			continue
		end
		local x, y, z = game.position_xyz(object)
		b.zones[#b.zones + 1] = {
			x = x,
			z = if b.flat then -y else z,
			radius = game.setting(object, "radius", GROUND) or 0,
			going = game.setting(object, "going", GROUND) or 1,
			cover = game.setting(object, "cover", GROUND) or 1,
		}
	end
end

-- Whether a regiment is on its way somewhere that needs a way there, and
-- where that is.
local function bound_for(b, r): (number?, number?, number?)
	if r.mode == "gone" or r.mode == "fighting" or r.mode == "fleeing" or r.strength < 1 or r.arrive > b.time then
		return nil
	end
	local tx, ty, tz = r.goal_x, r.y, r.goal_z
	if r.target ~= 0 then
		for _, c in b.regiments do
			if c.id == r.target then
				tx, ty, tz = c.x, c.y, c.z
			end
		end
	end
	local dx, dz = tx - r.x, tz - r.z
	if dx * dx + dz * dz < 100 then
		return nil
	end
	return tx, ty, tz
end

-- Where a block's middle goes to take a corner of its way: half its width
-- out from the wall that makes the corner, or the middle of the gap where
-- another wall is near. A way bends a little where no wall is, too.
local function swing(r, corner, after): (number, number)
	local ax, az = corner.x - r.x, corner.z - r.z
	local bx, bz = corner.x - after.x, corner.z - after.z
	local a, c = sqrt(ax * ax + az * az), sqrt(bx * bx + bz * bz)
	local ox, oz = ax / a + bx / c, az / a + bz / c
	local long = sqrt(ox * ox + oz * oz)
	if long < 0.05 then
		return corner.x, corner.z
	end
	ox /= long
	oz /= long
	if not game.cast_ray(corner.x, corner.y + 1, corner.z, -2 * ox, 0, -2 * oz) then
		return corner.x, corner.z
	end
	local out = r.hw
	local met, _, _, _, _, _, _, far = game.cast_ray(corner.x, corner.y + 1, corner.z, ox * 2 * out, 0, oz * 2 * out)
	if met then
		out = min(out, far / 2)
	end
	return corner.x + ox * out, corner.z + oz * out
end

-- Finds a regiment its way round walls, on the level's walking map: the
-- first corner it isn't already at.
local function find_way(b, r): boolean
	local tx, ty, tz = bound_for(b, r)
	r.seek = 0
	if not tx then
		r.via_x, r.via_z = 0, 0
		return false
	end
	local how, corners = game.find_path(r.x, r.y, r.z, tx, ty, tz, min(3, r.hw))
	r.via_x, r.via_z = 0, 0
	if (how == "found" or how == "closest") and #corners > 1 then
		for i, corner in corners do
			local x, z = corner.x, corner.z
			if (x - r.x) ^ 2 + (z - r.z) ^ 2 > 9 then
				for after = i + 1, #corners do
					local next = corners[after]
					-- A step up or down makes two corners of one.
					if (next.x - x) ^ 2 + (next.z - z) ^ 2 > 1 then
						x, z = swing(r, corner, next)
						break
					end
				end
				if (x - r.x) ^ 2 + (z - r.z) ^ 2 > 9 then
					r.via_x, r.via_z = x, z
					break
				end
			end
		end
	end
	return true
end

-- Two ways a step at most, so a hundred regiments cost what a few do, and one
-- in a small battle, which may have less work to spend: first for those sent
-- somewhere new or come to a corner, then for one whose way may have changed
-- since it was found. Answers whether it found any.
local function routes(b): boolean
	local n = #b.regiments
	local most = if n > 12 then 2 else 1
	local found = 0
	for i = 1, n do
		local r = b.regiments[(b.steps + i) % n + 1]
		if r.seek == 1 and find_way(b, r) then
			found += 1
			if found == most then
				return true
			end
		end
	end
	for i = 1, n do
		local r = b.regiments[(b.steps + i) % n + 1]
		if bound_for(b, r) then
			return find_way(b, r)
		end
	end
	return found > 0
end

-- What happened, for the game's own scripts: `battle_broke`, `battle_over`
-- and the rest, with the regiment's object, the army and the place. A tick
-- holds 64 events for the whole game, so a step tells of 20 at most.
local function tell(b)
	local told = 0
	local latest = nil
	for _, event in b.events do
		local worth = NEWS[event.name]
		if worth and event.id > 0 and (not latest or worth >= NEWS[latest.name]) then
			latest = event
		end
		if event.name ~= "volley" and event.name ~= "over" and told < 20 then
			told += 1
			-- What an event has nothing to say of is left out: each thing
			-- said costs about as much work as a regiment's step.
			local said = { army = event.army, count = event.n } :: { [string]: number }
			if event.id > 0 then
				said.regiment = event.id - 1
				said.x = event.x
				said[if b.flat then "y" else "z"] = if b.flat then -event.z else event.z
			end
			if event.other > 0 then
				said.other = event.other - 1
			end
			game.emit_with(`battle_{event.name}`, said)
		end
	end
	if latest and b.object then
		for _, r in b.regiments do
			if r.id == latest.id then
				local now, at = game.get(b.object, OfBattle.news)
				game.set(b.object, OfBattle.news_before, now, at)
				game.set(b.object, OfBattle.news, pack({ NEWS[latest.name], r.kind, r.army }, STORY), b.time)
				return
			end
		end
	end
end

-- Puts regiments straight where they were ordered to stand, while the armies
-- are still forming up.
local function deploy(b)
	for _, r in b.regiments do
		if r.order == "march" or r.order == "withdraw" then
			r.x, r.z = r.goal_x, r.goal_z
			r.home_x, r.home_z = r.x, r.z
			r.fx, r.fz = r.face_x, r.face_z
			r.order = "hold"
		elseif r.order == "hold" then
			r.fx, r.fz = r.face_x, r.face_z
		end
		r.vx, r.vz = 0, 0
		if r.strength > 0 and r.mode == "waiting" then
			Battle.shape(r)
		end
	end
	Battle.count(b)
	b.phase, b.winner = "fighting", 0
	table.clear(b.events)
end

-- The battle's totals, for screens and scripts.
local function tally(b, battle)
	for army = 1, Field.ARMIES do
		local a = b.armies[army]
		if a then
			game.set(battle, `{OfBattle.part}.army_{army}`, a.fighting, a.start)
			game.set(battle, `{OfBattle.part}.toll_{army}`, a.lost, a.kills)
		end
	end
end

-- How long the beaten run on after the battle, seconds.
local RUN_ON = 20

-- How many regiments join in one tick: enough that the biggest battle has all
-- of its own within a quarter of a second, and no tick has much to do.
local JOIN = 5

-- Takes in the regiments that are new to the battle, a few a tick, and
-- answers how many it took.
local function muster(self, list, dt: number): number
	local _, made = game.get_many(list, OfRegiment.block)
	local new = {}
	for i, object in list do
		if made[i] == 0 then
			new[#new + 1] = object
			if #new == JOIN then
				break
			end
		end
	end
	if #new > 0 then
		if game.get(self, OfBattle.seed) == 0 and game.setting(self, "seed", BATTLE) == 0 then
			game.set(self, OfBattle.seed, game.random(1, 2147483646))
		end
		local b = Field.load(self, new, Field.book(self), dt)
		game.set(self, OfBattle.seed, b.seed)
		Field.store(b)
	end
	return #new
end

-- Between two steps, on a tick of its own so that no tick does it all: the
-- regiments are drawn as the step left them, look round and find their way,
-- and each army's general thinks once a second, one after another.
local function ponder(self, list, dt: number, step: number, pace: number)
	local b = Field.load(self, list, Field.book(self), dt, true)
	Field.show(b)
	local how = "looked"
	for army = 1, Field.ARMIES do
		if Battle.due(b, army, step * pace) then
			local plan = game.setting(self, `plan_{army}`, BATTLE)
			if plan ~= "none" then
				Battle.think(b, army, plan)
				how = "ordered"
			end
		end
	end
	if not b.flat and game.setting(self, "routes", BATTLE) and routes(b) then
		how = "ordered"
	end
	Battle.look(b, step)
	game.set(self, OfBattle.seed, b.seed)
	Field.store(b, how)
end

-- Which of the game's levels this scene is, 0 for none, and them all: its
-- scenes of the kind "level", in its own order, when it has more than one.
function Field.level(): (number, { string })
	local levels = game.scenes("level")
	local at = if #levels > 1 then table.find(levels, game.scene()) else nil
	return at or 0, levels
end

-- One tick of the battle on its object. Ten times a second it works the
-- battle out, and more often when it runs faster than its own speed; every
-- tick between, the regiments only move on.
function Field.tick(self, dt: number)
	if Field.battle() ~= self then
		return
	end
	local list = Field.with_part(OfRegiment.part)
	if #list == 0 then
		return
	end
	local counted, plane = game.get(self, OfBattle.steps)
	if plane == 0 then
		game.set(self, OfBattle.steps, counted, if Field.flat(self) then 2 else 1)
	end
	local phase = game.get(self, OfBattle.phase)
	local started = phase ~= Field.WAITING or game.setting(self, "starts", BATTLE) == "at_once"
	local pace = Field.pace(self, dt)
	if started and pace == 0 then
		muster(self, list, dt)
		return
	end
	if phase == Field.OVER then
		if game.tick() - counted == 1 then
			-- The step that ended it has done enough.
			local b = Field.load(self, list, Field.book(self), dt, true)
			Field.show(b)
			game.emit_with("battle_over", { army = b.winner, count = floor(b.time + 0.5) })
			-- The next level is made ready while the player reads how it went.
			local at, levels = Field.level()
			if at > 0 and levels[at + 1] then
				game.preload_scene(levels[at + 1])
			end
		end
		if (game.tick() - counted) * dt < RUN_ON then
			Field.glide(self, list, dt)
		end
		return
	end
	local every = max(2, floor(0.1 / dt / max(1, pace) + 0.5))
	local step = every * dt
	local now = game.tick() % every
	if now ~= 0 then
		local looks = phase == Field.FIGHTING and now == floor(every / 2)
		if (looks and every > 2) or muster(self, list, dt) == 0 and looks then
			ponder(self, list, dt, step, pace)
		end
		if started then
			Field.glide(self, list, dt)
		end
		return
	end
	local b = Field.load(self, list, Field.book(self), dt, true)
	if #b.regiments == 0 or phase == Field.WAITING and b.new > 0 then
		-- It begins once everybody is there.
		return
	end
	stand_on(b)
	if not started then
		deploy(b)
	else
		if phase == Field.WAITING then
			game.set(self, OfBattle.phase, Field.FIGHTING)
			game.emit("battle_began")
		end
		zones(b)
		Battle.step(b, step, true)
		if b.phase == "over" then
			game.set(self, OfBattle.phase, Field.OVER)
			game.set(self, OfBattle.winner, b.winner)
			b.steps = game.tick()
		end
		volley(b)
		tell(b)
	end
	tally(b, self)
	game.set(self, OfBattle.seed, b.seed)
	game.set(self, OfBattle.time, b.time)
	game.set(self, OfBattle.steps, b.steps, b.plane)
	Field.store(b, if started then "stepped" else nil)
	if not started then
		-- Nobody looks round yet, so this draws them.
		Field.show(b)
	end
	Field.place(b, if started then dt else 0)
end

-- Moves every regiment on by a tick, at the speed the battle last gave it.
function Field.glide(self, list, dt: number)
	local going = dt * Field.pace(self, dt)
	local vx, vz = game.get_many(list, OfRegiment.speed)
	local xs, ys, zs = game.positions(list)
	if Field.flat(self) then
		for i, x in xs do
			xs[i] = x + vx[i] * going
			ys[i] -= vz[i] * going
		end
		game.set_positions(list, xs, ys)
		return
	end
	for i, x in xs do
		if vx[i] ~= 0 or vz[i] ~= 0 then
			xs[i] = x + vx[i] * going
			zs[i] += vz[i] * going
			ys[i] = game.terrain_at(xs[i], zs[i]) or ys[i]
		end
	end
	game.set_positions(list, xs, ys, zs)
end

-- Just these regiments, as the battle rules see them, to look at.
function Field.read(objects)
	local battle = Field.battle()
	if not battle or #objects == 0 then
		return {}
	end
	return Field.load(battle, objects, Field.book(battle)).regiments
end

-- Reads just these regiments, changes them with `change(b, r)` and writes
-- them back: how a commander, a hero or another script gives an order.
function Field.with(objects, change)
	local battle = Field.battle()
	if not battle or #objects == 0 then
		return nil
	end
	local b = Field.load(battle, objects, Field.book(battle))
	for _, r in b.regiments do
		change(b, r)
	end
	Field.store(b)
	return b
end

-- How far a place is from a regiment's block, metres; 0 is inside it.
function Field.edge(r, x: number, z: number): number
	local dx, dz = x - r.x, z - r.z
	local along = max(0, math.abs(dx * r.fx + dz * r.fz) - r.hd)
	local across = max(0, math.abs(dz * r.fx - dx * r.fz) - r.hw)
	return sqrt(along * along + across * across)
end

-- Every regiment in the battle that stands on the field now, as the battle
-- rules see it: {object, x, z, fx, fz, hw, hd, army, side, mode, strength...}.
function Field.all()
	local battle = Field.battle()
	local list = Field.with_part(OfRegiment.part)
	if not battle or #list == 0 then
		return {}, nil
	end
	local b = Field.load(battle, list, Field.book(battle))
	local out = {}
	for _, r in b.regiments do
		if r.mode ~= "gone" and r.strength >= 1 and r.arrive <= b.time then
			out[#out + 1] = r
		end
	end
	return out, b
end

local function nearest(p, q)
	if p.distance ~= q.distance then
		return p.distance < q.distance
	end
	return p.object < q.object
end

-- The regiments whose block is within `reach` metres of a place, nearest
-- first, as {object, distance, army, side, mode, strength}. `army` keeps to
-- that army's enemies.
function Field.near(x: number, z: number, reach: number, army: number?)
	local all, b = Field.all()
	local side = army and b and Field.side(army)
	local found = {}
	for _, r in all do
		if r.side ~= side then
			local far = Field.edge(r, x, z)
			if far <= reach then
				found[#found + 1] = { object = r.object, distance = far, army = r.army, side = r.side, mode = r.mode, strength = r.strength }
			end
		end
	end
	table.sort(found, nearest)
	return found
end

-- The side an army is on.
function Field.side(army: number): number
	local battle = Field.battle()
	return battle and game.setting(battle, `side_{army}`, BATTLE) or army
end

-- Wounds the regiments within `reach` metres of a place, as a hero's sweep,
-- a spell or a bomb does: it fells about `soldiers` ordinary ones and takes
-- `shock` heart. `army` spares its own side. Answers how many fell.
function Field.strike(x: number, z: number, reach: number, soldiers: number, shock: number?, army: number?): number
	local hit = {}
	for _, near in Field.near(x, z, reach, army) do
		hit[#hit + 1] = near.object
	end
	local fell = 0
	local b = Field.with(hit, function(b, r)
		fell += Battle.strike(b, r, soldiers * 100 / #hit, shock)
		if r.ranked then
			game.set(r.object, OfRanks.count, math.ceil(r.strength / max(1, r.per_figure)))
		end
	end)
	if b then
		-- The last of a regiment, or a general, may have been among them.
		tell(b)
	end
	return fell
end

-- Gives a regiment an order by name: `hold`, `march`, `attack`, `charge` or
-- `withdraw`. `said` holds `x` and `z` for a place, `target` for the enemy
-- regiment's object, `run`, `fx` and `fz` to face, and `files`. Answers
-- whether it could: a regiment on the run hears nothing.
function Field.order(object, order: string, said)
	if not table.find(Battle.orders, order) then
		error(`"{order}" isn't an order: give hold, march, attack, charge or withdraw`, 2)
	end
	said = said and table.clone(said) or {}
	if said.target then
		said.target += 1
	end
	local done = false
	Field.with({ object }, function(_, r)
		done = Battle.order(r, order, said)
	end)
	return done
end

-- Puts a regiment in a formation, by its name or "next".
function Field.form(object, name)
	local done = false
	Field.with({ object }, function(b, r)
		done = Field.change(b, r, name)
	end)
	return done
end

-- Changes the formation of a regiment already read.
function Field.change(b, r, name): boolean
	local f, at = Field.formation(b.book, name, r.form)
	if not f or at == r.form or r.mode == "gone" or r.mode == "fleeing" then
		return false
	end
	Battle.form(r, f)
	r.form = at
	return true
end

-- Starts a battle that waits for it.
function Field.begin()
	local battle = Field.battle()
	if battle and game.get(battle, OfBattle.phase) == Field.WAITING then
		if game.setting(battle, "seed", BATTLE) == 0 then
			-- When a player begins it is luck too, so a game that has just been
			-- started doesn't open with the battle it opened with last time.
			game.set(battle, OfBattle.seed, 1 + (game.get(battle, OfBattle.seed) + game.tick() * 48271) % 2147483645)
		end
		game.set(battle, OfBattle.phase, Field.FIGHTING)
		game.emit("battle_began")
		return true
	end
	return false
end

-- Goes on from a battle that is over: to the game's next level when the side
-- of `army` won it, and into the same one again when it didn't or `again` is
-- asked for. Answers whether there was anywhere to go.
function Field.go_on(army: number, again: boolean?): boolean
	local battle = Field.battle()
	if not battle or game.get(battle, OfBattle.phase) ~= Field.OVER then
		return false
	end
	local at, levels = Field.level()
	if at == 0 then
		return false
	end
	local won = game.get(battle, OfBattle.winner) == Field.side(army)
	local to = if won and not again then levels[at + 1] else game.scene()
	if to then
		game.load_scene(to)
	end
	return to ~= nil
end

-- Sets how fast the battle runs: 100 is its own speed, 0 holds it still.
function Field.set_pace(pace: number)
	local battle = Field.battle()
	if battle then
		game.set(battle, OfBattle.pace, max(0, min(400, floor(pace + 0.5))))
	end
end

-- Forms regiments up side by side on a line whose middle is (x, z), facing
-- (fx, fz), in the order they already stand in. `wide` metres shares the
-- line out between them; without it each keeps its own width, and more than
-- fit in 260 metres stand in rows. Riders keep to the ends.
function Field.line_up(rs, x: number, z: number, fx: number, fz: number, wide: number?, run: boolean?)
	local across_x, across_z = -fz, fx
	local line = {}
	local sum = 0
	for _, r in rs do
		if r.mode ~= "fleeing" and r.mode ~= "gone" then
			line[#line + 1] = { r = r, at = r.x * across_x + r.z * across_z }
			sum += r.hw * 2
		end
	end
	if #line == 0 then
		return
	end
	table.sort(line, function(p, q)
		if p.at ~= q.at then
			return p.at < q.at
		end
		return p.r.id < q.r.id
	end)
	local gap = 4
	local rows = if wide then 1 else math.ceil(sum / 260)
	local each = math.ceil(#line / rows)
	local back = 0
	for row = 1, rows do
		local first, last = (row - 1) * each + 1, min(#line, row * each)
		local width, deep = -gap, 0
		for i = first, last do
			local r = line[i].r
			if wide then
				local share = (wide - gap * (last - first)) * r.hw * 2 / sum
				line[i].files = max(1, min(500, floor(share / (r.k.file * r.f.spread) + 0.5)))
				line[i].width = max(1, share)
			else
				line[i].width = r.hw * 2
			end
			width += line[i].width + gap
			deep = max(deep, r.hd * 2)
		end
		local at = -width / 2
		for i = first, last do
			local one = line[i]
			local over = at + one.width / 2
			at += one.width + gap
			Battle.order(one.r, "march", {
				x = x + across_x * over - fx * back,
				z = z + across_z * over - fz * back,
				fx = fx,
				fz = fz,
				run = run,
				files = one.files,
			})
		end
		back += deep + 8
	end
end

return Field
