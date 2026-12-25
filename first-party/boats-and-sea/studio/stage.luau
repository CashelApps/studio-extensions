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

-- A boat lying at `{ x, y, z }`: `to` takes a place on her (x to starboard,
-- y up from the middle of her hull, z astern) to the world, and `way` a
-- direction.
local function lying(at, heading, heel, pitch)
	local yaw, dive, lean = math.rad(-heading), math.rad(-(pitch or 0)), math.rad(-(heel or 0))
	local cy, sy, cx, sx, cz, sz = math.cos(yaw), math.sin(yaw), math.cos(dive), math.sin(dive), math.cos(lean), math.sin(lean)
	local function way(x, y, z)
		x, y = x * cz - y * sz, x * sz + y * cz
		y, z = y * cx - z * sx, y * sx + z * cx
		return { x * cy + z * sy, y, -x * sy + z * cy }
	end
	return {
		position = at,
		rotation = { -(pitch or 0), -heading, -(heel or 0) },
		way = way,
		to = function(x, y, z)
			local p = way(x, y, z)
			return { at[1] + p[1], at[2] + p[2], at[3] + p[3] }
		end,
	}
end
stage.lying = lying

-- A box round what a stage shows, `long` metres each way from `at` (`wide`
-- from west to east, if that differs), and the way to look at it: `toward` in
-- compass degrees, `down` below level.
local function look(at, long, low, high, toward, down, wide)
	wide = wide or long
	return {
		min = { at[1] - wide, at[2] + low, at[3] - long }, max = { at[1] + wide, at[2] + high, at[3] + long },
		yaw = (180 - toward) % 360 - 180, pitch = -down,
	}
end

-- The same round a boat that heads `heading`, `long` metres each way along
-- her and `wide` across, so the Studio stands no further off than it must.
local function look_at_her(at, heading, long, wide, low, high, toward, down)
	local s, c = math.abs(math.sin(math.rad(heading))), math.abs(math.cos(math.rad(heading)))
	return look(at, long * c + wide * s, low, high, toward, down, long * s + wide * c)
end

local function dot(a, b)
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function away(a, b)
	return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
end

-- The ways right, up and ahead in the picture of a look, and the middle of
-- its box, which the Studio looks at.
local function facing(shown)
	local yaw, pitch = math.rad(shown.yaw), math.rad(shown.pitch)
	local cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
	local low, high = shown.min, shown.max
	return {
		right = { cy, 0, -sy }, up = { sy * sp, cp, cy * sp }, ahead = { -sy * cp, sp, -cy * cp },
		middle = { (low[1] + high[1]) / 2, (low[2] + high[2]) / 2, (low[3] + high[3]) / 2 },
	}
end

-- The narrowest a page's stage is for its height, unless the page puts it
-- beside something.
local WIDE = 1.5
-- How far up and down the game's camera sees at one metre off, as a stage's
-- view looks through its lens. Most see 60 degrees.
local SEES = math.tan(math.rad(30))

-- Takes the lens of the camera the view is drawn through: how many degrees
-- it sees from top to bottom.
function stage.lens(degrees)
	SEES = math.tan(math.rad(math.clamp(degrees or 60, 10, 150) / 2))
end

-- How wide a letter and how high a line of a stage's words are, as shares of
-- the picture's height, and the room left round them. The words stay as tall
-- as a page's own however small the stage is, each on a dark plate, so these
-- are their shares of the lowest stage and of a picture.
local LETTER, LINE, ROOM = 0.03, 0.035, 0.02
-- The view's own buttons over the middle of its foot: how far they reach to
-- each side and up, as the same shares.
local BUTTONS_WIDE, BUTTONS_HIGH = 0.2, 0.12

-- How far from its middle the Studio stands to have all of `points` in a
-- look `wide` times as wide as it is high, with `room` times what they take.
local function fits(c, points, room, wide)
	local far = 0
	for _, point in points do
		local p = away(point, c.middle)
		local share = math.max(math.abs(dot(p, c.right)) / wide, math.abs(dot(p, c.up))) / SEES
		far = math.max(far, share * room - dot(p, c.ahead))
	end
	return far
end

