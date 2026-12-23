-- Fights on paper: who is in one, how it goes for players of three skills,
-- and the change to its strikes and health that makes it as hard as asked.
local Game = require("./game")
local Json = require("./json")
local Rules = require("../game/rules")
local Window = require("./window")

local Practice = {}

-- How well a player reads the warnings, what that is called, and how much of
-- a practice goes on them: most on the player a fight is balanced for.
Practice.SKILLS = {
	{ id = "first", skill = 0.4, share = 0.25, label = "First try", about = "Still learning what each warning means" },
	{ id = "knows", skill = 0.7, share = 0.5, label = "Knows the fight", about = "Has seen every attack a few times" },
	{ id = "master", skill = 0.95, share = 0.25, label = "Mastered it", about = "Reads nearly every warning in time" },
}
-- The share of fights a player who knows the fight wins, for each aim.
Practice.AIMS = { gentle = 0.92, fair = 0.65, hard = 0.33 }
Practice.AIM_ORDER = { "gentle", "fair", "hard" }

-- Who a fight is against: its waves, or whoever stands in the scene for it.
function Practice.cast(book, id)
	local fight = book.fights[id]
	if #fight.waves > 0 then
		return fight.waves, nil
	end
	local ids = {}
	for _, one in ipairs(Game.placed(Game.FIGHTER)) do
		local sheet = one.settings.sheet or ""
		if not one.template and one.settings.fight == id and book.fighters[sheet] then
			ids[#ids + 1] = sheet
		end
	end
	table.sort(ids)
	if #ids == 0 then
		return nil, "Nobody fights in " .. fight.name .. " yet. Give it a wave, or place a fighter for it."
	end
	return Rules.cast(book, fight, ids), nil
end

-- As much as one press can work out: a big fight is played fewer times.
Practice.MOST = 800000

-- One player skill's record of a fight, over `runs` fights at most. Each
-- `seed` is a different set of fights; the usual one is fair to all the
-- ready-made fights, whose short practices come out as long ones do.
function Practice.odds(book, id, cast, player, skill, runs, most, seed)
	local me = {}
	for key, value in pairs(player) do
		me[key] = value
	end
	me.skill = skill
	return Rules.odds(book, book.fights[id], cast, Rules.player(me), runs, seed or 34, 150, most)
end

-- What a fight on paper comes from, in a few letters: with any of it
-- changed, the last practice says nothing about the fight any more.
function Practice.print(book, id, cast, player)
	local who = {}
	local function add(one)
		local sheet = book.fighters[one]
		if sheet and not who[one] then
			who[one] = sheet
			for _, phase in ipairs(sheet.phases) do
				add(phase.call)
			end
		end
	end
	for _, wave in ipairs(cast) do
		for _, call in ipairs(wave) do
			add(call.fighter)
		end
	end
	local text = Json.write({ book.fights[id], cast, who, player })
	local sum = 5381
	for i = 1, #text do
		sum = (sum * 33 + string.byte(text, i)) % 4294967296
	end
	return string.format("%08x", sum)
end

-- The last practice of a fight, and whether the fight is still that one.
function Practice.last(book, id, player)
	local held = studio.read_store({ key = "practice." .. id })
	if type(held) ~= "table" or type(held.rows) ~= "table" then
		return nil, false
	end
	local cast = Practice.cast(book, id)
	return held, cast ~= nil and held.print == Practice.print(book, id, cast, player)
end

local function tenths(v)
	return math.floor(v * 10 + 0.5) / 10
end

-- The whole report the window draws: a row for each skill, the healths of
-- both sides through the fight nearest the middle, and what each attack did.
-- `most` is how much of a press's work it may take.
function Practice.report(book, id, cast, player, runs, most)
	runs = math.max(5, math.min(100, math.floor(tonumber(runs) or 40)))
	local rows, middle = {}, nil
	for i, one in ipairs(Practice.SKILLS) do
		studio.show_progress({ done = (i - 1) / #Practice.SKILLS, words = one.label })
		local odds = Practice.odds(book, id, cast, player, one.skill, runs, most * one.share)
		rows[i] = {
			id = one.id, label = one.label, about = one.about, won = math.floor(odds.won * 100 + 0.5),
			word = Rules.verdict(odds.won), seconds = math.floor(odds.seconds + 0.5), hits = tenths(odds.hits),
		}
		if one.id == "knows" then
			middle = odds
		end
	end
	local line = {}
	for i, at in ipairs(middle.middle.line) do
		line[i] = { at = at.at, player = math.floor(at.player * 100 + 0.5), foes = math.floor(at.foes * 100 + 0.5) }
	end
	local attacks = {}
	for _, use in ipairs(middle.uses) do
		local sheet = book.fighters[use.fighter]
		local attack = sheet and sheet.attacks[use.attack]
		if attack then
			attacks[#attacks + 1] = {
				id = use.fighter .. "." .. attack.id, name = attack.name, fighter = sheet.name,
				used = tenths(use.used / middle.runs), landed = use.used > 0 and math.floor(use.hit / use.used * 100 + 0.5) or 0,
				damage = math.floor(use.damage / middle.runs + 0.5),
			}
		end
	end
	table.sort(attacks, function(a, b)
		return a.damage == b.damage and a.id < b.id or a.damage > b.damage
	end)
	local knows = rows[2]
	studio.write_store({ key = "practice." .. id, value = {
		print = Practice.print(book, id, cast, player), runs = middle.runs, rows = rows, line = line, attacks = attacks,
	} })
	return {
		says = `{book.fights[id].name}: a player who knows the fight wins {knows.won}% of the time in about {knows.seconds} seconds ({string.lower(knows.word)}); on a first try {rows[1].won}%, and once mastered {rows[3].won}%.`,
		fight = id, name = book.fights[id].name, runs = middle.runs, rows = rows, line = line, attacks = attacks,
	}
end

-- How often each number of turns-up wins, worked out from every fight played
-- so far: `tries` are { by, won, runs }. A few fights at each say little on
-- their own, so all of them together place one curve, starting from how steep
-- the ready-made fights' curves are. Answers what to turn by to win `want`.
function Practice.turn_for(tries, want)
	local best, found = -math.huge, nil
	for _, steep in ipairs({ 4, 5.5, 7.5, 10, 14 }) do
		local at = 0
		for _ = 1, 25 do
			local pull, hold = -at * 0.02, 0.02
			for _, one in ipairs(tries) do
				local p = 1 / (1 + math.exp(steep * math.log(one.by) - at))
				pull = pull + one.runs * (one.won - p)
				hold = hold + one.runs * p * (1 - p)
			end
			at = at + math.max(-2, math.min(2, pull / hold))
		end
		local fit = -(math.log(steep / 7.5) / 0.45) ^ 2 / 2
		for _, one in ipairs(tries) do
			local p = math.max(0.001, math.min(0.999, 1 / (1 + math.exp(steep * math.log(one.by) - at))))
			fit = fit + one.runs * (one.won * math.log(p) + (1 - one.won) * math.log(1 - p))
		end
		if fit > best then
			best, found = fit, math.exp((at - math.log(want / (1 - want))) / steep)
		end
	end
	return found
end

return Practice
