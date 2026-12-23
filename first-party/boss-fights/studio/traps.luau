-- Traps: danger marks that stand in the scene on their own. Each shows its
-- true shape and size while the game is edited, so it can be set out by eye.
local Game = require("./game")

local Traps = {}

local pi = math.pi
local FORM = { circle = 1, ring = 2, cone = 3, line = 4, cross = 5 }
local LOOK = { clean = 0, runes = 1, stripes = 2, pixels = 3 }
Traps.LOOKS = { "clean", "runes", "stripes", "pixels" }

-- What a trap has, with what the behaviour starts from.
Traps.NUMBERS = {
	{ "radius", 2.5, 0.1, 60 }, { "inner", 1.2, 0, 59 }, { "angle", 90, 5, 360 }, { "length", 8, 0.2, 200 },
	{ "width", 1.5, 0.1, 60 }, { "tall", 2.5, 0.1, 100 }, { "warn", 1.2, 0, 60 }, { "strike", 0.2, 0.02, 60 },
	{ "rest", 2, 0, 600 }, { "wait", 0, 0, 600 }, { "damage", 10, 0, 9999 }, { "push", 5, 0, 100 },
}
Traps.WORDS = {
	shape = "circle", look = "clean", colour = "#ff4a2e", hurts = "players", starts = "always",
}

-- The ready-made ones.
Traps.KINDS = {
	spikes = { name = "Spikes", shape = "circle", radius = 1.6, warn = 0.9, strike = 0.25, rest = 1.6, damage = 15, look = "stripes", colour = "#ff4a2e" },
	flames = { name = "Flames", shape = "cone", radius = 6, angle = 46, warn = 0.8, strike = 1.1, rest = 2, damage = 12, push = 2, colour = "#ff8a1f" },
	beam = { name = "Beam", shape = "line", length = 14, width = 1.2, warn = 1.1, strike = 0.7, rest = 1.8, damage = 18, colour = "#35d0ff" },
	pulse = { name = "Pulse", shape = "ring", radius = 7, inner = 3, warn = 1.4, strike = 0.25, rest = 2.2, damage = 15, look = "runes", colour = "#a46bff" },
	cross = { name = "Cross", shape = "cross", length = 7, width = 1.4, warn = 1.2, strike = 0.35, rest = 2, damage = 15, look = "runes", colour = "#ffd23f" },
	mine = { name = "Mine", shape = "circle", radius = 2.4, warn = 0.6, strike = 0.2, rest = 6, damage = 25, push = 10, starts = "near", look = "stripes", colour = "#ff3355" },
}
Traps.ORDER = { "spikes", "flames", "beam", "pulse", "cross", "mine" }

local function light(colour, i)
	local v = (tonumber(string.sub(colour, i * 2, i * 2 + 1), 16) or 128) / 255
	return math.floor(v ^ 2.2 * 10000 + 0.5) / 10000
end

