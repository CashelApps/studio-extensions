-- What the planner's live views share: where each one looks from, the lines
-- round a regiment, the places a person gave regiments but hasn't kept yet,
-- and what a click or a drag on the grass asks for.
local Army = require("./army")
local Say = require("./say")
local Scene = require("./scene")
local Window = require("./window")

local Stage = {}

-- The regiment picked, a regiment's new place and a patch of ground.
local PICKED, NEW, PATCH = "#ffd166ff", "#ffffffff", "#7dd3fcff"

-- How far over the grass a line is drawn, what a patch of ground does, and an
-- army's name, which clears the heads and the banners of the soldiers behind.
local OVER, WORDS_UP, ARMY_UP = 0.3, 6, 14

-- The most patches of ground a view rings.
local GROUNDS = 40

-- What the picked row of the planner's list is called for a whole army.
local WHOLE = "army:"

local function flat(model, point): (number, number)
	return point[1], if model.three_d then point[3] else -point[2]
end

function Stage.point(model, x: number, y: number, z: number)
	return if model.three_d then { x, y, z } else { x, -z, 0 }
end

---------------------------------------------------------------------------
-- What is drawn over the field
---------------------------------------------------------------------------

local function label(model, list, r, text: string, colour: string, up: number)
	table.insert(list, {
		kind = "label", at = Stage.point(model, r.x, (r.y or 0) + up, r.z), text = Say.cut(text, 32), colour = colour,
	})
end

-- The ground a regiment stands on: its four sides, and an arrow the way it
-- faces.
function Stage.outline(model, list, r, colour: string?)
	local hw, hd = Army.block(model, r)
	local fx, fz = r.fx, r.fz
	local function at(across: number, ahead: number)
		local x, z = r.x - fz * across + fx * ahead, r.z + fx * across + fz * ahead
		return Stage.point(model, x, Army.ground_y(model, x, z, r.y) + OVER, z)
	end
	local corners = { at(-hw, hd), at(hw, hd), at(hw, -hd), at(-hw, -hd) }
	for i, corner in corners do
		table.insert(list, { kind = "line", from = corner, to = corners[i % 4 + 1], colour = colour or PICKED })
	end
	table.insert(list, { kind = "arrow", from = at(0, hd), to = at(0, hd + math.max(4, math.min(12, hw * 0.5))), colour = colour or PICKED })
end

-- An arrow from where a regiment stood to where it stands now.
function Stage.went(model, list, was, r)
	if (was.x - r.x) ^ 2 + (was.z - r.z) ^ 2 < 1 then
		return
	end
	table.insert(list, {
		kind = "arrow", from = Stage.point(model, was.x, (was.y or 0) + 1.5, was.z), to = Stage.point(model, r.x, (r.y or 0) + 1.5, r.z), colour = NEW,
	})
end

-- Each army's name over the middle of it.
function Stage.names(model, list)
	local sums = {}
	for _, r in model.regiments do
		local s = sums[r.s.army] or { x = 0, y = 0, z = 0, n = 0 }
		s.x, s.y, s.z, s.n = s.x + r.x, math.max(s.y, r.y or 0), s.z + r.z, s.n + 1
		sums[r.s.army] = s
	end
	for army = 1, Army.MOST do
		local s = sums[army]
		if s then
			label(model, list, { x = s.x / s.n, y = s.y, z = s.z / s.n }, Army.name(model, army), Army.INKS[army], ARMY_UP)
		end
	end
end

-- The patches of ground as stretches, such as every patch of one river: a
-- patch joins the stretch of one before it that it touches and that slows
-- soldiers and stops shots as much. Each is a list of its patches.
local function stretches(grounds)
	local of, out = {}, {}
	for i, ground in grounds do
		for before = 1, i - 1 do
			local other = grounds[before]
			local far = math.sqrt((ground.x - other.x) ^ 2 + (ground.z - other.z) ^ 2)
			if ground.s.going == other.s.going and ground.s.cover == other.s.cover and far < ground.s.radius + other.s.radius then
				of[i] = of[before]
				break
			end
		end
		if not of[i] then
			of[i] = {}
			table.insert(out, of[i])
		end
		table.insert(of[i], ground)
	end
	return out
end

