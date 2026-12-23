-- What other scripts and plugins may ask of Boss Fights: the contract
-- `encounter`. Its functions work from any rule or behaviour, and raise
-- the same events whoever asks.
local Stage = require(game.ReplicatedStorage["cashel-boss_fights-stage"])
local Rules = Stage.Rules
local bf = Stage.bf
local bf_fight = Stage.bf_fight

local Encounter = {}

-- An object given as itself or by its id in the scene.
local function thing(o)
	if type(o) == "string" then
		return game.find(o)
	end
	return o
end

local WORDS = { [0] = "waiting", "fighting", "won" }

-- Starts the fight of an arena, as if a player had walked in. One that was
-- won stays won: `Encounter.rematch` is for that.
function Encounter.start(arena)
	local o = thing(arena)
	if o and Stage.has(o, "bf_fight") then
		game.emit("boss_arena_go", o)
		return true
	end
	return false
end

-- Sets an arena's fight up again, whether it was won or is still going on, and
-- starts it from the beginning.
function Encounter.rematch(arena)
	local o = thing(arena)
	if o and Stage.has(o, "bf_fight") then
		game.emit("boss_arena_again", o)
		return true
	end
	return false
end

-- Calls a fight off: it is set up again as before anybody walked in. Players
-- still inside don't start it anew until they have walked out and back in,
-- or hit one of its fighters.
function Encounter.stop(arena)
	local o = thing(arena)
	if o and Stage.has(o, "bf_fight") then
		game.emit("boss_arena_stop", o)
		return true
	end
	return false
end

-- How an arena's fight stands: `on` is waiting, fighting or won.
function Encounter.state(arena)
	local o = thing(arena)
	if not o or not Stage.has(o, "bf_fight") then
		return nil
	end
	return {
		on = WORDS[game.get(o, bf_fight.on)],
		wave = game.get(o, bf_fight.wave),
		waves = game.get(o, bf_fight.waves),
		left = game.get(o, bf_fight.left),
		boss = game.get(o, bf_fight.boss),
	}
end

-- Everybody who is after `target` now.
function Encounter.foes(target)
	local list = {}
	for _, o in ipairs(Stage.all("bf")) do
		if game.get(o, bf.target) == target and game.get(o, bf.mode) ~= Rules.IDLE then
			list[#list + 1] = o
		end
	end
	return list
end

-- What a fighter is doing: its sheet, phase and the attack it is warning of
-- or making, with the seconds until that changes.
function Encounter.doing(fighter)
	if not Stage.has(fighter, "bf") then
		return nil
	end
	local sheet = Stage.sheet(game.get(fighter, bf.sheet))
	local mode = game.get(fighter, bf.mode)
	local attack = sheet.attacks[(game.get(fighter, bf.attack))]
	local _, till = game.get(fighter, bf.when)
	return {
		sheet = sheet.id,
		name = sheet.name,
		doing = Rules.MODES[mode],
		phase = game.get(fighter, bf.phase),
		attack = attack and attack.id or "",
		seconds = math.max(0, till - game.tick()) / game.tick_rate(),
		stance = game.get(fighter, bf.stance),
		target = game.get(fighter, bf.target),
	}
end

-- A player's hit, for a game with no attack of its own: takes health, and
-- pushes when asked to. It answers what the hit took.
function Encounter.hit(target, amount, by, push)
	if not Stage.alive(target) then
		return 0
	end
	local world = Stage.world()
	local x, y = Stage.place(by and game.exists(by) and by or target, world)
	return Stage.hit(target, amount, by or 0, push or 0, x, y, world)
end

-- Opens a fighter up: it drops its attack and stands dizzy. A parry, a trap
-- it was led into or a finished puzzle calls this.
function Encounter.stagger(fighter, seconds)
	if not Stage.has(fighter, "bf") then
		return false
	end
	if seconds then
		game.emit_with("boss_fighter_break", { seconds = seconds }, fighter)
	else
		game.emit("boss_fighter_break", fighter)
	end
	return true
end

-- Wakes a fighter that hasn't seen anybody yet.
function Encounter.wake(fighter)
	if not Stage.has(fighter, "bf") then
		return false
	end
	game.emit("boss_fighter_wake", fighter)
	return true
end

-- Brings a fighter of the book into play, by its id, standing at a place.
function Encounter.bring(sheet, x, y, z, fight)
	local world = Stage.world()
	local found = Stage.sheet(sheet)
	if not found.number then
		return nil
	end
	local fx, fy, height = x, y, 0
	if world == Stage.GROUND then
		fx, fy, height = x, z or 0, y
	end
	return Stage.bring(fx, fy, height, found, Stage.fight(fight).number or 0, 0, world)
end

local function number(value, default, least, most)
	value = tonumber(value) or default
	return math.max(least, math.min(most, value))
end

-- Warns of anything on the ground, then lands it: a falling rock, a bomb, a
-- dragon's breath. `what` has x, y, z and any of shape (circle, ring, cone,
-- line, cross), radius, inner, angle, length, width, turn (degrees), warn,
-- strike, tall (seconds and metres), damage, push, hurts (players,
-- other_teams, everyone), colour, by, and mark (the object to copy).
function Encounter.warn(what)
	local world = Stage.world()
	local now, rate = game.tick(), game.tick_rate()
	local shape = Stage.FORM[what.shape or "circle"] and what.shape or "circle"
	if shape == "shot" or shape == "ball" then
		shape = "circle"
	end
	local x, y, height = what.x or 0, what.y or 0, 0
	if world == Stage.GROUND then
		x, y, height = what.x or 0, what.z or 0, what.y or 0
	end
	local radius = number(what.radius, 2, 0.1, 60)
	local strike = now + math.max(1, Rules.ticks(number(what.warn, 1, 0, 30), rate))
	return Stage.mark(what.mark or Stage.MARK, {
		form = Stage.FORM[shape],
		outer = radius, inner = math.min(radius - 0.05, number(what.inner, radius * 0.55, 0, 60)),
		angle = number(what.angle, 70, 5, 360), length = number(what.length, 6, 0.1, 60),
		width = number(what.width, 1.5, 0.1, 30), tall = number(what.tall, 2, 0.1, 60),
		x = x, y = y, height = height, turn = math.rad(number(what.turn, 0, -3600, 3600)),
		show = now, strike = strike, lock = strike,
		over = strike + math.max(1, Rules.ticks(number(what.strike, 0.15, 0, 30), rate)),
		by = what.by or 0, aims = 0, side = Stage.WHOM[what.hurts or "everyone"] or 2, began = now, attack = 0,
		follow = 0, ox = 0, oy = 0,
		damage = math.floor(number(what.damage, 1, 0, 9999) + 0.5), push = number(what.push, 0, 0, 60), speed = 0,
		hue = Stage.hue(Stage.colour(what.colour)),
	}, world)
end

-- Sets off a trap that waits to be asked.
function Encounter.spring(trap)
	local o = thing(trap)
	if o and Stage.has(o, "bf_mark") then
		game.emit("boss_mark_go", o)
		return true
	end
	return false
end

return Encounter
