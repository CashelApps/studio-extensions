-- Check river: reads the ground along a river's path, from its spring to
-- its mouth, and says where the water would have to run uphill, where it
-- drops steeply enough to fall, and how far it runs. The path is the one
-- given, the one drawn on the preview, or the river this plugin last
-- carved. Asked with `profile`, it also answers the ground's height all
-- along it, which the popup's Shape page draws. In a 2D game it reads the
-- tile map instead, and says where the river is dry, blocked, hidden, off
-- the map or spilling. It changes nothing.

local river = require("./shared/river")
local tiles = require("./shared/tiles")

-- A drop steeper than this, metres down for each metre along, is a fall.
local FALL = 0.6

-- How far along the river each of its points is, in metres, and the same
-- with the ground's height there, both to the centimetre.
local function profile_of(points, heights)
	local profile, far = {}, {}
	local run = 0
	for i = 1, #points do
		if i > 1 then
			run = run + river.apart(points[i - 1], points[i])
		end
		far[i] = math.floor(run * 100 + 0.5) / 100
		profile[i] = { far[i], math.floor(heights[i] * 100 + 0.5) / 100 }
	end
	return profile, far
end

function run(input)
	local args = input.arguments or {}
	if tiles.flat() then
		local checked = tiles.check(input)
		river.show_check("tiles", checked.status, checked.title, checked.more, checked.answer.findings)
		return checked.answer
	end
	local terrain = river.terrain(input)
	local path = args.path
	local from = "the path given"
	if path == nil then
		path = river.drawn(args.pointer, terrain, 2)
		from = "the line drawn"
	end
	if path == nil then
		local last = studio.read_store({ key = "last_river" })
		if type(last) == "table" and last.terrain == terrain.id then
			-- The way it found, which winds off the line it was given.
			path = river.last_course(terrain, last)
			from = "the river last carved"
		end
	end
	if path == nil then
		local says = "Give a path, draw one on the preview, or carve a river first: there is no river to check yet."
		river.show_check("river", "info", "No river to check yet", "Draw one on the preview, or carve a river first.", {})
		return { says = says, findings = {} }
	end

	river.check_path(path)
	local total = river.length(path)
	local step = math.max(2, total / 120)
	-- Only the points on the terrain are checked: one off its edge has no
	-- ground to run over.
	local all = river.along(path, step)
	local read = river.heights(terrain, all, true)
	local points, heights = {}, {}
	for i = 1, #all do
		if read[i] then
			table.insert(points, all[i])
			table.insert(heights, read[i])
		end
	end
	local off = #all - #points
	if #points < 2 then
		local says = "The river's path lies off " .. terrain.id .. ": give one over the terrain's ground, in metres from its middle."
		river.show_check("river", "warning", "The river lies off the ground", says, {})
		return { says = says, findings = {} }
	end
	if off > 0 then
		-- Comparing the samples either side of a gap invents a slope
		-- between unrelated stretches and can report a false waterfall.
		local says = string.format("Couldn't check the whole river. %d of %d sampled points lie off the terrain or have no height. Move the line inside the terrain and check again.", off, #all)
		river.show_check("river", "warning", "Part of the path couldn't be checked", says, {})
		return { says = says, findings = {}, length = total }
	end

	local profile, far = profile_of(points, heights)
	local findings = {}
	for _, climb in ipairs(river.climbs(heights)) do
		local start = points[climb.from]
		local message
		if climb.to then
			message = string.format("It would run %.1f m uphill from %s to %s: move the path round the high ground, or let the carve cut through it.", climb.rise, river.place(start), river.place(points[climb.to]))
		else
			message = string.format("It would end %.1f m uphill of where the ground was lowest, from %s: end it lower, at a lake, the sea or the terrain's edge.", climb.rise, river.place(start))
		end
		table.insert(findings, { rule = "runs_uphill", message = message, at = start, along = far[climb.from] })
	end
	for i = 2, #heights do
		local apart = math.max(0.01, river.apart(points[i - 1], points[i]))
		local drop = heights[i - 1] - heights[i]
		if drop / apart > FALL then
			table.insert(findings, {
				rule = "falls",
				message = string.format("It drops %.1f m in %.0f m at %s, steep enough to fall: the carve makes a waterfall there.", drop, apart, river.place(points[i])),
				at = points[i],
				along = far[i],
			})
		end
	end
	-- The spring's end first, a climb before a fall at the same place.
	table.sort(findings, function(a, b)
		if a.along ~= b.along then
			return a.along < b.along
		end
		return a.rule > b.rule
	end)

	local spring, mouth = heights[1], heights[#heights]
	local words = string.format("Checked %s: %.0f m long, from %.1f m at its spring to %.1f m at its mouth.", from, total, spring, mouth)
	local summary = words
	if #findings == 0 then
		words = words .. " It runs downhill all the way."
	else
		for i, finding in ipairs(findings) do
			if i > 4 then
				words = words .. string.format(" And %d more.", #findings - 4)
				break
			end
			words = words .. " " .. finding.message
		end
	end
	local title = "It runs downhill all the way"
	if #findings > 0 then
		title = string.format("%d %s to look at", #findings, if #findings == 1 then "place" else "places")
	end
	river.show_check("river", if #findings == 0 then "success" else "warning", title, summary, findings)
	return {
		says = words,
		summary = title .. ". " .. summary,
		findings = findings,
		path = path,
		profile = if args.profile then profile else nil,
		length = total,
		spring = spring,
		mouth = mouth,
	}
end
