-- Draws the models, or a flat game's pictures, that the kit says how to draw
-- and the game doesn't have: those of a kit brought from another game, or that
-- the assistant wrote with only a `look.shape`. As many as the Studio draws in
-- one press; press again for the rest.

local common = require("../common")
local forms = require("../forms")
local holding = require("../holding")
local shaping = require("../shaping")
local util = require("../util")

local MOST = 8

function run(input)
	local arguments = input.arguments or {}
	local kit = util.copy(common.need())
	local flat = common.flat()
	if not shaping.can() then
		error(if flat then "This Studio can't draw pictures. Update Cashel Studio, or give each weapon and part a picture of the game's own."
			else "This Studio can't draw models. Update Cashel Studio, or pick one of the game's objects for each weapon and part.", 0)
	end
	local edits, taken, names, left, drawn, more = {}, {}, {}, 0, 0, {}
	for _, pair in { { "weapons", shaping.cost() }, { "parts", 1 } } do
		local list, cost = pair[1], pair[2]
		for _, entry in kit[list] do
			if shaping.missing(entry) then
				if drawn + cost > MOST then
					left += 1
				else
					local shape = entry.look.shape
					local options, _, done = table.clone(shape), nil, false
					options.later = true
					options.kind = shape.kind or if list == "weapons" then "rifle" else "dot"
					if list == "weapons" then
						-- Its stats, its slots and its places for parts are its own
						-- where it has them, and the shape's where it has none.
						_, done = shaping.weapon(kit, options, edits, taken, entry)
						if done and arguments.give ~= false and #names == 0 then
							for _, line in holding.give(edits, entry, flat, taken) do
								table.insert(more, (string.gsub(line, "^The player (%a+) it$", `The player %1 {entry.name}`)))
							end
						end
					else
						_, done = shaping.part(kit, options, edits, taken, entry)
					end
					if done then
						drawn += cost
						table.insert(names, entry.name)
					else
						left += 1
					end
				end
			end
		end
	end
	if #names == 0 and left > 0 then
		error("The Studio had no time to draw a whole one. Try again when the computer is less busy.", 0)
	elseif #names == 0 then
		return common.tell(arguments, "overview", `Every weapon and part that says how it is drawn has its {if flat then "picture" else "model"}.`)
	end
	common.take(arguments, common.CORE)
	if left > 0 then
		table.insert(more, `{util.count(left, "more is", "more are")} left, so press it again`)
	end
	common.join(more, common.save(kit, { edits = edits, reason = `Draw {util.count(#names, if flat then "picture" else "model")}` }))
	return common.tell(arguments, "overview", common.say(`Drew {util.join(names)}.`, more), forms.weapon(kit, kit.weapons[1] and kit.weapons[1].id))
end
