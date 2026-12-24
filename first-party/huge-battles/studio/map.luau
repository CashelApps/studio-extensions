-- The battlefield as the planner's board draws it: one card for each
-- regiment, where it stands, with its block turned the way it faces; a
-- frame round each army; arrows for what the generals mean to do; and the
-- patches of ground. A card dragged on the board goes back into the game
-- through `Map.moves`. How metres went onto it, where its frames went and
-- a mark of the battle it shows are the plugin's own notes, in its store.
local Army = require("./army")
local Book = require("game/book")
local Say = require("./say")
local Signs = require("./signs")

local Map = {}

-- The board's own key in the window's state, where it keeps what was
-- dragged, and the keys this file writes for it to draw.
Map.BOARD = "field"

-- A card's side, how tall a lean one is, the room between two, and the room
-- a frame leaves round its cards, in the board's own steps.
local CARD, LOW, APART, EDGE, TOP = 120, 48, 6, 24, 52
-- The widest and tallest a board draws a frame or a shape.
local SIZE_LEAST, WIDEST = 120, 4000
-- How many steps a metre takes down the board, and past its edges, and the
-- fewest it takes across.
local METRE, SPARE = 4, 1.2
-- Regiments this many metres further back stand in a row of their own.
local ROW = 8
-- Past this many regiments a card is one low row: its name and its numbers.
local LEAN = 100

local MOST_CARDS = 300

local function tenth(n: number): number
	return math.floor(n * 10 + 0.5) / 10
end

-- A card goes by its object's id, cut short when that is longer than a card's
-- may be.
local function card_id(object: string): string
	if #object <= 40 then
		return object
	end
	local sum = 7
	for i = 1, #object do
		sum = (sum * 31 + string.byte(object, i)) % 2147483647
	end
	return string.format("%s-%x", string.sub(object, 1, 30), sum)
end

-- One way across the board: places on the field in metres, `at`, and where
-- each goes on the board, `to`, both rising. Between two of them the board
-- is even, so a long empty stretch of field takes little room and a crowded
-- one takes what its cards need.
local function place(axis, metres: number): number
	local at, to = axis.at, axis.to
	local n = #at
	if metres <= at[1] then
		return to[1] - (at[1] - metres) * METRE
	elseif metres >= at[n] then
		return to[n] + (metres - at[n]) * METRE
	end
	local i = 1
	while metres > at[i + 1] do
		i += 1
	end
	return to[i] + (metres - at[i]) / math.max(1e-6, at[i + 1] - at[i]) * (to[i + 1] - to[i])
end

-- And back: the metres a step of the board stands for.
local function field_at(axis, step: number): number
	local n = #axis.to
	if step < axis.to[1] then
		return axis.at[1] - (axis.to[1] - step) / METRE
	elseif step > axis.to[n] then
		return axis.at[n] + (step - axis.to[n]) / METRE
	end
	return place({ at = axis.to, to = axis.at }, step)
end

-- How far apart two regiments' cards have to be, across and down, for
-- neither to cover the other: more for two armies, whose frames go between.
local function room(a, b, tall: number): (number, number)
	if a.s.army == b.s.army then
		return CARD + APART, tall + APART
	end
	return CARD + EDGE * 2 + APART, tall + EDGE + TOP + APART
end

