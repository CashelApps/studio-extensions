-- Sets how many of a fighter come in one wave of a fight, and makes the
-- object they are copies of where there is none.
local Book = require("./book")
local Figures = require("./figures")
local Game = require("./game")
local Rules = require("../game/rules")
local Window = require("./window")

function run(input)
	local args = input.arguments or {}
	local look = Game.look()
	local found = Game.book()
	local id = Window.fight(found.book, args.fight)
	local raw = Book.copy(found.raw)
	local fight = raw.fights[id]
	fight.waves = type(fight.waves) == "table" and fight.waves or {}
	local waves = fight.waves
	local n = math.floor(tonumber(args.wave) or #waves + 1)
	if args.remove == true then
		if not waves[n] then
			error("There is no wave " .. n .. ".", 0)
		end
		table.remove(waves, n)
	else
		if n < 1 or n > math.min(#waves + 1, Rules.MOST_WAVES) then
			error(#waves >= Rules.MOST_WAVES and "A fight holds at most " .. Rules.MOST_WAVES .. " waves."
				or "The next wave is " .. #waves + 1 .. ".", 0)
		end
		local who = Window.fighter(found.book, args.fighter)
		waves[n] = waves[n] or {}
		local at
		for i, call in ipairs(waves[n]) do
			at = call.fighter == who and i or at
		end
		local count = math.floor((tonumber(args.count) or (at and waves[n][at].count or 1)) + (tonumber(args.more) or 0) + 0.5)
		count = math.max(0, math.min(12, count))
		if count == 0 then
			if at then
				table.remove(waves[n], at)
			end
			if #waves[n] == 0 then
				table.remove(waves, n)
			end
		elseif at then
			waves[n][at].count = count
		else
			waves[n][#waves[n] + 1] = { fighter = who, count = count }
		end
	end
	if #waves == 0 then
		fight.waves = nil
	end

	-- A wave needs something to copy.
	local edits, who = {}, {}
	for _, wave in ipairs(waves) do
		for _, call in ipairs(wave) do
			who[call.fighter] = true
		end
	end
	Game.take_parts(look)
	Figures.needed(edits, look, raw, who, id)
	local _, book = Window.apply({ raw = raw, edits = edits, reason = "Boss Fights: waves of " .. found.book.fights[id].name, sel = { fight = id } })
	local many = #book.fights[id].waves
	local said = many == 0 and `{book.fights[id].name} has no waves now: whoever stands in its arena fights.`
		or `{book.fights[id].name} comes in {many} {many == 1 and "wave" or "waves"} now.`
	if many > 0 then
		if not Game.arena(id) then
			said ..= " Waves come in through an arena: make one with make_arena."
		end
	end
	return { says = said, fight = id }
end
