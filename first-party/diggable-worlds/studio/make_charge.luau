-- Adds blasting: charges players throw, or a barrel that goes off when
-- another blast reaches it.
local Build = require("./build")
local Dress = require("./dress")
local Figures = require("./figures")
local Kit = require("./kit")
local World = require("./world")

function run(input)
	local arguments = input.arguments or {}
	local read = World.read()
	local settings = {
		radius = Kit.number(arguments, "charge_radius", 0.5, 16),
		tier = Kit.whole(arguments, "charge_tier", 0, 9),
		damage = Kit.number(arguments, "charge_damage", 0, 100000),
		harm_radius = Kit.number(arguments, "charge_harm", 0, 100),
	}
	local edits = {}
	if Kit.pick(arguments, "charge_way", { "thrown", "barrel" }, "thrown") == "barrel" then
		local many = Kit.whole(arguments, "charges", 1, 20) or 1
		for n = 1, many do
			local x, y, z = Build.near(read.land, 5 + (n - 1) % 5 * 1.6, 8 + (n - 1) // 5 * 1.6, 1, 1)
			Build.barrel(edits, x, y, z, table.clone(settings))
		end
		Kit.apply(edits, "Add blast barrels")
		return {
			says = `Added {Kit.count(many, "blast barrel")} near the player. Each goes off when a blast reaches it, digs {Kit.figure(settings.radius or 3)} m around it, and sets off the next. Copy it to where you want more.`,
		}
	end
	settings.fuse = Kit.number(arguments, "charge_fuse", 0, 60)
	local charge, name = Build.charge(edits, settings)
	local diggers, holds = World.parts("digger"), nil
	for _, digger in diggers do
		if not digger.template then
			Kit.add(edits, Kit.give(digger.object, "digger", { charge = charge }, digger))
			holds = holds or digger
		end
	end
	Build.controls(edits, { "throw_charge" })
	-- Without a price at a shop, a player starts with all they'll have.
	local price = Kit.number(arguments, "charge_price", 0, 1e9)
	local shop = World.parts("depot")[1]
	if shop and price then
		Build.depot(edits, shop.object, { charge_price = price })
	end
	Dress.again(edits, Figures.of(read), {
		digger = { charge = charge },
		depot = if shop and price then { charge_price = price } else nil,
	})
	Kit.apply(edits, "Add charges to throw")
	local key = World.controls().throw_charge
	local binding = key and type(key.bindings) == "table" and key.bindings[1]
	return {
		says = `{if holds then holds.name else "A digger"} throws {name}, which blows a hole {Kit.figure((settings.radius or 3) * 2)} m across`
			.. (if settings.fuse == 0 then " the moment it lands." else ` after {Kit.figure(settings.fuse or 2)} seconds.`)
			.. (if type(binding) == "string" then ` The key is {binding}.` else "")
			.. (if price and price > 0 and shop then ` {shop.name} sells more for {Kit.figure(price)} each.` else "")
			.. (if not holds then " Nobody digs yet: use make_digger next." else ""),
	}
end
