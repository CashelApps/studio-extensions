-- What a fight looks like. `poses.luau` works out where things go; this
-- puts them on the object: its hands, feet and chest through the engine's
-- own rig controls each tick, or the model's or sprite's own clips, and
-- the streaks, bursts, guard and lock-on mark as each frame is drawn.
-- None of it changes who hits whom.
local Core = require(game.ReplicatedStorage["cashel-melee_combat-core"])
local Layer = require(game.ReplicatedStorage["cashel-melee_combat-layer"])
local Poses = require(game.ReplicatedStorage["cashel-melee_combat-poses"])

local abs, cos, floor, max, min = math.abs, math.cos, math.floor, math.max, math.min
local sin, sqrt = math.sin, math.sqrt
local PI = math.pi
local SIDE, TOP, DEEP = Layer.SIDE, Layer.TOP, Layer.DEEP
local EFFECT = Layer.EFFECT
local FIGHTER = "cashel.melee_combat.fighter"

-- SKELETONS ------------------------------------------------------------

-- The bones the poses move, by what the common skeletons call them:
-- the engine's own and Blender's plain names, VRM, Mixamo with and
-- without its prefix, Meshy, Unreal, Blender's Rigify and Character
-- Creator.
local BONES = { "hips", "spine", "chest", "arm", "hand", "leg", "foot" }
local function both(name, side)
	-- "%s" is the side in the skeleton's own words.
	return (string.gsub(name, "%%s", side))
end
local RIGS = {
	{ "Hips", "Spine", "Chest", "%sUpperArm", "%sHand", "%sUpperLeg", "%sFoot", "Right", "Left" },
	{ "hips", "spine", "chest", "%sUpperArm", "%sHand", "%sUpperLeg", "%sFoot", "right", "left" },
	{ "mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine2", "mixamorig:%sArm", "mixamorig:%sHand", "mixamorig:%sUpLeg", "mixamorig:%sFoot", "Right", "Left" },
	{ "mixamorigHips", "mixamorigSpine", "mixamorigSpine2", "mixamorig%sArm", "mixamorig%sHand", "mixamorig%sUpLeg", "mixamorig%sFoot", "Right", "Left" },
	{ "Hips", "Spine", "Spine2", "%sArm", "%sHand", "%sUpLeg", "%sFoot", "Right", "Left" },
	{ "Hips", "Spine", "Spine02", "%sArm", "%sHand", "%sUpLeg", "%sFoot", "Right", "Left" },
	{ "pelvis", "spine_01", "spine_03", "upperarm_%s", "hand_%s", "thigh_%s", "foot_%s", "r", "l" },
	{ "spine", "spine.001", "spine.003", "upper_arm.%s", "hand.%s", "thigh.%s", "foot.%s", "R", "L" },
	{ "hips", "spine", "chest", "upper_arm.%s", "hand.%s", "thigh.%s", "foot.%s", "R", "L" },
	{ "hips", "spine", "chest", "upper_arm_%s", "hand_%s", "thigh_%s", "foot_%s", "r", "l" },
	{ "CC_Base_Hip", "CC_Base_Waist", "CC_Base_Spine02", "CC_Base_%s_Upperarm", "CC_Base_%s_Hand", "CC_Base_%s_Thigh", "CC_Base_%s_Foot", "R", "L" },
	{ "Hip", "Waist", "Spine02", "%s_Upperarm", "%s_Hand", "%s_Thigh", "%s_Foot", "R", "L" },
}
local NO_RIG = 99

local function rig_of(at)
	local names = RIGS[at]
	if names == nil then
		return nil
	end
	local rig = {}
	for i, bone in ipairs(BONES) do
		if i <= 3 then
			rig[bone] = names[i]
		else
			rig["right_" .. bone] = both(names[i], names[8])
			rig["left_" .. bone] = both(names[i], names[9])
		end
	end
	return rig
end

