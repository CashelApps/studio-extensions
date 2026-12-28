-- Where things stand in the picture of a live view, so the names written over
-- it stay inside it, apart from each other and clear of the view's buttons.
-- A place in the picture is `x` to the right of its middle and `up` from it,
-- both as shares of its height.
local Picture = {}
Picture.__index = Picture

-- How wide a view is for its height, in a wide window: what it is of fills one
-- that wide, and a narrower one shows the middle of it.
local WIDE = 1.5
-- The same in the smallest window, where names stay whole if they can, and in
-- the window the Studio opens with, where longer ones do too.
local SMALLEST, USUAL = 0.95, 1.07
--- How far down from one name the next one stands: a line and its plate.
Picture.ROW = 0.065
-- How wide a letter is, and the room a plate leaves at each end of a name, in
-- the popup's views, which are all 420 high.
local LETTER, ROOM = 0.03, 0.014
-- How high over the view's foot its own buttons reach, and the room they and
-- the picture's edges are given.
local BUTTONS, EDGE = 0.13, 0.015
-- How much further off a view stands than just shows what it is of.
local BACK = 1.06

local function dot(a, b): number
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

-- `from`, `by` times `way` further on.
local function on(from, way, by: number)
	return { from[1] + way[1] * by, from[2] + way[2] * by, from[3] + way[3] * by }
end

--- The picture of what `look` looks at, with its `distance` set to as near as
--- shows all of `points`. `lens` is how many degrees the game's camera sees
--- from top to bottom, or nil in a flat game.
function Picture.of(look, points: { any }, lens: number?)
	local yaw, pitch = math.rad(look.yaw or 0), math.rad(look.pitch or 0)
	local cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
	local low, high = look.min, look.max
	local middle = { (low[1] + high[1]) / 2, (low[2] + high[2]) / 2, (low[3] + high[3]) / 2 }
	local self = setmetatable({
		right = { cy, 0, -sy },
		over = { sy * sp, cp, cy * sp },
		ahead = { -sy * cp, sp, -cy * cp },
		-- How much of the world a picture holds from top to bottom, for each
		-- metre away; nothing in a flat game, which shows as much at any.
		sees = if lens then 2 * math.tan(math.rad(math.clamp(lens, 10, 150)) / 2) else nil,
	}, Picture)
	local far = 0
	for _, point in points do
		local from = on(point, middle, -1)
		local tall = 2 * BACK * math.max(math.abs(dot(from, self.right)) / WIDE, math.abs(dot(from, self.over)))
		far = math.max(far, if self.sees then tall / self.sees - dot(from, self.ahead) else tall)
	end
	look.distance = math.max(far, 0.5)
	self.tall = look.distance
	self.eye = if self.sees then on(middle, self.ahead, -look.distance) else middle
	return self
end

--- Where `point` of the world is in the picture, and how much of the world
--- the picture holds from top to bottom that far away.
function Picture:at(point): (number, number, number)
	local from = on(point, self.eye, -1)
	local tall = if self.sees then math.max(dot(from, self.ahead), 0.1) * self.sees else self.tall
	return dot(from, self.right) / tall, dot(from, self.over) / tall, tall
end

--- The point of the world that is at `x` and `up` in the picture, as far away
--- as the picture holds `tall` metres.
function Picture:place(x: number, up: number, tall: number)
	local deep = if self.sees then on(self.eye, self.ahead, tall / self.sees) else self.eye
	return on(on(deep, self.right, x * tall), self.over, up * tall)
end

--- How much of the picture `text` takes on its plate.
function Picture.width(text: string): number
	return (utf8.len(text) or #text) * LETTER + 2 * ROOM
end

--- How many letters a name `room` wide holds.
function Picture.letters(room: number): number
	-- As much room as a name takes holds that name, whatever its last digit.
	return math.max(math.floor((room - 2 * ROOM) / LETTER + 0.001), 1)
end

--- How far left and right the names may reach that need `room` side by side:
--- as far as the smallest view goes, or the usual one for longer names.
function Picture.sides(room: number): (number, number)
	local half = math.clamp(room / 2, SMALLEST / 2 - EDGE, USUAL / 2 - EDGE)
	return -half, half
end

--- Sets the names `rows` apart from each other, each as near as there is room
--- to where its `up` asks for. They come from the top down, and the lowest
--- are left out of a view with no room for them all.
function Picture.settle(rows: { any })
	local row = Picture.ROW
	local low, high = BUTTONS + EDGE + row / 2 - 0.5, 0.5 - EDGE - row / 2
	while (#rows - 1) * row > high - low do
		table.remove(rows)
	end
	for i, one in rows do
		one.up = math.min(one.up, if i > 1 then rows[i - 1].up - row else high)
	end
	for i = #rows, 1, -1 do
		rows[i].up = math.max(rows[i].up, if i < #rows then rows[i + 1].up + row else low)
	end
end

return Picture
