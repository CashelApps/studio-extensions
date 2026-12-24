-- Adds blasting: charges players throw, or a barrel that goes off when
-- another blast reaches it.
local Build = require("./build")
local Dress = require("./dress")
local Figures = require("./figures")
local Kit = require("./kit")
local World = require("./world")

-- What to add about a blast that takes a while to dig its hole.
local function slow_words(radius: number, read): string
	local slow = Build.slow_blast(radius, read)
	return if slow then ` {slow}` else ""
end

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
	Build.detail(edits, read.spacing)
	if Kit.pick(arguments, "charge_way", { "thrown", "barrel" }, "thrown") == "barrel" then
		local many = Kit.whole(arguments, "charges", 1, 20) or 1
		for n = 1, many do
			local x, y, z = Build.near(read.land, 5 + (n - 1) % 5 * 1.6, 8 + (n - 1) // 5 * 1.6, 1, 1)
			Build.barrel(edits, x, y, z, table.clone(settings))
		end
		World.apply(edits, "Add blast barrels")
		return {
			says = `Added {Kit.count(many, "blast barrel")} near the player. {if many == 1 then "It" else "Each"} goes off when a blast reaches it, digs {Kit.figure(settings.radius or 3)} m around it, and sets off the next. Copy it to where you want more.`
				.. slow_words(settings.radius or 3, read),
		}
	end
	settings.fuse = Kit.number(arguments, "charge_fuse", 0, 60)
	local charge, name, has = Build.charge(edits, settings)
	local many = Kit.whole(arguments, "charges", 1, 20)
	local diggers, holds = World.parts("digger"), nil
	for _, digger in diggers do
		if not digger.template then
			Kit.add(edits, Kit.give(digger.object, "digger", { charge = charge }, digger))
			if many then
				table.insert(edits, Kit.start(digger.object, "digger", "charges", { int = many }))
			end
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
	local changed = World.apply(edits, "Add charges to throw")
	local sells = price or shop and shop.settings.charge_price or 0
	local function now(key: string, start: number): number
		return settings[key] or has[key] or start
	end
	local fuse = now("fuse", 2)
	local key = World.controls().throw_charge
	local binding = key and type(key.bindings) == "table" and key.bindings[1]
	return {
		says = Kit.said(
			changed,
			`{if holds then holds.name else "A digger"} throws {name}, which blows a hole {Kit.figure(now("radius", 3) * 2)} m across`
				.. (if fuse == 0 then " the moment it lands." else ` after {Kit.figure(fuse)} seconds.`)
				.. (if many and holds then ` Players start with {many}.` else "")
				.. (if type(binding) == "string" then ` The key is {binding}.` else "")
				.. (if shop and sells > 0
					then ` {shop.name} sells more for {Kit.figure(sells)} each.`
					elseif shop then ` {shop.name} sells no more of them: give charge_price to sell them there.`
					elseif price then " There's no shop to sell more yet: use make_shop next, with the same charge_price."
					else "")
				.. (if not holds then " Nobody digs yet: use make_digger next." else "")
				.. slow_words(now("radius", 3), read)
		),
	}
end