-- What each stretch of ground does, in words over the middle of it, and a
-- ring round a patch that lies alone: a river of many already shows where it
-- goes. For the view from above, where they are a map: from the side they
-- would only cross the soldiers.
function Stage.grounds(model, list)
	local ringed = 0
	for _, patches in stretches(model.grounds) do
		local x, z = 0, 0
		for _, ground in patches do
			x += ground.x / #patches
			z += ground.z / #patches
			if #patches == 1 and ringed < GROUNDS then
				ringed += 1
				table.insert(list, {
					kind = "ring", at = Stage.point(model, ground.x, Army.ground_y(model, ground.x, ground.z, 0) + OVER, ground.z),
					radius = ground.s.radius, colour = PATCH,
				})
			end
		end
		-- The patch nearest the middle: a bend's own middle is off it.
		local first, near = patches[1], 1e18
		for _, ground in patches do
			local far = (ground.x - x) ^ 2 + (ground.z - z) ^ 2
			if far < near then
				first, near = ground, far
			end
		end
		-- "River 1" is "River" once it speaks for the whole of it.
		local plain = string.gsub(first.name, "%s*%d+$", "")
		local name = if #patches > 1 and plain ~= "" then plain else first.name
		local words = if first.s.going < 1 then "slow" elseif first.s.going > 1 then "quick" else "cover"
		label(model, list, { x = first.x, y = Army.ground_y(model, first.x, first.z, 0), z = first.z }, `{Say.cut(name, 24)}: {words}`, PATCH, WORDS_UP)
	end
end

---------------------------------------------------------------------------
-- Where a view looks from
---------------------------------------------------------------------------

-- What a tool answers for a live view: `answer`, where it looks from, and in
-- a game of more than one level the scene of the level it is of.
function Stage.shows(model, look, answer)
	answer.look = look
	if #Scene.all() > 1 then
		answer.stage = { scene = model.scene }
	end
	return answer
end

-- The whole of some regiments, in steps coarse enough that a small move
-- doesn't pull the view away from the person.
function Stage.over(model, regiments, fx: number, fz: number, down: number)
	local STEP = 10
	local x1, x2, y1, y2, z1, z2 = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
	for _, r in regiments do
		local hw, hd = Army.block(model, r)
		local wide = math.abs(r.fz) * hw + math.abs(r.fx) * hd
		local deep = math.abs(r.fx) * hw + math.abs(r.fz) * hd
		x1, x2 = math.min(x1, r.x - wide), math.max(x2, r.x + wide)
		z1, z2 = math.min(z1, r.z - deep), math.max(z2, r.z + deep)
		y1, y2 = math.min(y1, r.y or 0), math.max(y2, r.y or 0)
	end
	if x1 > x2 then
		return nil
	end
	local function low(n: number): number
		return math.floor(n / STEP) * STEP
	end
	local function high(n: number): number
		return math.ceil(n / STEP) * STEP
	end
	if not model.three_d then
		return { min = { low(x1), low(-z2), 0 }, max = { high(x2), high(-z1), 0 } }
	end
	return {
		min = { low(x1), math.floor(y1), low(z1) }, max = { high(x2), math.ceil(y2) + 4, high(z2) },
		yaw = Army.turn_of(fx, fz), pitch = -down,
	}
end

-- From just behind the led army and a little to its side, over its own ranks
-- at the enemy: near enough that soldiers read as soldiers, where a view of
-- both whole armies has them as specks.
function Stage.behind(model, regiments, fx: number, fz: number)
	if not model.three_d then
		return Stage.over(model, regiments, fx, fz, 0)
	end
	-- How far to the right of its middle, how far on towards the enemy and how
	-- far back it looks from, as shares, and its turn and tilt.
	local RIGHT, ON, BACK, TURN, DOWN = 0.12, 0.2, 0.1, 20, 15
	local own, others = {}, {}
	local lead = model.commanders[1] and model.commanders[1].s.army
	for _, r in regiments do
		table.insert(if r.s.army == lead then own else others, r)
	end
	if #own == 0 then
		own, others = {}, {}
		for _, r in regiments do
			table.insert(if r.s.army == regiments[1].s.army then own else others, r)
		end
	end
	local left, right, front, rear, enemy = 1e9, -1e9, -1e9, 1e9, 1e9
	for _, r in own do
		local hw, hd = Army.block(model, r)
		local across, ahead = r.z * fx - r.x * fz, r.x * fx + r.z * fz
		left, right = math.min(left, across - hw), math.max(right, across + hw)
		front, rear = math.max(front, ahead + hd), math.min(rear, ahead - hd)
	end
	for _, r in others do
		enemy = math.min(enemy, math.max(front, r.x * fx + r.z * fz))
	end
	local wide = right - left
	local across = (left + right) / 2 + wide / 2 * RIGHT
	local ahead = if #others > 0 then front + (enemy - front) * ON else front
	local x, z = ahead * fx - across * fz, across * fx + ahead * fz
	return {
		at = Stage.point(model, x, Army.ground_y(model, x, z, 0) + 2, z), yaw = Army.turn_of(fx, fz) + TURN, pitch = -DOWN,
		distance = math.clamp((ahead - rear + math.max(8, wide * BACK)) / math.cos(math.rad(TURN)), 20, 2000),
	}
