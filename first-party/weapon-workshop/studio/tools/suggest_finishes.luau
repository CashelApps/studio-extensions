-- Adds a few finishes made of colours that go together, none of them already
-- in the kit, for a person to keep, change or take out.

local common = require("../common")
local forms = require("../forms")
local palettes = require("../palettes")
local util = require("../util")

function run(input)
	local arguments = input.arguments or {}
	local kit = util.copy(common.need())
	local count = math.clamp(math.floor(tonumber(arguments.count) or 3), 1, 10)
	local seed = tonumber(arguments.seed) or studio.random(0, 9999)
	local ideas = palettes.ideas(kit.finishes, count, seed)
	if #ideas == 0 then
		error("Every colour idea is in the kit already. Make a finish of your own. Nothing changed.", 0)
	end
	local names, first = {}, nil
	for _, idea in ideas do
		local id = common.new_id(kit, "finishes", idea.name)
		first = first or id
		table.insert(names, idea.name)
		table.insert(kit.finishes, {
			id = id,
			number = common.next_number(kit, "finishes"),
			name = idea.name,
			colours = { main = idea.main, second = idea.second, glow = if arguments.lights == true then idea.glow else nil },
		})
	end
	local says = common.save(kit, { reason = `Add {util.count(#ideas, "finish", "finishes")}` })
	return common.tell(
		arguments,
		"finishes",
		common.say(`Added {util.join(names)}.`, says),
		forms.finish(kit, first)
	)
end
