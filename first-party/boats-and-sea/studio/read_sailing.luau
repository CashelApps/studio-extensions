-- How the boat on the Dockyard goes in a wind: its speed at every angle,
-- in every force, and what its motor pushes against.

local kit = require("./shared")
local Dock = require("./dock")
local Sea = require("game/sea")
local Sails = require("game/sails")

local function whole(x)
	return math.floor(x + 0.5)
end

local function knots(speed)
	return math.floor(Sea.knots(speed) * 10 + 0.5) / 10
end

function run(input)
	local args = input.arguments
	local d = kit.design(args, Dock)
	local k = Dock.know(d)
	local force = args.wind_force or 5
	local wind = Sea.wind_of(force)
	local polar = k.sails and Sails.polar(k.boat, wind, 5) or nil
	local out = {
		wind = `Force {whole(force)}, {Sea.word(force)}: {whole(Sea.knots(wind))} knots of wind`,
		sails = polar ~= nil, engine = d.motor ~= "none" and k.f.floats,
		ways = {}, forces = {}, upwind = "", downwind = "", fastest = "", push = {}, unit = "N", engine_words = "",
	}
	local told = {}
	if polar then
		out.fastest = `{knots(polar.top)} knots, {polar.top_angle}° off the wind`
		out.upwind = `{knots(polar.up_speed)} knots, tacking {polar.up}° either side of the wind`
		out.downwind = if polar.down >= 176 then `{knots(polar.down_speed)} knots, straight before it` else `{knots(polar.down_speed)} knots, gybing {180 - polar.down}° either side`
		for _, angle in { polar.up, 60, 90, 120, 150, 180 } do
			local way = Sails.settle(k.boat, wind, angle)
			table.insert(out.ways, {
				way = `{string.gsub(Sea.point_of_sail(angle, polar.up), "^%l", string.upper)}, {angle}°`,
				speed = `{knots(way.speed)} kn`,
				heel = `{whole(way.heel)}°`,
				sail = if way.reef > 0.995 then "All of it" else `{whole(way.reef * 100)}%`,
			})
		end
		for f = 1, 10 do
			local way = Sails.settle(k.boat, Sea.wind_of(f), 100)
			table.insert(out.forces, { force = f, knots = knots(way.speed), heel = whole(way.heel) })
		end
		table.insert(told, `Under sail in force {whole(force)}: fastest {out.fastest}. Upwind {out.upwind}. Downwind {out.downwind}.`)
	end
	if out.engine then
		local rows, unit = Dock.pushing(k)
		out.push, out.unit = rows, unit or "N"
		out.engine_words = `{if d.motor == "oars" then "Oars" else "Motor"} and water balance at {Dock.knots(k.f.top_speed)}.`
		table.insert(told, `Under {if d.motor == "oars" then "oars" else "power"} it makes {Dock.knots(k.f.top_speed)}.`)
	end
	out.still = not out.sails and not out.engine
	out.says = if #told > 0 then table.concat(told, " ") else "Nothing drives this boat."
	return out
end
