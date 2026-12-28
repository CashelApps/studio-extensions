-- What the Traps page shows: the ready-made traps, the ones in the scenes,
-- and the one its fields hold.
local Game = require("./game")
local Rules = require("../game/rules")
local Traps = require("./traps")

local function hundredth(v)
	return math.floor(v * 100 + 0.5) / 100
end

function run()
	local look, state = Game.look(), Game.window()
	local placed, there = {}, nil
	for _, one in ipairs(Traps.placed()) do
		local trap = Traps.read(one.settings)
		local mine = one.id == state.t_id
		there = mine and one or there
		if #placed < 20 then
			placed[#placed + 1] = {
				id = one.id, name = one.name, shape = trap.shape, line = Traps.about(trap), variant = mine and "blue" or "default",
			}
		end
	end
	local kind = Traps.KINDS[state.t_from or ""]
	local held = {}
	for _, key in ipairs(Traps.FIELDS) do
		held[key] = state["t_" .. key]
	end
	-- Fields nobody touched yet stand for the first ready-made one.
	for key, value in pairs(held.shape == nil and Traps.KINDS.spikes or {}) do
		held[key] = value
	end
	local trap = Traps.read(held)
	local shape = trap.shape
	return {
		says = "", ready = Game.ready(look), not_ready = not Game.ready(look), placed = placed, some = #placed > 0, none = #placed == 0,
		old = there ~= nil, new = there == nil,
		title = there and there.name or "New trap" .. (kind and ": " .. string.lower(kind.name) or ""),
		about = string.upper(string.sub(Traps.about(trap), 1, 1)) .. string.sub(Traps.about(trap), 2) .. ".",
		every = trap.starts == "always" and "Strikes every " .. Rules.tidy(hundredth(Traps.cycle(trap))) .. " seconds."
			or trap.starts == "near" and "Strikes once somebody comes within reach, then again after its rest." or "Waits until a script raises boss_mark_go at it.",
		round = shape == "circle" or shape == "ring" or shape == "cone", ring = shape == "ring", cone = shape == "cone",
		long = shape == "line" or shape == "cross", turns = shape ~= "circle" and shape ~= "ring",
		-- How long each part of one round lasts.
		timing = {
			{ part = "Warning", seconds = hundredth(trap.warn) }, { part = "Strike", seconds = hundredth(trap.strike) },
			{ part = "Rest", seconds = hundredth(math.max(0, Traps.cycle(trap) - trap.warn - trap.strike)) },
		},
	}
end
