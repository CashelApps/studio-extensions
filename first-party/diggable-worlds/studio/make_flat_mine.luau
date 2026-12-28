-- Makes a mine of blocks for a flat (2D) game, made as players dig
-- towards it: layers, ore and caves, as deep as the game wants.
local Build = require("./build")
local Core = require("game/core")
local Defaults = require("./defaults")
local Dress = require("./dress")
local Figures = require("./figures")
local Grounds = require("./grounds")
local Kit = require("./kit")
local Place = require("./place")
local Show = require("./show")
local Steps = require("./steps")
local World = require("./world")

function run(input)
	local arguments = input.arguments or {}
	if not World.flat() then
		Kit.stop("This is a 3D game, where players dig the land itself. Pick a world, or lay your own layers under the land.")
	end
	local read = World.read()
	local how = {
		wide = Kit.whole(arguments, "mine_wide", 3, 400),
		deep = Kit.whole(arguments, "mine_deep", 3, 5000),
		cell = Kit.number(arguments, "mine_cell", 0.01, 10000),
		cell_metres = Kit.number(arguments, "mine_cell_metres", 0.01, 1000),
		seed = Kit.whole(arguments, "mine_seed", 0, 65535),
	}
	local caves = Kit.number(arguments, "mine_caves", 0, 30)
	how.caves = caves and caves / 100
	for key, reader in { layers = Core.read_layers, veins = Core.read_veins } do
		local text = Kit.given(arguments, key)
		if text then
			local _, wrong = reader(text, Grounds.KNOWN)
			if #wrong > 0 then
				Kit.stop(`The {if key == "layers" then "layers" else "ore"} can't be read. {table.concat(wrong, ". ")}.`)
			end
			how[key] = text
		end
	end
	local fresh = read.mine == nil
	local after = table.clone(read)
	after.layers = how.layers or (if fresh then Defaults.mine_layers else read.layers)
	after.veins = how.veins or (if fresh then Defaults.mine_veins else read.veins)
	local edits = {}
	local mine, note = Build.mine(edits, how)
	after.mine = mine
	if not read.site then
		Build.rules(edits, { ground = read.ground, tools = read.tools, bags = read.bags }, mine.object)
	end
	local figures = Figures.of(after)
	Dress.again(edits, figures)
	local down = Place.reach_down(edits, Place.bottom(after))
	local changed = World.apply(edits, if fresh then "Make a flat mine" else "Change the flat mine")
	Show.world(after, figures)
	local wide, deep = mine.settings.wide or 40, mine.settings.deep or 100
	note = (if note then " " .. note else "") .. (if down then " " .. down else "")
	return {
		says = Kit.said(changed, `The mine is {wide} blocks wide and {deep} deep: {Figures.layers(figures)}.`
			.. (if fresh then " Its top is under the player's feet, and its block is the object Mine cell: give that a picture to change how blocks look." else "")
			.. note
			.. "\n"
			.. Steps.words(Steps.of(read, { land = true, ground = true, rules = true }))),
		mine = mine.object,
	}
end