local function find_rig(o)
	if game.bone_count(o) == 0 then
		return NO_RIG
	end
	for at = 1, #RIGS do
		local whole = true
		for _, name in pairs(rig_of(at)) do
			if game.bone(o, name) == nil then
				whole = false
				break
			end
		end
		if whole then
			return at
		end
	end
	return NO_RIG
end

-- The rig controls it uses: the last five of an object's eight, so a game
-- that aims a rifle or looks about keeps the first ones. The chest turns
-- first and the hands reach from where it is.
local CONTROLS = {
	{ slot = 3, pose = "chest", kind = "LookAt", root = "spine", tip = "chest", order = 1 },
	{ slot = 4, pose = "right", kind = "Position", root = "right_arm", tip = "right_hand", order = 2 },
	{ slot = 5, pose = "left", kind = "Position", root = "left_arm", tip = "left_hand", order = 2 },
	{ slot = 6, pose = "right_foot", kind = "Position", root = "right_leg", tip = "right_foot", order = 2 },
	{ slot = 7, pose = "left_foot", kind = "Position", root = "left_leg", tip = "left_foot", order = 2 },
}

-- Puts a pose on the skeleton. A part the pose leaves out goes back to the
-- model's own animation, over a moment.
local function strike_pose(f, rig, pose, under)
	local o, scale = f.o, f.scale
	for _, control in ipairs(CONTROLS) do
		local place = pose[control.pose]
		local kind, _, _, _, _, on, _, target, x, y, z = game.ik(o, control.slot)
		if place then
			if kind == nil or not on then
				game.set_ik(o, control.slot, control.kind, rig[control.root], rig[control.tip], 1, 0.07, true, control.order)
			end
			-- A person's right, up and ahead, in the object's own space.
			local px, py, pz = place[1] * scale, place[2] * scale - under, -place[3] * scale
			if target == nil or abs(px - x) + abs(py - y) + abs(pz - z) > 0.004 then
				game.set_ik_goal(o, control.slot, "target", o, px, py, pz)
			end
		elseif kind ~= nil and on then
			game.set_ik(o, control.slot, control.kind, rig[control.root], rig[control.tip], 1, 0.2, false, control.order)
		end
	end
end

-- CLIPS ----------------------------------------------------------------

-- What the "clips" setting says to play for a word, or nil.
local function listed(text, word)
	if text == nil or text == "" then
		return nil
	end
	for key, clip in string.gmatch(text, "([%w_]+)%s*[:=]%s*([^,;\n]+)") do
		if key == word then
			return (string.gsub(clip, "%s+$", ""))
		end
	end
	return nil
end

-- The names a clip for this moment may have, best first.
local function names_for(doing, move, shows)
	if move ~= nil and (doing == "wind_up" or doing == "strike" or doing == "recover") then
		return { move.name, move.shape }
	elseif doing == "guard" then
		return if shows == "parry" then { "parry" } elseif shows == "blocked" then { "blocked" } else { "guard" }
	elseif doing == "ready" then
		return {}
	end
	return { doing }
end

-- The clip for one of those names: the move's own, the one the "clips"
-- setting lists, or one of that very name.
local function clip_for(looks, name, move)
	if move ~= nil and move.clip and name == move.name then
		return move.clip
	end
	return listed(looks.clips, name) or name
end

-- Plays the object's own clip for this moment, in time with the move, and
-- answers whether it has one.
local function play_clip(f, looks, doing, move, shows)
	local o, deep = f.o, f.me.world == DEEP
	for _, name in ipairs(names_for(doing, move, shows)) do
		local clip = clip_for(looks, name, move)
		local ok, track = pcall(function()
			return o:LoadAnimation(clip)
		end)
		if ok and track and pcall(game.animate, o, clip, 1, if deep then 0.06 else nil) then
			if deep then
				local held = doing == "guard" and shows == nil
				game.animate(o, clip, 7, 4)
				game.animate(o, clip, 5, if held then 1 else 0)
				local long = track.Length
				local seconds
				if move then
					seconds = (move.wind + move.hit + move.rest) / max(0.01, f.rules.pace)
				elseif not held then
					seconds = (f.me.ends - f.me.began) / f.rate
				end
				if long > 0 and seconds and seconds > 0.05 and seconds < 30 then
					game.animate(o, clip, 3, max(0.2, min(5, long / seconds)))
				end
			end
			return true
		end
	end
	return false
