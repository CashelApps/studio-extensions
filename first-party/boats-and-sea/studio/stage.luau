-- What the Dockyard's stages mark over the live game: arrows, lines, rings
-- and words set on a boat however she lies, and where to look at her from.
-- The Studio's own viewer draws the boat and the sea, and these say on her
-- what the page is about, so nothing here draws a boat of its own.
--
-- It works out places only. Headings are compass degrees, a lean is to
-- starboard and a dive is down by the bow, as everywhere in the plugin.

local Hulls = require("game/hulls")
local Shapes = require("game/shapes")
local Sea = require("game/sea")
local Damage = require("game/damage")
local Course = require("game/course")
local Dock = require("./dock")

local stage = {}

local WHITE, WATER, WEIGHT, GOOD, BAD = "#ffffff", "#5fd0ff", "#ffd166", "#5ee08a", "#ff5a4a"
-- The hull's own lines where the sea hides them.
local BELOW = "#bfe6ff99"

-- A boat of design `d` lying at `{ x, y, z }`: `to` takes a place on her
-- (x to starboard, y up from the middle of her hull, z astern) to the world.
local function lying(at, heading, heel, pitch)
	local yaw, dive, lean = math.rad(-heading), math.rad(-(pitch or 0)), math.rad(-(heel or 0))
	local cy, sy, cx, sx, cz, sz = math.cos(yaw), math.sin(yaw), math.cos(dive), math.sin(dive), math.cos(lean), math.sin(lean)
	return {
		position = at,
		rotation = { -(pitch or 0), -heading, -(heel or 0) },
		to = function(x, y, z)
			x, y = x * cz - y * sz, x * sz + y * cz
			y, z = y * cx - z * sx, y * sx + z * cx
			return { at[1] + x * cy + z * sy, at[2] + y, at[3] - x * sy + z * cy }
		end,
	}
end
stage.lying = lying

local Marks = {}
Marks.__index = Marks

local function marks()
	return setmetatable({ list = {} }, Marks)
end

function Marks:line(from, to, colour)
	table.insert(self.list, { kind = "line", from = from, to = to, colour = colour })
end

function Marks:arrow(from, to, colour)
	table.insert(self.list, { kind = "arrow", from = from, to = to, colour = colour })
end

function Marks:ball(at, radius, colour)
	table.insert(self.list, { kind = "sphere", at = at, radius = radius, colour = colour })
end

function Marks:say(at, text, colour)
	table.insert(self.list, { kind = "label", at = at, text = text, colour = colour })
end

