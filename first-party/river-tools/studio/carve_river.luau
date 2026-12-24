-- Carve river: cuts a river's bed into a terrain along a path from its
-- spring to its mouth, which the game fills with flowing water as it
-- starts; paints its shores; and sets how fast it runs and how its water
-- looks. The path comes from the caller, from what the person drew on the
-- preview or with the River brush in the game window, from one of the
-- rivers Where rivers would run finds, or, with none of them, from the
-- terrain's highest ground down to its lowest edge. Everything is
-- one change, which one Undo takes back. While the person drags the brush,
-- the Studio runs it as a try-out and it answers only drawings. In a 2D
-- game the river is laid in a tile map instead, with the game's own tiles.

local river = require("./shared/river")
local tiles = require("./shared/tiles")

function run(input)
	if tiles.flat() then
		return tiles.carve(input)
	end
	local args = input.arguments or {}
	local set = river.settings(input)
	if args.pointer and args.pointer.preview then
		-- The River brush while the person drags in the game window: show
		-- the river's line, its banks and which way it runs, and change
		-- nothing.
		return { drawings = river.preview_drawings(args.pointer, set) }
	end
	local terrain = river.terrain(input)

	local path = args.path
	local how = "along the path given"
	if args.river ~= nil then
		if path ~= nil then
			error("Give `path` or `river`, not both.", 0)
		end
		local rivers = river.courses(terrain)
		local found = rivers[args.river]
		if #rivers == 0 then
			error("No river would run on " .. terrain.id .. ": its ground is too flat for rain to gather, so there is no river " .. tostring(args.river) .. " to carve. Shape hills first, or give a `path`.", 0)
		end
		if not found then
			error(string.format("Only %d %s would run on %s, so there is no river %s to carve. Where rivers would run shows them.", #rivers, if #rivers == 1 then "river" else "rivers", terrain.id, tostring(args.river)), 0)
		end
		path = found.path
		how = string.format("where the land's rain runs, from %s to %s", river.place(path[1]), river.place(path[#path]))
	end
	if path == nil then
		path = river.drawn(args.pointer, terrain, math.max(2, set.width / 2))
		how = "along the line drawn"
	end
	if path == nil then
		if args.pointer then
			-- On the preview before anything is drawn: show the land as it
			-- is and say what to do.
			return {
				says = "Drag over the ground from where the river rises to where it ends, and the preview shows the river.",
				terrain = terrain.id,
			}
		end
		local high, low
		path, high, low = river.way_down(terrain)
		how = string.format("from the high ground at %s (%.0f m) down to the edge at %s (%.0f m)", river.place(path[1]), high, river.place(path[#path]), low)
	end
	river.check_path(path)

	local strokes = {
		{
			stroke = "river",
			path = path,
			width = set.width,
			mouth_width = set.mouth_width,
			depth = set.depth,
			banks = set.banks,
			follow_valleys = set.follow_valleys,
		},
	}
	if set.shore ~= "none" and set.shore_width > 0 then
		table.insert(strokes, {
			stroke = "paint",
			path = path,
			radius = math.max(set.width, set.mouth_width) / 2 + set.shore_width + 8,
			material = set.shore,
			near_water = set.shore_width,
			edge = math.min(8, set.shore_width / 2 + 0.5),
		})
	end

	local sculpted = studio.sculpt_terrain({
		terrain = terrain.id,
		reason = "River Tools carves a river",
		strokes = strokes,
	})
	local carved = sculpted.strokes and sculpted.strokes[1]
	if not carved or carved.status ~= "applied" then
		local reason = sculpted.stopped
		if type(reason) ~= "string" or reason == "" then
			reason = "Check that the path crosses the terrain and try a different depth."
		end
		-- No bed means no water edits, foam import or replacement of
		-- the last successfully carved path.
		error("The river bed didn't change. " .. reason, 0)
	end

	local edits = {
		{
			edit = "set_setting",
			target = { on = "object", object = terrain.id, key = "flow_speed" },
			value = { number = set.flow_speed },
		},
	}
	local foam_id
	if set.foam then
		if args.take_foam ~= false and type(studio.take_own_parts) == "function" then
			local parts = studio.take_own_parts({ parts = { "foam" } })
			foam_id = parts.ids and parts.ids.foam
		end
		-- A try-out and older Studio tools v3 can use foam already taken.
		if not foam_id and river.has_foam() then
			foam_id = river.FOAM_SHADER
		end
	end
	local foam = foam_id ~= nil
	if foam then
		table.insert(edits, {
			edit = "set_setting",
			target = { on = "object", object = terrain.id, key = "water_shader" },
			value = { text = foam_id },
		})
	end
	studio.apply_game_edits({ edits = edits })
	-- The way the water found, with how high its ground was before the
	-- carve (what a run reads is the ground as it was), so a check can
	-- tell the river from the land it was cut into.
	local course, was = {}, {}
	local ground = river.heights(terrain, carved.course or path)
	for i, point in ipairs(carved.course or path) do
		if ground[i] then
			table.insert(course, point)
			table.insert(was, ground[i])
		end
	end
	studio.write_store({
		key = "last_river",
		value = {
			terrain = terrain.id,
			path = path,
			course = course,
			was = was,
			half = { terrain.half_x, terrain.half_z },
			tall = terrain.tall,
			width = set.width,
			depth = set.depth,
		},
	})

	local words = string.format(
		"Carved a river %s, %.1f to %.1f m wide and %.1f m deep, running at %.1f m/s",
		how,
		set.width,
		set.mouth_width,
		set.depth,
		set.flow_speed
	)
	local shores = sculpted.strokes and sculpted.strokes[2] or {}
	local painted = set.shore ~= "none" and set.shore_width > 0 and shores.status == "applied"
	if painted then
		words = words .. string.format(", with %s shores %.0f m wide", string.lower(set.shore), set.shore_width)
	end
	words = words .. "."
	if sculpted.stopped and sculpted.stopped ~= "" then
		words = words .. " " .. sculpted.stopped
	end
	for _, warning in ipairs(carved.warnings or {}) do
		words = words .. " " .. warning
	end
	if carved.falls and #carved.falls > 0 then
		words = words .. " It falls in " .. #carved.falls .. " place" .. (#carved.falls == 1 and "" or "s") .. "."
	end
	if foam then
		words = words .. " Its water foams where it is fast or shallow."
	elseif set.foam then
		words = words .. " Take River Tools' parts into the game, then carve again, to give its water foam."
	end
	return {
		says = words,
		terrain = terrain.id,
		path = path,
		course = course,
		drawings = if args.arrows then river.flow_drawings(terrain, course, set.width) else nil,
		foam = foam,
		shores = painted,
		stopped = sculpted.stopped,
		warnings = carved.warnings,
		falls = carved.falls,
	}
end
