-- What the popup's live views show: the open game's own land with a piece
-- cut out of it, so the layers, ore and caves in its wall are seen as
-- players will dig through them, each with its name. A view works on a copy
-- of the game, and can first lay what the page says or what a ready-made
-- world has, shape the hills or carve the caves the page asks for.
local Build = require("./build")
local Core = require("game/core")
local Earth = require("./earth")
local Figures = require("./figures")
local Grounds = require("./grounds")
local Kit = require("./kit")
local Page = require("./page")
local Picture = require("./picture")
local World = require("./world")
local Worlds = require("./worlds")

-- The least and most of the ground a view cuts open until someone says how
-- far down to look, in metres.
local SHALLOW, DEEP = 14, 60
-- How much wider than deep a cut is, to fill a view.
local WIDE = 1.2
-- How far to one side of straight on a view looks from, in degrees.
local TURNED = 16
-- How many places along the cut its ground's height is read at.
local PLACES = 25
-- The most rows of blocks a flat mine shows.
local MOST_ROWS = 48
-- How many ores a view names; more would hide the ground they are in.
local MOST_ORES = 8
-- The most characters a drawing's label holds, the most of them a layer's
-- name takes, and the least room a view needs to cut land open in, in metres.
local MOST_LABEL, MOST_LAYER, LEAST_LAND = 32, 18, 4
-- Names are light, as the Studio writes them on dark plates.
local NAMES = "#ffffffff"
-- Where the ores' names start in a view with room for them, and the most and
-- the least room for the lines to them, as shares of its height.
local ORES, MARK, LEAST_MARK = 0.04, 0.12, 0.04

-- `x` no lower than `low` and no higher than `high`, or halfway between
-- them where there is no room.
local function within(x: number, low: number, high: number): number
	return if low > high then (low + high) / 2 else math.clamp(x, low, high)
end

-- How far down to cut: past where the lowest ore of `figures` starts, so
-- every one shows, or as far as `asked`.
local function depth_of(figures, asked: number?): number
	local deep = SHALLOW
	for i, band in figures.bands do
		if i > 1 then
			deep = math.max(deep, band.from + 5)
		end
	end
	for _, vein in figures.veins do
		deep = math.max(deep, vein.from + 6)
	end
	deep = asked or math.min(deep, DEEP)
	-- Land has a bottom, and a hole through it shows nothing.
	return math.max(math.min(deep, (figures.room or math.huge) - 0.5), 1)
end

-- Where the wall of the cut stands on `land`, in metres from its middle:
-- {along, at, reach, middle, long}. The wall runs left to right, or front
-- to back when `along`, `reach` metres each way from `middle`, and the
-- ground is taken out for `long` metres in front of it.
local function wall_of(where, land, deep: number)
	local along = Kit.pick(where, "cut_way", { "across", "along" }, "across") == "along"
	local half = { land.size[1] / 2, land.size[2] / 2 }
	-- Which of x and z the wall runs in, and which it faces.
	local runs, faces = if along then 2 else 1, if along then 1 else 2
	local reach = (Kit.number(where, "cut_wide", 4, 1000) or deep * WIDE) / 2
	reach = math.min(reach, half[runs] - 0.5)
	local at, middle = 0, 0
	local share = Kit.number(where, "cut_at", -100, 100)
	if share then
		at = share / 100 * (half[faces] - 2)
	else
		-- Right in front of the player, who then stands at its edge.
		local player = World.players()[1]
		if player then
			local x, z = player.position[1] - land.position[1], player.position[3] - land.position[3]
			if math.abs(x) < half[1] and math.abs(z) < half[2] then
				local from = { x, z }
				at, middle = from[faces] + 1.6, from[runs]
			end
		end
	end
	at = within(at, -half[faces] + 1, half[faces] - 2)
	middle = within(middle, reach - half[runs] + 0.5, half[runs] - reach - 0.5)
	return {
		along = along,
		at = at,
		middle = middle,
		reach = reach,
		long = math.min(math.max(deep * 2.2, reach * 2.2), half[faces] - at),
	}
end

-- The place `across` metres right of the wall's middle, as someone facing
-- it sees it, and `out` metres in front of it, in metres from the land's
-- middle.
local function spot(wall, across: number, out: number): (number, number)
	if wall.along then
		return wall.at + out, wall.middle - across
	end
	return wall.middle + across, wall.at + out
end

