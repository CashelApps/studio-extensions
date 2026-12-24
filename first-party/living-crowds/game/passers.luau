-- Real up close (cashel.living-crowds): the people of a crowd are drawn,
-- not objects, so thousands of them cost little. This swaps the few a
-- player is beside for real characters, in the place and with the turn,
-- size and clothes they had, and swaps them back when the player leaves.

local Players = game:GetService("Players")

-- Where every player's body is.
local function players()
	local places = {}
	for _, player in Players:GetPlayers() do
		local body = player.Character
		if body then
			local x, y, z = game.position_xyz(body)
			table.insert(places, { x, y, z })
		end
	end
	return places
end

local function nearest(places, x, y, z)
	local best = math.huge
	for _, at in ipairs(places) do
		best = math.min(best, (at[1] - x) ^ 2 + (at[2] - y) ^ 2 + (at[3] - z) ^ 2)
	end
	return math.sqrt(best)
end

function on_tick(self, dt)
	local key = "real " .. self
	local real = game.kept(key) or {}
	local look = (game.tick() + self) % game.setting(self, "every") == 0
	local changed = false

	-- A copy comes into play a tick after it is made, and only then has a
	-- handle that lasts.
	for _, one in ipairs(real) do
		if one.at then
			local best = 1.5
			for _, found in ipairs(game.find_all(one.kind)) do
				local taken = false
				for _, other in ipairs(real) do
					taken = taken or other.object == found
				end
				local x, y, z = game.position_xyz(found)
				local away = math.sqrt((x - one.at[1]) ^ 2 + (y - one.at[2]) ^ 2 + (z - one.at[3]) ^ 2)
				if not taken and away < best then
					one.object, best = found, away
				end
			end
			one.at = nil
			changed = true
		end
	end
	if not look then
		if changed then
			game.keep(key, real)
		end
		return
	end

	-- Those the game took out of play don't come back, nor do the last of
	-- them when a saved world is opened again.
	local gone = game.kept("gone " .. self) or {}
	local places = players()
	local leaves = math.max(game.setting(self, "leaves"), game.setting(self, "reach") + 1)
	local staying = {}
	for _, one in ipairs(real) do
		if one.object == nil or not game.exists(one.object) then
			table.insert(gone, one.person)
			if #gone > 64 then
				table.remove(gone, 1)
			end
			game.keep("gone " .. self, gone)
			changed = true
		else
			local x, y, z = game.position_xyz(one.object)
			if nearest(places, x, y, z) > leaves then
				game.despawn(one.object)
				game.crowd_hide(self, one.person, true)
				changed = true
			else
				table.insert(staying, one)
			end
		end
	end

	-- A world saved to be opened another day forgets who is hidden, so it
	-- is said again: saying it twice changes nothing.
	for _, one in ipairs(staying) do
		game.crowd_hide(self, one.person)
	end
	for _, person in ipairs(gone) do
		game.crowd_hide(self, person)
	end

	local most, reach = game.setting(self, "most"), game.setting(self, "reach")
	local becomes, lift = game.setting(self, "becomes"), game.setting(self, "lift")
	-- One for each player at each look: two asked for at one place in one
	-- call would find the same person.
	local swapped = {}
	for _, at in ipairs(places) do
		if #staying >= most then
			break
		end
		local crowd, person, x, y, z = game.crowd_near(at[1], at[2], at[3], reach, self)
		if crowd and not swapped[person] then
			local _, _, _, turn, _, kind, size, red, green, blue = game.crowd_person(self, person)
			if turn then
				local half = math.rad(turn) / 2
				local made = if becomes ~= "" then becomes else kind
				local copy = game.spawn_xyz(made, x, y + lift, z, 0, math.sin(half), 0, math.cos(half))
				if red and becomes == "" then
					game.set_copy_colour(copy, red, green, blue)
				end
				game.crowd_hide(self, person)
				swapped[person] = true
				table.insert(staying, { person = person, kind = made, at = { x, y + lift, z } })
				changed = true
			end
		end
	end
	if changed then
		game.keep(key, staying)
	end
end
