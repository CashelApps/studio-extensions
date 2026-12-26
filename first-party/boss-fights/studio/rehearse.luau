-- Plays the fighter that is open in the window on a copy of the game, for
-- the live views of its pages: one attack over and over (`attack`), the
-- fighter in one phase of its fight (`phase`), how near it keeps to a player
-- (`fighter`), or everybody of a fight taking turns (`fight`). It is the
-- game's own fighter, in the game's own scene, with the game's own player
-- copied for it to fight, so what is seen is what players will get. What the
-- window's fields hold counts, saved or not. Nothing here is ever kept.
local Figures = require("./figures")
local Game = require("./game")
local Places = require("./places")
local Rules = require("../game/rules")
local StandIn = require("./stand_in")
local View = require("./view")
local Window = require("./window")

local pi, cos, sin, abs, max, min = math.pi, math.cos, math.sin, math.abs, math.max, math.min
-- The most fighters that come on at once in a view, to keep it readable.
local MOST = 8
-- A ring wider than this is left out: it would push everything else small.
local WIDEST = 14

local function tidy(v)
	return Rules.tidy(math.floor(v * 10 + 0.5) / 10)
end

-- A place on the flat ground as the game's own axes have it.
local function point(look, x, y, height)
	return look.three_d and { x, height, y } or { x, y, 0 }
end
local function flat(look, one)
	return one.x or 0, look.three_d and (one.z or 0) or (one.y or 0), look.three_d and (one.y or 0) or 0
end

---------------------------------------------------------------------------
-- The book, for the view alone
---------------------------------------------------------------------------

-- What every fighter of the view shares: a hit is seen, never counted, and
-- it sees whoever stands in front of it.
local function gentle(raw)
	for _, attack in ipairs(raw.attacks or {}) do
		attack.damage = min(1, tonumber(attack.damage) or 10)
	end
	raw.sight = max(tonumber(raw.sight) or 12, 40)
end

-- One attack and nothing else, again as soon as whoever got out of it is
-- back where they stood.
local function only_attack(raw, attack, player, walks)
	local kept
	for _, one in ipairs(raw.attacks or {}) do
		kept = kept or (one.id == attack.id and one or nil)
	end
	kept = kept or { id = attack.id }
	local back = walks and 2 * Rules.way_out(attack) / player.speed or 0
	kept.near, kept.far, kept.weight = 0, 200, 1
	kept.next, kept.phases = nil, nil
	kept.cooldown = min(120, attack.rest + 1.2 + min(back, 4))
	raw.attacks, raw.phases = { kept }, nil
	raw.role = "boss"
end

-- From its first moment in the phase that is open.
local function in_phase(raw, n)
	for i, phase in ipairs(raw.phases or {}) do
		if i <= n then
			phase.at = 1
		end
		if i < n then
			phase.roar, phase.call, phase.count = nil, nil, nil
		end
	end
end

---------------------------------------------------------------------------
-- The scene, for the view alone
---------------------------------------------------------------------------

