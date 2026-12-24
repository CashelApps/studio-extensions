-- How the plugin's behaviours meet a Cashel game: finding the game's dig
-- rules, what a digger points at, taking a bite of it, and filling bags.
-- The rules themselves are `core.luau`, which knows no engine.
--
-- Three things can be dug, all by the same rules: a terrain's ground, a
-- world of blocks, and `deposit` objects such as an ore rock, a crystal
-- or a cell of a flat game's mine.

local Core = require(game.ReplicatedStorage["cashel-diggable_worlds-core"])

local Digs = {}
Digs.Core = Core

local MINE = "cashel.diggable_worlds."

-- The terrain materials a rule may name.
Digs.GROUNDS = {
	"Asphalt", "Basalt", "Brick", "Cobblestone", "Concrete", "CrackedLava",
	"Glacier", "Grass", "Ground", "Ice", "LeafyGrass", "Limestone", "Mud",
	"Pavement", "Rock", "Salt", "Sand", "Sandstone", "Slate", "Snow",
	"WoodPlanks",
}
local KNOWN = Core.names(Digs.GROUNDS)
Digs.KNOWN = KNOWN

local BEHAVIOURS = {}
for _, name in { "bag", "charge", "deposit", "depot", "dig_site", "digger", "flat_mine" } do
	BEHAVIOURS[name] = MINE .. name
end

-- The names of what the plugin's behaviours keep. A game has one only once
-- something in it carries that behaviour, and a name written out in a call
-- has to be the game's, or its scripts don't load. So every call takes them
-- from here.
local DIGGER = {
	kind = "digger",
	aim = "digger.aim",
	at = "digger.at",
	at_height = "digger.at_height",
	charges = "digger.charges",
	depth = "digger.depth",
	digging = "digger.digging",
	face = "digger.face",
	on = "digger.on",
	owned = "digger.owned",
	ping = "digger.ping",
	ping_far = "digger.ping_far",
	ping_way = "digger.ping_way",
	progress = "digger.progress",
	rate = "digger.rate",
	shop = "digger.shop",
	tool = "digger.tool",
}
local BAG = {
	kind = "dig_bag",
	level = "dig_bag.level",
	money = "dig_bag.money",
	room = "dig_bag.room",
	used = "dig_bag.used",
}
local DEPOSIT = {
	kind = "dig_deposit",
	away = "dig_deposit.away",
	back = "dig_deposit.back",
	base = "dig_deposit.base",
	base_deep = "dig_deposit.base_deep",
	column = "dig_deposit.column",
	ground = "dig_deposit.ground",
	mine = "dig_deposit.mine",
	row = "dig_deposit.row",
	solid = "dig_deposit.solid",
	taken = "dig_deposit.taken",
	wall = "dig_deposit.wall",
}
local CHARGE = {
	kind = "dig_charge",
	box = "dig_charge.box",
	by = "dig_charge.by",
	left = "dig_charge.left",
	step = "dig_charge.step",
}
local FLAT = {
	kind = "flat_mine",
	laid = "flat_mine.laid",
}
local SITE = {
	kind = "dig_site",
	dug = "dig_site.dug",
}
local DEPOT = {
	kind = "dig_depot",
	last = "dig_depot.last",
	last_at = "dig_depot.last_at",
	sold = "dig_depot.sold",
}
Digs.KEPT = { digger = DIGGER, bag = BAG, deposit = DEPOSIT, charge = CHARGE, flat = FLAT, site = SITE, depot = DEPOT }

-- Whether `object` carries `kind`, which nothing does in a game that has
-- none.
local function has(object, kind)
	local known, carries = pcall(game.has, object, kind)
	return known and carries
end
Digs.has = has

-- What `search` finds that carries the kind it is asked for: nothing, in a
-- game that has none.
local function found(search, ...)
	local known, all = pcall(search, ...)
	return if known then all else {}
end
Digs.found = found

-- A setting of one of the plugin's behaviours on `object`.
local function setting(object, behaviour, key)
	return game.setting(object, key, BEHAVIOURS[behaviour])
end
Digs.setting = setting

-- A setting whose words may take more room than one holds, and the one they
-- go on in.
local GOES_ON = { ground = "more_ground" }

-- The words a setting holds, with the ones it goes on in.
local function words_of(object, behaviour, key)
	local words = setting(object, behaviour, key) or ""
	local more = GOES_ON[key] and setting(object, behaviour, GOES_ON[key]) or ""
	return if more == "" then words else `{words}; {more}`
end

-- The object that holds the game's dig rules, or nil.
function Digs.site()
	return found(game.objects, SITE.kind)[1]
end

-- What the plugin keeps between calls starts with this.
local KEEP = "dig_kit."
Digs.KEEP = KEEP

-- What is kept about a setting goes by the kind of object it is on, as every
-- copy of one has the same settings: a thousand diggers that come and go
-- keep no more than the first did.
local function kept_name(object, key)
	return `{KEEP}{Core.short_name(game.kind(object) or "")}.{key}`
end

-- What a setting's words were last read as, or nil before they first are.
local function reading(object, key)
	return game.kept(kept_name(object, key))
end
Digs.reading = reading

-- Reads a setting's words a few entries at a time, `most` a call, so no
-- call ever has a whole page of rules to read: `read` adds them to the text
-- the ones before came to, and hears whether they are the last. When it says
-- they are too much for one tick it gets them again the next, with the text
-- it gave. What they were read as before holds until then. Says whether there
-- was nothing left to read. The words are read again when they change.
local function read_on(object, behaviour, key, most, read)
	local name = kept_name(object, key)
	local at = game.kept(`{name}.at`)
	if at == "" and game.tick() % 20 ~= 0 then
		return true
	end
	local words
	if at == nil or at == "" then
		words = words_of(object, behaviour, key)
		if at and words == game.kept(`{name}.words`) then
			return true
		end
		game.keep(`{name}.words`, words)
		at = 1
	else
		words = game.kept(`{name}.words`)
	end
	local some, after = Core.next_entries(words, tonumber(at), most)
	local text, again = read(game.kept(`{name}.some`) or "", some, after == nil)
	after = if again then at else after
	game.keep(`{name}.at`, if after then `{after}` else "")
	game.keep(`{name}.some`, if after then text else nil)
	if after == nil then
		game.keep(name, text)
	end
	return false
end
Digs.read_on = read_on

