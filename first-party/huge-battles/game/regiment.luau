-- One block of soldiers. The battle works out what it does; this only draws
-- the marks of the regiments a player has picked: the edge of each block,
-- the way it faces and the ground it is going to stand on.
local Field = require(game.ReplicatedStorage["cashel-huge_battles-field"])
local Marks = require(game.ReplicatedStorage["cashel-huge_battles-marks"])

local COMMANDER = "cashel.huge_battles.commander"
-- A frame draws 256 pieces, so past this many each gets only its front.
local FINE = 8

function on_show(objects)
	local commander = Field.with_part(Field.Commander.part)[1]
	if not commander or not game.setting(commander, "marks", COMMANDER) then
		return
	end
	local _, pickers = game.get_many(objects, "regiment.score")
	local picked = {}
	for i, player in pickers do
		if player > 0 then
			picked[#picked + 1] = objects[i]
		end
	end
	local fine = #picked <= FINE
	local land = game.get(commander, Field.Commander.land)
	for _, r in Field.read(picked) do
		if r.mode ~= "gone" and r.strength >= 1 then
			local ground = Marks.ground(land, r.y)
			if r.mode == "fleeing" then
				Marks.block(r.x, r.z, ground, r.fx, r.fz, r.hw, r.hd, false, 0.9, 0.9, 0.9)
			else
				Marks.block(r.x, r.z, ground, r.fx, r.fz, r.hw + 0.6, r.hd + 0.6, fine, 1, 0.84, 0.3)
			end
			if r.order == "march" or r.order == "withdraw" then
				Marks.block(r.goal_x, r.goal_z, ground, r.face_x, r.face_z, r.hw, 0.6, fine and #picked <= FINE / 2, 0.45, 0.85, 1)
			end
		end
	end
end
