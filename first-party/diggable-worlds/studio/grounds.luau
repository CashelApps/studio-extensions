-- The kinds of ground Cashel's land is made of, as every tool of the kit
-- names and colours them.
local Core = require("game/core")

local Grounds = {}

-- What an open tunnel is drawn in.
Grounds.CAVE = "#1b1820"

-- Every ground's name, spelt as the land spells it, and the same ones
-- ready to look a word up in.
Grounds.NAMES = {}
for _, look in Core.GROUNDS do
	table.insert(Grounds.NAMES, look[1])
end
Grounds.KNOWN = Core.names(Grounds.NAMES)

-- The ground `word` names, as the land spells it, or nil.
function Grounds.named(word)
	return type(word) == "string" and Grounds.KNOWN[Core.plain(word)] or nil
end

-- A `#rrggbb` in lower case, or nil.
local function hex(word)
	return type(word) == "string" and string.match(word, "^#%x%x%x%x%x%x$") and string.lower(word) or nil
end
Grounds.hex = hex

-- What colour each ground has in a game whose world's ground surfaces are
-- `surfaces`, such as "Basalt: stone, colour #26262c; Brick: off".
function Grounds.colours(surfaces)
	local out = {}
	for _, look in Core.GROUNDS do
		out[look[1]] = look[2]
	end
	for entry in string.gmatch(surfaces or "", "[^;\n]+") do
		local name, fields = string.match(entry, "^%s*([^:]-)%s*:(.*)$")
		local ground = Grounds.named(name)
		local colour = fields and hex(string.match(fields, "%f[%w]colou?r%s+(#%x+)"))
		if ground and colour then
			out[ground] = colour
		end
	end
	return out
end

-- `surfaces` with each ground of `looks` drawn as it says, and every other
-- entry kept as it was. `looks` maps a ground's name to the words after
-- its colon.
function Grounds.with_looks(surfaces, looks)
	local out, done = {}, {}
	for entry in string.gmatch(surfaces or "", "[^;\n]+") do
		entry = Core.trim(entry)
		local ground = Grounds.named(string.match(entry, "^([^:]-)%s*:") or "")
		if ground and looks[ground] then
			if not done[ground] then
				table.insert(out, `{ground}: {looks[ground]}`)
				done[ground] = true
			end
		elseif entry ~= "" then
			table.insert(out, entry)
		end
	end
	for _, name in Grounds.NAMES do
		if looks[name] and not done[name] then
			table.insert(out, `{name}: {looks[name]}`)
		end
	end
	return table.concat(out, "; ")
end

-- How bright a `#rrggbb` looks, from 0 to 1.
function Grounds.bright(colour)
	local r, g, b = string.match(colour, "^#(%x%x)(%x%x)(%x%x)$")
	if r == nil then
		return 0.5
	end
	return (0.299 * tonumber(r, 16) + 0.587 * tonumber(g, 16) + 0.114 * tonumber(b, 16)) / 255
end

return Grounds
