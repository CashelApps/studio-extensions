-- The forge: the ten weapons it knows, what may be chosen of each, and what
-- those choices come to: the numbers its recipe draws from, where a hand and
-- an edge are on the drawing, and how a weapon of that shape fights. The
-- choices are kept on the Weapon in words, so any of them can be changed
-- later and the rest stay.
local recipe = require("./forge_recipe")

local Forge = {}

local max, min, floor = math.max, math.min, math.floor

-- WHAT MAY BE CHOSEN ---------------------------------------------------

-- Every number: what it starts as when its kind says nothing, and between
-- which two it lies. In metres unless its words say otherwise.
Forge.NUMBERS = {
	{ key = "length", from = 0.15, to = 4, about = "From the hand to the tip." },
	{ key = "width", from = 0.008, to = 1.2, about = "How wide the blade is, or how tall the head of an axe or a hammer." },
	{ key = "thick", from = 0.003, to = 0.6, about = "How thick the blade is, or how deep the head." },
	{ key = "head", from = 0.03, to = 1.5, about = "How far an axe's or a hammer's head stands out, or how long a spear's blade or a mace's head is." },
	{ key = "handle", from = 0.05, to = 2.5, about = "How long the wrapped handle is, or how far a long haft runs below the hand." },
	{ key = "handle_thick", from = 0.006, to = 0.08, about = "How thick the handle is, from its middle." },
	{ key = "guard_wide", from = 0.03, to = 1, about = "How wide the guard is." },
	{ key = "taper", from = 0.15, to = 2, about = "How wide the blade is by its tip, for its width at the guard. 1 is the same all the way." },
	{ key = "point", from = 0, to = 8, about = "How long its point is, for its width." },
	{ key = "curve", from = -1, to = 1, about = "How far the blade bows towards its edge. 0 is straight." },
	{ key = "wave", from = 0, to = 1, about = "How much the blade waves, as a flame does." },
	{ key = "teeth", from = 0, to = 24, whole = true, about = "How many teeth its edge has." },
	{ key = "beard", from = 0, to = 1, about = "How far an axe's edge hangs below its head." },
	{ key = "wear", from = 0, to = 1, about = "How old and scratched it is." },
	{ key = "seed", from = 0, to = 999999, whole = true, about = "Another number draws other scratches and grain." },
}

Forge.COLOURS = {
	{ key = "metal", about = "The blade or the head." },
	{ key = "edge", about = "Its sharpened edge. Left out, a paler metal." },
	{ key = "trim", about = "The guard, the pommel and the bands." },
	{ key = "leather", about = "What the hand holds." },
	{ key = "wood", about = "A long haft." },
	{ key = "cloth", about = "A spear's tassel. none leaves it off." },
	{ key = "gem", about = "A stone set in it. none leaves it off." },
	{ key = "glow", about = "A light that runs along it. none leaves it off." },
}

-- What a weapon may do without, each with the colour it gets when somebody
-- asks for one and names no colour. A form turns each on and off with
-- `has_cloth` and the rest, since its colours can't be "none".
Forge.EXTRAS = { cloth = "#8a2a2a", gem = "#58c8ff", glow = "#ff7a2a" }

Forge.WORDS = {
	look = { "realistic", "toon", "low_poly", "pixel", "hand_drawn" },
	made_of = { "metal", "stone", "wood", "bone", "crystal" },
	guard = { "bar", "disc", "wings", "hooks", "none" },
	pommel = { "ball", "disc", "ring", "spike", "gem", "none" },
}

Forge.SWITCHES = {
	{ key = "single", about = "Sharp on one side only." },
	{ key = "double", about = "An axe with a blade on both sides." },
	{ key = "spike", about = "A spike as well: on top of an axe or a mace, behind a hammer." },
}

-- What a head of each is like: its colour, and how heavy it is beside metal.
local MADE_OF = {
	metal = { metal = "#b9c0c8", weighs = 1 },
	stone = { metal = "#8b8a85", weighs = 0.8 },
	wood = { metal = "#8a6038", weighs = 0.35 },
	bone = { metal = "#e2d8bf", weighs = 0.4 },
	crystal = { metal = "#8fd6f2", weighs = 0.7 },
}

-- How much thicker a look draws things.
local CHUNK = { realistic = 1, toon = 1.55, low_poly = 1.2, pixel = 1.35, hand_drawn = 1.2 }

