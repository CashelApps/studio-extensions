-- Reads what lies under the ground of the open game into the page's lists,
-- and says it in words. Changes nothing in the game.
local Core = require("game/core")
local Figures = require("./figures")
local Grounds = require("./grounds")
local Kit = require("./kit")
local Show = require("./show")
local World = require("./world")

function run(input)
	local arguments = input.arguments or {}
	local read = World.read(Kit.given(arguments, "land"))
	-- Blocks with no ground of their own yet show what their colours say.
	local guessed = read.blocks ~= nil and read.blocks.which == ""
	if guessed then
		read.blocks.which = Grounds.for_blocks(read.blocks.colours, read.blocks.own, (Core.read_ground(read.ground, Grounds.KNOWN)))
	end
	local figures = Figures.of(read)
	Show.world(read, figures)
	local lines = { `{if figures.blocks then "The world's blocks: " else ""}{Figures.layers(figures)}.` }
	if guessed then
		table.insert(lines, "That goes by the blocks' colours, and the game doesn't have it yet: put it in the game to keep it.")
	end
	for _, ore in Figures.ores(figures) do
		table.insert(lines, `{ore.ore}: {ore.lies}, dug by {ore.tool}.`)
	end
	return { says = table.concat(lines, "\n") }
end
