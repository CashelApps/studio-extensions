-- What Skills and Loot shows as it plays: rings on the ground, flashes,
-- bolts, glints and the numbers over a hit.
--
-- Every look is a copy of one of the game's own objects, `rpg-ring`,
-- `rpg-area`, `rpg-flash`, `rpg-fall`, `rpg-line`, `rpg-beam` and `rpg-shot`,
-- which the Studio's start tool makes once and anyone may restyle: give one another material, model,
-- light or particles and every ability wears it, in its own colour. A
-- game without one plays the same, unseen.
--
-- The numbers over hits and the bars over foes are the HUD's to draw. This
-- keeps the last few in the state of the object `rpg-hits`, and says where
-- each was.
local Common = require(game.ReplicatedStorage["cashel-skills_loot-common"])
local tries, whole, FLAT, HEALTH = Common.tries, Common.whole, Common.FLAT, Common.HEALTH
local Level, Look, Hits = Common.Level, Common.Look, Common.Hits

local Looks = {}

-- Sixteen numbers and six bars at once, as `rpg_hits` keeps them.
local HITS, BARS = 16, 6
Looks.HITS, Looks.BARS = HITS, BARS

-- What a number over a hit is, as the HUD reads it.
Looks.CRITICAL, Looks.HEALS = 1, 2

-- Starts one change of a copy as it enters play.
local function change(copy, property, seconds, style, ...)
	return tries(game.tween, copy, property, math.max(1, game.ticks(seconds)), style, "Out", 0, 0, false, ...)
end
Looks.change = change

-- Makes a copy of one of the game's objects. `how` may give it a `size`
-- (three numbers), a `colour`, a `turn` (a quaternion's four, or an angle
-- in a flat game) and, for a few moments, a life in seconds (`lasts`).
-- Answers the copy, good for this call only, or nil when the game has no
-- such object.
function Looks.put(kind, x, y, z, how)
	local ok, copy
	if FLAT then
		ok, copy = pcall(game.spawn, kind, x, y)
	elseif how.turn then
		ok, copy = pcall(game.spawn_xyz, kind, x, y, z, how.turn[1], how.turn[2], how.turn[3], how.turn[4])
	else
		ok, copy = pcall(game.spawn_xyz, kind, x, y, z)
	end
	if not ok or not copy then
		return nil
	end
	if how.colour then
		tries(game.set_copy_colour, copy, Common.rgb(how.colour))
		if not FLAT then
			tries(game.set_shader_parameter, copy, "tint", Common.light(how.colour))
		end
	end
	if how.size then
		tries(game.set_copy_size, copy, how.size[1], how.size[2], how.size[3])
	end
	if FLAT and how.angle then
		tries(game.tween, copy, "rotation", 0, "Linear", "Out", 0, 0, false, 0, 0, math.sin(how.angle / 2), math.cos(how.angle / 2))
	end
	if how.lasts then
		-- The `look` behaviour takes it away as this ends.
		change(copy, Look.done, how.lasts, "Linear", 1)
	end
	return copy
end
local put = Looks.put

-- The height of the ground under a place, for what lies on it.
function Looks.ground(x, y, z)
	if FLAT then
		return y
	end
	-- What the ray starts inside is somebody standing there, so it looks on
	-- past them.
	local past = {}
	for _ = 1, 8 do
		local met, _, hit_y, _, _, _, _, far = tries(game.cast_ray, x, y + 0.4, z, 0, -8, 0, past)
		if not met then
			break
		elseif far > 0 then
			return hit_y + 0.05
		end
		table.insert(past, met)
	end
	return y - 0.9
end

-- A ring on the ground `radius` wide. One that `fills` shows what is
-- coming and closes in as an ability winds up; any other bursts outward and
-- fades. In 3D `angle` and `heading` make it a slice, for a cone.
function Looks.ring(x, y, z, radius, colour, seconds, fills, angle, heading)
	local wide = radius * 2
	if FLAT then
		if fills then
			local copy = put("rpg-ring", x, y, z, { size = { wide, wide }, colour = colour, lasts = seconds })
			if copy then
				tries(game.set_copy_transparency, copy, 0.9)
				change(copy, "transparency", seconds, "Quad", 0.55)
			end
		else
			local copy = put("rpg-ring", x, y, z, { size = { wide * 0.35, wide * 0.35 }, colour = colour, lasts = seconds })
			if copy then
				tries(game.set_copy_transparency, copy, 0.35)
				change(copy, "size", seconds, "Cubic", wide, wide)
				change(copy, "transparency", seconds, "Quad", 1)
			end
		end
		return
	end
	local turn = if heading then { 0, math.sin(heading / 2), 0, math.cos(heading / 2) } else nil
	local copy = put("rpg-ring", x, Looks.ground(x, y, z), z, { size = { wide, 1, wide }, colour = colour, turn = turn, lasts = seconds })
	if copy then
		tries(game.set_shader_parameter, copy, "progress", 0)
		tries(game.set_shader_parameter, copy, "form", if fills then 1 else 0, (angle or 360) / 360)
		change(copy, "shader_parameter/progress", seconds, "Linear", 1)
	end
end