end

local function stop_clip(o, looks, doing, move, shows)
	for _, name in ipairs(names_for(doing, move, shows)) do
		pcall(game.animate, o, clip_for(looks, name, move), 2, 0.12)
	end
end

-- EACH TICK ------------------------------------------------------------

local MOVING = { wind_up = true, strike = true, recover = true }
-- What `melee_fx.was` holds: what it was doing, its move, how it showed it
-- (a pose, a clip or neither) and whether it was blocking or parrying.
local POSED, PLAYED = 1, 2
local SHOWS = { "blocked", "parry" }

local function looks_of(o)
	return setmetatable({}, {
		__index = function(looks, key)
			local value = game.setting(o, key)
			rawset(looks, key, value)
			return value
		end,
	})
end

-- How far through what it is doing it is. A blow that lands holds both
-- still for a moment.
local function through(me, now)
	return max(0, min(1, (max(now, me.freeze) - me.began) / max(1, me.ends - me.began)))
end

-- The way it goes, ahead and to the right of the way it faces.
local function way_from(face, angle)
	local a = angle - face
	return cos(a), -sin(a)
end

local function pose_for(f, move, shows, since, turned)
	local me = f.me
	local doing, now = me.doing, f.now
	local u = through(me, now)
	if MOVING[doing] and move then
		return Poses.blow(move, doing, u, turned)
	elseif shows == "parry" then
		return Poses.parry(since / 0.4)
	elseif doing == "guard" then
		return Poses.guard(if shows == "blocked" then 1 - since / 0.22 else 0)
	end
	local ahead, aside = way_from(Layer.facing(me.world, f.o) or me.angle, me.angle)
	if doing == "dodge" then
		return Poses.dodge(u, ahead, aside, f.rules.dodges == "roll" and turned)
	elseif doing == "hurt" then
		return Poses.hurt(u, ahead, aside, 1)
	elseif doing == "broken" then
		return Poses.broken(u, now / f.rate)
	elseif doing == "down" then
		return if turned then Poses.lying((now - me.began) / f.rate) else Poses.broken(min(0.5, u), now / f.rate)
	end
	return nil
end

-- What the bars on a player's screen show, each from 0 to 1 and below 0
-- when there is nothing to show: its own health and stamina, and the health
-- of whoever it fights. Written only when a bar would move.
local function bar(o, field, value)
	value = floor(value * 100 + 0.5) / 100
	if game.get(o, field) ~= value then
		game.set(o, field, value)
	end
end

local function tell_bars(o)
	local most, left = game.setting(o, "stamina", FIGHTER), game.get(o, "melee.stamina")
	local target = game.get(o, "melee.target")
	bar(o, "melee_fx.health", Layer.health_share(o))
	bar(o, "melee_fx.stamina", if most <= 0 then -1 elseif left < 0 then 1 else min(1, left / most))
	bar(o, "melee_fx.rival", if target ~= 0 then Layer.health_share(target) else -1)
end

-- How far below their places a fighter's feet are, and those of whoever it
-- is locked on to. Drawing can't ask, so it is kept here for it.
local function feet_of(o)
	local ok, under = pcall(game.underside, o)
	return if ok and under then floor(under * 100 + 0.5) / 100 else 0
end

local function tell_feet(o)
	local target = game.get(o, "melee.target")
	local own, theirs = feet_of(o), if target ~= 0 then feet_of(target) else 0
	local was_own, was_theirs = game.get(o, "melee_fx.under")
	if abs(own - was_own) > 0.005 or abs(theirs - was_theirs) > 0.005 then
		game.set(o, "melee_fx.under", own, theirs)
	end
end

