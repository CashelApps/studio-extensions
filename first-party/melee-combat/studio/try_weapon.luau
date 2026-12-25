-- The try-weapon tool: hands whoever the person is playing one of the game's
-- Weapons, while the game runs. It only raises the fight's own `try_weapon`
-- event there, which their fighter hears, so nothing in the saved game
-- changes and Restart takes it back.
local Common = require("./common")
local Armoury = require("./armoury")

function run(input)
	local args = input.arguments or {}
	local plays
	for _, f in Common.fighters() do
		if f.player > 0 then
			plays = f
			break
		end
	end
	if plays == nil then
		error("Nobody the player controls can fight yet. Make the player a fighter with make_fighter first.", 0)
	end
	if args.back then
		return { tells = { { event = "melee_try_weapon", data = { weapon = "", player = plays.player } } }, says = "You have what you started with again." }
	end
	local weapon = Armoury.need(args.weapon)
	return {
		weapon = weapon.id,
		tells = { { event = "melee_try_weapon", data = { weapon = weapon.id, player = plays.player } } },
		says = `You hold {weapon.name} now. Your game still starts as it did.`,
	}
end
