-- Quest (Dialogue and Quest Kit): hands out the quest its mission holds.
-- One holder runs one player's quest at a time, so while it is taken a
-- copy of it is made for the next player who takes the same quest, and
-- leaves again once that player is done. A quest played together takes
-- everyone who may take it at once, and whoever comes later joins them.
--
-- A talk or any script gives a player the quest by raising the event
-- `quest_take` at this object, with the player as its data (or raised
-- from the player's own script). What a player carries says how it stands:
-- `quests.<quest>` is 0 before they take it, 1 to 99 while they are on it,
-- 100 and up once done and 200 and up once failed.

local WAITING = 0
local RUNNING = 1
local DONE = 100
local FAILED = 200
local MOST_CREW = 8

-- How often it looks for a player to give the quest to by itself.
local LOOKS = 10

local COMPARE = {
	["="] = function(a, b)
		return a == b
	end,
	[">="] = function(a, b)
		return a >= b
	end,
	["<="] = function(a, b)
		return a <= b
	end,
}

-- Whether one test, such as `standing.mara >= 10`, is so for `player`.
local function passes(player, test: string): boolean
	local path, op, value = string.match(test, "^%s*(%S+)%s+([<>=]+)%s+(%S+)%s*$")
	local compare = COMPARE[op or ""]
	local wanted = tonumber(value or "")
	if not compare or not wanted then
		return false
	end
	local parts = string.split(path, ".")
	local now: any = nil
	if #parts == 2 and parts[1] == "pack" then
		now = game.pack_count(player, parts[2])
	else
		local object = player
		if #parts == 3 then
			local ok, found = pcall(game.find, table.remove(parts, 1))
			object = ok and found or nil
		end
		if not object or not game.has(object, parts[1]) then
			return false
		end
		now = game.get(object, parts[1] .. "." .. parts[2])
	end
	if type(now) == "boolean" then
		now = if now then 1 else 0
	end
	return type(now) == "number" and compare(now, wanted)
end

-- Whether `player` may take the quest now.
local function may_take(self, quest: string, player): boolean
	if not game.exists(player) or not game.player(player) or not game.has(player, "quests") then
		return false
	end
	local stands = game.get(player, "quests." .. quest)
	if stands > 0 then
		local again = game.setting(self, "again")
		if stands < DONE or again == "never" or (again == "after_fail" and stands < FAILED) then
			return false
		end
	end
	for _, test in string.split(game.setting(self, "needs"), ";") do
		if string.find(test, "%S") and not passes(player, test) then
			return false
		end
	end
	return true
end

local function is_free(holder): boolean
	return game.get(holder, "mission.status") == WAITING and game.get(holder, "mission.crew_1") == 0
end

-- Puts `player` with those already on the quest at `holder`, where they
-- are in it and with what they found out so far. False when there is
-- nobody to join, or no room.
local function join(holder, quest: string, player): boolean
	local status = game.get(holder, "mission.status")
	local first = game.get(holder, "mission.crew_1") - 1
	if status ~= WAITING and status ~= RUNNING or first < 0 or not game.exists(first) then
		return false
	end
	for n = 2, MOST_CREW do
		if game.get(holder, "mission.crew_" .. n) == 0 then
			game.set(holder, "mission.crew_" .. n, player + 1)
			for _, kept in { "quests.", "quest_log." } do
				local path = kept .. quest
				local has = game.has(first, string.sub(kept, 1, -2)) and game.has(player, string.sub(kept, 1, -2))
				local ok, so = pcall(game.get, first, path)
				if has and ok and so then
					game.set(player, path, so)
				end
			end
			return true
		end
	end
	return false
end

-- Gives the quest to `player`: this holder's, or a copy's while this one
-- is taken. Together, everyone who may take it goes with them, and one who
-- comes later joins the others in it.
local function give(self, quest: string, player)
	local crew = { player }
	if game.setting(self, "together") then
		local kind = game.kind(self)
		for _, holder in game.objects("quest_holder") do
			if game.kind(holder) == kind and join(holder, quest, player) then
				return
			end
		end
		for _, other in game.objects("quests") do
			if other ~= player and #crew < MOST_CREW and may_take(self, quest, other) then
				table.insert(crew, other)
			end
		end
	end
	if is_free(self) then
		for n, one in crew do
			game.set(self, "mission.crew_" .. n, one + 1)
		end
		return
	end
	local x, y, z = game.position_xyz(self)
	local copy = game.spawn_xyz(game.kind(self), x, y, z)
	game.set_copy(copy, "quest_holder.copy", true)
	for n, one in crew do
		game.set_copy(copy, "mission.crew_" .. n, one + 1)
	end
end

function on_event(self, name, source, note)
	if name ~= "quest_take" or game.get(self, "quest_holder.copy") then
		return
	end
	local quest = game.setting(self, "quest")
	if quest == "" then
		return
	end
	local player: any = game.event_data()
	if type(player) ~= "number" then
		player = source
	end
	if player and may_take(self, quest, player) then
		give(self, quest, player)
	end
end

function on_tick(self, dt)
	if game.get(self, "quest_holder.copy") then
		-- Its player is done, and it waits for nobody.
		if is_free(self) then
			game.despawn(self)
		end
		return
	end
	local starts = game.setting(self, "starts")
	if starts == "asked" or game.tick() % LOOKS ~= 0 then
		return
	end
	local quest = game.setting(self, "quest")
	if quest == "" then
		return
	end
	local at = nil
	if starts == "near" then
		local near = game.setting(self, "near")
		at = if near == "" then self else game.find(near)
		if not at then
			return
		end
	end
	for _, player in game.objects("quests") do
		if at then
			local x, y, z = game.position_xyz(at)
			local px, py, pz = game.position_xyz(player)
			local reach = game.setting(self, "reach")
			if (px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2 > reach * reach then
				continue
			end
		end
		if may_take(self, quest, player) then
			give(self, quest, player)
			-- One a look: the next player's copy is made at the next.
			return
		end
	end
end