-- How high the ground stands along `wall`, as a question asked with how far
-- right of its middle a place is.
local function heights_of(land, wall)
	local points = {}
	for i = 0, PLACES - 1 do
		local x, z = spot(wall, (i / (PLACES - 1) * 2 - 1) * wall.reach, -0.2)
		points[i + 1] = { x, z }
	end
	local read = World.heights(land, points)
	local low, high = math.huge, -math.huge
	for i = 1, PLACES do
		local height = read[i] or land.position[2]
		read[i] = height
		low, high = math.min(low, height), math.max(high, height)
	end
	return function(across: number): number
		local place = math.clamp((across / wall.reach + 1) / 2, 0, 1) * (PLACES - 1)
		local i = math.min(math.floor(place), PLACES - 2)
		return read[i + 1] + (read[i + 2] - read[i + 1]) * (place - i)
	end,
		low,
		high
end

-- Hides what would hang in the air over the cut, on the view's copy.
local function clear(edits: { any }, land, wall, keep: { [string]: boolean })
	local ok, rows = pcall(World.every, { limit = 100, fields = { "shape", "player" } })
	for _, row in if ok then rows else {} do
		local at = row.position
		if type(at) ~= "table" or at[3] == nil or row.parent.kind ~= "scene" or keep[row.id] or row.id == land.id then
			continue
		end
		local x, z = at[1] - land.position[1], at[3] - land.position[3]
		local out = if wall.along then x - wall.at else z - wall.at
		local across = if wall.along then z - wall.middle else x - wall.middle
		if out > -0.5 and out < wall.long + 4 and math.abs(across) < wall.reach + 1 then
			table.insert(edits, Kit.set(row.id, "visible", { bool = false }))
		end
	end
end

-- The kind of ground a material called `name` is the look of, as the game
-- matches them: "Mossy Rock Mat" is no ground's, "Rock mat" is Rock's.
local function look_of(name: string): string
	local plain = Core.plain(name)
	return string.match(plain, "^(.+)material$") or string.match(plain, "^(.+)mat$") or plain
end

