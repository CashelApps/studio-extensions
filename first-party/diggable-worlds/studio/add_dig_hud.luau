-- Puts digging on the game's screen: the bag, the tools, the depth, what
-- the detector hears and the shop. Calling it again changes its look.
local Dress = require("./dress")
local Figures = require("./figures")
local Hud = require("./hud")
local Kit = require("./kit")
local Steps = require("./steps")
local World = require("./world")

function run(input)
	local arguments = input.arguments or {}
	local read = World.read()
	local figures = Figures.of(read)
	local kept = Hud.kept(World.hud())
	-- A look's card hands its own name.
	local look
	for _, key in { "card", "hud_look" } do
		if look == nil and Kit.given(arguments, key) then
			look = Kit.pick(arguments, key, Hud.LOOKS, "plain")
		end
	end
	-- The parts are words for an assistant and a switch each for a person.
	local parts
	local words = Kit.given(arguments, "hud_parts")
	if words then
		parts = {}
		for word in string.gmatch(string.lower(words), "[%a_]+") do
			if not table.find(Hud.PARTS, word) then
				Kit.stop(`The screen has no part called {word}. It has {Kit.join(Hud.PARTS)}.`)
			end
			parts[word] = true
		end
	else
		local any = false
		local chosen = if kept then table.clone(kept.parts) else {}
		for _, part in Hud.PARTS do
			local value = Kit.yes(arguments, `hud_{part}`)
			if value ~= nil then
				chosen[part], any = value, true
			elseif not kept then
				chosen[part] = true
			end
		end
		parts = if any or kept then chosen else nil
	end
	local edits = {}
	Dress.put(edits, figures, look or (kept and kept.look) or "plain", parts, nil)
	local seconds = Kit.whole(arguments, "autosave", 10, 3600)
	local world = World.object()
	if seconds and world then
		table.insert(edits, Kit.set(world.id, "autosave_seconds", { int = seconds }))
	end
	Kit.apply(edits, "Show digging on screen")
	local shown = {}
	for _, part in Hud.PARTS do
		if parts == nil or parts[part] then
			table.insert(shown, part)
		end
	end
	local lines = {
		`The {string.gsub(look or (kept and kept.look) or "plain", "_", "-")} look shows {Kit.join(shown)}. The rest of the game's screen is as it was.`,
	}
	if #World.parts("digger") == 0 then
		table.insert(lines, "Nobody digs yet, so it stays hidden until someone does.")
	end
	if seconds then
		table.insert(lines, if world then `The game saves itself every {Kit.count(seconds, "second")}, holes and all.` else "The game has no world object to keep the autosave on.")
	end
	table.insert(lines, Steps.words(Steps.of(read, { hud = true })))
	return { says = table.concat(lines, "\n") }
end
