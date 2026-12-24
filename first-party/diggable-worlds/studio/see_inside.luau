-- Cuts the open game's land open and draws what is really there: layers,
-- ore and caves, where a player who digs will find them. Changes nothing
-- in the game.
local Core = require("game/core")
local Figures = require("./figures")
local Grounds = require("./grounds")
local Inside = require("./inside")
local Kit = require("./kit")
local Show = require("./show")
local World = require("./world")

-- A place `{x, z}` from the argument `name`, or nil.
local function place(arguments, name: string): { number }?
	local at = arguments[name]
	if type(at) == "table" and type(at[1]) == "number" and type(at[2]) == "number" then
		return { at[1], at[2] }
	end
	return nil
end

function run(input)
	local arguments = input.arguments or {}
	local asked = Kit.given(arguments, "land")
	local land = World.need_land(asked)
	local read = World.read(asked)
	local figures = Figures.of(read)
	local half = { land.size[1] / 2, land.size[2] / 2 }
	local from, to = place(arguments, "cut_from"), place(arguments, "cut_to")
	if from == nil or to == nil then
		local along = Kit.pick(arguments, "cut_way", { "across", "along" }, "across") == "along"
		local at = Kit.number(arguments, "cut_at", -100, 100) or 0
		local wide = Kit.number(arguments, "cut_wide", 4, 1000) or 80
		local reach = math.min(wide / 2, (if along then half[2] else half[1]) - 0.5)
		if along then
			local x = at / 100 * (half[1] - 0.5)
			from, to = { x, -reach }, { x, reach }
		else
			local z = at / 100 * (half[2] - 0.5)
			from, to = { -reach, z }, { reach, z }
		end
	end
	local answer = studio.look_at_terrain({
		terrain = land.id,
		path = { from, to },
		section = {
			across = Inside.ACROSS,
			down = Inside.DOWN,
			depth = Kit.number(arguments, "cut_depth", 2, 512) or math.min(figures.deepest, 120),
		},
	})
	local section = answer.section
	if type(section) ~= "table" or type(section.columns) ~= "table" or #section.columns < 2 then
		Kit.stop(`{land.name} couldn't be cut open there.`)
	end
	local drawing, swatches = Inside.draw(section, figures.colours, figures.label)

	-- What it is made of, the most first.
	local shares = {}
	for name, share in section.shares or {} do
		local ground = Grounds.named(name)
		if ground and share > 0 then
			table.insert(shares, { ground = ground, share = share })
		end
	end
	table.sort(shares, function(a, b)
		if a.share ~= b.share then
			return a.share > b.share
		end
		return a.ground < b.ground
	end)
	local lines = {}
	for _, row in shares do
		local rule = Core.rule(figures.rules, row.ground)
		if #lines < 18 then
			table.insert(
				lines,
				`{figures.label(row.ground)}: {Kit.figure(row.share)}%` .. (if rule.gives then `, gives {rule.gives}` else "")
			)
		end
	end
	if (section.caves or 0) > 0 then
		table.insert(lines, `Open caves: {Kit.figure(section.caves)}%`)
	end
	Kit.show(Show.board(Kit.shown(), "inside", drawing, swatches, lines))
	return {
		says = `Cut {land.name} open for {Kit.figure(section.length)} m, from {Core.short(section.from[1])}, {Core.short(section.from[2])} to {Core.short(section.to[1])}, {Core.short(section.to[2])}.\n{table.concat(lines, "\n")}`
			.. (if (section.caves or 0) > 0 then "" else "\nNo open caves there."),
	}
end
