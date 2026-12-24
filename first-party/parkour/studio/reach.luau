-- Works out where a character can go: it lays a grid of footholds over the
-- world, joins the ones it walks between into places, and then asks which
-- places its moves join, with the numbers the game itself uses. Each place
-- gets the least it takes to get there, and each place it can't get to says
-- how far out of reach it is. It asks the world only through `look`, so the
-- same map works on any world that can answer a ray.
local Reach = {}
local sqrt, abs, min, max, floor, ceil = math.sqrt, math.abs, math.min, math.max, math.floor, math.ceil

-- The ways to a place, from the least it takes to the most.
Reach.WAYS = { "walk", "jump", "vault", "slide", "wall", "line", "rope" }
Reach.WALK, Reach.JUMP, Reach.VAULT, Reach.SLIDE, Reach.WALL, Reach.LINE, Reach.ROPE = 1, 2, 3, 4, 5, 6, 7
local WALK, JUMP, VAULT, SLIDE, WALL, LINE, ROPE = 1, 2, 3, 4, 5, 6, 7

local Map = {}
Map.__index = Map

-- `look.cast(x, y, z, dx, dy, dz, reach, skip)` answers the first thing hit
-- as `id, x, y, z, nx, ny, nz, distance`, or nil. `t` is the character's
-- numbers from `Moves.tuned` and `r` its `Moves.reaches`. `ask` holds the
-- area `x0, z0, x1, z1`, its `top` and `floor`, the size of a `cell`, the
-- character's `step`, `slope` (the least a floor's normal points up), `tall`
-- and `start`, and the `lines` and `hooks` there are.
function Reach.map(look, t, r, ask)
	local self = setmetatable({
		look = look, t = t, r = r, ask = ask, rays = 0,
		x = {}, y = {}, z = {}, nx = {}, ny = {}, nz = {}, over = {}, column = {}, place = {},
		columns = {},
	}, Map)
	self:footholds()
	self:places()
	self:ways()
	self:misses()
	return self
end

function Map:cast(x, y, z, dx, dy, dz, reach, skip)
	self.rays += 1
	return self.look.cast(x, y, z, dx, dy, dz, reach, skip)
end

-- Whether nothing but the objects of `skip` stands between two points.
function Map:clear(ax, ay, az, bx, by, bz, skip)
	local dx, dy, dz = bx - ax, by - ay, bz - az
	local long = sqrt(dx * dx + dy * dy + dz * dz)
	if long < 1e-3 then
		return true
	end
	return self:cast(ax, ay, az, dx, dy, dz, long, skip) == nil
end