function on_tick(self, dt)
	local ok, doing = pcall(game.get, self, "melee.doing")
	if not ok or doing == nil then
		return
	end
	local played = game.player(self) ~= nil
	if played then
		tell_bars(self)
	end
	local was = game.get(self, "melee_fx.was")
	local now = game.tick()
	local at = game.get(self, "melee_fx.when")
	if doing == 0 and was == 0 and now - at > 30 then
		if played then
			tell_feet(self)
		end
		return
	end
	tell_feet(self)
	local f = Layer.see(self)
	local me = f.me
	if me.world == 0 then
		return
	end
	local looks = looks_of(self)
	local poses = looks.poses
	if poses == "none" then
		return
	end

	-- A block and a parry show on whoever made them for a moment.
	local shows, since = nil, (now - at) / f.rate
	if at > 0 and (me.doing == "guard" or me.doing == "ready") then
		local _, kind = game.get(self, "melee_fx.deep")
		if kind == EFFECT.blocked and since < 0.22 and me.doing == "guard" then
			shows = "blocked"
		elseif kind == EFFECT.parried and since < 0.4 then
			shows = "parry"
		end
	end
	local moving = MOVING[me.doing] == true
	local move = if moving then f.set.moves[me.move] else nil
	local mark = (if moving then 1 else doing) + (if move then f.set.at[me.move] else 0) * 16 + (table.find(SHOWS, shows or "") or 0) * 1024
	local how = floor(was / 4096)
	if was % 4096 ~= mark or (moving and me.doing == "wind_up" and me.began == now) then
		if how == PLAYED then
			local old = was % 16
			local last = f.set.moves[f.set.order[floor(was / 16) % 64] or ""]
			stop_clip(self, looks, if old == 1 then "strike" else Core.DOING[old + 1], last, SHOWS[floor(was / 1024) % 4])
		end
		how = if how == POSED then POSED else 0
		if poses ~= "worked_out" and mark ~= 0 and play_clip(f, looks, me.doing, move, shows) then
			if how == POSED then
				local rig = rig_of(game.get(self, "melee_fx.rig"))
				strike_pose(f, rig, {}, 0)
			end
			how = PLAYED
		end
	end

	if how ~= PLAYED and me.world == DEEP and poses ~= "clips" then
		local at_rig = game.get(self, "melee_fx.rig")
		if at_rig == 0 then
			at_rig = find_rig(self)
			game.set(self, "melee_fx.rig", at_rig)
		end
		local rig = rig_of(at_rig)
		if rig then
			local turned = pcall(game.bone_world, self, rig.hips)
			local pose = pose_for(f, move, shows, since, turned)
			if pose or how == POSED then
				strike_pose(f, rig, pose or {}, (game.get(self, "melee_fx.under")))
			end
			how = if pose then POSED else 0
		end
	end
	local shown = mark + how * 4096
	if mark == 0 and how == 0 then
		shown = 0
	end
	if shown ~= was then
		game.set(self, "melee_fx.was", shown)
	end
end

-- EACH FRAME -----------------------------------------------------------

-- Turns ---------------------------------------------------------------

local function times(ax, ay, az, aw, bx, by, bz, bw)
	return aw * bx + ax * bw + ay * bz - az * by,
		aw * by - ax * bz + ay * bw + az * bx,
		aw * bz + ax * by - ay * bx + az * bw,
		aw * bw - ax * bx - ay * by - az * bz
end

local function turned_by(qx, qy, qz, qw, x, y, z)
	local tx, ty, tz = 2 * (qy * z - qz * y), 2 * (qz * x - qx * z), 2 * (qx * y - qy * x)
	return x + qw * tx + qy * tz - qz * ty, y + qw * ty + qz * tx - qx * tz, z + qw * tz + qx * ty - qy * tx
end

