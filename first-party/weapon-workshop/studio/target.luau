-- The target beside the weapon on its stand: a board a metre wide, shot from
-- as far away as the page says, with a mark where each shot lands when the
-- trigger is held and nobody pulls the aim back down. It is made of objects of
-- the game like everything on the stand, so the Studio's own viewer shows it
-- in the game's own light, and playing it fires the weapon: the marks clear and
-- come back one shot at a time while the weapon kicks.

local Rules = require("game/rules")
local common = require("./common")
local game = require("./game")
local night = require("./night")
local util = require("./util")

local target = {
	--- The most shots one spray has.
	SHOTS = 10,
	--- How far away the target stands when nobody says.
	FAR = 10,
}

-- The board a metre wide, so every size of it is a share of how wide it stands.
local TALL, AIM = Rules.BOARD.tall, Rules.BOARD.aim

-- The most marks one spray leaves, so a shotgun's pellets stay easy to count.
local MOST = 24

-- How wide the board is on the stand beside a weapon this long, so a pistol
-- and a long rifle both show well next to it.
local BESIDE, NARROW, WIDE = 0.7, 0.36, 0.8

-- How wide it is in tiles in a flat game.
local FLAT = 2.4

local COLOURS = {
	frame = "#48525b",
	face = "#14181c",
	light = "#1f262c",
	line = "#5d6972",
	middle = "#ff7a1f",
	mark = "#dcff45",
	hole = "#0a0c0e",
	before = "#8d99a3",
	plate = "#1f2428",
	stem = "#3b434a",
	flash = "#fff1c9",
}

-- How thick each layer of the board is, and how far it is in front of the one
-- under it.
local THIN, STEP = 0.002, 0.0016

local function short(value: number): number
	local out = math.floor(value * 10000 + 0.5) / 10000
	return if out == 0 then 0 else out
end

--------------------------------------------------------------------------------
-- Where shots land
--------------------------------------------------------------------------------

--- How far away a page says the target is, in metres: its choice comes as words.
function target.far(value): number
	return math.clamp(tonumber(value) or target.FAR, 1, 1000)
end

--- How many shots of `stats` one spray fires: ten, or all it holds when that is
--- fewer, or fewer again when each is a handful of pellets.
function target.count(stats): number
	local shots = target.SHOTS
	if stats.magazine > 0 then
		shots = math.min(shots, stats.magazine)
	end
	return math.max(1, math.min(shots, math.floor(MOST / stats.pellets)))
end

--- Where the shots of `stats` land on a board `far` metres away.
function target.marks(stats, far: number)
	return Rules.marks(stats, far, target.count(stats))
end

-- How many shots there are, as a sentence starts with it.
local COUNTS = { "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten" }

-- A length as a person says it.
local function length(metres: number): string
	if metres >= 1 then
		return `{Rules.plain(math.floor(metres * 10 + 0.5) / 10)} m`
	end
	return `{Rules.plain(math.floor(metres * 100 + 0.5))} cm`
end

--- What a page says about `marks`: how high and how wide they land, how many
--- hit the board, and all of it in one sentence.
function target.words(stats, far: number, marks)
	local left, right, low, high, on = math.huge, -math.huge, math.huge, -math.huge, 0
	for _, mark in marks do
		left, right = math.min(left, mark.x), math.max(right, mark.x)
		low, high = math.min(low, mark.y), math.max(high, mark.y)
		on += if mark.on then 1 else 0
	end
	local shots = target.count(stats)
	local fired = `{COUNTS[shots]} {if shots == 1 then "shot" else "shots"}`
	if stats.pellets > 1 then
		fired = `{fired} of {stats.pellets} pellets`
	end
	local out = {
		fired = fired,
		far = `{Rules.plain(far)} m`,
		high = length(high - low),
		wide = length(right - left),
		patch = if #marks == 1 then "One hole" else `{length(high - low)} by {length(right - left)}`,
		on = `{on} of {#marks}`,
		missed = #marks - on,
	}
	if #marks == 1 then
		out.says = `One shot at {out.far} {if on == 1 then `lands {length(math.sqrt(marks[1].x ^ 2 + marks[1].y ^ 2))} from the middle` else "misses the target"}`
	else
		out.says = `{fired} at {out.far} land in a patch {out.high} high and {out.wide} wide`
		if out.missed > 0 then
			out.says ..= `, and {if on == 0 then "all of them miss" elseif out.missed == 1 then "one misses" else `{out.missed} miss`} the target`
		end
	end
	return out
end

--------------------------------------------------------------------------------
-- When they land, played
--------------------------------------------------------------------------------

