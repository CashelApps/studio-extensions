-- A tree brain's shot: flies the way it was fired, takes its damage from
-- the first thing with health it comes near (never its shooter, nor
-- another tree-run enemy or the shooter's own kind unless it hits its own
-- side), stops at a wall, and goes when its life is up.
local Trees = require(game.ReplicatedStorage["cashel-behaviour_trees-trees"])

function on_tick(self, dt)
	local born = game.get(self, "shot.born")
	local life = game.setting(self, "life")
	if type(life) ~= "number" then
		life = 3
	end
	if game.tick() - born > game.ticks(life) then
		game.despawn(self)
		return
	end
	local vx, vy = game.get(self, "shot.aim")
	local vz = game.get(self, "shot.aim_z")
	local x, y, z = game.position_xyz(self)
	local by = game.get(self, "shot.by")
	local friendly = game.setting(self, "friendly") == true
	local side = by ~= 0 and game.exists(by) and game.kind(by) or nil
	-- Whether the shot may hurt `o`: never itself or its shooter, and the
	-- shooter's own kind or another tree-run enemy only when it is set to
	-- hit its own side.
	local function fair(o)
		if o == self or o == by then
			return false
		end
		if friendly then
			return true
		end
		if side ~= nil and game.kind(o) == side then
			return false
		end
		local ok, brain = pcall(game.has, o, "bt")
		return not (ok and brain)
	end
	local function hit(o)
		Trees.hurt(o, game.get(self, "shot.damage"), by ~= 0 and by or self)
		game.despawn(self)
	end
	local radius = game.setting(self, "radius")
	if type(radius) ~= "number" then
		radius = 0.5
	end
	local ok, near = pcall(game.nearby_xyz, x, y, z, radius, "health")
	if ok then
		for _, o in near do
			if fair(o) then
				hit(o)
				return
			end
		end
	end
	-- What it would fly into this tick: something with health it may hurt
	-- takes the hit, anything else solid stops it (a flat game has no
	-- rays, so it flies on).
	-- A stage past its rays flies the shot on unchecked for this tick.
	local cast, met = pcall(game.cast_ray, x, y, z, vx * dt, vy * dt, vz * dt, { self, by ~= 0 and by or self })
	if cast and met then
		local known, has = pcall(game.has, met, "health")
		if known and has and fair(met) then
			hit(met)
		else
			game.despawn(self)
		end
		return
	end
	if not pcall(game.set_velocity_xyz, self, vx, vy, vz) then
		game.set_position_xyz(self, x + vx * dt, y + vy * dt, z + vz * dt)
	end
end
