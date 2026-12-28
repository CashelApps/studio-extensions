-- Both sides of a bout: how each is set up, and what it does turn by turn.
-- The try-bout tool fights them by the rules alone, and the popup's stage
-- sends the same two at each other in a copy of the game.
local Common = require("./common")
local Core = Common.Core

local Bouts = {}

-- What a side does, in turn: walks up, throws one of these, then looks
-- after itself with one of those. Each bout starts both lists elsewhere.
local THROWS = { "light, light, heavy", "heavy, light", "special", "light, heavy, light", "light, light, light, heavy" }
local KEEPS = { "wait 0.2, parry 0.7", "dodge back, wait 0.2", "guard 0.6", "wait 0.5" }

-- One side: its moves, its rules and how close it walks up.
function Bouts.side(style, feel, moves)
	local f = Common.meant({ style = style, moves = moves })
	if Common.FEELS[feel] == nil then
		error("There is no feel called " .. feel .. ". Pick " .. Common.list_of(Common.FEEL_ORDER, "or") .. ".", 0)
	end
	local reach = 9
	for _, link in ipairs(f.set.start) do
		if #link.when == 0 then
			reach = math.min(reach, f.set.moves[link.to].reach)
		end
	end
	return {
		name = f.name,
		style = f.style,
		text = f.text,
		own = f.own,
		set = f.set,
		rules = Core.rules(Common.felt({}, feel)),
		-- Close enough for its shortest opening.
		near = Core.plain(math.floor(reach * 8) / 10),
	}
end

local function routine(who, nth, step, turns)
	local steps = {}
	for i = 1, turns do
		steps[#steps + 1] = "come " .. who.near
		steps[#steps + 1] = THROWS[(i + nth * step) % #THROWS + 1]
		steps[#steps + 1] = KEEPS[(i + nth * (step + 1)) % #KEEPS + 1]
		if i % 2 == 0 then
			-- Blows push them both along, so they give ground to come back.
			steps[#steps + 1] = "home 3"
		end
	end
	return table.concat(steps, ", ")
end

-- What the two of them do in the bout numbered `nth`. Every other one they
-- trade places and what they do. `turns` is how many throws each knows
-- before it starts over.
function Bouts.routines(one, two, nth, turns)
	local swapped = nth % 2 == 0
	return routine(one, nth, if swapped then 3 else 1, turns), routine(two, nth, if swapped then 1 else 3, turns), swapped
end

return Bouts
