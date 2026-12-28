-- The show-reach tool: lays the reach map over the world itself, as thin
-- coloured plates in one object. The popup's stage shows it as a try-out;
-- kept, it is a guide to build by, and deleting that object takes it away.
local kit = require("./shared")
local build = require("./build")
local world = require("./world")

local min, max = math.min, math.max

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
	local low, high
	for _, plate in plates do
		local way = plate.place.way or world.LEFT
		low, high = min(low or plate.y, plate.y), max(high or plate.y, plate.y)
		if shown < 420 and (way > 1 or args.walk ~= false) then
			shown += 1
			area += plate.across * plate.down
			local plate_id = `{id}-{shown}`
			local gap = 0.06 * s
			build.shape(edits, { object = id }, plate_id, world.WAYS[way].name, "box", {
				map.ask.x0 + (plate.i + plate.across / 2) * cell,
				plate.y + 0.05 * s,
				map.ask.z0 + (plate.j + plate.down / 2) * cell,
			}, { plate.across * cell - gap, 0.03 * s, plate.down * cell - gap }, world.WAYS[way].colour, {
				body = "none",
				set = { glow_colour = { colour = world.WAYS[way].colour }, glow_strength = { number = if way == 1 then 0.12 else 0.45 } },
			})
		end
	end
	studio.apply_game_edits({ edits = edits, reason = `Show where {map.object.name} can go` })

	-- Over them: where it starts, the way into each place, and what is out of
	-- reach by the number the plugin's window lists it by.
	local drawings = {}
	local function over(a, up)
		return { map.x[a], map.y[a] + up * s, map.z[a] }
	end
	table.insert(drawings, { kind = "label", at = over(map.start, 2.3), text = "Starts here", colour = "#ffffffff" })
	for _, place in map.reached do
		local by, way = place.by, place.last or 1
		if by and way > 1 and #drawings < 70 then
			local a, b = over(by.a, 0.35), over(by.b, 0.35)
			-- A hop onto what is beside it says enough by its colour.
			if (a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2 > (1.6 * s) ^ 2 then
				table.insert(drawings, { kind = "arrow", from = a, to = b, colour = world.WAYS[way].colour })
			end
		end
	end
	for i, one in world.misses(map, {}) do
		local near, top = map.missed[i].near, one.to
		if near then
			table.insert(drawings, { kind = "arrow", from = over(near.a, 0.35), to = over(near.b, 0.35), colour = world.WAYS[world.LEFT].colour })
		end
		table.insert(drawings, { kind = "label", at = { top[1], top[2] + 1.1 * s, top[3] }, text = `{one.number}: {one.by}`, colour = "#ff8f86ff" })
	end
	-- Seen whole from above one of its long sides, turned a little so a wall
	-- shows its face as well as its top.
	local a, b = map.ask.x0, map.ask.z0
	local across, down = map.across * cell, map.down * cell
	return {
		object = id, plates = shown, drawings = drawings,
		look = if low then {
			min = { a, low, b }, max = { a + across, high + 2 * s, b + down },
			yaw = if across >= down then 28 else 62, pitch = -36,
		} else nil,
		-- A stage says it to the person who is looking, and a run that keeps it
		-- to whoever has to find it again.
		says = if input.handed and input.handed.trying == true
			then `Every place {map.object.name} can get to, in the colour of the move that gets it there.{if #map.missed > 0 then " Red is just out of reach." else ""}`
			else `Laid {shown} coloured plates over the world in {id}: grey it walks to, green takes a jump, yellow a vault or a climb, purple a wall run, blue a slide, a zipline or a rail, orange a rope, and red is out of reach. Delete {id} to take them away.`,
	}
end
