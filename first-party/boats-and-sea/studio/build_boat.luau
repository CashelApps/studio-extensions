local kit = require("./shared")
local yard = require("./yard")
local Hulls = require("game/hulls")

function run(input)
	local args = input.arguments
	local d = Hulls.read(args.design or "sloop")
	if not d then error("no such design", 0) end
	local name = args.name or "Sloop"
	local taken = {}
	for _, line in kit.lines({ name = kit.slug(name) }) do taken[kit.line(line).id] = true end
	local id = kit.free(taken, kit.slug(name))
	local w = yard.writer()
	yard.materials(w)
	yard.car(w, nil)
	local scene = studio.read_game({}).scenes[1].id
	yard.build(w, d, id, name, { scene = scene }, args.at or { 0, 0, 0 }, args.facing or 0, {}, {})
	studio.apply_game_edits({ edits = w.edits, reason = "Build " .. name })
	return "Built " .. name .. " as " .. id .. " with " .. #w.edits .. " edits."
end
