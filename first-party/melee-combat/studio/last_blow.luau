-- The last-blow drawing: over the running game, where the last blow of a
-- fighter came from, how far it could have reached, and what it did.
local HIT, STOPPED = "#ffb454", "#8fb8ff"
local WORDS = { melee_blocked = "Blocked", melee_parried = "Parried", melee_dodged = "Dodged", melee_broken = "Guard broken" }

function run(input)
	for _, one in ((input.handed or {}).play or {}).reports or {} do
		local blow = one.data or {}
		local word = WORDS[one.event]
		if blow.at and blow.from and (word or one.event == "melee_hit") then
			local colour = if word then STOPPED else HIT
			return {
				drawings = {
					{ kind = "ring", at = blow.from, radius = blow.reach, colour = colour },
					{ kind = "arrow", from = blow.from, to = blow.at, colour = colour },
					{ kind = "label", at = blow.at, text = word or string.format("%g", blow.points), colour = colour },
				},
			}
		end
	end
	return { drawings = {} }
end
