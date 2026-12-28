-- Puts digging on the game's screen: the bag, the tools, the depth, what
-- the detector hears and the shop. Calling it again changes its look.
local Build = require("./build")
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
	-- With none named, a screen keeps the parts it has and a new one gets
	-- them all.
	local parts = kept and kept.parts
	local words = Kit.words(arguments, "hud_parts")
	if words then
		parts = {}
		for _, word in words do
			if not table.find(Hud.PARTS, word) then
				Kit.stop(`The screen has no part called {word}. It has {Kit.join(Hud.PARTS)}.`)
			end
			parts[word] = true
		end
	end
	local edits = {}
	Dress.put(edits, figures, look or (kept and kept.look) or "plain", parts, nil)
	local seconds = Kit.whole(arguments, "autosave", 10, 3600)
	local world = if seconds then Build.world(edits) else nil
	if seconds and world then
		table.insert(edits, Kit.set(world.id, "autosave_seconds", { int = seconds }))
	end
	local changed = World.apply(edits, "Show digging on screen")
	local shown = {}
	for _, part in Hud.PARTS do
		if parts == nil or parts[part] then
			table.insert(shown, part)
		end
	end
	local lines = {
		`The {string.gsub(look or (kept and kept.look) or "plain", "_", "-")} look shows {Kit.join(shown)}. The rest of the game's screen is as it was.`,
	}
	local wordless = Dress.wordless(look or (kept and kept.look))
	if wordless then
		table.insert(lines, wordless)
	end
	if #World.parts("digger") == 0 then
		table.insert(lines, "Nobody digs yet, so it stays hidden until someone does.")
	end
	if seconds then
		table.insert(lines, if world then `The game saves itself every {Kit.count(seconds, "second")}, holes and all.` else "The game has no world object to keep the autosave on.")
	end
	table.insert(lines, Steps.words(Steps.of(read, { hud = true })))
	return { says = Kit.said(changed, table.concat(lines, "\n")) }
end
