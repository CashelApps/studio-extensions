-- Crowd cue (cashel.living-crowds): tells a living crowd that something
-- happened, when an event is raised, a player or a ball comes near, an
-- hour strikes or a beat falls. The crowd's own rules do the rest: who answers, how
-- long for, and walking back to where they were.

local Players = game:GetService("Players")

-- How often it looks for players and at the clock, in ticks.
local LOOKS = 10

local function set(self, key)
	return game.setting(self, key)
end

local function tell(self)
	local last = game.kept("cue at " .. self)
	if last and game.tick() - last < game.ticks(set(self, "rest")) then
		return
	end
	game.keep("cue at " .. self, game.tick())
	local crowd
	local named = set(self, "crowd")
	if named ~= "" then
		crowd = game.find(named)
		if crowd == nil then
			return -- its crowd isn't in this scene
		end
	end
	local reach, spreads = set(self, "reach"), set(self, "spreads")
	if reach > 0 or spreads > 0 then
		local x, y, z = game.position_xyz(self)
		game.crowd_tell(set(self, "does"), crowd, x, y, z, if reach > 0 then reach else 2000, set(self, "seconds"), spreads)
	else
		game.crowd_tell(set(self, "does"), crowd, nil, nil, nil, nil, set(self, "seconds"))
	end
end

-- Whether what it waits for is within `reach`: the object it names, or
-- any player.
local function somebody_near(self, reach)
	local x, y, z = game.position_xyz(self)
	local who = set(self, "who")
	if who ~= "" then
		local thing = game.find(who)
		if thing == nil then
			return false
		end
		local px, py, pz = game.position_xyz(thing)
		return (px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2 <= reach * reach
	end
	for _, player in Players:GetPlayers() do
		local body = player.Character
		if body then
			local px, py, pz = game.position_xyz(body)
			if (px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2 <= reach * reach then
				return true
			end
		end
	end
	return false
end

function on_event(self, name)
	if set(self, "when") == "event" and name == set(self, "event") then
		tell(self)
	end
end

function on_tick(self, dt)
	local when = set(self, "when")
	if when == "event" or (game.tick() + self) % LOOKS ~= 0 then
		return
	end
	if when == "every" then
		local beat = math.max(1, game.ticks(set(self, "every")))
		if math.floor(game.tick() / beat) ~= math.floor((game.tick() - LOOKS) / beat) and game.tick() >= LOOKS then
			tell(self)
		end
		return
	end
	-- The two that wait for a moment tell once as it comes, not all the
	-- while it lasts.
	local key = "cue was " .. self
	if when == "near" then
		local near = somebody_near(self, set(self, "near"))
		if near and not game.kept(key) then
			tell(self)
		end
		game.keep(key, near)
	elseif when == "hour" then
		local now = game.lighting("clock_time")
		local before = game.kept(key)
		local hour = set(self, "hour") % 24
		if before and (now - before) % 24 < 12 and (hour - before) % 24 > 0 and (hour - before) % 24 <= (now - before) % 24 then
			tell(self)
		end
		game.keep(key, now)
	end
end
