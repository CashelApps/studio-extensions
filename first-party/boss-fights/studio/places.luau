-- Where a fight is fought: the arena's space, the walls that shut it and the
-- posts that mark it out.
local Game = require("./game")

local Places = {}

local pi = math.pi
Places.COLOUR = "#FF7A3D"

-- One solid piece of an arena.
local function piece(edits, look, id, name, x, y, z, wide, tall, deep, turn, colour)
	edits[#edits + 1] = Game.create(id, name, { scene = look.scene })
	edits[#edits + 1] = Game.at(look, id, x, y, z)
	edits[#edits + 1] = Game.sized(look, id, wide, tall, deep)
	if look.three_d then
		edits[#edits + 1] = Game.set(id, "shape", { text = "box" })
		if turn ~= 0 then
			edits[#edits + 1] = Game.set(id, "rotation", { vector3 = { 0, turn, 0 } })
		end
	elseif turn ~= 0 then
		edits[#edits + 1] = Game.set(id, "rotation", { number = turn })
	end
	if colour then
		edits[#edits + 1] = Game.set(id, "colour", { colour = colour })
	end
end

-- Red, green and blue of `#rrggbb` as light, 0 to 1 each.
local function light(colour)
	local out = {}
	for i = 1, 3 do
		local v = (tonumber(string.sub(colour, i * 2, i * 2 + 1), 16) or 128) / 255
		v = v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
		out[i] = math.floor(v * 10000 + 0.5) / 10000
	end
	return out
end

-- Makes an arena round a place on the ground. `one` has its `id`, `name`,
-- `fight`, `x, y, z`, `wide`, `deep`, `round`, `walls`, `colour`
-- (`#rrggbb`), `starts` and `again`. It answers the ids of its walls.
function Places.arena(edits, look, one)
	local id = one.id
	local x, y, z = one.x, one.y, one.z
	local wide, deep = one.wide, one.deep
	local hx, hz = wide / 2, deep / 2
	local walls, colour = {}, string.lower(one.colour or Places.COLOUR)
	local stone = "#4a4a55ff"
	local tall = look.world == "side" and math.max(8, deep) or 9

	edits[#edits + 1] = Game.create(id, one.name, { scene = look.scene })
	if look.three_d then
		edits[#edits + 1] = Game.at(look, id, x, y + tall / 2, z)
		edits[#edits + 1] = Game.sized(look, id, wide, tall, deep)
		edits[#edits + 1] = Game.set(id, "shape", { text = "box" })
	elseif look.world == "side" then
		edits[#edits + 1] = Game.at(look, id, x, y + tall / 2)
		edits[#edits + 1] = Game.sized(look, id, wide, tall)
	else
		edits[#edits + 1] = Game.at(look, id, x, y)
		edits[#edits + 1] = Game.sized(look, id, wide, deep)
	end
	edits[#edits + 1] = Game.set(id, "body", { text = "none" })
	edits[#edits + 1] = Game.set(id, "visible", { bool = false })

	if one.walls and look.three_d then
		local rgb = light(colour)
		edits[#edits + 1] = {
			edit = "set_material", material = "arena-wall",
			definition = {
				name = "Arena wall", type = "basic", colour = "#ffffffe6", shader = Game.BARRIER, double_sided = true,
				uniforms = { tint = { rgb[1], rgb[2], rgb[3], 1 } },
			},
		}
	end
	local function wall(n, wx, wz, long, turn)
		local wall_id = id .. "-wall-" .. n
		walls[#walls + 1] = wall_id
		if look.three_d then
			piece(edits, look, wall_id, "Arena wall " .. n, wx, y + 2.3, wz, long, 5, 0.3, turn)
			edits[#edits + 1] = Game.set(wall_id, "body", { text = "static" })
			edits[#edits + 1] = Game.set(wall_id, "material", { material = "arena-wall" })
			edits[#edits + 1] = Game.set(wall_id, "cast_shadow", { bool = false })
		elseif look.world == "side" then
			piece(edits, look, wall_id, "Arena wall " .. n, wx, y + tall / 2, 0, 0.4, tall, 0, 0, colour .. "a6")
			edits[#edits + 1] = Game.set(wall_id, "body", { text = "fixed" })
		else
			piece(edits, look, wall_id, "Arena wall " .. n, wx, wz, 0, long, 0.35, 0, turn, colour .. "d0")
			edits[#edits + 1] = Game.set(wall_id, "body", { text = "fixed" })
		end
	end
	local function post(n, px, pz)
		local post_id = id .. "-post-" .. n
		if look.three_d then
			piece(edits, look, post_id, "Arena post " .. n, px, y + 1.4, pz, 0.8, 3.4, 0.8, 0, stone)
			edits[#edits + 1] = Game.set(post_id, "body", { text = "static" })
			piece(edits, look, post_id .. "-lamp", "Arena lamp " .. n, px, y + 3.3, pz, 0.5, 0.4, 0.5, 45, colour .. "ff")
			edits[#edits + 1] = Game.set(post_id .. "-lamp", "body", { text = "none" })
			edits[#edits + 1] = Game.set(post_id .. "-lamp", "glow_strength", { number = 1 })
		elseif look.world == "side" then
			piece(edits, look, post_id, "Arena post " .. n, px, y + 1.5, 0, 0.5, 3, 0, 0, stone)
			edits[#edits + 1] = Game.set(post_id, "body", { text = "none" })
		else
			piece(edits, look, post_id, "Arena post " .. n, px, pz, 0, 0.8, 0.8, 0, 0, stone)
			edits[#edits + 1] = Game.set(post_id, "body", { text = "fixed" })
		end
	end

	-- What a flat game seen from above calls y, a 3D one calls z.
	local cz = look.three_d and z or y
	if look.world == "side" then
		for n, side in ipairs({ -1, 1 }) do
			post(n, x + side * hx, 0)
			if one.walls then
				wall(n, x + side * hx, 0, 0, 0)
			end
		end
	elseif one.round then
		local sides = math.max(8, math.min(14, math.floor((hx + hz) * pi / 6 + 0.5)))
		-- A gap between two posts faces the way the players come from, never a
		-- post to walk into.
		local first = (look.three_d and pi / 2 or -pi / 2) - pi / sides
		for n = 1, sides do
			local a, b = first + (n - 1) * 2 * pi / sides, first + n * 2 * pi / sides
			local ax, az = x + math.cos(a) * hx, cz + math.sin(a) * hz
			local bx, bz = x + math.cos(b) * hx, cz + math.sin(b) * hz
			local dx, dz = bx - ax, bz - az
			local turn = math.deg(math.atan2(dz, dx))
			post(n, ax, az)
			if one.walls then
				-- A turn about y goes the other way from one on the flat.
				wall(n, (ax + bx) / 2, (az + bz) / 2, math.sqrt(dx * dx + dz * dz), look.three_d and -turn or turn)
			end
		end
	else
		for n, at in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
			post(n, x + at[1] * hx, cz + at[2] * hz)
		end
		if one.walls then
			wall(1, x, cz - hz, wide, 0)
			wall(2, x, cz + hz, wide, 0)
			wall(3, x - hx, cz, deep, 90)
			wall(4, x + hx, cz, deep, 90)
		end
	end

	Game.behave(edits, id, "arena", Game.ARENA, {
		fight = { text = one.fight },
		gates = { text = table.concat(walls, " ") },
		gate_way = { text = one.walls and "fade" or "auto" },
		round = { bool = one.round == true },
		starts = { text = one.starts or "enter" },
		again = { bool = one.again == true },
	})
	return walls
end

-- Where to put something new: at `given.x, y, z`, on the object named, or
-- `ahead` metres before the first player. It answers a place on the ground.
function Places.find(look, given, ahead)
	local x, y, z
	local on = given.object and Game.object(given.object)
	if given.object and not on then
		error("This game has no object called " .. given.object .. ".", 0)
	end
	if type(given.x) == "number" or type(given.y) == "number" or type(given.z) == "number" then
		local player = look.players[1]
		x, y, z = given.x or 0, given.y or (player and player.y) or 0, given.z or 0
	elseif on then
		x, y, z = on.x or 0, on.y or 0, on.z or 0
	else
		local player = look.players[1]
		x, y, z = player and player.x or 0, player and player.y or 0, player and player.z or 0
		if look.world == "ground" then
			z = z - ahead
		elseif look.world == "top" then
			y = y + ahead
		else
			x = x + ahead
		end
	end
	local ground = Game.ground(look, x, y, z)
	if not ground then
		-- Nothing under it: as high as the player's feet.
		local player = look.players[1]
		ground = player and Game.ground(look, player.x or 0, player.y or 0, player.z or 0) or y
	end
	return x, ground, z
end

-- The colour an arena was made with: its lamps', or its walls' in 2D.
local function lit(look, arena)
	local one = Game.node(Game.object(arena.id .. (look.three_d and "-post-1-lamp" or "-wall-1"), {}))
	return one and type(one.colour) == "string" and string.find(one.colour, "^#%x%x%x%x%x%x") and string.sub(one.colour, 1, 7) or nil
end

-- How big an arena is across and deep, from its object.
function Places.size(look, arena)
	local size = arena.node and (look.three_d and arena.node.scale or arena.node.size)
	if type(size) ~= "table" then
		return 20, 20
	end
	return tonumber(size[1]) or 20, tonumber(look.three_d and size[3] or size[2]) or 20
end

-- What the window's fields hold of a fight's arena, by the words of
-- `make_arena`: the one it has, or what a new one starts as.
Places.WORDS = { "wide", "deep", "round", "walls", "colour", "starts", "again" }
function Places.read(look, fight)
	local arena = fight ~= "" and Game.arena(fight)
	if not arena then
		return { wide = 24, deep = look.world == "side" and 10 or 24, round = true, walls = true, colour = Places.COLOUR, starts = "enter", again = false }
	end
	local wide, deep = Places.size(look, arena)
	local settings = arena.settings
	return {
		wide = math.floor(wide * 10 + 0.5) / 10, deep = math.floor(deep * 10 + 0.5) / 10, round = settings.round == true,
		walls = (settings.gates or "") ~= "", colour = string.upper(lit(look, arena) or Places.COLOUR),
		starts = Game.given(settings.starts) or "enter", again = settings.again == true,
	}
end

-- Where the nth object that is only copied waits: beside the fight's arena,
-- or beside the first player where there is none.
function Places.aside(look, fight, n)
	local arena = Game.arena(fight)
	local x, y, z, half = 0, 0, 0, 10
	if arena then
		local wide, deep = Places.size(look, arena)
		x, y, z, half = arena.x or 0, arena.y or 0, arena.z or 0, wide / 2
		if look.world == "side" then
			y = y - deep / 2
		end
	elseif look.players[1] then
		x, y, z = look.players[1].x or 0, look.players[1].y or 0, look.players[1].z or 0
	end
	x = x + half + 6 + (n - 1) * 3
	return x, look.world == "top" and y or Game.ground(look, x, y, z) or y, z
end

-- Makes a fight's arena, or the one it has anew: where it stood, round who
-- waits there for the fight, or before the first player, unless `args` say
-- where. It answers how wide it is, whether there was one, whether it has
-- walls, and its middle on the ground.
function Places.remake(edits, look, fight, id, args, handed)
	local old = Game.arena(id)

	-- Where the old one stood, unless a new place is given.
	local wide = math.max(4, math.min(200, tonumber(args.wide) or (old and (Places.size(look, old))) or 24))
	local deep = tonumber(args.deep)
	if not deep then
		local _, was = Places.size(look, old or {})
		deep = old and was or look.world == "side" and 10 or wide
	end
	deep = math.max(3, math.min(200, deep))
	local picked = type(args.pointer) == "table" and type(args.pointer.picked) == "table" and args.pointer.picked or {}
	local point = type(picked[#picked]) == "table" and picked[#picked].point
	local on = Game.given(args.object) or Game.given(handed.object)
	local x, y, z
	if type(point) == "table" then
		x, y, z = Places.find(look, { x = point[1] or point.x, y = point[2] or point.y, z = point[3] or point.z }, 0)
	elseif old and not on and args.x == nil and args.y == nil and args.z == nil then
		x, y, z = old.x or 0, old.y or 0, old.z or 0
		if look.three_d then
			y -= 4.5
		elseif look.world == "side" then
			local _, was = Places.size(look, old)
			y -= was / 2
		end
	else
		local leads
		for _, one in ipairs(Game.placed(Game.FIGHTER)) do
			if not leads and not one.template and one.settings.fight == id then
				leads = one
			end
		end
		if leads and not on and args.x == nil and args.y == nil and args.z == nil then
			-- Round whoever waits there for the fight.
			x, z = leads.x or 0, leads.z or 0
			y = look.world == "top" and (leads.y or 0) or Game.ground(look, x, leads.y or 0, z, leads.id) or leads.y or 0
		else
			x, y, z = Places.find(look, { object = on, x = args.x, y = args.y, z = args.z }, tonumber(args.ahead) or wide / 2 + 5)
		end
	end

	local settings = old and old.settings or {}
	local taken = {}
	local colour = Game.given(args.colour) and string.sub(args.colour, 1, 7) or old and lit(look, old)
	if old then
		edits[#edits + 1] = { edit = "delete_objects", objects = Game.pieces(old) }
	end
	local walls = args.walls
	if walls == nil then
		walls = old == nil or (settings.gates or "") ~= ""
	end
	local arena_id = old and old.id or Game.new_id(string.gsub(id, "_", "-") .. "-arena", taken)
	local round = args.round
	if round == nil then
		round = old == nil or settings.round == true
	end
	local starts = Game.given(args.starts) or settings.starts or "enter"
	Places.arena(edits, look, {
		id = arena_id, name = fight.name .. ": arena", fight = id, x = x, y = y, z = z, wide = wide, deep = deep, round = round,
		walls = walls, colour = colour,
		starts = starts, again = args.again == true or args.again == nil and settings.again == true,
	})
	return wide, old ~= nil, walls, x, y, z, starts
end

return Places
