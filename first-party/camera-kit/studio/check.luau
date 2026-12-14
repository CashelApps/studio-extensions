-- The check_cameras tool: reads the game's camera shots and director and
-- says what would keep a shot from showing as meant, each finding with a
-- stable rule, its cause and the fix. It changes nothing.

local kit = require("./shared")

local function finding(list, rule, object, cause, suggestion)
	table.insert(list, { rule = rule, object = object, cause = cause, suggestion = suggestion })
end

-- A table cell holds at most 400 characters; a banner's words 300.
local function clip(words: string, most: number?): string
	local limit = most or 400
	local cut = utf8.offset(words, limit + 1)
	if cut == nil or cut > #words then
		return words
	end
	return string.sub(words, 1, cut - 1)
end

local function needs_targets(v)
	local follow = v.follow or "follow"
	local look = v.look or "targets"
	return not ((follow == "stay" or follow == "rail") and look == "own")
end

function run(input)
	if not kit.has_parts() then
		local findings = {}
		finding(findings, "parts_not_taken", nil, kit.NO_PARTS, "Take the Camera Kit's game parts into the game.")
		kit.show({
			problems = {},
			problem_count = 0,
			check_status = "error",
			check_title = "Take the Camera Kit's game parts first",
			check_more = kit.NO_PARTS,
		})
		return kit.NO_PARTS
	end
	local flat = kit.space() ~= "3d"
	local shots = kit.shots()
	local directors = kit.carrying(kit.DIRECTOR)
	local findings = {}

	if #shots > 0 and #directors == 0 then
		finding(
			findings,
			"no_director",
			nil,
			"The game has camera shots but no object carries the camera director, so none of them shows.",
			"Attach cashel.camera_kit.director to the game's camera object (add_camera_shot does it for you)."
		)
	end
	if #directors > 1 then
		local ids = {}
		for _, d in directors do
			table.insert(ids, d.id)
		end
		finding(
			findings,
			"many_directors",
			directors[2].id,
			"The game has " .. #directors .. " camera directors (" .. table.concat(ids, ", ") .. "); only the first in play acts.",
			"Keep one director, on the game's camera object."
		)
	end

	-- In 2D the director moves its own object, which must be the one the
	-- view follows, and nothing else may move it.
	if flat and directors[1] then
		local d = directors[1]
		local object = kit.object(d)
		if object and object.camera ~= true then
			finding(
				findings,
				"director_not_on_camera",
				d.id,
				d.id .. " carries the director but isn't the camera's object, so the view never follows what the director does.",
				"Turn on 'The camera follows it' (camera) on " .. d.id .. ", or move the director to the object that has it."
			)
		end
		if object and kit.behaviour(object, "camera") then
			finding(
				findings,
				"two_movers",
				d.id,
				d.id .. " carries both the director and the built-in 2D camera behaviour, which fight over where it is.",
				"Detach the camera behaviour from " .. d.id .. ", and set a follow shot for the players instead."
			)
		end
	end

	-- Every id the shots name, checked once.
	local exists = {}
	local function known(id)
		if exists[id] == nil then
			exists[id] = false
			for _, line in kit.lines({ name = id }) do
				if kit.line(line).id == id then
					exists[id] = true
				end
			end
		end
		return exists[id]
	end

	local always = {}
	for _, s in shots do
		local v = s.settings
		local targets = kit.words(v.targets)
		if s.object == nil then
			finding(findings, "unread", s.id, "The shot " .. s.id .. " couldn't be read from its file.", "Read it with read_game_file.")
		elseif #targets == 0 and needs_targets(v) then
			finding(
				findings,
				"no_targets",
				s.id,
				"The shot " .. s.id .. " has no targets, so it never shows: it follows or looks at them.",
				"Set its targets to the ids of what it follows, such as the player."
			)
		else
			local missing = {}
			for _, id in targets do
				if not known(id) then
					table.insert(missing, id)
				end
			end
			if #missing > 0 then
				finding(
					findings,
					"missing_target",
					s.id,
					"The shot " .. s.id .. " follows " .. table.concat(missing, ", ") .. ", which the game doesn't have"
						.. (#missing == #targets and ", so it never shows." or "."),
					"Change its targets to ids the game has."
				)
			end
		end
		if v.follow == "rail" then
			local rail = kit.words(v.rail)
			local missing = {}
			for _, id in rail do
				if not known(id) then
					table.insert(missing, id)
				end
			end
			if not kit.has_span(rail) or #missing > 0 then
				finding(
					findings,
					"short_rail",
					s.id,
					"The rail shot " .. s.id .. " needs at least two different rail objects the game has"
						.. (#missing > 0 and ("; it lacks " .. table.concat(missing, ", ")) or "") .. ".",
					"Set its rail to two or more object ids in order, such as posts along the path."
				)
			end
		end
		if v.zone and v.zone ~= "" and not known(v.zone) then
			finding(
				findings,
				"missing_zone",
				s.id,
				"The shot " .. s.id .. " shows only inside the zone round " .. v.zone .. ", which the game doesn't have, so it never shows.",
				"Set its zone to the id of the room's object, or clear it."
			)
		end
		local near, far = v.min_distance or 6, v.max_distance or 40
		if v.follow == "group" and near > far then
			finding(
				findings,
				"group_distance",
				s.id,
				"The group shot " .. s.id .. " comes no nearer than " .. near .. " m but goes no further than " .. far .. " m.",
				"Make its min_distance smaller than its max_distance."
			)
		end
		if v.limit == true then
			local lo, hi = v.limit_min or { -50, -50, -50 }, v.limit_max or { 50, 50, 50 }
			for i = 1, 3 do
				if lo[i] > hi[i] then
					finding(
						findings,
						"limit_box",
						s.id,
						"The shot " .. s.id .. "'s box has its lowest corner above its highest on axis " .. ({ "x", "y", "z" })[i] .. ".",
						"Swap limit_min and limit_max on that axis."
					)
					break
				end
			end
		end
		if s.on and (v.zone == nil or v.zone == "") then
			-- The director ignores player numbers in 2D and adds each
			-- shot's starting boost before comparing priorities.
			local key = tostring(flat and 0 or v.player or 0) .. ":" .. tostring((v.priority or 10) + s.boost)
			always[key] = always[key] or {}
			table.insert(always[key], s.id)
		end
	end
	for _, ids in always do
		if #ids > 1 then
			table.sort(ids)
			finding(
				findings,
				"tie",
				ids[2],
				"The shots " .. table.concat(ids, ", ") .. " start with the same priority including any boost. They tie until one switches off or its priority changes.",
				"Give them different priorities, a zone each, or turn all but one off until it is needed."
			)
		end
	end

	-- The popup's What to fix table: one row a finding, the first 64 of
	-- them, with its rule kept for the assistant, and a banner over it.
	local rows = {}
	for i, f in findings do
		if i > 64 then
			break
		end
		table.insert(rows, {
			rule = f.rule,
			shot = f.object or "The game",
			cause = clip(f.cause),
			fix = clip(f.suggestion),
		})
	end
	local says
	local shown = #shots .. " shot" .. (#shots == 1 and "" or "s")
		.. (directors[1] and (", shown by the director on " .. directors[1].id) or "") .. "."
	if #findings == 0 then
		says = "The cameras look right: " .. shown
		kit.show({
			problems = rows,
			problem_count = 0,
			check_status = "success",
			check_title = "The cameras look right",
			check_more = clip(shown, 300),
		})
	else
		says = #findings .. " thing" .. (#findings == 1 and "" or "s") .. " to fix: "
		for i, f in findings do
			says ..= (i > 1 and " " or "") .. f.cause
		end
		kit.show({
			problems = rows,
			problem_count = math.min(#findings, 9999),
			check_status = "warning",
			check_title = #findings .. " thing" .. (#findings == 1 and "" or "s") .. " to fix",
			check_more = "Fix them top to bottom, then check again. The assistant can fix them too."
				.. (#findings > 64 and (" The table shows the first 64 of " .. #findings .. ".") or ""),
		})
	end
	return says
end
