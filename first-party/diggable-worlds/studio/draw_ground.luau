-- Draws what lies under the ground. From the game, it fills the page's
-- lists too. From the page, it draws the lists as they are being edited,
-- before anything in the game changes.
local Core = require("game/core")
local Figures = require("./figures")
local Grounds = require("./grounds")
local Kit = require("./kit")
local Page = require("./page")
local Show = require("./show")
local World = require("./world")

function run(input)
	local arguments = input.arguments or {}
	local read = World.read(Kit.given(arguments, "land"))
	local problems = {}
	local from_page = Kit.pick(arguments, "from", { "game", "page" }, "game") == "page"
	if from_page then
		local surface = Grounds.named(Kit.given(arguments, "surface_name")) or read.surface
		read.surface = surface
		if type(arguments.layer_list) == "table" then
			local text, said =
				Page.layers_of(read.layers, surface, arguments.layer_list, Kit.number(arguments, "top_thick", 0, 1000), Kit.number(arguments, "layers_wander", 0, 100))
			read.layers = text
			Kit.add(problems, said)
		end
		if type(arguments.ore_list) == "table" then
			local text, said = Page.veins_of(arguments.ore_list)
			read.veins = text
			Kit.add(problems, said)
		end
	end
	-- Blocks with no ground of their own yet show what their colours say.
	local guessed = read.blocks ~= nil and read.blocks.which == ""
	if guessed then
		read.blocks.which = Grounds.for_blocks(read.blocks.colours, read.blocks.own, (Core.read_ground(read.ground, Grounds.KNOWN)))
	end
	local figures = Figures.of(read)
	if from_page then
		Kit.show(Show.cut(Kit.shown(), figures))
	else
		Show.world(read, figures)
	end
	local lines = { `{if figures.blocks then "The world's blocks: " else ""}{Figures.layers(figures)}.` }
	if guessed then
		table.insert(lines, "That goes by the blocks' colours, and the game doesn't have it yet: put it in the game to keep it.")
	end
	for _, ore in Figures.ores(figures) do
		table.insert(lines, `{ore.ore}: {ore.lies}, dug by {ore.tool}.`)
	end
	for _, problem in problems do
		table.insert(lines, problem)
	end
	return { says = table.concat(lines, "\n"), problems = #problems }
end
