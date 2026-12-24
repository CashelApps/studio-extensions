-- After each change the assistant makes to the game: does the river this
-- plugin carved last still run? A road laid across it with no culvert, or
-- ground raised in its bed, leaves its water climbing, so it says where. A
-- river taken back with Undo has nothing to check. In a 2D game it says
-- where the river's tiles were painted over. It changes nothing.

local river = require("./shared/river")
local tiles = require("./shared/tiles")

-- The most places it names, as many as a check may.
local MOST = 8

-- A river longer than this, metres, is looked at only where its course
-- was kept: between those points it bends too far off a straight line.
local CLOSE = 1200

-- `course` with points between, close enough to meet a road's bank or a
-- narrow ridge across it.
local function between(course)
	local length = river.length(course)
	if length > CLOSE then
		return course
	end
	return river.along(course, math.max(2, length / 120))
end

-- The lowest of `heights` along `at` and of the ground `aside` metres to
-- the left and right of each point.
local function lowest_across(terrain, at, heights, aside)
	local sides = {}
	for i = 1, #at do
		local a, b = at[math.max(1, i - 1)], at[math.min(#at, i + 1)]
		local apart = math.max(0.01, river.apart(a, b))
		local x, z = -(b[2] - a[2]) / apart * aside, (b[1] - a[1]) / apart * aside
		table.insert(sides, { at[i][1] + x, at[i][2] + z })
		table.insert(sides, { at[i][1] - x, at[i][2] - z })
	end
	local read = river.heights(terrain, sides, true)
	local lowest = {}
	for i, height in ipairs(heights) do
		lowest[i] = math.min(height, read[2 * i - 1] or height, read[2 * i] or height)
	end
	return lowest
end

function run()
	if tiles.flat() then
		return { findings = tiles.still_runs() }
	end
	local none = { findings = {} }
	local last = studio.read_store({ key = "last_river" })
	if type(last) ~= "table" or type(last.course) ~= "table" or type(last.was) ~= "table" then
		return none
	end
	local terrain
	for _, one in ipairs(river.terrains()) do
		if one.id == last.terrain then
			terrain = one
		end
	end
	if not terrain then
		return none
	end

	local course = river.last_course(terrain, last)
	local taller = terrain.tall / last.tall
	local depth = last.depth * taller
	-- The store outlives an Undo: with its bed gone from most of the way,
	-- the river is gone too.
	local there, cut = 0, 0
	for i, height in pairs(river.heights(terrain, course, true)) do
		there = there + 1
		if height < last.was[i] * taller - depth / 2 then
			cut = cut + 1
		end
	end
	if there < 2 or cut < there / 3 then
		return none
	end

	-- The river fills its bed to four fifths of its depth, so ground no
	-- higher than that above the bed leaves it running over the top.
	local least = math.max(river.RISE, depth * 0.8)
	local at, heights = {}, {}
	local all = between(course)
	local read = river.heights(terrain, all, true)
	for i, point in ipairs(all) do
		if read[i] then
			table.insert(at, point)
			table.insert(heights, read[i])
		end
	end
	if #at < 2 then
		return none
	end
	local climbs = river.climbs(heights, least)
	if #climbs == 0 then
		return none
	end
	-- Something is in the way on the middle line. Water takes the lowest
	-- way across its bed, so only what blocks its whole width stops it.
	heights = lowest_across(terrain, at, heights, last.width / 3)
	climbs = river.climbs(heights, least)

	local findings = {}
	for i, climb in ipairs(climbs) do
		if i > MOST then
			break
		end
		local from = river.place(at[climb.from])
		local place = if climb.to then "from " .. from .. " to " .. river.place(at[climb.to]) else "from " .. from .. " to its end"
		table.insert(findings, {
			rule = "river_runs_uphill",
			cause = string.format("The river carved in %s now climbs %.1f m %s, so its water stops there.", terrain.id, climb.rise, place),
			suggestion = "Undo what raised the ground across the river, give a road over it a culvert or a bridge, or carve the river again round it.",
		})
	end
	return { findings = findings }
end
