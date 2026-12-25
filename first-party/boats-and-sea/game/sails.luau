-- Sails, for any game with boats: how hard a rig pulls for the wind it
-- feels, how to trim it, how fast a boat goes on each heading, and how to
-- steer for a mark upwind.
--
-- Plain rules and numbers (metres, seconds, newtons, degrees), touching no
-- game. The game's `sails` behaviour, the Dockyard's charts and any other
-- engine use the same file, so the speed the Dockyard draws is the speed
-- the boat sails.
--
-- Angles off the bow are positive to starboard: a wind at 90 comes over the
-- right side. A sheet is how far the sail is let out from the boat's middle
-- line, 0 to 90 degrees.

local Sails = {}

local AIR = 1.225
Sails.AIR = AIR

-- Each rig: how much it lifts at its best, how far in it can be hauled
-- (its closest sheet) and let out, how long and narrow its sails are, the
-- drag of its spars and rigging, how high its pull sits up the mast, how
-- many people see it as, and how near the true wind it is worth sailing.
local RIGS = {
	none = { label = "No sails", lift = 0, close = 90, out = 90, slender = 1, spars = 0, high = 0, upwind = 180 },
	cat = { label = "One sail", lift = 1.35, close = 16, out = 88, slender = 5, spars = 0.13, high = 0.4, upwind = 45 },
	sloop = { label = "Sloop: mainsail and jib", lift = 1.55, close = 14, out = 85, slender = 6, spars = 0.12, high = 0.4, upwind = 42 },
	gaff = { label = "Gaff: four-cornered mainsail", lift = 1.4, close = 20, out = 84, slender = 3.4, spars = 0.16, high = 0.42, upwind = 50 },
	lateen = { label = "Lateen: long slanting yard", lift = 1.35, close = 18, out = 82, slender = 3.6, spars = 0.13, high = 0.42, upwind = 48 },
	lug = { label = "Lug: a square sail set fore and aft", lift = 1.3, close = 21, out = 84, slender = 2.8, spars = 0.14, high = 0.44, upwind = 52 },
	square = { label = "Square sails on yards", lift = 1.25, close = 38, out = 90, slender = 1.8, spars = 0.2, high = 0.47, upwind = 66 },
}
Sails.RIGS = RIGS
Sails.NAMES = { "none", "cat", "sloop", "gaff", "lateen", "lug", "square" }

local function clamp(x: number, low: number, high: number): number
	return math.max(low, math.min(high, x))
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- How much a sail lifts and drags with the wind meeting it at `attack`
-- degrees: lift climbs to its best near 20 degrees, then the flow breaks
-- away and the sail works as a wall, dragging most square to the wind.
local function lift_drag(rig: any, attack: number): (number, number)
	if attack <= 0 then
		-- Pointed at the wind it only flaps.
		return 0, 0.12
	end
	local lift
	if attack < 20 then
		lift = rig.lift * math.sin(math.rad(attack * 4.5))
	elseif attack < 45 then
		lift = mix(rig.lift, rig.lift * 0.72, (attack - 20) / 25)
	else
		lift = rig.lift * 0.72 * math.cos(math.rad((attack - 45) * 2))
	end
	lift = math.max(lift, 0)
	local wall = math.sin(math.rad(attack))
	local drag = 0.04 + lift * lift / (math.pi * rig.slender) + 1.15 * wall * wall * wall
	return lift, drag
end

export type Pull = {
	drive: number, -- newtons along the bow
	side: number, -- newtons to starboard
	fill: number, -- 0 flapping, 1 drawing well
	stalled: boolean,
	attack: number,
}

