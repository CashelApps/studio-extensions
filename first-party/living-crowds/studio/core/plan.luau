-- What somebody asked for, made into a crowd: which kind of place, how
-- big, how many people, when and how they behave. The answer is plain
-- data, which an engine's own adapter writes down in that engine's terms.

local days = require("./days")
local kinds = require("./kinds")
local paths = require("./paths")

local plan = {}

-- A stand or an audience drawn as the line of its front row: it is as wide
-- as the line and faces to one side of it.
local function front_row(points, watched)
	local a, b = points[1], points[#points]
	local middle = { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2 }
	local dx, dz = b[1] - a[1], b[3] - a[3]
	local wide = math.sqrt(dx * dx + dz * dz)
	if wide < 0.5 then
		return middle, nil, nil
	end
	-- They face the left hand of whoever draws it, or the side what they
	-- watch is on.
	local fx, fz = dz / wide, -dx / wide
	if watched and (watched[1] - middle[1]) * fx + (watched[3] - middle[3]) * fz < 0 then
		fx, fz = -fx, -fz
	end
	return middle, math.deg(math.atan2(-fx, -fz)), wide
end

-- The kind an existing crowd fills its place like: of those that go where it
-- does, the one whose people move and stand most as its own do. A packed
-- market holds more people than a packed square its size, and a park fewer.
local function like(crowd)
	local nearest, least = nil, math.huge
	for _, kind in ipairs(kinds.LIST) do
		if kind.place == crowd.place then
			local apart = math.abs(kind.pace - crowd.pace) + math.abs(kind.together - crowd.together)
			if kind.standing then
				apart += math.abs(kind.standing - crowd.standing)
			end
			if kind.act and kind.act ~= crowd.act then
				apart += 0.2
			end
			if apart < least then
				nearest, least = kind, apart
			end
		end
	end
	return nearest
end

-- How many people make a crowd there already is as `full` as asked.
function plan.many(crowd, full)
	local kind = table.clone(like(crowd))
	kind.seat, kind.row = crowd.seat, crowd.row
	return kinds.people(kind, full, crowd.size, paths.length(crowd.points, crowd.round), crowd.width)
end

-- The way from one place to another as degrees turned left from -z.
function plan.towards(from, to)
	local dx, dz = to[1] - from[1], to[3] - from[3]
	if dx * dx + dz * dz < 1e-6 then
		return 0
	end
	return math.deg(math.atan2(-dx, -dz))
end

-- Makes a crowd of what `ask` says:
--   kind       one of kinds.LIST, by id
--   full       quiet, usual, busy or packed; `people` is used instead when given
--   at, turn   where its middle (a stand's front row) is and which way it faces
--   size       across, up and back in metres
--   path       points of a route, or a drawn line round or along the place
--   width, round, day, from, to, name, noise, watched
-- Answers the crowd, or nil and what is missing in words.
function plan.make(ask)
	local kind = kinds.of(ask.kind)
	if kind == nil then
		return nil, "There is no kind of crowd called " .. tostring(ask.kind) .. ". Use one of " .. table.concat(kinds.names(), ", ") .. "."
	end
	local made = {
		kind = kind.id,
		name = ask.name or kind.label,
		place = kind.place,
		at = ask.at,
		turn = ask.turn or 0,
		size = if ask.size then table.clone(ask.size) elseif kind.size then table.clone(kind.size) else nil,
		pace = kind.pace,
		together = kind.together,
		standing = kind.standing,
		act = kind.act,
		seat = kind.seat,
		row = kind.row,
		loose = kind.loose,
		noise = ask.noise or kind.noise,
		hours = days.of(ask.day or kind.day, ask.from, ask.to) or {},
	}
	local drawn = ask.path
	local long = 0
	if kind.place == "route" then
		if drawn == nil or #drawn < 2 then
			return nil, "A " .. string.lower(kind.label) .. " needs a line to follow: draw it, or give `path` 2 points or more."
		end
		local closes
		made.points, closes = paths.route(drawn)
		if ask.round == nil then
			made.round = kind.round or closes
		else
			made.round = ask.round
		end
		made.width = ask.width or kind.width
		made.at = paths.box(made.points)
		made.turn = 0
		long = paths.length(made.points, made.round)
		if long < 2 then
			return nil, "The line is too short to walk. Draw one of a few metres or more."
		end
		made.size = nil
	elseif drawn and #drawn >= 2 then
		if kind.place == "stand" then
			local at, turn, wide = front_row(drawn, ask.watched)
			made.at = at
			if turn then
				made.turn = if ask.turn then ask.turn else turn
				made.size[1] = if ask.size then ask.size[1] else math.clamp(wide, 0.6, 500)
			end
		else
			local middle, across = paths.box(drawn)
			made.at = middle
			made.turn = 0
			-- A line round a place says how big it is; one across it only
			-- says where. Streets are everywhere unless a part is drawn.
			local least = if kind.place == "streets" then 10 else 3
			if not ask.size and across[1] > least and across[2] > least then
				made.size = { across[1], 0, across[2] }
			end
		end
	end
	if made.at == nil then
		if kind.place ~= "streets" then
			return nil, "Say where it goes: draw it, or give `at` as [x, y, z]."
		end
		made.at = { 0, 0, 0 }
	end
	if kind.place == "stand" and ask.watched and ask.turn == nil and not (drawn and #drawn >= 2) then
		made.turn = plan.towards(made.at, ask.watched)
	end
	made.people = ask.people or kinds.people(kind, ask.full, made.size, long, made.width)
	made.people = math.clamp(math.floor(made.people + 0.5), 0, 20000)
	made.long = long
	return made
end

return plan
