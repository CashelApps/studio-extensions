-- Makes someone dig: the player, a mining car, a drill or a creature. A
-- player gets controls on keys nothing else uses.
local Build = require("./build")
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
	local how = {
		own_tool = Kit.given(arguments, "own_tool"),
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
	if how.detects == nil then
		how.detects = true
	end
	local edits, names = {}, {}
	for _, object in who do
		local fields = object.fields or {}
		local own = table.clone(how)
		-- Something nobody plays needs no controls, and one with a seat
		-- takes those of whoever sits in it.
		own.player = (type(fields.player) == "number" and fields.player > 0) or how.seat ~= nil or word == nil
		if not own.player and own.always == nil then
			own.always = true
			own.aim = own.aim or "forward"
		end
		Build.digger(edits, object.id, own)
		table.insert(names, object.name)
	end
	local read = World.read()
	local figures = Figures.of(read)
	Dress.again(edits, figures, { digger = { aim = how.aim }, detects = how.detects })
	Kit.apply(edits, `Make {Kit.join(names)} dig`)
	local aim = how.aim or (if World.flat() then "pointer" else "camera")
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
	table.insert(lines, Steps.words(Steps.of(read, { digger = true })))
	return { says = table.concat(lines, "\n") }
end