local COMMON = {
	look = "realistic", made_of = "metal", guard = "bar", pommel = "ball", single = false, double = false, spike = false,
	taper = 0.72, point = 2.2, curve = 0, wave = 0, teeth = 0, beard = 0, wear = 0.3, seed = 1,
	trim = "#b48a3c", leather = "#4a2f1f", wood = "#6d4a2c", cloth = "none", gem = "none", glow = "none",
	thick = 0.007, head = 0.2, guard_wide = 0.2, handle_thick = 0.0145,
}

-- The kinds, with what each starts as. `holds` is how far up its handle the
-- hand is, for one with a hilt; `wraps` how far each way its wrap runs from
-- the hand, for one on a haft.
local KINDS = {
	{ id = "sword", name = "Sword", style = "sword", holds = 0.62, length = 0.95, width = 0.052, handle = 0.13, guard_wide = 0.2 },
	{ id = "greatsword", name = "Greatsword", style = "greatsword", holds = 0.78, length = 1.42, width = 0.075, thick = 0.009, handle = 0.32, guard_wide = 0.34, handle_thick = 0.0165, taper = 0.66 },
	{ id = "curved_sword", name = "Curved sword", style = "sword", holds = 0.72, length = 0.92, width = 0.036, handle = 0.22, guard = "disc", guard_wide = 0.17, single = true, curve = 0.24, taper = 0.86, point = 1.6, pommel = "none", leather = "#23262e" },
	{ id = "dagger", name = "Dagger", style = "daggers", holds = 0.6, length = 0.36, width = 0.036, thick = 0.006, handle = 0.1, guard_wide = 0.1, handle_thick = 0.013, taper = 0.7, point = 2.6 },
	{ id = "spear", name = "Spear", style = "spear", wraps = 0.16, length = 1.5, width = 0.075, thick = 0.014, head = 0.32, handle = 0.75, guard = "none", guard_wide = 0.16, handle_thick = 0.0165, point = 2.2, pommel = "none", cloth = "#8a2a2a" },
	{ id = "axe", name = "Axe", style = "axe", wraps = 0.11, length = 0.66, width = 0.2, thick = 0.034, head = 0.17, handle = 0.18, beard = 0.7, handle_thick = 0.016, pommel = "none" },
	{ id = "hammer", name = "Hammer", style = "hammer", wraps = 0.2, length = 0.94, width = 0.18, thick = 0.17, head = 0.19, handle = 0.3, handle_thick = 0.02, pommel = "none" },
	{ id = "mace", name = "Mace", style = "hammer", wraps = 0.1, length = 0.66, width = 0.15, thick = 0.007, head = 0.17, handle = 0.16, handle_thick = 0.0155, pommel = "none" },
	{ id = "staff", name = "Staff", style = "staff", wraps = 0.13, length = 0.98, width = 0.2, head = 0.2, handle = 0.85, handle_thick = 0.018, pommel = "none", gem = "#58c8ff" },
	{ id = "claws", name = "Claws", style = "claws", holds = 0.5, length = 0.32, width = 0.02, thick = 0.005, handle = 0.06, single = true, curve = 0.35, taper = 0.6, point = 5, guard = "none", handle_thick = 0.012, pommel = "none" },
}
Forge.KINDS = KINDS

-- The kind called `id`, or nil.
function Forge.kind(id: string?)
	for _, kind in KINDS do
		if kind.id == id then
			return kind
		end
	end
	return nil
end

local function ids(): string
	local out = {}
	for _, kind in KINDS do
		table.insert(out, kind.id)
	end
	return table.concat(out, ", ")
end

local function start(kind, made_of: string?, key: string)
	if key == "metal" then
		return MADE_OF[made_of or "metal"].metal
	elseif kind[key] ~= nil then
		return kind[key]
	end
	return COMMON[key]
end

-- "#rrggbb" of a colour written with or without how solid it is, "none", or
-- nil for words that are no colour.
local function colour_of(value: any): string?
	local text = string.lower(string.gsub(tostring(value), "%s", ""))
	if text == "none" then
		return text
	end
	local three = string.match(text, "^#(%x%x%x)$")
	if three then
		return "#" .. string.gsub(three, "%x", "%0%0")
	end
	return string.match(text, "^(#%x%x%x%x%x%x)$") or string.match(text, "^(#%x%x%x%x%x%x)%x%x$")
