-- The Dockyard's own boat on a try-out's copy of the game: where there is
-- open water to show her on, and how she is put there. What a stage tries
-- goes with it, so she never joins the game's boats.

local kit = require("./shared")
local yard = require("./yard")
local place = require("./place")
local harbour = require("./harbour")
local Dock = require("./dock")

local float = {}

float.BOAT, float.NAME = "dockyard-boat", "Dockyard boat"

-- Open water for a boat of design `d`, with `clear` metres round her when
-- there is that much anywhere near, away from the player and other boats:
-- where (place.berth's) and the scene it is in.
function float.berth(d, clear)
	local waters = kit.waters()
	if #waters == 0 then
		error("This game has no water to show her on. Press Add a sea first.", 0)
	end
	-- What the view shows is the scene the game starts in.
	local first = kit.start_scene().id
	local seen = {}
	for _, water in waters do
		if not water.scene or water.scene == first then
			table.insert(seen, water)
		end
	end
	if #seen == 0 then
		harbour.in_view(waters[1].scene)
	end
	waters = seen
	local start = place.start()
	local from = start or { x = 0, z = 0 }
	local others = place.boats(nil)
	local needs = place.needs(d)
	local roomy = table.clone(needs)
	roomy.long = math.max(needs.long, clear)
	local skip = start and { start.id } or nil
	if start then
		table.insert(others, { name = "the player", x = start.x, z = start.z, long = 4 })
	end
	local found = place.berth(waters, from.x, from.z, roomy, others, skip, 60) or place.berth(waters, from.x, from.z, needs, others, skip)
	if not found then
		error(`She needs {Dock.metres(needs.draws)} of water and {Dock.metres(needs.long)} of room, and there is none that deep and clear within a mile.`, 0)
	end
	return found, found.water.scene or harbour.scene(waters)
end

-- Builds her at `boat`'s position and rotation.
function float.build(w, d, boat, scene, settings)
	yard.materials(w, kit.main().materials or {})
	yard.car(w, (kit.main().state or {}).car)
	yard.build(w, d, float.BOAT, float.NAME, { scene = scene }, { 0, 0, 0 }, 0, settings, { toughness = kit.tough(d) })
	w:set(float.BOAT, { position = boat.position, rotation = boat.rotation })
end

return float
