-- Races on the water: laying a course to the wind, following each boat
-- round it, and who is ahead. Plain rules in metres and seconds, touching
-- no game, so the Studio's Dockyard, the game's Race behaviour and any
-- other engine can use the same file.
--
-- Places are x and z on the water, headings compass degrees (0 north, -z).

local Course = {}

export type Place = { x: number, z: number }
export type Laid = { marks: { Place }, gate: { Place }, line: Place, heading: number, about: string }

-- The courses there are, each mark given as { across, up }: shares of the
-- course's size to the right of the wind and up into it, from the middle of
-- the start line. The line itself is always the last mark.
local COURSES = {
	upwind = {
		name = "Up and down", about = "Beat up into the wind and run home: the course real dinghies race.",
		marks = { { 0, 1 }, { 0.12, 1 }, { 0, -0.12 } },
	},
	triangle = {
		name = "Triangle", about = "A beat, then two fast reaches with a turn between them.",
		marks = { { 0, 1 }, { -0.6, 0.45 } },
	},
	round = {
		name = "Round", about = "An even ring, fair to motor boats and every wind.",
		marks = { { 0.35, 0.15 }, { 0.5, 0.5 }, { 0.35, 0.85 }, { 0, 1 }, { -0.35, 0.85 }, { -0.5, 0.5 }, { -0.35, 0.15 } },
	},
	slalom = {
		name = "Slalom", about = "Weave through a row of buoys, round the last and home.",
		marks = { { 0.09, 0.2 }, { -0.09, 0.4 }, { 0.09, 0.6 }, { -0.09, 0.8 }, { 0, 1 } },
	},
	out_and_back = {
		name = "Out and back", about = "Across the wind to a far buoy and home again, both ways a reach.",
		marks = { { 0.86, 0.5 } }, start = { 0.86, 0.5 },
	},
}
Course.COURSES = COURSES
Course.NAMES = { "upwind", "triangle", "round", "slalom", "out_and_back" }

-- Lays course `name` from a start line at (x, z), `size` metres from the
-- line to its far mark, for a wind from `from` degrees; `gate` is half the
-- line's width.
function Course.lay(name: string, x: number, z: number, size: number, from: number, gate: number): Laid?
	local course = (COURSES :: any)[name]
	if not course then
		return nil
	end
	local a = math.rad(from)
	local up_x, up_z = math.sin(a), -math.cos(a)
	local right_x, right_z = -up_z, up_x
	local function at(p)
		return { x = x + (right_x * p[1] + up_x * p[2]) * size, z = z + (right_z * p[1] + up_z * p[2]) * size }
	end
	local marks = {}
	for _, p in course.marks do
		table.insert(marks, at(p))
	end
	-- The line lies square across the way to the first mark.
	local toward = at(course.start or { 0, 1 })
	local dx, dz = toward.x - x, toward.z - z
	local long = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
	dx, dz = dx / long, dz / long
	local line = { x = x, z = z }
	table.insert(marks, line)
	return {
		marks = marks,
		gate = { { x = x + dz * gate, z = z - dx * gate }, { x = x - dz * gate, z = z + dx * gate } },
		line = line,
		heading = math.deg(math.atan2(dx, -dz)) % 360,
		about = course.about,
	}
end

-- Which way the boats point as they wait: at the first mark, or, where a
-- boat with sails can't point so near the wind (it blows from `from`, and
-- she sails no closer to it than `closest` degrees), off it on starboard
-- tack, so she draws away as soon as the race is on.
function Course.points(laid: Laid, from: number, closest: number): number
	local off = (from - laid.heading + 180) % 360 - 180
	if closest >= 90 or math.abs(off) > closest + 4 then
		return laid.heading
	end
	return (from - closest - 8) % 360
end

-- Where the `i`th of `count` boats waits behind the line, `long` metres of
-- boat and `beam` across: rows of up to four, the middle ones first.
function Course.grid(laid: Laid, i: number, count: number, long: number, beam: number): Place
	local a = math.rad(laid.heading)
	local ahead_x, ahead_z = math.sin(a), -math.cos(a)
	local wide = math.max(beam * 2.4, beam + 5, long)
	local row = (i - 1) // 4
	local in_row = math.min(count - row * 4, 4)
	local across = ((i - 1) % 4 - (in_row - 1) / 2) * wide
	local back = long * (1.1 + row * 1.7)
	return { x = laid.line.x - ahead_x * back - ahead_z * across, z = laid.line.z - ahead_z * back + ahead_x * across }
end

-- One boat's race: the mark it makes for (from 1), laps done, when its lap
-- began, its best lap (0 for none yet) and when it finished (-1 until then).
export type Racer = { mark: number, lap: number, began: number, best: number, done: number, gap: number, place: number }

function Course.racer(): Racer
	return { mark = 1, lap = 0, began = 0, best = 0, done = -1, gap = 0, place = 0 }
end

-- Moves a racer on, where its boat went from (px, pz) to (x, z) since last
-- time and the race's clock stands at `clock`. Answers "mark", "lap" or
-- "finish" when it rounds one, or else nil. A boat too quick to be seen
-- near a mark still counts by the line it took.
function Course.step(racer: Racer, marks: { Place }, laps: number, reach: number, px: number, pz: number, x: number, z: number, clock: number): string?
	if racer.done >= 0 or #marks == 0 then
		return nil
	end
	-- A mark taken out of the game leaves the ones still there.
	racer.mark = math.min(racer.mark, #marks)
	local m = marks[racer.mark]
	local dx, dz = x - px, z - pz
	local long = dx * dx + dz * dz
	local t = if long > 1e-9 then math.max(0, math.min(1, ((m.x - px) * dx + (m.z - pz) * dz) / long)) else 1
	local near = math.sqrt((px + dx * t - m.x) ^ 2 + (pz + dz * t - m.z) ^ 2)
	racer.gap = math.sqrt((x - m.x) ^ 2 + (z - m.z) ^ 2)
	if near > reach then
		return nil
	end
	racer.mark += 1
	if racer.mark <= #marks then
		m = marks[racer.mark]
		racer.gap = math.sqrt((x - m.x) ^ 2 + (z - m.z) ^ 2)
		return "mark"
	end
	racer.mark = 1
	racer.lap += 1
	local took = clock - racer.began
	racer.best = if racer.best > 0 then math.min(racer.best, took) else took
	racer.began = clock
	racer.gap = math.sqrt((x - marks[1].x) ^ 2 + (z - marks[1].z) ^ 2)
	if laps > 0 and racer.lap >= laps then
		racer.done = clock
		return "finish"
	end
	return "lap"
end

-- Gives every racer its place, 1 for the leader: those home by when they
-- finished, the rest by how far round they are.
function Course.places(racers: { Racer })
	local order = table.clone(racers)
	local first = {}
	for i, r in racers do
		first[r] = i
	end
	table.sort(order, function(a, b)
		if (a.done >= 0) ~= (b.done >= 0) then
			return a.done >= 0
		elseif a.done >= 0 and a.done ~= b.done then
			return a.done < b.done
		elseif a.lap ~= b.lap then
			return a.lap > b.lap
		elseif a.mark ~= b.mark then
			return a.mark > b.mark
		elseif a.gap ~= b.gap then
			return a.gap < b.gap
		end
		return first[a] < first[b]
	end)
	for i, r in order do
		r.place = i
	end
end

return Course
