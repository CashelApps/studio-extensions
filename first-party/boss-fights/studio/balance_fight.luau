-- Makes a fight as hard as asked for this game's player: it plays the fight
-- on paper with its strikes and healths turned up and down, and keeps the
-- numbers a player who knows the fight wins as often as they should with.
local Book = require("./book")
local Game = require("./game")
local Practice = require("./practice")
local Rules = require("../game/rules")
local Window = require("./window")

-- Everybody of a cast, with whoever they call in.
local function all_of(book, cast)
	local who = {}
	local function add(id)
		if book.fighters[id] and not who[id] then
			who[id] = true
			for _, phase in ipairs(book.fighters[id].phases) do
				add(phase.call)
			end
		end
	end
	for _, wave in ipairs(cast) do
		for _, call in ipairs(wave) do
			add(call.fighter)
		end
	end
	return who
end

-- What a word of the book starts at.
local function start(letter, key)
	for _, field in ipairs(Window.FIELDS[letter]) do
		if field.key == key then
			return field.default
		end
	end
	return 0
end

-- The book with a fight's strikes and healths turned by `by`: healths follow
-- half as far, so a harder fight isn't mostly a longer one.
local function turned(raw, who, by)
	local out = Book.copy(raw)
	for id in pairs(who) do
		local sheet = out.fighters[id]
		local health = by ^ 0.5
		sheet.health = math.max(1, math.min(999, math.floor((sheet.health or start("f", "health")) * health + 0.5)))
		for _, attack in ipairs(sheet.attacks or {}) do
			local damage = attack.damage or start("a", "damage")
			if damage > 0 then
				attack.damage = math.max(1, math.min(999, math.floor(damage * by + 0.5)))
			end
		end
	end
	return out
end

-- Short practices to find the place with: as many as one press has time for.
local STEPS = 6

function run(input)
	local args = input.arguments or {}
	local aim = Game.given(args.aim) or "fair"
	local want = Practice.AIMS[aim]
	if not want then
		error("Aim for " .. Game.list(Practice.AIM_ORDER, "or") .. ".", 0)
	end
	local look = Game.look()
	local base, first, kept = Window.drafted(input)
	local id = Window.fight(first, args.fight)
	local name = first.fights[id].name
	local cast, none = Practice.cast(first, id)
	if not cast then
		error(none, 0)
	end
	local player = Window.player(look)
	local who = all_of(first, cast)

	-- Half of the press finds how far to turn it, a few fights at a time, and
	-- the other half is a practice of what that came to, which the Practice
	-- page then shows.
	local tries, by = {}, 1
	for step = 1, STEPS do
		pcall(studio.show_progress, { done = (step - 1) / STEPS / 2, words = "Practising the fight" })
		local odds = Practice.odds(Rules.read((turned(base, who, by))), id, cast, player, 0.7, 40, Practice.MOST / 2 / STEPS, step * 101)
		tries[step] = { by = by, won = odds.won, runs = odds.runs }
		by = math.max(0.15, math.min(5, Practice.turn_for(tries, want)))
	end
	if math.abs(by - 1) < 0.05 then
		by = 1
	end
	local raw = by == 1 and base or turned(base, who, by)
	local report = Practice.report(Rules.read(Book.copy(raw)), id, cast, player, 40, Practice.MOST / 2, Practice.known(tries, by))
	local won, aimed = report.rows[2].won, math.floor(want * 100 + 0.5)
	if by == 1 and #kept == 0 then
		return { says = `{name} is {aim} already: a player who knows it wins about {won}% of the time.`, fight = id, won = won }
	end
	Window.apply({ raw = raw, reason = "Boss Fights: make " .. name .. " " .. aim, sel = { fight = id }, fresh = #kept > 0 })
	return {
		says = (#kept > 0 and "Saved " .. Game.list(kept) .. ". " or "") .. `Made {name} {aim}: a player who knows it wins about {won}% of the time now, aiming for {aimed}%. Its strikes hurt {math.floor(math.abs(by - 1) * 100 + 0.5)}% {by > 1 and "more" or "less"}, and healths follow half as far.`
			.. (math.abs(won - aimed) > 15 and " Press it again to get closer, or change its warnings or how many attack at once." or ""),
		fight = id, won = won,
	}
end