-- Every place a foot can stand, by casting down on a grid and then again
-- through what was hit, so the floor under a bridge counts too.
function Map:footholds()
	local ask = self.ask
	local cell = ask.cell
	local across = max(1, floor((ask.x1 - ask.x0) / cell + 0.5))
	local down = max(1, floor((ask.z1 - ask.z0) / cell + 0.5))
	self.across, self.down = across, down
	-- What nothing was ever found under isn't looked under again but now
	-- and then.
	local bare = {}
	local low = ask.tall * 0.6
	for j = 0, down - 1 do
		for i = 0, across - 1 do
			local c = j * across + i + 1
			local here = {}
			self.columns[c] = here
			local x, z = ask.x0 + (i + 0.5) * cell, ask.z0 + (j + 0.5) * cell
			local skip
			for layer = 1, 3 do
				local id, _, hy, _, nx, ny, nz = self:cast(x, ask.top, z, 0, -1, 0, ask.top - ask.floor, skip)
				if not id then
					if layer > 1 then
						bare[skip[#skip]] = (bare[skip[#skip]] or 0) + 1
					end
					break
				end
				if layer > 1 then
					bare[skip[#skip]] = 0
				end
				local room = true
				if layer > 1 then
					local above, _, _, _, _, up, _, far = self:cast(x, hy + 0.05, z, 0, 1, 0, ask.tall)
					-- A face that looks up from below was met from inside.
					room = above == nil or (up < 0.01 and far > low)
				end
				if room and ny >= ask.slope then
					local n = #self.x + 1
					self.x[n], self.y[n], self.z[n] = x, hy, z
					self.nx[n], self.ny[n], self.nz[n] = nx, ny, nz
					self.over[n], self.column[n] = id, c
					table.insert(here, n)
				end
				if (bare[id] or 0) > 3 and c % 7 ~= 0 then
					break
				end
				skip = if skip then table.clone(skip) else {}
				table.insert(skip, id)
			end
		end
	end
	self.count = #self.x
end

-- Whether it walks from one foothold to the next: a step, a slope, or
-- stairs between them.
function Map:walks(a, b)
	local ask = self.ask
	local rise = self.y[b] - self.y[a]
	local step = ask.step
	if abs(rise) > step then
		local dx, dz = self.x[b] - self.x[a], self.z[b] - self.z[a]
		-- As far as both their slopes say it rises.
		local slope = -((self.nx[a] / self.ny[a] + self.nx[b] / self.ny[b]) * dx
			+ (self.nz[a] / self.ny[a] + self.nz[b] / self.ny[b]) * dz) / 2
		if self.ny[a] > 0.999 and self.ny[b] > 0.999 then
			-- Two flats: only stairs join them.
			if abs(rise) > sqrt(dx * dx + dz * dz) * 1.1 then
				return false
			end
			local last, top = self.y[a], max(self.y[a], self.y[b]) + step
			for k = 1, 3 do
				local _, _, y = self:cast(self.x[a] + dx * k / 4, top, self.z[a] + dz * k / 4, 0, -1, 0, abs(rise) + step * 3)
				if not y or abs(y - last) > step then
					return false
				end
				last = y
			end
			if abs(self.y[b] - last) > step then
				return false
			end
		elseif abs(rise - slope) > step + abs(rise) * 0.25 then
			return false
		end
	end
	return true
end

-- Joins the footholds it walks between into places. A row of level ones is
-- checked for thin walls with one ray along it.
function Map:places()
	local ask, n = self.ask, self.count
	local knee = ask.step + 0.12 * ask.tall / 1.8
	local parent = {}
	for a = 1, n do
		parent[a] = a
	end
	local function root(a)
		while parent[a] ~= a do
			parent[a] = parent[parent[a]]
			a = parent[a]
		end
		return a
	end
	local joined, blocked = {}, {}
	local function join(a, b)
		joined[a], joined[b] = (joined[a] or 0) + 1, (joined[b] or 0) + 1
		local ra, rb = root(a), root(b)
		if ra ~= rb then
			parent[max(ra, rb)] = min(ra, rb)
		end
	end
	-- One row of footholds each a step from the last: casts along it and
	-- joins every two with nothing between them.
	local function along(row, ux, uz)
		local k = 1
		while k < #row do
			local a = row[k]
			local last = k + 1
			-- As far as it stays level.
			while last < #row and abs(self.y[row[last + 1]] - self.y[a]) < 0.03 and abs(self.y[row[last]] - self.y[a]) < 0.03 do
				last += 1
			end
			local b = row[last]
			local up = max(self.y[a], self.y[b]) + knee
			local fy = if last == k + 1 then self.y[b] + knee else up
			local sy = if last == k + 1 then self.y[a] + knee else up
			local dx, dy, dz = self.x[b] - self.x[a], fy - sy, self.z[b] - self.z[a]
			local long = sqrt(dx * dx + dy * dy + dz * dz)
			local hit, _, _, _, _, _, _, far = self:cast(self.x[a], sy, self.z[a], dx, dy, dz, long)
			local reached = if hit then k + floor(far / long * (last - k) + 1e-3) else last
			for m = k, min(reached, last) - 1 do
				join(row[m], row[m + 1])
			end
			if hit and reached < last then
				table.insert(blocked, { row[reached], row[reached + 1] })
				k = reached + 1
			else
				k = last
			end
		end
	end
	local function lines(count, long, at, ux, uz)
		for one = 0, count - 1 do
			-- Rows on every level, each followed as far as it walks.
			local open = {}
			for k = 0, long do
				local here, next_open = if k < long then self.columns[at(one, k)] else {}, {}
				local taken = {}
				for _, row in open do
					local found
					for _, b in here do
						if not taken[b] and self:walks(row[#row], b) then
							found = b
							break
						end
					end
					if found then
						taken[found] = true
						table.insert(row, found)
						table.insert(next_open, row)
					elseif #row > 1 then
						along(row, ux, uz)
					end
				end
				for _, b in here do
					if not taken[b] then
						table.insert(next_open, { b })
					end
				end
				open = next_open
			end
		end
	end
	lines(self.down, self.across, function(j, i)
		return j * self.across + i + 1
	end, 1, 0)
	lines(self.across, self.down, function(i, j)
		return j * self.across + i + 1
	end, 0, 1)
	self.blocked = blocked

	local places, by = {}, {}
	for a = 1, n do
		local at = root(a)
		local place = by[at]
		if not place then
			place = { id = #places + 1, feet = {}, edge = {}, x = 0, y = 0, z = 0 }
			by[at] = place
			table.insert(places, place)
		end
		self.place[a] = place
		table.insert(place.feet, a)
		place.x += self.x[a]
		place.y += self.y[a]
		place.z += self.z[a]
		if (joined[a] or 0) < 4 then
			table.insert(place.edge, a)
		end
	end
	for _, place in places do
		local count = #place.feet
		place.x, place.y, place.z = place.x / count, place.y / count, place.z / count
		place.area = count * ask.cell * ask.cell
	end
	self.all = places
end

-- How far a jump goes to land `rise` higher, or less than nothing when it
-- can't get that high.
local function over(r, speed, up, rise)
	local far = r.over(speed, up, rise)
	return if far > 0 then far else -1
end

-- The furthest across it gets to land `rise` higher, by any move but a rope
-- or a line, and `false` when it can't get that high at all.
function Map:furthest(rise)
	local t, r = self.t, self.r
	local up = sqrt(2 * t.gravity * t.jump)
	local catch = if t.vault then t.vault_height * 0.95 else 0
	local best = max(over(r, t.run, up, rise), over(r, t.run, up, rise - catch))
	if t.slide then
		best = max(best, over(r, min(t.run * t.slide_boost, t.slide_top), t.slide_jump, rise - catch))
	end
	if t.wall_run and rise <= r.wall_jump_up + catch then
		best = max(best, r.wall_along * 0.9 + r.jump_over * 0.45 + max(0, over(r, t.wall_speed, t.wall_jump, max(0, rise - catch))) * 0.8)
	end
	return if best > 0 then best * 0.95 else false
end

-- The highest it gets by a jump alone, catching the edge if it vaults.
function Map:hop()
	return self.t.jump * 0.95 + (if self.t.vault then self.t.vault_height * 0.95 else 0)
end

-- The least it takes to get from foothold `a` to `b`, by numbers alone:
-- the way, or nil and how much too high it is, how far across, and the most
-- it gets up there.
function Map:takes(a, b)
	local t, r, cell = self.t, self.r, self.ask.cell
	local dx, dz, rise = self.x[b] - self.x[a], self.z[b] - self.z[a], self.y[b] - self.y[a]
	-- Edges are somewhere between two footholds, so half a cell nearer.
	local gap = max(0, sqrt(dx * dx + dz * dz) - cell * 0.5)
	local up = sqrt(2 * t.gravity * t.jump)
	local beside = gap <= cell * 1.05
	if beside and rise < 0 then
		return WALK
	end
	if gap <= over(r, t.run, up, rise) * 0.95 then
		return JUMP
	end
	local catch = if t.vault then t.vault_height * 0.95 else 0
	if t.vault and (beside and rise <= t.jump * 0.95 + catch or gap <= over(r, t.run, up, rise - catch) * 0.95) then
		return VAULT
	end
	if t.slide then
		local fast = min(t.run * t.slide_boost, t.slide_top)
		if gap <= over(r, fast, t.slide_jump, rise) * 0.95 or (t.vault and gap <= over(r, fast, t.slide_jump, rise - catch) * 0.95) then
			return SLIDE
		end
	end
	if t.wall_run then
		if beside and rise <= r.edge_up then
			return WALL
		end
		-- Along a wall and off it: whether there is one is looked at later.
		if gap <= r.wall_along * 0.9 + r.jump_over * 0.45 + max(0, over(r, t.wall_speed, t.wall_jump, max(0, rise - catch))) * 0.8
			and rise <= r.wall_jump_up + catch then
			return WALL
		end
	end
	local most = if beside then max(r.edge_up, r.jump_up) else self:hop()
	return nil, max(0, rise - most), gap, most
end

-- Whether there is a face to climb from foothold `a` up to `b` beside it.
function Map:faced(a, b)
	local x, y, z = self.x[a], self.y[a], self.z[a]
	local dx, dz, rise = self.x[b] - x, self.z[b] - z, self.y[b] - y
	local flat = sqrt(dx * dx + dz * dz)
	if flat < 1e-3 then
		return false
	end
	for _, up in { min(self.t.jump * 0.5, rise * 0.5), max(rise * 0.5, rise - self:hop() * 0.45) } do
		local id, _, _, _, _, ny = self:cast(x, y + up, z, dx, 0, dz, flat + self.ask.cell * 0.5)
		if not id or abs(ny) > 0.3 then
			return false
		end
	end
	return true
end

-- Whether the world leaves the way free that the numbers allow.
function Map:passes(a, b, way)
	local ask, t = self.ask, self.t
	local s = ask.tall / 1.8
	local ax, ay, az = self.x[a], self.y[a], self.z[a]
	local bx, by, bz = self.x[b], self.y[b], self.z[b]
	local mid = ask.tall * 0.5
	local dx, dz = bx - ax, bz - az
	local flat = sqrt(dx * dx + dz * dz)
	if way == WALK then
		return self:clear(ax, ay + mid, az, bx, ay + mid, bz)
	elseif flat <= ask.cell * 1.6 then
		-- Up a face beside it: room above the edge, and a face when it is
		-- higher than it jumps.
		return (way ~= WALL or self:faced(a, b)) and self:clear(ax, max(ay, by) + mid, az, bx, max(ay, by) + mid, bz)
			and self:clear(ax, ay + mid, az, ax, max(ay, by) + mid, az)
	elseif way == WALL then
		if not self:clear(ax, ay + ask.tall, az, bx, max(by, ay) + ask.tall, bz) then
			return false
		end
		-- A wall beside the way, for as long as it is in the air.
		local ux, uz = dx / flat, dz / flat
		local reach, jumps = 1.4 * s, self.r.jump_over * 0.8
		for side = -1, 1, 2 do
			local first, last, held = nil, nil, 0
			for k = 0, 6 do
				local at = flat * (k + 0.5) / 7
				local id, _, _, _, _, ny = self:cast(ax + ux * at, ay + mid * 1.2, az + uz * at, -uz * side, 0, ux * side, reach)
				if id and abs(ny) < 0.25 then
					first, last = first or at, at
					held += 1
				end
			end
			if first and first <= jumps and flat - last <= self.r.wall_jump_over * 0.8 + ask.cell and held >= (last - first) / flat * 7 * 0.8 then
				return true
			end
		end
		return false
	end
	-- Over the top of the jump and down again.
	local top = max(ay, by) + t.jump * 0.6 + mid
	return self:clear(ax, ay + mid, az, ax + dx * 0.45, top, az + dz * 0.45)
		and self:clear(ax + dx * 0.45, top, az + dz * 0.45, bx, by + mid, bz)
end

-- The foothold nearest a point, no further below or above it than `most`.
function Map:nearest(x, y, z, most)
	local best, near
	for a = 1, self.count do
		local dx, dy, dz = self.x[a] - x, self.y[a] - y, self.z[a] - z
		local d = dx * dx + dz * dz + 4 * dy * dy
		if abs(dy) <= most and (not near or d < near) then
			best, near = a, d
		end
	end
	return best
end

-- A line or a rope's ways from place to place, each `{from, to, a, b}`.
function Map:carried()
	local ask, t = self.ask, self.t
	local s, out = ask.tall / 1.8, {}
	local far = 30 * s
	local function add(way, from, to, thing)
		if self.place[from] ~= self.place[to] then
			table.insert(out, { way = way, a = from, b = to, thing = thing })
		end
	end
	for _, line in ask.lines or {} do
		local on = if line.kind == "rail" then t.rail else t.zipline
		if on then
			local ax, ay, az, bx, by, bz = line.ax, line.ay, line.az, line.bx, line.by, line.bz
			local dx, dy, dz = bx - ax, by - ay, bz - az
			local long = max(1e-3, sqrt(dx * dx + dy * dy + dz * dz))
			local rail = line.kind == "rail"
			local up = if rail then t.jump + t.rail_reach else t.jump + ask.tall * 1.05 + t.zipline_reach * 0.8
			local side = if rail then t.rail_reach + self.r.jump_over * 0.5 else t.zipline_reach + self.r.jump_over * 0.5
			-- The first place along it that each place gets on at, and the
			-- last that it gets off at.
			local on_at, off_at = {}, {}
			for a = 1, self.count do
				local place = self.place[a].id
				local x, y, z = self.x[a], self.y[a], self.z[a]
				local k = max(0, min(1, ((x - ax) * dx + (z - az) * dz) / max(1e-6, dx * dx + dz * dz)))
				local px, py, pz = ax + dx * k, ay + dy * k, az + dz * k
				local apart = sqrt((px - x) ^ 2 + (pz - z) ^ 2)
				local rise = py - y
				if apart <= side and rise > -t.jump and rise <= up then
					local seen = on_at[place]
					if not seen or (if dy <= 0 then k < seen.k else k > seen.k) then
						on_at[place] = { k = k, a = a }
					end
				end
				if apart <= side + 1.5 * s and rise >= -t.jump * 0.8 and rise <= far then
					local seen = off_at[place]
					local tidy = apart + max(0, rise - 3 * s) * 2
					if not seen or tidy < seen.tidy then
						off_at[place] = { k = k, a = a, tidy = tidy }
					end
				end
			end
			for place = 1, #self.all do
				local got = on_at[place]
				for to = 1, if got then #self.all else 0 do
					local off = off_at[to]
					local ahead = if off then (off.k - got.k) * long else 0
					if place ~= to and (ahead > 1 or (ahead < -1 and not line.one_way and (rail or dy * dy < 0.04 * long * long))) then
						add(LINE, got.a, off.a, line.id)
					end
				end
			end
		end
	end
	if t.grapple then
		local reach, eye = t.grapple_reach, ask.tall * 0.85
		local swings = t.grapple_way == "swing"
		for _, hook in ask.hooks or {} do
			-- The nearest footholds of each place it throws from, one from each
			-- side of the point, and where it comes down.
			local from, to = {}, {}
			for a = 1, self.count do
				local place = self.place[a].id
				local dx, dy, dz = hook.x - self.x[a], hook.y - self.y[a] - eye, hook.z - self.z[a]
				local d = sqrt(dx * dx + dy * dy + dz * dz)
				if d <= reach and dy > -1 then
					local side = (if dx > 0 then 1 else 0) + (if dz > 0 then 2 else 0) + (if abs(dx) > abs(dz) then 4 else 0)
						+ (if dx * dx + dz * dz > dy * dy then 8 else 0)
					from[place] = from[place] or {}
					local seen = from[place][side]
					if not seen or d < seen.d then
						from[place][side] = { a = a, d = d }
					end
				end
				local apart = sqrt(dx * dx + dz * dz)
				local near = if swings then min(reach, 12 * s) else 3.2 * s
				if apart <= near and dy > -1.5 * s and dy < far and (not to[place] or apart < to[place].d) then
					to[place] = { a = a, d = apart }
				end
			end
			for place = 1, #self.all do
				local throws = {}
				for side = 0, if from[place] then 15 else -1 do
					table.insert(throws, from[place][side])
				end
				table.sort(throws, function(one, other)
					return if one.d ~= other.d then one.d < other.d else one.a < other.a
				end)
				for _, one in throws do
					local a = one.a
					if self:clear(self.x[a], self.y[a] + eye, self.z[a], hook.x, hook.y, hook.z, { hook.id }) then
						for other = 1, #self.all do
							if to[other] and other ~= place then
								add(ROPE, a, to[other].a, hook.id)
							end
						end
						break
					end
				end
			end
		end
	end
	return out
end

-- Goes from the start to every place it can, the easiest way first.
function Map:ways()
	local ask, t = self.ask, self.t
	local start = ask.start and self:nearest(ask.start[1], ask.start[2], ask.start[3], 3 * ask.tall)
	self.start = start
	if not start then
		return
	end
	-- What the numbers allow between each two places: the nearest few pairs
	-- of footholds for each way.
	local KEEP = 6
	local pairs_of, short = {}, {}
	self.short = short
	local rope = t.grapple and t.grapple_to ~= "points"
	local far = max(self.r.jump_over, self.r.slide_jump_over, self.r.wall_along + self.r.jump_over + self.r.wall_jump_over) * 1.6 + ask.cell
	local edges = {}
	for _, place in self.all do
		for _, a in place.edge do
			table.insert(edges, a)
		end
	end
	local function note(a, b)
		local way, high, gap, most = self:takes(a, b)
		local from, to = self.place[a], self.place[b]
		local key = from.id * 4096 + to.id
		if way then
			local list = pairs_of[key]
			if not list then
				list = { from = from, to = to }
				pairs_of[key] = list
			end
			local ways = list[way]
			if not ways then
				ways = {}
				list[way] = ways
			end
			local d = (self.x[a] - self.x[b]) ^ 2 + (self.z[a] - self.z[b]) ^ 2
			gap = max(0, sqrt(d) - ask.cell * 0.5)
			-- One from each foothold it leaves from, the nearest first, and
			-- of those as near the middle of what it lands on.
			d += 0.01 * (abs(self.x[b] - to.x) + abs(self.z[b] - to.z) + abs(self.x[a] - from.x) * 0.1 + abs(self.z[a] - from.z) * 0.1)
			local at = #ways + 1
			for k, one in ways do
				if one.a == a then
					if d >= one.d then
						return
					end
					table.remove(ways, k)
					at = #ways + 1
					break
				end
			end
			while at > 1 and ways[at - 1].d > d do
				at -= 1
			end
			local keep = if way == WALL then KEEP * 2 else KEEP
			if at <= keep then
				table.insert(ways, at, { a = a, b = b, d = d })
				ways[keep + 1] = nil
			end
			if way ~= WALL or gap > ask.cell * 1.05 then
				return
			end
			-- Only a face to climb gets it up there: without one it is short.
			most = self:hop()
			high = max(0, self.y[b] - self.y[a] - most)
		end
		local seen = short[key]
		local by = high * 2 + max(0, gap - self.r.jump_over)
		if not seen or by < seen.by then
			short[key] = { a = a, b = b, high = high, gap = gap, most = most, by = by, from = from, to = to }
		end
	end
	for i = 1, #edges do
		local a = edges[i]
		local place, x, z = self.place[a], self.x[a], self.z[a]
		for j = i + 1, #edges do
			local b = edges[j]
			if self.place[b] ~= place and abs(self.x[b] - x) < far and abs(self.z[b] - z) < far then
				note(a, b)
				note(b, a)
			end
		end
	end
	local out_of = {}
	for _, list in pairs_of do
		out_of[list.from.id] = out_of[list.from.id] or {}
		table.insert(out_of[list.from.id], list)
	end
	for _, list in out_of do
		table.sort(list, function(one, other)
			return one.to.id < other.to.id
		end)
	end
	local rides = {}
	for _, one in self:carried() do
		local from = self.place[one.a].id
		rides[from] = rides[from] or {}
		table.insert(rides[from], one)
	end

	local first = self.place[start]
	first.way = WALK
	local reached = { first }
	-- Whether one place leads to another by `way`, and from which foothold.
	local tried = {}
	local function lead(list, way)
		local key = (list.from.id * 4096 + list.to.id) * 8 + way
		if tried[key] ~= nil then
			return tried[key]
		end
		local found = false
		for _, one in list[way] or {} do
			if self.rays > ask.rays then
				break
			end
			if self:passes(one.a, one.b, way) then
				found = one
				break
			end
		end
		tried[key] = found
		return found
	end
	for way = 1, ROPE do
		local i = 1
		while i <= #reached do
			local place = reached[i]
			i += 1
			for _, list in out_of[place.id] or {} do
				if not list.to.way then
					for least = 1, min(way, WALL) do
						local by = lead(list, least)
						if by then
							list.to.way, list.to.by, list.to.last = way, by, least
							table.insert(reached, list.to)
							break
						end
					end
				end
			end
			if way >= LINE then
				for _, one in rides[place.id] or {} do
					local to = self.place[one.b]
					if one.way <= way and not to.way then
						to.way, to.by, to.last = way, one, one.way
						table.insert(reached, to)
					end
				end
			end
		end
		if way == ROPE and rope then
			self:throws(reached, edges)
		end
	end
	self.reached = reached
end

-- A rope that holds on to anything: from each place to the edges of the
-- ones left, nearest first, while there is a clear throw.
function Map:throws(reached, edges)
	local ask, t = self.ask, self.t
	local eye, reach = ask.tall * 0.85, t.grapple_reach
	local i = 1
	while i <= #reached do
		local place = reached[i]
		i += 1
		local best, order = {}, {}
		for _, a in place.edge do
			local x, y, z = self.x[a], self.y[a] + eye, self.z[a]
			for _, b in edges do
				local to = self.place[b]
				if not to.way then
					local d = sqrt((self.x[b] - x) ^ 2 + (self.y[b] - y) ^ 2 + (self.z[b] - z) ^ 2)
					if d <= reach * 0.97 then
						local list = best[to.id]
						if not list then
							list = {}
							best[to.id] = list
							table.insert(order, to)
						end
						local at = #list + 1
						while at > 1 and list[at - 1].d > d do
							at -= 1
						end
						if at <= 5 then
							table.insert(list, at, { a = a, b = b, d = d })
							list[6] = nil
						end
					end
				end
			end
		end
		table.sort(order, function(one, other)
			return one.id < other.id
		end)
		for _, to in order do
			for _, one in best[to.id] do
				if self.rays > ask.rays then
					return
				end
				-- It must see the top of the edge it pulls itself over.
				if not to.way and self:clear(self.x[one.a], self.y[one.a] + eye, self.z[one.a], self.x[one.b], self.y[one.b] + 0.15 * ask.tall, self.z[one.b]) then
					to.way, to.by, to.last = ROPE, one, ROPE
					table.insert(reached, to)
				end
			end
		end
	end
end

-- The places left, each with where it comes nearest and what is missing.
function Map:misses()
	local out, ask = {}, self.ask
	self.missed = out
	if not self.start then
		return
	end
	local least = max(1.5 * (ask.tall / 1.8) ^ 2, 2 * ask.cell * ask.cell)
	for _, place in self.all do
		if not place.way and place.area >= least then
			local best
			for _, near in self.short do
				if near.to == place and near.from.way
					and (not best or near.by < best.by or near.by == best.by and near.from.id < best.from.id) then
					best = near
				end
			end
			table.insert(out, {
				place = place,
				near = best,
				-- Left with something in its way rather than out of its numbers.
				shut = best == nil,
			})
		end
	end
	table.sort(out, function(one, other)
		local a, b = if one.near then one.near.by else 1e9, if other.near then other.near.by else 1e9
		if a ~= b then
			return a < b
		end
		return one.place.id < other.place.id
	end)
end

-- Outlines of the cells `of(column)` picks, as loops of corners counted in
-- cells: the ground on a loop's left is in it, so a hole goes the other way
-- round. Only its corners are listed.
function Map:outline(of)
	local across, down = self.across, self.down
	local function on(i, j)
		return i >= 0 and j >= 0 and i < across and j < down and of(j * across + i + 1)
	end
	-- Every side between a cell that is in and one that isn't, by where it
	-- starts.
	local wide = across + 1
	local starts, count = {}, 0
	local function side(ax, az, bx, bz)
		local key = az * wide + ax
		starts[key] = starts[key] or {}
		table.insert(starts[key], { ax, az, bx, bz })
		count += 1
	end
	for j = 0, down - 1 do
		for i = 0, across - 1 do
			if on(i, j) then
				if not on(i, j - 1) then
					side(i, j, i + 1, j)
				end
				if not on(i + 1, j) then
					side(i + 1, j, i + 1, j + 1)
				end
				if not on(i, j + 1) then
					side(i + 1, j + 1, i, j + 1)
				end
				if not on(i - 1, j) then
					side(i, j + 1, i, j)
				end
			end
		end
	end
	local loops = {}
	for key = 0, wide * (down + 1) - 1 do
		while starts[key] and #starts[key] > 0 do
			local loop, one = {}, table.remove(starts[key])
			local fx, fz, dx, dz = one[1], one[2], 0, 0
			while one do
				local ux, uz = one[3] - one[1], one[4] - one[2]
				if ux ~= dx or uz ~= dz then
					table.insert(loop, { one[1], one[2] })
					dx, dz = ux, uz
				end
				if one[3] == fx and one[4] == fz then
					break
				end
				local list = starts[one[4] * wide + one[3]] or {}
				-- Where two loops touch at a corner, keeps to its own cell.
				local pick = 1
				for k, other in list do
					if (other[3] - other[1]) == -uz and (other[4] - other[2]) == ux then
						pick = k
					end
				end
				one = table.remove(list, pick)
			end
			if #loop > 2 then
				table.insert(loops, loop)
			end
		end
	end
	return loops
end

-- The cells `of(column)` picks as as few level rectangles as a simple walk
-- finds: each is `{ i, j, across, down, y }`, on footholds no more than
-- `slack` apart.
function Map:plates(foot, slack)
	local taken, out = {}, {}
	local function fits(c, y, place)
		local a = foot(c)
		return a and not taken[c] and abs(self.y[a] - y) <= slack and self.place[a] == place
	end
	for j = 0, self.down - 1 do
		for i = 0, self.across - 1 do
			local c = j * self.across + i + 1
			local a = not taken[c] and foot(c)
			if a then
				local y, place = self.y[a], self.place[a]
				local wide, long = 1, 1
				while i + wide < self.across and fits(c + wide, y, place) do
					wide += 1
				end
				while j + long < self.down do
					local all = true
					for k = 0, wide - 1 do
						if not fits(c + long * self.across + k, y, place) then
							all = false
							break
						end
					end
					if not all then
						break
					end
					long += 1
				end
				local top = y
				for m = 0, long - 1 do
					for k = 0, wide - 1 do
						local at = c + m * self.across + k
						taken[at] = true
						top = max(top, self.y[foot(at)])
					end
				end
				table.insert(out, { i = i, j = j, across = wide, down = long, y = top, place = place })
			end
		end
	end
	return out
end

return Reach
