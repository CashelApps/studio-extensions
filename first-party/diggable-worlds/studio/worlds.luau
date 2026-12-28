-- Puts one of the ready-made worlds into the game: what lies under its
-- land, how each ground is drawn, and the rules, tools and bags that go
-- with it.
local Build = require("./build")
local Core = require("game/core")
local Earth = require("./earth")
local Grounds = require("./grounds")
local Kit = require("./kit")
local Presets = require("./presets")
local World = require("./world")

local Worlds = {}

--- The ready-made world called `word`, or the reason there's none.
function Worlds.named(word: string)
	local preset = Presets.named(word)
	if not preset then
		local names = {}
		for _, one in Presets.LIST do
			table.insert(names, one.name)
		end
		Kit.stop(`There's no ready-made world called {word}. There is {Kit.join(names)}.`)
	end
	return preset
end

-- How a world's surfaces are written: at most 32 entries and 4,000
-- characters.
local function drawn(surfaces: string, preset): string
	local out = Grounds.with_looks(surfaces, preset.looks or {})
	if preset.style and not string.find(string.lower(out), "%f[%w]all%s*:") then
		out = `all: style {preset.style}; {out}`
	end
	return out
end

-- The rules `text` with each ground in the colour `looks` draws it: a flat
-- game draws its blocks in the colours of its rules.
local function coloured(text: string, looks): string
	local rules = (Core.read_ground(text, Grounds.KNOWN))
	for _, row in rules.rows do
		row.colour = row.colour or Grounds.hex(string.match(looks[row.name] or "", "colour (#%x+)"))
	end
	return Core.write_ground(rules)
end

--- Adds the edits that put `preset` in the game, on `read`, what
--- `World.read` answers. `how` is {cover: "auto"|"all"|"keep", rules,
--- size, deep, strokes}. With a list as `strokes` it only shows the world:
--- what covers the land in its ground is added there and not done, and the
--- edits leave out the rules. Answers `read` as it is
--- afterwards and what to say.
function Worlds.use(edits: { any }, read, preset, how)
	local after = table.clone(read)
	local notes = {}
	-- What its players call the ground on top.
	local top = Core.rule((Core.read_ground(preset.ground, Grounds.KNOWN)), preset.surface).called or Core.said(preset.surface)
	top = string.lower(top)
	local texts = {
		ground = preset.ground,
		tools = preset.tools,
		bags = preset.bags,
	}
	local rules = how.rules ~= false
	if read.flat then
		texts.ground = coloured(texts.ground, preset.looks or {})
	end
	after.veins = preset.veins
	if rules then
		after.ground, after.tools, after.bags = texts.ground, texts.tools, texts.bags
	end
	local host
	if read.flat then
		-- A flat mine has one stack, under its own surface.
		after.layers = string.gsub(preset.layers, "^all", preset.surface)
		after.layers = Core.trim((string.match(after.layers, "^[^;]*")))
		after.surface = preset.surface
		local note
		after.mine, note = Build.mine(edits, { layers = after.layers, veins = after.veins })
		host = after.mine.object
		if not read.mine then
			table.insert(notes, "Made a mine for it to lie in, under the player's feet.")
		end
		table.insert(notes, note)
	elseif read.blocks then
		-- The game's own scripts lay its blocks, so what lies where is
		-- theirs: only what each block is comes from the world.
		after.layers, after.veins = "", ""
	else
		local land, fresh = read.land, false
		if land and land.endless then
			Kit.stop(`{land.name} is endless land, which can't be dug. {World.ENDLESS}`)
		end
		if land == nil then
			-- Deep enough for the world's lowest ore.
			local lowest = 0
			for _, vein in (Core.read_veins(preset.veins, Grounds.KNOWN)) do
				lowest = math.max(lowest, vein.to or vein.from + 20)
			end
			local size, deep = how.size or 200, how.deep or math.clamp(lowest + 5, 40, 400)
			local note
			land, note = Build.land(edits, size, deep)
			fresh = true
			table.insert(notes, `Added a flat piece of land, {Kit.figure(size)} m across, under the player.`)
			table.insert(notes, note)
		end
		after.land, host = land, land.id
		after.layers = preset.layers
		after.surface = preset.surface
		local surveyed = read.surveyed
		if fresh or not surveyed then
			-- New land is covered in the first ground its layers name.
			after.layers = (string.gsub(preset.layers, "^all", preset.surface)) .. "; " .. preset.layers
		else
			local cover = how.cover or "auto"
			local paint = Earth.covers(read, preset.surface) and cover ~= "keep" or cover == "all" and surveyed.kinds > 1
			if how.strokes then
				if paint then
					table.insert(how.strokes, Earth.cover(preset.surface))
				else
					after.surface = surveyed.surface
				end
			elseif paint then
				local ok, answer = pcall(studio.sculpt_terrain, {
					terrain = land.id,
					reason = `Cover the land in {Core.said(preset.surface)}`,
					strokes = { Earth.cover(preset.surface) },
				})
				if ok and answer.strokes[1] and answer.strokes[1].status == "applied" then
					table.insert(notes, `Covered {land.name} in {top}.`)
				else
					after.surface = surveyed.surface
				end
			else
				after.surface = surveyed.surface
				if surveyed.surface ~= preset.surface then
					table.insert(
						notes,
						`{land.name} keeps the ground it has on top; ask for cover "all" to make it {top}.`
					)
				end
			end
		end
		Build.under(edits, land.id, after.layers, after.veins, Build.leaves(read.leaves, read.site and read.ground, after.ground))
		after.sheer = true
	end
	-- Rules draw nothing, so a view has no need of them.
	if rules and not how.strokes then
		local made, shared = Build.rules(edits, texts, host, preset.looks)
		after.site = after.site or { object = host }
		if read.blocks then
			after.blocks = table.clone(read.blocks)
			after.blocks.which = made.blocks or read.blocks.which
			if made.blocks then
				table.insert(notes, "Which ground each block is was worked out from its colour. Change any with set_rules' blocks, such as \"1 Grass, 2 Ground, 3 Rock\".")
			end
		end
		table.insert(notes, shared)
	end
	if read.flat or read.blocks then
		return after, notes
	end
	local surfaces = drawn(read.surfaces, preset)
	if #surfaces <= 4000 then
		after.surfaces = surfaces
		if surfaces ~= read.surfaces then
			table.insert(edits, Kit.set(Build.world(edits).id, "ground_surfaces", { text = surfaces }))
		end
	else
		table.insert(notes, "Its grounds keep their own looks: the world's ground surfaces have no room for more.")
	end
	return after, notes
end

return Worlds