end

--- The whole of what is chosen, from what was asked (`asked`, by key) laid
--- over what a weapon was made with (`before`, or nil). A number out of its
--- range is held to it, and a word it doesn't know is an error that says
--- which it takes.
function Forge.choose(asked: { [string]: any }, before: { [string]: any }?): { [string]: any }
	local id = asked.kind or (before and before.kind) or "sword"
	local kind = Forge.kind(id)
	if not kind then
		error(`The forge has no kind called {tostring(id)}. It makes: {ids()}.`, 0)
	end
	-- Another kind starts from its own sizes, and keeps how it looks.
	local kept = before
	if before and before.kind ~= id then
		kept = {}
		for _, key in { "look", "made_of", "metal", "edge", "trim", "leather", "wood", "gem", "glow", "wear", "seed" } do
			kept[key] = before[key]
		end
	end
	local out = { kind = id }
	for word, options in Forge.WORDS do
		local value = asked[word]
		if value ~= nil and not table.find(options, value) then
			error(`{word} is one of {table.concat(options, ", ")}, not {tostring(value)}.`, 0)
		end
		out[word] = value or (kept and kept[word]) or start(kind, nil, word)
	end
	for _, number in Forge.NUMBERS do
		local value = tonumber(asked[number.key]) or (kept and kept[number.key]) or start(kind, nil, number.key)
		value = max(number.from, min(number.to, value))
		out[number.key] = if number.whole then floor(value + 0.5) else floor(value * 10000 + 0.5) / 10000
	end
	for _, switch in Forge.SWITCHES do
		local value = asked[switch.key]
		if type(value) ~= "boolean" then
			value = kept and kept[switch.key]
		end
		if value == nil then
			value = start(kind, nil, switch.key)
		end
		out[switch.key] = value == true
	end
	for _, one in Forge.COLOURS do
		local value = nil
		if asked[one.key] ~= nil and asked[one.key] ~= "" then
			value = colour_of(asked[one.key])
			if value == nil then
				error(`{one.key} is a colour such as #b48a3c{if start(kind, nil, one.key) == "none" or one.key == "cloth" then ", or none" else ""}, not {tostring(asked[one.key])}.`, 0)
			end
		elseif kept and kept[one.key] and not (one.key == "metal" and asked.made_of and asked.made_of ~= kept.made_of) then
			value = kept[one.key]
		end
		out[one.key] = value or start(kind, out.made_of, one.key)
	end
	for key, usual in Forge.EXTRAS do
		if asked["has_" .. key] == false then
			out[key] = "none"
		elseif asked["has_" .. key] == true and out[key] == "none" then
			out[key] = usual
		end
	end
	return out
end

-- KEPT IN WORDS --------------------------------------------------------

-- The order the words are written in.
local ORDER = { "look", "made_of" }
for _, number in Forge.NUMBERS do
	table.insert(ORDER, number.key)
end
for _, more in { "guard", "pommel", "single", "double", "spike" } do
	table.insert(ORDER, more)
end
for _, one in Forge.COLOURS do
	table.insert(ORDER, one.key)
end

--- A choice in words, such as "sword, length 1.1, glow #ff7a2a": its kind and
--- whatever isn't as that kind starts.
function Forge.words(chosen): string
	local kind = Forge.kind(chosen.kind)
	local out = { chosen.kind }
	for _, key in ORDER do
		local value = chosen[key]
		if value ~= nil and value ~= start(kind, chosen.made_of, key) then
			table.insert(out, `{key} {if value == true then "yes" elseif value == false then "no" else tostring(value)}`)
		end
	end
	return table.concat(out, ", ")
end

--- The choice words say, or nil for words the forge didn't write.
function Forge.read(words: string?): { [string]: any }?
	local id, more = string.match(words or "", "^%s*([%l_]+)%s*,?(.*)$")
	if not Forge.kind(id) then
		return nil
	end
	local asked: { [string]: any } = { kind = id }
	for key, value in string.gmatch(more, "([%l_]+)%s+([^,%s]+)") do
		asked[key] = if value == "yes" then true elseif value == "no" then false else value
	end
	local ok, chosen = pcall(Forge.choose, asked)
	return if ok then chosen else nil
