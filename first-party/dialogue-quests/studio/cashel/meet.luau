-- Stands the player in front of someone, for a page that shows the game on
-- a copy: a talk is seen from where a player would be when it starts.

local meet = {}

-- How near a character's talk starts unless its own setting says.
local REACH = 2.5

-- How far to one side of them a player looks, in degrees: seen from right
-- behind, the player would hide who they talk to.
local ASIDE = 25

-- The object with exactly the id `id`, with where it is, or nil.
local function placed(id: string)
	local ask: any = { name = id, limit = 100 }
	for _ = 1, 20 do
		local page = studio.query_objects(ask)
		for _, object in page.objects do
			if object.id == id then
				return object
			end
		end
		if not page.next then
			break
		end
		ask.cursor = page.next
	end
	return nil
end

-- What a ray meets first, or nil: `{point, normal, object, distance}`.
local function ray(from, x: number, y: number, z: number, reach: number, scene: string?, skip)
	local ok, hit = pcall(studio.cast_ray, {
		from = { x = from[1], y = from[2], z = from[3] },
		toward = { x = x, y = y, z = z },
		reach = reach,
		scene = scene,
		skip = skip,
	})
	return if ok and hit.hit then hit else nil
end

-- The way from `a` to `b` along the ground, or nil when they are together.
local function way(a, b): (number?, number?)
	local x, z = b[1] - a[1], b[3] - a[3]
	local long = math.sqrt(x * x + z * z)
	if long < 0.01 then
		return nil, nil
	end
	return x / long, z / long
end

--- The edits that put the game's first player a step in front of the
--- object `who`, turned to them, on whatever stands there. In front is where
--- `who` looks, or the first way round that nothing is in. `reach` is how
--- near their talk starts. None when either is held by something else, so
--- a rider stays on their horse.
function meet.edits(game, who: string, reach: number?)
	local hero = nil
	for _, player in game.players() do
		hero = hero or (player.player and player)
	end
	local me = hero and placed(hero.id)
	local them = placed(who)
	if not me or not them or me.parent.kind ~= "scene" then
		return {}
	end
	local scene = me.parent.id
	local skip = { hero.id, who }
	local flat = game.main().space == "2d"
	local gap = math.clamp((reach or REACH) * 0.7, 0.8, 2)
	local at, home = them.position, me.position

	-- The ways to try: where they look, towards where the player starts,
	-- and then all the way round.
	local ways = {}
	local function try(x: number?, z: number?)
		if x and z then
			table.insert(ways, { x, z })
		end
	end
	if flat then
		local side = if home[1] < at[1] then -1 else 1
		try(side, 0)
		try(-side, 0)
	else
		-- An object's front is -z.
		local yaw = math.rad(them.rotation[2])
		try(-math.sin(yaw), -math.cos(yaw))
		try(way(at, home))
		for n = 1, 7 do
			local turn = yaw + n * math.pi / 4
			try(-math.sin(turn), -math.cos(turn))
		end
	end

	-- How high the player stands over what is under them.
	local under = ray(home, 0, -1, 0, 4, scene, skip)
	local lift = if under then under.distance else nil
	local chosen, stands = nil, nil
	for _, one in ways do
		local x, z = one[1], one[2]
		-- From about their chest, as far as the player's back.
		local chest = { at[1], at[2] + (if flat then 0 else 0.8), at[3] or 0 }
		if not ray(chest, x, 0, z, gap + 0.6, scene, skip) then
			local spot = { at[1] + x * gap, at[2], (at[3] or 0) + z * gap }
			local ground = ray({ spot[1], spot[2] + 1.2, spot[3] }, 0, -1, 0, 4, scene, skip)
			if lift and ground then
				spot[2] = ground.point.y + lift + 0.02
			elseif not flat then
				spot[2] += 1
			end
			-- Somewhere with a floor is better than the first way that is clear.
			if not chosen or ground and not stands then
				chosen, stands = { spot = spot, x = x, z = z }, ground ~= nil
			end
			if stands or not lift then
				break
			end
		end
	end
	if not chosen then
		return {}
	end
	local function set(object: string, key: string, x: number, y: number, z: number)
		return {
			edit = "set_setting",
			target = { on = "object", object = object, key = key },
			value = if flat then { vector = { x, y } } else { vector3 = { x, y, z } },
		}
	end
	local spot = chosen.spot
	local edits = { set(hero.id, "position", spot[1], spot[2], spot[3]) }
	if not flat then
		-- Facing back along the way they were put, a little to one side.
		table.insert(edits, set(hero.id, "rotation", 0, math.deg(math.atan2(chosen.x, chosen.z)) + ASIDE, 0))
	end
	return edits
end

return meet
