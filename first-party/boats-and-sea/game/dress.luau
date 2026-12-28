-- Draws a boat: turns the plain meshes shapes.luau cuts into the engine's
-- own, and hangs each on the boat's part that wears it. The world maker
-- (fleet.luau) cuts every look as the game starts and dresses the boats
-- that are there; a boat that comes into play later copies hers from the
-- hidden parts it leaves (boat.luau).
--
-- To carry the plugin to another engine, write this file again there.

local Hulls = require(game.ReplicatedStorage["cashel-boats_and_sea-hulls"])
local Shapes = require(game.ReplicatedStorage["cashel-boats_and_sea-shapes"])
local Aboard = require(game.ReplicatedStorage["cashel-boats_and_sea-aboard"])

local Dress = {}

local AssetService = game:GetService("AssetService")

-- What `boats_ship.hung` says once a boat wears all of her look, one more
-- when the game sails her: asking a game that has no skippers for one takes
-- it long, so it is asked once.
Dress.ALL = 1000
function Dress.done(boat: any): number
	return Dress.ALL + (if Aboard.has(boat, "boats_skipper") then 1 else 0)
end

export type Piece = {
	name: string, -- the end of its part's id
	at: { number }, mid: { number }, -- where it hangs, and its mesh's middle from there
	lean: number, turn: string, drops: number, peak: number, sail: boolean,
	edge: { number }, cut: { number },
	mesh: any?, -- its corners and faces, only while it is being made
}

-- What a boat of design `d` is drawn as, its hull first.
function Dress.pieces(d: any): { Piece }
	local hull = { name = "look", mesh = Shapes.boat(d, Hulls.boxes(d), Hulls.facts(d, 0).middle), at = { 0, 0, 0 }, lean = 0, turn = "", drops = 0, peak = 0, sail = false, edge = {}, cut = {} }
	local pieces = { hull }
	for _, piece in Shapes.rig(d) do
		table.insert(pieces, piece)
	end
	for _, piece in pieces do
		local low, high = Shapes.bounds(piece.mesh)
		piece.mid = { (low[1] + high[1]) / 2, (low[2] + high[2]) / 2, (low[3] + high[3]) / 2 }
	end
	return pieces
end

-- The name of the hidden part that shows piece `i` of a design's look, for
-- boats that come into play later to copy.
function Dress.pattern(design: string, i: number): string
	return `boats {Hulls.mark(design)} {i}`
end

local function words(...: number): string
	local out = {}
	for i, x in { ... } do
		out[i] = string.format("%.5g", x)
	end
	return table.concat(out, " ")
end

local function numbers(line: string?): { number }
	local out = {}
	for i, word in string.split(line or "", " ") do
		out[i] = tonumber(word) :: number
	end
	return out
end

-- Numbers from -100 to 100 as three letters each, to a third of a
-- millimetre: read back many times a second, letters cost a fraction of
-- what digits do.
local FIRST, LETTERS, FINE = 36, 88, 0.0003
local HALF = LETTERS ^ 3 // 2

