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

local BEHAVIOURS = {}
for _, name in { "bag", "charge", "deposit", "depot", "dig_site", "digger", "flat_mine" } do
	BEHAVIOURS[name] = MINE .. name
end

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
	return game.objects("dig_site")[1]
end

-- What a setting's words were last read as, or nil before they first are.
local function reading(object, behaviour, key)
	return game.kept(`{MINE}{behaviour}.{key}.{object}`)
end

-- Reads a setting's words a few entries at a time, `most` a call, so no
-- call ever has a whole page of rules to read: `read` adds them to the text
-- the ones before came to, and hears whether they are the last. When it says
-- they are too much for one tick it gets them again the next, with the text
-- it gave. What they were read as before holds until then. Says whether there
-- was nothing left to read. The words are read again when they change.
local function read_on(object, behaviour, key, most, read)
	local name = `{MINE}{behaviour}.{key}.{object}`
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

-- `more` lines after the ones in `text`, up to `most` in all when it says.
local function join(text, more, most)
	if text == "" or more == "" then
		return text .. more
	end
	local all = string.split(`{text}\n{more}`, "\n")
	return table.concat(all, "\n", 1, math.min(#all, most or #all))
end

-- Where the sheet of the game's rules for its ground is kept, and the one
-- a game with no site goes by, which never changes.
local SHEET = {
	get = function(name)
		return game.kept(`{MINE}{name}`)
	end,
	set = function(name, text)
		game.keep(`{MINE}{name}`, text)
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
	local name = `{MINE}dig_site.read`
	local tick = game.tick()
	local reads = SITE_READS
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
	return if game.kept(`{MINE}dig_site.ground.{site}.at`) == "" then SHEET else nil
end

-- The game's tools and bags, a line each: nil until they are read.
local HANDS = Core.tool_lines((Core.read_tools("Hands: power 1")))

local function tool_text(site)
	local text = if site then reading(site, "dig_site", "tools") else HANDS
	return if text == "" then HANDS else text
end

function Digs.tools(site)
	local text = tool_text(site)
	return text and string.split(text, "\n")
end

function Digs.bags(site)
	local text = if site then reading(site, "dig_site", "bags") else ""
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
	return flat and setting(Digs.site(), "dig_site", "metre") or 1
end

-- The objects carrying `component` within `reach` of a place.
function Digs.near(flat, x, y, z, reach, component)
	return if flat then game.nearby(x, y, reach, component) else game.nearby_xyz(x, y, z, reach, component)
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
	if other and game.has(other, "dig_bag") then
		return other
	end
	return game.has(self, "dig_bag") and self or nil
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
	local used = game.get(bag, "dig_bag.used") or 0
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
	game.set(bag, "dig_bag.used", math.max(used, 0))
end

-- Counts what a bag holds in all, once something went in or came out.
function Digs.recount(bag)
	local _, all = Digs.counts(bag)
	game.set(bag, "dig_bag.used", all)
end

function Digs.empty(bag)
	for _, field in COUNTS do
		game.set(bag, field, 0)
	end
	game.set(bag, "dig_bag.used", 0)
end

-- How much more a bag takes.
function Digs.room(bag)
	return math.max((game.get(bag, "dig_bag.room") or 0) - (game.get(bag, "dig_bag.used") or 0), 0)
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

local function every(seconds)
	return game.tick() % math.max(game.ticks(seconds), 1) == 0
end

-- The actions that work something, as `named(place)` names each of `count`,
-- with "-" for any the game hasn't got, which nobody ever does. A game may
-- leave any of them out. Asking for one it hasn't got costs far more than
-- for one it has, so each is asked once and then again every two seconds,
-- one a tick.
local function known_actions(object, what, count, named, hands)
	local name = `{MINE}actions.{what}.{object}`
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
	local ways = known_actions(self, "steer", 4, function(place)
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
	for _, object in game.nearby(x + dx * reach / 2, y + dy * reach / 2, reach, "dig_deposit") do
		local ox, oy = game.position(object)
		local w, h = game.size(object)
		local from, to = through(ox - x, dx, (w or 1) / 2, 0, near or reach)
		if from then
			from = through(oy - y, dy, (h or 1) / 2, from, to)
		end
		if from and (near == nil or from < near) and game.get(object, "dig_deposit.away") ~= true then
			best, near = object, from
		end
	end
	if best == nil then
		return nil
	end
	return best, x + dx * near, y + dy * near
end

-- What `self` points its tool at: `{x, y, z, nx, ny, nz, gap, object}`,
-- or nil when there is nothing there.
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
			return nil
		end
		return { x = px, y = py, z = z, nx = -dx, ny = -dy, nz = 0, gap = 0, object = object }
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
		return nil
	end
	local gap = length(hx - x, hy - y, hz - z)
	return { x = hx, y = hy, z = hz, nx = nx, ny = ny, nz = nz, gap = gap, object = object, far = gap > reach + 0.5 }
end

local function block_cells(site)
	local size = site and setting(site, "dig_site", "block_size") or 0
	if type(size) ~= "number" or size <= 0 then
		return nil
	end
	local from = string.split(setting(site, "dig_site", "block_origin") or "", " ")
	return size, tonumber(from[1]) or 0, tonumber(from[2]) or 0, tonumber(from[3]) or 0
end

-- Which ground a block's number stands for, as the site's `blocks` says:
-- `1 Ground, 2 Rock, 3 Basalt`.
local function block_grounds(site)
	local out = {}
	for number, name in string.gmatch(setting(site, "dig_site", "blocks") or "", "(%d+)%s+(%a+)") do
		out[tonumber(number)] = name
	end
	return out
end

-- A world of blocks is kept, and paid for, in chunks of so many a side.
local CHUNK = 32

-- How many blocks a blast looks at in one go, in a game of 120 ticks a
-- second (a slower one has more time for each), and how many looks digging a
-- box of them costs.
local BLOCKS_AT_ONCE, BOX_COSTS = 170, 42

-- The number of the block at a cell, or 0 where there is none. No cell
-- lies past the world's near sides.
local function block_in(cx, cy, cz)
	return if cx < 0 or cz < 0 then 0 else game.block_at(cx, cy, cz) or 0
end

-- Digs a box of blocks round the cell `from`, or as much of it as holds
-- none of the grounds in `leaves`. It adds what it took to `dug`, in cubic
-- metres by ground, and gives how much that was.
local function dig_blocks(box, from, size, grounds, leaves, dug)
	box[1], box[3] = math.max(box[1], 0), math.max(box[3], 0)
	local blocks, n = {}, 0
	for cx = box[1], box[4] do
		for cy = box[2], box[5] do
			for cz = box[3], box[6] do
				n += 1
				blocks[n] = game.block_at(cx, cy, cz) or 0
			end
		end
	end
	local left, count = Core.dig_box(box, from, blocks, grounds, leaves)
	local volume = 0
	for ground, many in count or {} do
		dug[ground] = (dug[ground] or 0) + many * size * size * size
		volume += many * size * size * size
	end
	if volume > 0 then
		game.fill_blocks(left[1], left[2], left[3], left[4], left[5], left[6], 0)
	end
	return volume
end

-- What a deposit is made of: what it was given in play, else its setting.
function Digs.deposit_ground(object)
	local own = Core.ground_of(game.get(object, "dig_deposit.ground") or 0)
	return own or setting(object, "deposit", "ground") or "Rock"
end

-- What the place `aim` met is made of, how deep that lies, and what it
-- is: `deposit`, `ground` or `block`. Nil for anything nobody digs.
function Digs.made_of(site, aim)
	if aim.object and game.has(aim.object, "dig_deposit") then
		if game.get(aim.object, "dig_deposit.away") == true then
			return nil
		end
		if game.get(aim.object, "dig_deposit.wall") == true then
			return "Rock", 0, "wall"
		end
		return Digs.deposit_ground(aim.object), 0, "deposit"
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
	if game.get(object, "dig_deposit.away") == true or game.get(object, "dig_deposit.wall") == true then
		return 0
	end
	local all = setting(object, "deposit", "bites") or 1
	local taken = game.get(object, "dig_deposit.taken") or 0
	local now = math.min(taken + (bites or 1), all)
	game.set(object, "dig_deposit.taken", now)
	game.set(object, "dig_deposit.away", now >= all)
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
			local edge = from[axis] // CHUNK * CHUNK
			box[axis] = math.max(math.floor(m[axis] - r), edge)
			box[axis + 3] = math.min(math.floor(m[axis] + r), edge + CHUNK - 1)
		end
		return dug, dig_blocks(box, from, size, block_grounds(site), left_by(sheet, tool), dug)
	end
	local leaves = Core.sheet_leaves(sheet, tool)
	local r = tool.bite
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
	if site then
		game.set(site, "dig_site.dug", (game.get(site, "dig_site.dug") or 0) + volume)
	end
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
		local line = reading(self, "digger", "own_tool") or ""
		return if line ~= "" then Core.line_tool(line) else nil
	end
	local tools = tool_text(site)
	return tools and Core.line_tool(Core.line(tools, game.get(self, "digger.tool") or 1))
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
	local x, z = game.get_value(self, "digger.at")
	return x, game.get(self, "digger.at_height"), z
end

local function point_at(self, state, ground, depth, aim)
	game.set(self, "digger.aim", Core.AIMS[state])
	game.set(self, "digger.on", if ground then Core.number_of(ground) else 0)
	game.set(self, "digger.depth", math.clamp(depth, 0, 100000))
	if aim then
		game.set_value(self, "digger.at", aim.x, aim.z)
		game.set(self, "digger.at_height", aim.y)
		game.set_value(self, "digger.face", angles(aim.nx, aim.ny, aim.nz))
	end
end

-- The most deposits a detector tells apart in one go.
local MOST_HEARD = 60

-- What its detector hears, at once as the player raises it, then faster
-- the nearer the ore. Says whether it listened, which is all a digger does
-- in that tick.
local function detect(self, site, now)
	local reach = setting(self, "digger", "detect_reach") or 24
	local heard = game.get(self, "digger.ping") ~= 0
	local wait = if heard then Core.ping_every(game.get(self, "digger.ping_far"), reach) else 1.5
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
	local ores = reading(self, "digger", "detects") or ""
	local flat = Digs.flat(self, "digger")
	local px, py, pz, ground, far
	if ores ~= "" and not flat then
		px, py, pz, ground, far = game.find_ground(x, y, z, reach, ores)
	end
	-- A deposit nearer than that is what it hears.
	ores = `, {ores}, `
	local metre = Digs.metre(flat)
	for i, object in Digs.near(flat, x, y, z, reach * metre, "dig_deposit") do
		-- They come nearest first, so the first it hears is the one.
		if i > MOST_HEARD then
			break
		end
		local name = Digs.deposit_ground(object)
		if game.get(object, "dig_deposit.away") ~= true and string.find(ores, `, {name}, `, 1, true) then
			local ox, oy, oz = game.position_xyz(object)
			local away = length(ox - x, oy - y, oz - z) / metre
			if far == nil or away < far then
				px, py, pz, ground, far = ox, oy, oz, name, away
			end
			break
		end
	end
	if ground == nil then
		game.set(self, "digger.ping", 0)
		return true
	end
	game.set(self, "digger.ping", Core.number_of(ground))
	game.set(self, "digger.ping_far", math.clamp(far, 0, 1000))
	game.set_value(self, "digger.ping_way", angles(px - x, py - y, pz - z))
	Digs.play(self, "digger", "sound_ping", 0.4 + 0.6 * (1 - far / reach))
	game.emit("digging_ping", self)
	return true
end

-- Puts ground back where `aim` points, out of the bag: the most common
-- plain ground it holds, or the one `places` names.
local function put_back(self, sheet, aim, kind, tool)
	if kind ~= "ground" then
		return
	end
	local x, y, z = game.position_xyz(self)
	local r = math.min(tool.bite, 1.5)
	-- Never on top of whoever does it.
	if length(aim.x - x, aim.y - y, aim.z - z) < r + 0.6 then
		Digs.play(self, "digger", "sound_no")
		return
	end
	local bag = Digs.bag_of(self)
	local named = setting(self, "digger", "places") or ""
	local ground = named ~= "" and named or nil
	if bag then
		local counts = Digs.counts(bag)
		local item
		for _, one in Core.sheet_items(sheet, counts) do
			local fits = if ground then Core.plain(one.from) == Core.plain(ground) else not one.ore
			if fits and (item == nil or counts[one.place] > counts[item.place]) then
				item = one
			end
		end
		local gives = item and Core.sheet_gives(sheet, item.from)
		local cost = gives and 4 / 3 * math.pi * r * r * r / 2 * gives.per
		if item == nil or counts[item.place] < cost then
			game.emit("digging_nothing_to_place", self)
			return
		end
		ground = item.from
		game.set(bag, COUNTS[item.place], counts[item.place] - cost)
		Digs.recount(bag)
	end
	game.fill_ball(aim.x + aim.nx * r * 0.2, aim.y + aim.ny * r * 0.2, aim.z + aim.nz * r * 0.2, r, ground or "Ground")
	Digs.play(self, "digger", "sound_place")
end

-- Throws a charge at what the digger points at, or drops one where it is
-- when nothing is in reach.
local function throw_charge(self, aim)
	local kind = setting(self, "digger", "charge")
	local left = game.get(self, "digger.charges") or 0
	if kind == nil or left < 1 then
		return
	end
	if aim then
		local out = 0.2 * Digs.metre(Digs.flat(self, "digger"))
		game.spawn_xyz(kind, aim.x + aim.nx * out, aim.y + aim.ny * out, aim.z + aim.nz * out)
	else
		game.spawn_xyz(kind, game.position_xyz(self))
	end
	game.set(self, "digger.charges", left - 1)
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
-- digger's state says it points, and this is what is kept of what is there.
local function bite_name(self)
	return `{MINE}bite.{self}`
end

-- One bite, from what it takes out of the world to what everyone hears.
local function take_bite(self, hands, site)
	local at = string.split(game.kept(bite_name(self)) or "", " ")
	local tool, sheet = Digs.tool_of(self, site), Digs.sheet(site)
	if #at < 2 or tool == nil or sheet == nil then
		return
	end
	local kind, depth, aim = at[1], game.get(self, "digger.depth"), { object = tonumber(at[2]) }
	aim.x, aim.y, aim.z = pointed_at(self)
	aim.nx, aim.ny, aim.nz = way(self, "digger.face")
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
	local actions = known_actions(self, "digger", #DIGGER_ACTIONS, function(place)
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
	elseif game.get(self, "digger.ping") ~= 0 then
		game.set(self, "digger.ping", 0)
	end

	local progress = game.get(self, "digger.progress") or 0
	local rate = game.get(self, "digger.rate") or 0
	if not acts then
		if progress >= 1 and not listened then
			game.set(self, "digger.progress", 0)
			game.set(self, "digger.rate", 0)
			take_bite(self, hands, site)
			return
		end
		if wants and rate > 0 and (listened or (tick + self) % 3 ~= 0) and progress + rate * dt < 1 then
			-- Under way: it looks again at what it digs every third tick, and
			-- no two players' diggers next to each other look on the same one.
			game.set(self, "digger.progress", progress + rate * dt)
			return
		end
		-- Between digs it looks a few times a second, for the screens.
		if listened or (not wants and (tick + self) % 6 ~= 0) then
			return
		end
	end
	if (tick + self) % 6 == 0 then
		local x, y, z = game.position_xyz(self)
		local flat = Digs.flat(self, "digger")
		local reach = (setting(self, "digger", "shop_reach") or 6) * Digs.metre(flat)
		game.set(self, "digger.shop", #Digs.near(flat, x, y, z, reach, "dig_depot") > 0)
	end

	local own = setting(self, "digger", "own_tool")
	if own and own ~= "" then
		read_on(self, "digger", "own_tool", 1, function(_, some)
			return Core.tool_lines((Core.read_tools("Own tool: " .. some)))
		end)
	end
	if swaps and (own == nil or own == "") then
		local owned = math.clamp(game.get(self, "digger.owned") or 1, 1, math.max(#(Digs.tools(site) or {}), 1))
		game.set(self, "digger.tool", (game.get(self, "digger.tool") or 1) % owned + 1)
		progress, rate = 0, 0
	end
	local tool, sheet = Digs.tool_of(self, site), Digs.sheet(site)
	if tool == nil or sheet == nil then
		return
	end

	local aim = Digs.aim(self, hands, tool)
	local ground, depth, kind
	if aim and not aim.far then
		ground, depth, kind = Digs.made_of(site, aim)
	end
	if blasts then
		throw_charge(self, aim)
	end
	if ground == nil then
		point_at(self, if aim and aim.far then "far" else "nothing", nil, 0, nil)
		game.set(self, "digger.progress", 0)
		game.set(self, "digger.rate", 0)
		game.set(self, "digger.digging", false)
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
		put_back(self, sheet, aim, kind, tool)
	end
	if progress >= 1 then
		return
	end
	-- What it points at holds still while a bite is under way.
	if progress == 0 or not wants or state ~= "ok" then
		point_at(self, state, ground, depth or 0, aim)
	end
	if not wants or state ~= "ok" then
		if wants and game.get(self, "digger.digging") ~= true then
			-- Once for each try, not every tick of it.
			Digs.play(self, "digger", "sound_no")
			game.emit(if state == "full" then "digging_full" else "digging_too_hard", self)
		end
		game.set(self, "digger.digging", wants)
		game.set(self, "digger.rate", 0)
		game.set(self, "digger.progress", if wants then progress else 0)
		return
	end

	-- A bite is done a tick early, as it lands the tick after.
	local seconds = Core.seconds(rule, tool) / math.max(setting(self, "digger", "power_times") or 1, 0.01) - dt
	local finished
	progress, finished = Core.further(progress, dt, seconds)
	game.set(self, "digger.digging", true)
	game.set(self, "digger.progress", if finished then 1 else math.min(progress, 0.9999))
	game.set(self, "digger.rate", if finished then 0 else math.min(1 / seconds, 1000))
	if finished then
		point_at(self, state, ground, depth or 0, aim)
		game.keep(bite_name(self), `{kind} {aim.object or 0}`)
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
	return `{MINE}back.{list}`
end

local function comes_back(object, tick)
	game.set(object, "dig_deposit.back", tick)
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
		local back = if game.exists(object) then game.get(object, "dig_deposit.back") else 0
		if back > tick then
			waiting ..= `{id};`
		elseif back > 0 then
			game.set(object, "dig_deposit.back", 0)
			game.set(object, "dig_deposit.taken", 0)
			game.set(object, "dig_deposit.away", false)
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
	if (game.get(self, "dig_bag.room") or 0) > 0 and not every(0.25) then
		return
	end
	local room = setting(self, "bag", "room") or 0
	if room <= 0 then
		local bags = Digs.bags(Digs.site())
		if bags == nil then
			return
		end
		local bag = bags[math.clamp(game.get(self, "dig_bag.level") or 1, 1, math.max(#bags, 1))]
		room = if bag then Core.line_bag(bag).room else 30
	end
	if game.get(self, "dig_bag.room") ~= room then
		game.set(self, "dig_bag.room", room)
	end
end

-- Where a customer's money is kept: the game's own field when the depot
-- names one, such as `wallet.coins`, else its bag's.
local function purse(depot, customer)
	local named = setting(depot, "depot", "money") or ""
	if named ~= "" then
		-- Nobody has a wallet in a game that knows of none.
		local known, has = pcall(game.has, customer, string.split(named, ".")[1])
		if known and has then
			return named
		end
	end
	return "dig_bag.money"
end

local function sell(depot, customer, site)
	local sheet = Digs.sheet(site)
	local counts, all = Digs.counts(customer)
	if sheet == nil or all <= 0 then
		return
	end
	local paid = Core.price(Core.sheet_items(sheet, counts), counts, setting(depot, "depot", "price_times") or 1)
	local field = purse(depot, customer)
	game.set(customer, field, (game.get(customer, field) or 0) + paid)
	Digs.empty(customer)
	game.set(depot, "dig_depot.sold", (game.get(depot, "dig_depot.sold") or 0) + paid)
	game.set(depot, "dig_depot.last", paid)
	game.set(depot, "dig_depot.last_at", game.tick())
	Digs.play(depot, "depot", "sound_sold")
	game.emit_with("digging_sold", { money = paid, amount = all }, customer)
end

-- Sells the next one of `list` past `level`, when the customer can pay. A
-- game that has just started may not have its list yet.
-- `read` makes one of its lines into what it says.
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

function Digs.depot_tick(self)
	local x, y, z = game.position_xyz(self)
	local site
	local flat = Digs.flat(self, "depot")
	for _, customer in Digs.near(flat, x, y, z, (setting(self, "depot", "reach") or 4) * Digs.metre(flat), "dig_bag") do
		local hands = Digs.hands(customer)
		local actions = known_actions(self, "depot", #DEPOT_ACTIONS, function(place)
			return setting(self, "depot", DEPOT_ACTIONS[place])
		end, hands)
		if asked(game.pressed, hands, actions[1]) or (setting(self, "depot", "sells_itself") == true and every(0.25)) then
			site = site or Digs.site()
			sell(self, customer, site)
		end
		if asked(game.pressed, hands, actions[2]) and game.has(customer, "digger") then
			site = site or Digs.site()
			local level = upgrade(self, customer, Digs.tools(site), game.get(customer, "digger.owned") or 1, Core.line_tool, "tool")
			if level then
				game.set(customer, "digger.owned", level)
				game.set(customer, "digger.tool", level)
			end
		end
		if asked(game.pressed, hands, actions[3]) then
			site = site or Digs.site()
			local level = upgrade(self, customer, Digs.bags(site), game.get(customer, "dig_bag.level") or 1, Core.line_bag, "bag")
			if level then
				game.set(customer, "dig_bag.level", level)
				game.set(customer, "dig_bag.room", Core.line_bag(Digs.bags(site)[level]).room)
			end
		end
		if asked(game.pressed, hands, actions[4]) and game.has(customer, "digger") then
			local price = setting(self, "depot", "charge_price") or 0
			local field = purse(self, customer)
			local money = game.get(customer, field) or 0
			if price > 0 and money >= price then
				game.set(customer, field, money - price)
				game.set(customer, "digger.charges", (game.get(customer, "digger.charges") or 0) + 1)
				Digs.play(self, "depot", "sound_bought")
				game.emit_with("digging_upgraded", { what = "charge", name = "Charge" }, customer)
			elseif price > 0 then
				game.emit_with("digging_too_dear", { what = "charge", name = "Charge", short = price - money }, customer)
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
	local bx, by = game.get_value(object, "dig_deposit.base")
	local bz = game.get(object, "dig_deposit.base_deep")
	if bx == 0 then
		bx, by, bz = game.size(object)
		game.set_value(object, "dig_deposit.base", bx, by)
		game.set(object, "dig_deposit.base_deep", bz)
	end
	local away = game.get(object, "dig_deposit.away") == true
	local left = 1 - (game.get(object, "dig_deposit.taken") or 0) / math.max(setting(object, "deposit", "bites") or 1, 1)
	local share = if away then 0.001 elseif setting(object, "deposit", "shrinks") == true then 0.55 + 0.45 * left else 1
	game.set_size(object, bx * share, by * share, bz * share)
	game.set_collides(object, not away)
end

-- What a deposit does as a bite is taken out of it.
function Digs.deposit_hit(self)
	local away = game.get(self, "dig_deposit.away") == true
	if not away then
		if setting(self, "deposit", "shrinks") == true then
			Digs.show_deposit(self)
		end
		return
	end
	local mine = game.get(self, "dig_deposit.mine") or 0
	if mine ~= 0 then
		game.emit_with("dig_mine_opened", `{game.get(self, "dig_deposit.column")} {game.get(self, "dig_deposit.row")}`, mine)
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
-- Blasts
---------------------------------------------------------------------------

-- What a blast does to everything round it but the ground.
local function blast_out(self, flat, metre, radius, x, y, z)
	-- One charge sets off the next.
	for _, other in Digs.near(flat, x, y, z, radius * 1.5 * metre, "dig_charge") do
		if other ~= self then
			local left = game.get(other, "dig_charge.left") or -1
			if left < 0 or left > 0.12 then
				game.set(other, "dig_charge.left", 0.12)
			end
		end
	end
	local harm, reach = setting(self, "charge", "damage") or 0, (setting(self, "charge", "harm_radius") or 0) * metre
	if harm > 0 and reach > 0 then
		-- A game where nothing can be hurt knows no health to look for.
		local known, hurt = pcall(Digs.near, flat, x, y, z, reach, "health")
		for _, object in if known then hurt else {} do
			local ox, oy, oz = game.position_xyz(object)
			local far = length(ox - x, oy - y, if flat then 0 else oz - z)
			game.damage(object, harm * math.clamp(1.25 - far / reach, 0.25, 1), self)
		end
	end
	local pressure = setting(self, "charge", "pressure") or 0
	if pressure > 0 and not flat then
		game.explode(x, y, z, radius * 1.6, pressure)
	end
	for _, digger in game.objects("digger") do
		local player = game.player(digger)
		if player then
			local ox, oy, oz = game.position_xyz(digger)
			local near = 1 - length(ox - x, oy - y, oz - z) / (radius * 8 * metre)
			if near > 0 then
				game.shake_camera(player, near, 0.5)
			end
		end
	end
	local burst = pointed_to(self, "charge", "burst")
	if burst then
		game.set_position_xyz(burst, x, y, z)
		game.emit_particles(burst, 60)
	end
	Digs.play(self, "charge", "sound_blast")
	-- What is left of the blast works from here, unseen.
	game.set_size(self, 0.001, 0.001, 0.001)
end

-- The most deposits a blast takes in one tick.
local MOST_BLASTED = 12

-- Blasts the deposits round a place away: cubic metres by ground, and
-- whether there may be more of them.
local function blast_deposits(sheet, tool, near)
	local dug, can, hit = {}, {}, 0
	for _, object in near do
		if game.get(object, "dig_deposit.away") ~= true then
			local ground = Digs.deposit_ground(object)
			if can[ground] == nil then
				can[ground] = Core.can(Core.sheet_rule(sheet, ground), tool) == "ok"
			end
			local amount = if can[ground] then Digs.chip(object, 1000000) else 0
			if amount > 0 then
				dug[ground] = (dug[ground] or 0) + amount
				hit += 1
				if hit == MOST_BLASTED then
					return dug, true
				end
			end
		end
	end
	return dug, false
end

-- A blast takes a few ticks, so a big one never holds the game up: first
-- the bang and all it does to what stands near, then the hole, which
-- spreads from its middle, then the rocks round it, then what it all came
-- to. Says whether it is over.
local function blast(self, site, sheet, x, y, z)
	local name = `{MINE}blast.{self}`
	local step = tonumber(game.kept(`{name}.step`) or "0")
	local radius = setting(self, "charge", "radius") or 3
	local flat = Digs.flat(self, "charge")
	local metre = Digs.metre(flat)
	if step == 0 then
		blast_out(self, flat, metre, radius, x, y, z)
		game.keep(`{name}.step`, "1")
		return false
	end

	local dug, volume = {}, 0
	for ground, amount in string.gmatch(game.kept(`{name}.dug`) or "", "(%a+) ([%d%.e-]+);") do
		dug[ground] = tonumber(amount)
		volume += dug[ground]
	end
	local tool = { tier = setting(self, "charge", "tier") or 3, bite = radius, shape = "ball" }
	-- `step` counts the crater's balls, and `at` the boxes of blocks of one
	-- that are dug already.
	local size, bx, by, bz = block_cells(site)
	local at = tonumber(game.kept(`{name}.at`) or "") or 0
	local balls = if flat then {} elseif size then Core.crater(radius / size, 1.5) else Core.crater(radius)
	local ball = balls[step]
	local more, again, on = nil, false, 0
	if ball and size then
		local boxes = Core.ball_boxes(ball, (x - bx) / size, (y - by) / size, (z - bz) / size, CHUNK)
		local room = BLOCKS_AT_ONCE * math.max(120 / game.tick_rate(), 1)
		local grounds, leaves = block_grounds(site), left_by(sheet, tool)
		on = at + Core.boxes_at_once(boxes, at + 1, room, BOX_COSTS)
		more, again = {}, on < #boxes
		for i = at + 1, on do
			local box = boxes[i]
			dig_blocks(box, { (box[1] + box[4]) // 2, (box[2] + box[5]) // 2, (box[3] + box[6]) // 2 }, size, grounds, leaves, more)
		end
	elseif ball then
		tool.bite = ball[4]
		local aim = { x = x + ball[1], y = y + ball[2], z = z + ball[3], nx = 0, ny = 0, nz = 0 }
		more = Digs.bite(site, sheet, aim, "ground", tool, setting(self, "charge", "throws") or 0)
	elseif step == #balls + 1 then
		more, again = blast_deposits(sheet, tool, Digs.near(flat, x, y, z, radius * metre, "dig_deposit"))
	end
	if more then
		local out = ""
		for ground, amount in more do
			dug[ground] = (dug[ground] or 0) + amount
		end
		for ground, amount in dug do
			out ..= `{ground} {amount};`
		end
		game.keep(`{name}.dug`, out)
		game.keep(`{name}.step`, tostring(if again then step else step + 1))
		game.keep(`{name}.at`, if again and on > 0 then tostring(on) else nil)
		return false
	end

	-- A share of what it dug goes to the nearest bag; the rest is lost.
	local share, away = setting(self, "charge", "share") or 0, setting(self, "charge", "bag_reach") or 0
	if share > 0 and away > 0 and volume > 0 then
		local bag = Digs.near(flat, x, y, z, away * metre, "dig_bag")[1]
		if bag then
			Digs.collect(bag, site, sheet, dug, volume, 0, share)
		end
	end
	game.emit_with("digging_blast", { volume = volume, radius = radius }, self)
	game.keep(`{name}.dug`, nil)
	game.keep(`{name}.step`, nil)
	return true
end

-- A charge burns down and goes off. One that waits is lit by another's
-- blast, by a script or by whatever sets its `left`, which is 0 from its
-- bang until it is gone.
function Digs.charge_tick(self, dt)
	local left = game.get(self, "dig_charge.left") or -1
	if left < 0 then
		if setting(self, "charge", "waits") == true then
			return
		end
		left = setting(self, "charge", "fuse") or 2
		Digs.play(self, "charge", "sound_fuse")
	end
	if left > 0 then
		left = math.max(left - dt, 0)
		game.set(self, "dig_charge.left", left)
		if left > 0 then
			return
		end
	end
	local site = Digs.site()
	local sheet = Digs.sheet(site)
	if sheet and blast(self, site, sheet, game.position_xyz(self)) then
		game.despawn(self)
	end
end

---------------------------------------------------------------------------
-- A flat game's mine
---------------------------------------------------------------------------

-- A mine remembers which of its cells have been seen, a mark for each. A
-- patch of 24 by 16 cells is one kept text of 64 letters, six cells to a
-- letter, so a shaft a mile deep still fits in what a game may keep.
local PATCH_WIDE, PATCH_DEEP = 24, 16
local NONE_SEEN = string.rep("0", PATCH_WIDE // 6 * PATCH_DEEP)

-- Marks a cell as seen, and says whether it was new.
local function see_cell(self, column, row)
	local key = `{MINE}mine.{self}.{column // PATCH_WIDE}.{row // PATCH_DEEP}`
	local seen = game.kept(key) or NONE_SEEN
	local across = column % PATCH_WIDE
	local at = row % PATCH_DEEP * (PATCH_WIDE // 6) + across // 6 + 1
	local six, mark = string.byte(seen, at) - 48, bit32.lshift(1, across % 6)
	if bit32.band(six, mark) ~= 0 then
		return false
	end
	game.keep(key, string.sub(seen, 1, at - 1) .. string.char(48 + six + mark) .. string.sub(seen, at + 1))
	return true
end

local function hex(colour)
	local r, g, b = string.match(colour or "", "^#?(%x%x)(%x%x)(%x%x)$")
	if r == nil then
		return nil
	end
	return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end

-- The words of a mine's layers and veins as they were read, or nil while
-- they are being read.
local function read_mine(self)
	local whole = read_on(self, "flat_mine", "layers", 1, function(text, some)
		-- A flat mine is one stack of layers, the first.
		if text ~= "" or some == "" then
			return text
		end
		local stacks = Core.read_layers(some, KNOWN)
		local surface = Core.covering(stacks) or "Grass"
		return Core.band_lines(Core.bands(Core.stack_under(stacks, surface), surface, 0))
	end)
	whole = whole and read_on(self, "flat_mine", "veins", 1, function(text, some)
		return join(text, Core.vein_lines((Core.read_veins(some, KNOWN))))
	end)
	if whole then
		return reading(self, "flat_mine", "layers"), reading(self, "flat_mine", "veins")
	end
	return nil
end

-- The most cells a mine looks at in one tick, and the most veins it looks
-- for: a wide one is laid over a few ticks, breaking into a big cave never
-- holds the game up, and with many veins a cell takes a tick for each few.
local CELLS_A_TICK, VEINS_A_TICK = 3, 5

-- The cells still to show, `column row;` for each.
local function waiting_cells(self)
	return game.kept(`{MINE}mine.{self}.next`) or ""
end

local function keep_waiting(self, cells)
	game.keep(`{MINE}mine.{self}.next`, if cells ~= "" then cells else nil)
end

-- The cells round one, but for those already seen and those past the mine's
-- walls. The top row is there from the start.
local function round_cell(self, column, row)
	local wide, deep = setting(self, "flat_mine", "wide") or 40, setting(self, "flat_mine", "deep") or 100
	local out = ""
	for _, step in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local c, r = column + step[1], row + step[2]
		if r > 1 and c >= 0 and c <= wide + 1 and r <= deep + 1 and see_cell(self, c, r) then
			out ..= `{c} {r};`
		end
	end
	return out
end

-- Shows the first of the `waiting` cells, and past any that turn out to be
-- open, the cells round those. The rest wait for the next tick.
local function show_cells(self, waiting)
	local sheet = Digs.sheet(Digs.site())
	local bands, veins = nil, nil
	if sheet then
		bands, veins = read_mine(self)
	end
	if bands == nil or veins == nil then
		return
	end
	local _, count = string.gsub(veins, "\n", "")
	local cells, first, last, at = {}, math.huge, 0, 1
	for _ = 1, math.clamp(9 // (count + 1), 1, CELLS_A_TICK) do
		local to = string.find(waiting, ";", at, true)
		if to == nil then
			break
		end
		local cell = string.split(string.sub(waiting, at, to - 1), " ")
		local column, row = tonumber(cell[1]), tonumber(cell[2])
		table.insert(cells, { column, row })
		first, last, at = math.min(first, row), math.max(last, row), to + 1
	end
	local others = string.sub(waiting, at)
	-- Which vein the first of them has got to, and the share still left.
	local got = `{MINE}flat_mine.got.{self}`
	local from, left = string.match(game.kept(got) or "", "^(%d+) (.+)$")

	-- Depths are in metres: how many one cell is deep.
	local metres = setting(self, "flat_mine", "cell_metres") or 1
	local near, further = Core.lines_veins(veins, (first - 1) * metres, last * metres, tonumber(from), VEINS_A_TICK)
	local mine = {
		bands = Core.lines_bands(bands),
		veins = near,
		left = tonumber(left),
		caves = setting(self, "flat_mine", "caves") or 0,
		seed = setting(self, "flat_mine", "seed") or 1,
		size = metres,
	}
	local wide, deep = setting(self, "flat_mine", "wide") or 40, setting(self, "flat_mine", "deep") or 100
	local size = setting(self, "flat_mine", "cell_size") or 1
	local plain = setting(self, "flat_mine", "cell")
	local ore = setting(self, "flat_mine", "ore_cell") or plain
	local x, y = game.position(self)
	local colours = {}
	for _, cell in cells do
		local column, row = cell[1], cell[2]
		local wall = column == 0 or column == wide + 1 or row == deep + 1
		local ground, rich = nil, false
		if not wall then
			local still
			ground, rich, still = Core.cell(mine, column, row)
			if ground == nil then
				others ..= round_cell(self, column, row)
				continue
			elseif further and not rich then
				game.keep(got, `{further} {still}`)
				return
			end
		end
		local copy = game.spawn(if rich then ore else plain, x + (column - (wide + 1) / 2) * size, y - (row - 0.5) * size)
		game.set(copy, "dig_deposit.mine", self)
		game.set(copy, "dig_deposit.column", column)
		game.set(copy, "dig_deposit.row", row)
		if wall then
			game.set(copy, "dig_deposit.wall", true)
			game.set_colour(copy, 0.16, 0.16, 0.18)
		else
			game.set(copy, "dig_deposit.ground", Core.number_of(ground))
			local colour = colours[ground] or { hex(Core.sheet_rule(sheet, ground).colour or Core.colour(ground)) }
			colours[ground] = colour
			if colour[1] then
				game.set_colour(copy, colour[1], colour[2], colour[3])
			end
		end
	end
	if from then
		game.keep(got, nil)
	end
	keep_waiting(self, others)
end

-- Lays the mine's top row, once, and shows what waits to be shown.
function Digs.mine_tick(self)
	if setting(self, "flat_mine", "cell") == nil then
		return
	end
	if game.get(self, "flat_mine.laid") ~= true then
		game.set(self, "flat_mine.laid", true)
		local row = {}
		for column = 0, (setting(self, "flat_mine", "wide") or 40) + 1 do
			table.insert(row, `{column} 1;`)
		end
		keep_waiting(self, table.concat(row))
		return
	end
	local waiting = waiting_cells(self)
	if waiting ~= "" then
		show_cells(self, waiting)
	end
end

-- Shows the cells round one that was dug away, `column row`, next tick.
function Digs.mine_opened(self, cell)
	local at = string.split(cell, " ")
	keep_waiting(self, round_cell(self, tonumber(at[1]), tonumber(at[2])) .. waiting_cells(self))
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

-- A ring of small marks round the bite, closing in as it is dug: white
-- when it can be dug, red when the tool is too weak, amber when the bag
-- is full. A trail of marks points to what a detector hears.
function Digs.show(objects)
	local time = game.time()
	for _, self in objects do
		local colour = MARKS[game.get(self, "digger.aim")]
		local tool = colour and setting(self, "digger", "marker") == true and not Digs.flat(self, "digger") and Digs.tool_of(self, Digs.site())
		if tool then
			local x, y, z = pointed_at(self)
			local nx, ny, nz = way(self, "digger.face")
			-- Two ways across the face, square to it and to each other.
			local ux, uy, uz = 0, nz, -ny
			if math.abs(nx) >= 0.7 then
				ux, uy, uz = -nz, 0, nx
			end
			local long = math.max(length(ux, uy, uz), 0.001)
			ux, uy, uz = ux / long, uy / long, uz / long
			local vx, vy, vz = ny * uz - nz * uy, nz * ux - nx * uz, nx * uy - ny * ux
			local progress = game.get(self, "digger.progress") or 0
			local r = tool.bite * (1 - 0.7 * progress)
			for i = 0, 11 do
				local turn = (i / 12 + time * 0.06) * 2 * math.pi
				local c, s = math.cos(turn) * r, math.sin(turn) * r
				shown_box(x + ux * c + vx * s + nx * 0.06, y + uy * c + vy * s + ny * 0.06, z + uz * c + vz * s + nz * 0.06, 0.05, colour)
			end
		end
		if game.get(self, "digger.ping") ~= 0 then
			local x, y, z = game.position_xyz(self)
			y += (setting(self, "digger", "eye_height") or 0) - 0.35
			local dx, dy, dz = way(self, "digger.ping_way")
			local far = game.get(self, "digger.ping_far")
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