-- The game's materials by the ground each is the look of, as {id, drawn}:
-- by their names first, then by their ids. `drawn` is true for one the
-- Studio drew for the ground, whose pictures are named after it.
local function looks_in_game(): { [string]: any }
	local ok, materials = pcall(studio.read_game_json, { path = "game.json", part = "materials" })
	local ids = {}
	for id, material in if ok and type(materials) == "table" then materials else {} do
		if type(id) == "string" and type(material) == "table" then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	local out = {}
	for _, by_id in { false, true } do
		for _, id in ids do
			local material = materials[id]
			local name = look_of(if by_id then id else material.name or id)
			if out[name] == nil then
				local drawn = false
				for _, value in material do
					drawn = drawn or type(value) == "string" and string.sub(value, 1, #id + 1) == id .. "-"
				end
				out[name] = { id = id, drawn = drawn and string.sub(id, 1, 7) == "ground-" }
			end
		end
	end
	return out
end

-- Gives the grounds of `figures` that a view can't show as the game will
-- the plain colour of their surface, on the view's copy. The Studio draws a
-- ground's surface once it is really in the game, so one that is new here,
-- or that `surfaces` draws otherwise than `before` did, has none yet.
local function colour_new(edits: { any }, figures, surfaces: string, before: string)
	local named, was = looks_in_game(), Grounds.looks(before)
	local shown = { [figures.surface] = true }
	for _, list in { figures.bands, figures.veins } do
		for _, one in list do
			shown[one.ground] = true
		end
	end
	for ground, look in Grounds.looks(surfaces) do
		local colour, has = Grounds.painted(look), named[Core.plain(ground)]
		-- A material of the game's own stays the ground's look.
		if shown[ground] and colour and (has == nil or has.drawn and was[ground] ~= look) then
			table.insert(edits, {
				edit = "set_material",
				material = has and has.id or "ground-" .. Core.plain(ground),
				definition = {
					name = ground,
					colour = colour .. "ff",
					roughness = tonumber(string.match(look, "roughness%s+([%d%.]+)")) or 0.9,
				},
			})
		end
	end
end

-- The colour for a line over ground of the colour `under`: `own` where it
-- stands out there, else white on dark ground and black on light.
local function over(under: string, own: string?): string
	if own and Grounds.apart(own, under) >= 0.3 then
		return own .. "ff"
	end
	return if Grounds.bright(under) > 0.6 then "#10151cff" else "#ffffffff"
end

-- `name` with `after` behind it, the name cut where the two are more than
-- `most` letters.
local function short(name: string, after: string, most: number): string
	local room = math.max(math.min(most, MOST_LABEL) - #after, 4)
	local cut = if (utf8.len(name) or #name) > room then utf8.offset(name, math.max(room - 2, 2)) else nil
	return (if cut then string.sub(name, 1, cut - 1) .. "..." else name) .. after
end

-- Names what a cut shows: each layer down its left side, with a line where
-- the next one starts, and each ore beside them, with a line from the depth
-- it starts at. `at` gives the place `across` metres right of the middle and
-- `depth` metres down, and `reach` is how far the cut goes to each side.
local function names(figures, picture, reach: number, deep: number, at)
	local out = {}
	local function under(depth: number): string
		for _, band in figures.bands do
			if depth < (band.to or math.huge) then
				return figures.colours[band.ground] or "#808080"
			end
		end
		return "#808080"
	end
	-- How far across the cut is at `x` in the picture, `depth` metres down.
	local function across_at(x: number, depth: number): number
		local low, high = -reach, reach
		for _ = 1, 16 do
			local middle = (low + high) / 2
			if picture:at(at(middle, depth)) < x then
				low = middle
			else
				high = middle
			end
		end
		return low
	end
	-- Writes `rows` from `x` on, each {text, depth, over}, `over` for one that
	-- stands on top of its place.
	local function write(rows, x: number)
		for _, row in rows do
			row.across = x + Picture.width(row.text) / 2
			local _, up, tall = picture:at(at(across_at(row.across, row.depth), row.depth))
			row.up, row.tall = up + (if row.over then Picture.ROW * 0.6 else 0), tall
		end
		Picture.settle(rows)
		for _, row in rows do
			table.insert(out, { kind = "label", at = picture:place(row.across, row.up, row.tall), text = row.text, colour = NAMES })
		end
	end

	local lists, ores = Figures.ores(figures), {}
	local longest = 0
	for i, vein in figures.veins do
		if vein.from < deep then
			local after = ` from {lists[i].from}`
			longest = math.max(longest, Picture.width(lists[i].ore .. after))
			table.insert(ores, { ground = vein.ground, name = lists[i].ore, after = after, depth = vein.from })
		end
	end
	table.sort(ores, function(a, b)
		return a.depth < b.depth
	end)
	while #ores > MOST_ORES do
		table.remove(ores)
	end

	local layers, ends, widest = {}, {}, 0
	-- A thin one on top is named over the ground.
	local _, _, tall = picture:at(at(0, 0))
	for i, band in Figures.seen(figures) do
		if band.from >= deep then
			break
		end
		local to = math.min(band.to or deep, deep)
		local thin = i == 1 and to < Picture.ROW * tall
		local text = short(figures.label(band.ground), "", MOST_LAYER)
		widest = math.max(widest, Picture.width(text))
		table.insert(layers, { text = text, depth = if thin then 0 else (band.from + to) / 2, over = thin })
		if to < deep then
			table.insert(ends, to)
		end
	end

	-- The layers' names start where the cut does, or before a narrow one, for
	-- the ores' to have room.
	local least, right = Picture.sides(widest + LEAST_MARK + longest)
	local mark = math.clamp(right - least - widest - longest, LEAST_MARK, MARK)
	local left = math.min((picture:at(at(-reach, 0))) + 0.015, right - longest - mark - widest)
	left = math.max(left, least)
	local start = math.max(math.min(ORES, right - longest), left + widest + mark)
	for _, depth in ends do
		table.insert(out, {
			kind = "line",
			from = at(-reach, depth),
			to = at(math.max(across_at(left + widest, depth), -reach * 0.5), depth),
			colour = over(under(depth + 0.01)),
		})
	end
	write(layers, left)
	for _, ore in ores do
		ore.text = short(ore.name, ore.after, Picture.letters(right - start))
	end
	write(ores, start)
	for _, ore in ores do
		table.insert(out, {
			kind = "line",
			from = at(across_at(start - mark * 0.8, ore.depth), ore.depth),
			to = picture:place(start - 0.005, ore.up, ore.tall),
			colour = over(under(ore.depth), figures.colours[ore.ground]),
		})
	end
	return out
end

-- A flat game's mine as it would be with everything near its middle dug
-- away: its blocks laid on the view's copy, each run of one ground as one.
local function flat_view(where, read, says: string?)
	local mine = read.mine
	if mine == nil then
		Kit.stop("This flat game has no mine yet. Make one under Land and caves, or use a world.")
	end
	local settings = mine.settings
	local metres, size = settings.cell_metres or 1, settings.cell_size or 1
	local figures = Figures.of(read)
	local deep = depth_of(figures, Kit.number(where, "cut_depth", 2, 512))
	local most = math.min(MOST_ROWS, settings.deep or 100)
	local rows = math.clamp(math.ceil(deep / metres), math.min(6, most), most)
	local wide = settings.wide or 40
	local columns = math.min(wide, math.ceil(rows * WIDE))
	local first = (wide - columns) // 2
	local lying = { bands = figures.bands, veins = figures.veins, caves = settings.caves or 0, seed = settings.seed or 1, size = metres }
	local x, top = mine.position[1] - columns * size / 2, mine.position[2]
	local edits = {}
	for row = 1, rows do
		local from, was = 1, nil
		for column = 1, columns + 1 do
			local ground = if column <= columns then (Core.cell(lying, first + column, row)) or "" else nil
			if ground ~= was then
				if was and was ~= "" then
					local long = column - from
					local id = `cut-open-{row}-{from}`
					table.insert(edits, {
						edit = "create_object",
						object = id,
						name = `{figures.label(was)} {row}, {from}`,
						parent = { scene = World.scene() },
					})
					table.insert(edits, Kit.set(id, "size", { vector = { long * size, size } }))
					table.insert(edits, Kit.set(id, "position", Build.at(x + (from - 1 + long / 2) * size, top - (row - 0.5) * size, 0)))
					table.insert(edits, Kit.set(id, "colour", { colour = figures.colours[was] .. "ff" }))
				end
				from, was = column, ground
			end
		end
	end
	studio.apply_game_edits({ edits = edits, reason = "Show the mine dug open" })
	local down = rows * metres
	local reach = columns * size / 2
	local look = { min = { x, top - rows * size, 0 }, max = { x + columns * size, top + size * 2, 0 } }
	local picture = Picture.of(look, { look.min, look.max })
	return {
		says = `{if says then says .. ": " else ""}{Figures.layers(figures)}.`,
		look = look,
		drawings = names(figures, picture, reach, down, function(across, depth)
			return { mine.position[1] + across, top - depth / metres * size, 0 }
		end),
	}
end

-- Puts what the page's lists say in `read` in place of what the game has,
-- and gives whether they say anything: lists nobody has filled in don't.
local function listed(arguments, read): boolean
	if type(arguments.rule_list) ~= "table" or #arguments.rule_list == 0 then
		return false
	end
	read.surface = Grounds.named(Kit.given(arguments, "surface_name")) or read.surface
	if type(arguments.layer_list) == "table" then
		read.layers = Page.layers_of(
			read.layers,
			read.surface,
			arguments.layer_list,
			Kit.number(arguments, "top_thick", 0, 1000),
			Kit.number(arguments, "layers_wander", 0, 100)
		)
		if read.flat or read.bare then
			read.layers = Page.on_top(read.layers, read.surface)
		end
	end
	if type(arguments.ore_list) == "table" then
		read.veins = Page.veins_of(arguments.ore_list)
	end
	return true
end

-- Sets the ground on top of `read` to what a view of `land` cut open where
-- `where` says has there, once `strokes` have covered the land or left it.
-- Bare land has none yet, so the view covers it, as the game does.
local function on_top_there(where, read, land, strokes: { any })
	for _, stroke in strokes do
		if stroke.stroke == "paint" then
			return
		end
	end
	local surveyed = read.surveyed
	if surveyed == nil then
		table.insert(strokes, Earth.cover(read.surface))
	elseif surveyed.kinds > 1 then
		-- What lies there goes by the ground on top where it is cut.
		local place = wall_of(where, land, SHALLOW)
		read.surface = World.ground_at(land, spot(place, 0, -0.5)) or read.surface
	end
end

function run(input)
	local arguments = input.arguments or {}
	if type(input.handed) ~= "table" or input.handed.trying ~= true then
		Kit.stop("This one only fills the popup's live views, on a copy of the game. Use see_inside to cut the land open and read what is there.")
	end
	local shows = Kit.pick(arguments, "shows", { "ground", "world", "land" }, "ground")
	local asked = Kit.given(arguments, "land")
	local read = World.read(asked)
	if read.blocks then
		Kit.stop("This world is made of blocks, which the game's own scripts lay as it starts, so there is no land to cut open.")
	end
	local land = if read.flat then nil else World.need_land(asked)
	if land and math.min(land.size[1], land.size[2]) < LEAST_LAND then
		Kit.stop(`{land.name} is only {Kit.figure(land.size[1])} by {Kit.figure(land.size[2])} m, too small to cut open.`)
	end
	local edits, strokes = {}, {}
	local says, uneven = nil, false
	local before = read.surfaces or ""
	if shows == "ground" then
		local new = listed(arguments, read)
		if land then
			table.insert(edits, Kit.set(land.id, "dig_layers", { text = read.layers }))
			table.insert(edits, Kit.set(land.id, "dig_veins", { text = read.veins }))
			table.insert(edits, Kit.set(land.id, "dig_sheer", { bool = true }))
			-- Land in several grounds has other layers under each, so all of
			-- it shows the one the lists are about.
			local surveyed = read.surveyed
			if surveyed and surveyed.kinds > 1 then
				says = `Where {string.lower(Core.said(read.surface))} is on top`
			end
			if surveyed == nil or surveyed.kinds > 1 or Earth.covers(read, read.surface) then
				table.insert(strokes, Earth.cover(read.surface))
			end
		elseif read.mine and new then
			-- As deep as putting these in it makes it.
			read.mine = (Build.mine({}, { layers = read.layers, veins = read.veins }))
		end
	elseif shows == "world" then
		local board = arguments.worlds_board
		-- The card looked at comes before the world the game has, and that
		-- before the one picked on the Start page.
		local word = type(board) == "table" and Kit.given(board, "chosen")
			or Kit.given(arguments, "world_name")
			or Kit.given(arguments, "world")
		if word then
			local preset = Worlds.named(word)
			read = Worlds.use(edits, read, preset, {
				cover = Kit.pick(arguments, "cover", { "auto", "all", "keep" }, "auto"),
				rules = Kit.yes(arguments, "with_rules") ~= false,
				strokes = strokes,
			})
			says = preset.name
		end
		if land then
			on_top_there({}, read, land, strokes)
		end
	elseif land then
		local with = Kit.pick(arguments, "cut_shows", { "now", "hills", "caves", "both" }, "now")
		if with == "hills" or with == "both" then
			strokes = Earth.shape(arguments, land, 11)
			uneven = true
		end
		if with == "caves" or with == "both" then
			table.insert(strokes, (Earth.caves(arguments, land)))
		end
		on_top_there(arguments, read, land, strokes)
	end
	-- Where to cut and how deep is asked for beside the land's own view.
	local where = if shows == "land" then arguments else {}
	if land == nil then
		return flat_view(where, read, says)
	end

	local figures = Figures.of(read)
	colour_new(edits, figures, read.surfaces or "", before)
	local deep = depth_of(figures, Kit.number(where, "cut_depth", 2, 512))
	local wall = wall_of(where, land, deep)
	local height, low, high = heights_of(land, wall)
	local foot = low - deep
	if uneven then
		high = math.max(high, land.position[2] + (Kit.number(arguments, "shape_height", 0, 500) or 60))
	end
	-- Taken out from over the highest ground down to the foot of the cut.
	local top = high + 2
	local x0, z0 = spot(wall, -wall.reach, 0)
	local x1, z1 = spot(wall, wall.reach, wall.long)
	table.insert(strokes, {
		stroke = "remove",
		area = { { math.min(x0, x1), math.min(z0, z1) }, { math.max(x0, x1), math.max(z0, z1) } },
		height = (top + foot) / 2 - land.position[2],
		radius = (top - foot) / 2,
		falloff = "linear",
	})
	local answer = studio.sculpt_terrain({ terrain = land.id, reason = `Cut {land.name} open to look inside`, strokes = strokes })
	if answer.stopped then
		Kit.stop(`{land.name} couldn't be cut open there: {answer.stopped}`)
	end
	local keep = {}
	for _, player in World.players() do
		keep[player.id] = Kit.number(where, "cut_at", -100, 100) == nil
	end
	clear(edits, land, wall, keep)
	if #edits > 0 then
		studio.apply_game_edits({ edits = edits, reason = "Show the land cut open" })
	end

	local ax, az = spot(wall, -wall.reach, 0)
	local bx, bz = spot(wall, wall.reach, 0.5)
	local x, z = land.position[1], land.position[3]
	local look = {
		min = { x + math.min(ax, bx), foot, z + math.min(az, bz) },
		max = { x + math.max(ax, bx), high + 2, z + math.max(az, bz) },
		-- A little from one side and above, so the wall reads as land.
		yaw = (if wall.along then 90 else 0) - TURNED,
		pitch = -12,
	}
	local corners = {}
	for _, across in { -wall.reach, wall.reach } do
		local along, out = spot(wall, across, 0.3)
		for _, up in { foot, look.max[2] } do
			table.insert(corners, { x + along, up, z + out })
		end
	end
	local picture = Picture.of(look, corners, World.lens())
	return {
		says = `{if says then says .. ": " else ""}{Figures.layers(figures)}.`,
		look = look,
		drawings = if uneven
			then {}
			else names(figures, picture, wall.reach, deep, function(across, depth)
				local along, out = spot(wall, across, 0.3)
				return { x + along, height(across) - depth, z + out }
			end),
	}
end