-- The turn that lays x along `t` and z along `r`, which need not be square
-- to each other.
local function turn_along(tx, ty, tz, rx, ry, rz)
	local yx, yy, yz = ry * tz - rz * ty, rz * tx - rx * tz, rx * ty - ry * tx
	local long = sqrt(yx * yx + yy * yy + yz * yz)
	if long < 0.0001 then
		return 0, 0, 0, 1
	end
	yx, yy, yz = yx / long, yy / long, yz / long
	local zx, zy, zz = ty * yz - tz * yy, tz * yx - tx * yz, tx * yy - ty * yx
	local trace = tx + yy + zz
	if trace > 0 then
		local s = 2 * sqrt(trace + 1)
		return (yz - zy) / s, (zx - tz) / s, (ty - yx) / s, s / 4
	elseif tx > yy and tx > zz then
		local s = 2 * sqrt(1 + tx - yy - zz)
		return s / 4, (yx + ty) / s, (zx + tz) / s, (yz - zy) / s
	elseif yy > zz then
		local s = 2 * sqrt(1 + yy - tx - zz)
		return (yx + ty) / s, s / 4, (zy + yz) / s, (zx - tz) / s
	end
	local s = 2 * sqrt(1 + zz - tx - yy)
	return (zx + tz) / s, (zy + yz) / s, s / 4, (ty - yx) / s
end

-- One piece `long` along `t` and `wide` along `r`, middle at a place.
local function piece(pen, x, y, z, tx, ty, tz, rx, ry, rz, long, wide, r, g, b)
	if pen.world == DEEP then
		local qx, qy, qz, qw = turn_along(tx, ty, tz, rx, ry, rz)
		game.show_piece(pen.shape, x, y, z, qx, qy, qz, qw, long, pen.thick, wide, r, g, b)
	else
		local a = math.atan2(ty, tx) / 2
		game.show_piece("box", x, y, 0, 0, 0, sin(a), cos(a), long, wide, 1, r, g, b)
	end
end

local function read_colour(text, r, g, b)
	if type(text) == "string" then
		local red, green, blue = string.match(text, "^#(%x%x)(%x%x)(%x%x)")
		if red then
			return tonumber(red, 16) / 255, tonumber(green, 16) / 255, tonumber(blue, 16) / 255
		end
	end
	return r, g, b
end

-- A person's right, up and ahead of the way `a`, as a step in the world. A
-- flat game keeps the two that show and leans the third a little into
-- them, so a level swing still reads side-on and a chop from above.
local function step_of(pen, a, x, y, f)
	local world, s = pen.world, pen.scale
	if world == DEEP then
		return (x * cos(a) - f * sin(a)) * s, y * s, (-x * sin(a) - f * cos(a)) * s
	elseif world == SIDE then
		return (if cos(a) < 0 then -1 else 1) * f * s, (y - 0.9 + 0.35 * x) * s, 0
	end
	local right = x + (y - 1.2) * 0.3
	return (f * cos(a) + right * sin(a)) * s, (f * sin(a) - right * cos(a)) * s, 0
end

-- Drawing -------------------------------------------------------------

local function draw_swing(pen, looks, f, move, u, left, fx, fy, fz)
	local a = f.me.angle
	local side = if move.limb == "left" then -1 else 1
	local r, g, b = read_colour(looks.swing_colour, 0.81, 0.89, 1)
	local grow = f.rules.reach
	for _, bit in ipairs(Poses.swoosh(move, side, u, left)) do
		local x, y, z = step_of(pen, a, bit.x * grow, bit.y, bit.f * grow)
		-- Ways, not places: a flat game's middle is taken off again.
		local ox, oy, oz = step_of(pen, a, 0, 0, 0)
		local tx, ty, tz = step_of(pen, a, bit.tx, bit.ty, bit.tf)
		local rx, ry, rz = step_of(pen, a, bit.rx, bit.ry, bit.rf)
		tx, ty, tz, rx, ry, rz = tx - ox, ty - oy, tz - oz, rx - ox, ry - oy, rz - oz
		local far = sqrt(tx * tx + ty * ty + tz * tz)
		if far > 0.05 * pen.scale then
			tx, ty, tz = tx / far, ty / far, tz / far
			local long, wide = bit.long * far * grow, bit.wide * pen.scale * grow
			local pale = 0.75 * (1 - bit.age)
			x, y, z = fx + x, fy + y, fz + z
			piece(pen, x, y, z, tx, ty, tz, rx, ry, rz, long, wide, r + (1 - r) * pale, g + (1 - g) * pale, b + (1 - b) * pale)
			-- Its cutting edge, brighter and thinner, along the outside.
			local out = sqrt(rx * rx + ry * ry + rz * rz)
			if out > 0.01 then
				local by = wide * 0.5 / out
				piece(pen, x + rx * by, y + ry * by, z + rz * by, tx, ty, tz, rx, ry, rz, long, wide * 0.18, 1, 1, 1)
			end
		end
	end
