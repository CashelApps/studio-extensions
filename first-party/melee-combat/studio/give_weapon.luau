-- The give-weapon tool: puts a Weapon in a fighter's hands for the start of
-- the game, or beside what it holds, so a button changes between them.
local Common = require("./common")
local Armoury = require("./armoury")
local Core = Common.Core

local given = Common.given

function run(input)
	local args, handed = input.arguments or {}, input.handed or {}
	local named = Armoury.meant(input)
	local weapon = if named == "none" then nil else Armoury.need(named)
	local f = Armoury.holder(given(args.fighter) or given(handed.object))
	local edits, says
	if weapon == nil then
		-- A setting with no value goes back to its default, which holds none.
		edits = { { edit = "set_setting", target = { on = "behaviour", object = f.id, behaviour = f.at, key = "weapon" } } }
		says = `{f.name} holds no Weapon of the game's now, and fights with the {string.lower(Core.STYLES[f.style].label)} style's own.`
	elseif args.beside then
		local pressed
		edits, pressed = Armoury.carry(f, { weapon })
		says = `{f.name} carries {weapon.name} too. Change to it with {pressed}.`
	else
		edits = Armoury.hand_over(f, weapon.id)
		says = `{f.name} holds {weapon.name}: {Armoury.words(Armoury.row(weapon))}.`
	end
	studio.apply_game_edits({ edits = edits, reason = if weapon then `Give {f.name} {weapon.name}` else `Take the Weapon from {f.name}` })
	Common.show(Common.PANEL, Common.said({ weapon = weapon and weapon.id }, "forged", "success", says))
	return { fighter = f.id, weapon = weapon and weapon.id, says = says }
end
