-- How big the game's objects are drawn, so the bench stands far enough back
-- from a weapon to show it with its longest parts on.

local common = require("./common")
local game = require("./game")

local sizes = {}

local function wider(box, other, at, scale)
	local out = box or { low = { math.huge, math.huge, math.huge }, high = { -math.huge, -math.huge, -math.huge } }
	for i = 1, 3 do
		out.low[i] = math.min(out.low[i], at[i] + math.min(other.low[i] * scale[i], other.high[i] * scale[i]))
		out.high[i] = math.max(out.high[i], at[i] + math.max(other.low[i] * scale[i], other.high[i] * scale[i]))
	end
	return out
end

--- Measures the game's objects as they will be once `edits` are in: gives a
--- function from an object's id to the box it is drawn in, `{ low, high }` in
--- metres from where it is held, or nil for one that draws nothing. A model
--- says how big it is but not where its middle is, so it is taken to reach as
--- far each way.
function sizes.after(edits)
	local models, worn = {}, {}
	for id, asset in game.main().assets or {} do
		models[id] = type(asset) == "table" and asset.model or nil
	end
	for _, edit in edits do
		if edit.edit == "set_asset" and type(edit.record) == "table" then
			models[edit.asset] = edit.record.model
		elseif edit.edit == "bind_asset" and edit.slot == "model" then
			worn[edit.object] = edit.asset
		end
	end
	local under = {}
	for _, object in game.objects() do
		if object.parent then
			under[object.parent] = under[object.parent] or {}
			table.insert(under[object.parent], object)
		end
	end

	local function box(id: string, depth: number)
		local object = game.object(id)
		local settings = if object then object.settings else {}
		local own
		local model = models[worn[id] or (object and object.bind.model)]
		local size = model and common.three(model.size)
		if size then
			local low = model.lowest or -size[2] / 2
			own = { low = { -size[1] / 2, low, -size[3] / 2 }, high = { size[1] / 2, low + size[2], size[3] / 2 } }
		elseif settings.shape and settings.visible ~= false then
			own = { low = { -0.5, -0.5, -0.5 }, high = { 0.5, 0.5, 0.5 } }
		end
		if depth < 4 then
			for _, child in under[id] or {} do
				local inside = box(child.id, depth + 1)
				if inside then
					own = wider(own, inside, common.three(child.settings.position) or { 0, 0, 0 }, { 1, 1, 1 })
				end
			end
		end
		return own and wider(nil, own, { 0, 0, 0 }, common.three(settings.scale) or { 1, 1, 1 })
	end

	return function(id: string)
		return box(id, 0)
	end
end

return sizes
