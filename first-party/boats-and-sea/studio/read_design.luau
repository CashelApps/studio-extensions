-- What the Dockyard's Design page shows of the boat on it, worked out from
-- the panel's sliders or a design in words. It reads and changes nothing.

local kit = require("./shared")
local Dock = require("./dock")
local Hulls = require("game/hulls")

function run(input)
	local args = input.arguments
	local d = kit.design(args, Dock)
	local k = Dock.know(d)
	local words = Hulls.write(d)
	local figures = Dock.figures(k)
	local verdicts = Dock.verdicts(k)
	local solid = kit.space() == "3d"
	local wet = #kit.waters() > 0
	local standing = false
	if solid and args.boat and args.boat ~= "" then
		for _, boat in kit.boats() do
			standing = standing or boat.id == args.boat or boat.name == args.boat
		end
	end
	local told = {}
	for _, v in verdicts do
		table.insert(told, `{v.words}: {v.why}`)
	end
	for _, f in figures do
		table.insert(told, `{f.label} {f.value}.`)
	end
	return {
		says = `{Dock.title(d)}. {table.concat(told, " ")}`,
		title = Dock.title(d),
		about = Hulls.KINDS[d.kind].about,
		words = words,
		sizes = Dock.sizes(d),
		verdicts = verdicts,
		figures = figures,
		side = Dock.side(k),
		sails = d.rig ~= "none",
		engine = d.motor ~= "none",
		divided = d.holds > 1,
		planes = Hulls.SHAPES[d.shape].planes == true,
		standing = standing,
		fresh = not standing,
		ready = solid and wet and kit.has_parts(),
		waits = solid and wet and not kit.has_parts(),
		dry = solid and not wet,
		flat = not solid,
	}
end
