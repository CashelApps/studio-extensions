-- Sets what players dig with and what they get: each ground's rule, the
-- tools and the bags. An assistant writes them as words, a person as the
-- page's lists.
local Build = require("./build")
local Core = require("game/core")
local Dress = require("./dress")
local Figures = require("./figures")
local Grounds = require("./grounds")
local Kit = require("./kit")
local Page = require("./page")
local Show = require("./show")
local World = require("./world")

local PARTS = {
	{ key = "ground", list = "rule_list", rows = Page.ground_of, read = Core.read_ground, what = "ground" },
	{ key = "tools", list = "tool_list", rows = Page.tools_of, read = Core.read_tools, what = "tools" },
	{ key = "bags", list = "bag_list", rows = Page.bags_of, read = Core.read_bags, what = "bags" },
}

function run(input)
	local arguments = input.arguments or {}
	local read = World.read(Kit.given(arguments, "land"))
	local after, texts, problems = table.clone(read), {}, {}
	for _, part in PARTS do
		local text, rows = Kit.given(arguments, part.key), Kit.rows(arguments, part.list)
		if text then
			local _, wrong = part.read(text, Grounds.KNOWN)
			if #wrong > 0 then
				Kit.stop(`The {part.what} can't be read. {table.concat(wrong, ". ")}.`)
			end
			texts[part.key] = text
		elseif rows then
			local said
			texts[part.key], said = part.rows(rows, Kit.rows(arguments, "name_list"))
			Kit.add(problems, said)
		end
		if texts[part.key] and #texts[part.key] > Build.MOST[part.key] then
			Kit.stop(`The {part.what} take {#texts[part.key]} characters to write down, and a game keeps {Build.MOST[part.key]}. Use fewer entries, or shorter names.`)
		end
		after[part.key] = texts[part.key] or read[part.key]
	end
	local which, block_list = Kit.given(arguments, "blocks"), Kit.rows(arguments, "block_list")
	if which and World.blocks() == nil then
		Kit.stop("This game's world isn't made of blocks: say what its layers and ore are with set_ground instead.")
	end
	if which then
		texts.blocks = Page.blocks_of(which, (Core.read_ground(after.ground, Grounds.KNOWN)))
	elseif block_list and read.blocks then
		local said
		texts.blocks, said = Page.blocks_from(block_list, Figures.of(read).blocks)
		Kit.add(problems, said)
	end
	if next(texts) == nil then
		Kit.stop("Give the ground's rules, the tools or the bags to change.")
	end
	local edits = {}
	local written, shared = Build.rules(edits, texts, if read.flat then read.mine and read.mine.object else read.land and not read.land.endless and read.land.id or nil)
	if after.blocks then
		after.blocks = table.clone(after.blocks)
		after.blocks.which = written.blocks or after.blocks.which
	end
	-- What nothing digs is left standing by blasts and by other scripts too.
	if texts.ground and read.land and not read.land.endless then
		local never = Build.leaves(read.leaves, read.site and read.ground, texts.ground)
		table.insert(
			edits,
			if #never == 0
				then Kit.clear(read.land.id, "dig_leaves")
				else Kit.set(read.land.id, "dig_leaves", { text = table.concat(never, ", ") })
		)
	end
	local figures = Figures.of(after)
	local dressed = Dress.again(edits, figures)
	local changed = World.apply(edits, "Change what digging gives")
	Show.world(after, figures)
	local names = {}
	for _, tool in figures.tools do
		table.insert(names, tool.name)
	end
	local lines = {
		`Players dig with {Kit.join(names)}, and carry {Kit.count(#figures.items, "thing")} in {Kit.count(#figures.bags, "size")} of bag.`,
	}
	if after.blocks then
		table.insert(lines, `The world's blocks: {Figures.layers(figures)}.`)
	end
	if dressed then
		table.insert(lines, "The digging on screen shows the new names and prices.")
	end
	table.insert(lines, shared)
	for _, problem in problems do
		table.insert(lines, problem)
	end
	for _, row in Figures.check(figures) do
		table.insert(lines, `{if row.bad then "Fix" else "Tip"}: {row.says}`)
	end
	return { says = Kit.said(changed or #problems > 0, table.concat(lines, "\n")), problems = #problems }
end
