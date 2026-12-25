-- Gives a game with no water a sea to float boats on.

local kit = require("./shared")
local yard = require("./yard")
local harbour = require("./harbour")

function run(input)
	local args = input.arguments
	if kit.space() ~= "3d" then
		error("Boats float in 3D games, and this one is 2D.", 0)
	end
	local waters = kit.waters()
	if #waters > 0 then
		return { says = `The game has water already: {waters[1].name}. Nothing changed.` }
	end
	local w = yard.writer()
	local sea = harbour.sea(w, args.level)
	studio.apply_game_edits({ edits = w.edits, reason = "Add a sea" })
	return { says = `The sea lies all round at {sea.level} m{if args.level then "" else ", just under where the player stands, so the land stays dry"}. Move the Sea object up or down to raise or lower it.`, sea = sea.id }
end
