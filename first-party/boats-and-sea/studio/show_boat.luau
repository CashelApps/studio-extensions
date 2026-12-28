-- Shows the Dockyard's boat on its pages' stages, in the game's own water:
-- under sail with how far she gets on every heading, leaned over with her
-- weight and the water's lift, or holed with her holds filling. Each is a
-- try-out on a copy of the game, which Play lets go, so what the page says
-- can be watched happening. build_boat is what puts a boat in the game.

local kit = require("./shared")
local yard = require("./yard")
local harbour = require("./harbour")
local place = require("./place")
local float = require("./float")
local stage = require("./stage")
local Dock = require("./dock")
local Hulls = require("game/hulls")
local Shapes = require("game/shapes")
local Sails = require("game/sails")
local Sea = require("game/sea")
local Damage = require("game/damage")

local BOAT, NAME = float.BOAT, float.NAME
-- The water in her holds, and her side seen through to it.
local CLEAR = { name = "Clear hull", colour = "#ffffff66", vertex_colours = true, roughness = 0.42, metalness = 0 }
local FLOOD = "#2f9fe8"

-- Under sail: which way she points is `sail_way`, and Play has her crew
-- sail her that way in the page's wind.
local WAYS = { upwind = "up", across = "top_angle", downwind = "down" }

local function sailing(w, args, d, k)
	if not k.sails then
		error("She has no sails to show. Give her a rig on the Design page.", 0)
	end
	local force = args.wind_force or 5
	local wind, from = Sea.wind_of(force), harbour.wind_from()
	local polar = Sails.polar(k.boat, wind, 5)
	-- Room for all the arrows, and no mast of another boat's before them.
	local tall = 0
	for _, boat in place.boats(nil) do
		tall = math.max(tall, boat.long * 1.6)
	end
	local at, scene = float.berth(d, stage.reach(d) * 2 + tall)
	local level = at.water.level
	local angle = polar[WAYS[args.sail_way or "across"] or "top_angle"]
	local heading = (from + angle) % 360
	local spot = { at.x, level + yard.height(d), at.z }
	float.build(w, d, { position = spot, rotation = { 0, -heading, 0 } }, scene, { moors = false })
	-- A mark a long way off for her skipper to make for: straight up or down
	-- the wind, she works her way there tack by tack.
	local toward = math.rad(if args.sail_way == "upwind" then from elseif args.sail_way == "downwind" then from + 180 else heading)
	w:object(BOAT .. "-mark", NAME .. " mark", { scene = scene })
	w:set(BOAT .. "-mark", { position = { at.x + math.sin(toward) * 3000, level, at.z - math.cos(toward) * 3000 } })
	table.insert(w.edits, { edit = "attach_behaviour", object = BOAT, behaviour = "boats_skipper", kind = kit.SKIPPER })
	w:give(BOAT, "boats_skipper", { mode = "round", marks = BOAT .. "-mark", power = "sails" })
	harbour.blow(w, force, from)
	local drawings, look = stage.ways(k, polar, force, from, { at.x, spot[2], at.z }, level)
	if stage.becalmed(polar) then
		return drawings, look, `{Dock.title(d)} in {Sea.word(force)}. There is no wind to sail in, so she lies still.`
	end
	return drawings, look, `{Dock.title(d)} in {Sea.word(force)}. Each arrow is how far she gets in the same time. Press Play to watch her sail.`
end

local function leaning(w, args, d, k)
	local heel = args.heel or 25
	local at, scene = float.berth(d, d.length * 1.6)
	local heading = place.sight(at.x, at.z, d.length * 2, at.heading, place.boats(nil))
	local drawings, look, boat = stage.leaning(k, at.x, at.water.level, at.z, heading, heel)
	float.build(w, d, boat, scene, { moors = false })
	return drawings, look, `{Dock.title(d)}, leaned {math.floor(heel + 0.5)}°. Press Play to let her go.`, -heading
end

-- Holed: her side and the sea seen through, the water in each hold, and all
-- of it going on from there when it plays.
local function holed(w, args, d, k)
	local run = Dock.holed(k, args)
	local frame = Dock.moment(run, args.hole_at or 50)
	local at, scene = float.berth(d, d.length * 1.6)
	-- Lying straight north, south, east or west, she fills the picture best.
	local across = math.floor(at.heading / 90 + 0.5) * 90 + 90
	local heading = place.sight(at.x, at.z, d.length * 2, across, place.boats(nil), { 0, 180, 90, -90 }) - 90
	local drawings, look, boat = stage.holed(k, run, frame, at.x, at.water.level, at.z, heading)
	float.build(w, d, boat, scene, { moors = false })
	w:set(at.water.id, { water_transparency = 1 })
	table.insert(w.edits, { edit = "set_material", material = BOAT .. "-clear", definition = CLEAR })
	w:set(BOAT .. "-look", { material = { material = BOAT .. "-clear" } })
	local ship, boxes = k.ship, Hulls.boxes(d)
	local half = d.length * 0.9 / ship.holds / 2
	for i = 1, ship.holds do
		local full = math.clamp(frame.holds[i] or 0, 0, 1)
		if full > 0.02 then
			local middle = Damage.along(ship, i)
			for n, room in Shapes.flooded(d, boxes, middle - half * 0.96, middle + half * 0.96, Damage.level(ship, { water = full * ship.each })) do
				local id = `{BOAT}-water{i}-{n}`
				w:object(id, `Water in hold {i}`, { object = BOAT })
				w:set(id, { shape = "box", scale = { room.w, room.h, room.d }, position = { room.x, room.y, room.z }, colour = FLOOD, cast_shadow = false })
			end
		end
	end
	w:give(BOAT, "hull", { starts = harbour.hurt(ship, run, frame) })
	return drawings, look, `{Dock.title(d)}, {Dock.lasting(frame.seconds)} after the hole. Press Play to see it go on.`, -heading
end

local SHOWS = { sailing = sailing, leaning = leaning, holed = holed }

function run(input)
	local args = input.arguments
	if not args.trial then
		error("show_boat draws the Dockyard's own stages on a copy of the game and changes nothing. To put a boat in the game, use build_boat.", 0)
	end
	harbour.parts(true)
	local d = kit.design(args, Dock)
	local k = Dock.know(d)
	if not k.f.floats then
		error("This boat is too heavy to float. Make it lighter, wider or deeper on the Design page.", 0)
	end
	stage.lens(harbour.lens())
	local w = yard.writer()
	local drawings, look, says, turned = (SHOWS[args.show or "sailing"] or sailing)(w, args, d, k)
	studio.apply_game_edits({ edits = w.edits, reason = "Show " .. Dock.title(d) })
	-- Named views go round her, whichever way she lies.
	return { says = says, drawings = drawings, look = look, stage = if turned then { turned = turned } else nil }
end