-- What a rig of `area` square metres pulls with the wind it feels
-- (`wind` metres a second, `angle` off the bow) and its sheet let out
-- `sheet` degrees. `heel` leans the sails away from the wind.
function Sails.pull(rig_name: string, area: number, wind: number, angle: number, sheet: number, heel: number?): Pull
	local rig = RIGS[rig_name] or RIGS.none
	if area <= 0 or rig.lift <= 0 then
		return { drive = 0, side = 0, fill = 0, stalled = false, attack = 0 }
	end
	local side_of = if angle >= 0 then 1 else -1
	local a = math.abs(angle)
	local let_out = clamp(sheet, rig.close, rig.out)
	local attack = a - let_out
	local lift, drag = lift_drag(rig, attack)
	local up = math.cos(math.rad(clamp(math.abs(heel or 0), 0, 89)))
	local push = 0.5 * AIR * area * wind * wind * up
	local s, c = math.sin(math.rad(a)), math.cos(math.rad(a))
	local dragged = drag + rig.spars
	return {
		drive = push * (lift * s - dragged * c),
		-- Away from the wind: to port when it comes over the starboard side.
		side = -side_of * push * (lift * c + dragged * s) * up,
		fill = clamp(attack / 12, 0, 1),
		stalled = attack > 32,
		attack = attack,
	}
end

-- The sheet that drives a boat hardest with the wind at `angle`: close in
-- beating, eased as it bears away, square before the wind.
function Sails.best_sheet(rig_name: string, angle: number): number
	local rig = RIGS[rig_name] or RIGS.none
	if rig.lift <= 0 then
		return 0
	end
	local a = math.abs(angle)
	local s, c = math.sin(math.rad(a)), math.cos(math.rad(a))
	local best, most = rig.close, -math.huge
	-- The best is one of a few attacks near the sail's best lift, or as far
	-- out as it goes when running.
	for _, attack in { 10, 13, 16, 18, 20, 23, 27, 32, 38, 45, 60, 80 } do
		local sheet = clamp(a - attack, rig.close, rig.out)
		local lift, drag = lift_drag(rig, a - sheet)
		local drive = lift * s - (drag + rig.spars) * c
		if drive > most + 1e-9 then
			best, most = sheet, drive
		end
	end
	return best
end

-- Whether a boat `length` metres long is caught head to wind: too near the
-- wind's eye for her sails to draw, `angle` degrees off her bow as felt
-- aboard, and too slow to carry her way round. One with an engine then
-- helps herself with it, more while her helm is `turning` her out of it.
function Sails.caught(rig_name: string, angle: number, speed: number, length: number, turning: boolean): boolean
	local rig = RIGS[rig_name] or RIGS.none
	return math.abs(angle) < rig.upwind * 0.5 and speed < (if turning then 0.17 else 0.08) * math.sqrt(9.81 * length)
end

-- What a pull puts on the mast, newtons: its push sideways, or before the
-- wind a share of its drive, which buries the bow long before it lays the
-- boat over.
function Sails.strain(pull: Pull): number
	return math.max(math.abs(pull.side), 0.45 * pull.drive)
end

-- How far a person or a rule should shorten sail, 1 for all of it down to
-- `least`: enough that the wind's heeling moment stays within what the
-- hull stands up to at `lean` degrees.
function Sails.reef_for(moment: number, stands: number, least: number?): number
	if moment <= stands or moment <= 0 then
		return 1
	end
	return clamp(stands / moment, least or 0.15, 1)
end

export type Boat = {
	rig: string,
	area: number,
	-- The hull's drag at a speed along its keel, and its slide sideways
	-- for a side force at that speed.
	drag: (speed: number) -> number,
	slide: (force: number, speed: number) -> number,
	-- The righting moment at a lean, and how high the sails pull over the
	-- keel.
	rights: (heel: number) -> number,
	lever: number,
	lean: number, -- the most it is sailed heeled, degrees
}

export type Way = { speed: number, heel: number, leeway: number, reef: number, sheet: number, felt: number, felt_angle: number }

