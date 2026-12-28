-- A player's command of an army. The mouse and touch pick regiments and give
-- orders on the ground; the battle's screens send the same orders through
-- the control `battle`; and keys do through controls named in KEYS, for the
-- ones the game declares.
local Field = require(game.ReplicatedStorage["cashel-huge_battles-field"])
local Core = require(game.ReplicatedStorage["cashel-huge_battles-core"])
local Marks = require(game.ReplicatedStorage["cashel-huge_battles-marks"])

local max, min, sqrt = math.max, math.min, math.sqrt

-- A drag shorter than this many metres is a click.
local CLICK = 2.5
-- Two clicks this close, seconds, are a double click.
local DOUBLE = 0.35
local LEFT, RIGHT = 1, 2
-- How often, in ticks, it looks which terrain the player is over.
local LAND_EVERY = 30

-- The key controls and what each asks for, as the screens would.
local KEYS = {
	{ "battle_all", { "all" } },
	{ "battle_none", { "none" } },
	{ "battle_hold", { "order", "hold" } },
	{ "battle_charge", { "order", "charge" } },
	{ "battle_withdraw", { "order", "withdraw" } },
	{ "battle_form", { "form", "next" } },
	{ "battle_begin", { "begin" } },
	{ "battle_pause", { "pause" } },
}

-- The controls that look round the field: name, how far right, how far ahead.
local WAYS = { { "left", -1, 0 }, { "right", 1, 0 }, { "forward", 0, 1 }, { "back", 0, -1 }, { "up", 0, 1 }, { "down", 0, -1 } }

-- A bit for each control it asks about, so one number says which of them
-- the game has. The first bit says that it has asked.
local ASKED = 1
local HAS: { [string]: number } = { battle = 2, battle_add = 4 }
do
	local bit = 8
	for _, list in { KEYS, WAYS } do
		for _, one in list do
			HAS[one[1]] = bit
			bit *= 2
		end
	end
end

-- Which of those controls the game has. One it hasn't got is refused, and
-- that costs far more than an answer, so this is asked once.
local function controls(self): number
	local has = ASKED
	for action, bit in HAS do
		if pcall(game.held, self, action) then
			has += bit
		end
	end
	return has
end

-- Asks about a control, if the game has it.
local function asked(has: number, read, self, action: string)
	return if bit32.btest(has, HAS[action]) then read(self, action) else nil
end

