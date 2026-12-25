-- Somebody to fight, for the live views of the window: a double of the
-- game's own player that nobody plays. It looks and walks as the player
-- does, has as long to react, and walks out of a warning by the shortest
-- way, or stands still to show what a hit does. It lives on the view's copy
-- of the game and is never put into the game itself.
local Figures = require("./figures")
local Game = require("./game")
local Json = require("./json")

local StandIn = {}

StandIn.ID = "boss-fights-stand-in"
StandIn.SCRIPT = "boss-fights-stand-in"
-- The side the double is on: the last one there is, which no game gives
-- anybody. A fighter told to fight other teams goes for the double and
-- leaves the real player alone.
local TEAM = 9999
local HEALTH = 999

-- What the double does on each tick. The numbers above it are its own.
local SOURCE = [[
local Stage = require(game.ReplicatedStorage["cashel-boss_fights-stage"])
local Rules = Stage.Rules
local mark = Stage.bf_mark
local abs, cos, sin, sqrt, floor, huge = math.abs, math.cos, math.sin, math.sqrt, math.floor, math.huge
local KEPT = "boss-fights.stand-in"

local WAYS = {}
for i = 0, 23 do
	WAYS[i + 1] = { cos(i * math.pi / 12), sin(i * math.pi / 12) }
end

-- The warnings on the ground that a player has had time to see, and how many
-- there are at all.
local function warnings(now, react, world)
	local seen, all = {}, 0
	for _, o in ipairs(Stage.all("bf_mark")) do
		local form = game.get(o, mark.form)
		local show = game.get(o, mark.when)
		local _, over = game.get(o, mark.ends)
		if form > 0 and now >= show and now <= over then
			all = all + 1
			if now >= show + react then
				local m = { form = form, turn = game.get(o, mark.turn) }
				m.outer, m.inner = game.get(o, mark.size)
				m.angle, m.length = game.get(o, mark.reach)
				m.width = game.get(o, mark.width)
				m.x, m.y = Stage.place(o, world)
				m.c, m.s = cos(m.turn), sin(m.turn)
				local _, stage = game.get(o, mark.place)
				if world == Stage.GROUND and stage > 0 and (form == Stage.FORM.line or form == Stage.FORM.shot) then
					-- A long one lies by its middle, and starts at its near end.
					m.x, m.y = m.x - m.c * m.length / 2, m.y - m.s * m.length / 2
				end
				seen[#seen + 1] = m
			end
		end
	end
	return seen, all
end

-- Whether a spot is in any of them.
local function caught(list, x, y)
	for _, m in ipairs(list) do
		local dx, dy = x - m.x, y - m.y
		if m.form >= Stage.FORM.shot then
			local along, across = dx * m.c + dy * m.s, abs(dy * m.c - dx * m.s)
			if along > -0.5 and along < m.length and across < m.width / 2 + 0.6 then
				return true
			end
		elseif Rules.inside(Stage.SHAPE[m.form], m.outer, m.inner, m.angle, m.length, m.width, m.turn, dx, dy, 0.3) then
			return true
		end
	end
	return false
end

-- The nearest spot outside them all.
local function way_out(list, x, y, world)
	for k = 1, 40 do
		for i = 1, 24 do
			if world ~= Stage.SIDE or i == 1 or i == 13 then
				local tx, ty = x + WAYS[i][1] * k * 0.4, y + WAYS[i][2] * k * 0.4
				if not caught(list, tx, ty) then
					return tx, ty
				end
			end
		end
	end
	return nil
end

-- Where it stands between two attacks: as far from the fighter as it was
-- asked to, on the side that keeps them both in the picture.
local function home(x, y, world)
	local fighter = not STAYS and game.find(FIGHTER)
	if not fighter then
		return HOME_X, HOME_Y
	end
	local fx, fy = Stage.place(fighter, world)
	local best, bx, by = huge, HOME_X, HOME_Y
	for i = 1, 24 do
		if world ~= Stage.SIDE or i == 1 or i == 13 then
			local tx, ty = fx + WAYS[i][1] * FAR, world == Stage.SIDE and y or fy + WAYS[i][2] * FAR
			local off = sqrt((tx - MID_X) ^ 2 + (ty - MID_Y) ^ 2) + 0.1 * sqrt((tx - x) ^ 2 + (ty - y) ^ 2)
			if off < best then
				best, bx, by = off, tx, ty
			end
		end
	end
	return bx, by
end

local function walk(me, x, y, height, tx, ty, dt, world)
	local wx, wy = Stage.way(me, x, y, height, tx, ty, world)
	if not wx then
		Stage.halt(me, x, y, world)
	elseif Stage.walks(me, world) then
		game.walk_toward(me, wx, wy, SPEED)
	else
		Stage.go(me, x, y, wx, wy, SPEED, dt, world)
	end
	if world ~= Stage.GROUND then
		Stage.face(me, math.atan2(ty - y, tx - x), world)
	end
end

function on_tick(self, dt)
	local world = Stage.world()
	local x, y, height = Stage.place(self, world)
	local now, rate = game.tick(), game.tick_rate()
	local s = game.kept(KEPT) or { glow = 0 }
	if s.glow > 0 and now >= s.glow then
		s.glow = 0
		pcall(game.set_glow, self, nil)
	end
	local seen, all = warnings(now, floor(REACT * rate + 0.5), world)
	if WALKS and #seen > 0 and caught(seen, x, y) and not (s.x and not caught(seen, s.x, s.y)) then
		s.x, s.y = way_out(seen, x, y, world)
	end
	if all == 0 then
		if s.x then
			s.x, s.y = nil, nil
			s.calm = now + floor(0.4 * rate)
		end
		if now >= (s.calm or 0) then
			-- It holds one spot until the next attack, so it isn't always on
			-- its way to a better one.
			if not s.hx or s.moved then
				s.hx, s.hy = home(x, y, world)
				s.moved = nil
			end
		end
	else
		s.moved = true
	end
	local tx, ty = s.x, s.y
	if not tx and all == 0 and s.hx and now >= (s.calm or 0) then
		tx, ty = s.hx, s.hy
	end
	local far = tx and sqrt((tx - x) ^ 2 + (world == Stage.SIDE and 0 or (ty - y) ^ 2)) or 0
	if far > (s.going and 0.12 or 0.35) then
		s.going = true
		walk(self, x, y, height, tx, ty, dt, world)
	else
		if s.going or not s.stood then
			s.going, s.stood = nil, true
			Stage.halt(self, x, y, world)
		elseif not Stage.walks(self, world) then
			Stage.push_along(self, 0, 0, world)
		end
		local fighter = game.find(FIGHTER)
		if fighter then
			local fx, fy = Stage.place(fighter, world)
			Stage.face(self, math.atan2(fy - y, fx - x), world, 0.12)
		end
	end
	game.keep(KEPT, s)
end

function on_event(self, name, source)
	if name ~= "damaged" then
		return
	end
	-- What a hit looks like, whatever the game itself does about one.
	local s = game.kept(KEPT) or { glow = 0 }
	s.glow = game.tick() + floor(0.3 * game.tick_rate())
	game.keep(KEPT, s)
	pcall(game.set_glow, self, 6, 1, 0.12, 0.08)
	pcall(game.react, self, "stagger", nil, 1)
end
]]

local function number(v)
	return string.format("%.3f", v)
end

-- The double's script. `one` says how it plays: `react` and `speed`, whether
-- it `walks` out of a warning, the `fighter` it faces, how `far` from it
-- they stand, where they start (`x`, `y`, flat), whether they always come
-- back to that very spot (`stays`) and the middle of the picture (`mid_x`,
-- `mid_y`).
function StandIn.source(one)
	local lines = {
		`local REACT, SPEED, WALKS, STAYS = {number(one.react)}, {number(one.speed)}, {tostring(one.walks)}, {tostring(one.stays == true)}`,
		`local FIGHTER, FAR = "{one.fighter}", {number(one.far)}`,
		`local HOME_X, HOME_Y, MID_X, MID_Y = {number(one.x)}, {number(one.y)}, {number(one.mid_x)}, {number(one.mid_y)}`,
	}
	return table.concat(lines, "\n") .. "\n" .. SOURCE
end

-- The number of the double's side, in a game that keeps sides already or in
-- one that is given them for the view.
function StandIn.side(edits)
	local found = studio.query_game({ ask = "text", text = '"team": {', limit = 40 }).lines
	for _, line in ipairs(found or {}) do
		local at = string.match(line, "^game%.json:(%d+) ")
		if at then
			local text = studio.read_game_file({ path = "game.json", offset = tonumber(at), limit = 200 }).content or ""
			local open = string.find(text, "{", 1, true)
			local team = open and Json.read(text, open)
			local fields = type(team) == "table" and type(team.fields) == "table" and team.fields
			local number = fields and fields.number
			if type(number) == "table" and number.type == "int" then
				return math.min(TEAM, tonumber(number.max) or TEAM)
			elseif fields then
				error("This game's own `team` has no whole number in it, so nobody can be put on another side here.", 0)
			end
		end
	end
	edits[#edits + 1] = {
		edit = "declare_state", component = "team",
		declaration = {
			label = "Team",
			fields = { number = { label = "Number", kind = { kind = "int", min = 0, max = TEAM }, default = { int = 0 } } },
		},
	}
	return TEAM
end

-- Puts an object that carries a team on one.
function StandIn.team(id, number)
	return {
		edit = "set_setting", target = { on = "state", object = id, component = "team", field = "number" }, value = { int = number },
	}
end

-- What walks a body, in each kind of game.
local MOVES = { ["character.move"] = true, ["platformer.move"] = true, ["topdown.move"] = true }

-- Puts the double at a place on the ground, `lift` above it. It is a copy of
-- the game's player with only what they need to be seen, walk and be hit,
-- or a plain capsule where the game has no player. Answers its id.
function StandIn.make(edits, look, x, y, z, taken)
	local player = look.players[1]
	local node = player and Game.node(player)
	local id, had = nil, {}
	if node then
		id = Figures.next_id(player.id, taken)
		edits[#edits + 1] = { edit = "duplicate_objects", objects = { player.id } }
		edits[#edits + 1] = { edit = "rename_object", object = id, name = "Somebody to fight" }
		edits[#edits + 1] = Game.set(id, "player", { int = 0 })
		local lift = 0
		if look.world ~= "top" then
			local under = Game.ground(look, player.x or 0, player.y or 0, player.z or 0, player.id)
			lift = under and math.max(0, math.min(20, (player.y or 0) - under)) or 0
		end
		edits[#edits + 1] = Game.at(look, id, x, y + lift, z)
		local ids = {}
		for at in pairs(type(node.behaviours) == "table" and node.behaviours or {}) do
			ids[#ids + 1] = at
		end
		table.sort(ids)
		for _, at in ipairs(ids) do
			local kind = node.behaviours[at].type or ""
			if kind == "health" and not had.health then
				had.health = at
			elseif look.three_d and MOVES[kind] and not had.move then
				had.move = at
			elseif not string.find(kind, "anim") and not string.find(kind, "sprite") then
				-- What only shows it, such as a sprite's or a model's
				-- animation, stays; whatever else the player does goes.
				edits[#edits + 1] = { edit = "detach_behaviour", object = id, behaviour = at }
			end
		end
		had.team = type(node.state) == "table" and node.state.team ~= nil
		had.points = type(node.state) == "table" and node.state.health ~= nil
	else
		id = Game.new_id(StandIn.ID, taken)
		edits[#edits + 1] = Game.create(id, "Somebody to fight", { scene = look.scene })
		if look.three_d then
			edits[#edits + 1] = Game.set(id, "shape", { text = "capsule" })
			edits[#edits + 1] = Game.sized(look, id, 0.6, 0.9, 0.6)
			edits[#edits + 1] = Game.at(look, id, x, y + 0.9, z)
		else
			edits[#edits + 1] = Game.sized(look, id, 0.8, look.world == "side" and 1.6 or 0.8)
			edits[#edits + 1] = Game.at(look, id, x, y + (look.world == "side" and 0.8 or 0))
		end
		edits[#edits + 1] = Game.set(id, "colour", { colour = "#6fb7ffff" })
	end
	taken[id] = true
	if look.three_d then
		edits[#edits + 1] = Game.set(id, "body", { text = "kinematic" })
		if node and not node.shape and not node.collider and not (type(node.bind) == "table" and node.bind.model) then
			-- A player with nothing to see or to stand on yet.
			edits[#edits + 1] = Game.set(id, "shape", { text = "capsule" })
			edits[#edits + 1] = Game.sized(look, id, 0.6, 0.9, 0.6)
			edits[#edits + 1] = Game.at(look, id, x, y + 0.9, z)
		end
		-- It turns to where it walks, whichever way the player's camera looks.
		Game.behave(edits, id, "move", "character.move", { facing = { text = "movement" } }, had.move)
	else
		edits[#edits + 1] = Game.set(id, "body", { text = "dynamic" })
		edits[#edits + 1] = Game.set(id, "fixed_rotation", { bool = true })
	end
	Game.behave(edits, id, "health", "health", {
		most = { int = HEALTH }, safe_time = { number = 0 }, when_out = { text = "stay" },
	}, had.health)
	if had.points then
		edits[#edits + 1] = {
			edit = "set_setting", target = { on = "state", object = id, component = "health", field = "points" }, value = { int = HEALTH },
		}
	end
	if not had.team then
		edits[#edits + 1] = { edit = "attach_state", component = "team", object = id }
	end
	edits[#edits + 1] = StandIn.team(id, look.side)
	return id
end

-- Gives the double its script, once everything it is told is known.
function StandIn.plays(edits, id, one)
	edits[#edits + 1] = { edit = "replace_script", script = StandIn.SCRIPT, source = StandIn.source(one), language = "luau" }
	edits[#edits + 1] = { edit = "use_script", object = id, script = StandIn.SCRIPT }
end

-- Both at once, at a place on the flat ground that lies `ground` high.
function StandIn.put(edits, look, x, y, ground, one)
	one.x, one.y = x, y
	local id = StandIn.make(edits, look, x, look.three_d and ground or y, look.three_d and y or 0, look.taken)
	StandIn.plays(edits, id, one)
	return id
end

return StandIn
