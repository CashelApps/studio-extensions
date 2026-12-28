-- Makes the arena a fight is fought in, or makes the one it has anew.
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
	args = Window.tried(args, "r_", Places.WORDS)
	if args.trial == true and not Game.ready(look) then
		error(Game.NO_PARTS, 0)
	end
	-- What the person changed in the window and hadn't saved goes with it.
	local raw, was, kept = Window.drafted(input)
	local id = Window.fight(was, args.fight)
	local fight = was.fights[id]
	Game.take_parts(look)
	local edits = {}
	local wide, old, walls, _, _, _, starts = Places.remake(edits, look, fight, id, args, handed)
	-- The window goes on with what was made.
	local show = {}
	for _, key in ipairs(Places.WORDS) do
		show["r_" .. key] = args[key]
	end
	Window.apply({ raw = raw, edits = edits, reason = "Boss Fights: arena of " .. fight.name, sel = { fight = id }, show = show })
	local begins = starts == "at_once" and "as the game begins" or starts == "asked" and "when a script starts it" or "as a player walks in"
	return {
		says = Window.saved(kept) .. `{old and "Made the arena anew" or "Made an arena"} for {fight.name}, {math.floor(wide + 0.5)} metres across. `
			.. (walls and `It shuts {begins} and opens when the fight is won.` or `It has no walls: the fight begins {begins}.`),
		fight = id,
	}
end
