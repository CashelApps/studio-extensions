-- Lays what is under the land: its layers and its ore. An assistant writes
-- them as words, a person as the page's lists.
local Build = require("./build")
local Core = require("game/core")
local Dress = require("./dress")
local Earth = require("./earth")
local Figures = require("./figures")
local Grounds = require("./grounds")
local Kit = require("./kit")
local Page = require("./page")
local Place = require("./place")
local Show = require("./show")
local World = require("./world")

-- `text` read by `read`, or the run stopped with everything wrong in it.
local function good(text: string, read, what: string): string
	local _, problems = read(text, Grounds.KNOWN)
	if #problems > 0 then
		Kit.stop(`The {what} can't be read. {table.concat(problems, ". ")}.`)
	end
	return text
end

function run(input)
	local arguments = input.arguments or {}
	local read = World.read(Kit.given(arguments, "land"))
	if not read.flat then
		World.need_land(Kit.given(arguments, "land"))
	elseif not read.mine then
		Kit.stop("The game has no mine yet. Make one on the Land and caves page, then give it layers and ore.")
	end
	local after, problems = table.clone(read), {}
	local layers, veins = Kit.given(arguments, "layers"), Kit.given(arguments, "veins")
	local rows, ores = arguments.layer_list, arguments.ore_list
	-- The ground the page has on top, where it covers the land in another.
	local top
	-- Words that say there are none.
	local function none(word)
		return word ~= nil and string.lower(word) == "none"
	end
	if layers then
		after.layers = if none(layers) then "" else good(layers, Core.read_layers, "layers")
	elseif type(rows) == "table" then
		local surface = Grounds.named(Kit.given(arguments, "surface_name")) or read.surface
		local text, said =
			Page.layers_of(read.layers, surface, rows, Kit.number(arguments, "top_thick", 0, 1000), Kit.number(arguments, "layers_wander", 0, 100))
		after.layers = text
		Kit.add(problems, said)
		-- A flat mine, like bare land, is on top what its first layers say.
		if read.flat or read.bare then
			after.layers = Page.on_top(text, surface)
		elseif Earth.covers(read, surface) then
			top = surface
		end
	end
	if veins then
		after.veins = if none(veins) then "" else good(veins, Core.read_veins, "ore")
	elseif type(ores) == "table" then
		local text, said = Page.veins_of(ores)
		after.veins = text
		Kit.add(problems, said)
	end
	local sheer, leaves = Kit.yes(arguments, "sheer"), Kit.given(arguments, "leaves")
	if after.layers == read.layers and after.veins == read.veins and sheer == nil and leaves == nil and top == nil and #problems == 0 then
		return { says = "Nothing to change: the ground already is as you say. Give layers or veins to change it." }
	end

	local edits = {}
	local deeper
	if read.flat then
		after.mine, deeper = Build.mine(edits, { layers = after.layers, veins = after.veins })
	else
		local never
		if leaves then
			never = {}
			for word in string.gmatch(if none(leaves) then "" else leaves, "[^,;]+") do
				local ground = Grounds.named(word)
				if ground == nil then
					Kit.stop(`There's no kind of ground called {Core.trim(word)}.`)
				end
				table.insert(never, ground)
			end
		end
		Build.under(edits, read.land.id, after.layers, after.veins, never)
		if sheer ~= nil then
			after.sheer = sheer
			table.insert(edits, Kit.set(read.land.id, "dig_sheer", { bool = sheer }))
		end
		Build.detail(edits, read.spacing)
	end
	if read.flat or read.bare then
		after.surface = World.covering(after.layers) or read.surface
	elseif top then
		local ok, answer = pcall(studio.sculpt_terrain, {
			terrain = read.land.id,
			reason = `Cover the land in {Core.said(top)}`,
			strokes = { Earth.cover(top) },
		})
		if ok and answer.strokes[1] and answer.strokes[1].status == "applied" then
			after.surface = top
		else
			table.insert(problems, `{read.land.name} couldn't be covered in {Core.said(top)}, so it keeps the ground it has on top.`)
			top = nil
		end
	end
	local figures = Figures.of(after)
	Dress.again(edits, figures)
	local down = Place.reach_down(edits, Place.bottom(after))
	local changed = World.apply(edits, "Change the layers and ore")
	Show.world(after, figures)
	changed = changed or top ~= nil
	local lines = { `Under {if read.flat then "the mine" else read.land.name}: {Figures.layers(figures)}.` }
	table.insert(lines, deeper)
	table.insert(lines, down)
	local found = {}
	for _, ore in Figures.ores(figures) do
		table.insert(found, `{ore.ore} from {ore.from}{if ore.to == "all the way" then " down" else ` to {ore.to}`}`)
	end
	table.insert(lines, if #found > 0 then `Ore: {table.concat(found, ", ")}.` else "No ore.")
	for _, problem in problems do
		table.insert(lines, problem)
	end
	for _, row in Figures.check(figures) do
		if row.bad then
			table.insert(lines, `Fix: {row.says}`)
		end
	end
	return { says = Kit.said(changed or #problems > 0, table.concat(lines, "\n")), problems = #problems }
end