end

--- A choice as the form that shapes it keeps it: every part has a value of
--- its own, and what it may do without a switch.
function Forge.form(chosen): { [string]: any }
	local state = table.clone(chosen)
	for key, usual in Forge.EXTRAS do
		state["has_" .. key] = chosen[key] ~= "none"
		state[key] = if chosen[key] == "none" then usual else chosen[key]
	end
	state.edge = Forge.sharp(chosen)
	return state
end

--- What somebody changed in a filled-in form. The rest says what the weapon
--- was, `before`, and shouldn't hold back what follows from a change: another
--- kind has sizes of its own, and another metal another edge.
function Forge.touched(form: { [string]: any }, before): { [string]: any }
	local was, out = Forge.form(before), {}
	for key, value in form do
		local old = was[key]
		local same = value == old
		if type(value) == "number" and type(old) == "number" then
			same = math.abs(value - old) < 0.00051
		elseif type(value) == "string" and type(old) == "string" then
			same = string.lower(value) == string.lower(old)
		end
		if not same then
			out[key] = value
		end
	end
	return out
end

-- WHAT IT COMES TO -----------------------------------------------------

-- How tall each pommel is, for how thick the handle is.
local POMMEL = { ball = 2.15, disc = 3.1, ring = 3.3, spike = 3.1, gem = 2.1, none = 0.8 }

-- A paler shade of a colour, for an edge nobody chose one for.
local function paler(colour: string): string
	local out = "#"
	for at = 2, 6, 2 do
		local v = tonumber(string.sub(colour, at, at + 1), 16) or 200
		out ..= string.format("%02x", floor(v + (255 - v) * 0.5 + 0.5))
	end
	return out
end

--- The colour of its sharpened edge.
function Forge.sharp(chosen): string
	return if chosen.edge and chosen.edge ~= "none" then chosen.edge else paler(chosen.metal)
end

--- The numbers the recipe draws from, all heights from the weapon's butt.
function Forge.layout(chosen, name: string)
	local kind = Forge.kind(chosen.kind)
	local chunk = CHUNK[chosen.look]
	local wide = 1 + (chunk - 1) * 0.5
	local r = chosen.handle_thick * wide
	local L = {
		kind = chosen.kind, name = name, look = chosen.look, made_of = chosen.made_of, seed = chosen.seed, chunk = chunk,
		width = chosen.width * wide, thick = chosen.thick * (1 + (chunk - 1) * 1.2), grip_wide = r,
		taper = chosen.taper, point = chosen.point, curve = chosen.curve, wave = chosen.wave, teeth = chosen.teeth, wear = chosen.wear,
		single = chosen.single, double = chosen.double, spike = chosen.spike, beard = chosen.beard,
		guard = chosen.guard, guard_wide = chosen.guard_wide * wide, pommel = chosen.pommel,
		metal = chosen.metal, edge = Forge.sharp(chosen),
		trim = chosen.trim, leather = chosen.leather, wood = chosen.wood,
		reach_out = chosen.head,
	}
	for _, key in { "cloth", "gem", "glow" } do
		-- The recipe's reader takes a missing one as null.
		L[key] = if chosen[key] == "none" then false else chosen[key]
	end
	if chosen.kind == "claws" then
		L.hand = r
		L.neck = r + chosen.handle
		L.tip = L.hand + chosen.length
		L.wrap = { 0, r * 2 }
	elseif kind.holds then
		local foot = r * POMMEL[chosen.pommel]
		L.wrap = { foot, foot + chosen.handle }
		L.hand = foot + chosen.handle * kind.holds
		L.neck = foot + chosen.handle + 0.016 * chunk
		L.tip = max(L.hand + chosen.length, L.neck + 0.05)
	else
		L.hand = chosen.handle
		L.tip = L.hand + chosen.length
		local head = if chosen.kind == "spear" or chosen.kind == "mace" then chosen.head elseif chosen.kind == "staff" then L.width else 0
		L.neck = max(L.hand + 0.05, L.tip - head)
		L.wrap = { max(r * 2, L.hand - kind.wraps), min(L.neck - r * 4, L.hand + kind.wraps * 0.8) }
	end
	return L
end

