-- How dark a game's picture is set for, so what glows or shines on the stand
-- looks the same in a street at night as on a sunny range. A camera held open
-- for the dark makes a small light look like the sun.

local common = require("./common")
local game = require("./game")

local night = {}

-- A bright day in EV100, which the strengths in these files are written for,
-- and where a picture is dark enough for the stand to need a light of its own.
local DAY, DARK = 14, 9

-- What a painted sky is worth when the game doesn't say, in nits: a clear day.
local CLEAR = 5000

--- How bright the place its picture is set for is, in EV100: 15 in the sun, 7
--- indoors, 2 by candlelight. A sky as bright as the game says, kept inside
--- what its camera adjusts to.
function night.level(): number
	local scene, world = common.scene(), nil
	for _, object in game.objects() do
		if object.settings.world == true and (object.scene == scene or not world) then
			world = object.settings
		end
	end
	local function said(key: string, otherwise: number): number
		local value = world and world[key]
		return if type(value) == "number" then value else otherwise
	end
	local sky = math.log(math.max(0.01, said("sky_nits", CLEAR)) * 8, 2)
	return math.min(math.max(sky, said("auto_exposure_min", -6)), said("auto_exposure_max", 20))
end

--- How much of a glow made for the day is left at that level: all of it by day.
function night.share(): number
	return math.min(1, 2 ^ (night.level() - DAY))
end

--- How strong a lamp `away` metres off lights a thing well at that level, in
--- candela. None where the place lights it.
function night.lamp(away: number): number?
	local level = night.level()
	return if level < DARK then 0.9 * 2 ^ level * away * away else nil
end

return night