-- How long the board is as it was before the first shot, how long each mark
-- takes to settle, and the longest a spray takes to play.
local LEAD, POP, LONGEST = 0.5, 0.12, 4.5

-- The seconds in at which each shot fires when the stand is played, and how long
-- the whole of it is. A slow weapon's is hurried, so nobody waits on it.
local function times(stats): ({ number }, number)
	local count = target.count(stats)
	local out, wait = {}, if stats.fires == "charge" then stats.charge_time else 0
	local last = Rules.firing_time(stats, count) - wait
	local quicker = if last > LONGEST then LONGEST / last else 1
	for shot = 1, count do
		table.insert(out, LEAD + (Rules.firing_time(stats, shot) - wait) * quicker)
	end
	return out, LEAD + math.min(last, LONGEST) + 0.7
end

local function clip(id: string, long: number, frames)
	for _, frame in frames do
		frame.offset = math.floor(math.clamp(frame.offset / long, 0, 1) * 1e6 + 0.5) / 1e6
	end
	return {
		edit = "set_keyframe_clip",
		clip = id,
		definition = { duration = short(long), iterations = 1, fill = "both", easing = "linear", keyframes = frames },
	}
end

-- A mark's own clip: there until play starts, gone, then back with a pop when
-- its shot lands.
local function landing(id: string, at: number, long: number, size: { number })
	local function by(scale: number)
		return { short(size[1] * scale), short(size[2] * scale), short(size[3]) }
	end
	local gone = { 0.001, 0.001, 0.001 }
	return clip(id, long, {
		{ offset = 0, scale = by(1) },
		{ offset = 0.1, scale = by(1) },
		{ offset = 0.11, scale = gone },
		{ offset = at, scale = gone },
		{ offset = at + 0.01, scale = by(2.1) },
		{ offset = at + POP, scale = by(1) },
		{ offset = long, scale = by(1) },
	})
end

-- The weapon's kick: back and up at each shot, and down again before the next
-- or as soon as it can.
local function kicking(id: string, stats, when: { number }, long: number, held)
	local up = math.clamp(stats.kick_up * 4, 0.8, 16)
	local back = math.clamp(up * 0.006, 0.004, 0.06)
	local function pose(offset: number, share: number)
		return {
			offset = offset,
			position = { short(held.at[1] - back * share), held.at[2], held.at[3] },
			rotation = { short(up * share), held.turn, 0 },
		}
	end
	local frames = { pose(0, 0) }
	for shot, at in when do
		local after = (when[shot + 1] or long) - at
		table.insert(frames, pose(at, 0))
		table.insert(frames, pose(at + math.min(0.03, after * 0.3), 1))
		table.insert(frames, pose(at + math.min(0.26, after * 0.9), 0))
	end
	table.insert(frames, pose(long, 0))
	return clip(id, long, frames)
end

-- The flash at its muzzle, seen for an instant at each shot.
local function flashing(id: string, when: { number }, long: number, size: { number })
	local gone = { 0.001, 0.001, 0.001 }
	local frames = { { offset = 0, scale = gone } }
	for _, at in when do
		table.insert(frames, { offset = at - 0.005, scale = gone })
		table.insert(frames, { offset = at, scale = size })
		table.insert(frames, { offset = at + 0.035, scale = { short(size[1] * 0.6), short(size[2] * 0.6), short(size[3] * 0.6) } })
		table.insert(frames, { offset = at + 0.045, scale = gone })
	end
	table.insert(frames, { offset = long, scale = gone })
	return clip(id, long, frames)
end

--- Edits that take out the clips of the stand `parent`.
function target.quiet(parent: string)
	local out = {}
	for _, path in game.paths(`animations/{parent}_`) do
		local id = string.match(path, "^animations/([%w_%-]+)%.json$")
		if id then
			table.insert(out, { edit = "remove_keyframe_clip", clip = id })
		end
	end
	return out
end

--------------------------------------------------------------------------------
-- The board
--------------------------------------------------------------------------------