--- A place to a tenth of a millimetre, so a form shows a number to read.
function Forge.tidy(place: { number }): { number }
	local out = {}
	for i, value in place do
		out[i] = floor(value * 10000 + 0.5) / 10000
	end
	return out
end

--- Where the hand is on the drawing, the way it points and its edge's two
--- ends, in the model's own metres.
function Forge.places(L)
	local from, to = { L.width / 2, L.neck, 0 }, { 0, L.tip, 0 }
	if L.kind == "axe" then
		local y = L.tip - L.width * 0.5
		from, to = { L.reach_out * 0.9, y - L.width * (0.5 + 0.3 * L.beard), 0 }, { L.reach_out * 0.9, max(y + L.width * 0.5, L.tip), 0 }
	elseif L.kind == "hammer" then
		from, to = { L.reach_out, L.tip - L.width, 0 }, { L.reach_out, L.tip, 0 }
	elseif L.kind == "mace" then
		from, to = { L.width / 2, L.neck, 0 }, { L.width / 2, L.tip, 0 }
	elseif L.kind == "staff" then
		from, to = { 0, L.neck, 0 }, { 0, L.tip, 0 }
	end
	return { grip = Forge.tidy({ 0, L.hand, 0 }), forward = { 0, 1, 0 }, edge_from = Forge.tidy(from), edge_to = Forge.tidy(to) }
end

local function bulk(chosen): number
	local size = chosen.width * chosen.thick
	if chosen.kind == "axe" or chosen.kind == "hammer" then
		size *= chosen.head * (if chosen.double then 1.6 else 1)
	elseif chosen.kind == "mace" then
		size = chosen.width * chosen.width * chosen.head
	elseif chosen.kind == "spear" or chosen.kind == "staff" then
		size = chosen.handle_thick * chosen.handle_thick * (chosen.length + chosen.handle)
	else
		size *= chosen.length
	end
	return size * (if chosen.kind == "staff" then 1 else MADE_OF[chosen.made_of].weighs)
end

local function near(value: number): number
	return floor(value * 20 + 0.5) / 20
end

--- How a weapon of this shape fights beside its kind as it starts, which is 1
--- all round: a longer one reaches further, a heavier one hits harder and
--- throws further and is slower. A bigger head than a hand could lift stops
--- counting.
function Forge.fights(chosen)
	local plain = Forge.choose({ kind = chosen.kind })
	local weighs = 0.3 + 0.7 * bulk(chosen) / bulk(plain)
	local long = chosen.length / plain.length
	return {
		power = max(0.4, min(3, near(weighs ^ 0.45 * (if chosen.teeth > 0 then 1.05 else 1)))),
		pace = max(0.5, min(1.8, near((weighs * long) ^ -0.25))),
		reach = max(0.3, min(4, near(long))),
		knock = max(0.2, min(3, near(weighs ^ 0.5))),
	}
end

-- WRITTEN FOR THE RECIPE -----------------------------------------------

local function json(value): string
	if type(value) == "table" then
		local out = {}
		if #value > 0 then
			for _, one in value do
				table.insert(out, json(one))
			end
			return `[{table.concat(out, ",")}]`
		end
		local keys = {}
		for key in value do
			table.insert(keys, key)
		end
		table.sort(keys)
		for _, key in keys do
			table.insert(out, `"{key}":{json(value[key])}`)
		end
		return `\{{table.concat(out, ",")}\}`
	elseif type(value) == "string" then
		return `"{string.gsub(value, '[%c"\\]', "")}"`
	elseif type(value) == "number" then
		return string.format("%.6g", value)
	end
	return tostring(value)
end

-- The three that may be missing are null for the recipe, which asks for that.
local function numbers(L): string
	return (string.gsub(json(L), '"(%l+)":false', function(key)
		return if key == "cloth" or key == "gem" or key == "glow" then `"{key}":null` else nil
	end))
end

--- The recipe of the model this layout draws.
function Forge.model(L): string
	return recipe.model(numbers(L))
end

--- The recipe of its picture. With `upright` it stands tip up, as a flat game
--- draws it in a hand; otherwise it lies across, as a list shows it.
function Forge.picture(L, upright: boolean): string
	local seen = table.clone(L)
	seen.upright = upright
	seen.dots = if upright then max(24, min(96, floor(L.tip * 48 + 0.5))) else 48
	return recipe.picture(numbers(seen))
end

return Forge
