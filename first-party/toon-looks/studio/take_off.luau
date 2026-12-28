-- Take the toon look off: puts the game's materials, shapes, world and
-- cameras back as they were before Toon Looks, keeping anything the
-- person changed since, as one change one Undo takes back.
local looks = require("studio/looks")

function run(input)
	local read = looks.read_game()
	local edits, count = looks.take_off(read)
	if #edits == 0 then
		return "The game wears no Toon Looks, so there's nothing to take off."
	end
	studio.apply_game_edits({ edits = edits, reason = "Took the toon look off" })
	local said = string.format(
		"Took the toon look off: %d %s back as %s.",
		count,
		if count == 1 then "material or shape is" else "materials and shapes are",
		if count == 1 then "it was" else "they were"
	)
	local values = studio.read_panel({ part = looks.PANEL })
	looks.show(values, said)
	return said
end
