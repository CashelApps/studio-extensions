-- Makes somewhere players sell what they dig and buy better tools and
-- bags: an object of the game, or a stall made for it near the player.
local Build = require("./build")
local Dress = require("./dress")
local Figures = require("./figures")
local Kit = require("./kit")
local Steps = require("./steps")
local World = require("./world")

function run(input)
	local arguments = input.arguments or {}
	local word = Kit.object(input, "shop")
	local read = World.read()
	local edits = {}
	local object, name
	if word then
		local thing = World.thing(word)
		object, name = thing.id, thing.name
	else
		local x, y, z = Build.near(read.land, 6, 4, 4.4, 3.4)
		object, name = Build.stall(edits, x, y, z), "Dig depot"
	end
	local how = {
		reach = Kit.number(arguments, "shop_reach", 0.5, 100),
		sells_itself = Kit.yes(arguments, "sells_itself"),
		price_times = Kit.number(arguments, "price_times", 0, 1000),
		charge_price = Kit.number(arguments, "charge_price", 0, 1e9),
		money = Kit.given(arguments, "money"),
	}
	local rules = Build.first_rules(edits, read)
	Build.depot(edits, object, how)
	local figures = Figures.of(read)
	Dress.again(edits, figures, { depot = how, shop_name = name })
	local changed = World.apply(edits, `Make {name} buy what players dig`)
	local worth = 0
	for _, item in figures.items do
		worth += if item.worth > 0 then 1 else 0
	end
	local lines = {
		`{name} {if how.sells_itself then "buys whatever a player who comes near has dug" else "buys what players have dug"}, and sells {Kit.count(math.max(#figures.tools - 1, 0), "better tool")} and {Kit.count(math.max(#figures.bags - 1, 0), "bigger bag")}.`,
	}
	if worth == 0 then
		table.insert(lines, "Nothing players dig is worth money yet: give the ground a worth with set_rules.")
	end
	if (how.charge_price or 0) > 0 then
		local thrown = false
		for _, digger in World.parts("digger") do
			thrown = thrown or digger.settings.charge ~= nil
		end
		if not thrown then
			table.insert(lines, "Nobody throws charges yet, so it sells none: add them with make_charge.")
		end
	end
	table.insert(lines, rules)
	table.insert(lines, Steps.words(Steps.of(read, { shop = true, rules = true })))
	return { says = Kit.said(changed, table.concat(lines, "\n")), shop = object }
end
