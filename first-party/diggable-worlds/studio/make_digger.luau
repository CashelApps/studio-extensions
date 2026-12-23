-- Makes someone dig: the player, a mining car, a drill or a creature. A
-- player gets controls on keys nothing else uses.
local Build = require("./build")
local Core = require("game/core")
local Dress = require("./dress")
local Figures = require("./figures")
local Kit = require("./kit")
local Steps = require("./steps")
local World = require("./world")

local AIMS = { "camera", "pointer", "forward", "down", "steer" }
local DIGS = {
	camera = "where the camera looks",
	pointer = "at the mouse, or where the right stick points",
	forward = "straight ahead of itself",
	down = "straight down",
	steer = "the way it is steered",
}

function run(input)
	local arguments = input.arguments or {}
	local word = Kit.object(input, "digger")
	local who = {}
	if word then
		table.insert(who, World.thing(word))
	else
		for _, player in World.players() do
			table.insert(who, player)
		end
		if #who == 0 then
			Kit.stop("The game has no player yet. Add one, or say which object digs.")
		end
	end
	local tool = Kit.given(arguments, "own_tool")
	if tool and (string.lower(tool) == "none" or string.lower(tool) == "off") then
		tool = ""
	elseif tool then
		local _, wrong = Core.read_own_tool(tool)
		if #wrong > 0 then
			Kit.stop(`The tool can't be read. {table.concat(wrong, ". ")}.`)
		end
	end
	local how = {
		own_tool = tool,
		always = Kit.yes(arguments, "always"),
		puts_back = Kit.yes(arguments, "puts_back"),
		detects = Kit.yes(arguments, "detects"),
		power_times = Kit.number(arguments, "power_times", 0.01, 100),
		throws = Kit.whole(arguments, "throws", 0, 6),
		detect_reach = Kit.number(arguments, "detect_reach", 1, 64),
	}
	if Kit.given(arguments, "seat") then
		how.seat = World.thing(Kit.given(arguments, "seat")).id
	end
	if Kit.given(arguments, "aim") then
		how.aim = Kit.pick(arguments, "aim", AIMS, "camera")
	end
	local read = World.read()
	local edits, names, first = {}, {}, nil
	local rules = Build.first_rules(edits, read)
	local diggers = {}
	for _, part in World.parts("digger") do
		diggers[part.object] = part
	end
	for _, object in who do
		local fields = object.fields or {}
		local own = table.clone(how)
		-- Someone new hears ore. Someone who digs already stays as they are.
		if own.detects == nil and not diggers[object.id] then
			own.detects = true
		end
		-- Something nobody plays needs no controls, and one with a seat
		-- takes those of whoever sits in it.
		own.player = (type(fields.player) == "number" and fields.player > 0) or how.seat ~= nil or word == nil
		if not own.player and own.always == nil and not diggers[object.id] then
			own.always = true
			own.aim = own.aim or "forward"
		end
		local settings = Build.digger(edits, object.id, own)
		first = first or settings
		table.insert(names, object.name)
	end
	local figures = Figures.of(read)
	Dress.again(edits, figures, { digger = first, detects = how.detects })
	local changed = World.apply(edits, `Make {Kit.join(names)} dig`)
	local aim = first.aim
	local lines = { `{Kit.join(names)} {if #names == 1 then "digs" else "dig"} {DIGS[aim]}, with a bag to carry what comes out.` }
	local controls = {}
	for _, id in { "dig", "next_tool", "place_ground", "detect", "throw_charge" } do
		local control = World.controls()[id]
		if control then
			local keys = {}
			for _, binding in if type(control.bindings) == "table" then control.bindings else {} do
				table.insert(keys, if type(binding) == "string" then binding else tostring(binding.input))
			end
			table.insert(controls, `{control.label or id} is {table.concat(keys, " or ")}`)
		end
	end
	if #controls > 0 then
		table.insert(lines, table.concat(controls, "; ") .. ".")
	end
	table.insert(lines, rules)
	table.insert(lines, Steps.words(Steps.of(read, { digger = true, rules = true })))
	return { says = Kit.said(changed, table.concat(lines, "\n")) }
end