end

-- One regiment from in front of it and a little to its side, `down` degrees
-- from level.
function Stage.at(model, r, radius: number, down: number)
	return {
		at = Stage.point(model, r.x, (r.y or 0) + 1, r.z), radius = math.max(4, math.ceil(radius)),
		yaw = if model.three_d then (Army.turn_of(r.fx, r.fz) + 180 + 32 + 180) % 360 - 180 else nil,
		pitch = if model.three_d then -down else nil,
	}
end

-- The army a person sees the field from: the one the player leads, or the
-- first there is.
function Stage.ours(model): (number, number)
	local lead = model.commanders[1] and model.commanders[1].s.army
	local fx, fz = 0, 0
	for turn = 1, 2 do
		for _, r in model.regiments do
			if r.s.army == lead or (turn == 2 and r.s.army == model.regiments[1].s.army) then
				fx += r.fx
				fz += r.fz
			end
		end
		if math.abs(fx) + math.abs(fz) > 0.1 then
			break
		end
	end
	local long = math.sqrt(fx * fx + fz * fz)
	return if long > 0.1 then fx / long else 0, if long > 0.1 then fz / long else -1
end

---------------------------------------------------------------------------
-- Picking, moving and drawing lines
---------------------------------------------------------------------------

-- The regiments a row of the planner's list stands for: one, or an army's.
function Stage.chosen(model, id)
	local out = {}
	if type(id) == "string" and id ~= "" then
		local army = string.match(id, `^{WHOLE}(%d)$`)
		-- A click on a regiment's flag is one on the regiment.
		local hit = not army and Army.look_up(id)
		local pole = hit and hit.parent.kind == "object" and hit.parent.id
		for _, r in model.regiments do
			if (army and r.s.army == tonumber(army)) or r.object == id or r.object == pole then
				table.insert(out, r)
			end
		end
	end
	return out
end

function Stage.whole(army: number): string
	return `{WHOLE}{army}`
end

-- The regiment that stands at a place, the nearest when two do.
function Stage.under(model, x: number, z: number, spare: number)
	local best, near = nil, 1e18
	for _, r in model.regiments do
		local hw, hd = Army.block(model, r)
		local dx, dz = x - r.x, z - r.z
		if math.abs(dx * -r.fz + dz * r.fx) <= hw + spare and math.abs(dx * r.fx + dz * r.fz) <= hd + spare then
			local far = dx * dx + dz * dz
			if far < near then
				best, near = r, far
			end
		end
	end
	return best
end

-- Stands the regiments a person moved in the planner, and hasn't kept yet,
-- at their new places in `model`. Answers where each one was, by its id.
function Stage.move(model, moves)
	local was = {}
	for _, one in if type(moves) == "table" then moves else {} do
		local x, z = type(one) == "table" and Say.number(one.x), type(one) == "table" and Say.number(one.z)
		if not x or not z then
			continue
		end
		for _, r in model.regiments do
			if r.object == one.object then
				was[r.object] = { x = r.x, y = r.y, z = r.z, fx = r.fx, fz = r.fz, files = r.s.files }
				r.x, r.z = x, z
				r.fx, r.fz = Say.number(one.fx) or r.fx, Say.number(one.fz) or r.fz
				-- A line drawn for it sets how wide it stands, unless its width
				-- in the game has been changed since.
				local files = Say.whole(one.files)
				if files and one.files_were == r.s.files then
					r.drawn = { files = files, were = r.s.files }
					r.s.files = files
				end
				r.y = Army.ground_y(model, x, z, r.y)
			end
		end
	end
	return was
end

-- Puts those places in the game, as edits.
function Stage.keep(model, was, edits): number
	local n = 0
	for _, r in model.regiments do
		local before = was[r.object]
		if before then
			n += 1
			local files = r.s.files
			r.s.files = before.files
			Army.change(model, r, { files = files }, edits)
			for _, edit in Army.place_edits(model, r) do
				table.insert(edits, edit)
			end
		end
	end
	if n > 0 and not model.three_d then
		Army.face_enemies(model.regiments)
		for _, r in model.regiments do
			if was[r.object] and r.s.fits then
				table.insert(edits, Army.flat_size(model, r))
			end
		end
	end
	return n
end

