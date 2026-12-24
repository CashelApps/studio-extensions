-- The show-reach tool: lays the reach map over the world itself, as thin
-- coloured plates in one object. The popup's stage shows it as a try-out;
-- kept, it is a guide to build by, and deleting that object takes it away.
local kit = require("./shared")
local build = require("./build")
local world = require("./world")

local COLOURS = { "#8a94a6ff", "#38c172ff", "#f6b73cff", "#3b9bffff", "#9b6bffff", "#22c7d6ff", "#ff9d2eff", "#f0483eff" }
local NAMES = { "Walk", "Jump", "Vault or climb", "Slide and jump", "Wall run", "Zipline or rail", "Rope", "Out of reach" }

function run(input)
	local args = input.arguments or {}
	local map = world.map(input)
	local s, cell = map.me.tall / 1.8, map.ask.cell
	studio.take_own_parts({})
	local edits, id = {}, kit.new_id("parkour-reach")
	table.insert(edits, { edit = "create_object", object = id, name = "Where it can go", parent = { scene = map.scene } })
	table.insert(edits, kit.set(id, "shape", { text = "none" }))
	table.insert(edits, kit.set(id, "body", { text = "none" }))
	local function foot(c)
		local best
		for _, a in map.columns[c] do
			if not best or map.y[a] > map.y[best] then
				best = a
			end
		end
		return best
	end
	local plates = map:plates(foot, 0.2 * s)
	-- The biggest first, for as many as a game is quick to show.
	table.sort(plates, function(one, other)
		local a, b = one.across * one.down, other.across * other.down
		return if a ~= b then a > b elseif one.j ~= other.j then one.j < other.j else one.i < other.i
	end)
	local shown, area = 0, 0
	for _, plate in plates do
		local way = plate.place.way or 8
		if shown < 420 and (way > 1 or args.walk ~= false) then
			shown += 1
			area += plate.across * plate.down
			local plate_id = `{id}-{shown}`
			local gap = 0.06 * s
			build.shape(edits, { object = id }, plate_id, NAMES[way], "box", {
				map.ask.x0 + (plate.i + plate.across / 2) * cell,
				plate.y + 0.05 * s,
				map.ask.z0 + (plate.j + plate.down / 2) * cell,
			}, { plate.across * cell - gap, 0.03 * s, plate.down * cell - gap }, COLOURS[way], {
				body = "none",
				set = { glow_colour = { colour = COLOURS[way] }, glow_strength = { number = if way == 1 then 0.12 else 0.45 } },
			})
		end
	end
	studio.apply_game_edits({ edits = edits, reason = `Show where {map.object.name} can go` })
	return {
		object = id, plates = shown,
		says = `Laid {shown} coloured plates over the world in {id}: grey it walks to, green takes a jump, yellow a vault or a climb, purple a wall run, blue a slide, a zipline or a rail, orange a rope, and red is out of reach. Delete {id} to take them away.`,
	}
end
