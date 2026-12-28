-- Where each skill of a tree stands: the place the book gives it, else one
-- worked out from what it needs, so a tree written without places still
-- reads from the top down. The skills screen and the window's tree board
-- share it.
local Trees = {}

--- The skills of a tree as `{ skill, x, y }` with places counted from 1,
--- and how many places across and down the tree is.
function Trees.placed(B, tree: string)
	local skills, taken, at = {}, {}, {}
	for _, skill in B.skills do
		if skill.tree == tree then
			table.insert(skills, skill)
			if skill.at then
				at[skill.id] = { skill.at[1], skill.at[2] }
				taken[`{skill.at[1]} {skill.at[2]}`] = true
			end
		end
	end
	-- One without a place goes a row under the lowest skill it needs, as
	-- near under them as there is room. A skill can only be placed once what
	-- it needs is, so go over them until nothing more is placed; any left
	-- need each other in a ring and go where there is room.
	local function place(skill, all: boolean): boolean
		local row, across, count = 1, 0, 0
		for _, need in skill.needs do
			local there = at[need]
			local other = B.by.skills[need]
			if there then
				row = math.max(row, there[2] + 1)
				across += there[1]
				count += 1
			elseif not all and other and other.tree == tree then
				return false
			end
		end
		local near = if count > 0 then math.floor(across / count + 0.5) else 2
		for step = 0, 200 do
			for _, x in if step == 0 then { near } else { near - step, near + step } do
				if x >= 1 and not taken[`{x} {row}`] then
					at[skill.id] = { x, row }
					taken[`{x} {row}`] = true
					return true
				end
			end
		end
		return true
	end
	for pass = 1, #skills do
		local moved = false
		for _, skill in skills do
			if not at[skill.id] and place(skill, false) then
				moved = true
			end
		end
		if not moved then
			break
		end
	end
	local out, across, down, left, top = {}, 1, 1, math.huge, math.huge
	for _, skill in skills do
		if not at[skill.id] then
			place(skill, true)
		end
		left = math.min(left, at[skill.id][1])
		top = math.min(top, at[skill.id][2])
	end
	for _, skill in skills do
		local x, y = at[skill.id][1] - left + 1, at[skill.id][2] - top + 1
		across, down = math.max(across, x), math.max(down, y)
		table.insert(out, { skill = skill, x = x, y = y })
	end
	return out, across, down
end

return Trees