-- A size: a line between two places on the boat with a tick at each end,
-- and its words in the middle.
function Marks:size(boat, a, b, tick, words, colour)
	self:line(boat.to(a[1], a[2], a[3]), boat.to(b[1], b[2], b[3]), colour)
	for _, p in { a, b } do
		self:line(boat.to(p[1] - tick[1], p[2] - tick[2], p[3] - tick[3]), boat.to(p[1] + tick[1], p[2] + tick[2], p[3] + tick[3]), colour)
	end
	self:say(boat.to((a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2), words, colour)
end

-- The part of a line of the hull that lies under the sea, which stands at
-- `level`: `place` takes each of its points to the world.
function Marks:below(line, level, place, colour)
	local before = nil
	for _, p in line do
		local at = place(p)
		if before and math.min(before[2], at[2]) < level then
			local from, to = before, at
			-- Cut where it comes out of the water.
			if math.max(from[2], to[2]) > level then
				local share = (level - from[2]) / (to[2] - from[2])
				local cut = { from[1] + (to[1] - from[1]) * share, level, from[3] + (to[3] - from[3]) * share }
				if from[2] > level then
					from = cut
				else
					to = cut
				end
			end
			self:line(from, to, colour)
		end
		before = at
	end
end

-- The outline of the hull from its side, and its keel, where the sea hides
-- them.
local function hidden(m, d, boat, level)
	local boxes = Hulls.boxes(d)
	local lines = Shapes.blueprint(d, boxes)
	-- Of two hulls, the port one's, which is the near one.
	local across = 0
	if d.shape == "twin" then
		for _, box in boxes do
			if box.hull and box.name ~= "deck" then
				across = math.min(across, box.x)
			end
		end
	end
	local function place(p)
		return boat.to(across, p[2], p[1])
	end
	m:below(lines.side[1], level, place, BELOW)
	if d.keel > 0.02 and d.shape ~= "raft" then
		for i = 2, #lines.side do
			local line = lines.side[i]
			if #line == 4 and line[2][2] < line[1][2] then
				m:below(line, level, place, BELOW)
			end
		end
	end
end

-- How high her house, masts and sails stand over the middle of her hull,
-- and how far astern they reach.
local function reaches(d)
	local high, aft = Hulls.top_height(d), d.length / 2
	for _, mast in Shapes.masts(d) do
		high = math.max(high, d.depth / 2 + mast.high)
	end
	for _, sail in Shapes.blueprint(d, Hulls.boxes(d)).sails do
		for _, p in sail do
			aft, high = math.max(aft, p[1]), math.max(high, p[2])
		end
	end
	return high, aft
end

-- A box round what a stage shows, `long` metres each way from `at`, and the
-- way to look at it: `toward` in compass degrees, `down` below level.
local function look(at, long, low, high, toward, down)
	return {
		min = { at[1] - long, at[2] + low, at[3] - long }, max = { at[1] + long, at[2] + high, at[3] + long },
		yaw = (180 - toward) % 360 - 180, pitch = -down,
	}
end

-- The Design page: her sizes, marked on her as she lies afloat, looked at
-- `toward` a compass heading, best from off her port bow. `level` is the
-- sea's height.
function stage.sizes(k, at, heading, level, toward)
	local d, f = k.d, k.f
	local boat = lying(at, heading)
	local m = marks()
	local line = level - at[2]
	local side = -(d.beam / 2 + math.max(d.beam * 0.35, 0.5))
	local tick = math.max(d.length * 0.018, 0.08)
	hidden(m, d, boat, level)
	m:size(boat, { side, line + 0.05, -d.length / 2 }, { side, line + 0.05, d.length / 2 }, { tick, 0, 0 }, `{Dock.metres(d.length)} long`, WHITE)
	m:size(boat, { -d.beam / 2, line + 0.05, -d.length / 2 - tick * 3 }, { d.beam / 2, line + 0.05, -d.length / 2 - tick * 3 }, { 0, 0, tick }, `{Dock.metres(d.beam)} wide`, WHITE)
	-- How tall she is and how deep she goes, in one line behind all of her.
	local high, aft = reaches(d)
	aft += tick * 4
	if high > d.depth / 2 + 1.5 then
		m:size(boat, { 0, line, aft }, { 0, high, aft }, { 0, 0, tick }, `{Dock.metres(high - line)} tall`, WHITE)
	end
	if f.floats then
		m:line(boat.to(0, line, aft), boat.to(0, line - f.needs, aft), WATER)
		m:line(boat.to(0, line - f.needs, aft - tick), boat.to(0, line - f.needs, aft + tick), WATER)
		m:say(boat.to(0, line - f.needs - math.max(high - line, d.length * 0.5) * 0.06, aft), `Needs {Dock.metres(f.needs)} of water`, WATER)
	end
	local long = math.max(d.length * 0.6, d.beam)
	return m.list, look(at, long, line - math.max(f.needs, 0), high, toward, 9)
end

-- The Sailing page: how far she gets in the same time on every heading, as
-- arrows on the water round her, looked at up the wind from above.
--
-- `polar` is Sails.polar's for the wind she has.
function stage.ways(k, polar, force, from, at, level)
	local d = k.d
	local m = marks()
	local reach = math.max(d.length * 3.2, 12)
	local scale = reach / math.max(polar.top, 0.1)
	local high = level + math.max(d.length * 0.03, 0.25)
	local function out(angle, speed)
		local a = math.rad(from + angle)
		return { at[1] + math.sin(a) * speed * scale, high, at[3] - math.cos(a) * speed * scale }
	end
	local middle = { at[1], high, at[3] }
	-- The line the tips of all the arrows would draw, from the nearest to
	-- the wind that gets her anywhere, round to the same on her other side.
	for side = -1, 1, 2 do
		local before = out(polar.up * side, polar.up_speed)
		for _, p in polar.points do
			if p.angle > polar.up then
				local tip = out(p.angle * side, p.speed)
				m:line(before, tip, "#9fdcff")
				before = tip
			end
		end
	end
	-- Between the two nothing sails.
	local before = out(-polar.up, polar.up_speed)
	for i = 1, 8 do
		local tip = out(polar.up * (i / 4 - 1), polar.up_speed)
		m:line(before, tip, BAD)
		before = tip
	end
	local knots = Sea.knots
	local function way(angle, speed, words, colour)
		for side = -1, 1, 2 do
			if side > 0 or angle < 176 then
				m:arrow(middle, out(angle * side, speed), colour)
			end
		end
		m:say(out(angle + (if angle < 90 then 6 else 0), speed * (if angle < 90 then 1.24 else 1.1)), `{words} {math.floor(knots(speed) * 10 + 0.5) / 10} kn`, colour)
	end
	way(polar.up, polar.up_speed, "Upwind", WEIGHT)
	if math.abs(polar.top_angle - polar.up) > 8 and math.abs(polar.top_angle - polar.down) > 8 then
		way(polar.top_angle, polar.top, "Fastest", WATER)
	end
	way(polar.down, polar.down_speed, "Downwind", GOOD)
	m:say(out(0, polar.up_speed * 0.84), "Too near the wind", BAD)
	m:arrow(out(0, polar.up_speed + polar.top * 0.5), out(0, polar.up_speed + polar.top * 0.08), WHITE)
	m:say(out(0, polar.up_speed + polar.top * 0.6), `Wind, force {math.floor(force + 0.5)}`, WHITE)
	return m.list, look({ at[1], level, at[3] }, reach * 0.92, 0, 2, from, 46)
end

-- How she lies leaned over by `heel` degrees, as the water holds her there.
function stage.leaned(k, x, level, z, heading, heel)
	local a = Hulls.floats(k.d)
	local surface, arm, deep = Hulls.lean(a, heel)
	local up = level - (surface or 0)
	-- She turns about her balance point, which stays over (x, z).
	local s, c, h = math.sin(math.rad(heel)) * a.centre, math.cos(math.rad(heel)) * a.centre, math.rad(heading)
	return lying({ x - math.cos(h) * s, up - c, z - math.sin(h) * s }, heading, heel), arm, up, deep
end

-- The Stability page: her weight and the water's lift as she leans, seen
-- from astern.
function stage.leaning(k, x, level, z, heading, heel)
	local d = k.d
	local boat, arm, up, deep = stage.leaned(k, x, level, z, heading, heel)
	local m = marks()
	local size = math.max(d.beam, (d.depth + d.keel) * 0.9, 1)
	local h = math.rad(heading)
	-- Across the middle of her, where both of them act.
	local function at(across, high)
		return { x + math.cos(h) * across, high, z + math.sin(h) * across }
	end
	for _, ring in Shapes.blueprint(d, Hulls.boxes(d)).end_on do
		local low = math.huge
		for _, p in ring do
			low = math.min(low, p[2])
		end
		if low < d.depth * 0.4 then
			m:below(ring, level, function(p)
				return boat.to(p[1], p[2], 0)
			end, BELOW)
		end
	end
	local long = size * 0.8
	local low = up + deep
	m:ball(at(0, up), size * 0.035, WEIGHT)
	m:arrow(at(0, up), at(0, up - long), WEIGHT)
	m:say(at(0, up - long * 1.12), "Her weight", WEIGHT)
	m:ball(at(arm, low), size * 0.035, WATER)
	m:arrow(at(arm, low), at(arm, low + long), WATER)
	m:say(at(arm, low + long * 1.12), "The water lifts", WATER)
	if math.abs(arm) > size * 0.02 then
		local rights = arm * heel > 0
		local over = up + long * 0.3
		m:line(at(0, up), at(0, over), WEIGHT)
		m:arrow(at(arm, over), at(0, over), if rights then GOOD else BAD)
		m:say(at(arm + (if arm > 0 then 1 else -1) * size * 0.3, over), `{Dock.metres(math.abs(arm))} {if rights then "to turn her back" else "to turn her over"}`, if rights then GOOD else BAD)
	end
	return m.list, look({ x, level, z }, size * 0.95, -size, size * 0.95, heading, 5), boat
end

-- The Holes page: where the hole is and how full each hold is, seen from
-- her side. `run` is Dock.flooding's and `frame` its moment.
function stage.holed(k, run, frame, x, level, z, heading)
	local d, ship = k.d, k.ship
	local middle = frame.middle or (d.depth / 2 + d.depth * 0.35)
	local boat = lying({ x, level - middle, z }, heading, 0, frame.pitch)
	local m = marks()
	hidden(m, d, boat, level)
	local top = d.depth / 2 + math.max(d.depth * 0.25, 0.25)
	for i = 1, d.holds do
		local full = math.clamp(frame.holds[i] or 0, 0, 1)
		m:say(boat.to(0, top, Damage.along(ship, i)), `{math.floor(full * 100 + 0.5)}% full`, if full > 0.66 then BAD elseif full > 0.02 then WATER else WHITE)
	end
	if run.area > 0 then
		local at = boat.to(-d.beam * 0.5, run.high, Damage.along(ship, run.hold))
		local size = math.clamp(math.sqrt(run.area / math.pi) * 1.6, d.length * 0.02, d.length * 0.05)
		m:ball(at, size, BAD)
		m:say(boat.to(-d.beam * 0.5, -d.depth * 0.5 - d.keel * 0.4 - size * 2, Damage.along(ship, run.hold)), "The hole", BAD)
	end
	local long = d.length * 0.5
	return m.list, look({ x, level, z }, long, -(d.depth + d.keel), d.depth + math.max(d.depth, 1), heading + 90, 24), boat
end

-- The Weather page: the sea of one moment round a boat `long` metres long
-- at `at`, looked at `toward` a compass heading. `words` say the weather,
-- which comes from `from`.
function stage.weather(at, long, from, words, toward)
	local m = marks()
	local a = math.rad(from)
	local x, z = math.sin(a), -math.cos(a)
	local high = at[2] + long * 0.9
	m:arrow({ at[1] + x * long * 1.5, high, at[3] + z * long * 1.5 }, { at[1] + x * long * 0.7, high, at[3] + z * long * 0.7 }, WATER)
	m:say({ at[1] + x * long * 1.1, high + long * 0.12, at[3] + z * long * 1.1 }, words, WATER)
	return m.list, look(at, long * 0.9, -long * 0.2, long * 0.9, toward, 7)
end

-- The Race page: the legs in turn, the buoys by number and the wind, looked
-- at from above with the wind coming from the top.
function stage.course(laid, boats, from, force, level)
	local m = marks()
	local x1, z1, x2, z2 = math.huge, math.huge, -math.huge, -math.huge
	local before = laid.line
	local high = level + 1.2
	for i, mark in laid.marks do
		m:arrow({ before.x, high, before.z }, { mark.x, high, mark.z }, if i == 1 then WEIGHT elseif i == #laid.marks then GOOD else WHITE)
		if i < #laid.marks then
			m:say({ mark.x, high + 4, mark.z }, tostring(i), WHITE)
		end
		x1, x2, z1, z2 = math.min(x1, mark.x), math.max(x2, mark.x), math.min(z1, mark.z), math.max(z2, mark.z)
		before = mark
	end
	m:line({ laid.gate[1].x, high, laid.gate[1].z }, { laid.gate[2].x, high, laid.gate[2].z }, WEIGHT)
	-- The boats wait behind the line, and its words lie off its end.
	local gx, gz = laid.gate[2].x - laid.line.x, laid.gate[2].z - laid.line.z
	m:say({ laid.gate[2].x + gx * 1.2, high, laid.gate[2].z + gz * 1.2 }, "Start and finish", WEIGHT)
	for _, boat in boats do
		x1, x2, z1, z2 = math.min(x1, boat.x), math.max(x2, boat.x), math.min(z1, boat.z), math.max(z2, boat.z)
	end
	local long = math.max(x2 - x1, z2 - z1, 20) / 2
	local x, z = (x1 + x2) / 2, (z1 + z2) / 2
	local a = math.rad(from)
	local up_x, up_z = math.sin(a), -math.cos(a)
	m:arrow({ x + up_x * long * 1.45, high, z + up_z * long * 1.45 }, { x + up_x * long * 1.12, high, z + up_z * long * 1.12 }, WATER)
	m:say({ x + up_x * long * 1.52, high, z + up_z * long * 1.52 }, if force then `Wind, force {math.floor(force + 0.5)}` else "Wind", WATER)
	return m.list, look({ x, level, z }, long * 1.08, 0, 3, from, 50)
end

return stage