-- Everything of the scene that would hold a fighter back or join in goes: an
-- arena waits for a player to walk in, which nobody does here, and other
-- fighters would come to help. `keep` names the fighters that stay.
local function clear_stage(edits, look, keep)
	for _, one in ipairs(Game.placed(Game.ARENA)) do
		if one.behaviour then
			edits[#edits + 1] = { edit = "detach_behaviour", object = one.id, behaviour = one.behaviour }
		end
	end
	for _, one in ipairs(Game.placed(Game.FIGHTER)) do
		if not one.template and not keep[one.id] then
			edits[#edits + 1] = Game.set(one.id, "template", { bool = true })
		end
	end
end

-- Hides the game's own players, who would stand about beside their double.
-- It comes last: the double is a copy of the player, so a player hidden
-- first would leave nobody to be seen fighting.
local function hide_players(edits, look)
	for _, player in ipairs(look.players) do
		edits[#edits + 1] = Game.set(player.id, "visible", { bool = false })
		if look.three_d then
			edits[#edits + 1] = Game.set(player.id, "children_visible", { bool = false })
		else
			for _, id in ipairs(Figures.holds(player.id)) do
				edits[#edits + 1] = Game.set(id, "visible", { bool = false })
			end
		end
	end
end

-- Turns a fighter on the stand-in: it fights whoever is on another side, and
-- is on the player's own, so the real player is left alone.
local function set_on(edits, look, id, behaviour, had_team, settings)
	settings.fights = { text = "other_teams" }
	edits[#edits + 1] = { edit = "configure_behaviour", object = id, behaviour = behaviour, settings = settings }
	local player = look.players[1] and Game.node(look.players[1])
	local team = player and type(player.state) == "table" and type(player.state.team) == "table" and player.state.team.number
	team = type(team) == "table" and team.int or team
	team = tonumber(team) or 0
	if team ~= 0 or had_team then
		if not had_team then
			edits[#edits + 1] = { edit = "attach_state", component = "team", object = id }
		end
		edits[#edits + 1] = StandIn.team(id, team)
	end
end

local function has_team(one)
	return type(one.node) == "table" and type(one.node.state) == "table" and one.node.state.team ~= nil
end

-- Those a phase calls in come as copies, so what they are copied from is
-- told whom to fight.
local function helpers_too(edits, look, fight)
	for _, one in ipairs(Game.placed(Game.FIGHTER)) do
		if one.template and one.behaviour then
			set_on(edits, look, one.id, one.behaviour, has_team(one), fight and {} or { fight = { text = "" } })
		end
	end
end

-- One more of a fighter, at a place on the ground. It answers its id and how
-- tall it is.
local function another(edits, look, raw, sheet, settings, x, y, z)
	local source = Figures.source(sheet)
	local body = Figures.OF[raw.fighters[sheet].role or "soldier"] or "soldier"
	local id = Figures.place(edits, look, sheet, raw.fighters[sheet], { x = x, y = y, z = z, body = body }, look.taken)
	set_on(edits, look, id, source and source.behaviour or "fighter", source ~= nil and has_team(source), settings)
	if source then
		return id, Figures.tall(look, source.node or {})
	end
	local shape = Figures.BODIES[body]
	return id, look.three_d and shape.size * 2 or shape.flat[2]
end

-- The fighter of the scene that has a sheet, or a new one ahead of the
-- player where none stands yet. It answers its id, where it stands on the
-- flat ground (at its feet, where a game is seen from the side), how high
-- the ground is there and how tall it is.
local function bring(edits, look, raw, sheet, settings)
	for _, one in ipairs(Game.placed(Game.FIGHTER)) do
		if one.settings.sheet == sheet and not one.template and one.behaviour then
			local x, y = flat(look, one)
			local ground = 0
			if look.world ~= "top" then
				ground = Game.ground(look, one.x, one.y, one.z, one.id) or one.y - Figures.rests(look, one.node)
				y = look.three_d and y or ground
			end
			set_on(edits, look, one.id, one.behaviour, has_team(one), settings)
			clear_stage(edits, look, { [one.id] = true })
			return one.id, x, y, ground, Figures.tall(look, one.node)
		end
	end
	local px, py, pz = Places.find(look, {}, 9)
	clear_stage(edits, look, {})
	local id, tall = another(edits, look, raw, sheet, settings, px, py, pz)
	return id, px, look.three_d and pz or py, py, tall
end

-- Where the stand-in goes, `far` from a place: towards the player when the
-- ground there is level and nothing is in the way, else the first way round
-- where that is so. It answers the angle.
local function way(look, x, y, ground, far, skip)
	local player = look.players[1]
	local px, py = 0, 0
	if player then
		px, py = flat(look, player)
	end
	local from = player and (px ~= x or py ~= y) and math.atan2(look.world == "side" and 0 or py - y, px - x) or pi / 2
	if look.world == "side" then
		return cos(from) >= 0 and 0 or pi
	elseif look.world == "top" then
		return from
	end
	for _, step in ipairs({ 0, 1, -1, 2, -2, 3, -3, 4 }) do
		local a = from + step * pi / 4
		local tx, ty = x + cos(a) * far, y + sin(a) * far
		local under = Game.ground(look, tx, ground, ty)
		if under and abs(under - ground) < 1.2 then
			local ok, hit = pcall(studio.cast_ray, {
				from = { x = x, y = ground + 1.2, z = y }, toward = { x = cos(a), y = 0, z = sin(a) }, reach = far + 1,
				scene = look.scene, skip = skip,
			})
			if ok and not (hit and hit.hit) then
				return a
			end
		end
	end
	return from
end

---------------------------------------------------------------------------
-- The picture
---------------------------------------------------------------------------

-- How much room an attack takes round the fighter and round the player, and
-- to the sides of the line between them.
local function room(attack, far)
	local own, theirs, side = 1.5, 1.5, 1.5
	local wide = attack.shape == "cross" and attack.length or attack.radius
	local more = (attack.count - 1) * attack.spread
	if attack.shape == "line" or attack.shape == "shot" then
		theirs = max(theirs, min(attack.length - far, 6))
		side = max(side, attack.width / 2, attack.count > 1 and attack.fan / 30 or 0)
	elseif attack.at == "self" then
		own = max(own, wide + (attack.count > 1 and attack.shape == "ring" and more or 0))
		theirs = max(theirs, own - far + 1)
		side = max(side, attack.shape == "cone" and attack.angle < 180 and wide * sin(attack.angle * pi / 360) or own)
	elseif attack.at == "ahead" then
		theirs = max(theirs, wide * 2 + more - far)
		side = max(side, wide)
	else
		theirs = max(theirs, wide + (attack.count > 1 and attack.spread or 0))
		side = max(side, theirs)
	end
	return min(own, 16), min(theirs, 16), min(side, 14)
end

-- The camera: everything from `back` behind the fighter to `on` past the
-- stand-in, `side` to either hand and `tall` high. It looks at the fighter's
-- face, past the stand-in's shoulder and `down` degrees from above, from
-- whichever side has nothing in the way.
local function camera(look, x, y, ground, angle, back, on, side, tall, down)
	local low, high = { math.huge, math.huge }, { -math.huge, -math.huge }
	for _, along in ipairs({ -back, on }) do
		for _, across in ipairs({ -side, side }) do
			local cx = x + cos(angle) * along - sin(angle) * across
			local cy = y + sin(angle) * along + cos(angle) * across
			low[1], low[2] = min(low[1], cx), min(low[2], cy)
			high[1], high[2] = max(high[1], cx), max(high[2], cy)
		end
	end
	if look.world == "side" then
		return { min = { low[1], y - 1, 0 }, max = { high[1], y + max(tall, 3), 0 } }
	elseif look.world == "top" then
		return { min = { low[1], low[2], 0 }, max = { high[1], high[2], 0 } }
	end
	local out = { min = { low[1], ground, low[2] }, max = { high[1], ground + tall, high[2] }, pitch = -down }
	local mx, my = x + cos(angle) * (on - back) / 2, y + sin(angle) * (on - back) / 2
	local reach = (on + back + tall) * 1.1
	local best, most, stands
	for _, off in ipairs({ 125, -125, 150, -150, 95, -95 }) do
		-- The way the camera looks, and back along it to where it stands.
		local a = angle + off * pi / 180
		local ok, hit = pcall(studio.cast_ray, {
			from = { x = mx, y = ground + 1.5, z = my },
			toward = { x = -cos(a), y = math.tan(down * pi / 180), z = -sin(a) }, reach = reach, scene = look.scene,
		})
		local free = ok and hit and hit.hit and (tonumber(hit.distance) or 0) or reach
		if not most or free > most + 0.5 then
			best, most, stands = a, free, off > 0 and -1 or 1
		end
	end
	out.yaw = math.floor(math.deg(math.atan2(-cos(best), -sin(best))) * 10 + 0.5) / 10
	return out, stands
end

local function ring(look, x, y, height, radius, colour)
	return { kind = "ring", at = point(look, x, y, height), radius = radius, colour = colour }
end

---------------------------------------------------------------------------
-- The views
---------------------------------------------------------------------------

local Views = {}

function Views.attack(edits, look, raw, book, at, state, player)
	local fighter = book.fighters[at.fighter]
	local attack = fighter and fighter.attacks[at.attack_at]
	if not attack then
		error("Pick an attack, or add one, to see it here.", 0)
	end
	local walks = state.v_player ~= "stands"
	local far = max(0.8, type(state.v_far) == "number" and state.v_far or View.usual(attack))
	local sheet = raw.fighters[at.fighter]
	only_attack(sheet, attack, player, walks)
	gentle(sheet)
	local id, x, y, ground, tall = bring(edits, look, raw, at.fighter, { fight = { text = "" }, moves = { text = "stands" } })
	local angle = way(look, x, y, ground, far, { id })
	local tx, ty = x + cos(angle) * far, look.world == "side" and y or y + sin(angle) * far
	StandIn.put(edits, look, tx, ty, ground, {
		react = player.react, speed = player.speed, walks = walks, fighter = id, far = far, mid_x = (x + tx) / 2, mid_y = (y + ty) / 2,
	})
	local back, on, side = room(attack, far)
	return {
		look = camera(look, x, y, ground, angle, back, far + on, side, max(2, min(tall, 9)), 26),
		drawings = { ring(look, tx, ty, ground + 0.05, 0.6, "#6fb7ffcc") },
	}
end

function Views.phase(edits, look, raw, book, at, state, player)
	local fighter = book.fighters[at.fighter]
	if not fighter then
		error("Pick a fighter, or make one, to see it here.", 0)
	end
	local far, n = 0, 0
	for _, attack in ipairs(fighter.attacks) do
		if Rules.used_in(attack, at.phase_at) then
			far, n = far + View.usual(attack), n + 1
		end
	end
	far = n > 0 and max(2, min(9, far / n)) or fighter.keep + 2
	local sheet = raw.fighters[at.fighter]
	in_phase(sheet, at.phase_at)
	gentle(sheet)
	local called = fighter.phases[at.phase_at]
	if called and called.call ~= "" and raw.fighters[called.call] then
		gentle(raw.fighters[called.call])
		Figures.needed(edits, look, raw, { [called.call] = true }, at.fight, nil, look.taken)
	end
	helpers_too(edits, look, false)
	local id, x, y, ground, tall = bring(edits, look, raw, at.fighter, { fight = { text = "" } })
	local angle = way(look, x, y, ground, far, { id })
	local tx, ty = x + cos(angle) * far, look.world == "side" and y or y + sin(angle) * far
	StandIn.put(edits, look, tx, ty, ground, {
		react = player.react, speed = player.speed, walks = true, fighter = id, far = far, mid_x = (x + tx) / 2, mid_y = (y + ty) / 2,
	})
	return { look = camera(look, x, y, ground, angle, 1, far, min(3, max(1.5, tall * 0.5)), max(2, min(tall, 9)), 16) }
end

function Views.fighter(edits, look, raw, book, at, state, player)
	local fighter = book.fighters[at.fighter]
	if not fighter then
		error("Pick a fighter, or make one, to see it here.", 0)
	end
	local sheet = raw.fighters[at.fighter]
	for _, attack in ipairs(sheet.attacks or {}) do
		-- Nobody is thrown back, so the rings stay round whom they are of.
		attack.push = 0
	end
	sheet.phases = nil
	gentle(sheet)
	local rings, widest = {}, 0
	local function mark(radius, colour, says, hand)
		if radius >= 0.4 and radius <= WIDEST then
			rings[#rings + 1] = { radius = radius, colour = colour, says = says, hand = hand }
			widest = max(widest, radius)
		end
	end
	mark(fighter.keep, "#ffb14aff", `Fights at {tidy(fighter.keep)} m`, 1)
	-- Two rings this near each other would only write over one another.
	if abs(fighter.wait - fighter.keep) > max(0.25, 0.2 * (max(widest, fighter.wait) + 2.5)) then
		mark(fighter.wait, "#6fb7ffff", `Waits at {tidy(fighter.wait)} m`, -1)
	end
	local far = widest > 0 and widest + 2.5 or 12
	local id, x, y, ground, tall = bring(edits, look, raw, at.fighter, { fight = { text = "" } })
	local angle = way(look, x, y, ground, far, { id })
	local tx, ty = x + cos(angle) * far, look.world == "side" and y or y + sin(angle) * far
	StandIn.put(edits, look, tx, ty, ground, {
		react = player.react, speed = player.speed, walks = false, fighter = id, far = far, mid_x = (x + tx) / 2, mid_y = (y + ty) / 2,
	})
	-- The picture holds the fighter and the player the rings are round.
	local side = max(1.5, look.world == "ground" and min(widest, tall * 0.45) or far * 0.28)
	local view, stands = camera(look, x, y, ground, angle, 1, far + 1.5, side, max(2, min(tall, 9)), 16)
	-- Seen from above, the hand that keeps the words clear turns with the way
	-- the fighter faces.
	stands = stands or (sin(angle) * cos(angle) >= 0 and 1 or -1)
	-- Each ring's words stand where it comes nearest the fighter, one to either
	-- hand, so they are in the picture however wide the ring is.
	local drawings = {}
	for _, one in ipairs(look.world ~= "side" and rings or {}) do
		local across = min(one.radius * 0.8, max(1.2, far * 0.22))
		local along = min(far - math.sqrt(one.radius ^ 2 - across ^ 2), far * 0.85)
		across *= one.hand * stands
		drawings[#drawings + 1] = ring(look, tx, ty, ground + 0.05, one.radius, one.colour)
		drawings[#drawings + 1] = {
			kind = "label", text = one.says, colour = one.colour,
			at = point(look, x + cos(angle) * along - sin(angle) * across, y + sin(angle) * along + cos(angle) * across, ground + 0.4),
		}
	end
	return { look = view, drawings = drawings }
end

-- Who comes on in a fight: the wave with the most fighters in it, or those
-- who stand in its arena from the start.
local function cast(book, id)
	local fight, best = book.fights[id], {}
	for _, wave in ipairs(fight.waves) do
		local list = {}
		for _, call in ipairs(wave) do
			for _ = 1, call.count do
				list[#list + 1] = call.fighter
			end
		end
		if #list > #best then
			best = list
		end
	end
	if #best == 0 then
		for _, one in ipairs(Game.placed(Game.FIGHTER)) do
			if not one.template and one.settings.fight == id and book.fighters[one.settings.sheet or ""] then
				best[#best + 1] = one.settings.sheet
			end
		end
	end
	return best
end

function Views.fight(edits, look, raw, book, at, state, player)
	local fight = book.fights[at.fight]
	if not fight then
		error("Pick a fight, or make one, to see it here.", 0)
	end
	local who = cast(book, at.fight)
	if #who == 0 then
		error("Nobody fights here yet. Bring somebody in to see who attacks when.", 0)
	end
	local softened, wait, tall = {}, 3, 2
	for i = #who, MOST + 1, -1 do
		who[i] = nil
	end
	for _, sheet in ipairs(who) do
		if not softened[sheet] then
			softened[sheet] = true
			gentle(raw.fighters[sheet])
			wait = max(wait, min(8, book.fighters[sheet].wait + 1))
		end
	end
	helpers_too(edits, look, true)
	clear_stage(edits, look, {})
	-- Round the middle of its arena, where there is the most room.
	local arena = Game.arena(at.fight)
	local mx, my, mz
	if arena then
		mx, my, mz = arena.x or 0, arena.y or 0, arena.z or 0
		my = Game.ground(look, mx, my, mz, arena.id) or my
	else
		mx, my, mz = Places.find(look, {}, 9)
	end
	local x, y, ground = mx, look.three_d and mz or my, look.three_d and my or 0
	local first
	for i, sheet in ipairs(who) do
		local a = look.world == "side" and (i % 2 == 0 and pi or 0) or -pi / 2 + (i - (#who + 1) / 2) * min(0.8, 2 * pi / #who)
		local out = wait + (look.world == "side" and math.floor((i - 1) / 2) * 1.6 or i % 2 * 0.8)
		local px, py = x + cos(a) * out, look.world == "side" and y or y + sin(a) * out
		local gx, gy, gz = px, look.three_d and ground or py, look.three_d and py or 0
		gy = Game.ground(look, gx, gy, gz) or gy
		local id, height = another(edits, look, raw, sheet, { fight = { text = at.fight } }, gx, gy, gz)
		first, tall = first or id, max(tall, min(height, 7))
	end
	StandIn.put(edits, look, x, y, ground, {
		react = player.react, speed = player.speed, walks = state.v_player ~= "stands", fighter = first, far = wait, mid_x = x, mid_y = y, stays = true,
	})
	-- From the fighters to whoever faces them, so the camera sees every face.
	return { look = camera(look, x, y, ground, pi / 2, wait + 1.5, wait * 0.6, wait + 1, tall, 26) }
end

function run(input)
	local args = input.arguments or {}
	if args.trial ~= true then
		error("This plays only in the live views of the Boss Fights window, on a copy of the game.", 0)
	end
	local view = Views[args.shows or "attack"]
	if not view then
		error("There is no view of " .. tostring(args.shows) .. ". It is attack, phase, fighter or fight.", 0)
	end
	local look = Game.look()
	if not look.scene then
		error("The game has no scene yet: make one first.", 0)
	elseif not Game.ready(look) then
		error(Game.NO_PARTS, 0)
	end
	look.taken = {}
	local state = Game.window()
	local book, raw = Window.now(state)
	local at = Window.picked(book, state)
	local player = Window.player(look, state)
	local edits = {}
	look.side = StandIn.side(edits)
	Game.templates(edits, look)
	local out = view(edits, look, raw, book, at, state, player)
	hide_players(edits, look)
	local written = Game.book_edit(raw, Game.sound(raw))
	if written then
		table.insert(edits, 1, written)
	end
	studio.apply_game_edits({ edits = edits, reason = "Boss Fights: try it in the window" })
	out.says = "Playing it on a copy of the game."
	return out
end