-- What is on the board's face from the back to the front, in the board's own
-- metres right of and above where it is aimed: rings and marks that are round,
-- and the lines of its rule. `layer` is how far up the pile it lies, and `shot`
-- is the shot that leaves it.
local function face(options, marks, wide: number)
	local out, layer = {}, 0
	local function add(id: string, name: string, x: number, y: number, size: { number }, colour: string, more)
		local piece = { id = id, name = name, x = x, y = y, size = size, colour = colour, layer = layer, round = true }
		for key, value in more or {} do
			piece[key] = value
		end
		table.insert(out, piece)
	end
	-- A ring every ten centimetres, then a rule up the middle for the climb.
	for ring = 3, 1, -1 do
		local across, inside = ring * 0.2, ring * 0.2 - 0.012
		layer += 1
		add(`ring_{ring}`, `{ring * 10} cm ring`, 0, 0, { across, across }, COLOURS.line)
		layer += 1
		add(`ring_{ring}_in`, `Inside the {ring * 10} cm ring`, 0, 0, { inside, inside }, if ring % 2 == 0 then COLOURS.face else COLOURS.light)
	end
	layer += 1
	for mark = 4, 8 do
		add(`rule_{mark}`, `{mark * 10} cm up`, 0, mark * 0.1, { if mark == 5 then 0.16 else 0.08, 0.006 }, COLOURS.line, { round = false })
	end
	add("middle", "Where it is aimed", 0, 0, { 0.05, 0.05 }, COLOURS.middle, { glow = 0.6 })
	-- The saved weapon's shots, pale, under the new ones.
	local size = math.max(0.015 / wide, 0.042)
	layer += 1
	for at, mark in if options.before then target.marks(options.before, options.far) else {} do
		if mark.on then
			add(`before_{at}`, "Where it landed before", mark.x, mark.y, { size * 0.75, size * 0.75 }, COLOURS.before)
		end
	end
	layer += 1
	for at, mark in marks do
		if mark.on then
			layer += 0.12
			add(`mark_{at}`, `Shot {mark.shot}`, mark.x, mark.y, { size, size }, COLOURS.mark, { glow = 0.5, shot = mark.shot })
		end
	end
	return out
end

-- How big a hole is in its mark.
local HOLE = 0.44

-- The clips of the shots that hit the board, one a shot: `made` gives a shot's.
local function landings(edits, pieces, made)
	local done = {}
	for _, piece in pieces do
		if piece.shot and not done[piece.shot] then
			done[piece.shot] = true
			table.insert(edits, made(piece))
		end
	end
end

