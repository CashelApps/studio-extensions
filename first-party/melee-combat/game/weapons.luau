-- The game's own Weapons: what each one in the Assets tab gives whoever
-- fights with it, and how its model lies in a hand. It reads them and works
-- things out; `layer.luau` puts one in a fighter's hands and `looks.luau`
-- draws it there.
local Weapons = {}

local max, min, sqrt = math.max, math.min, math.sqrt

local KIND = "cashel.melee_combat.weapon"
Weapons.KIND = KIND

-- The fighter's own numbers a weapon takes a share of.
Weapons.SHARES = { power = true, pace = true, reach = true, knock = true }

-- READING --------------------------------------------------------------

-- What this tick has read of the game's Weapons. A running game changes none
-- of them, so a crowd that fights with the same few reads each once a tick.
-- Where every call starts afresh, nothing can be kept here and each reads
-- for itself.
local kept = {}

-- Reads them afresh from here on, as each drawn moment does: somebody may be
-- changing one in the Studio while the game stands still.
function Weapons.forget()
	if not table.isfrozen(kept) then
		kept.tick, kept.by_id, kept.list, kept.numbered = nil, {}, nil, {}
	end
end

local function this_tick()
	if table.isfrozen(kept) then
		return { by_id = {}, numbered = {} }
	end
	local now = game.tick()
	if kept.tick ~= now then
		Weapons.forget()
		kept.tick = now
	end
	return kept
end

-- A Weapon by its id: its fields, which nobody may write to, or nil when the
-- game has no such Weapon.
function Weapons.read(id)
	if type(id) ~= "string" or id == "" then
		return nil
	end
	local by_id = this_tick().by_id
	if by_id[id] == nil then
		local ok, held = pcall(game.data, id, nil, KIND)
		by_id[id] = if ok and type(held) == "table" then held else false
	end
	return by_id[id] or nil
end

-- The ids of every Weapon the game has, in the order of their ids.
function Weapons.list()
	local now = this_tick()
	if now.list == nil then
		local ok, list = pcall(game.data_list, KIND)
		now.list = if ok and type(list) == "table" then list else {}
	end
	return now.list
end

-- What tells one id from another in a number: 0 to 524286.
local function mark_of(id)
	local mark = 0
	for at = 1, #id do
		mark = (mark * 131 + string.byte(id, at)) % 524287
	end
	return mark
end

-- One of the game's Weapons as a number, since a behaviour's state keeps no
-- words: its place in their list and the mark of its id. 0 is none.
function Weapons.number(id)
	local at = table.find(Weapons.list(), id)
	return if at then min(at, 4095) + 4096 * mark_of(id) else 0
end

local function by_number(number)
	local list, mark = Weapons.list(), math.floor(number / 4096)
	local there = list[number % 4096]
	if there and mark_of(there) == mark then
		return there
	end
	for _, id in ipairs(list) do
		if mark_of(id) == mark then
			return id
		end
	end
	return ""
end

-- The id a number stands for, or "" when the game has no such Weapon. It is
-- where it was in the list, unless others were made or thrown away since.
function Weapons.numbered(number)
	if number == 0 then
		return ""
	end
	local known = this_tick().numbered
	if known[number] == nil then
		known[number] = by_number(number)
	end
	return known[number]
end

-- The id of the Weapon a script names by its id or its name, or nil.
function Weapons.find(named)
	if type(named) ~= "string" or named == "" then
		return nil
	end
	local list = Weapons.list()
	if table.find(list, named) then
		return named
	end
	for _, id in ipairs(list) do
		local ok, name = pcall(game.data_name, id, KIND)
		if ok and name == named then
			return id
		end
	end
	return nil
end

-- What a fighter fights with while it holds one: a style and the moves
-- written for it. "own" keeps what the fighter was made with.
function Weapons.fights_as(weapon, style, moves)
	local own = weapon.style == "own"
	if type(weapon.moves) == "string" and string.find(weapon.moves, "%S") then
		return if own then style else weapon.style, weapon.moves
	elseif own then
		return style, moves
	end
	return weapon.style, ""
end

-- HOW IT LIES ----------------------------------------------------------

local function apart(a, b)
	return a[1] - b[1], a[2] - b[2], a[3] - b[3]
end

local function unit(x, y, z)
	local long = sqrt(x * x + y * y + z * z)
	if long < 0.0001 then
		return nil
	end
	return { x / long, y / long, z / long }
end

-- How a Weapon's model lies, all in the model's own space: the `grip` the
-- palm closes on, the way it points from there (`ahead`), the way its sharp
-- side faces (`lead`, square to that), and how far from the grip its edge
-- starts and ends (`from`, `to`), nil while no edge is marked.
function Weapons.lie(weapon)
	local grip = weapon.grip
	local ahead = unit(weapon.forward[1], weapon.forward[2], weapon.forward[3]) or { 0, 1, 0 }
	local ax, ay, az = apart(weapon.edge_from, grip)
	local bx, by, bz = apart(weapon.edge_to, grip)
	local a = ax * ahead[1] + ay * ahead[2] + az * ahead[3]
	local b = bx * ahead[1] + by * ahead[2] + bz * ahead[3]
	-- What is left of the edge's middle once the way it points is taken off
	-- is the side it is on.
	local mid = (a + b) / 2
	local lead = unit((ax + bx) / 2 - ahead[1] * mid, (ay + by) / 2 - ahead[2] * mid, (az + bz) / 2 - ahead[3] * mid)
	if lead == nil then
		-- An edge down the middle, or none: any side does.
		local x, z = 1, 0
		if math.abs(ahead[1]) > 0.9 then
			x, z = 0, 1
		end
		local on = x * ahead[1] + z * ahead[3]
		lead = unit(x - ahead[1] * on, -ahead[2] * on, z - ahead[3] * on)
	end
	local marked = math.abs(b - a) > 0.001
	return {
		grip = grip,
		ahead = ahead,
		lead = lead,
		from = if marked then min(a, b) else nil,
		to = if marked then max(a, b) else nil,
	}
end

-- The pieces of a style's drawn weapon made as long as a Weapon's own edge
-- is, so its swing's streak runs to the tip that is drawn. `drawn` is one of
-- `Poses.WEAPONS`, or nil for a style that fights bare-handed, and `shown`
-- whether the Weapon has a model or a picture to hold: bare hands with
-- neither hold nothing, which is nil.
function Weapons.shape(weapon, lie, drawn, shown)
	if drawn == nil and not shown then
		return nil
	end
	local size = weapon.size
	local tip = if lie.to then lie.to * size else nil
	local function hand(parts)
		if parts == nil then
			return nil
		end
		if tip == nil then
			return parts
		end
		return { { from = (lie.from :: number) * size, to = max(0.05, tip), wide = 0.05, thick = 0.02, of = "steel" } }
	end
	if drawn == nil then
		-- Whatever is shown, it is held like a sword.
		return {
			right = hand({ { from = 0, to = 0.9, wide = 0.05, thick = 0.02, of = "steel" } }),
			points = { -0.32, 0.78, 0.55 },
			hangs = { 0.12, -0.5, 0.85 },
		}
	end
	return { right = hand(drawn.right), left = hand(drawn.left), shield = drawn.shield, points = drawn.points, hangs = drawn.hangs }
end

return Weapons
