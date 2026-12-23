-- Draws a boat: turns the plain meshes shapes.luau cuts into the engine's
-- own, and hangs each on the boat's part that wears it. The world maker
-- (fleet.luau) dresses every boat as the game starts; a boat that comes
-- into play later dresses itself (boat.luau), from another of its kind
-- when there is one.
--
-- To carry the plugin to another engine, write this file again there. The
-- pure rules are handed in, as the scripts that use this have them.

local Dress = {}

local AssetService = game:GetService("AssetService")

export type Piece = {
	name: string, -- the end of its part's id
	at: { number }, mid: { number }, -- where it hangs, and its mesh's middle from there
	lean: number, turn: string, drops: number, sail: boolean,
	edge: { number }, cut: { number },
	mesh: any?, -- its corners and faces, only while it is being made
}

-- What a boat of design `d` is drawn as, its hull first.
function Dress.pieces(d: any, Hulls: any, Shapes: any): { Piece }
	local hull = { name = "look", mesh = Shapes.boat(d, Hulls.boxes(d), Hulls.facts(d, 0).middle), at = { 0, 0, 0 }, lean = 0, turn = "", drops = 0, sail = false, edge = {}, cut = {} }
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

-- The pieces with no meshes, as the game keeps them for its boats to turn
-- their spars by.
function Dress.plain(pieces: { Piece }): { Piece }
	local out = {}
	for i, piece in pieces do
		local copy = table.clone(piece)
		copy.mesh = nil
		out[i] = copy
	end
	return out
end

-- A MeshPart showing `mesh`, not yet in play.
function Dress.made(mesh: any): any
	local e = AssetService:CreateEditableMesh()
	local corner, dyed = {}, {}
	for i = 1, #mesh.x do
		corner[i] = e:AddVertex(Vector3.new(mesh.x[i], mesh.y[i], mesh.z[i]))
	end
	for i, colour in mesh.colours do
		local dye = dyed[colour]
		if not dye then
			dye = e:AddColor(Color3.fromHex(colour), 1)
			dyed[colour] = dye
		end
		local f = e:AddTriangle(corner[mesh.faces[3 * i - 2]], corner[mesh.faces[3 * i - 1]], corner[mesh.faces[3 * i]])
		e:SetFaceColors(f, { dye, dye, dye })
	end
	return AssetService:CreateMeshPartAsync(Content.fromObject(e), { RenderOnly = true })
end

-- The parts of `boat` (an object of the plugin's yard, `id` its kind) that
-- wear something, by the end of their ids.
function Dress.parts(boat: any, id: string): { [string]: any }
	local out = {}
	for _, part in boat:GetChildren() do
		local kind = game.kind(part)
		if string.sub(kind, 1, #id + 1) == id .. "-" then
			out[string.sub(kind, #id + 2)] = part
		end
	end
	return out
end

-- Puts the mesh `from` shows on `part`, hung as `piece` says.
function Dress.wear(part: any, from: any, piece: Piece)
	part.Size = Vector3.one
	part.CFrame = CFrame.new(piece.at[1], piece.at[2], piece.at[3]) * CFrame.Angles(math.rad(piece.lean), 0, 0)
	part.Color = Color3.new(1, 1, 1)
	part:ApplyMesh(from)
	if piece.sail then
		part:SetShaderParameter("edge", piece.edge)
		part:SetShaderParameter("cut", piece.cut)
		part:SetShaderParameter("middle", { piece.mid[1], piece.mid[2], piece.mid[3], 0 })
	end
end

-- Hides the plain blocks that stood in for the cabin and a twin's hulls:
-- the hull's mesh draws them.
function Dress.bare(parts: { [string]: any })
	for _, name in { "top", "port", "starboard" } do
		if parts[name] then
			parts[name].Transparency = 1
		end
	end
end

return Dress