--- Edits that stand the target beside the weapon on the stand `parent`, and what
--- it shows in words. `options` has the weapon's `stats`, `before` (its stats as
--- they are saved, when they differ), `far` in metres, and `weapon`: its object
--- `id`, where it is held (`at`, `turn` about y, both in the stand's space),
--- `front` and `back`, how far left and right of the stand's middle it reaches,
--- `tip` and `muzzle`, how far left and how high its shots leave it, and `moves`,
--- whether it has an animation of its own.
function target.show(parent: string, options)
	local edits, stats, weapon = {}, options.stats, options.weapon
	local long = math.max(0.05, weapon.front - weapon.back)
	local wide = math.clamp(long * BESIDE, NARROW, WIDE)
	local high = wide * TALL
	-- Aimed level with the muzzle, or as low as the board can stand.
	local aim = math.max(weapon.muzzle, wide * AIM + 0.04)
	local across, bottom = weapon.front + wide * 0.1 + 0.05 + wide / 2, aim - wide * AIM

	local function add(id: string, name: string, settings, inside: string?): string
		-- Named apart from the slots, whose parts stand here too.
		local whole = `{parent}_target_{id}`
		common.join(edits, common.create({ id = whole, name = name, parent = inside or parent, settings = settings }))
		return whole
	end
	local function block(id: string, name: string, x: number, y: number, z: number, size: { number }, colour: string, solid: boolean?)
		add(id, name, {
			shape = "box",
			position = { short(x), short(y), short(z) },
			scale = { short(size[1]), short(size[2]), short(size[3]) },
			colour = colour,
			body = if solid then "static" else nil,
			collider = if solid then "box" else nil,
			cast_shadow = if solid then nil else false,
		})
	end

	-- What it hangs on first, as the page frames the first things made.
	block("board", "Target", across, bottom + high / 2, 0, { wide, high, 0.022 }, COLOURS.face, true)
	block("board_frame", "Target frame", across, bottom + high / 2, 0.006, { wide + 0.022, high + 0.022, 0.02 }, COLOURS.frame)
	block("board_plate", "Target plate", across, 0.01, 0.02, { wide * 0.5, 0.02, 0.16 }, COLOURS.plate, true)
	if bottom > 0.05 then
		block("board_stem", "Target stem", across, (bottom + 0.02) / 2, 0.012, { 0.03, bottom, 0.012 }, COLOURS.stem)
	end

	local marks = target.marks(stats, options.far)
	local pieces = face(options, marks, wide)
	local glows = night.share()
	for _, piece in pieces do
		-- Left on the stand is right on the board, which faces whoever looks at it.
		local id = add(piece.id, piece.name, {
			shape = if piece.round then "sphere" else "box",
			position = { short(across - piece.x * wide), short(aim + piece.y * wide), short(-0.012 - piece.layer * STEP) },
			scale = { short(piece.size[1] * wide), short(piece.size[2] * wide), THIN },
			colour = piece.colour,
			glow_strength = if piece.glow then piece.glow * glows else nil,
			glow_colour = if piece.glow then piece.colour else nil,
			cast_shadow = false,
			animation = if piece.shot then `{parent}_shot_{piece.shot}` else nil,
		})
		if piece.shot then
			-- Its hole is inside it, so it comes and goes with it.
			add(`{piece.id}_hole`, `Hole {piece.shot}`, { shape = "sphere", position = { 0, 0, -0.5 }, scale = { HOLE, HOLE, 1 }, colour = COLOURS.hole, cast_shadow = false }, id)
		end
	end

	local when, all = times(stats)
	landings(edits, pieces, function(piece)
		return landing(`{parent}_shot_{piece.shot}`, when[piece.shot], all, { piece.size[1] * wide, piece.size[2] * wide, THIN })
	end)
	if not weapon.moves then
		table.insert(edits, kicking(`{parent}_kick`, stats, when, all, weapon))
		table.insert(edits, common.set(weapon.id, "animation", `{parent}_kick`))
	end
	local flash = { short(math.max(0.05, wide * 0.1)), short(math.max(0.035, wide * 0.06)), short(math.max(0.035, wide * 0.06)) }
	add("flash", "Muzzle flash", {
		shape = "sphere",
		position = { short(weapon.tip + flash[1] * 0.45), short(weapon.muzzle), 0 },
		scale = { 0.001, 0.001, 0.001 },
		colour = COLOURS.flash,
		glow_strength = 30 * glows,
		glow_colour = "#ffb35c",
		cast_shadow = false,
		animation = `{parent}_flash`,
	})
	table.insert(edits, flashing(`{parent}_flash`, when, all, flash))
	return edits, target.words(stats, options.far, marks)
end

--- The same for a flat game, where the board hangs to the right of the weapon's
--- own: `options` has `stats`, `before` and `far`, where the weapon's board ends
--- on the right (`edge`), how far up its middle is (`up`) and the `layer` to draw
--- from. A flat game's objects don't move with the one they are in, so only the
--- marks play.
function target.show_flat(parent: string, options)
	local edits, stats, layer = {}, options.stats, options.layer
	local wide = FLAT
	local high = wide * TALL
	local across, aim = options.edge + 0.3 + wide / 2, options.up - high / 2 + wide * AIM
	local function add(id: string, name: string, x: number, y: number, size: { number }, colour: string, round: boolean, shot: number?)
		common.join(edits, common.create({
			id = `{parent}_target_{id}`,
			name = name,
			parent = parent,
			settings = {
				shape = if round then "ball" else nil,
				position = { short(x), short(y) },
				size = { short(size[1]), short(size[2]) },
				colour = colour,
				layer = layer,
				animation = if shot then `{parent}_shot_{shot}` else nil,
			},
		}))
		layer += 1
	end
	add("board_frame", "Target frame", across, options.up, { wide + 0.12, high + 0.12 }, COLOURS.frame, false)
	add("board", "Target", across, options.up, { wide, high }, COLOURS.face, false)
	local marks = target.marks(stats, options.far)
	local pieces = face(options, marks, wide)
	for _, piece in pieces do
		local x, y, size = across + piece.x * wide, aim + piece.y * wide, { piece.size[1] * wide, piece.size[2] * wide }
		add(piece.id, piece.name, x, y, size, piece.colour, piece.round, piece.shot)
		if piece.shot then
			add(`{piece.id}_hole`, `Hole {piece.shot}`, x, y, { size[1] * HOLE, size[2] * HOLE }, COLOURS.hole, true, piece.shot)
		end
	end
	local when, all = times(stats)
	landings(edits, pieces, function(piece)
		local at = when[piece.shot]
		return clip(`{parent}_shot_{piece.shot}`, all, {
			{ offset = 0, opacity = 1 },
			{ offset = 0.1, opacity = 1 },
			{ offset = 0.11, opacity = 0 },
			{ offset = at, opacity = 0 },
			{ offset = at + 0.01, opacity = 1 },
			{ offset = all, opacity = 1 },
		})
	end)
	return edits, target.words(stats, options.far, marks)
end

return target