-- Has the Studio stand as near as shows `points` with room round them, where
-- all of a look's box would have it stand further off. `words` start at a
-- place each and run to its right.
local function near(shown, points, wide, words)
	local c = facing(shown)
	wide = wide or WIDE
	local far = fits(c, points, 1.3, wide)
	for _, one in words or {} do
		local p = away(one.at, c.middle)
		-- What is left of the picture's right half once they are in it.
		local left = wide - 2 * (utf8.len(one.text) * LETTER + 3 * ROOM)
		if left > 0.1 then
			far = math.max(far, dot(p, c.right) / left / SEES - dot(p, c.ahead))
		end
	end
	shown.distance = far
	return shown
end

-- Where the Studio stands to take a look in, near enough to set words by.
local function camera(shown, wide)
	local c = facing(shown)
	local far = shown.distance
	if not far then
		local corners = {}
		for corner = 0, 7 do
			local p = {}
			for k = 1, 3 do
				p[k] = if bit32.extract(corner, k - 1) == 1 then shown.max[k] else shown.min[k]
			end
			corners[corner + 1] = p
		end
		far = fits(c, corners, 1.1, wide or WIDE)
	end
	c.at = {}
	for k = 1, 3 do
		c.at[k] = c.middle[k] - c.ahead[k] * far
	end
	return c
end

local Marks = {}
Marks.__index = Marks

-- The marks over a view that looks as `shown` says, and is `wide` times as
-- wide as it is high.
local function marks(shown, wide)
	return setmetatable({ list = {}, plates = {}, camera = camera(shown, wide) }, Marks)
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

-- A way in the world as it runs in the picture from a place, one long: what
-- goes away from the camera runs in towards the middle too.
local function seen(c, at, way)
	local from = away(at, c.at)
	local ahead, deeper = math.max(dot(from, c.ahead), 0.1), dot(way, c.ahead)
	local x = dot(way, c.right) - dot(from, c.right) / ahead * deeper
	local y = dot(way, c.up) - dot(from, c.up) / ahead * deeper
	local long = math.sqrt(x * x + y * y)
	if long < 1e-6 then
		return 0, 1
	end
	return x / long, y / long
end

