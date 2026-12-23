-- Makes the arena a fight is fought in, or makes the one it has anew.
local Book = require("./book")
local Game = require("./game")
local Places = require("./places")
local Window = require("./window")

function run(input)
	local args = input.arguments or {}
	local handed = input.handed or {}
	local look = Game.look()
	if not look.scene then
		error("The game has no scene yet: make one first.", 0)
	end
	if args.trial == true and not Game.ready(look) then
		error(Game.NO_PARTS, 0)
	end
	local found = Game.book()
	local id = Window.fight(found.book, args.fight)
	local fight = found.book.fights[id]
	Game.take_parts(look)
	local edits = {}
	local wide, was = Places.remake(edits, look, fight, id, args, handed)
	Window.apply({ raw = Book.copy(found.raw), edits = edits, reason = "Boss Fights: arena of " .. fight.name, sel = { fight = id } })
	return {
		says = `{was and "Made the arena anew" or "Made an arena"} for {fight.name}, {math.floor(wide + 0.5)} metres across. `
			.. (args.walls ~= false and "It shuts as a player walks in and opens when the fight is won." or "It has no walls: the fight begins as a player walks in."),
		fight = id,
	}
end
