-- The world maker that draws the game's boats as it starts: each design's
-- look is cut once, worn by every boat built to it, and left on hidden
-- parts for boats the game adds later to copy. Cutting one takes longer
-- than a moment of play has room for, so a design no boat in play is built
-- to yet is named by a Boats to come (to_come.luau).

local Hulls = require(game.ReplicatedStorage["cashel-boats_and_sea-hulls"])
local Dress = require(game.ReplicatedStorage["cashel-boats_and_sea-dress"])
local Aboard = require(game.ReplicatedStorage["cashel-boats_and_sea-aboard"])

local TO_COME = "cashel.boats_and_sea.to_come"

-- Cuts a design's look and works out what she comes to, once.
local function draw(design, drawn)
	local look = drawn[design]
	if look then
		return look
	end
	look = { pieces = Dress.pieces(Hulls.read(design) or Hulls.make("sloop", {})), patterns = {} }
	for i, piece in look.pieces do
		local pattern = Dress.made(piece.mesh)
		pattern.Name = Dress.pattern(design, i)
		pattern.Transparency = 1
		pattern.Parent = workspace
		look.patterns[i] = pattern
	end
	Dress.keep(design, look.pieces)
	Aboard.known(design)
	drawn[design] = look
	return look
end

local function dress(boat, look)
	local parts = Dress.parts(boat, game.kind(boat))
	for i, piece in look.pieces do
		if parts[piece.name] then
			Dress.wear(parts[piece.name], look.patterns[i], piece)
		end
	end
	Dress.bare(parts)
	Aboard.set(boat, "boats_ship.hung", Dress.done(boat))
end

function on_start()
	local drawn = {}
	for _, object in workspace:GetChildren() do
		if Aboard.has(object, "boats_ship") then
			dress(object, draw(game.setting(object, "design", Aboard.BOAT), drawn))
		end
		if Aboard.has(object, "boats_hull") then
			Aboard.known(Aboard.design(object))
		end
		if Aboard.has(object, "boats_to_come") then
			for _, design in Hulls.list(game.setting(object, "designs", TO_COME)) do
				draw(design, drawn)
			end
			Aboard.set(object, "boats_to_come.ready", true)
		end
	end
end
