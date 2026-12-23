-- The world maker that draws the game's boats as it starts: each design's
-- meshes are cut once and worn by every boat built to it.

local Hulls = require(game.ReplicatedStorage["cashel-boats_and_sea-hulls"])
local Shapes = require(game.ReplicatedStorage["cashel-boats_and_sea-shapes"])
local Dress = require(game.ReplicatedStorage["cashel-boats_and_sea-dress"])

local KIND = "cashel.boats_and_sea.boat"

local function has(object, component)
	local known, yes = pcall(game.has, object, component)
	return known and yes
end

function on_start()
	local kinds = {}
	-- A game that took the plugin may have no boat yet.
	local known, boats = pcall(game.objects, "boats_ship")
	for _, boat in if known then boats else {} do
		kinds[game.kind(boat)] = true
	end
	if next(kinds) == nil then
		return
	end
	local drawn = {}
	for _, boat in workspace:GetChildren() do
		local id = game.kind(boat)
		if not kinds[id] or not has(boat, "boats_ship") then
			continue
		end
		local design = game.setting(boat, "design", KIND)
		local look = drawn[design]
		if not look then
			local d = Hulls.read(design) or Hulls.make("sloop", {})
			look = { pieces = Dress.pieces(d, Hulls, Shapes), from = {} }
			for i, piece in look.pieces do
				look.from[i] = Dress.made(piece.mesh)
			end
			game.keep("boats.look." .. Hulls.mark(design), Dress.plain(look.pieces))
			drawn[design] = look
		end
		local parts = Dress.parts(boat, id)
		for i, piece in look.pieces do
			if parts[piece.name] then
				Dress.wear(parts[piece.name], look.from[i], piece)
			end
		end
		Dress.bare(parts)
		pcall(game.set, boat, "boats_ship.drawn", true)
	end
end