-- The field's two ways on the board, so every regiment is in its true place
-- beside the others and no card covers another: rows first, then each
-- regiment as far across as those before it need. Regiments all but on top
-- of each other are left to touch.
local function axes(regiments, tall: number)
	local down = { at = {}, to = {} }
	local by_z = table.clone(regiments)
	table.sort(by_z, function(a, b)
		return a.z < b.z
	end)
	for _, r in by_z do
		local n = #down.at
		if n == 0 then
			down.at[1], down.to[1] = r.z, 0
		elseif r.z - down.at[n] >= 1 then
			local gap = r.z - down.at[n]
			local step = gap * METRE
			if gap >= ROW then
				step = math.clamp(step, tall + APART * 2, tall + (EDGE + TOP) * 2 + 20)
			end
			down.at[n + 1], down.to[n + 1] = r.z, down.to[n] + step
		end
	end
	local across = { at = {}, to = {} }
	local by_x = table.clone(regiments)
	table.sort(by_x, function(a, b)
		return a.x < b.x
	end)
	local placed = {}
	local i = 1
	while i <= #by_x do
		local n = #across.at
		local x = by_x[i].x
		local to = if n == 0 then 0 else across.to[n] + math.min(CARD * 2, (x - across.at[n]) * SPARE)
		local last = i
		while last < #by_x and by_x[last + 1].x - x < 1 do
			last += 1
		end
		for j = i, last do
			local r = by_x[j]
			local y = place(down, r.z)
			for _, before in placed do
				local wide, high = room(r, before.r, tall)
				if math.abs(before.y - y) < high then
					to = math.max(to, before.x + wide)
				end
			end
		end
		for j = i, last do
			table.insert(placed, { r = by_x[j], x = to, y = place(down, by_x[j].z) })
		end
		across.at[n + 1], across.to[n + 1] = x, to
		i = last + 1
	end
	-- A board frames nothing wider than `WIDEST`: an army past that is drawn
	-- closer together, its cards a little over each other.
	for _, axis in { across, down } do
		local long = axis.to[#axis.to]
		local most = WIDEST - CARD - EDGE - TOP - APART
		if long > most then
			for k, to in axis.to do
				axis.to[k] = to * most / long
			end
		end
	end
	return across, down
end

-- Whether a map drawn before still holds every regiment, clear of each
-- other and without a needless stretch, so the board can stay as it was.
local function still_holds(was, regiments, tall: number, across, down): boolean
	if was.tall ~= tall then
		return false
	end
	local xs, ys = {}, {}
	local x1, x2, y1, y2 = 1e9, -1e9, 1e9, -1e9
	for i, r in regiments do
		local x, y = place(was.across, r.x), place(was.down, r.z)
		for j = 1, i - 1 do
			if math.abs(xs[j] - x) < CARD * 0.95 and math.abs(ys[j] - y) < tall * 0.95 then
				return false
			end
		end
		xs[i], ys[i] = x, y
		x1, x2, y1, y2 = math.min(x1, x), math.max(x2, x), math.min(y1, y), math.max(y2, y)
	end
	local margin = CARD / 2 + TOP
	return x1 >= margin and y1 >= margin and x2 - x1 <= across.to[#across.to] * 1.5 + 200 and y2 - y1 <= down.to[#down.to] * 1.5 + 200
end

-- The picture on a card: a counter in its army's colour, in the shape its
-- formation makes on the field and turned as it stands, with the sign of
-- its kind of soldier on it. North is up.
local function picture(model, r, tone: string)
	local form = model.forms[Book.name(r.s.formation)] or model.forms.line
	local hw, hd = Army.block(model, r)
	local far = math.min(46 / hw, 18 / hd)
	local w, d = math.max(15, hw * far), math.max(13, hd * far)
	local turn = math.atan2(r.fx, -r.fz)
	local c, s = math.abs(math.cos(turn)), math.abs(math.sin(turn))
	local fit = math.min(1, 50 / (c * w + s * (d + 7)), 23 / (s * w + c * (d + 6)))
	w, d = tenth(w * fit), tenth(d * fit)
	local steps: any = {}
	if form.shape == "ring" then
		w = math.min(w, 16)
		d = w
		steps[1] = { step = "circle", x = 0, y = 0, r = w, fill = tone }
	elseif form.shape == "wedge" then
		steps[1] = { step = "path", d = { { "M", 0, -d - 4 }, { "L", w, d }, { "L", -w, d }, { "Z" } }, fill = tone }
	else
		steps[1] = { step = "rect", x = -w, y = -d, w = w * 2, h = d * 2, r = if form.shape == "hollow" then 1 else 4, fill = tone }
		if form.shape == "scatter" then
			steps[1].opacity = 0.75
		end
	end
	-- Which way it looks.
	local front = -d - (if form.shape == "wedge" then 7 else 3)
	table.insert(steps, { step = "path", d = { { "M", -5, front }, { "L", 0, front - 4 }, { "L", 5, front } }, stroke = tone, width = 2 })
	return {
		draw = {
			w = 104, h = 48,
			steps = {
				{ step = "group", steps = steps, move = { 52, 25 }, turn = math.floor(math.deg(turn) + 0.5) },
				{ step = "group", steps = Signs.steps(model.kinds, Book.name(r.s.kind), "surface", math.min(23, math.min(w, d) * 1.8)), move = { 52, if form.shape == "wedge" then 28 else 25 } },
			},
		},
		height = 48,
		label = `{Say.title(r.s.kind)} in {string.gsub(r.s.formation, "_", " ")}`,
	}
end

-- What stands out about a regiment, as its badges and its mark.
local function notes(model, r)
	local badges, why = {}, nil
	if r.s.general then
		table.insert(badges, { label = "General", variant = "yellow" })
	end
	if r.s.arrive > 0 then
		table.insert(badges, { label = `after {r.s.arrive}s`, variant = "neutral" })
	elseif r.s.stands then
		table.insert(badges, { label = "Stands", variant = "neutral" })
	end
	if not model.kinds[Book.name(r.s.kind)] then
		why = `There is no kind of soldier called {r.s.kind}, so it fights as swordsmen.`
	elseif not model.forms[Book.name(r.s.formation)] then
		why = `There is no formation called {r.s.formation}, so it stands in line.`
	elseif model.three_d and not r.ranks then
		why = "It has no ranks to draw its soldiers. Change its kind here to give it some."
	end
	return badges, why
end

local function card(model, r, id: string, lean: boolean, x: number, y: number, frame: string?)
	local tone = Army.TONES[r.s.army]
	local badges, why = notes(model, r)
	local soldiers = Army.soldiers(model, r)
	local out: any = {
		id = id,
		position = { x = x, y = y },
		title = Say.cut(Say.title(string.gsub(r.s.kind, "_", " ")), 80),
		size = "small",
	}
	if frame then
		out["in"] = frame
	end
	if why then
		out.mark, out.why = "warning", why
	end
	if lean then
		out.look = "row"
		out.value = Say.count(soldiers)
		out.picture = Signs.picture(model.kinds, Book.name(r.s.kind))
	else
		out.body = {
			{ astryx = "Text", props = { type = "label" }, children = Say.cut(out.title, 15) },
			picture(model, r, tone),
			{
				astryx = "HStack", props = { gap = 1, hAlign = "between", vAlign = "center" },
				children = {
					{ astryx = "Text", props = { type = "supporting", hasTabularNumbers = true }, children = Say.count(soldiers) },
					if badges[1]
						then { astryx = "Badge", props = badges[1] }
						else { astryx = "Text", props = { type = "supporting" }, children = Say.title(r.s.formation) },
				},
			},
		}
	end
	return out
end

-- What the board kept of a drag, by the card's or frame's id.
local function places_of(state)
	local kept = state[Map.BOARD]
	return if type(kept) == "table" and type(kept.places) == "table" then kept.places else {}
end

-- An id nobody has dragged: the board keeps a dragged card where it was
-- put, so a card this file moves needs a fresh one. `at` is where it goes.
local function fresh(places, base: string, x: number, y: number, frame: string?): string
	local n = 0
	while true do
		local id = if n == 0 then base else `{base}~{n}`
		local place = places[id]
		if not place then
			return id
		end
		if math.abs(place.x - x) <= 1 and math.abs(place.y - y) <= 1 and (place["in"] or "") == (frame or "") then
			return id
		end
		n += 1
	end
end

-- What was kept of the map as it was last drawn, or nil.
function Map.kept()
	local map = studio.read_store({ key = "map" })
	return if type(map) == "table" and type(map.across) == "table" and type(map.down) == "table" and type(map.tall) == "number" then map else nil
end

-- What the map calls each patch of ground, by its place in the list: the
-- first patch of a stretch speaks for all of it, and the rest have none. A
-- patch joins the stretch of one before it that it touches and that slows
-- soldiers and stops shots as much.
local function stretches(grounds)
	local of, many = {}, {}
	for i, ground in grounds do
		of[i] = i
		for before = 1, i - 1 do
			local other = grounds[before]
			local far = math.sqrt((ground.x - other.x) ^ 2 + (ground.z - other.z) ^ 2)
			if ground.s.going == other.s.going and ground.s.cover == other.s.cover and far < ground.s.radius + other.s.radius then
				of[i] = of[before]
				break
			end
		end
		many[of[i]] = (many[of[i]] or 0) + 1
	end
	local names = {}
	for first, count in many do
		local name = grounds[first].name
		-- "River 1" is "River" once it speaks for the whole of it.
		local plain = string.gsub(name, "%s*%d+$", "")
		names[first] = if count > 1 and plain ~= "" then plain else name
	end
	return names
end

-- Draws the board from the battle as `model` has it: the values the window
-- keeps for it. `state` is what the window kept before.
function Map.draw(model, state, mark: string)
	local shown, off = {}, 0
	for i, r in model.regiments do
		if i <= MOST_CARDS then
			table.insert(shown, r)
		else
			off += 1
		end
	end
	if #shown == 0 then
		studio.write_store({ key = "map" })
		return { map_cards = {}, map_items = {}, map_note = "" }
	end
	local lean = #shown > LEAN
	local tall = if lean then LOW else CARD
	-- Keep the board as it was while everything still fits on it, so a drag
	-- that went into the game leaves the rest of the map alone.
	local across, down = axes(shown, tall)
	local was = Map.kept()
	if was and still_holds(was, shown, tall, across, down) then
		across, down = was.across, was.down
	else
		local left, top = 0, 0
		for _, ground in model.grounds do
			local reach = math.min(120, ground.s.radius)
			left, top = math.min(left, place(across, ground.x - reach)), math.min(top, place(down, ground.z - reach))
		end
		for _, axis in { across, down } do
			local by = CARD / 2 + TOP + 40 - (if axis == across then left else top)
			for i, to in axis.to do
				axis.to[i] = tenth(to + by)
			end
		end
	end
	local function at(x: number, z: number): (number, number)
		return math.floor(place(across, x) + 0.5), math.floor(place(down, z) + 0.5)
	end
	local places = places_of(state)
	local cards, items, long, frames = {}, {}, studio.object(), {}

	-- The ground first, under everything. Patches of one feel that touch, as
	-- a river's do, are one stretch of ground, and say what it does once.
	local said = stretches(model.grounds)
	for i, ground in model.grounds do
		local x, y = at(ground.x, ground.z)
		local x1, y1 = at(ground.x - ground.s.radius, ground.z - ground.s.radius)
		local x2, y2 = at(ground.x + ground.s.radius, ground.z + ground.s.radius)
		local w, h = math.clamp(x2 - x1, SIZE_LEAST, WIDEST), math.clamp(y2 - y1, SIZE_LEAST, WIDEST)
		local slow = ground.s.going < 1
		table.insert(items, {
			id = Say.cut(`ground-{card_id(ground.object)}`, 48), kind = "shape", shape = "ellipse",
			x = math.max(0, math.floor(x - w / 2)), y = math.max(0, math.floor(y - h / 2)), w = w, h = h,
			tone = if slow then "grey" else "green",
			text = if said[i] then Say.cut(`{said[i]}: speed {Book.number(ground.s.going)}, shots {Book.number(ground.s.cover)}`, 60) else nil,
		})
	end

	local middles = {}
	for army = 1, Army.MOST do
		local own = {}
		local fx1, fx2, fy1, fy2 = 1e9, -1e9, 1e9, -1e9
		for _, r in shown do
			if r.s.army == army then
				local x, y = at(r.x, r.z)
				x, y = math.max(0, x - CARD / 2), math.max(0, y - tall / 2)
				table.insert(own, { r = r, x = x, y = y })
				fx1, fx2 = math.min(fx1, x), math.max(fx2, x + CARD)
				fy1, fy2 = math.min(fy1, y), math.max(fy2, y + tall)
			end
		end
		if #own == 0 then
			continue
		end
		local left, top = math.max(0, fx1 - EDGE), math.max(0, fy1 - TOP)
		local w, h = math.max(160, fx2 + EDGE - left), math.max(120, fy2 + EDGE - top)
		local frame = fresh(places, `army-{army}`, left, top)
		frames[frame] = { army = army, x = left, y = top, w = w, h = h }
		local soldiers = 0
		for _, one in own do
			soldiers += Army.soldiers(model, one.r)
		end
		table.insert(items, {
			id = frame, kind = "frame", x = left, y = top, w = w, h = h, tone = Army.TONES[army],
			text = Say.cut(`{Army.name(model, army)}: {Say.some(#own, "regiment")}, {Say.count(soldiers)} soldiers`, 60),
		})
		middles[army] = { x = left + w / 2, y = top + h / 2, frame = frame }
		for _, one in own do
			local x, y = one.x - left, one.y - top
			local base = card_id(one.r.object)
			local id = fresh(places, base, x, y, frame)
			if base ~= one.r.object then
				long[base] = one.r.object
			end
			table.insert(cards, card(model, one.r, id, lean, x, y, frame))
		end
	end

	-- What each led army is about to do.
	local s_of = model.battle and model.battle.s or Army.START.battle
	local WORDS = { advance = "advances", envelop = "goes round", rush = "rushes" }
	for army, from in middles do
		local plan = s_of[`plan_{army}`]
		if WORDS[plan] then
			local best, near = nil, 1e18
			for other, to in middles do
				if s_of[`side_{other}`] ~= s_of[`side_{army}`] then
					local far = (to.x - from.x) ^ 2 + (to.y - from.y) ^ 2
					if far < near then
						best, near = other, far
					end
				end
			end
			if best then
				table.insert(items, {
					id = `plan-{army}`, kind = "arrow", from = from.frame, to = middles[best].frame, text = WORDS[plan],
					tone = Army.TONES[army], curved = plan == "envelop", dashed = plan ~= "rush", head = "arrow",
				})
			end
		end
	end
	studio.write_store({ key = "map", value = { across = across, down = down, tall = tall, mark = mark, long = long, frames = frames } })
	return {
		map_cards = cards,
		map_items = items,
		map_note = if off > 0 then `{off} more regiments aren't drawn here: the map shows {MOST_CARDS}.` else "",
	}
end

local function object_of(map, id: string): string
	local base = string.gsub(id, "~%d+$", "")
	return if type(map.long) == "table" and map.long[base] then map.long[base] else base
end

-- The board as it was drawn, with where a person has dragged its cards
-- since: `{object = {x, z}}` in the game's own metres, and how many.
function Map.moves(state)
	local out, n = {}, 0
	local map = Map.kept()
	if not map or type(state.map_cards) ~= "table" then
		return out, 0
	end
	local places = places_of(state)
	-- An army dragged whole goes as one: every regiment of it as many metres
	-- as its middle went.
	local moved = {}
	for id, frame in map.frames or {} do
		local to = places[id]
		if to then
			local x, y = frame.x + frame.w / 2, frame.y + frame.h / 2
			moved[id] = {
				x = field_at(map.across, x + to.x - frame.x) - field_at(map.across, x),
				z = field_at(map.down, y + to.y - frame.y) - field_at(map.down, y),
			}
		end
	end
	for _, drawn in state.map_cards do
		local object = object_of(map, drawn.id)
		local put = places[drawn.id]
		local now = put or { x = drawn.position.x, y = drawn.position.y, ["in"] = drawn["in"] }
		local frame, home = map.frames[now["in"] or ""] or { x = 0, y = 0 }, map.frames[drawn["in"] or ""] or { x = 0, y = 0 }
		local by = moved[now["in"] or ""]
		local x, y = now.x + frame.x, now.y + frame.y
		local dragged = math.abs(x - drawn.position.x - home.x) > 1 or math.abs(y - drawn.position.y - home.y) > 1
		if object and (dragged or (by and math.max(math.abs(by.x), math.abs(by.z)) > 0.1)) then
			out[object] = {
				x = field_at(map.across, x + CARD / 2) + (if by then by.x else 0),
				z = field_at(map.down, y + map.tall / 2) + (if by then by.z else 0),
			}
			n += 1
		end
	end
	return out, n
end

-- The object a card stands for.
function Map.object_of(id: string): string?
	local map = Map.kept()
	return if map then object_of(map, id) else nil
end

return Map
