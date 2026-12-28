-- The list_camera_shots tool: every camera shot in the game, with what it
-- follows, how it sits, its priority and whether it starts on, shown in
-- the popup's Shots table (its count beside the page's name) and given to
-- the assistant. It changes nothing.

local kit = require("./shared")

local function shown(v, fallback)
	if v == nil or v == "" then
		return fallback
	end
	return tostring(v)
end

function run(input)
	if not kit.has_parts() then
		kit.show({ shots = {}, shot_count = 0 })
		return kit.NO_PARTS
	end
	local rows = {}
	local lines = {}
	for _, s in kit.shots() do
		local v = s.settings
		local row = {
			id = s.id,
			name = s.name,
			follow = shown(v.follow, "follow"),
			targets = shown(v.targets, "-"),
			priority = v.priority or 10,
			player = v.player or 0,
			zone = shown(v.zone, "-"),
			on = s.on,
			starts = if s.on then "On" else "Off",
		}
		table.insert(rows, row)
	end
	table.sort(rows, function(a, b)
		if a.priority ~= b.priority then
			return a.priority > b.priority
		end
		return a.id < b.id
	end)
	-- The assistant and the popup must read shots in the same order.
	local shown_rows = {}
	for i, row in rows do
		if i <= 64 then
			table.insert(shown_rows, row)
		end
		local words = row.id .. " (" .. row.follow .. ", following " .. row.targets .. ", priority " .. row.priority
		if row.zone ~= "-" then
			words ..= ", inside " .. row.zone
		end
		if row.player ~= 0 then
			words ..= ", player " .. row.player .. " only"
		end
		if not row.on then
			words ..= ", starts off"
		end
		table.insert(lines, words .. ")")
	end
	kit.show({ shots = shown_rows, shot_count = math.min(#rows, 9999) })
	local directors = kit.carrying(kit.DIRECTOR)
	local says
	if #rows == 0 then
		says = "The game has no camera shots yet: add one with add_camera_shot."
	else
		says = #rows .. " camera shot" .. (#rows == 1 and "" or "s") .. ": " .. table.concat(lines, "; ") .. "."
	end
	if #directors == 0 and #rows > 0 then
		says ..= " No object carries the camera director, so none of them shows yet."
	elseif directors[1] then
		says ..= " The director rides on " .. directors[1].id .. "."
	end
	return says
end
