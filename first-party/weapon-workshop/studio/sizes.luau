-- How big the game's objects are drawn, so the bench stands far enough back
-- from a weapon to show it with its longest parts on.

local game = require("./game")
local util = require("./util")

local sizes = {}

local function wider(box, other, at, scale)
	local out = box or { low = { math.huge, math.huge, math.huge }, high = { -math.huge, -math.huge, -math.huge } }
	for i = 1, 3 do
		out.low[i] = math.min(out.low[i], at[i] + math.min(other.low[i] * scale[i], other.high[i] * scale[i]))
		out.high[i] = math.max(out.high[i], at[i] + math.max(other.low[i] * scale[i], other.high[i] * scale[i]))
	end
	return out
end

--- Measures the game's objects as they will be once `edits` are in, after what
--- this run has already changed: gives a function from an object's id to the box
--- it is drawn in, `{ low, high }` in metres from where it is held, or nil for
--- one that draws nothing. A model says how big it is but not where its middle
--- is, so it is taken to reach as far each way.
function sizes.after(edits)
	local models = {}
	for id, asset in game.main().assets or {} do
		models[id] = type(asset) == "table" and asset.model or nil
	end
	local objects, under = {}, {}
	local function add(id: string, parent: string?, settings, model: string?)
		objects[id] = { settings = settings, model = model }
		if parent then
			under[parent] = under[parent] or {}
			table.insert(under[parent], id)
		end
	end
	for _, object in game.objects() do
		add(object.id, object.parent, object.settings, object.bind.model)
	end
	for _, list in { game.changes, edits } do
		for _, edit in list do
			local object = objects[edit.object]
			if edit.edit == "set_asset" and type(edit.record) == "table" then
				models[edit.asset] = edit.record.model
			elseif edit.edit == "create_object" then
				add(edit.object, edit.parent and edit.parent.object, {})
			elseif edit.edit == "bind_asset" and edit.slot == "model" and object then
				object.model = edit.asset
			elseif edit.edit == "set_setting" and edit.target and objects[edit.target.object] then
				object = objects[edit.target.object]
				object.settings = table.clone(object.settings)
				object.settings[edit.target.key] = edit.value
			end
		end
	end

	local function box(id: string, depth: number)
		local object = objects[id]
		if not object then
			return nil
		end
		local settings, own = object.settings, nil
		local model = models[object.model]
		local size = model and util.three(model.size)
		if size then
			local low = model.lowest or -size[2] / 2
			own = { low = { -size[1] / 2, low, -size[3] / 2 }, high = { size[1] / 2, low + size[2], size[3] / 2 } }
		elseif settings.shape and settings.visible ~= false then
			own = { low = { -0.5, -0.5, -0.5 }, high = { 0.5, 0.5, 0.5 } }
		end
		if depth < 4 then
			for _, child in under[id] or {} do
				local inside = box(child, depth + 1)
				if inside then
					own = wider(own, inside, util.three(objects[child].settings.position) or { 0, 0, 0 }, { 1, 1, 1 })
				end
			end
		end
		return own and wider(nil, own, { 0, 0, 0 }, util.three(settings.scale) or { 1, 1, 1 })
	end

	return function(id: string)
		return box(id, 0)
	end
end

return sizes
