-- Make the game toon: puts one of the looks, or the panel's own settings,
-- on a 3D game as one change one Undo takes back. Pressing it again with
-- other settings changes the look in place.
local looks = require("studio/looks")

local function counted(n, one, many)
	return string.format("%d %s", n, if n == 1 then one else many)
end

function run(input)
	local values, preset = looks.settle(input.arguments or {})
	local read = looks.read_game()
	if read.space ~= "3d" then
		error("Toon Looks styles 3D games, and this one is 2D: a 2D game's look comes from its own pictures and palette.", 0)
	end
	local edits, kept, done = looks.put_on(read, values)
	local gave = if preset == "custom"
		then "Gave the game your own toon look"
		else "Gave the game the " .. looks.NAMES[preset] .. " look"
	studio.apply_game_edits({ edits = edits, reason = gave })
	looks.keep(kept)
	studio.write_store({ key = "last-look", value = values })

	local parts = {}
	if done.turned > 0 then
		table.insert(parts, counted(done.turned, "material turned toon", "materials turned toon"))
	end
	if done.painted > 0 then
		table.insert(parts, counted(done.painted, "shape painted", "shapes painted"))
	end
	if done.effects > 0 then
		table.insert(parts, counted(done.effects, "screen effect", "screen effects"))
	end
	if values.outline and #read.worlds > 0 then
		table.insert(parts, "outlines on")
	end
	local said = gave
	if #parts > 0 then
		said ..= ": " .. table.concat(parts, ", ")
	end
	said ..= "."
	if #done.notes > 0 then
		said ..= " " .. table.concat(done.notes, " ")
	end
	looks.show(values, said)
	return said
end