-- A burst of light and sparks `size` wide. `kind` is a game's own object to
-- show in its place.
function Looks.flash(x, y, z, size, colour, seconds, kind)
	seconds = seconds or 0.35
	if kind and kind ~= "" then
		put(kind, x, y, z, { lasts = seconds * 2 })
		return
	end
	local copy = put("rpg-flash", x, y, z, { size = { size * 0.35, size * 0.35, size * 0.35 }, colour = colour, lasts = seconds })
	if copy then
		change(copy, "size", seconds, "Cubic", size, size, size)
		change(copy, "transparency", seconds, "Quad", 1)
		if not FLAT then
			tries(game.set_shader_parameter, copy, "progress", 0)
			change(copy, "shader_parameter/progress", seconds, "Linear", 1)
		end
	end
end

-- How far up something that comes down on a place starts.
local ABOVE = 7

-- A streak of light that comes down on a place and is there in `seconds`,
-- `size` wide.
function Looks.fall(x, y, z, size, colour, seconds)
	local copy = put("rpg-fall", x, y + ABOVE, z, { size = { size, size * 2.4, size }, colour = colour, lasts = seconds })
	if copy then
		if FLAT then
			change(copy, "position", seconds, "Linear", x, y)
		else
			change(copy, "position", seconds, "Linear", x, y, z)
		end
	end
end

-- A bright bolt from one place to another, for lightning and grapples.
function Looks.line(ax, ay, az, bx, by, bz, colour)
	local dx, dy, dz, length = Common.toward(ax, ay, az, bx, by, bz)
	if length < 0.05 then
		return
	end
	local turn, angle = nil, nil
	if FLAT then
		angle = math.atan2(dy, dx)
	else
		-- Turns the box's long side, across, to lie along the bolt.
		local w = 1 + dx
		if w < 1e-4 then
			turn = { 0, 1, 0, 0 }
		else
			local n = math.sqrt(dz * dz + dy * dy + w * w)
			turn = { 0, -dz / n, dy / n, w / n }
		end
	end
	local thick = if FLAT then 0.14 else 0.08
	local copy = put("rpg-line", (ax + bx) / 2, (ay + by) / 2, (az + bz) / 2, {
		size = { length, thick, thick },
		colour = colour,
		turn = turn,
		angle = angle,
		lasts = 0.22,
	})
	if copy then
		change(copy, "transparency", 0.22, "Quad", 1)
		if not FLAT then
			tries(game.set_shader_parameter, copy, "progress", 0)
			change(copy, "shader_parameter/progress", 0.22, "Linear", 1)
		end
	end
end

-- How often a beam looks whether what it stands over is still there.
local BEAM = 0.4

-- A beam of light over something until it leaves play, for a rare drop.
function Looks.beam(object, x, y, z, colour)
	local copy = put("rpg-beam", x, Looks.ground(x, y, z), z, { colour = colour, lasts = BEAM })
	if copy then
		tries(game.set_copy, copy, Look.of, object)
	end
end

-- The end of a look's life: the `look` behaviour's whole work. A beam
-- starts over while what it stands over is there, then fades.
function Looks.done(self)
	local of = game.get(self, Look.of)
	if of == 0 then
		game.despawn(self)
		return
	end
	game.set(self, Look.done, 0)
	if not game.exists(of) then
		game.set(self, Look.of, 0)
		change(self, "transparency", BEAM, "Quad", 1)
	end
	change(self, Look.done, BEAM, "Linear", 1)
end

function Looks.sound(sound, volume)
	if sound and sound ~= "" then
		tries(game.play, sound, volume)
	end
end

------------------------------------------------------------ over the picture

-- Shows a number over something for a moment, and how much health it has
-- left when it is a foe worth a bar. `is` is `CRITICAL`, `HEALS`, both or 0.
function Looks.number(target, amount, is)
	local board = tries(game.first_object, "rpg_hits")
	if not board or amount <= 0 then
		return
	end
	local n = game.get(board, Hits.next) % HITS + 1
	local x, y, z = game.position_xyz(target)
	-- Spread a little, so two at once can both be read.
	local aside = (n % 5 - 2) * 0.22
	game.set(board, Hits.next, n)
	game.set_value(board, `rpg_hits.at_{n}`, x + aside, y + (n % 3) * 0.16, z)
	game.set_value(board, `rpg_hits.hit_{n}`, game.tick(), whole(amount), (is or 0) + target * 4)
	if game.player(target) == nil and Common.has(target, "health") then
		Looks.bar(board, target)
	end
end

-- Whether a number was shown for something this tick already.
function Looks.numbered(target)
	local board = tries(game.first_object, "rpg_hits")
	if not board then
		return true
	end
	for n = 1, HITS do
		local tick, _, is = game.get_value(board, `rpg_hits.hit_{n}`)
		if tick == game.tick() and is // 4 == target then
			return true
		end
	end
	return false
end

-- Shows the health of a foe just hit: in the bar it has, else the one shown
-- longest ago. Bars hold its number, the tick it was hit on, and its level
-- with the share of its health left behind the point.
function Looks.bar(board, foe)
	local place, oldest = 1, math.huge
	for n = 1, BARS do
		local who, tick = game.get_value(board, `rpg_hits.foe_{n}`)
		if who == foe then
			place = n
			break
		elseif tick < oldest then
			place, oldest = n, tick
		end
	end
	local points = game.get(foe, HEALTH)
	local most = tries(game.setting, foe, "most", "health")
	local share = if type(most) == "number" and most > 0 then math.clamp(points / most, 0, 0.99) else 0
	local level = if Common.has(foe, "rpg") then game.get(foe, Level.level) else 0
	game.set_value(board, `rpg_hits.foe_{place}`, foe, game.tick(), level + share)
end

return Looks
