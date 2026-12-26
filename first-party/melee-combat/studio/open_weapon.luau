-- The open-weapon tool: opens a Weapon in the Studio, from the Weapons card
-- over the running game or from the right-click menu of whoever holds it.
local Armoury = require("./armoury")

function run(input)
	local weapon = Armoury.need((input.arguments or {}).weapon)
	return { weapon = weapon.id, opens = { asset = weapon.id }, says = `Opened {weapon.name}.` }
end
