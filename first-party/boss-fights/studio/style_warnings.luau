-- Gives every warning of the game one look and colour: the ones fighters lay,
-- their shots, and the traps in the scenes.
local Game = require("./game")
local Traps = require("./traps")

function run(input)
	local args = input.arguments or {}
	local look = Game.look()
	if not look.scene then
		error("The game has no scene yet: make one first.", 0)
	end
	local style, colour = Game.given(args.look), Game.given(args.colour)
	if colour and not string.find(colour, "^#%x%x%x%x%x%x") then
		error("The warnings' colour is written as #rrggbb.", 0)
	end
	colour = colour and string.lower(string.sub(colour, 1, 7))
	if not style and not colour then
		error("Say which look or colour the warnings get.", 0)
	end
	Game.take_parts(look)
	local edits, settings = {}, {}
	settings.look = style and { text = style }
	settings.colour = colour and { text = colour }
	Game.templates(edits, look, style)
	local made = #edits > 0
	for _, id in ipairs({ Game.WARNING, Game.SHOT }) do
		local one = Game.object(id, {})
		local behaviour = one and Game.carries(Game.node(one), Game.MARK) or "mark"
		if one or made then
			edits[#edits + 1] = { edit = "configure_behaviour", object = id, behaviour = behaviour, settings = settings }
		end
	end
	local traps = 0
	if args.traps ~= false then
		for _, one in ipairs(Traps.placed()) do
			local trap = Traps.read(one.settings)
			trap.look, trap.colour = style or trap.look, colour or trap.colour
			edits[#edits + 1] = { edit = "configure_behaviour", object = one.id, behaviour = one.behaviour, settings = settings }
			Traps.dress(edits, look, one.id, trap)
			traps += 1
		end
	end
	studio.apply_game_edits({ edits = edits, reason = "Boss Fights: the look of its warnings" })
	local said = {}
	said[1] = style
	said[#said + 1] = colour
	return {
		says = `Every warning is {Game.list(said)} now` .. (traps > 0 and `, {traps == 1 and "the trap" or traps .. " traps"} too.` or ".")
			.. " An attack with a colour of its own keeps it.",
	}
end