local function coded(...: number): string
	local out = {}
	for i, x in { ... } do
		local n = math.clamp(math.floor(x / FINE + 0.5) + HALF, 0, LETTERS ^ 3 - 1)
		out[i] = string.char(FIRST + n // LETTERS ^ 2, FIRST + n // LETTERS % LETTERS, FIRST + n % LETTERS)
	end
	return table.concat(out)
end

local function decoded(text: string): { number }
	local letters = { string.byte(text, 1, #text) }
	local out = {}
	for i = 1, #letters // 3 do
		out[i] = (((letters[3 * i - 2] - FIRST) * LETTERS + letters[3 * i - 1] - FIRST) * LETTERS + letters[3 * i] - FIRST - HALF) * FINE
	end
	return out
end

-- Keeps a design's look with the game as words, as words are read back for
-- a fraction of what a table costs: `boats.look` is how to hang its pieces,
-- a line each, and `boats.spars` how the ones that move turn, three words
-- each: the name, the way it turns, and its numbers.
function Dress.keep(design: string, pieces: { Piece })
	local look, spars = {}, {}
	for i, piece in pieces do
		local at, mid = piece.at, piece.mid
		look[i] = `{piece.name}|{words(at[1], at[2], at[3], piece.lean, mid[1], mid[2], mid[3])}|{words(table.unpack(piece.edge))}|{words(table.unpack(piece.cut))}`
		if piece.turn ~= "" or piece.sail then
			table.insert(spars, piece.name)
			table.insert(spars, piece.turn)
			table.insert(spars, coded(if piece.sail then i else -i, piece.drops, piece.peak, piece.lean, at[1], at[2], at[3], mid[1], mid[2], mid[3]))
		end
	end
	Aboard.keep("boats.look." .. Hulls.mark(design), table.concat(look, "\n"))
	Aboard.keep("boats.spars." .. Hulls.mark(design), table.concat(spars, "|"))
end

-- A design's look as `Dress.keep` kept it, a line for each piece, or nil
-- when it was never drawn, and one of its lines as a piece to wear.
function Dress.look(design: string): { string }?
	local kept = game.kept("boats.look." .. Hulls.mark(design))
	return kept and string.split(kept, "\n")
end

function Dress.piece(line: string): any
	local parts = string.split(line, "|")
	local n = numbers(parts[2])
	return {
		name = parts[1], at = { n[1], n[2], n[3] }, lean = n[4], mid = { n[5], n[6], n[7] },
		sail = parts[4] ~= "", edge = numbers(parts[3]), cut = numbers(parts[4]),
	}
end

-- The pieces of a design's look that move as she sails.
function Dress.spars(design: string): { any }
	local out = {}
	local kept = game.kept("boats.spars." .. Hulls.mark(design))
	if not kept or kept == "" then
		return out
	end
	local parts = string.split(kept, "|")
	for i = 1, #parts, 3 do
		local n = decoded(parts[i + 2])
		table.insert(out, {
			name = parts[i], turn = parts[i + 1], sail = n[1] > 0, i = math.floor(math.abs(n[1]) + 0.5), drops = n[2], peak = n[3], lean = n[4],
			at = { n[5], n[6], n[7] }, mid = { n[8], n[9], n[10] },
		})
	end
	return out
end

-- How many times bigger than its mesh a piece is shown. A shader moves a
-- corner at most REACH of its mesh's own metres, on some computers less than
-- a tall sail has to come down, so a sail is cut small enough that no corner
-- goes further than that, wherever on the cloth it ends up.
local REACH = 4
local function grown(piece: Piece): number
	if not piece.sail then
		return 1
	end
	local edge, cut = piece.edge, piece.cut
	local wide = math.max(edge[3], edge[4]) - math.min(edge[1], edge[2])
	local tall = math.abs(cut[1]) + math.abs(cut[2]) + math.abs(cut[3])
	return math.max(math.sqrt(wide * wide + tall * tall) / (REACH * 0.9), 1)
end

-- A MeshPart showing `piece`, not yet in play.
function Dress.made(piece: Piece): any
	local mesh, k = piece.mesh, grown(piece)
	local e = AssetService:CreateEditableMesh()
	local places, corners, dyes, dyed = {}, {}, {}, {}
	for i = 1, #mesh.x do
		places[i] = Vector3.new(mesh.x[i], mesh.y[i], mesh.z[i]) / k
	end
	-- Whole lists at a time, which costs a fraction of a call a corner.
	local first = e:AddVertices(places) - 1
	for i, corner in mesh.faces do
		corners[i] = first + corner
	end
	for i, colour in mesh.colours do
		local dye = dyed[colour]
		if not dye then
			dye = e:AddColor(Color3.fromHex(colour), 1)
			dyed[colour] = dye
		end
		dyes[3 * i - 2], dyes[3 * i - 1], dyes[3 * i] = dye, dye, dye
	end
	e:AddTriangles(corners, nil, nil, dyes)
	return AssetService:CreateMeshPartAsync(Content.fromObject(e), { RenderOnly = true })
end

-- The part `part` (a number, one of a boat's own, `kind` its id) as the
-- object a mesh can be put on, nil when it wears one already: found among
-- what stands right where it does in the world, as a look through every object
-- of a big game takes longer than a moment of play has room for.
local function plain(part: any, kind: string): any
	local x, y, z = game.world_position_xyz(part)
	for _, object in workspace:GetPartBoundsInRadius(Vector3.new(x, y, z), 0.01) do
		if game.kind(object) == kind and object.ClassName ~= "MeshPart" then
			return object
		end
	end
	return nil
end

-- Puts the mesh `from` shows on the part of `boat` (of kind `id`) that
-- `piece` is for, hung as it says. A part a person has taken off her is
-- left off.
function Dress.wear(boat: any, id: string, from: any, piece: Piece)
	local part = Aboard.part_of(boat, id, piece.name)
	local object = part and plain(part, id .. "-" .. piece.name)
	if not object then
		return
	end
	local k = grown(piece)
	object.Size = Vector3.one * k
	object.CFrame = CFrame.new(piece.at[1], piece.at[2], piece.at[3]) * CFrame.Angles(math.rad(piece.lean), 0, 0)
	object.Color = Color3.new(1, 1, 1)
	object:ApplyMesh(from)
	if piece.sail then
		local edge, cut, mid = piece.edge, piece.cut, piece.mid
		object:SetShaderParameter("edge", { edge[1] / k, edge[2] / k, edge[3] / k, edge[4] / k })
		object:SetShaderParameter("cut", { cut[1] / k, cut[2] / k, cut[3] / k, cut[4] })
		object:SetShaderParameter("middle", { mid[1] / k, mid[2] / k, mid[3] / k, 0 })
	end
end

-- Hides the plain blocks that stood in for the deck, the cabin and a twin's
-- hulls: the hull's mesh draws them.
function Dress.bare(boat: any, id: string)
	for _, name in { "deck", "top", "port", "starboard" } do
		local part = Aboard.part_of(boat, id, name)
		if part then
			game.set_colour(part, 1, 1, 1, 1)
		end
	end
end

return Dress