-- The player's own regiments that can hear an order, and the enemy's.
local function field_for(army: number)
	local mine, theirs = {}, {}
	local side = Field.side(army)
	local all, b = Field.all()
	for _, r in all do
		if r.army == army then
			mine[#mine + 1] = r
		elseif r.side ~= side then
			theirs[#theirs + 1] = r
		end
	end
	return mine, theirs, b
end

local function at(rs, x: number, z: number)
	local best, least = nil, 3
	for _, r in rs do
		local far = Field.edge(r, x, z)
		if far < least then
			best, least = r, far
		end
	end
	return best
end

local function pick(mine, player: number, wanted)
	local objects, kills, who = {}, {}, {}
	for i, r in mine do
		objects[i], kills[i] = r.object, r.kills
		who[i] = if wanted(r) then player else 0
	end
	if #objects > 0 then
		game.set_many(objects, Field.Regiment.score, kills, who)
	end
end

local function picked_of(mine, player: number)
	local objects = {}
	for _, r in mine do
		if r.picked == player then
			objects[#objects + 1] = r.object
		end
	end
	return objects
end

-- Sends the picked regiments to a place: one goes straight there, several
-- form up on a line across the way they came.
local function march(objects, x: number, z: number, run: boolean)
	Field.with(objects, function(b, r)
		if r ~= b.regiments[#b.regiments] then
			return
		end
		local mx, mz = 0, 0
		for _, one in b.regiments do
			mx += one.x / #b.regiments
			mz += one.z / #b.regiments
		end
		local dx, dz = x - mx, z - mz
		local far = sqrt(dx * dx + dz * dz)
		if #b.regiments == 1 then
			Core.order(r, "march", { x = x, z = z, run = run })
		elseif far > 1 then
			Field.line_up(b.regiments, x, z, dx / far, dz / far, nil, run)
		else
			Field.line_up(b.regiments, x, z, r.fx, r.fz, nil, run)
		end
	end)
end

local function order_all(objects, order: string, said)
	Field.with(objects, function(_, r)
		Core.order(r, order, said)
	end)
end

-- Brings the view to a place on the battle's ground.
local function go_to(self, x: number, z: number)
	local _, y = game.position_xyz(self)
	local battle = Field.battle()
	if battle and Field.flat(battle) then
		game.set_position(self, x, -z)
		return
	end
	game.set_position(self, x, game.terrain_at(x, z) or y, z)
end

-- What the screens and keys ask for: {verb, ...}.
local function answer(self, player: number, army: number, has: number, said)
	local verb = said[1]
	if verb == "begin" then
		if not Field.begin() then
			Field.go_on(army)
		end
		return
	elseif verb == "next" or verb == "again" then
		Field.go_on(army, verb == "again")
		return
	elseif verb == "pause" or verb == "pace" then
		local battle = Field.battle()
		if battle and game.setting(battle, "players_pace", Field.BATTLE) then
			local pace = tonumber(said[2])
			if verb == "pause" then
				pace = if game.get(battle, Field.Battle.pace) == 0 then 100 else 0
			end
			if pace then
				Field.set_pace(pace)
			end
		end
		return
	end
	local mine, theirs = field_for(army)
	if verb == "all" then
		pick(mine, player, function()
			return true
		end)
	elseif verb == "none" then
		pick(mine, player, function()
			return false
		end)
	elseif verb == "pick" and type(said[2]) == "string" then
		local add = said[3] == "add" or asked(has, game.held, self, "battle_add")
		local found, object = pcall(game.find, said[2])
		object = found and object or nil
		if not add then
			-- Asked for again on its own, the view goes to it.
			local others, again = false, nil
			for _, r in mine do
				if r.picked == player then
					others = others or r.object ~= object
					again = if r.object == object then r else again
				end
			end
			if again and not others then
				go_to(self, again.x, again.z)
				return
			end
		end
		pick(mine, player, function(r)
			if r.object == object then
				-- Added a second time, it is let go.
				return not (add and r.picked == player)
			end
			return add and r.picked == player
		end)
	elseif verb == "go" and type(said[2]) == "string" then
		local found, object = pcall(game.find, said[2])
		if found and object then
			local x, y, z = game.position_xyz(object)
			local battle = Field.battle()
			go_to(self, x, if battle and Field.flat(battle) then -y else z)
		end
	elseif verb == "like" then
		local like = {}
		for _, r in mine do
			if r.picked == player then
				like[r.kind] = true
			end
		end
		pick(mine, player, function(r)
			return like[r.kind] == true
		end)
	elseif verb == "form" then
		Field.with(picked_of(mine, player), function(b, r)
			Field.change(b, r, said[2])
		end)
	elseif verb == "order" then
		local objects = picked_of(mine, player)
		if said[2] == "hold" then
			order_all(objects, "hold")
		elseif said[2] == "withdraw" then
			Field.with(objects, function(_, r)
				Core.order(r, "withdraw", { x = r.home_x, z = r.home_z, run = true })
			end)
		elseif said[2] == "charge" or said[2] == "attack" then
			-- With no enemy pointed at, each goes for the nearest.
			Field.with(objects, function(_, r)
				local best, least = nil, math.huge
				for _, c in theirs do
					local far = (c.x - r.x) ^ 2 + (c.z - r.z) ^ 2
					if far < least and c.mode ~= "fleeing" then
						best, least = c, far
					end
				end
				if best then
					Core.order(r, said[2], { target = best.id, run = said[2] == "charge" })
				end
			end)
		end
	end
end

-- Where the pointer is on the battle's ground.
local function ground_under(player: number, flat: boolean)
	local _, x, y, z = game.pick(player)
	if not x then
		return nil
	end
	return x, if flat then -y else z
end

local function pointer(self, player: number, army: number, has: number, time: number)
	local px, _, _, held, pressed, released = game.pointer(player)
	local drag = game.get(self, "commander.drag")
	if not px then
		if drag ~= 0 then
			game.set(self, "commander.drag", 0)
		end
		return
	end
	if drag == 0 and pressed == 0 then
		return
	end
	local battle = Field.battle()
	local flat = Field.flat(battle)
	local x, z = ground_under(player, flat)
	if not x then
		return
	end
	if pressed % 4 ~= 0 and drag == 0 then
		local _, _, _, _, _, _, _, dx, _, dz = game.pick(player)
		local long = if flat or not dx then 0 else sqrt(dx * dx + dz * dz)
		game.set(self, "commander.look", if long > 1e-3 then dx / long else 0, if long > 1e-3 then dz / long else -1)
		game.set(self, "commander.start", x, z)
		game.set(self, "commander.now", x, z)
		game.set(self, "commander.drag", if pressed % 2 == 1 then LEFT else RIGHT)
		return
	end
	game.set(self, "commander.now", x, z)
	local bit = if drag == LEFT then 1 else 2
	if held // bit % 2 == 1 and released // bit % 2 == 0 then
		return
	end

	-- The button came up: a click, or a drag drawn from there to here.
	game.set(self, "commander.drag", 0)
	local sx, sz = game.get(self, "commander.start")
	local dx, dz = x - sx, z - sz
	local far = sqrt(dx * dx + dz * dz)
	local mine, theirs = field_for(army)
	local objects = picked_of(mine, player)
	local last_left, last_right = game.get(self, "commander.clicks")
	local double = time - (if drag == LEFT then last_left else last_right) < DOUBLE
	if drag == LEFT then
		game.set(self, "commander.clicks", time, last_right)
	else
		game.set(self, "commander.clicks", last_left, time)
	end
	local add = asked(has, game.held, self, "battle_add")

	if drag == LEFT and far >= CLICK then
		-- A box as the view sees it: its sides run with the view.
		local lx, lz = game.get(self, "commander.look")
		local ahead, across = dx * lx + dz * lz, dz * lx - dx * lz
		pick(mine, player, function(r)
			local ox, oz = r.x - sx, r.z - sz
			local a, c = ox * lx + oz * lz, oz * lx - ox * lz
			local inside = a >= min(0, ahead) and a <= max(0, ahead) and c >= min(0, across) and c <= max(0, across)
			return inside or (add and r.picked == player)
		end)
		return
	end
	if drag == LEFT then
		local own = at(mine, x, z)
		if own then
			pick(mine, player, function(r)
				if double then
					return r.kind == own.kind
				elseif r == own then
					return not (add and r.picked == player)
				end
				return add and r.picked == player
			end)
			return
		end
		if not game.setting(self, "tap_orders") then
			if not add then
				pick(mine, player, function()
					return false
				end)
			end
			return
		end
	end
	if #objects == 0 then
		return
	end
	if drag == RIGHT and far >= CLICK * 2 then
		-- The line is drawn left to right as the regiments will stand.
		Field.with(objects, function(b, r)
			if r == b.regiments[#b.regiments] then
				Field.line_up(b.regiments, (x + sx) / 2, (z + sz) / 2, dz / far, -dx / far, far, double)
			end
		end)
		return
	end
	local foe = at(theirs, x, z)
	if foe then
		order_all(objects, if double then "charge" else "attack", { target = foe.id, run = double })
	else
		march(objects, x, z, double)
	end
end

-- Moves the player's object, and the view that follows it, over the field.
local function look_round(self, player: number, has: number, dt: number)
	local speed = game.setting(self, "pan_speed")
	if speed == 0 then
		return
	end
	-- The stick is a pad's or a touch stick's; keys are the game's controls
	-- of these names, in a 3D game's words or a flat one's.
	local right, ahead = game.stick(self)
	for _, way in WAYS do
		if asked(has, game.held, self, way[1]) then
			right, ahead = right + way[2], ahead + way[3]
		end
	end
	right, ahead = max(-1, min(1, right)), max(-1, min(1, ahead))
	if game.setting(self, "edge_pan") then
		local x, y, width = game.pointer(player)
		if x then
			right += if x < 12 then -1 elseif x > width - 12 then 1 else 0
			ahead += if y < 12 then 1 elseif y > 708 then -1 else 0
		end
	end
	if right == 0 and ahead == 0 then
		return
	end
	local x, y, z = game.position_xyz(self)
	local cx, cz = game.get(self, "commander.centre")
	local far = game.setting(self, "bounds")
	local step = speed * dt
	local battle = Field.battle()
	if battle and Field.flat(battle) then
		game.set_position(self, max(cx - far, min(cx + far, x + right * step)), max(-cz - far, min(-cz + far, y + ahead * step)))
		return
	end
	local _, _, _, qx, qy, qz, qw = game.camera_cframe(player)
	local lx, lz = 0, -1
	local fx, fz = -2 * (qx * qz + qw * qy), 2 * (qx * qx + qy * qy) - 1
	local long = sqrt(fx * fx + fz * fz)
	if long > 1e-3 then
		lx, lz = fx / long, fz / long
	end
	x = max(cx - far, min(cx + far, x + (lx * ahead - lz * right) * step))
	z = max(cz - far, min(cz + far, z + (lz * ahead + lx * right) * step))
	game.set_position_xyz(self, x, game.terrain_at(x, z) or y, z)
end

function on_tick(self, dt)
	local player = game.player(self)
	local battle = Field.battle()
	if not player or not battle then
		return
	end
	local has = game.get(self, "commander.controls")
	local first = has == 0
	if first then
		local x, y, z = game.position_xyz(self)
		game.set(self, "commander.centre", x, if Field.flat(battle) then -y else z)
		has = controls(self)
		local at, levels = Field.level()
		if at > 0 then
			game.set(self, "commander.level", at, #levels)
		end
		game.set(self, "commander.controls", has)
	end
	if (first or game.tick() % LAND_EVERY == 0) and not Field.flat(battle) then
		local x, _, z = game.position_xyz(self)
		local _, _, _, _, _, _, land = game.terrain_at(x, z)
		game.set(self, "commander.land", if land then land + 1 else 0)
	end
	local army = game.setting(self, "army")
	look_round(self, player, has, dt)
	local said = asked(has, game.pressed_with, self, "battle")
	if said and #said > 0 then
		answer(self, player, army, has, said)
	end
	for _, key in KEYS do
		if asked(has, game.pressed, self, key[1]) then
			answer(self, player, army, has, key[2])
		end
	end
	pointer(self, player, army, has, game.time())
	local count = 0
	local list = Field.with_part(Field.Regiment.part)
	if #list > 0 then
		local _, pickers = game.get_many(list, Field.Regiment.score)
		for _, who in pickers do
			if who == player then
				count += 1
			end
		end
	end
	game.set(self, "commander.picked", count)
end

-- The box or the line a player is drawing, on the ground.
function on_show(objects)
	for _, self in objects do
		local drag = game.get(self, "commander.drag")
		if drag ~= 0 and game.setting(self, "marks", "cashel.huge_battles.commander") then
			local ax, az = game.get(self, "commander.start")
			local bx, bz = game.get(self, "commander.now")
			local _, floor = game.position_xyz(self)
			local ground = Marks.ground(game.get(self, "commander.land"), floor)
			local dx, dz = bx - ax, bz - az
			local far = sqrt(dx * dx + dz * dz)
			if drag == RIGHT and far >= CLICK * 2 then
				Marks.block((ax + bx) / 2, (az + bz) / 2, ground, dz / far, -dx / far, far / 2, 0.6, true, 0.45, 0.85, 1)
			elseif drag == LEFT and far >= CLICK then
				local lx, lz = game.get(self, "commander.look")
				local a = dx * lx + dz * lz
				local px, pz = ax + lx * a, az + lz * a
				local qx, qz = bx - lx * a, bz - lz * a
				local pieces = max(1, min(12, math.ceil(far / 10)))
				Marks.line(ax, az, px, pz, ground, pieces, 0.25, 1, 1, 1)
				Marks.line(px, pz, bx, bz, ground, pieces, 0.25, 1, 1, 1)
				Marks.line(bx, bz, qx, qz, ground, pieces, 0.25, 1, 1, 1)
				Marks.line(qx, qz, ax, az, ground, pieces, 0.25, 1, 1, 1)
			end
		end
	end
end