-- Every trap in the scenes: the marks that are no copy of a template.
function Traps.placed()
	local out = {}
	for _, one in ipairs(Game.placed(Game.MARK)) do
		if not one.template and one.id ~= Game.WARNING and one.id ~= Game.SHOT then
			out[#out + 1] = one
		end
	end
	return out
end

-- A trap's settings in full, from what its object says or a table of them.
function Traps.read(settings)
	local out = {}
	for _, n in ipairs(Traps.NUMBERS) do
		out[n[1]] = math.max(n[3], math.min(n[4], tonumber(settings[n[1]]) or n[2]))
	end
	for key, word in pairs(Traps.WORDS) do
		out[key] = type(settings[key]) == "string" and settings[key] ~= "" and settings[key] or word
	end
	return out
end

-- The two sides of the plane or box that holds a trap's shape.
function Traps.sides(trap)
	if trap.shape == "line" then
		return trap.length, trap.width
	elseif trap.shape == "cross" then
		return trap.length * 2, trap.length * 2
	end
	return trap.radius * 2, trap.radius * 2
end

-- How many seconds a trap takes from one warning to the next.
function Traps.cycle(trap)
	return trap.warn + math.max(trap.strike, 0.35) + trap.rest
end

-- Sizes and colours a trap's object as its shape, so the scene shows what
-- it will hit before the game runs.
function Traps.dress(edits, look, id, trap)
	local w, h = Traps.sides(trap)
	local colour = string.lower(string.sub(trap.colour, 1, 7))
	if look.three_d then
		w, h = w + 0.3, h + 0.3
		edits[#edits + 1] = {
			edit = "set_material", material = id .. "-look",
			definition = {
				name = "Trap: " .. id, type = "basic", colour = colour .. "e6", shader = Game.SHADER, double_sided = true,
				uniforms = {
					form = { FORM[trap.shape] + (LOOK[trap.look] or 0) * 8, trap.radius, math.min(trap.inner, trap.radius), trap.angle * pi / 180 },
					area = { w, h, trap.length, trap.width },
					tint = { light(colour, 1), light(colour, 2), light(colour, 3), 1 },
					fill = 0.35,
				},
			},
		}
		edits[#edits + 1] = Game.set(id, "material", { material = id .. "-look" })
		edits[#edits + 1] = Game.sized(look, id, w, 1, h)
	else
		edits[#edits + 1] = Game.sized(look, id, w, h)
		edits[#edits + 1] = Game.set(id, "shape", { text = (trap.shape == "line" or trap.shape == "cross") and "box" or "ball" })
		edits[#edits + 1] = Game.set(id, "colour", { colour = colour .. "48" })
	end
end

-- Turns a trap to face `degrees`, anticlockwise from pointing right.
function Traps.turn(edits, look, id, degrees)
	if look.three_d then
		edits[#edits + 1] = Game.set(id, "rotation", { vector3 = { 0, -degrees, 0 } })
	else
		edits[#edits + 1] = Game.set(id, "rotation", { number = degrees })
	end
end

-- A trap's settings as a change to its behaviour takes them.
function Traps.settings(trap, keys)
	local out = {}
	for _, n in ipairs(Traps.NUMBERS) do
		if not keys or keys[n[1]] ~= nil then
			out[n[1]] = { number = trap[n[1]] }
		end
	end
	for key in pairs(Traps.WORDS) do
		if not keys or keys[key] ~= nil then
			out[key] = { text = trap[key] }
		end
	end
	return out
end

-- Which way a new trap faces: up out of the floor for flames seen from the
-- side, else right.
function Traps.faces(look, shape)
	return look.world == "side" and shape == "cone" and 90 or 0
end

-- Which way a trap faces now, as its object is turned.
function Traps.facing(look, one)
	local settings, node = one.settings, one.node
	local own = tonumber(settings.turn) or 0
	local rotation = type(node) == "table" and node.rotation
	if look.three_d and type(rotation) == "table" then
		return own - (tonumber(rotation[2]) or 0)
	elseif not look.three_d then
		return own
	end
	return own
end

-- What the Traps page's fields hold of a trap, by the words of `make_trap`.
Traps.FIELDS = { "from", "name", "facing", "count" }
for _, n in ipairs(Traps.NUMBERS) do
	Traps.FIELDS[#Traps.FIELDS + 1] = n[1]
end
for key in pairs(Traps.WORDS) do
	Traps.FIELDS[#Traps.FIELDS + 1] = key
end
function Traps.window(trap, one)
	local out = { t_id = one.id, t_name = one.name, t_from = one.from, t_facing = math.floor(one.facing + 0.5), t_count = 1 }
	for _, n in ipairs(Traps.NUMBERS) do
		out["t_" .. n[1]] = trap[n[1]]
	end
	for key in pairs(Traps.WORDS) do
		out["t_" .. key] = trap[key]
	end
	out.t_colour = string.upper(string.sub(trap.colour, 1, 7))
	return out
end

-- One line about a trap.
function Traps.about(trap)
	local size
	if trap.shape == "line" then
		size = string.format("%.3g by %.3g m line", trap.length, trap.width)
	elseif trap.shape == "cross" then
		size = string.format("%.3g m cross", trap.length * 2)
	elseif trap.shape == "cone" then
		size = string.format("%.3g degree cone, %.3g m", trap.angle, trap.radius)
	elseif trap.shape == "ring" then
		size = string.format("ring from %.3g to %.3g m", trap.inner, trap.radius)
	else
		size = string.format("%.3g m circle", trap.radius)
	end
	return size .. string.format(", %.3g s warning, %d damage", trap.warn, math.floor(trap.damage + 0.5))
end

return Traps
