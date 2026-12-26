-- The boss bar's values: which boss this player is fighting, and how it is
-- doing. The HUD draws them from the player's own body, so in a game with
-- several players each sees the bar of their own fight.
local Stage = require(game.ReplicatedStorage["cashel-boss_fights-stage"])
local Rules = Stage.Rules
local bf = Stage.bf
local bf_fight = Stage.bf_fight

-- Its own values, looked up here for the same reason as the others'.
local boss_bar = {}
for _, field in ipairs({
	"on", "state", "who", "health", "stance", "phase", "phases", "who_b", "health_b", "stance_b", "fight", "wave", "waves", "left", "since",
}) do
	boss_bar[field] = "boss_bar." .. field
end

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt

-- How many times a second it looks, how long the bar stays to run out after
-- the last blow, and how long "won" is up with that.
local LOOKS = 10
local EMPTIES_FOR = 0.9
local WON_FOR = 3.5 + EMPTIES_FOR

local function put(me, field, value)
	if game.get(me, field) ~= value then
		game.set(me, field, value)
	end
end

-- A share as a number out of 100, and never 0 for one still standing.
local function hundred(share)
	if share <= 0 then
		return 0
	end
	return max(0.1, floor(min(1, share) * 1000 + 0.5) / 10)
end

local function health(o)
	local points = Stage.points(o)
	local sheet = Stage.sheet(game.get(o, bf.sheet))
	return points and hundred(points / sheet.health) or 100
end

local function stance(o)
	return floor(max(0, min(1, game.get(o, bf.stance))) * 100 + 0.5)
end

-- The arena being fought that this player stands in or next to.
local function arena_of(me, world)
	local x, y = Stage.place(me, world)
	local best, near
	for _, o in ipairs(Stage.all("bf_fight")) do
		if game.get(o, bf_fight.on) > 0 then
			local ax, ay = Stage.place(o, world)
			local sx, sy, sz = game.size(o)
			local reach = max(sx, world == Stage.GROUND and sz or sy) * 0.75 + 6
			local d = sqrt((ax - x) ^ 2 + (ay - y) ^ 2)
			if d <= reach and (not near or d < near) then
				best, near = o, d
			end
		end
	end
	return best
end

-- The two that matter most of a list: leaders first, then elites, then the
-- one with the most health in the book, then the one that came first.
local function leaders(list, least)
	local ranked = {}
	for _, o in ipairs(list) do
		local sheet = Stage.sheet(game.get(o, bf.sheet))
		local rank = sheet.role == "boss" and 3 or sheet.role == "elite" and 2 or 1
		if rank >= least and Stage.alive(o) then
			ranked[#ranked + 1] = { o = o, rank = rank, health = sheet.health }
		end
	end
	table.sort(ranked, function(a, b)
		if a.rank ~= b.rank then
			return a.rank > b.rank
		elseif a.health ~= b.health then
			return a.health > b.health
		end
		return a.o < b.o
	end)
	local first, second = ranked[1], ranked[2]
	if first and second and second.rank ~= first.rank then
		second = nil
	end
	return first and first.o, second and second.o
end

function on_tick(self, dt)
	local now, rate = game.tick(), game.tick_rate()
	if (now + self) % max(1, floor(rate / LOOKS)) ~= 0 then
		return
	end
	local world = Stage.world()
	local arena = arena_of(self, world)
	local state, first, second = 0, nil, nil
	if arena then
		local on = game.get(arena, bf_fight.on)
		put(self, boss_bar.fight, game.get(arena, bf_fight.fight))
		put(self, boss_bar.wave, game.get(arena, bf_fight.wave))
		put(self, boss_bar.waves, game.get(arena, bf_fight.waves))
		put(self, boss_bar.left, game.get(arena, bf_fight.left))
		if on == 1 then
			state = 1
			local all = Stage.all("bf")
			local arenas = game.get_many(all, bf.arena)
			local mine = {}
			for i, o in ipairs(all) do
				if arenas[i] == arena then
					mine[#mine + 1] = o
				end
			end
			first, second = leaders(mine, 2)
		elseif now - game.get(arena, bf_fight.since) < WON_FOR * rate then
			state = 2
		end
	else
		put(self, boss_bar.fight, 0)
		put(self, boss_bar.wave, 0)
		put(self, boss_bar.waves, 0)
		local reach = game.setting(self, "reach")
		local shows = game.setting(self, "shows")
		local least = shows == "everyone" and 1 or shows == "bosses_and_elites" and 2 or 3
		local x, y, height = Stage.place(self, world)
		local px, py, pz = Stage.point(x, y, height, world)
		local awake = {}
		for _, o in ipairs(Stage.near(px, py, pz, reach, "bf")) do
			local mode = game.get(o, bf.mode)
			if mode ~= Rules.IDLE and mode ~= Rules.HOME then
				awake[#awake + 1] = o
			end
		end
		first, second = leaders(awake, least)
		if first then
			state = 1
		elseif game.get(self, boss_bar.state) == 1 and game.get(self, boss_bar.who) ~= 0
			and game.get(self, boss_bar.health) < 25 and Stage.alive(self)
		then
			-- The one it showed fell: it says so for a moment.
			state = 2
		elseif game.get(self, boss_bar.state) == 2
			and now - game.get(self, boss_bar.since) < WON_FOR * rate
		then
			state = 2
		end
	end
	-- The last blow empties the bar in front of the player before the words.
	local empties = false
	if state == 2 and game.get(self, boss_bar.state) == 1 then
		if game.get(self, boss_bar.health) > 0 then
			put(self, boss_bar.health, 0)
			game.set(self, boss_bar.since, now)
		end
		empties = now - game.get(self, boss_bar.since) < EMPTIES_FOR * rate
	end
	if empties then
		state = 1
	elseif state == 1 and first then
		put(self, boss_bar.who, game.get(first, bf.sheet))
		put(self, boss_bar.health, health(first))
		put(self, boss_bar.stance, stance(first))
		put(self, boss_bar.phase, game.get(first, bf.phase))
		put(self, boss_bar.phases, #Stage.sheet(game.get(first, bf.sheet)).phases)
	elseif state == 1 then
		put(self, boss_bar.who, 0)
	elseif state == 2 then
		put(self, boss_bar.health, 0)
	end
	if empties then
		-- Whoever it was still has their bar.
		put(self, boss_bar.health_b, 0)
	elseif second then
		put(self, boss_bar.who_b, game.get(second, bf.sheet))
		put(self, boss_bar.health_b, health(second))
		put(self, boss_bar.stance_b, stance(second))
	else
		put(self, boss_bar.who_b, 0)
	end
	if game.get(self, boss_bar.state) ~= state then
		game.set(self, boss_bar.state, state)
		game.set(self, boss_bar.since, now)
	end
	put(self, boss_bar.on, state ~= 0)
end
