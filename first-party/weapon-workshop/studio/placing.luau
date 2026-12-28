-- Finding a clear bit of ground near where the player starts, for a bench, a
-- pickup or the weapon on its stand.

local common = require("./common")
local game = require("./game")
local util = require("./util")

local placing = {}

-- Places round the player, nearest thing to what they look at first.
local ROUND = { { 1.6, -2.6 }, { -1.6, -2.6 }, { 0, -3.4 }, { 3, -0.6 }, { -3, -0.6 }, { 2.4, 2.6 }, { -2.4, 2.6 } }

local function ray(from, toward, reach: number, skip)
	local ok, answer = pcall(studio.cast_ray, {
		from = { x = from[1], y = from[2], z = from[3] },
		toward = { x = toward[1], y = toward[2], z = toward[3] },
		reach = reach,
		skip = skip,
	})
	return if ok and type(answer) == "table" and answer.hit then answer else nil
end

--- Where the player starts: its place, or the middle of the world.
function placing.start(): { number }
	local player = game.players()[1]
	return player and util.three(player.settings.position) or { 0, 0, 0 }
end

--- The places near the start, in the order to try them, `{ at, turn }`: `turn`
--- is the degrees about y that face its front to the player. `count` skips
--- the first few, for a second thing.
function placing.near(count: number?)
	local from = placing.start()
	local player = game.players()[1]
	local skip = if player then { player.id } else nil
	local first
	for at = 1 + (count or 0), #ROUND do
		local x, z = ROUND[at][1], ROUND[at][2]
		local far = math.sqrt(x * x + z * z)
		-- An object's front is along -z, so it is turned to look back.
		local turn = math.deg(math.atan2(x, z))
		local place = { at = { from[1] + x, from[2], from[3] + z }, turn = turn }
		local ground = ray({ place.at[1], from[2] + 1.5, place.at[3] }, { 0, -1, 0 }, 8, skip)
		if ground then
			local point = util.three(ground.point)
			if point then
				place.at = point
				place.ground = true
			end
		end
		first = first or place
		if place.ground then
			local blocked = ray({ from[1], from[2] + 0.9, from[3] }, { x / far, 0, z / far }, far + 0.6, skip)
			if not blocked then
				return place
			end
			if not first.ground then
				first = place
			end
		end
	end
	return first
end

return placing