-- The speed a boat settles at sailing `angle` degrees off the true wind of
-- `wind` metres a second, trimmed and reefed well.
function Sails.settle(boat: Boat, wind: number, angle: number): Way
	local a = math.abs(angle)
	local speed, heel, leeway, slid, reef, sheet = 0, 0, 0, 0, 1, 90
	local felt, felt_angle = wind, a
	local ws, wc = wind * math.sin(math.rad(a)), wind * math.cos(math.rad(a))
	local low, high = 0, math.max(wind * 2.5, 1)
	for _ = 1, 26 do
		speed = (low + high) / 2
		-- It slides downwind a little as it goes, away from the wind.
		local across = ws - slid
		felt = math.sqrt(across * across + (wc + speed) * (wc + speed))
		felt_angle = math.deg(math.atan2(across, wc + speed))
		sheet = Sails.best_sheet(boat.rig, felt_angle)
		reef = 1
		local pull = Sails.pull(boat.rig, boat.area, felt, felt_angle, sheet, 0)
		local stands = boat.rights(boat.lean)
		reef = Sails.reef_for(Sails.strain(pull) * boat.lever, stands)
		local moment = math.abs(pull.side) * boat.lever * reef
		-- The lean where the hull pushes back as hard as the sails push.
		heel = if stands > 0 then boat.lean * clamp(moment / stands, 0, 1) else boat.lean
		pull = Sails.pull(boat.rig, boat.area * reef, felt, felt_angle, sheet, heel)
		slid = (slid + boat.slide(math.abs(pull.side), speed)) / 2
		leeway = if speed > 0.05 then math.min(math.deg(math.atan2(slid, speed)), 40) else 0
		if pull.drive > boat.drag(speed) then
			low = speed
		else
			high = speed
		end
	end
	return { speed = speed, heel = heel, leeway = leeway, reef = reef, sheet = sheet, felt = felt, felt_angle = felt_angle }
end

-- The boat's speed at each angle off the true wind, every `step` degrees
-- from 30 to 180: its polar, with its best angles up and down wind.
function Sails.polar(boat: Boat, wind: number, step: number?): { points: { { angle: number, speed: number } }, up: number, up_speed: number, down: number, down_speed: number, top: number, top_angle: number }
	local points = {}
	local up, up_made, up_speed = 90, 0, 0
	local down, down_made, down_speed = 180, 0, 0
	local top, top_angle = 0, 90
	for angle = 30, 180, step or 10 do
		local way = Sails.settle(boat, wind, angle)
		table.insert(points, { angle = angle, speed = way.speed })
		local made = way.speed * math.cos(math.rad(angle + way.leeway))
		if made > up_made then
			up, up_made, up_speed = angle, made, way.speed
		end
		if -made > down_made then
			down, down_made, down_speed = angle, -made, way.speed
		end
		if way.speed > top then
			top, top_angle = way.speed, angle
		end
	end
	return { points = points, up = up, up_speed = up_speed, down = down, down_speed = down_speed, top = top, top_angle = top_angle }
end

local function turn(degrees: number): number
	local d = (degrees + 180) % 360 - 180
	return if d == -180 then 180 else d
end

-- The heading to steer for a mark lying on `bearing`, with the true wind
-- from `from`: straight at it when that can be sailed, else the nearer
-- tack upwind (`closest` degrees off the wind), staying on `tack` (-1 wind
-- over the port side, 1 over starboard, 0 none yet) until the other is
-- better by `slack` degrees. `deep` is the widest angle worth running at:
-- below 180 it gybes downwind the same way. Answers the heading and tack.
function Sails.heading_for(bearing: number, from: number, closest: number, tack: number, slack: number?, deep: number?): (number, number)
	local off = turn(from - bearing)
	local size = math.abs(off)
	local widest = deep or 180
	if size >= closest and size <= widest then
		return bearing % 360, if off >= 0 then 1 else -1
	end
	local limit = if size < closest then closest else widest
	local room = slack or 12
	local keep = tack
	if keep == 0 then
		keep = if off >= 0 then 1 else -1
	elseif size < closest and off * keep < -math.max(closest - room, 4) then
		-- The mark is well over on the other tack's side.
		keep = -keep
	elseif size > widest and off * keep < 0 and size < 180 - (180 - widest) * 0.4 then
		keep = -keep
	end
	return (from - keep * limit) % 360, keep
end

return Sails
