-- A flat game's mine: which of its cells are there, which have been seen, and
-- what each is made of.
local Digs = require(game.ReplicatedStorage["cashel-diggable_worlds-digs"])
local DEPOSIT, FLAT = Digs.KEPT.deposit, Digs.KEPT.flat

local Core, KEEP, setting = Digs.Core, Digs.KEEP, Digs.setting
local KNOWN, read_on, reading, join = Digs.KNOWN, Digs.read_on, Digs.reading, Digs.join

local Mines = {}

-- A mine remembers which of its cells have been seen, a mark for each. A
-- patch of 24 by 16 cells is one kept text of 64 letters, six cells to a
-- letter, so a shaft a mile deep still fits in what a game may keep.
local PATCH_WIDE, PATCH_DEEP = 24, 16
local NONE_SEEN = string.rep("0", PATCH_WIDE // 6 * PATCH_DEEP)

local function mine_name(self)
	return `{KEEP}mine.{self}`
end

-- Marks a cell as seen, and says whether it was new.
local function see_cell(self, column, row)
	local name, patch = mine_name(self), `{column // PATCH_WIDE}.{row // PATCH_DEEP}`
	local key = `{name}.{patch}`
	local seen = game.kept(key)
	if seen == nil then
		seen = NONE_SEEN
		game.keep(`{name}.patches`, `{game.kept(`{name}.patches`) or ""}{patch};`)
	end
	local across = column % PATCH_WIDE
	local at = row % PATCH_DEEP * (PATCH_WIDE // 6) + across // 6 + 1
	local six, mark = string.byte(seen, at) - 48, bit32.lshift(1, across % 6)
	if bit32.band(six, mark) ~= 0 then
		return false
	end
	game.keep(key, string.sub(seen, 1, at - 1) .. string.char(48 + six + mark) .. string.sub(seen, at + 1))
	return true
end

-- The most patches a mine forgets in one tick.
local PATCHES_A_TICK = 100

-- Forgets every cell one saw, as a mine that starts over does when its
-- scene is played again. Says whether that took all of this tick.
local function forget_cells(self)
	local name = mine_name(self)
	local patches = game.kept(`{name}.patches`)
	if patches == nil then
		return false
	end
	local at = 1
	for _ = 1, PATCHES_A_TICK do
		local stop = string.find(patches, ";", at, true)
		if stop == nil then
			break
		end
		game.keep(`{name}.{string.sub(patches, at, stop - 1)}`, nil)
		at = stop + 1
	end
	game.keep(`{name}.patches`, if at <= #patches then string.sub(patches, at) else nil)
	game.keep(`{name}.got`, nil)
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
		return reading(self, "layers"), reading(self, "veins")
	end
	return nil
end

-- The most cells a mine looks at in one tick, and the most veins it looks
-- for: a wide one is laid over a few ticks, breaking into a big cave never
-- holds the game up, and with many veins a cell takes a tick for each few.
local CELLS_A_TICK, VEINS_A_TICK = 3, 5

-- The cells still to show, `column row;` for each.
local function waiting_cells(self)
	return game.kept(`{mine_name(self)}.next`) or ""
end

local function keep_waiting(self, cells)
	game.keep(`{mine_name(self)}.next`, if cells ~= "" then cells else nil)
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
	local got = `{mine_name(self)}.got`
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
		game.set(copy, DEPOSIT.mine, self)
		game.set(copy, DEPOSIT.column, column)
		game.set(copy, DEPOSIT.row, row)
		if wall then
			game.set(copy, DEPOSIT.wall, true)
			game.set_colour(copy, 0.16, 0.16, 0.18)
		else
			game.set(copy, DEPOSIT.ground, Core.number_of(ground))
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
function Mines.tick(self)
	if setting(self, "flat_mine", "cell") == nil then
		return
	end
	if game.get(self, FLAT.laid) ~= true then
		if forget_cells(self) then
			return
		end
		game.set(self, FLAT.laid, true)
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
function Mines.opened(self, cell)
	local at = string.split(cell, " ")
	keep_waiting(self, round_cell(self, tonumber(at[1]), tonumber(at[2])) .. waiting_cells(self))
end

return Mines
