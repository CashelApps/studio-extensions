-- Puts a ready-made world into the game: its layers and ore under the
-- land, its colours, and the rules, tools and bags that go with it.
local Dress = require("./dress")
local Figures = require("./figures")
local Kit = require("./kit")
local Place = require("./place")
local Show = require("./show")
local Steps = require("./steps")
local World = require("./world")
local Worlds = require("./worlds")

function run(input)
	local arguments = input.arguments or {}
	-- A card's button hands the card it is on.
	local word = Kit.given(arguments, "card") or Kit.given(arguments, "world")
	if word == nil then
		Kit.stop("Say which world to use, such as Gold rush hills.")
	end
	local preset = Worlds.named(word :: string)
	local read = World.read(Kit.given(arguments, "land"))
	local edits = {}
	local after, notes = Worlds.use(edits, read, preset, {
		cover = Kit.pick(arguments, "cover", { "auto", "all", "keep" }, "auto"),
		rules = Kit.yes(arguments, "with_rules") ~= false,
	})
	local figures = Figures.of(after)
	if Dress.again(edits, figures) then
		table.insert(notes, "The digging on screen shows its tools and prices.")
	end
	table.insert(notes, (Place.reach_down(edits, Place.bottom(after))))
	Kit.apply(edits, `Use the world {preset.name}`)
	Show.world(after, figures, { world_name = preset.name })
	local steps = Steps.of(read, { land = true, ground = true, rules = read.site ~= nil or Kit.yes(arguments, "with_rules") ~= false })
	local lines = {
		`{if read.flat then "The mine" elseif read.blocks then "The world of blocks" else after.land.name} is now {preset.name}: {Figures.layers(figures)}.`,
	}
	for _, note in notes do
		table.insert(lines, note)
	end
	table.insert(lines, Steps.words(steps))
	return { says = table.concat(lines, "\n"), world = preset.id }
end
