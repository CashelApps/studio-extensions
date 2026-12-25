-- Has the game sail a boat by itself, or gives its helm back to the players.

local kit = require("./shared")
local yard = require("./yard")
local harbour = require("./harbour")

local SAYS = {
	round = "sails round its marks", follow = "keeps station behind {target}", chase = "chases {target}", flee = "runs from {target}", hold = "holds the place it starts at",
}

function run(input)
	local args = input.arguments
	local id = (args.row and args.row.id) or args.skipper_boat or args.boat
	if not id or id == "" then
		error("Choose the boat first.", 0)
	end
	local boat, marks = nil, args.marks
	for _, one in kit.boats() do
		if one.id == id or one.name == id then
			boat = one
			break
		end
	end
	if not boat then
		error(`{id} isn't one of the Dockyard's boats. Build her in the Dockyard and she can have a skipper.`, 0)
	end
	local mode = args.mode or args.skipper_mode or "round"
	local behaviour = kit.behaviour(boat.object, kit.SKIPPER)
	if mode == "none" then
		if not behaviour then
			return { says = `{boat.name} is the players' to sail already.` }
		end
		studio.apply_game_edits({ edits = { { edit = "detach_behaviour", object = boat.id, behaviour = behaviour } }, reason = `Give {boat.name} back to the players` })
		return { says = `{boat.name} waits for a player at her helm.` }
	end
	if not SAYS[mode] then
		error("A skipper can do one of: round, follow, chase, flee, hold, or none to give the helm back.", 0)
	end
	harbour.parts(false)
	-- With no marks named it sails the race's, and with none of those, says so.
	if mode == "round" and (not marks or marks == "") then
		marks = args.skipper_marks
		if not marks or marks == "" then
			for _, found in kit.find({ behaviour = kit.RACE }) do
				local _, settings = kit.behaviour(kit.object(found), kit.RACE)
				marks = settings and settings.marks
			end
		end
		if not marks or marks == "" then
			error("Name the objects she sails round, split by commas, such as: buoy-1, buoy-2. Or lay a race first, and she takes its buoys.", 0)
		end
	end
	local target = args.target or args.skipper_target
	local w = yard.writer()
	if not behaviour then
		behaviour = "boats_skipper"
		table.insert(w.edits, { edit = "attach_behaviour", object = boat.id, behaviour = behaviour, kind = kit.SKIPPER })
	end
	local settings = {
		mode = mode, throttle = args.throttle or args.skipper_throttle, power = args.power or args.skipper_power,
		distance = args.distance or args.skipper_distance,
	}
	if mode == "round" then
		settings.marks = marks
	elseif target then
		settings.target = target
	end
	w:give(boat.id, behaviour, settings)
	if args.laps then
		table.insert(w.edits, { edit = "set_setting", target = { on = "behaviour", object = boat.id, behaviour = behaviour, key = "laps" }, value = { int = math.floor(args.laps) } })
	end
	studio.apply_game_edits({ edits = w.edits, reason = `Give {boat.name} a skipper` })
	local whom = if target and target ~= "" then target else "the nearest boat with a player aboard"
	return { says = `{boat.name} {string.gsub(SAYS[mode], "{target}", whom)}{if mode == "round" then ": " .. marks else ""}.` }
end
