-- Scatters rocks to dig up, or makes something the game has into one: an
-- ore vein, a crystal, a wreck, a tree stump.
local Build = require("./build")
local Core = require("game/core")
local Figures = require("./figures")
local Grounds = require("./grounds")
local Kit = require("./kit")
local Place = require("./place")
local World = require("./world")

-- Numbers that never fall in line: the same ones each time for `seed`.
local function scatter(seed: number)
	local state = (seed * 48271 + 11) % 2147483647
	return function()
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

function run(input)
	local arguments = input.arguments or {}
	local read = World.read()
	local figures = Figures.of(read)
	local ground = "Rock"
	local word = Kit.given(arguments, "rock_ground")
	if word then
		local named = Grounds.named(word)
		if named == nil then
			-- What players call an ore will do too.
			for _, row in figures.rules.rows do
				if Core.plain(figures.label(row.name)) == Core.plain(word) then
					named = row.name
				end
			end
		end
		if named == nil then
			Kit.stop(`There's no kind of ground called {word}. Use one of the game's, such as {figures.label(figures.veins[1] and figures.veins[1].ground or "Rock")}.`)
		end
		ground = named :: string
	elseif figures.veins[1] then
		ground = figures.veins[1].ground
	end
	-- What one that is a rock already keeps, unless it is told otherwise.
	local one = Kit.object(input, "rock")
	local thing, has = one and World.thing(one), nil
	for _, part in if thing then World.parts("deposit") else {} do
		has = if part.object == thing.id then part else has
	end
	local kept = if has then has.settings else {}
	if word == nil and kept.ground then
		ground = kept.ground
	end
	local settings = {
		ground = ground,
		bites = Kit.whole(arguments, "rock_bites", 1, 1000) or kept.bites or 4,
		volume = Kit.number(arguments, "rock_volume", 0.01, 10000) or kept.volume or 1,
		returns = Kit.number(arguments, "rock_returns", 0, 1000000) or kept.returns or 0,
	}
	local label = figures.label(ground)
	local rule = Core.rule(figures.rules, ground)
	local gives = if rule.gives then `{Kit.figure(rule.per * settings.volume)} {rule.gives}` else "nothing: give this ground a rule with set_rules"
	local back = if settings.returns > 0 then ` and grows back after {Kit.figure(settings.returns)} seconds` else ""
	local edits = {}
	local rules = Build.first_rules(edits, read)
	rules = if rules then "\n" .. rules else ""
	if thing then
		Kit.add(edits, Kit.give(thing.id, "deposit", settings, has))
		local changed = World.apply(edits, `Make {thing.name} something to dig up`)
		return {
			says = Kit.said(changed, `{thing.name} is dug up in {Kit.count(settings.bites, "bite")} as {label}, and gives {gives}{back}.{rules}`),
		}
	end

	local many = Kit.whole(arguments, "rock_count", 1, 60) or 8
	local across = Kit.number(arguments, "rock_across", 2, 400) or 40
	local chance = scatter(Kit.whole(arguments, "rock_seed", 0, 1000000) or 1)
	local hex = figures.colours[ground]
	local flat = World.flat()
	local on, metre = Place.footing(), Place.metre()
	local middle = if on then { on.x, on.feet, on.z } elseif read.land then read.land.position else { 0, 0, 0 }
	-- Seen from above they lie all round the player, and from the side on
	-- the ground.
	local above = flat and on ~= nil and not World.pulls()
	across *= metre
	local spots = {}
	for n = 1, many * 12 do
		if #spots >= many then
			break
		end
		local x, z = middle[1] + (chance() - 0.5) * across, (middle[3] or 0) + (chance() - 0.5) * across
		local clear = math.abs(x - middle[1]) + math.abs(z - (middle[3] or 0)) > 3 or flat and not above
		for _, spot in spots do
			if (spot[1] - x) ^ 2 + (spot[2] - z) ^ 2 < (if flat then 1.5 * metre * metre else 4) then
				clear = false
			end
		end
		if read.land and not flat then
			local lx, lz = x - read.land.position[1], z - read.land.position[3]
			clear = clear and math.abs(lx) < read.land.size[1] / 2 - 1 and math.abs(lz) < read.land.size[2] / 2 - 1
		end
		if clear then
			table.insert(spots, { x, z })
		end
	end
	if #spots == 0 then
		Kit.stop("There's no clear ground near the player for them. Give more metres across.")
	end
	local heights = {}
	if read.land and not flat then
		local points = {}
		for i, spot in spots do
			points[i] = { spot[1] - read.land.position[1], spot[2] - read.land.position[3] }
		end
		heights = World.heights(read.land, points)
	end
	for i, spot in spots do
		local big = 0.8 + chance() * 0.7
		if flat then
			local id = Build.object(edits, "ore-rock", `{label} rock`, {
				size = Build.across(big, big * 0.8),
				position = Build.at(spot[1], if above then on.y + spot[2] - middle[3] else middle[2] + big * 0.4 * metre, 0),
				body = { text = "fixed" },
				colour = { colour = hex .. "ff" },
			})
			Kit.add(edits, Kit.give(id, "deposit", settings, nil))
		else
			local y = heights[i] or middle[2]
			-- Three lumps leaning together, so no two look the same.
			local id = Build.object(edits, "ore-rock", `{label} rock`, {
				shape = { text = "sphere" },
				position = Build.at(spot[1], y + big * 0.28, spot[2]),
				scale = { vector3 = { big * 1.2, big * 0.95, big } },
				rotation = { vector3 = { 0, math.floor(chance() * 360), 0 } },
				body = { text = "static" },
				colour = { colour = hex .. "ff" },
			})
			for k = 1, 2 do
				local side = if k == 1 then 1 else -1
				Build.object(edits, "ore-rock-lump", "Lump", {
					shape = { text = "sphere" },
					position = { vector3 = { side * (0.3 + 0.1 * chance()), -0.14 - 0.08 * chance(), side * 0.18 * chance() } },
					scale = { vector3 = { 0.62 + 0.2 * chance(), 0.66, 0.74 } },
					body = { text = "static" },
					colour = { colour = hex .. "ff" },
				}, id)
			end
			Kit.add(edits, Kit.give(id, "deposit", settings, nil))
		end
	end
	World.apply(edits, `Scatter {string.lower(label)} rocks`)
	return {
		says = `Added {Kit.count(#spots, `{string.lower(label)} rock`)} near the player. Each takes {Kit.count(settings.bites, "bite")} and gives {gives}{back}. To use your own model, put it in the game and call this tool on it.{rules}`,
	}
end