-- Words beside a place, on its `out` side: a way in the world, away from
-- what they must not cover. Words are drawn round their middle and as large
-- from any distance, so they are moved until the place is clear of them, or
-- all of the line through it that runs `along`, a way in the world. They go
-- on the same way past any words already there, and to one side of the view's
-- own buttons.
function Marks:say(at, text, colour, out, along)
	local c = self.camera
	local x, y = seen(c, at, out)
	local tall = math.max(dot(away(at, c.at), c.ahead), 0.1) * 2 * SEES
	local wide, high = (utf8.len(text) or #text) * LETTER / 2 + ROOM, LINE / 2 + ROOM
	local step
	if along then
		-- Straight off the line, on the side `out` is.
		local lx, ly = seen(c, at, along)
		local side = if x * -ly + y * lx < 0 then -1 else 1
		x, y = -ly * side, lx * side
		step = (wide * math.abs(x) + high * math.abs(y)) * tall
	else
		step = math.min(wide / math.max(math.abs(x), 1e-6), high / math.max(math.abs(y), 1e-6)) * tall
	end
	local p = away(at, c.at)
	local across, up = dot(p, c.right) / tall, dot(p, c.up) / tall
	local aside = 0
	-- Moving clear of one may run into another, so each is looked at again.
	for _ = 0, #self.plates do
		local middle = across + x * step / tall
		if up + y * step / tall - high < BUTTONS_HIGH - 0.5 and math.abs(middle) < wide + BUTTONS_WIDE then
			local past = if middle < 0 then -wide - BUTTONS_WIDE else wide + BUTTONS_WIDE
			across += past - middle
			aside += past - middle
		end
		for _, other in self.plates do
			local dx, dy = across + x * step / tall - other.across, up + y * step / tall - other.up
			local over_x, over_y = wide + other.wide - math.abs(dx), high + other.high - math.abs(dy)
			if over_x > 1e-4 and over_y > 1e-4 then
				local by_x = if x == 0 then math.huge else (wide + other.wide - dx * math.sign(x)) / math.abs(x)
				local by_y = if y == 0 then math.huge else (high + other.high - dy * math.sign(y)) / math.abs(y)
				step += math.min(by_x, by_y) * tall
			end
		end
	end
	table.insert(self.plates, { across = across + x * step / tall, up = up + y * step / tall, wide = wide, high = high })
	local moved = {}
	for k = 1, 3 do
		moved[k] = at[k] + (c.right[k] * x + c.up[k] * y) * step + c.right[k] * aside * tall
	end
	table.insert(self.list, { kind = "label", at = moved, text = text, colour = colour })
end

-- A size: a line between two places on the boat with a tick at each end,
-- and its words on its `out` side, a way on the boat.
function Marks:size(boat, a, b, tick, words, colour, out)
	self:line(boat.to(a[1], a[2], a[3]), boat.to(b[1], b[2], b[3]), colour)
	for _, p in { a, b } do
		self:line(boat.to(p[1] - tick[1], p[2] - tick[2], p[3] - tick[3]), boat.to(p[1] + tick[1], p[2] + tick[2], p[3] + tick[3]), colour)
	end
	self:say(boat.to((a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2), words, colour, boat.way(out[1], out[2], out[3]), boat.way(b[1] - a[1], b[2] - a[2], b[3] - a[3]))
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
-- and how far astern and forward of it they reach.
local function reaches(d)
	local high, aft, fore = Hulls.top_height(d), d.length / 2, d.length / 2
	for _, mast in Shapes.masts(d) do
		high = math.max(high, d.depth / 2 + mast.high)
	end
	for _, sail in Shapes.blueprint(d, Hulls.boxes(d)).sails do
		for _, p in sail do
			aft, fore, high = math.max(aft, p[1]), math.max(fore, -p[1]), math.max(high, p[2])
		end
	end
	return high, aft, fore
end

-- The narrowest the Design and Weather pages' stages are for their height,
-- beside the page's settings.
local BESIDE = 1.15

-- The Design page: her sizes, marked on her as she lies afloat, looked at
-- `toward` a compass heading, best from off her port bow. `level` is the
-- sea's height.
function stage.sizes(k, at, heading, level, toward)
	local d, f = k.d, k.f
	local boat = lying(at, heading)
	local line = level - at[2]
	-- How tall she is and how deep she goes, in one line behind all of her.
	local high, aft, fore = reaches(d)
	local side = -(d.beam / 2 + math.max(d.beam * 0.35, 0.5))
	local low = line - math.max(f.needs, 0)
	local tick = math.max(d.length * 0.018, 0.08)
	local stands = aft + tick * 4
	local needs = `Needs {Dock.metres(f.needs)}`
	local shown = near(look_at_her(at, heading, d.length / 2, d.beam / 2, low, high, toward, 9), {
		boat.to(0, high, 0), boat.to(0, high, aft), boat.to(0, low, aft), boat.to(0, high / 2, -fore),
		boat.to(side, line, -d.length / 2), boat.to(side, line, d.length / 2), boat.to(-side, line, -d.length / 2),
	}, BESIDE, if f.floats then { { at = boat.to(0, low, stands), text = needs } } else nil)
	local m = marks(shown)
	hidden(m, d, boat, level)
	-- First, as its words have the least room to move.
	if f.floats then
		m:line(boat.to(0, line, stands), boat.to(0, line - f.needs, stands), WATER)
		m:line(boat.to(0, line - f.needs, stands - tick), boat.to(0, line - f.needs, stands + tick), WATER)
		m:say(boat.to(0, line - f.needs, stands), needs, WATER, boat.way(0, 0, 1), { 0, 1, 0 })
	end
	m:size(boat, { side, line + 0.05, -d.length / 2 }, { side, line + 0.05, d.length / 2 }, { tick, 0, 0 }, `{Dock.metres(d.length)} long`, WHITE, { 0, -1, 0 })
	m:size(boat, { -d.beam / 2, line + 0.05, -d.length / 2 - tick * 3 }, { d.beam / 2, line + 0.05, -d.length / 2 - tick * 3 }, { 0, 0, tick }, `{Dock.metres(d.beam)} wide`, WHITE, { 0, 0, -1 })
	if high > d.depth / 2 + 1.5 then
		m:size(boat, { 0, line, stands }, { 0, high, stands }, { 0, 0, tick }, `{Dock.metres(high - line)} tall`, WHITE, { 0, 0, 1 })
	end
	return m.list, shown
end

-- How far from her the Sailing page's longest arrow goes, in metres.
function stage.reach(d)
	return math.max(d.length * 3.2, 12)
end

-- Whether there is too little wind to sail in at all.
function stage.becalmed(polar)
	return polar.top < 0.05
end

-- The Sailing page: how far she gets in the same time on every heading, as
-- arrows on the water round her, looked at up the wind from above.
--
-- `polar` is Sails.polar's for the wind she has.
function stage.ways(k, polar, force, from, at, level)
	local d = k.d
	local reach = stage.reach(d)
	local scale = reach / math.max(polar.top, 0.1)
	local high = level + math.max(d.length * 0.03, 0.25)
	local function out(angle, speed)
		local a = math.rad(from + angle)
		return { at[1] + math.sin(a) * speed * scale, high, at[3] - math.cos(a) * speed * scale }
	end
	local middle = { at[1], high, at[3] }
	local blows = out(0, polar.up_speed + polar.top * 0.5)
	-- Never nearer than has all of her in it, whichever way she lies.
	local top, half = at[2] + reaches(d), d.length / 2
	local shown = near(look({ at[1], level, at[3] }, reach * 0.86, 0, 2, from, 46), {
		blows, out(polar.top_angle, polar.top), out(-polar.top_angle, polar.top), out(polar.down, polar.down_speed),
		{ at[1], top, at[3] }, { at[1] + half, high, at[3] }, { at[1] - half, high, at[3] }, { at[1], high, at[3] + half }, { at[1], high, at[3] - half },
	})
	local m = marks(shown)
	if stage.becalmed(polar) then
		m:say({ at[1], top, at[3] }, "No wind, so she lies still", WHITE, { 0, 1, 0 })
		return m.list, shown
	end
	local wind = { math.sin(math.rad(from)), 0, -math.cos(math.rad(from)) }
	local lee = { -wind[1], 0, -wind[3] }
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
	-- Its words go past its tip, or on its `beside` side where past the tip
	-- would be out of the picture or under the view's own buttons, `share` of
	-- the way out along it.
	local function way(angle, speed, words, colour, beside, share)
		for side = -1, 1, 2 do
			if side > 0 or angle < 176 then
				m:arrow(middle, out(angle * side, speed), colour)
			end
		end
		words = `{words} {math.floor(knots(speed) * 10 + 0.5) / 10} kn`
		local tip = out(angle, speed)
		if beside then
			m:say(out(angle, speed * share), words, colour, beside, away(tip, middle))
		else
			m:say(tip, words, colour, away(tip, middle))
		end
	end
	way(polar.up, polar.up_speed, "Upwind", WEIGHT)
	if math.abs(polar.top_angle - polar.up) > 8 and math.abs(polar.top_angle - polar.down) > 8 then
		-- On the side with more room to the arrow next to it.
		local up, down = polar.top_angle - polar.up, polar.down - polar.top_angle
		way(polar.top_angle, polar.top, "Fastest", WATER, if up > down then wind else lee, 0.65)
	end
	way(polar.down, polar.down_speed, "Downwind", GOOD, { -wind[3], 0, wind[1] }, 0.85)
	local near = out(-polar.up * 0.7, polar.up_speed)
	m:say(near, "Too near the wind", BAD, away(near, out(polar.up * 0.7, polar.up_speed)))
	m:arrow(blows, out(0, polar.up_speed + polar.top * 0.08), WHITE)
	m:say(blows, `Wind, force {math.floor(force + 0.5)}`, WHITE, wind)
	return m.list, shown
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
	local size = math.max(d.beam, (d.depth + d.keel) * 0.9, 1)
	local shown = look({ x, level, z }, size, -size * 1.1, size * 1.25, heading, 5)
	local m = marks(shown)
	local h = math.rad(heading)
	-- Across the middle of her, where both of them act.
	local function at(across, high)
		return { x + math.cos(h) * across, high, z + math.sin(h) * across }
	end
	-- A wide raft's many logs are drawn with fewer sides, as a list of marks
	-- holds only so many lines.
	local rings = Shapes.blueprint(d, Hulls.boxes(d)).end_on
	local each = if #rings > 12 then 3 else 1
	for _, ring in rings do
		local low = math.huge
		for _, p in ring do
			low = math.min(low, p[2])
		end
		if low < d.depth * 0.4 then
			local drawn = ring
			if each > 1 and #ring > 4 then
				drawn = {}
				for i = 1, #ring, each do
					table.insert(drawn, ring[i])
				end
			end
			m:below(drawn, level, function(p)
				return boat.to(p[1], p[2], 0)
			end, BELOW)
		end
	end
	-- Her weight pulls down and the water pushes up. Under her the two are as
	-- far apart as the arm that turns her.
	local low = up + deep
	local under = math.min(low, up) - size * 0.95
	local starboard = { math.cos(h), 0, math.sin(h) }
	m:ball(at(0, up), size * 0.035, WEIGHT)
	m:arrow(at(0, up), at(0, under), WEIGHT)
	m:say(at(0, under), "Her weight", WEIGHT, { 0, -1, 0 })
	m:ball(at(arm, low), size * 0.035, WATER)
	m:arrow(at(arm, low), at(arm, level + size * 1.15), WATER)
	m:say(at(arm, level + size * 1.15), "The water lifts", WATER, { 0, 1, 0 })
	if math.abs(arm) > size * 0.02 then
		local rights = arm * heel > 0
		local colour = if rights then GOOD else BAD
		local across = under + size * 0.3
		m:line(at(arm, low), at(arm, across - size * 0.06), WATER)
		m:arrow(at(arm, across), at(0, across), colour)
		m:say(at(arm, across), `{Dock.metres(math.abs(arm))} {if rights then "to turn her back" else "to turn her over"}`, colour, if arm > 0 then starboard else { -starboard[1], 0, -starboard[3] })
	end
	return m.list, shown, boat
end

-- The Holes page: where the hole is and how full each hold is, seen from
-- her side. `run` is Dock.flooding's and `frame` its moment.
function stage.holed(k, run, frame, x, level, z, heading)
	local d, ship = k.d, k.ship
	local middle = frame.middle or (d.depth / 2 + d.depth * 0.35)
	local boat = lying({ x, level - middle, z }, heading, 0, frame.pitch)
	-- The numbers of many holds take two rows, so such a boat lies higher in the
	-- picture, for the lower row to stand clear of the view's own buttons.
	local under_her = d.length * (if d.holds > 4 then 0.33 else 0.06)
	local shown = look_at_her({ x, level, z }, heading, d.length * 0.6, d.beam / 2, -(d.depth + d.keel) - under_her, d.depth + d.length * 0.25, heading + 90, 24)
	local m = marks(shown)
	hidden(m, d, boat, level)
	-- What each hold has in it, under her and clear of her keel.
	local down = { 0, -1, 0 }
	local under = -d.depth / 2 - d.keel - d.length * 0.05
	for i = 1, d.holds do
		local full = math.clamp(frame.holds[i] or 0, 0, 1)
		local along = Damage.along(ship, i)
		local colour = if full > 0.66 then BAD elseif full > 0.02 then WATER else WHITE
		m:line(boat.to(0, -d.depth * 0.3, along), boat.to(0, under, along), colour)
		-- Three holds or more lie close together, with room for the number alone.
		m:say(boat.to(0, under, along), `{math.floor(full * 100 + 0.5)}%{if d.holds > 2 then "" else " full"}`, colour, down)
	end
	if run.area > 0 then
		local along = Damage.along(ship, run.hold)
		local side, high = Shapes.port(d, Hulls.boxes(d), along, run.high)
		local size = math.clamp(math.sqrt(run.area / math.pi) * 1.6, d.length * 0.02, d.length * 0.05)
		m:ball(boat.to(side, high, along), size, BAD)
		-- Its words lie off her nearer end, clear of the rest.
		local off = if along <= 0 then -1 else 1
		local clear = boat.to(side, under * 0.55, off * d.length * 0.56)
		m:line(boat.to(side, high, along + off * size), clear, BAD)
		m:say(clear, "The hole", BAD, boat.way(0, 0, off))
	end
	return m.list, shown, boat
end

-- The Weather page: the sea of one moment round a boat `long` metres long
-- at `at`, looked at `toward` a compass heading. `wind` says how
-- hard it blows, and it comes from `from`.
function stage.weather(at, long, from, wind, toward)
	local shown = look(at, long * 0.9, -long * 0.2, long * 0.9, toward, 7)
	local m = marks(shown, BESIDE)
	local a = math.rad(from)
	local x, z = math.sin(a), -math.cos(a)
	local high = at[2] + long * 0.9
	m:arrow({ at[1] + x * long * 1.5, high, at[3] + z * long * 1.5 }, { at[1] + x * long * 0.7, high, at[3] + z * long * 0.7 }, WATER)
	-- Over the arrow, clear of its head.
	m:say({ at[1] + x * long * 1.1, high + long * 0.05, at[3] + z * long * 1.1 }, wind, WATER, { 0, 1, 0 }, { x, 0, z })
	return m.list, shown
end

-- The Race page: the legs in turn, the buoys by number and the wind, looked
-- at from above with the wind coming from the top.
function stage.course(laid, boats, from, force, level)
	local x1, z1, x2, z2 = math.huge, math.huge, -math.huge, -math.huge
	for _, list in { laid.marks, boats } do
		for _, p in list do
			x1, x2, z1, z2 = math.min(x1, p.x), math.max(x2, p.x), math.min(z1, p.z), math.max(z2, p.z)
		end
	end
	local long = math.max(x2 - x1, z2 - z1, 20) / 2
	local x, z = (x1 + x2) / 2, (z1 + z2) / 2
	local high = level + 1.2
	local a = math.rad(from)
	local up_x, up_z = math.sin(a), -math.cos(a)
	local right_x, right_z = -up_z, up_x
	-- The wind blows down the right of the picture, clear of the legs.
	local function wind(up)
		return { x + right_x * long * 1.3 + up_x * long * up, high, z + right_z * long * 1.3 + up_z * long * up }
	end
	local shows = { wind(1.05) }
	for _, list in { laid.marks, laid.gate, boats } do
		for _, p in list do
			table.insert(shows, { p.x, high, p.z })
		end
	end
	local shown = near(look({ x, level, z }, long * 1.08, 0, 3, from, 50), shows)
	local m = marks(shown)
	local before = laid.line
	for i, mark in laid.marks do
		m:arrow({ before.x, high, before.z }, { mark.x, high, mark.z }, if i == 1 then WEIGHT elseif i == #laid.marks then GOOD else WHITE)
		before = mark
	end
	-- A buoy is small from up here, so each has a ring, and its number on the
	-- side away from the legs that meet at it.
	for i = 1, #laid.marks - 1 do
		local mark = laid.marks[i]
		local out = { 0, 0, 0 }
		for _, other in { laid.marks[i - 1] or laid.line, laid.marks[i + 1] } do
			local dx, dz = mark.x - other.x, mark.z - other.z
			local far = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
			out[1] += dx / far
			out[3] += dz / far
		end
		m:ball({ mark.x, high, mark.z }, long * 0.03, WHITE)
		local far = math.sqrt(out[1] ^ 2 + out[3] ^ 2)
		local share = if far > 1e-3 then long * 0.03 / far else 0
		m:say({ mark.x + out[1] * share, high, mark.z + out[3] * share }, tostring(i), WHITE, out)
	end
	m:line({ laid.gate[1].x, high, laid.gate[1].z }, { laid.gate[2].x, high, laid.gate[2].z }, WEIGHT)
	-- The boats wait behind the line, so its words lie off its right end.
	local g1, g2 = laid.gate[1], laid.gate[2]
	if (g1.x - g2.x) * right_x + (g1.z - g2.z) * right_z > 0 then
		g1, g2 = g2, g1
	end
	m:say({ g2.x, high, g2.z }, "Start and finish", WEIGHT, { g2.x - g1.x, 0, g2.z - g1.z })
	m:arrow(wind(1.05), wind(0.6), WATER)
	m:say(wind(1.05), if force then `Wind, force {math.floor(force + 0.5)}` else "Wind", WATER, { up_x, 0, up_z })
	return m.list, shown
end

return stage