end

local KINDS = {
	{ 1, 0.7, 0.28 },
	{ 1, 0.5, 0.16 },
	{ 0.62, 0.84, 1 },
	{ 1, 0.86, 0.35 },
	{ 1, 0.3, 0.22 },
}

local function draw_burst(pen, looks, kind, t, tick, x, y, z)
	local colour = KINDS[kind]
	local r, g, b = colour[1], colour[2], colour[3]
	if kind <= EFFECT.heavy then
		r, g, b = read_colour(looks.burst_colour, r, g, b)
	end
	local s = pen.scale
	local flat = pen.world ~= DEEP
	local spikes, ring = Poses.burst(kind, t, tick % 97, flat)
	for i, spike in ipairs(spikes) do
		local sx, sy, sz = spike.x, spike.y, spike.z
		local at = spike.out * s
		-- Its flat side anywhere but along itself.
		local rx, ry, rz = 0, 1, 0
		if flat then
			rx, ry = -sy, sx
		elseif abs(sy) > 0.9 then
			rx, ry = 1, 0
		end
		local pale = if i % 3 == 0 then 0.75 else 0.15
		piece(pen, x + sx * at, y + sy * at, z + sz * at, sx, sy, sz, rx, ry, rz, spike.long * s, spike.wide * s, r + (1 - r) * pale, g + (1 - g) * pale, b + (1 - b) * pale)
	end
	-- The flash at the middle, gone at once.
	if t < 0.45 then
		local size = Poses.BURSTS[kind].far * 0.55 * (1 - t / 0.45) * s
		game.show_piece(if flat then "sphere" else pen.ball, x, y, z, 0, 0, 0, 1, size, size, if flat then 1 else size, 1, 0.97, 0.88)
	end
	if ring then
		local n = 14
		local far, wide = ring.out * s, ring.wide * s
		for i = 1, n do
			local a = (i + 0.5) * 2 * PI / n
			-- Level in 3D, as dust runs out along the ground.
			local cx, cy = cos(a), sin(a)
			local long = 2 * PI * far / n
			if flat then
				piece(pen, x + cx * far, y + cy * far, 0, -cy, cx, 0, cx, cy, 0, long, wide, r, g, b)
			else
				local ux, uy, uz, vx, vy, vz = pen.ux, pen.uy, pen.uz, pen.vx, pen.vy, pen.vz
				local px, py, pz = ux * cx + vx * cy, uy * cx + vy * cy, uz * cx + vz * cy
				local tx, ty, tz = vx * cx - ux * cy, vy * cx - uy * cy, vz * cx - uz * cy
				piece(pen, x + px * far, y + py * far, z + pz * far, tx, ty, tz, px, py, pz, long, wide, r, g, b)
			end
		end
	end
end

