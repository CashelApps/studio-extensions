-- Finds a fighter its buttons: the game's own actions where it has some
-- that fit, and new ones on keys nothing else uses where it hasn't.
local Buttons = {}

-- Each button a fighter has: its setting, what players see, the names a
-- game may already have it under, and the controls to try for a new one,
-- by the mouse, near a hand on WASD, near a hand on the letters to the
-- right, and on a pad.
Buttons.JOBS = {
	{
		job = "light", label = "Light attack", names = { "attack", "light_attack", "light", "punch", "slash", "swing" },
		tries = { { "mouse:left" }, { "key:f", "key:r", "key:v" }, { "key:j", "key:u" }, { "pad:west", "pad:right_bumper" } },
	},
	{
		job = "heavy", label = "Heavy attack", names = { "heavy_attack", "heavy", "strong_attack", "kick" },
		tries = { {}, { "key:r", "key:g", "key:t" }, { "key:k", "key:i" }, { "pad:north", "pad:right_trigger" } },
	},
	{
		job = "special", label = "Special attack", names = { "special_attack", "special" },
		tries = { {}, { "key:v", "key:t", "key:x", "key:g" }, { "key:l", "key:o" }, { "pad:right_trigger", "pad:right_bumper", "pad:up" } },
	},
	{
		job = "block", label = "Block", names = { "block", "guard", "parry", "shield" },
		tries = { { "mouse:right" }, { "key:e", "key:x", "key:z" }, { "key:semicolon", "key:p" }, { "pad:left_bumper", "pad:left_trigger" } },
	},
	{
		job = "dodge", label = "Dodge", names = { "dodge", "roll", "dash", "evade" },
		tries = { {}, { "key:alt_left", "key:c", "key:x", "key:z" }, { "key:n", "key:m", "key:h" }, { "pad:east", "pad:right_bumper", "pad:down" } },
	},
	{
		job = "lock", label = "Lock on", names = { "lock_on", "lock", "target" },
		tries = { { "mouse:middle" }, { "key:q", "key:tab", "key:z" }, { "key:y", "key:b" }, { "pad:right_stick", "pad:up" } },
	},
	{
		job = "switch", label = "Next weapon", names = { "next_weapon", "switch_weapon", "swap_weapon" }, asked = true,
		tries = { {}, { "key:tab", "key:t", "key:z", "key:x" }, { "key:o", "key:u" }, { "pad:right", "pad:up", "pad:down" } },
	},
}

local NAMES = {
	["mouse:left"] = "left mouse", ["mouse:right"] = "right mouse", ["mouse:middle"] = "middle mouse",
	["key:alt_left"] = "left Alt", ["key:control_left"] = "left Ctrl", ["key:shift_left"] = "left Shift",
	["key:semicolon"] = ";", ["key:space"] = "Space", ["key:tab"] = "Tab", ["key:enter"] = "Enter",
}

-- "left mouse, F or J", from an action's bindings.
function Buttons.words(bindings)
	local words = {}
	for _, binding in ipairs(bindings or {}) do
		local set, name = string.match(binding, "^(%a+)%d*:(.+)$")
		if set and set ~= "pad" then
			words[#words + 1] = NAMES[binding] or if #name == 1 then string.upper(name) else (string.gsub(name, "_", " "))
		end
	end
	if #words < 2 then
		return words[1] or "nothing yet"
	end
	return table.concat(words, ", ", 1, #words - 1) .. " or " .. words[#words]
end

-- Which action does each job, the edits that make the ones the game lacks,
-- and what each is pressed with. `kept` holds what the fighter has set
-- already, `first` is an action to use for its light attack, and `also` names
-- the jobs that are only for a fighter which asks for them.
function Buttons.plan(inputs, kept, first, also)
	local used = {}
	for _, action in pairs(inputs) do
		for _, binding in ipairs(action.bindings or {}) do
			used[binding] = true
		end
	end
	local chosen, edits, pressed = {}, {}, {}
	for _, row in ipairs(Buttons.JOBS) do
		local job = row.job
		if row.asked and not (also and also[job]) then
			continue
		end
		local names = table.clone(row.names)
		if job == "light" and first then
			table.insert(names, 1, first)
		end
		if kept[job] and kept[job] ~= "" then
			table.insert(names, 1, kept[job])
		end
		for _, name in ipairs(names) do
			if inputs[name] and chosen[job] == nil then
				chosen[job], pressed[job] = name, inputs[name].bindings
			end
		end
		if chosen[job] == nil then
			local bindings = {}
			for _, tries in ipairs(row.tries) do
				for _, binding in ipairs(tries) do
					if not used[binding] then
						used[binding] = true
						bindings[#bindings + 1] = binding
						break
					end
				end
			end
			local name = row.names[1]
			chosen[job], pressed[job] = name, bindings
			edits[#edits + 1] = { edit = "set_input", action = name, definition = { label = row.label, bindings = bindings } }
		end
	end
	return chosen, edits, pressed
end

return Buttons