-- What the planner keeps for the places in `model` now: those it had and
-- those of `regiments`.
local function noted(moves, regiments)
	local out, now = {}, {}
	for _, r in regiments do
		now[r.object] = true
	end
	for _, one in if type(moves) == "table" then moves else {} do
		if type(one) == "table" and not now[one.object] then
			table.insert(out, one)
		end
	end
	local function near(n: number, step: number): number
		return math.floor(n / step + 0.5) * step
	end
	for _, r in regiments do
		table.insert(out, {
			object = r.object, name = Say.cut(r.name or r.object, 60), x = near(r.x, 0.1), z = near(r.z, 0.1),
			fx = near(r.fx, 0.0001), fz = near(r.fz, 0.0001),
			files = r.drawn and r.drawn.files, files_were = r.drawn and r.drawn.were,
		})
	end
	return out
end

-- The places kept, without those of `regiments`.
function Stage.forget(moves, regiments)
	local gone, out = {}, {}
	for _, r in regiments do
		gone[r.object] = true
	end
	for _, one in if type(moves) == "table" then moves else {} do
		if type(one) == "table" and not gone[one.object] then
			table.insert(out, one)
		end
	end
	return out
end

-- How many files wide a regiment is to be for its front to be `wide`
-- metres.
local function files_for(model, r, wide: number): number
	local own = table.clone(r)
	own.s = table.clone(r.s)
	own.s.files = 10
	local hw = Army.block(model, own)
	return math.max(1, math.min(500, Army.soldiers(model, r), math.floor(wide / (hw * 2) * 10 + 0.5)))
end

-- Reads one press or drag on the grass. A click picks the regiment under
-- it. A drag from a regiment takes it along. A drag over open ground is the
-- picked regiment's new front, and a picked army's; with nothing picked it
-- does nothing and is let go of. Answers the values the planner is to keep.
function Stage.order(model, kept, stroke)
	local points = type(stroke) == "table" and stroke.points
	if type(points) ~= "table" or #points == 0 then
		return nil
	end
	local ax, az = flat(model, points[1])
	local bx, bz = flat(model, points[#points])
	local dx, dz = bx - ax, bz - az
	local long = math.sqrt(dx * dx + dz * dz)
	local at = Stage.under(model, ax, az, 1)
	if long < 3 then
		return { unit = if at then at.object else "" }
	end
	local chosen = Stage.chosen(model, kept.unit)
	if at then
		-- A regiment of the army picked takes all of it along.
		local all = if #chosen > 1 and table.find(chosen, at) then chosen else { at }
		for _, r in all do
			r.x += dx
			r.z += dz
		end
		return { unit = if #all > 1 then kept.unit else at.object, moves = noted(kept.moves, all) }
	end
	if #chosen == 0 then
		return { unit = "" }
	end
	-- The front looks to the side of the line the enemy is on.
	local fx, fz = dz / long, -dx / long
	local front = table.clone(chosen[1])
	front.x, front.z = (ax + bx) / 2, (az + bz) / 2
	local ex, ez = Window.enemy_way(model, front)
	if fx * ex + fz * ez < 0 then
		fx, fz = -fx, -fz
	end
	if #chosen == 1 then
		local r = chosen[1]
		local were = if r.drawn then r.drawn.were else r.s.files
		r.s.files = files_for(model, r, long)
		r.drawn = { files = r.s.files, were = were }
		local _, hd = Army.block(model, r)
		r.fx, r.fz = fx, fz
		r.x, r.z = front.x - fx * hd, front.z - fz * hd
	else
		-- A whole army turns and goes with its front.
		local ox, oz, was_x, was_z = Army.front_of(model, chosen)
		local c, s = was_x * fx + was_z * fz, was_x * fz - was_z * fx
		for _, r in chosen do
			local rx, rz = r.x - ox, r.z - oz
			r.x, r.z = front.x + rx * c - rz * s, front.z + rx * s + rz * c
			r.fx, r.fz = r.fx * c - r.fz * s, r.fx * s + r.fz * c
		end
	end
	return { unit = kept.unit, moves = noted(kept.moves, chosen) }
end

-- The last stroke a person made on a view, if any.
function Stage.stroke(pointer)
	local strokes = type(pointer) == "table" and pointer.strokes
	return if type(strokes) == "table" then strokes[#strokes] else nil
end

-- The last place a person clicked on a view, if any.
function Stage.spot(model, pointer): (number?, number?)
	local picked = type(pointer) == "table" and pointer.picked
	local last = type(picked) == "table" and picked[#picked]
	if type(last) ~= "table" or type(last.point) ~= "table" then
		return nil, nil
	end
	return flat(model, last.point)
end

return Stage
