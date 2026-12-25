-- Real up close (cashel.living-crowds): the people of a crowd are drawn,
-- not objects, so thousands of them cost little. This swaps the few a
-- player is beside for real characters, in the place and with the turn,
-- size and clothes they had, and swaps them back when the player leaves.
--
-- The work is spread out, so it fits a game with many players too. Every
-- `every` ticks it looks after a few of those who are real already, and in
-- between it looks round one player at a time for somebody new.

local Players = game:GetService("Players")

-- How many of those who are real it looks after at each look.
local TENDS = 8
-- How many of those the game took out of play it remembers.
local MOST_GONE = 256

-- Long lists are remembered as text, two characters for each number, and
-- used as queues: a few numbers are taken off the front at each look, and
-- those still wanted go on the end. Keeping them as tables and reading them
-- all every time would cost many times as much.
local HALF = 65536
-- The first of the characters it uses, past those no text may hold.
local FIRST = 0xE000

local function packed(numbers)
	local characters = {}
	for i, number in ipairs(numbers) do
		characters[i * 2 - 1] = FIRST + number // HALF
		characters[i * 2] = FIRST + number % HALF
	end
	return utf8.char(table.unpack(characters))
end

-- The first `many` numbers of a remembered list, and the rest of it.
local function front(text, many)
	local cut = utf8.offset(text, many * 2 + 1) or #text + 1
	local numbers = {}
	if cut > 1 then
		local characters = { utf8.codepoint(text, 1, cut - 1) }
		for i = 1, #characters, 2 do
			table.insert(numbers, (characters[i] - FIRST) * HALF + characters[i + 1] - FIRST)
		end
	end
	return numbers, string.sub(text, cut)
end

local function count(text)
	return utf8.len(text) // 2
end

-- Every player's body.
local function bodies()
	local found = {}
	for _, player in Players:GetPlayers() do
		table.insert(found, player.Character)
	end
	return found
end

local function nearest(places, x, y, z)
	local best = math.huge
	for _, at in ipairs(places) do
		best = math.min(best, (at[1] - x) ^ 2 + (at[2] - y) ^ 2 + (at[3] - z) ^ 2)
	end
	return math.sqrt(best)
end

-- A copy has a handle that lasts from the tick after it is made: it is the
-- newest of its kind beside where it was put. 0 when the game has taken it
-- away again already.
local function made_as(new)
	local all = game.find_all(new.kind)
	for i = #all, 1, -1 do
		local x, y, z = game.position_xyz(all[i])
		if (x - new.x) ^ 2 + (y - new.y) ^ 2 + (z - new.z) ^ 2 < 1.5 ^ 2 then
			return all[i]
		end
	end
	return 0
end

-- Sends back whoever every player has left behind, of the first few in
-- `real`, which holds a person and then the object that stands in for them,
-- over and over. Gives `real` as it is afterwards.
local function look_after(self, key, real)
	local places = {}
	for _, body in ipairs(bodies()) do
		table.insert(places, { game.position_xyz(body) })
	end
	game.keep(key .. " players", #places)
	local leaves = math.max(game.setting(self, "leaves"), game.setting(self, "reach") + 1)
	local some, rest = front(real, TENDS * 2)
	local staying, lost = {}, {}
	for i = 1, #some, 2 do
		local person, object = some[i], some[i + 1]
		if object == 0 or not game.exists(object) then
			table.insert(lost, person)
		else
			local x, y, z = game.position_xyz(object)
			if nearest(places, x, y, z) > leaves then
				game.despawn(object)
				game.crowd_hide(self, person, true)
			else
				table.insert(staying, person)
				table.insert(staying, object)
				-- A world saved to be opened another day forgets who is
				-- hidden, so it is said again: twice changes nothing.
				game.crowd_hide(self, person)
			end
		end
	end

	-- Those the game took out of play don't come back, nor do the last of
	-- them when a saved world is opened again.
	local gone = game.kept(key .. " gone") or ""
	if gone ~= "" or #lost > 0 then
		local again, others = front(gone, TENDS)
		for _, person in ipairs(again) do
			game.crowd_hide(self, person)
		end
		gone = others .. packed(again) .. packed(lost)
		_, gone = front(gone, math.max(0, count(gone) - MOST_GONE))
		game.keep(key .. " gone", gone)
	end
	return rest .. packed(staying)
end

-- What a list such as "baker 0.9, guard 1" says of `kind`, word by word,
-- if anything.
local function said_of(list, kind)
	for entry in string.gmatch(list, "[^,]+") do
		local words = string.split(string.match(entry, "^%s*(.-)%s*$"), " ")
		if words[1] == kind then
			return table.unpack(words, 2)
		end
	end
	return nil
end

-- The animation a copy of `kind` stands in turned `turn` degrees from
-- looking right, when a flat game's template has one drawn for that way.
local function stands(ways, kind, turn)
	local which = (turn + 45) // 90 % 4 + 1
	local name = (select(which, said_of(ways, kind)))
	return if name ~= "-" then name else nil
end

-- Makes whoever is nearest a player real, and gives what was made.
local function swap(self, body)
	local at_x, at_y, at_z = game.position_xyz(body)
	local crowd, person, x, y, z = game.crowd_near(at_x, at_y, at_z, game.setting(self, "reach"), self)
	if not crowd then
		return nil
	end
	local _, _, _, turn, _, kind, _, red, green, blue = game.crowd_person(self, person)
	if not turn then
		return nil
	end
	local becomes = game.setting(self, "becomes")
	local half = math.rad(turn) / 2
	local made = if becomes ~= "" then becomes else kind
	local own = if becomes == "" then tonumber((said_of(game.setting(self, "lifts"), kind))) else nil
	y += own or game.setting(self, "lift")
	local copy = game.spawn_xyz(made, x, y, z, 0, math.sin(half), 0, math.cos(half))
	if red and becomes == "" then
		game.set_copy_colour(copy, red, green, blue)
	end
	game.crowd_hide(self, person)
	return { person = person, kind = made, x = x, y = y, z = z, plays = stands(game.setting(self, "ways"), made, turn) }
end

function on_tick(self, dt)
	local key = "real " .. self
	local every = game.setting(self, "every")
	local turn = (game.tick() + self) % every
	if turn % 2 == 1 then
		-- One player at a time, in turn when there are more than looks.
		if turn // 2 >= (game.kept(key .. " players") or 1) then
			return
		end
		if count(game.kept(key) or "") // 2 >= game.setting(self, "most") then
			return
		end
		local round = bodies()
		if #round > 0 then
			local looks = (game.tick() + self) // every
			local made = swap(self, round[(looks * (every // 2) + turn // 2) % #round + 1])
			if made then
				game.keep(key .. " new", made)
			end
		end
		return
	end

	local new = game.kept(key .. " new")
	if turn > 0 and not new then
		return
	end
	local real = game.kept(key) or ""
	if new then
		local copy = made_as(new)
		if copy ~= 0 and new.plays then
			game.play_animation(copy, new.plays)
		end
		real ..= packed({ new.person, copy })
		game.keep(key .. " new", nil)
	end
	if turn == 0 then
		real = look_after(self, key, real)
	end
	game.keep(key, real)
end
