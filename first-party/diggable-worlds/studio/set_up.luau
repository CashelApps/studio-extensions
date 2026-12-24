-- Turns the open game into one about digging in a single change: land, a
-- ready-made world under it, a player who digs, a shop and the screen.
local Build = require("./build")
local Dress = require("./dress")
local Figures = require("./figures")
local Hud = require("./hud")
local Kit = require("./kit")
local Place = require("./place")
local Show = require("./show")
local Steps = require("./steps")
local World = require("./world")
local Worlds = require("./worlds")

function run(input)
	local arguments = input.arguments or {}
	local preset = Worlds.named(Kit.given(arguments, "card") or Kit.given(arguments, "world") or "Gold rush hills")
	local read = World.read(Kit.given(arguments, "land"))
	-- Endless land can't be dug, so the place players dig is a piece of its own.
	if read.land and read.land.endless then
		read.land, read.surveyed = nil, nil
	end
	local edits = {}
	local after, notes = Worlds.use(edits, read, preset, { cover = Kit.pick(arguments, "cover", { "auto", "all", "keep" }, "auto") })
	local figures = Figures.of(after)
	local lines = {
		`Set up {preset.name}: {Figures.layers(figures)}.`,
	}
	for _, note in notes do
		table.insert(lines, note)
	end

	table.insert(lines, (Place.reach_down(edits, Place.bottom(after))))

	-- Whoever players play digs.
	local players, digs, names = World.players(), {}, {}
	local charge
	if Kit.yes(arguments, "with_charges") then
		charge = Build.charge(edits, studio.object())
	end
	for _, player in players do
		digs = { player = true, detects = true, puts_back = preset.free == true, charge = charge }
		Build.digger(edits, player.id, digs)
		table.insert(names, player.name)
	end
	if #names > 0 then
		table.insert(lines, `{Kit.join(names)} {if #names == 1 then "digs and carries" else "dig and carry"} what comes out.`)
	else
		table.insert(lines, "The game has no player yet: add one, then use make_digger.")
	end

	-- Somewhere to sell, in a game about money.
	local wants_shop = Kit.yes(arguments, "with_shop")
	if wants_shop == nil then
		wants_shop = preset.free ~= true
	end
	local depot, shop_name
	local shop = World.parts("depot")[1]
	if shop and charge and (shop.settings.charge_price or 0) <= 0 then
		depot = { charge_price = 25 }
		Build.depot(edits, shop.object, depot)
		table.insert(lines, `{shop.name} sells more charges, for 25 each.`)
	end
	if wants_shop and not shop then
		local x, y, z = Build.near(after.land, 6, 4, 4.4, 3.4)
		local id = Build.stall(edits, x, y, z)
		shop_name = "Dig depot"
		depot = { reach = 5, charge_price = if charge then 25 else nil }
		Build.depot(edits, id, depot)
		table.insert(lines, "Added Dig depot, a stall near the player that buys what players dig and sells better tools and bags.")
	end

	-- A game that has the screen already keeps its look.
	local kept = Hud.kept(World.hud())
	local look = if Kit.given(arguments, "hud_look")
		then Kit.pick(arguments, "hud_look", Hud.LOOKS, "plain")
		else kept and kept.look or preset.hud or "plain"
	Dress.put(edits, figures, look, kept and kept.parts, {
		digger = { charge = charge },
		depot = depot,
		shop_name = shop_name,
		detects = #players > 0,
	})
	local sells = wants_shop or shop ~= nil
	table.insert(lines, `The {string.gsub(look, "_", "-")} look shows the bag, the tools{if sells then ", the depth and the shop" else " and the depth"} on screen.`)
	local wordless = Dress.wordless(look)
	if wordless then
		table.insert(lines, wordless)
	end
	local changed = World.apply(edits, `Set up {preset.name}`)
	Show.world(after, figures, { world_name = preset.name })
	table.insert(
		lines,
		Steps.words(Steps.of(read, {
			land = true,
			ground = true,
			rules = true,
			digger = #players > 0,
			shop = wants_shop or preset.free == true,
			hud = true,
		}))
	)
	return { says = Kit.said(changed, table.concat(lines, "\n")), world = preset.id }
end
