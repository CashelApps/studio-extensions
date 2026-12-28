-- What a charge does when it goes off: the bang, the hole, the rocks round
-- it and what the thrower gets.
local Digs = require(game.ReplicatedStorage["cashel-diggable_worlds-digs"])
local DIGGER, BAG, DEPOSIT, CHARGE = Digs.KEPT.digger, Digs.KEPT.bag, Digs.KEPT.deposit, Digs.KEPT.charge

local Core, KEEP, setting = Digs.Core, Digs.KEEP, Digs.setting
local length, pointed_to, left_by = Digs.length, Digs.pointed_to, Digs.left_by
local block_cells, block_grounds = Digs.block_cells, Digs.block_grounds
local dug_boxes, dig_blocks = Digs.dug_boxes, Digs.dig_blocks

local Blasts = {}

-- How many blocks a blast looks at in one go, in a game of 120 ticks a
-- second (a slower one has more time for each), and how many looks digging a
-- box of them costs.
local BLOCKS_AT_ONCE, BOX_COSTS = 170, 42

-- What a blast does to everything round it but the ground.
local function blast_out(self, flat, metre, radius, x, y, z)
	-- One charge sets off the next, the nearest first, and whoever threw the
	-- first gets what they all dig.
	local spread, by = radius * 1.5 * metre, game.get(self, CHARGE.by) or 0
	for _, other in Digs.near(flat, x, y, z, spread, CHARGE.kind) do
		if other ~= self then
			local ox, oy, oz = game.position_xyz(other)
			local soon = 0.1 + 0.2 * math.min(length(ox - x, oy - y, oz - z) / spread, 1)
			local left = game.get(other, CHARGE.left) or -1
			if left < 0 or left > soon then
				game.set(other, CHARGE.left, soon)
			end
			if by ~= 0 and (game.get(other, CHARGE.by) or 0) == 0 then
				game.set(other, CHARGE.by, by)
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
	for _, digger in Digs.found(game.objects, DIGGER.kind) do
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
		if game.get(object, DEPOSIT.away) ~= true then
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
	local name = `{KEEP}blast.{self}`
	local step = game.get(self, CHARGE.step) or 0
	local radius = setting(self, "charge", "radius") or 3
	local flat = Digs.flat(self, "charge")
	local metre = Digs.metre(flat)
	if step == 0 then
		blast_out(self, flat, metre, radius, x, y, z)
		game.set(self, CHARGE.step, 1)
		-- Its own bang throws it about, so where it went off is kept.
		game.keep(name, `{x} {y} {z}|`)
		return false
	end

	local dug, volume = {}, 0
	local so_far = string.split(game.kept(name) or "", "|")
	local went_off = string.split(so_far[1], " ")
	x, y, z = tonumber(went_off[1]) or x, tonumber(went_off[2]) or y, tonumber(went_off[3]) or z
	for ground, amount in string.gmatch(so_far[2] or "", "(%a+) ([%d%.e-]+);") do
		dug[ground] = tonumber(amount)
		volume += dug[ground]
	end
	local tool = { tier = setting(self, "charge", "tier") or 3, bite = radius, shape = "ball" }
	-- `step` counts the crater's balls, and `at` the boxes of blocks of one
	-- that are dug already.
	local size, bx, by, bz = block_cells(site)
	local at = game.get(self, CHARGE.box) or 0
	local shells, balls = {}, 0
	if size then
		shells, balls = Core.crater(radius / size, math.max(radius / size * 0.45, 1.5))
	elseif not flat then
		shells, balls = Core.crater(radius, Core.blast_ball(Digs.detail(site), game.tick_rate()))
	end
	local ball = Core.crater_ball(shells, step)
	if ball then
		local cost = if size then Core.dig_room(game.tick_rate()) * 0.66 else Core.dig_cost(ball[4], Digs.detail(site))
		if game.tick() % Core.BLAST_RESTS == 0 or not Digs.has_room(cost) then
			return false
		end
	end
	local more, again, on = nil, false, 0
	if ball and size then
		local boxes = Core.ball_boxes(ball, (x - bx) / size, (y - by) / size, (z - bz) / size, Digs.CHUNK)
		local room = BLOCKS_AT_ONCE * math.max(120 / game.tick_rate(), 1)
		local grounds, leaves, before = block_grounds(site), left_by(sheet, tool), dug_boxes()
		on = at + Core.boxes_at_once(boxes, at + 1, room, BOX_COSTS)
		more, again = {}, on < #boxes
		for i = at + 1, on do
			local box = boxes[i]
			dig_blocks(box, { (box[1] + box[4]) // 2, (box[2] + box[5]) // 2, (box[3] + box[6]) // 2 }, size, grounds, leaves, more, before)
		end
	elseif ball then
		tool.bite = ball[4]
		local aim = { x = x + ball[1], y = y + ball[2], z = z + ball[3], nx = 0, ny = 0, nz = 0 }
		-- Its first pieces fly out and fall back; past that the ground is
		-- gone in the bang, so a wide hole is left open and quick to make.
		local throws = if volume < Core.BLAST_LOOSE then setting(self, "charge", "throws") or 0 else 0
		more = Digs.bite(site, sheet, aim, "ground", tool, throws)
	elseif step == balls + 1 then
		more, again = blast_deposits(sheet, tool, Digs.near(flat, x, y, z, radius * metre, DEPOSIT.kind))
	end
	if more then
		local lines = {}
		for ground, amount in more do
			dug[ground] = (dug[ground] or 0) + amount
		end
		for ground, amount in dug do
			table.insert(lines, `{ground} {amount};`)
		end
		table.sort(lines)
		game.keep(name, `{x} {y} {z}|{table.concat(lines)}`)
		game.set(self, CHARGE.step, if again then step else step + 1)
		game.set(self, CHARGE.box, if again then on else 0)
		return false
	end

	-- A share of what it dug goes to whoever threw it, or to the nearest bag
	-- when that is out of reach or nobody did; the rest is lost.
	local share, away = setting(self, "charge", "share") or 0, setting(self, "charge", "bag_reach") or 0
	local to
	if share > 0 and away > 0 and volume > 0 then
		local near = Digs.near(flat, x, y, z, away * metre, BAG.kind)
		local by = game.get(self, CHARGE.by) or 0
		to = near[1]
		local bag = if by ~= 0 and Digs.has(by, DIGGER.kind) then Digs.bag_of(by) else nil
		if bag and table.find(near, bag) then
			to = by
		end
	end
	if to then
		Digs.collect(to, site, sheet, dug, volume, 0, share)
	else
		Digs.count(site, volume)
	end
	game.emit_with("digging_blast", { volume = volume, radius = radius }, self)
	game.keep(name, nil)
	return true
end

-- A charge burns down and goes off. One that waits is lit by another's
-- blast, by a script or by whatever sets its `left`, which is 0 from its
-- bang until it is gone.
function Blasts.tick(self, dt)
	local left = game.get(self, CHARGE.left) or -1
	if left < 0 then
		if setting(self, "charge", "waits") == true then
			return
		end
		left = setting(self, "charge", "fuse") or 2
		game.set(self, CHARGE.left, left)
		Digs.play(self, "charge", "sound_fuse")
	end
	if left > 0 then
		left = math.max(left - dt, 0)
		game.set(self, CHARGE.left, left)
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

return Blasts