-- A curved guard ahead of it, `much` of the way out.
local function draw_guard(pen, a, much, r, g, b, fx, fy, fz)
	local n = 9
	local s = pen.scale
	local ox, oy, oz = step_of(pen, a, 0, 0, 0)
	for i = 1, n do
		local at = (i - (n + 1) / 2) / n * 2
		local turn = at * 0.95
		local x, y, z = step_of(pen, a, sin(turn) * 0.78, 1.12, cos(turn) * 0.78)
		local tx, ty, tz = step_of(pen, a, cos(turn), 0, -sin(turn))
		tx, ty, tz = tx - ox, ty - oy, tz - oz
		local edge = 1 - at * at * 0.75
		local pale = if i % 2 == 0 then 0.35 else 0.1
		local r1, g1, b1 = r + (1 - r) * pale, g + (1 - g) * pale, b + (1 - b) * pale
		if pen.world == SIDE then
			-- Seen from the side it is a bow in front of the chest.
			local up = at * 0.95
			local front = (if cos(a) < 0 then -1 else 1)
			local bx, by = front * cos(up) * 0.62, 0.15 + sin(up) * 0.95
			piece(pen, fx + bx * s, fy + by * s, 0, -sin(up) * front, cos(up), 0, cos(up), sin(up), 0, 0.2 * s, 0.07 * edge * much * s, r1, g1, b1)
		elseif pen.world == TOP then
			local far = sqrt(tx * tx + ty * ty)
			piece(pen, fx + x, fy + y, 0, tx / far, ty / far, 0, -ty / far, tx / far, 0, 0.17 * s, 0.08 * edge * much * s, r1, g1, b1)
		else
			piece(pen, fx + x, fy + y, fz + z, tx / s, ty / s, tz / s, 0, 1, 0, 0.165 * s, 0.95 * edge * much * s, r1, g1, b1)
		end
	end
end

-- Four marks turning slowly round whoever it has locked on to.
local function draw_marker(pen, t, under, seconds)
	local x, y, z = pen.where(t)
	local s = pen.scale
	local size = 0.62 + 0.04 * sin(seconds * 5)
	if pen.world == DEEP then
		y = y - under + 1.05 * s
	end
	local ux, uy, uz, vx, vy, vz = pen.ux, pen.uy, pen.uz, pen.vx, pen.vy, pen.vz
	for i = 0, 3 do
		local a = i * PI / 2 + seconds * 0.8
		local c, d = cos(a), sin(a)
		local px, py, pz = ux * c + vx * d, uy * c + vy * d, uz * c + vz * d
		local tx, ty, tz = vx * c - ux * d, vy * c - uy * d, vz * c - uz * d
		local far = size * s
		piece(pen, x + px * far, y + py * far, z + pz * far, tx, ty, tz, px, py, pz, 0.3 * s, 0.05 * s, 1, 0.42, 0.3)
		piece(pen, x + px * (far - 0.09 * s), y + py * (far - 0.09 * s), z + pz * (far - 0.09 * s), px, py, pz, tx, ty, tz, 0.14 * s, 0.05 * s, 1, 0.85, 0.75)
	end
end

-- Turns a whole body over from its hips: a roll, a fall or a spin. The
-- turn is about a line in the world; a bone keeps it in its own space.
local function turn_body(o, bone, lx, ly, lz, angle, drop)
	local place = game.bone(o, bone)
	local _, _, _, qx, qy, qz, qw = game.bone_world(o, bone)
	if place == nil or qx == nil then
		return
	end
	local s = sin(angle / 2)
	local ax, ay, az, aw = times(lx * s, ly * s, lz * s, cos(angle / 2), qx, qy, qz, qw)
	local bx, by, bz, bw = times(-qx, -qy, -qz, qw, ax, ay, az, aw)
	local mx, my, mz = turned_by(-qx, -qy, -qz, qw, 0, -drop, 0)
	game.set_bone(o, place, mx, my, mz, bx, by, bz, bw)
end

local function draw_body(pen, f, move, now)
	local me = f.me
	local rig = rig_of(game.get(f.o, "melee_fx.rig"))
	if rig == nil or floor(game.get(f.o, "melee_fx.was") / 4096) ~= POSED then
		return
	end
	local s = pen.scale
	local u = through(me, now)
	if me.doing == "strike" and move and move.path == "spin" then
		local side = if move.limb == "left" then -1 else 1
		turn_body(f.o, rig.hips, 0, 1, 0, side * 2 * PI * u, 0)
		return
	end
	local dx, _, dz = Layer.way_of(me.world, me.angle)
	if me.doing == "dodge" and f.rules.dodges == "roll" then
		local over, drop = Poses.over_in_roll(u)
		turn_body(f.o, rig.hips, dz, 0, -dx, over, drop * s)
	elseif me.doing == "down" then
		local over, drop = Poses.over_in_fall((now - me.began) / f.rate, (me.ends - now) / f.rate)
		turn_body(f.o, rig.hips, dz, 0, -dx, over, drop * s)
	end
