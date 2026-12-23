-- Fights on paper: who is in one, how it goes for players of three skills,
-- and the change to its strikes and health that makes it as hard as asked.
local Game = require("./game")
local Rules = require("../game/rules")
local Window = require("./window")

local Practice = {}

-- How well a player reads the warnings, and what that is called.
Practice.SKILLS = {
	{ id = "first", skill = 0.4, label = "First try", about = "Still learning what each warning means" },
	{ id = "knows", skill = 0.7, label = "Knows the fight", about = "Has seen every attack a few times" },
	{ id = "master", skill = 0.95, label = "Mastered it", about = "Reads nearly every warning in time" },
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

-- One player skill's record of a fight, over `runs` fights at most.
function Practice.odds(book, id, cast, player, skill, runs, most)
	local me = {}
	for key, value in pairs(player) do
		me[key] = value
	end
	me.skill = skill
	return Rules.odds(book, book.fights[id], cast, Rules.player(me), runs, 11, 150, most)
end

local function tenths(v)
	return math.floor(v * 10 + 0.5) / 10
end

-- The whole report the window draws: a row for each skill, the healths of
-- both sides through the fight nearest the middle, and what each attack did.
function Practice.report(look, book, id, args)
	local cast, none = Practice.cast(book, id)
	if not cast then
		error(none, 0)
	end
	local player = Window.player(look)
	local runs = math.max(5, math.min(100, math.floor(tonumber(args.runs) or 40)))
	local rows, middle = {}, nil
	for i, one in ipairs(Practice.SKILLS) do
		studio.show_progress({ done = (i - 1) / #Practice.SKILLS, words = one.label })
		local odds = Practice.odds(book, id, cast, player, one.skill, runs, Practice.MOST / #Practice.SKILLS)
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
	return {
		says = `{book.fights[id].name}: a player who knows the fight wins {knows.won}% of the time in about {knows.seconds} seconds ({string.lower(knows.word)}); on a first try {rows[1].won}%, and once mastered {rows[3].won}%.`,
		fight = id, name = book.fights[id].name, runs = middle.runs, rows = rows, line = line, attacks = attacks,
		first = rows[1], knows = rows[2], master = rows[3],
	}
end

return Practice