-- `more` lines after the ones in `text`, up to `most` in all when it says.
local function join(text, more, most)
	if text == "" or more == "" then
		return text .. more
	end
	local all = string.split(`{text}\n{more}`, "\n")
	return table.concat(all, "\n", 1, math.min(#all, most or #all))
end
Digs.join = join

-- Where the sheet of the game's rules for its ground is kept, and the one
-- a game with no site goes by, which never changes.
local SHEET = {
	get = function(name)
		return game.kept(`{KEEP}{name}`)
	end,
	set = function(name, text)
		game.keep(`{KEEP}{name}`, text)
	end,
}
local PLAIN_SHEET = Core.new_sheet()
Core.start_sheet(PLAIN_SHEET)

-- What the site reads of its own words, which every digger, bag and shop
-- goes by: the setting, how many of its entries a tick, and what of them.
local SITE_READS = {
	{ "tools", 1, function(text, some)
		return join(text, Core.tool_lines((Core.read_tools(some))), Core.MOST_TOOLS)
	end },
	{ "bags", 2, function(text, some)
		return join(text, Core.bag_lines((Core.read_bags(some))), Core.MOST_BAGS)
	end },
	-- One ground a tick, though an entry may name several: the text counts
	-- how many of its entry's are on the sheet.
	{ "ground", 1, function(text, some, last)
		if text == "" then
			Core.start_sheet(SHEET)
			return "0", true
		elseif last then
			-- The text counts the steps now.
			local step = tonumber(text)
			local more = Core.finish_sheet(SHEET, Digs.GROUNDS, step)
			return if more then tostring(step + 1) else "", more
		end
		local place = tonumber(text) + 1
		local more = Core.add_to_sheet(SHEET, some, KNOWN, place)
		return if more then tostring(place) else "0", more
	end },
}

-- Reads them one after another, as fast as a game may. Once all are read it
-- only looks for a change, at one of them every third of a second.
local function read_rules(self)
	local name, of = `{KEEP}read`, `{KEEP}site`
	local tick, mine = game.tick(), kept_name(self, "ground.at")
	local reads = SITE_READS
	-- The sheet holds one site's rules. A game that comes back to a scene
	-- with another site reads that one's again.
	local held = game.kept(of)
	if held ~= mine then
		if held then
			game.keep(held, nil)
		end
		game.keep(mine, nil)
		game.keep(name, nil)
		game.keep(of, mine)
	end
	if game.kept(name) then
		if tick % 20 ~= 0 then
			return
		end
		reads = { SITE_READS[tick // 20 % #SITE_READS + 1] }
	end
	for _, read in reads do
		if not read_on(self, "dig_site", read[1], read[2], read[3]) then
			game.keep(name, nil)
			return
		end
	end
	game.keep(name, "")
end

-- The sheet of the game's rules for its ground and what they give, or nil
-- while they are being read, for less than a second as a game starts.
-- A game with no site goes by plain rules.
function Digs.sheet(site)
	if site == nil then
		return PLAIN_SHEET
	end
	return if reading(site, "ground.at") == "" then SHEET else nil
end

-- The game's tools and bags, a line each: nil until they are read.
local HANDS = Core.tool_lines((Core.read_tools("Hands: power 1")))

local function tool_text(site)
	local text = if site then reading(site, "tools") else HANDS
	return if text == "" then HANDS else text
end

function Digs.tools(site)
	local text = tool_text(site)
	return text and string.split(text, "\n")
end

function Digs.bags(site)
	local text = if site then reading(site, "bags") else ""
	return text and (if text ~= "" then string.split(text, "\n") else {})
end

-- Whether an object plays in a flat game: as its `world` setting says, or
-- by standing at depth 0.
function Digs.flat(self, behaviour)
	local world = setting(self, behaviour, "world")
	if world == "two_d" or world == "three_d" then
		return world == "two_d"
	end
	local _, _, z = game.position_xyz(self)
	return z == 0
end

-- How long a metre is: a flat game may be drawn in pixels, and its rules
-- say how many of them make one.
function Digs.metre(flat)
	local site = flat and Digs.site()
	return site and setting(site, "dig_site", "metre") or 1
end

-- The objects carrying `component` within `reach` of a place.
function Digs.near(flat, x, y, z, reach, component)
	return if flat then found(game.nearby, x, y, reach, component) else found(game.nearby_xyz, x, y, z, reach, component)
end

-- The object in play that a setting of `object` points at: the nearest of
-- them, when what it points at has copies, such as the seat of each truck.
local function pointed_to(object, behaviour, key)
	local kind = setting(object, behaviour, key)
	if kind == nil then
		return nil
	end
	local known, all = pcall(game.find_all, kind)
	if not known or #all < 2 then
		return known and all[1] or nil
	end
	local x, y, z = game.position_xyz(object)
	local best, near
	for _, one in all do
		local ox, oy, oz = game.position_xyz(one)
		local gap = (ox - x) * (ox - x) + (oy - y) * (oy - y) + (oz - z) * (oz - z)
		if best == nil or gap < near then
			best, near = one, gap
		end
	end
	return best
end
Digs.pointed_to = pointed_to

-- Plays a sound one of `object`'s settings names, if it names one.
function Digs.play(object, behaviour, key, volume)
	local sound = setting(object, behaviour, key)
	if sound then
		game.play(sound, volume or 1)
	end
end

---------------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------------

-- Where what `self` digs goes: the bag its `bag` setting names (a truck,
-- a chest), else its own, else none.
function Digs.bag_of(self)
	local other = pointed_to(self, "digger", "bag")
	if other and has(other, BAG.kind) then
		return other
	end
	return has(self, BAG.kind) and self or nil
end

-- Where a bag's state holds how many of the item at each place it has.
local COUNTS = {}
for place = 1, Core.MOST_ITEMS do
	COUNTS[place] = `dig_bag.c{place}`
end
Digs.COUNTS = COUNTS

-- What a bag holds, by each item's place, and how much in all.
function Digs.counts(bag)
	local out, all = {}, 0
	for place, field in COUNTS do
		out[place] = game.get(bag, field) or 0
		all += out[place]
	end
	return out, all
end

local function snake(name)
	return (string.gsub(string.gsub(string.lower(name), "[^%w]+", "_"), "^_*(.-)_*$", "%1"))
end

-- Puts items on top of what `bag` holds, the `count` of each. Whole ones go
-- to the engine's own pack instead when the bag's `to_pack` is on and the
-- game has an item called the same, so crafting and trading use the ore too.
function Digs.put(bag, items)
	local packs = setting(bag, "bag", "to_pack") == true
	local used = game.get(bag, BAG.used) or 0
	for _, item in items do
		if item.count > 0 then
			local field = COUNTS[item.place]
			local before = game.get(bag, field) or 0
			local now = before + item.count
			local whole = math.floor(now + 1e-6)
			if packs and whole >= 1 then
				-- A game without that item says so with an error: the ore stays here.
				local fine, took = pcall(game.pack_give, bag, snake(item.name), whole)
				if fine and took == true then
					now -= whole
				end
			end
			now = math.max(now, 0)
			game.set(bag, field, now)
			used += now - before
		end
	end
	game.set(bag, BAG.used, math.max(used, 0))
end

-- Counts what a bag holds in all, once something went in or came out.
function Digs.recount(bag)
	local _, all = Digs.counts(bag)
	game.set(bag, BAG.used, all)
end

-- How much more a bag takes.
function Digs.room(bag)
	return math.max((game.get(bag, BAG.room) or 0) - (game.get(bag, BAG.used) or 0), 0)
end

---------------------------------------------------------------------------
-- What a digger points at
---------------------------------------------------------------------------

-- Whose keys work `self`: its own player, or whoever sits in its `seat`.
function Digs.hands(self)
	if game.player(self) then
		return self
	end
	local seat = pointed_to(self, "digger", "seat")
	local rider = seat and game.rider_of(seat)
	return if rider and game.player(rider) then rider else nil
end

local function ahead(qx, qy, qz, qw)
	return -2 * (qx * qz + qw * qy), -2 * (qy * qz - qw * qx), -(1 - 2 * (qx * qx + qy * qy))
end

local function length(x, y, z)
	return math.sqrt(x * x + y * y + z * z)
end
Digs.length = length

local function every(seconds)
	return game.tick() % math.max(game.ticks(seconds), 1) == 0
end

-- The actions that work something, as `named(place)` names each of `count`,
-- with "-" for any the game hasn't got, which nobody ever does. A game may
-- leave any of them out. Asking for one it hasn't got costs far more than
-- for one it has, so each is asked once and then again every two seconds,
-- one a tick.
local function known_actions(object, what, count, named, hands)
	local name = kept_name(object, what)
	local text = game.kept(name)
	local known = if text then string.split(text, "\t") else {}
	local turn = if #known < count then #known + 1 else (game.tick() + object) % game.ticks(2) + 1
	if hands and turn <= count then
		local action = named(turn) or ""
		known[turn] = if action ~= "" and pcall(game.held, hands, action) then action else "-"
		game.keep(name, table.concat(known, "\t"))
	end
	return known
end

-- Whether `hands` holds (`game.held`) or just pushed (`game.pressed`) one
-- of those.
local function asked(how, hands, action)
	if hands == nil or action == nil or action == "-" then
		return false
	end
	local known, yes = pcall(how, hands, action)
	return known and yes
end

-- The way a player pushes, for a digger that digs where it is steered.
local function steered(self, hands)
	local ways = known_actions(self, "steers", 4, function(place)
		return string.split(setting(self, "digger", "steer_actions") or "", " ")[place]
	end, hands)
	local x, y = 0, 0
	if asked(game.held, hands, ways[1]) then x -= 1 end
	if asked(game.held, hands, ways[2]) then x += 1 end
	if asked(game.held, hands, ways[3]) then y -= 1 end
	if asked(game.held, hands, ways[4]) then y += 1 end
	if x ~= 0 and y ~= 0 then
		x = 0
	end
	return x, y
end

-- How far along a way a box is met, or nil when the way passes it by. The
-- box is `half` a side on this axis; `from` and `to` are what's left so far.
local function through(gap, way, half, from, to)
	if way == 0 then
		if math.abs(gap) > half then
			return nil
		end
		return from, to
	end
	local a, b = (gap - half) / way, (gap + half) / way
	if a > b then
		a, b = b, a
	end
	from, to = math.max(from, a), math.min(to, b)
	if from > to then
		return nil
	end
	return from, to
end

-- The nearest deposit along a way from a place, in a flat game.
local function flat_hit(x, y, dx, dy, reach)
	local best, near
	for _, object in found(game.nearby, x + dx * reach / 2, y + dy * reach / 2, reach, DEPOSIT.kind) do
		local ox, oy = game.position(object)
		local w, h = game.size(object)
		local from, to = through(ox - x, dx, (w or 1) / 2, 0, near or reach)
		if from then
			from = through(oy - y, dy, (h or 1) / 2, from, to)
		end
		if from and (near == nil or from < near) and game.get(object, DEPOSIT.away) ~= true then
			best, near = object, from
		end
	end
	if best == nil then
		return nil
	end
	return best, x + dx * near, y + dy * near
end

-- What `self` points its tool at: `{x, y, z, nx, ny, nz, gap, object}`,
-- or nil when there is nothing there, then the way it points.
function Digs.aim(self, hands, tool)
	local how = setting(self, "digger", "aim")
	local flat = Digs.flat(self, "digger")
	local metre = Digs.metre(flat)
	local reach = tool.reach * metre
	local x, y, z = game.position_xyz(self)

	if flat then
		local dx, dy = 0, 0
		if how == "down" then
			dy = -1
		elseif how == "pointer" and hands then
			local _, px, py = game.pick(game.player(hands))
			if px == nil then
				return nil
			end
			dx, dy = px - x, py - y
			local far = length(dx, dy, 0)
			if far > 0.001 then
				dx, dy = dx / far, dy / far
			end
		else
			dx, dy = steered(self, hands)
		end
		if dx == 0 and dy == 0 then
			return nil
		end
		local object, px, py = flat_hit(x, y, dx, dy, reach)
		if object == nil then
			return nil, dx, dy, 0
		end
		return { x = px, y = py, z = z, nx = -dx, ny = -dy, nz = 0, gap = 0, object = object }, dx, dy, 0
	end

	y += setting(self, "digger", "eye_height") or 0
	local ox, oy, oz, dx, dy, dz = x, y, z, 0, 0, 0
	local far = reach
	if how == "down" then
		dy = -1
		far += setting(self, "digger", "eye_height") or 0
	elseif how == "steer" then
		dx, dy = steered(self, hands)
	elseif how == "forward" or hands == nil then
		dx, dy, dz = ahead(game.rotation(self))
	elseif how == "pointer" then
		local _, px, py, pz, fx, fy, fz, wx, wy, wz = game.pick(game.player(hands))
		if px == nil then
			return nil
		end
		ox, oy, oz, dx, dy, dz = fx, fy, fz, wx, wy, wz
		far = length(px - fx, py - fy, pz - fz) + 1
	else
		local qx, qy, qz, qw
		ox, oy, oz, qx, qy, qz, qw = game.camera_cframe(game.player(hands))
		dx, dy, dz = ahead(qx, qy, qz, qw)
		-- The camera may stand well behind the player.
		far = reach + length(ox - x, oy - y, oz - z)
	end
	if dx == 0 and dy == 0 and dz == 0 then
		return nil
	end
	local skip = { self }
	if hands and hands ~= self then
		table.insert(skip, hands)
	end
	local object, hx, hy, hz, nx, ny, nz = game.cast_ray(ox, oy, oz, dx * far, dy * far, dz * far, skip)
	if hx == nil then
		return nil, dx, dy, dz
	end
	local gap = length(hx - x, hy - y, hz - z)
	local aim = { x = hx, y = hy, z = hz, nx = nx, ny = ny, nz = nz, gap = gap, object = object, far = gap > reach + 0.5 }
	return aim, dx, dy, dz
end

local function block_cells(site)
	local size = site and setting(site, "dig_site", "block_size") or 0
	if type(size) ~= "number" or size <= 0 then
		return nil
	end
	local from = string.split(setting(site, "dig_site", "block_origin") or "", " ")
	return size, tonumber(from[1]) or 0, tonumber(from[2]) or 0, tonumber(from[3]) or 0
end
Digs.block_cells = block_cells

-- Which ground a block's number stands for, as the site's `blocks` says:
-- `1 Ground, 2 Rock, 3 Basalt`.
local function block_grounds(site)
	local out = {}
	for number, name in string.gmatch(setting(site, "dig_site", "blocks") or "", "(%d+)%s+(%a+)") do
		out[tonumber(number)] = name
	end
	return out
end
Digs.block_grounds = block_grounds

-- A world of blocks is kept, and paid for, in chunks of so many a side.
Digs.CHUNK = 32

-- The number of the block at a cell, or 0 where there is none. No cell
-- lies past the world's near sides.
local function block_in(cx, cy, cz)
	return if cx < 0 or cz < 0 then 0 else game.block_at(cx, cy, cz) or 0
end

-- Where the boxes of blocks dug this tick are listed. A dug block is still
-- there to be read until the tick ends, and nobody is given one twice.
local BOXES = `{KEEP}boxes`

local function dug_boxes()
	local out, tick = {}, game.tick()
	local lines = string.split(game.kept(BOXES) or "", ";")
	if tonumber(lines[1]) ~= tick then
		game.keep(BOXES, tostring(tick))
		return out
	end
	for i = 2, #lines do
		local box = string.split(lines[i], " ")
		for side = 1, 6 do
			box[side] = tonumber(box[side])
		end
		out[i - 1] = box
	end
	return out
end
Digs.dug_boxes = dug_boxes

local function in_boxes(boxes, x, y, z)
	for _, box in boxes do
		if x >= box[1] and x <= box[4] and y >= box[2] and y <= box[5] and z >= box[3] and z <= box[6] then
			return true
		end
	end
	return false
end

-- Digs a box of blocks round the cell `from`, or as much of it as holds
-- none of the grounds in `leaves`, but for what `before` says others dug this
-- tick. It adds what it took to `dug`, in cubic metres by ground, and gives
-- how much that was.
local function dig_blocks(box, from, size, grounds, leaves, dug, before)
	box[1], box[3] = math.max(box[1], 0), math.max(box[3], 0)
	local shared = {}
	for _, other in before do
		if
			other[1] <= box[4] and other[4] >= box[1]
			and other[2] <= box[5] and other[5] >= box[2]
			and other[3] <= box[6] and other[6] >= box[3]
		then
			table.insert(shared, other)
		end
	end
	local blocks, n = {}, 0
	for cx = box[1], box[4] do
		for cy = box[2], box[5] do
			for cz = box[3], box[6] do
				n += 1
				blocks[n] = if shared[1] and in_boxes(shared, cx, cy, cz) then 0 else game.block_at(cx, cy, cz) or 0
			end
		end
	end
	local left, count = Core.dig_box(box, from, blocks, grounds, leaves)
	local each, all = size * size * size, 0
	for ground, many in count or {} do
		dug[ground] = (dug[ground] or 0) + many * each
		all += many
	end
	local volume = all * each
	if all > 0 then
		game.fill_blocks(left[1], left[2], left[3], left[4], left[5], left[6], 0)
		game.keep(BOXES, `{game.kept(BOXES)};{table.concat(left, " ", 1, 6)}`)
	end
	return volume
end
Digs.dig_blocks = dig_blocks

-- Where what this tick's digs have asked of it is kept.
local TURNS = `{KEEP}turns`

-- How finely the game's land keeps its shape, in metres.
function Digs.detail(site)
	local detail = setting(site, "dig_site", "detail") or 0
	return if detail > 0 then detail else Core.DETAIL
end

-- How far a bite of `tool` reaches each way into a terrain: what the tool
-- says, or as far as one tick has the time for on very fine land.
local function reach_of(site, tool)
	return math.min(tool.bite, Core.widest_bite(Digs.detail(site), game.tick_rate()))
end

-- Whether this tick has room for one more dig that asks `cost` of it, as
-- `Core.dig_cost` counts that. The first always has, and whoever is told no
-- asks again the tick after, so a chain of blasts or a crowd of players
-- digging at once never holds the game up.
function Digs.has_room(cost)
	local tick = game.tick()
	local kept = string.split(game.kept(TURNS) or "", " ")
	local spent = if tonumber(kept[1]) == tick then tonumber(kept[2]) or 0 else 0
	if spent > 0 and spent + cost > Core.dig_room(game.tick_rate()) then
		return false
	end
	game.keep(TURNS, `{tick} {spent + cost}`)
	return true
end

-- What a deposit is made of: what it was given in play, else its setting.
function Digs.deposit_ground(object)
	local own = Core.ground_of(game.get(object, DEPOSIT.ground) or 0)
	return own or setting(object, "deposit", "ground") or "Rock"
end

-- What the place `aim` met is made of, how deep that lies, and what it
-- is: `deposit`, `ground` or `block`. Nil for anything nobody digs.
function Digs.made_of(site, aim)
	if aim.object and has(aim.object, DEPOSIT.kind) then
		if game.get(aim.object, DEPOSIT.away) == true then
			return nil
		end
		if game.get(aim.object, DEPOSIT.wall) == true then
			return "Rock", 0, "wall"
		end
		-- A mine's cell lies as deep as its row says.
		local mine, depth = game.get(aim.object, DEPOSIT.mine) or 0, 0
		if mine ~= 0 and has(mine, FLAT.kind) then
			depth = (game.get(aim.object, DEPOSIT.row) - 0.5) * (setting(mine, "flat_mine", "cell_metres") or 1)
		end
		return Digs.deposit_ground(aim.object), depth, "deposit"
	end
	local size, bx, by, bz = block_cells(site)
	if size then
		local cx = math.floor((aim.x - aim.nx * 0.05 - bx) / size)
		local cy = math.floor((aim.y - aim.ny * 0.05 - by) / size)
		local cz = math.floor((aim.z - aim.nz * 0.05 - bz) / size)
		local block = block_in(cx, cy, cz)
		if block ~= 0 then
			return block_grounds(site)[block] or "Ground", 0, "block"
		end
	end
	for _, inside in { 0.1, 0.35, 0.7 } do
		local ground, depth = game.ground_at(aim.x - aim.nx * inside, aim.y - aim.ny * inside, aim.z - aim.nz * inside)
		if ground then
			return ground, depth, "ground"
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- A bite
---------------------------------------------------------------------------

-- Takes one bite out of a deposit, or `bites` of them: gives the ground
-- that came out, in cubic metres. The last one takes it away.
function Digs.chip(object, bites)
	if game.get(object, DEPOSIT.away) == true or game.get(object, DEPOSIT.wall) == true then
		return 0
	end
	local all = setting(object, "deposit", "bites") or 1
	local taken = game.get(object, DEPOSIT.taken) or 0
	local now = math.min(taken + (bites or 1), all)
	game.set(object, DEPOSIT.taken, now)
	game.set(object, DEPOSIT.away, now >= all)
	game.emit("dig_deposit_bite", object)
	return (now - taken) * (setting(object, "deposit", "volume") or 1)
end

-- The grounds a tool's bite leaves standing, to look one up in.
local function left_by(sheet, tool)
	local out = {}
	for _, name in string.split(Core.sheet_leaves(sheet, tool), ", ") do
		out[name] = true
	end
	return out
end
Digs.left_by = left_by

-- Takes one bite where `aim` points: cubic metres by ground, and in all.
function Digs.bite(site, sheet, aim, kind, tool, throws)
	local dug = {}
	if kind == "deposit" then
		local volume = Digs.chip(aim.object)
		if volume > 0 then
			dug[Digs.deposit_ground(aim.object)] = volume
		end
		return dug, volume
	end
	if kind == "block" then
		local size, bx, by, bz = block_cells(site)
		local m = { (aim.x - aim.nx * 0.05 - bx) / size, (aim.y - aim.ny * 0.05 - by) / size, (aim.z - aim.nz * 0.05 - bz) / size }
		-- Four blocks each way at most, so a big bite stays cheap, and only
		-- in the chunk it aims at: the next bite takes the rest.
		local r = math.clamp(tool.bite / size - 0.5, 0, 1.5)
		local box, from = {}, {}
		for axis = 1, 3 do
			from[axis] = math.floor(m[axis])
			local edge = from[axis] // Digs.CHUNK * Digs.CHUNK
			box[axis] = math.max(math.floor(m[axis] - r), edge)
			box[axis + 3] = math.min(math.floor(m[axis] + r), edge + Digs.CHUNK - 1)
		end
		return dug, dig_blocks(box, from, size, block_grounds(site), left_by(sheet, tool), dug, dug_boxes())
	end
	local leaves = Core.sheet_leaves(sheet, tool)
	local r = reach_of(site, tool)
	-- The middle of the bite lies a little way in, so each one opens a way
	-- on rather than grazing the face.
	local x, y, z = aim.x - aim.nx * r * 0.3, aim.y - aim.ny * r * 0.3, aim.z - aim.nz * r * 0.3
	local shape, a, b, c = "ball", r, nil, nil
	if tool.shape == "block" then
		shape, a, b, c = "block", r * 2, r * 2, r * 2
	elseif tool.shape == "cylinder" then
		shape, a, b = "cylinder", r * 2, r
	end
	local pieces = throws > 0
	local took, volume = game.dig(shape, x, y, z, a, b, c, leaves ~= "" and leaves or nil, pieces and throws or nil, pieces or nil)
	return took, volume
end

-- Adds to what has been dug in the game in all.
function Digs.count(site, volume)
	if site and volume > 0 then
		game.set(site, SITE.dug, (game.get(site, SITE.dug) or 0) + volume)
	end
end

-- What `self` dug goes into its bag, the game's count of it goes up, and
-- everything that listens hears of it. Gives how many it took and lost.
function Digs.collect(self, site, sheet, dug, volume, depth, share)
	local bag = Digs.bag_of(self)
	if share and share ~= 1 then
		local part = {}
		for name, amount in dug do
			part[name] = amount * share
		end
		dug = part
	end
	local items, took, lost = Core.haul(sheet, dug, if bag then Digs.room(bag) else 1e9)
	if bag and took > 0 then
		Digs.put(bag, items)
	end
	Digs.count(site, volume)
	-- The dearest that found room.
	local best = items[1]
	if best and best.count <= 0 then
		best = nil
	end
	game.emit_with("digging_dug", {
		volume = volume,
		depth = depth,
		item = if best then best.name else "",
		amount = if best then best.count else 0,
		ore = best ~= nil and best.ore,
	}, self)
	if lost > 0 then
		game.emit("digging_full", self)
	end
	return took, lost, best
end

---------------------------------------------------------------------------
-- A digger's tick
---------------------------------------------------------------------------

-- The tool in `self`'s hands: its own, when its `own_tool` says one, or the
-- one of the game's tools it has chosen. Nil while they are being read.
function Digs.tool_of(self, site)
	local own = setting(self, "digger", "own_tool")
	if type(own) == "string" and own ~= "" then
		local line = reading(self, "own_tool") or ""
		return if line ~= "" then Core.line_tool(line) else nil
	end
	local tools = tool_text(site)
	return tools and Core.line_tool(Core.line(tools, game.get(self, DIGGER.tool) or 1))
end

-- A way in the world as the two angles a digger's state holds, and back.
local function angles(x, y, z)
	return math.atan2(x, z), math.atan2(y, length(x, 0, z))
end

local function way(object, field)
	local turn, rise = game.get_value(object, field)
	local along = math.cos(rise)
	return math.sin(turn) * along, math.sin(rise), math.cos(turn) * along
end

local function pointed_at(self)
	local x, z = game.get_value(self, DIGGER.at)
	return x, game.get(self, DIGGER.at_height), z
end

local function point_at(self, state, ground, depth, aim)
	game.set(self, DIGGER.aim, Core.AIMS[state])
	game.set(self, DIGGER.on, if ground then Core.number_of(ground) else 0)
	game.set(self, DIGGER.depth, math.clamp(depth, 0, 100000))
	if aim then
		game.set_value(self, DIGGER.at, aim.x, aim.z)
		game.set(self, DIGGER.at_height, aim.y)
		game.set_value(self, DIGGER.face, angles(aim.nx, aim.ny, aim.nz))
	end
end

-- Points at nothing in reach. In a wide cave or on its way up a shaft it is
-- still as deep as it stands: the top of the ground is where it was, over
-- the last place it pointed at.
local function point_at_nothing(self, state)
	local _, y = game.position_xyz(self)
	local metre = Digs.metre(Digs.flat(self, "digger"))
	local top = game.get(self, DIGGER.at_height) + game.get(self, DIGGER.depth) * metre
	game.set(self, DIGGER.at_height, y)
	point_at(self, state, nil, (top - y) / metre, nil)
end

-- The most deposits a detector tells apart in one go.
local MOST_HEARD = 60

-- What its detector hears, at once as the player raises it, then faster
-- the nearer the ore. Says whether it listened, which is all a digger does
-- in that tick.
local function detect(self, site, now)
	local reach = setting(self, "digger", "detect_reach") or 24
	local heard = game.get(self, DIGGER.ping) ~= 0
	local wait = if heard then Core.ping_every(game.get(self, DIGGER.ping_far), reach) else 1.5
	if not now and not every(wait) then
		return false
	end
	local sheet = Digs.sheet(site)
	if sheet == nil then
		return false
	end
	read_on(self, "digger", "detects", 100, function(_, some)
		return Core.sheet_ores(sheet, some)
	end)
	local x, y, z = game.position_xyz(self)
	local ores = reading(self, "detects") or ""
	local flat = Digs.flat(self, "digger")
	local px, py, pz, ground, far
	if ores ~= "" and not flat then
		px, py, pz, ground, far = game.find_ground(x, y, z, reach, ores)
	end
	-- A deposit nearer than that is what it hears.
	ores = `, {ores}, `
	local metre = Digs.metre(flat)
	for i, object in Digs.near(flat, x, y, z, reach * metre, DEPOSIT.kind) do
		-- They come nearest first, so the first it hears is the one.
		if i > MOST_HEARD then
			break
		end
		local name = Digs.deposit_ground(object)
		if game.get(object, DEPOSIT.away) ~= true and string.find(ores, `, {name}, `, 1, true) then
			local ox, oy, oz = game.position_xyz(object)
			local away = length(ox - x, oy - y, oz - z) / metre
			if far == nil or away < far then
				px, py, pz, ground, far = ox, oy, oz, name, away
			end
			break
		end
	end
	if ground == nil then
		game.set(self, DIGGER.ping, 0)
		return true
	end
	game.set(self, DIGGER.ping, Core.number_of(ground))
	game.set(self, DIGGER.ping_far, math.clamp(far, 0, 1000))
	game.set_value(self, DIGGER.ping_way, angles(px - x, py - y, pz - z))
	Digs.play(self, "digger", "sound_ping", 0.4 + 0.6 * (1 - far / reach))
	game.emit("digging_ping", self)
	return true
end

-- What `self` puts back out of a bag with these `counts`: the thing it
-- costs, what a cubic metre of it takes, and the ground it is put back as.
-- That is the ground its `places` names, else the plain one it holds most of.
local function to_place(self, sheet, counts)
	local named = setting(self, "digger", "places") or ""
	if named ~= "" then
		local gives = Core.sheet_gives(sheet, named)
		if gives and counts[gives.place] > 0 then
			return gives, gives.per, named
		end
		return nil
	end
	local item
	for _, one in Core.sheet_items(sheet, counts) do
		if not one.ore and (item == nil or counts[one.place] > counts[item.place]) then
			item = one
		end
	end
	if item == nil then
		return nil
	end
	local ground = Core.sheet_ground(sheet, item.from, Digs.GROUNDS)
	return item, Core.sheet_gives(sheet, ground).per, ground
end

local function pay_with(bag, item, counts, cost)
	game.set(bag, COUNTS[item.place], math.max(counts[item.place] - cost, 0))
	Digs.recount(bag)
end

-- Whether something put `half` a side round a place would bury `self` or
-- anybody else who carries a bag.
local function buries(self, x, y, z, half)
	local others = found(game.nearby_xyz, x, y, z, half * 1.8 + 2, BAG.kind)
	table.insert(others, self)
	for _, other in others do
		local ox, oy, oz = game.position_xyz(other)
		if math.abs(ox - x) < half + 0.4 and math.abs(oz - z) < half + 0.4 and y + half > oy - 1 and y - half < oy + 1.9 then
			return true
		end
	end
	return false
end

-- Sets one block against the face `aim` points at: of the ground it puts
-- back, or of another that gives the same.
local function block_back(self, site, sheet, aim)
	local size, bx, by, bz = block_cells(site)
	local bag = Digs.bag_of(self)
	local counts = bag and Digs.counts(bag)
	local item, per, ground
	if bag then
		item, per, ground = to_place(self, sheet, counts)
	else
		ground = setting(self, "digger", "places") or ""
	end
	local number, exact
	for block, name in block_grounds(site) do
		local same = ground == "" or (ground ~= nil and Core.plain(name) == Core.plain(ground))
		local gives = item and not same and Core.sheet_gives(sheet, name)
		if same or (gives and gives.place == item.place and not gives.ore) then
			if number == nil or (same and not exact) or (same == exact and block < number) then
				number, exact = block, same
			end
		end
	end
	local cost = size * size * size * (per or 0)
	if number == nil or (bag and counts[item.place] + 1e-6 < cost) then
		game.emit("digging_nothing_to_place", self)
		return
	end
	local cx = math.floor((aim.x + aim.nx * 0.05 - bx) / size)
	local cy = math.floor((aim.y + aim.ny * 0.05 - by) / size)
	local cz = math.floor((aim.z + aim.nz * 0.05 - bz) / size)
	local half = size / 2
	local x, y, z = bx + cx * size + half, by + cy * size + half, bz + cz * size + half
	if cx < 0 or cz < 0 or block_in(cx, cy, cz) ~= 0 or buries(self, x, y, z, half) then
		Digs.play(self, "digger", "sound_no")
		return
	end
	if bag then
		pay_with(bag, item, counts, cost)
	end
	game.set_block(cx, cy, cz, number)
	Digs.play(self, "digger", "sound_place")
end

-- Puts ground back where `aim` points, out of the bag: a heap as big as
-- the tool's bite, or as the bag has enough for.
local function put_back(self, site, sheet, aim, kind, tool)
	if kind == "block" then
		block_back(self, site, sheet, aim)
	end
	if kind ~= "ground" then
		return
	end
	local r = math.min(tool.bite, 1.5)
	local bag = Digs.bag_of(self)
	local ground, item, counts, cost = setting(self, "digger", "places") or "", nil, nil, 0
	if bag then
		local per
		counts = Digs.counts(bag)
		item, per, ground = to_place(self, sheet, counts)
		-- It pays for the whole ball, though some of it lies in the ground.
		local ball = 4 / 3 * math.pi * (per or 1)
		while item and r > 0.4 and ball * r * r * r > counts[item.place] do
			r *= 0.9
		end
		if item == nil or r <= 0.4 then
			game.emit("digging_nothing_to_place", self)
			return
		end
		cost = ball * r * r * r
	end
	local x, y, z = aim.x + aim.nx * r * 0.2, aim.y + aim.ny * r * 0.2, aim.z + aim.nz * r * 0.2
	if buries(self, x, y, z, r) then
		Digs.play(self, "digger", "sound_no")
		return
	end
	if bag then
		pay_with(bag, item, counts, cost)
	end
	Digs.has_room(Core.dig_cost(r, Digs.detail(site)))
	game.fill_ball(x, y, z, r, if ground ~= "" then ground else "Ground")
	Digs.play(self, "digger", "sound_place")
end

-- Puts a charge on what the digger points at, or throws one the way it
-- points, `dx, dy, dz`, when nothing is in reach.
local function throw_charge(self, hands, aim, dx, dy, dz)
	local kind = setting(self, "digger", "charge")
	local left = game.get(self, DIGGER.charges) or 0
	if kind == nil or left < 1 then
		return
	end
	local flat = Digs.flat(self, "digger")
	local metre = Digs.metre(flat)
	local x, y, z = game.position_xyz(self)
	local speed = 0
	if aim and not aim.far then
		local out = 0.2 * metre
		x, y, z = aim.x + aim.nx * out, aim.y + aim.ny * out, aim.z + aim.nz * out
	else
		speed = (setting(self, "digger", "throw_speed") or 11) * metre
		if not flat then
			local eye = setting(self, "digger", "eye_height") or 0
			y += eye
			if aim then
				dx, dy, dz = aim.x - x, aim.y - y, aim.z - z
			elseif dx == nil or (dx == 0 and dy == 0 and dz == 0) then
				dx, dy, dz = ahead(game.rotation(self))
			end
			local far = math.max(length(dx, dy, dz), 0.001)
			dx, dy, dz = dx / far, dy / far, dz / far
			-- It leaves the hand clear of whoever throws it, whose body would
			-- knock it away: past their feet when they look down.
			local out = 1.4 + math.max(eye, 0) * math.max(-dy, 0)
			local skip = { self }
			if hands and hands ~= self then
				table.insert(skip, hands)
			end
			local _, hx, hy, hz, nx, ny, nz = game.cast_ray(x, y, z, dx * out, dy * out, dz * out, skip)
			if hx then
				x, y, z, speed = hx + nx * 0.2, hy + ny * 0.2, hz + nz * 0.2, 0
			else
				x, y, z = x + dx * out, y + dy * out, z + dz * out
			end
		end
	end
	local thrown = game.spawn_xyz(kind, x, y, z)
	if speed > 0 and dx then
		game.set_velocity_xyz(thrown, dx * speed, dy * speed, dz * speed)
	end
	-- What it blasts out goes in the bag of whoever threw it.
	pcall(game.set, thrown, CHARGE.by, self)
	game.set(self, DIGGER.charges, left - 1)
end

local function dust(self, aim, count)
	local puff = pointed_to(self, "digger", "dust")
	if puff and aim.nx then
		game.set_position_xyz(puff, aim.x + aim.nx * 0.1, aim.y + aim.ny * 0.1, aim.z + aim.nz * 0.1)
		game.emit_particles(puff, count)
	end
end

-- A bite lands the tick after it is done, so no tick both looks at the
-- ground and digs it. `digger.progress` is 1 until then. It lands where the
-- digger's state says it points, and what is there waits on one list for all
-- diggers: `;digger kind object` for each.
local BITES = `{KEEP}bites`

-- What a bite out of a world of blocks asks of one tick.
local BLOCK_BITE = 0.4

-- What waits for `self`, as its kind and object, and the list without it.
local function waiting_bite(self)
	local waiting = game.kept(BITES) or ""
	local from, to = string.find(waiting, `;{self} `, 1, true)
	if from == nil then
		return nil
	end
	local stop = string.find(waiting, ";", to, true) or #waiting + 1
	local at = string.split(string.sub(waiting, to + 1, stop - 1), " ")
	return at[1], tonumber(at[2]), string.sub(waiting, 1, from - 1) .. string.sub(waiting, stop)
end

local function bite_of(self)
	local kind, object, rest = waiting_bite(self)
	if kind then
		game.keep(BITES, if rest ~= "" then rest else nil)
	end
	return kind, object
end

-- Whether this tick has room for the bite that waits for it.
local function bite_fits(self, site)
	local kind = waiting_bite(self)
	local tool = Digs.tool_of(self, site)
	if tool == nil or (kind ~= "ground" and kind ~= "block") then
		return true
	end
	return Digs.has_room(if kind == "ground" then Core.dig_cost(reach_of(site, tool), Digs.detail(site)) else BLOCK_BITE)
end

local function bite_waits(self, kind, object)
	bite_of(self)
	local waiting = game.kept(BITES) or ""
	-- A digger that leaves the game in that tick never comes for its bite.
	if #waiting > 8000 then
		waiting = string.sub(waiting, (string.find(waiting, ";", 4000, true)))
	end
	game.keep(BITES, `{waiting};{self} {kind} {object or 0}`)
end

-- One bite, from what it takes out of the world to what everyone hears.
local function take_bite(self, hands, site)
	local kind, object = bite_of(self)
	local tool, sheet = Digs.tool_of(self, site), Digs.sheet(site)
	if kind == nil or tool == nil or sheet == nil then
		return
	end
	local depth, aim = game.get(self, DIGGER.depth), { object = object }
	aim.x, aim.y, aim.z = pointed_at(self)
	aim.nx, aim.ny, aim.nz = way(self, DIGGER.face)
	if kind == "deposit" and not game.exists(aim.object) then
		return
	end
	local dug, volume = Digs.bite(site, sheet, aim, kind, tool, setting(self, "digger", "throws") or 0)
	if volume <= 0 then
		return
	end
	local _, _, item = Digs.collect(self, site, sheet, dug, volume, depth)
	Digs.play(self, "digger", if item and item.ore then "sound_ore" else "sound_break")
	dust(self, aim, 14)
	local shake = setting(self, "digger", "shake") or 0
	if shake > 0 and hands then
		game.shake_camera(game.player(hands), shake * 0.25, 0.18)
	end
end

local DIGGER_ACTIONS = { "dig_action", "place_action", "charge_action", "next_action", "detect_action" }

function Digs.digger_tick(self, dt)
	local tick = game.tick()
	local hands = Digs.hands(self)
	local site = Digs.site()
	local actions = known_actions(self, "acts", #DIGGER_ACTIONS, function(place)
		return setting(self, "digger", DIGGER_ACTIONS[place])
	end, hands)

	local wants = setting(self, "digger", "always") == true or asked(game.held, hands, actions[1])
	local places = asked(game.pressed, hands, actions[2])
	local blasts = asked(game.pressed, hands, actions[3])
	local swaps = asked(game.pressed, hands, actions[4])
	local acts = places or blasts or swaps
	local listened = false
	if setting(self, "digger", "always_detects") == true or asked(game.held, hands, actions[5]) then
		listened = not acts and detect(self, site, asked(game.pressed, hands, actions[5]))
	elseif game.get(self, DIGGER.ping) ~= 0 then
		game.set(self, DIGGER.ping, 0)
	end

	local progress = game.get(self, DIGGER.progress) or 0
	local rate = game.get(self, DIGGER.rate) or 0
	if not acts then
		if progress >= 1 and not listened then
			if not bite_fits(self, site) then
				return
			end
			game.set(self, DIGGER.progress, 0)
			game.set(self, DIGGER.rate, 0)
			take_bite(self, hands, site)
			return
		end
		if wants and rate > 0 and (listened or (tick + self) % 3 ~= 0) and progress + rate * dt < 1 then
			-- Under way: it looks again at what it digs every third tick, and
			-- no two players' diggers next to each other look on the same one.
			game.set(self, DIGGER.progress, progress + rate * dt)
			return
		end
		-- Between digs it looks a few times a second, for the screens.
		if listened or (not wants and (tick + self) % 6 ~= 0) then
			return
		end
	end
	if (tick + self) % 6 == 0 then
		local bag = Digs.bag_of(self)
		game.set(self, DIGGER.shop, bag ~= nil and Digs.depot_of(bag) ~= nil)
	end

	local own = setting(self, "digger", "own_tool")
	if own and own ~= "" then
		read_on(self, "digger", "own_tool", 1, function(_, some)
			return Core.tool_lines((Core.read_own_tool(some)))
		end)
	end
	if swaps and (own == nil or own == "") then
		local owned = math.clamp(game.get(self, DIGGER.owned) or 1, 1, math.max(#(Digs.tools(site) or {}), 1))
		game.set(self, DIGGER.tool, (game.get(self, DIGGER.tool) or 1) % owned + 1)
		progress, rate = 0, 0
	end
	local tool, sheet = Digs.tool_of(self, site), Digs.sheet(site)
	if tool == nil or sheet == nil then
		return
	end

	local aim, dx, dy, dz = Digs.aim(self, hands, tool)
	local ground, depth, kind
	if aim and not aim.far then
		ground, depth, kind = Digs.made_of(site, aim)
	end
	if blasts then
		throw_charge(self, hands, aim, dx, dy, dz)
	end
	if ground == nil then
		point_at_nothing(self, if aim and aim.far then "far" else "nothing")
		game.set(self, DIGGER.progress, 0)
		game.set(self, DIGGER.rate, 0)
		game.set(self, DIGGER.digging, false)
		return
	end

	local rule = Core.sheet_rule(sheet, ground)
	local state = if kind == "wall" then "never" else Core.can(rule, tool)
	local bag = Digs.bag_of(self)
	if state == "ok" and bag and rule.gives and Digs.room(bag) < 0.01 and setting(self, "digger", "when_full") ~= "digs_on" then
		state = "full"
	end
	-- A bite started somewhere else starts again here.
	if progress > 0 then
		local ax, ay, az = pointed_at(self)
		if length(aim.x - ax, aim.y - ay, aim.z - az) > tool.bite * 0.8 then
			progress = 0
		end
	end
	if places then
		put_back(self, site, sheet, aim, kind, tool)
	end
	if progress >= 1 then
		return
	end
	-- What it points at holds still while a bite is under way.
	if progress == 0 or not wants or state ~= "ok" then
		point_at(self, state, ground, depth or 0, aim)
	end
	if not wants or state ~= "ok" then
		if wants and game.get(self, DIGGER.digging) ~= true then
			-- Once for each try, not every tick of it.
			Digs.play(self, "digger", "sound_no")
			game.emit(if state == "full" then "digging_full" else "digging_too_hard", self)
		end
		game.set(self, DIGGER.digging, wants)
		game.set(self, DIGGER.rate, 0)
		game.set(self, DIGGER.progress, if wants then progress else 0)
		return
	end

	-- A bite is done a tick early, as it lands the tick after.
	local seconds = Core.seconds(rule, tool) / math.max(setting(self, "digger", "power_times") or 1, 0.01) - dt
	local finished
	progress, finished = Core.further(progress, dt, seconds)
	game.set(self, DIGGER.digging, true)
	game.set(self, DIGGER.progress, if finished then 1 else math.min(progress, 0.9999))
	game.set(self, DIGGER.rate, if finished then 0 else math.min(1 / seconds, 1000))
	if finished then
		point_at(self, state, ground, depth or 0, aim)
		bite_waits(self, kind, aim.object)
	elseif tick % 12 < 3 then
		Digs.play(self, "digger", "sound_dig", 0.7)
		dust(self, aim, 4)
	end
end

---------------------------------------------------------------------------
-- The site, bags and depots
---------------------------------------------------------------------------

-- Deposits that come back are listed by the ten seconds they come back in,
-- so a mine of a thousand rocks costs nothing while they stand.
local function back_list(tick)
	return tick // game.ticks(10)
end

local function back_name(list)
	return `{KEEP}back.{list}`
end

local function comes_back(object, tick)
	game.set(object, DEPOSIT.back, tick)
	local list = back_list(tick)
	local waiting = game.kept(back_name(list)) or ""
	-- What one list has no room for comes back a little later.
	while #waiting > 16000 do
		list += 1
		waiting = game.kept(back_name(list)) or ""
	end
	game.keep(back_name(list), `{waiting}{object};`)
end

-- Brings back the ones on a list whose time has come, a few at a time.
local function bring_back(list, tick)
	local waiting = game.kept(back_name(list))
	if waiting == nil then
		return
	end
	for _ = 1, 12 do
		local id, rest = string.match(waiting, "^(%d+);()")
		if id == nil then
			break
		end
		waiting = string.sub(waiting, rest)
		local object = tonumber(id)
		-- One that left the game, or that another scene has something else for.
		local back = if has(object, DEPOSIT.kind) then game.get(object, DEPOSIT.back) else 0
		if back > tick then
			waiting ..= `{id};`
		elseif back > 0 then
			game.set(object, DEPOSIT.back, 0)
			game.set(object, DEPOSIT.taken, 0)
			game.set(object, DEPOSIT.away, false)
			Digs.show_deposit(object)
			game.emit("digging_returned", object)
		end
	end
	game.keep(back_name(list), if waiting ~= "" then waiting else nil)
end

function Digs.site_tick(self)
	if self ~= Digs.site() then
		return
	end
	read_rules(self)
	if every(0.1) then
		local tick = game.tick()
		bring_back(back_list(tick) - 1, tick)
		bring_back(back_list(tick), tick)
	end
end

-- A bag holds what its own `room` says, or what its size in the game's
-- list of bags does.
function Digs.bag_tick(self)
	if (game.get(self, BAG.room) or 0) > 0 and not every(0.25) then
		return
	end
	local room = setting(self, "bag", "room") or 0
	if room <= 0 then
		local bags = Digs.bags(Digs.site())
		if bags == nil then
			return
		end
		local bag = bags[math.clamp(game.get(self, BAG.level) or 1, 1, math.max(#bags, 1))]
		room = if bag then Core.line_bag(bag).room else 30
	end
	if game.get(self, BAG.room) ~= room then
		game.set(self, BAG.room, room)
	end
end

-- The depot whose reach a bag is in, the nearest of them, or nil. Each has
-- a reach of its own, and only the nearest one serves.
function Digs.depot_of(bag)
	local x, y, z = game.position_xyz(bag)
	local best, near
	for _, depot in found(game.objects, DEPOT.kind) do
		local flat = Digs.flat(depot, "depot")
		local ox, oy, oz = game.position_xyz(depot)
		local away = length(ox - x, oy - y, if flat then 0 else oz - z)
		if away <= (setting(depot, "depot", "reach") or 4) * Digs.metre(flat) and (near == nil or away < near) then
			best, near = depot, away
		end
	end
	return best
end

-- Where a customer's money is kept: the game's own field when the depot
-- names one, such as `wallet.coins`, else its bag's.
local function purse(depot, customer)
	local named = setting(depot, "depot", "money") or ""
	if named ~= "" then
		-- Nobody has a wallet in a game that knows of none.
		local known, money = pcall(game.get, customer, named)
		if known and type(money) == "number" then
			return named
		end
	end
	return BAG.money
end

local function sell(depot, customer, site)
	local sheet = Digs.sheet(site)
	local counts, all = Digs.counts(customer)
	if sheet == nil or all <= 0 then
		return
	end
	-- Only whole coins change hands: what falls short of one stays in the bag.
	local paid, stays = Core.sale(Core.sheet_items(sheet, counts), counts, setting(depot, "depot", "price_times") or 1)
	local left = 0
	for place in counts do
		left += stays[place] or 0
	end
	if all - left < 0.01 then
		return
	end
	for place in counts do
		game.set(customer, COUNTS[place], stays[place] or 0)
	end
	game.set(customer, BAG.used, left)
	all -= left
	local field = purse(depot, customer)
	game.set(customer, field, (game.get(customer, field) or 0) + paid)
	game.set(depot, DEPOT.sold, (game.get(depot, DEPOT.sold) or 0) + paid)
	game.set(depot, DEPOT.last, paid)
	game.set(depot, DEPOT.last_at, game.tick())
	Digs.play(depot, "depot", "sound_sold")
	game.emit_with("digging_sold", { money = paid, amount = all }, customer)
end

-- Sells the next one of `list` past `level`, when the customer can pay. A
-- game that has just started may not have its list yet, and somebody whose
-- tool or bag is their own is sold none. `read` makes one of its lines into
-- what it says.
local function upgrade(depot, customer, list, level, read, what)
	if list == nil or list[level + 1] == nil then
		return nil
	end
	local next_one = read(list[level + 1])
	local field = purse(depot, customer)
	local money = game.get(customer, field) or 0
	if money < next_one.price then
		Digs.play(depot, "depot", "sound_no")
		game.emit_with("digging_too_dear", { what = what, name = next_one.name, short = next_one.price - money }, customer)
		return nil
	end
	game.set(customer, field, money - next_one.price)
	Digs.play(depot, "depot", "sound_bought")
	game.emit_with("digging_upgraded", { what = what, name = next_one.name }, customer)
	return level + 1
end

local DEPOT_ACTIONS = { "sell_action", "tool_action", "bag_action", "refill_action" }

-- What each of them sells.
local function sell_tool(depot, customer, site)
	if not has(customer, DIGGER.kind) or (setting(customer, "digger", "own_tool") or "") ~= "" then
		return
	end
	local level = upgrade(depot, customer, Digs.tools(site), game.get(customer, DIGGER.owned) or 1, Core.line_tool, "tool")
	if level then
		game.set(customer, DIGGER.owned, level)
		game.set(customer, DIGGER.tool, level)
	end
end

local function sell_bag(depot, customer, site)
	if (setting(customer, "bag", "room") or 0) > 0 then
		return
	end
	local bags = Digs.bags(site)
	local level = upgrade(depot, customer, bags, game.get(customer, BAG.level) or 1, Core.line_bag, "bag")
	if level then
		game.set(customer, BAG.level, level)
		game.set(customer, BAG.room, Core.line_bag(bags[level]).room)
	end
end

-- The most charges a digger carries, as many as its state counts.
local MOST_CHARGES = 999

local function sell_charge(depot, customer)
	local price = setting(depot, "depot", "charge_price") or 0
	if price <= 0 or not has(customer, DIGGER.kind) or setting(customer, "digger", "charge") == nil then
		return
	end
	local has = game.get(customer, DIGGER.charges) or 0
	local field = purse(depot, customer)
	local money = game.get(customer, field) or 0
	if has >= MOST_CHARGES then
		Digs.play(depot, "depot", "sound_no")
	elseif money >= price then
		game.set(customer, field, money - price)
		game.set(customer, DIGGER.charges, has + 1)
		Digs.play(depot, "depot", "sound_bought")
		game.emit_with("digging_upgraded", { what = "charge", name = "Charge" }, customer)
	else
		Digs.play(depot, "depot", "sound_no")
		game.emit_with("digging_too_dear", { what = "charge", name = "Charge", short = price - money }, customer)
	end
end

local DEALS = { sell, sell_tool, sell_bag, sell_charge }

function Digs.depot_tick(self)
	local x, y, z = game.position_xyz(self)
	local flat = Digs.flat(self, "depot")
	local sells = setting(self, "depot", "sells_itself") == true and every(0.25)
	for _, customer in Digs.near(flat, x, y, z, (setting(self, "depot", "reach") or 4) * Digs.metre(flat), BAG.kind) do
		local hands = Digs.hands(customer)
		local actions = known_actions(self, "deals", #DEPOT_ACTIONS, function(place)
			return setting(self, "depot", DEPOT_ACTIONS[place])
		end, hands)
		for place, deal in DEALS do
			if (place == 1 and sells) or asked(game.pressed, hands, actions[place]) then
				-- Of two depots in reach, the nearer one serves.
				if Digs.depot_of(customer) == self then
					deal(self, customer, Digs.site())
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- Deposits
---------------------------------------------------------------------------

-- Draws a deposit as what is left of it: smaller with each bite, gone
-- with the last.
function Digs.show_deposit(object)
	local bx, by = game.get_value(object, DEPOSIT.base)
	local bz = game.get(object, DEPOSIT.base_deep)
	if bx == 0 then
		bx, by, bz = game.size(object)
		game.set_value(object, DEPOSIT.base, bx, by)
		game.set(object, DEPOSIT.base_deep, bz)
		game.set(object, DEPOSIT.solid, game.collides(object))
	end
	local away = game.get(object, DEPOSIT.away) == true
	local left = 1 - (game.get(object, DEPOSIT.taken) or 0) / math.max(setting(object, "deposit", "bites") or 1, 1)
	local share = if away then 0.001 elseif setting(object, "deposit", "shrinks") == true then 0.55 + 0.45 * left else 1
	game.set_size(object, bx * share, by * share, bz * share)
	-- One that players walk through, such as a crystal, stays so.
	game.set_collides(object, not away and game.get(object, DEPOSIT.solid) == true)
end

-- What a deposit does as a bite is taken out of it.
function Digs.deposit_hit(self)
	local away = game.get(self, DEPOSIT.away) == true
	if not away then
		if setting(self, "deposit", "shrinks") == true then
			Digs.show_deposit(self)
		end
		return
	end
	local mine = game.get(self, DEPOSIT.mine) or 0
	if mine ~= 0 then
		game.emit_with("dig_mine_opened", `{game.get(self, DEPOSIT.column)} {game.get(self, DEPOSIT.row)}`, mine)
	end
	local seconds = setting(self, "deposit", "returns") or 0
	if seconds > 0 then
		comes_back(self, game.tick() + game.ticks(seconds))
		Digs.show_deposit(self)
	else
		game.despawn(self)
	end
end

---------------------------------------------------------------------------
-- What only the screen shows
---------------------------------------------------------------------------

local MARKS = {
	[Core.AIMS.ok] = { 1, 1, 1 },
	[Core.AIMS.hard] = { 1, 0.28, 0.2 },
	[Core.AIMS.never] = { 0.45, 0.47, 0.5 },
	[Core.AIMS.full] = { 1, 0.72, 0.15 },
}

local function shown_box(x, y, z, size, colour)
	game.show_piece("box", x, y, z, 0, 0, 0, 1, size, size, size, colour[1], colour[2], colour[3])
end

-- How wide a bite of the tool in `self`'s hands is. A script that only draws
-- can't look up what the game keeps, so this reads the tool's own words.
local function bite_of(self)
	local own, site = setting(self, "digger", "own_tool"), Digs.site()
	local tool
	if type(own) == "string" and own ~= "" then
		tool = Core.read_own_tool((Core.next_entries(own, 1, 1)))[1]
	else
		tool = site and Core.tool_at(words_of(site, "dig_site", "tools"), game.get(self, DIGGER.tool) or 1)
	end
	tool = tool or Core.line_tool(HANDS)
	return if site and not block_cells(site) then reach_of(site, tool) else tool.bite
end

-- A ring of small marks round the bite, closing in as it is dug: white
-- when it can be dug, red when the tool is too weak, amber when the bag
-- is full. A trail of marks points to what a detector hears.
function Digs.show(objects)
	local time = game.time()
	for _, self in objects do
		local colour = MARKS[game.get(self, DIGGER.aim)]
		if colour and setting(self, "digger", "marker") == true and not Digs.flat(self, "digger") then
			local x, y, z = pointed_at(self)
			local nx, ny, nz = way(self, DIGGER.face)
			-- Two ways across the face, square to it and to each other.
			local ux, uy, uz = 0, nz, -ny
			if math.abs(nx) >= 0.7 then
				ux, uy, uz = -nz, 0, nx
			end
			local long = math.max(length(ux, uy, uz), 0.001)
			ux, uy, uz = ux / long, uy / long, uz / long
			local vx, vy, vz = ny * uz - nz * uy, nz * ux - nx * uz, nx * uy - ny * ux
			local progress = game.get(self, DIGGER.progress) or 0
			local r = bite_of(self) * (1 - 0.7 * progress)
			for i = 0, 11 do
				local turn = (i / 12 + time * 0.06) * 2 * math.pi
				local c, s = math.cos(turn) * r, math.sin(turn) * r
				shown_box(x + ux * c + vx * s + nx * 0.06, y + uy * c + vy * s + ny * 0.06, z + uz * c + vz * s + nz * 0.06, 0.05, colour)
			end
		end
		if game.get(self, DIGGER.ping) ~= 0 then
			local x, y, z = game.position_xyz(self)
			y += (setting(self, "digger", "eye_height") or 0) - 0.35
			local dx, dy, dz = way(self, DIGGER.ping_way)
			local far = game.get(self, DIGGER.ping_far)
			for i = 1, 4 do
				local along = 0.9 + ((i / 4 + time * 0.8) % 1) * 1.4
				if along < far then
					shown_box(x + dx * along, y + dy * along, z + dz * along, 0.05 + 0.02 * i, { 1, 0.82, 0.25 })
				end
			end
		end
	end
end

return Digs