end

local function show(o, now, seconds, pen, glows)
	local at = game.get(o, "melee_fx.when")
	local f = Layer.see(o)
	local looks = looks_of(o)
	local tick = game.tick()
	if f == nil then
		return
	end
	local me = f.me
	local since = (now - at) / f.rate
	if me.world == 0 or (me.doing == "ready" and me.target == 0 and since > 0.6) then
		return
	end
	pen.world, pen.scale = me.world, f.scale
	pen.thick = 0.02 * f.scale
	pen.shape = looks.glow or "box"
	pen.ball = "sphere"
	local own, theirs = game.get(o, "melee_fx.under")
	local fx, fy, fz
	if me.world == DEEP then
		fx, fy, fz = game.world_position_xyz(o)
		pen.where = game.world_position_xyz
		fy -= own
	else
		fx, fy = game.position(o)
		fz = 0
		pen.where = game.position
	end

	local move = f.set.moves[me.move]
	draw_body(pen, f, move, now)
	if move and looks.swings then
		if me.doing == "strike" then
			draw_swing(pen, looks, f, move, through(me, now), 1, fx, fy, fz)
		elseif me.doing == "recover" then
			local left = 1 - (now - me.began) / f.rate / 0.14
			if left > 0 then
				draw_swing(pen, looks, f, move, 1, left, fx, fy, fz)
			end
		end
	end
	local x, y = game.get(o, "melee_fx.at")
	local z, kind = game.get(o, "melee_fx.deep")
	kind = floor(kind + 0.5)
	if looks.guard and me.doing == "guard" then
		local raised = (now - me.began) / f.rate
		local much = max(0, 1 - raised / 0.3)
		local gold = raised < f.rules.parry
		if (kind == EFFECT.blocked or kind == EFFECT.parried) and since < 0.25 then
			much = max(much, 1 - since / 0.25)
		end
		if much > 0 then
			local face = Layer.facing(me.world, o) or me.angle
			if gold then
				draw_guard(pen, face, much, 1, 0.82, 0.36, fx, fy, fz)
			else
				draw_guard(pen, face, much, 0.55, 0.78, 1, fx, fy, fz)
			end
		end
	end
	if looks.bursts and at > 0 and kind >= 1 then
		local t = since / Poses.BURSTS[kind].life
		if t >= 0 and t < 1 then
			draw_burst(pen, looks, kind, t, at, x, y, z)
		end
	end
	if looks.marker and me.locked == 1 and pen.player and game.exists(me.target) then
		draw_marker(pen, me.target, theirs, seconds)
	end
end

function on_show(objects, dt)
	local tick, rate = game.tick(), game.tick_rate()
	local seconds = game.time()
	-- The drawn moment, between two ticks.
	local now = seconds * rate
	if abs(now - tick) > 2 then
		now = tick
	end
	for _, o in ipairs(objects) do
		local pen = { ux = 1, uy = 0, uz = 0, vx = 0, vy = 1, vz = 0 }
		pen.player = game.player(o)
		local ok, _, _, _, qx, qy, qz, qw = pcall(game.camera_cframe, pen.player or 1)
		if ok and qx then
			-- Across and up as the camera sees them, for what faces it.
			pen.ux, pen.uy, pen.uz = turned_by(qx, qy, qz, qw, 1, 0, 0)
			pen.vx, pen.vy, pen.vz = turned_by(qx, qy, qz, qw, 0, 1, 0)
		end
		show(o, now, seconds, pen)
	end
end
