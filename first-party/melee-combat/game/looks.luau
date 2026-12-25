-- What a fight looks like. `poses.luau` works out where things go; this
-- puts them on the object: its hands, feet and chest through the engine's
-- own rig controls each tick, or the model's or sprite's own clips, and
-- the streaks, bursts, guard and lock-on mark as each frame is drawn.
-- None of it changes who hits whom.
local Core = require(game.ReplicatedStorage["cashel-melee_combat-core"])
local Layer = require(game.ReplicatedStorage["cashel-melee_combat-layer"])
local Poses = require(game.ReplicatedStorage["cashel-melee_combat-poses"])
local Weapons = require(game.ReplicatedStorage["cashel-melee_combat-weapons"])

local abs, cos, floor, max, min = math.abs, math.cos, math.floor, math.max, math.min
local sin, sqrt = math.sin, math.sqrt
local PI = math.pi
local SIDE, TOP, DEEP = Layer.SIDE, Layer.TOP, Layer.DEEP
local EFFECT = Layer.EFFECT
local FIGHTER = "cashel.melee_combat.fighter"
-- What the looks keep, and what they read of the fight, by name: a game may
-- have fighters and none of their looks.
local FX = {
	at = "melee_fx.at",
	deep = "melee_fx.deep",
	when = "melee_fx.when",
	under = "melee_fx.under",
	rig = "melee_fx.rig",
	bones = "melee_fx.bones",
	tops = "melee_fx.tops",
	was = "melee_fx.was",
	hands = "melee_fx.hands",
	health = "melee_fx.health",
	stamina = "melee_fx.stamina",
	rival = "melee_fx.rival",
}
local FIGHT = Layer.FIGHT
-- The colour of a swing whose looks say none.
local SWING = { 0.5, 0.74, 1 }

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
local WORDED, NO_RIG = 98, 99

-- Any other skeleton, a person's own or a body of jointed parts, is read by
-- the words in its bones' names, once. Its state keeps the places of the
-- bones it found, in this order, then its tops: six to a number, each one
-- up from its place so 0 is a part it lacks.
local PLACES = { "right_arm", "right_hand", "left_arm", "left_hand", "right_leg", "right_foot", "left_leg", "left_foot", "spine", "chest" }
local function read_rig(o)
	local names, holders = {}, {}
	for at = 0, min(game.bone_count(o), 255) - 1 do
		local _, parent, name = game.bone(o, at)
		names[at + 1], holders[at + 1] = name, if parent then parent + 1 else nil
	end
	local rig = Poses.read_rig(names, holders)
	if rig == nil then
		return false
	end
	local kept = { 0, 0, 0, 0 }
	for i = 1, #PLACES + #rig.tops do
		local bone = if i <= #PLACES then rig[PLACES[i]] else rig.tops[i - #PLACES]
		local number = (i - 1) // 6 + 1
		kept[number] += (table.find(names, bone) or 0) * 256 ^ ((i - 1) % 6)
	end
	game.set(o, FX.bones, kept[1], kept[2])
	game.set(o, FX.tops, kept[3], kept[4])
	return true
end

local function kept_rig(o)
	local a, b = game.get(o, FX.bones)
	local c, d = game.get(o, FX.tops)
	local rig, i = { tops = {} }, 0
	for _, number in ipairs({ a, b, c, d }) do
		for _ = 1, 6 do
			local at = number % 256
			i, number = i + 1, number // 256
			if at > 0 then
				local _, _, name = game.bone(o, at - 1)
				if PLACES[i] then
					rig[PLACES[i]] = name
				else
					table.insert(rig.tops, name)
				end
			end
		end
	end
	return if #rig.tops > 0 then rig else nil
end

local known = {}
local function rig_of(at, o)
	if at == WORDED then
		return kept_rig(o)
	end
	local names, rig = RIGS[at], known[at]
	if names == nil or rig then
		return rig
	end
	rig = {}
	for i, bone in ipairs(BONES) do
		if i <= 3 then
			rig[bone] = names[i]
		else
			rig["right_" .. bone] = both(names[i], names[8])
			rig["left_" .. bone] = both(names[i], names[9])
		end
	end
	rig.tops = { rig.hips }
	-- Where every call starts afresh, nothing can be kept.
	if not table.isfrozen(known) then
		known[at] = rig
	end
	return rig
end

local function find_rig(o)
	for at = 1, #RIGS do
		local whole = true
		for part, name in pairs(rig_of(at)) do
			if part ~= "tops" and game.bone(o, name) == nil then
				whole = false
				break
			end
		end
		if whole then
			return at
		end
	end
	return if read_rig(o) then WORDED else NO_RIG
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

-- TURNS ----------------------------------------------------------------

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

-- The same for a way rather than a place.
local function way_in(pen, a, x, y, f)
	local px, py, pz = step_of(pen, a, x, y, f)
	local ox, oy, oz = step_of(pen, a, 0, 0, 0)
	return px - ox, py - oy, pz - oz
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
		return if shows == "stance" then { "stance" } elseif shows == "struck" then { "struck", "hurt" } else {}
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
-- (a pose, a clip or neither) and what else it was showing.
local POSED, PLAYED = 1, 2
local SHOWS = { "blocked", "parry", "stance", "struck" }
local HOW = 8192
-- The marks of the poses that only breathe, a stance and a raised guard, each
-- with what it is doing then, and how many times a second those are moved.
local QUIET = { [3 * 1024] = 0, [4] = 4 }
local BREATHES = 30
-- How many ticks a crowd's skeletons are found over.
local SPREAD = 8
-- How long a blow it stands through rocks it for, in seconds.
local STRUCK = 0.3
-- How long it keeps its hands up after a fight, in seconds, and how fast it
-- can go with them up, in its own heights a second.
local STANCE, STROLL = 1.6, 2.6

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
		return Poses.blow(move, doing, u, Core.LEAD, turned)
	elseif shows == "parry" then
		return Poses.parry(since / 0.4)
	elseif shows == "stance" then
		return Poses.stance(now / f.rate)
	elseif shows == "struck" then
		-- Rocked the way the blow went, on its feet. Hands that were down stay
		-- down.
		local _, went = game.get(f.o, FX.when)
		local ahead, aside = way_from(Layer.facing(me.world, f.o) or me.angle, went / 1000 - 4)
		local pose = Poses.hurt(since / STRUCK, ahead, aside, 1)
		if me.target == 0 and (me.began == 0 or now - me.began > STANCE * f.rate) then
			pose.right, pose.left = nil, nil
		end
		return pose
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

-- WHAT IT HOLDS --------------------------------------------------------

local function read_colour(text, r, g, b)
	if type(text) == "string" then
		local red, green, blue = string.match(text, "^#(%x%x)(%x%x)(%x%x)")
		if red then
			return tonumber(red, 16) / 255, tonumber(green, 16) / 255, tonumber(blue, 16) / 255
		end
	end
	return r, g, b
end

-- What a fighter holds: what its looks say, or what its style fights with,
-- as long as the game's own Weapon when it holds one.
local function weapon_of(pen, looks, f)
	local kind = looks.weapon
	if pen.lie then
		return pen.held
	end
	return Poses.WEAPONS[if kind == "auto" or kind == "none" then f.rules.style else kind]
end

-- Readies the pen for the game's own Weapon in a fighter's hands: how its
-- model lies, how long it is and the colour of its streak. Looks that name a
-- plain weapon keep it.
local function take_weapon(pen, looks, f)
	local holding = f.rules.holding
	pen.lie, pen.held, pen.asset, pen.streak = nil, nil, nil, nil
	if not holding or looks.weapon ~= "auto" then
		return
	end
	local asset = if pen.world == DEEP then holding.model else holding.picture
	if type(asset) == "string" and asset ~= "" then
		pen.asset = "asset:" .. asset
	end
	pen.lie = Weapons.lie(holding)
	pen.held = Weapons.shape(holding, pen.lie, Poses.WEAPONS[f.rules.style], pen.asset ~= nil)
	pen.size, pen.wide = holding.size, holding.wide
	pen.tint = { read_colour(holding.colour, 1, 1, 1) }
	if type(holding.streak) == "string" and string.sub(holding.streak, 8, 9) ~= "00" then
		pen.streak = { read_colour(holding.streak, SWING[1], SWING[2], SWING[3]) }
	end
end

-- HANDS ----------------------------------------------------------------

-- How far a wrist bends to bring its fist in line with what it holds, in
-- radians. Past that the handle lies aslant in the fist.
local BEND = 0.8
-- How long the arms take to come up into a pose and to go back to the
-- model's own animation, in seconds.
local RAISES, LOWERS = 0.07, 0.2
-- How far past the wrist, away from the shoulder, a palm is on a body the
-- engine finds no grips on.
local PALM = 0.08
-- A person's own metres, for a way rather than a place.
local WHOLE = { world = DEEP, scale = 1 }

-- The way a weapon points and the way its edge leads at `now`, in the world.
-- `place` is where a pose has the hand that holds it, and `raised` whether
-- one has it up.
local function weapon_way(pen, f, weapon, move, shows, now, rigged, hand, place, raised)
	local me = f.me
	local part, a, u = me.doing, me.angle, through(me, now)
	if part == "ready" then
		part = if shows == "parry" then "parry" elseif shows == "stance" or raised then "ready" else "hangs"
	elseif part == "guard" and shows == "parry" then
		part = "parry"
	end
	if part == "parry" then
		u = min(1, (now - game.get(f.o, FX.when)) / f.rate / 0.4)
	end
	local blow = if MOVING[me.doing] then move else nil
	if not blow then
		a = Layer.facing(me.world, f.o) or a
	end
	local x, y, z, ex, ey, ez = Poses.weapon(weapon, blow, part, u, Core.LEAD, rigged, hand, place[1], place[2], place[3])
	x, y, z = way_in(pen, a, x, y, z)
	return x, y, z, way_in(pen, a, ex, ey, ez)
end

-- One hand of a model with a skeleton, in the world and as its own animation
-- has it: its wrist, and the grip the engine finds in every palm, which has
-- the knuckles ahead of it and the thumb's side up. `out` is the way from
-- the wrist to the grip and `bone` how the hand's bone is turned, both as
-- the grip sees them. Nil for a model with no such grip.
local function hand_of(o, rig, name)
	local ok, x, y, z, qx, qy, qz, qw = pcall(game.bone_world, o, rig[name .. "_hand"])
	local marked, gx, gy, gz, px, py, pz, pw = pcall(game.point, o, name .. "Grip")
	if not ok or not marked or qw == nil or pw == nil then
		return nil
	end
	return {
		x = x, y = y, z = z,
		grip = { px, py, pz, pw },
		out = { turned_by(-px, -py, -pz, pw, gx - x, gy - y, gz - z) },
		bone = { times(-px, -py, -pz, pw, qx, qy, qz, qw) },
	}
end

-- Where a wrist asked to go to a place in the world ends up, and the way the
-- forearm behind it points. An arm's bones keep their lengths, so one asked
-- too far stops short, and its elbow hangs down and a little out.
local function reached(o, rig, name, face, x, y, z)
	local hand, elbow = game.bone(o, rig[name .. "_hand"])
	local top = game.bone(o, rig[name .. "_arm"])
	for _ = 1, 3 do
		-- Past a bone that only twists the forearm.
		local _, above = game.bone(o, elbow)
		if elbow == top or above == nil or above == top then
			break
		end
		elbow = above
	end
	local sx, sy, sz = game.bone_world(o, top)
	local ex, ey, ez = game.bone_world(o, elbow)
	local hx, hy, hz = game.bone_world(o, hand)
	local upper = sqrt((ex - sx) ^ 2 + (ey - sy) ^ 2 + (ez - sz) ^ 2)
	local fore = sqrt((hx - ex) ^ 2 + (hy - ey) ^ 2 + (hz - ez) ^ 2)
	local dx, dy, dz = x - sx, y - sy, z - sz
	local far = max(0.0001, sqrt(dx * dx + dy * dy + dz * dz))
	dx, dy, dz = dx / far, dy / far, dz / far
	far = min(far, upper + fore)
	x, y, z = sx + dx * far, sy + dy * far, sz + dz * far
	local along = (upper * upper - fore * fore + far * far) / (2 * far)
	local high = sqrt(max(0, upper * upper - along * along))
	local bx, by, bz = step_of(WHOLE, face, if name == "right" then 0.4 else -0.4, -0.8, -0.3)
	local on = bx * dx + by * dy + bz * dz
	bx, by, bz = bx - dx * on, by - dy * on, bz - dz * on
	high /= max(0.0001, sqrt(bx * bx + by * by + bz * bz))
	local ax, ay, az = dx * (far - along) - bx * high, dy * (far - along) - by * high, dz * (far - along) - bz * high
	local long = max(0.0001, sqrt(ax * ax + ay * ay + az * az))
	return x, y, z, ax / long, ay / long, az / long
end

-- How a grip is turned in the world to hold something that points along
-- `t`, at the end of a forearm along `a`: the fist closes square to the arm,
-- and the wrist bends as far as it can towards the way the thing points.
local function fist(tx, ty, tz, ax, ay, az)
	local on = tx * ax + ty * ay + tz * az
	-- With a thing in line with the arm, the thumb is on top.
	local lift = 0.15
	local ux, uy, uz = tx - ax * (on + lift * ay), ty - ay * (on + lift * ay) + lift, tz - az * (on + lift * ay)
	local long = max(0.0001, sqrt(ux * ux + uy * uy + uz * uz))
	ux, uy, uz = ux / long, uy / long, uz / long
	local bend = min(BEND, math.acos(max(-1, min(1, tx * ux + ty * uy + tz * uz))))
	local s, c = sin(bend) * (if on < 0 then -1 else 1), cos(bend)
	return turn_along(uy * az - uz * ay, uz * ax - ux * az, ux * ay - uy * ax, ax * c - ux * s, ay * c - uy * s, az * c - uz * s)
end

-- How a posed hand's bone is turned, as its object sees it, to hold its
-- weapon. Nil for a hand with none, or one the engine finds no grip in.
local function turn_to_hold(f, rig, weapon, move, shows, name, place, under)
	if not (weapon and weapon[name]) then
		return nil
	end
	local hold = hand_of(f.o, rig, name)
	if hold == nil then
		return nil
	end
	local face = Layer.facing(f.me.world, f.o) or f.me.angle
	local ox, oy, oz = game.world_position_xyz(f.o)
	local x, y, z = step_of({ world = DEEP, scale = f.scale }, face, place[1], place[2], place[3])
	local ax, ay, az
	x, y, z, ax, ay, az = reached(f.o, rig, name, face, ox + x, oy + y - under, oz + z)
	local tx, ty, tz = weapon_way(WHOLE, f, weapon, move, shows, f.now, true, if name == "right" then 1 else -1, place, true)
	local qx, qy, qz, qw = game.world_rotation(f.o)
	local bone = hold.bone
	local gx, gy, gz, gw = fist(tx, ty, tz, ax, ay, az)
	gx, gy, gz, gw = times(gx, gy, gz, gw, bone[1], bone[2], bone[3], bone[4])
	return { times(-qx, -qy, -qz, qw, gx, gy, gz, gw) }
end

-- How far the arms are up in a pose, from 0 to 1, as the engine eases them.
local function arms_up(f, now)
	local since = game.get(f.o, FX.hands)
	if since == 0 then
		return 0
	end
	local t = max(0, now - abs(since)) / f.rate
	return if since > 0 then Poses.ease(t / RAISES) else 1 - Poses.ease(t / LOWERS)
end

-- Where the grip of a hand is as it is drawn and how it is turned: where the
-- model's own animation has it, `up` of the way to where the pose does.
-- With a way for its weapon to point, the animation's wrist bends to it.
local function grip_of(f, rig, name, slot, up, face, tx, ty, tz)
	local o = f.o
	local hold = hand_of(o, rig, name)
	if hold == nil then
		return nil
	end
	local gx, gy, gz, gw = hold.grip[1], hold.grip[2], hold.grip[3], hold.grip[4]
	if tx and up < 1 then
		local ux, uy, uz = turned_by(gx, gy, gz, gw, 0, 1, 0)
		local cx, cy, cz = uy * tz - uz * ty, uz * tx - ux * tz, ux * ty - uy * tx
		local s = sqrt(cx * cx + cy * cy + cz * cz)
		local bend = min(BEND, math.atan2(s, ux * tx + uy * ty + uz * tz))
		if s > 0.001 and bend > 0.01 then
			local k = sin(bend / 2) / s
			local bone = hold.bone
			local qx, qy, qz, qw = times(gx, gy, gz, gw, bone[1], bone[2], bone[3], bone[4])
			gx, gy, gz, gw = times(cx * k, cy * k, cz * k, cos(bend / 2), gx, gy, gz, gw)
			local bx, by, bz, bw = times(cx * k, cy * k, cz * k, cos(bend / 2), qx, qy, qz, qw)
			local at = game.bone(o, rig[name .. "_hand"])
			game.set_bone(o, at, 0, 0, 0, times(-qx, -qy, -qz, qw, bx, by, bz, bw))
		end
	end
	local x, y, z = hold.x, hold.y, hold.z
	if up > 0 then
		local kind, _, _, _, _, _, _, target, px, py, pz, hx, hy, hz, hw = game.ik(o, slot)
		if target ~= nil then
			local qx, qy, qz, qw = game.world_rotation(o)
			local ox, oy, oz = game.world_position_xyz(o)
			px, py, pz = turned_by(qx, qy, qz, qw, px, py, pz)
			x, y, z = Poses.mix(x, ox + px, up), Poses.mix(y, oy + py, up), Poses.mix(z, oz + pz, up)
			x, y, z = reached(o, rig, name, face, x, y, z)
			if kind == "Transform" then
				local bone = hold.bone
				hx, hy, hz, hw = times(qx, qy, qz, qw, hx, hy, hz, hw)
				hx, hy, hz, hw = times(hx, hy, hz, hw, -bone[1], -bone[2], -bone[3], bone[4])
				local near = if gx * hx + gy * hy + gz * hz + gw * hw < 0 then -1 else 1
				gx, gy, gz, gw = Poses.mix(gx * near, hx, up), Poses.mix(gy * near, hy, up), Poses.mix(gz * near, hz, up), Poses.mix(gw * near, hw, up)
				local long = max(0.0001, sqrt(gx * gx + gy * gy + gz * gz + gw * gw))
				gx, gy, gz, gw = gx / long, gy / long, gz / long, gw / long
			end
		end
	end
	local ox, oy, oz = turned_by(gx, gy, gz, gw, hold.out[1], hold.out[2], hold.out[3])
	return x + ox, y + oy, z + oz, gx, gy, gz, gw
end

-- The middle of a palm on a body the engine finds no grip on.
local function past(x, y, z, sx, sy, sz, s)
	local dx, dy, dz = x - sx, y - sy, z - sz
	local far = sqrt(dx * dx + dy * dy + dz * dz)
	if far < 0.01 then
		return x, y, z
	end
	local on = PALM * s / far
	return x + dx * on, y + dy * on, z + dz * on
end

local function palm_of(o, rig, name, s)
	local ok, x, y, z = pcall(game.bone_world, o, rig[name .. "_hand"])
	if not ok or x == nil then
		return nil
	end
	local also, ax, ay, az = pcall(game.bone_world, o, rig[name .. "_arm"])
	if not also or ax == nil then
		return x, y, z
	end
	return past(x, y, z, ax, ay, az, s)
end

-- Puts a pose on the skeleton, with its hands turned to `weapon`. A part the
-- pose leaves out goes back to the model's own animation, over a moment.
local function strike_pose(f, rig, pose, under, weapon, move, shows)
	local o, scale = f.o, f.scale
	for _, control in ipairs(CONTROLS) do
		local place = if rig[control.root] and rig[control.tip] then pose[control.pose] else nil
		local kind, _, _, _, _, on, _, target, x, y, z, qx, qy, qz, qw = game.ik(o, control.slot)
		if place then
			local turn = turn_to_hold(f, rig, weapon, move, shows, control.pose, place, under)
			local wants = if turn then "Transform" else control.kind
			if kind ~= wants or not on then
				game.set_ik(o, control.slot, wants, rig[control.root], rig[control.tip], 1, RAISES, true, control.order)
			end
			-- A person's right, up and ahead, in the object's own space.
			local px, py, pz = place[1] * scale, place[2] * scale - under, -place[3] * scale
			local tx, ty, tz, tw = 0, 0, 0, 1
			if turn then
				tx, ty, tz, tw = turn[1], turn[2], turn[3], turn[4]
			end
			if target == nil or abs(px - x) + abs(py - y) + abs(pz - z) > 0.004 or abs(tx * qx + ty * qy + tz * qz + tw * qw) < 0.99999 then
				game.set_ik_goal(o, control.slot, "target", o, px, py, pz, tx, ty, tz, tw)
			end
		elseif kind ~= nil and on then
			game.set_ik(o, control.slot, kind, rig[control.root], rig[control.tip], 1, LOWERS, false, control.order)
		end
	end
	local since, up = game.get(o, FX.hands), pose.right ~= nil
	if up ~= (since > 0) then
		game.set(o, FX.hands, if up then f.now else -f.now)
	end
end

-- BARS AND FEET --------------------------------------------------------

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
	local most, left = game.setting(o, "stamina", FIGHTER), game.get(o, FIGHT.stamina)
	local target = game.get(o, FIGHT.target)
	bar(o, FX.health, Layer.health_share(o))
	bar(o, FX.stamina, if most <= 0 then -1 elseif left < 0 then 1 else min(1, left / most))
	bar(o, FX.rival, if target ~= 0 then Layer.health_share(target) else -1)
end

-- How far below their places a fighter's feet are, and those of whoever it
-- is locked on to. Drawing can't ask, so it is kept here for it.
local function feet_of(o)
	local ok, under = pcall(game.underside, o)
	return if ok and under then floor(under * 100 + 0.5) / 100 else 0
end

local function tell_feet(o)
	local target = game.get(o, FIGHT.target)
	local own, theirs = feet_of(o), if target ~= 0 then feet_of(target) else 0
	local was_own, was_theirs = game.get(o, FX.under)
	if abs(own - was_own) > 0.005 or abs(theirs - was_theirs) > 0.005 then
		game.set(o, FX.under, own, theirs)
	end
end

-- Whether it keeps its hands up: it has somebody to fight or has only just
-- stopped, stands on the ground and isn't running.
local function ready_for_more(f)
	local me = f.me
	if me.target == 0 and (me.began == 0 or f.now - me.began > STANCE * f.rate) then
		return false
	end
	if me.world ~= DEEP then
		return true
	end
	local vx, vy, vz = game.velocity_xyz(f.o)
	local most = STROLL * f.scale
	return vx * vx + vz * vz < most * most and abs(vy) < 1.5
end

function on_tick(self, dt)
	local ok, doing = pcall(game.get, self, FIGHT.doing)
	if not ok or doing == nil then
		return
	end
	local played = game.player(self) ~= nil
	if played then
		tell_bars(self)
	end
	local was = game.get(self, FX.was)
	local now, rate = game.tick(), game.tick_rate()
	local at = game.get(self, FX.when)
	local at_rig = game.get(self, FX.rig)
	-- A pose that only breathes is moved a few times a second, each fighter
	-- of a crowd on a tick of its own.
	local beats = (now + self) % max(1, floor(rate / BREATHES)) == 0
	if at_rig == 0 and (now + self) % SPREAD == 0 then
		-- Before its first blow too, so what it holds is in its hand. A crowd
		-- that starts together takes turns, so no one tick has it all to do.
		local boned, bones = pcall(game.bone_count, self)
		if boned and bones > 0 then
			at_rig, beats = find_rig(self), true
			game.set(self, FX.rig, at_rig)
		end
	end
	if doing == 0 and was == 0 and now - at > 30 and game.get(self, FIGHT.target) == 0 then
		if played and beats then
			tell_feet(self)
		end
		return
	end
	if not beats and QUIET[was - POSED * HOW] == doing and now - at > rate / 2 then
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

	-- A block and a parry show on whoever made them for a moment, and so
	-- does a blow that didn't stagger whoever it hit.
	local shows, since = nil, (now - at) / f.rate
	if at > 0 and (me.doing == "guard" or me.doing == "ready") then
		local _, kind = game.get(self, FX.deep)
		if kind == EFFECT.blocked and since < 0.22 and me.doing == "guard" then
			shows = "blocked"
		elseif kind == EFFECT.parried and since < 0.4 then
			shows = "parry"
		elseif (kind == EFFECT.hit or kind == EFFECT.heavy) and since < STRUCK and me.doing == "ready" and me.began <= at and abs(at - me.hurt_at) <= 1 then
			shows = "struck"
		end
	end
	if shows == nil and me.doing == "ready" and ready_for_more(f) then
		shows = "stance"
	end
	local moving = MOVING[me.doing] == true
	local move = if moving then f.set.moves[me.move] else nil
	local mark = (if moving then 1 else doing) + (if move then f.set.at[me.move] else 0) * 16 + (table.find(SHOWS, shows or "") or 0) * 1024
	local how = floor(was / HOW)
	if was % HOW ~= mark or (moving and me.doing == "wind_up" and me.began == now) then
		if how == PLAYED then
			local old = was % 16
			local last = f.set.moves[f.set.order[floor(was / 16) % 64] or ""]
			stop_clip(self, looks, if old == 1 then "strike" else Core.DOING[old + 1], last, SHOWS[floor(was / 1024) % 8])
		end
		how = if how == POSED then POSED else 0
		if poses ~= "worked_out" and mark ~= 0 and play_clip(f, looks, me.doing, move, shows) then
			if how == POSED then
				local rig = rig_of(game.get(self, FX.rig), self)
				strike_pose(f, rig, {}, 0)
			end
			how = PLAYED
		end
	end

	if how ~= PLAYED and me.world == DEEP and poses ~= "clips" then
		local rig = rig_of(at_rig, self)
		if rig then
			local turned = pcall(game.bone_world, self, rig.tops[1])
			local pose = pose_for(f, move, shows, since, turned)
			if pose or how == POSED then
				local pen = { world = DEEP }
				if looks.weapon ~= "none" then
					take_weapon(pen, looks, f)
					pen.shows = weapon_of(pen, looks, f)
				end
				strike_pose(f, rig, pose or {}, (game.get(self, FX.under)), pen.shows, move, shows)
			end
			how = if pose then POSED else 0
		end
	end
	local shown = mark + how * HOW
	if mark == 0 and how == 0 then
		shown = 0
	end
	if shown ~= was then
		game.set(self, FX.was, shown)
	end
end

-- EACH FRAME -----------------------------------------------------------

-- One piece `long` along `t` and `wide` along `r`, middle at a place.
local function piece(pen, x, y, z, tx, ty, tz, rx, ry, rz, long, wide, r, g, b)
	if pen.world == DEEP then
		local qx, qy, qz, qw = turn_along(tx, ty, tz, rx, ry, rz)
		game.show_piece(pen.shape, x, y, z, qx, qy, qz, qw, long, pen.thick, wide, r, g, b)
	else
		local a = math.atan2(ty, tx) / 2
		game.show_piece(if pen.shape == pen.spark then "sphere" else "box", x, y, 0, 0, 0, sin(a), cos(a), long, wide, 1, r, g, b)
	end
end

-- A sliver that comes to a point at both ends.
local function sliver(pen, x, y, z, tx, ty, tz, long, wide, r, g, b)
	local thick = pen.thick
	pen.shape, pen.thick = pen.spark, wide
	-- It is as thick as it is wide, so any way across it does.
	local rx, ry, rz = 0, 1, 0
	if pen.world ~= DEEP then
		rx, ry = -ty, tx
	elseif abs(ty) > 0.9 then
		rx, ry = 1, 0
	end
	piece(pen, x, y, z, tx, ty, tz, rx, ry, rz, long, wide, r, g, b)
	pen.shape, pen.thick = pen.glow, thick
end

-- Drawing -------------------------------------------------------------

-- The strips a streak is drawn as, from its outer edge in: how far across it
-- each lies, how much of its width it takes, and how much of its colour it
-- keeps.
local STRIPS = {
	{ at = 0.08, wide = 0.16, keeps = 1 },
	{ at = 0.26, wide = 0.2, keeps = 0.9 },
	{ at = 0.48, wide = 0.24, keeps = 0.78 },
	{ at = 0.8, wide = 0.4, keeps = 0.64 },
}

-- Draws a streak from its ribbon, `grow` times its size: soft strips that
-- fade inwards, and a thin bright edge along the outside. A flat game's lie
-- in its plane, however the blow runs.
local function draw_streak(pen, looks, a, ribbon, grow, fx, fy, fz)
	local n = #ribbon
	if n < 2 then
		return
	end
	local r, g, b = read_colour(looks.swing_colour, SWING[1], SWING[2], SWING[3])
	if pen.streak then
		r, g, b = pen.streak[1], pen.streak[2], pen.streak[3]
	end
	local s = pen.scale
	-- Ways, not places: a flat game's middle is taken off again.
	local ox, oy, oz = step_of(pen, a, 0, 0, 0)
	local places = table.create(n)
	for i, at in ipairs(ribbon) do
		local x, y, z = step_of(pen, a, at.x * grow, at.y, at.f * grow)
		local ix, iy, iz = step_of(pen, a, at.ix, at.iy, at.if_)
		local wide = at.wide * grow
		places[i] = { fx + x, fy + y, fz + z, (ix - ox) * wide, (iy - oy) * wide, (iz - oz) * wide, at.wide * grow * s }
	end
	for i = 2, n do
		local one, two = places[i - 1], places[i]
		local rx, ry, rz = one[4] + two[4], one[5] + two[5], one[6] + two[6]
		local fades = 1 - (i - 1.5) / (n - 1)
		local wide = (one[7] + two[7]) / 2
		for k = 0, #STRIPS do
			local strip = STRIPS[k]
			local at = if strip then strip.at else 0
			local ax, ay, az = one[1] + one[4] * at, one[2] + one[5] * at, one[3] + one[6] * at
			local bx, by, bz = two[1] + two[4] * at, two[2] + two[5] * at, two[3] + two[6] * at
			local tx, ty, tz = ax - bx, ay - by, az - bz
			local far = sqrt(tx * tx + ty * ty + tz * tz)
			if far > 0.004 * s then
				tx, ty, tz = tx / far, ty / far, tz / far
				local x, y, z = (ax + bx) / 2, (ay + by) / 2, (az + bz) / 2
				if strip then
					-- Palest at the blade and its edge, deepest at its tail.
					local pale, keeps = 0.55 * fades * strip.keeps, strip.keeps
					pen.shape, pen.thick = pen.haze, 0.004 * s
					piece(pen, x, y, z, tx, ty, tz, rx, ry, rz, far, wide * strip.wide, (r + (1 - r) * pale) * keeps, (g + (1 - g) * pale) * keeps, (b + (1 - b) * pale) * keeps)
				else
					-- The edge, whitest where the blow is now.
					local pale = 0.75 * fades
					pen.shape, pen.thick = pen.glow, 0.01 * s
					piece(pen, x, y, z, tx, ty, tz, rx, ry, rz, far * 1.04, max(0.004 * s, min(wide * 0.09, 0.022 * s)) * (0.3 + 0.7 * fades), r + (1 - r) * pale, g + (1 - g) * pale, b + (1 - b) * pale)
				end
			end
		end
	end
	pen.shape, pen.thick = pen.glow, 0.02 * s
end

-- The streak of a blow, `u` of the way along its path. With `follows` it is
-- the streak of the weapon, hand or foot the poses move, and `turned` is
-- whether they turn the whole body too. Without, there is nothing to follow
-- and it runs as far out as the blow reaches.
local function draw_swing(pen, looks, f, move, u, left, follows, turned, fx, fy, fz)
	local a = f.me.angle
	local first = if move.limb == "left" then -1 else 1
	if not follows then
		draw_streak(pen, looks, a, Poses.swoosh(move, first, u, left), f.rules.reach, fx, fy, fz)
		return
	end
	local weapon = weapon_of(pen, looks, f)
	local both = move.limb == "both" or move.path == "flurry" or move.path == "spin"
	for hand = first, -first, -2 * first do
		-- The other hand has a streak of its own only with a weapon in it.
		if hand == first or (both and weapon and weapon[if hand > 0 then "right" else "left"]) then
			local slip = pen.slips and pen.slips[hand] or { 0, 0, 0 }
			draw_streak(pen, looks, a, Poses.trail(weapon, move, u, left, Core.LEAD, turned, hand), 1, fx + slip[1], fy + slip[2], fz + slip[3])
		end
	end
end

-- A way across the picture, `a` round from the camera's right.
local function across(pen, a)
	local c, s = cos(a), sin(a)
	return pen.ux * c + pen.vx * s, pen.uy * c + pen.vy * s, pen.uz * c + pen.vz * s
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
		local pale = if i % 3 == 0 then 0.75 else 0.15
		sliver(pen, x + sx * at, y + sy * at, z + sz * at, sx, sy, sz, spike.long * s, spike.wide * s, r + (1 - r) * pale, g + (1 - g) * pale, b + (1 - b) * pale)
	end
	-- The flash at the middle: a star facing the camera, gone at once.
	if t < 0.5 then
		local left = 1 - t * 2
		local far = Poses.BURSTS[kind].flash * (0.55 + 0.45 * left) * s
		for i = 0, 3 do
			local a = (tick % 97) * 0.7 + i * PI / 4
			local tx, ty, tz = across(pen, a)
			local long = far * (if i % 2 == 0 then 1 else 0.6)
			sliver(pen, x, y, z, tx, ty, tz, long, 0.07 * far * left, 1, 0.97, 0.88)
		end
	end
	if ring then
		local n = 24
		local far, wide = ring.out * s, ring.wide * s
		pen.shape = pen.haze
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
		pen.shape = pen.glow
	end
end

-- The lines a guard is drawn between, from its lower rim to its upper.
local LINES = { -1, -0.45, 0.45, 1 }

-- A curved guard ahead of it, `much` of the way open: a clear lens between
-- two bright rims that meet at its ends.
local function draw_guard(pen, a, much, r, g, b, fx, fy, fz)
	local n = 12
	local s, world = pen.scale, pen.world
	local front = if cos(a) < 0 then -1 else 1
	local lines = {}
	for k, line in ipairs(LINES) do
		local places = table.create(n + 1)
		for i = 0, n do
			local at = i / n * 2 - 1
			local open = line * (1 - at * at) * much
			local turn = at * 0.95
			if world == SIDE then
				-- Seen from the side it is a bow in front of the chest.
				local far = 1 + 0.12 * open
				places[i + 1] = { fx + front * cos(turn) * 0.64 * far * s, fy + (0.15 + sin(turn) * 0.9 * far) * s, 0 }
			else
				local far = if world == TOP then 0.78 + 0.1 * open else 0.66 - 0.14 * open * open
				local x, y, z = step_of(pen, a, sin(turn) * far, if world == TOP then 1.2 else 1.26 + 0.4 * open, cos(turn) * far)
				places[i + 1] = { fx + x, fy + y, fz + z }
			end
		end
		lines[k] = places
	end
	-- A piece of the band between two lines, or of the first line itself when
	-- `wide` says how thick to draw it.
	local function band(one, two, i, wide, r1, g1, b1)
		local p, q, u, v = one[i], two[i], one[i + 1], two[i + 1]
		local rx, ry, rz = (q[1] + v[1] - p[1] - u[1]) / 2, (q[2] + v[2] - p[2] - u[2]) / 2, (q[3] + v[3] - p[3] - u[3]) / 2
		local over = sqrt(rx * rx + ry * ry + rz * rz)
		if wide then
			q, v = p, u
		end
		local tx, ty, tz = (u[1] + v[1] - p[1] - q[1]) / 2, (u[2] + v[2] - p[2] - q[2]) / 2, (u[3] + v[3] - p[3] - q[3]) / 2
		local long = sqrt(tx * tx + ty * ty + tz * tz)
		if over > 0.002 * s and long > 0.002 * s then
			piece(pen, (p[1] + q[1] + u[1] + v[1]) / 4, (p[2] + q[2] + u[2] + v[2]) / 4, (p[3] + q[3] + u[3] + v[3]) / 4, tx / long, ty / long, tz / long, rx / over, ry / over, rz / over, long * 1.03, wide or over, r1, g1, b1)
		end
	end
	for i = 1, n do
		pen.shape, pen.thick = pen.haze, 0.004 * s
		for k = 2, #LINES do
			local keeps = if k == 3 then 0.6 else 0.85
			band(lines[k - 1], lines[k], i, nil, r * keeps, g * keeps, b * keeps)
		end
		-- The rims are thickest and palest in the middle.
		local at = (i - 0.5) / n * 2 - 1
		local middle = 1 - at * at
		local wide, pale = (0.008 + 0.018 * middle) * (0.4 + 0.6 * much) * s, 0.65 * middle
		local r1, g1, b1 = r + (1 - r) * pale, g + (1 - g) * pale, b + (1 - b) * pale
		pen.shape, pen.thick = pen.glow, 0.012 * s
		band(lines[1], lines[#LINES], i, wide, r1, g1, b1)
		band(lines[#LINES], lines[1], i, wide, r1, g1, b1)
	end
	pen.shape, pen.thick = pen.glow, 0.02 * s
end

-- Four short arcs turning slowly round whoever it has locked on to, each
-- palest and widest in its middle with a point that aims in.
local function draw_marker(pen, t, under, seconds)
	local x, y, z = pen.where(t)
	local s = pen.scale
	local far = (0.62 + 0.03 * sin(seconds * 5)) * s
	if pen.world == DEEP then
		y = y - under + 1.05 * s
	end
	local ux, uy, uz, vx, vy, vz = pen.ux, pen.uy, pen.uz, pen.vx, pen.vy, pen.vz
	local bend = 0.21
	for i = 0, 3 do
		local middle = (i + 0.5) * PI / 2 + seconds * 0.6
		for k = -1, 1 do
			local c, d = cos(middle + k * bend), sin(middle + k * bend)
			local px, py, pz = ux * c + vx * d, uy * c + vy * d, uz * c + vz * d
			local tx, ty, tz = vx * c - ux * d, vy * c - uy * d, vz * c - uz * d
			local ends = abs(k)
			local wide = (0.042 - 0.015 * ends) * s
			piece(pen, x + px * far, y + py * far, z + pz * far, tx, ty, tz, px, py, pz, far * bend * 1.04, wide, 1, 0.62 - 0.2 * ends, 0.5 - 0.2 * ends)
			if k == 0 then
				local near = far - 0.075 * s
				sliver(pen, x + px * near, y + py * near, z + pz * near, px, py, pz, 0.09 * s, 0.024 * s, 1, 0.9, 0.8)
			end
		end
	end
end

-- A round shield on the back of a hand, facing the way `t`.
local function draw_shield(pen, x, y, z, tx, ty, tz, ex, ey, ez, s, r, g, b)
	local thick = pen.thick
	-- Its flat side runs along what is neither the way it faces nor up.
	local rx, ry, rz = ey * tz - ez * ty, ez * tx - ex * tz, ex * ty - ey * tx
	local far = sqrt(rx * rx + ry * ry + rz * rz)
	if far < 0.01 or pen.world ~= DEEP then
		return
	end
	rx, ry, rz = rx / far, ry / far, rz / far
	x, y, z = x + tx * 0.07 * s, y + ty * 0.07 * s, z + tz * 0.07 * s
	-- Planks across, each as long as the circle is wide there.
	local up = sqrt(ex * ex + ey * ey + ez * ez)
	ex, ey, ez = ex / up, ey / up, ez / up
	for i = -3, 3 do
		local at = i * 0.095
		local long = 2 * sqrt(0.34 * 0.34 - at * at)
		local pale = if i % 2 == 0 then 1 else 0.82
		pen.thick = 0.03 * s
		piece(pen, x + ex * at * s, y + ey * at * s, z + ez * at * s, rx, ry, rz, ex, ey, ez, long * s, 0.094 * s, 0.44 * pale, 0.2 * pale, 0.16 * pale)
	end
	for i = 0, 11 do
		local a = i * PI / 6
		local c, d = cos(a), sin(a)
		local px, py, pz = rx * c + ex * d, ry * c + ey * d, rz * c + ez * d
		local qx, qy, qz = ex * c - rx * d, ey * c - ry * d, ez * c - rz * d
		pen.thick = 0.045 * s
		piece(pen, x + px * 0.335 * s, y + py * 0.335 * s, z + pz * 0.335 * s, qx, qy, qz, px, py, pz, 0.185 * s, 0.04 * s, r, g, b)
	end
	game.show_piece("sphere", x + tx * 0.02 * s, y + ty * 0.02 * s, z + tz * 0.02 * s, 0, 0, 0, 1, 0.15 * s, 0.15 * s, 0.15 * s, r, g, b)
	pen.thick = thick
end

local STUFF = {
	grip = { 0.2, 0.13, 0.1 },
	gold = { 0.78, 0.58, 0.24 },
	wood = { 0.42, 0.27, 0.16 },
	shine = { 0.95, 0.97, 1 },
}

-- The game's own Weapon in a hand: its model, or in a flat game its
-- picture, with its grip at the palm, pointing along `t` and its sharp side
-- towards `e`, `s` times its size. Answers whether the game has it to draw.
local function draw_model(pen, x, y, z, tx, ty, tz, ex, ey, ez, s)
	local lie = pen.lie
	local ahead, lead, grip, tint = lie.ahead, lie.lead, lie.grip, pen.tint
	local big = s * pen.size
	if pen.world ~= DEEP then
		-- A picture has its sharp side on one hand of the way it points. Where
		-- that side should lead the other way, it is drawn mirrored. A blow
		-- straight ahead leads with neither, and then it hangs below.
		local wants = tx * ey - ty * ex
		if abs(wants) < 0.2 * sqrt(ex * ex + ey * ey) then
			wants = -tx
		end
		local flip = if wants * (ahead[1] * lead[2] - ahead[2] * lead[1]) < 0 then -1 else 1
		local a = (math.atan2(ty, tx) - math.atan2(ahead[2], flip * ahead[1])) / 2
		local gx, gy = turned_by(0, 0, sin(a), cos(a), flip * grip[1] * big, grip[2] * big, 0)
		-- `size` is how long its longer side is.
		local across, tall = big * min(1, pen.wide), big / max(1, pen.wide)
		return (pcall(game.show_piece, pen.asset, x - gx, y - gy, 0, 0, 0, sin(a), cos(a), flip * across, tall, 1, tint[1], tint[2], tint[3]))
	end
	-- From the way it lies in its own space to the way the hand holds it.
	local ax, ay, az, aw = turn_along(ahead[1], ahead[2], ahead[3], lead[1], lead[2], lead[3])
	local bx, by, bz, bw = turn_along(tx, ty, tz, ex, ey, ez)
	local qx, qy, qz, qw = times(bx, by, bz, bw, -ax, -ay, -az, aw)
	local gx, gy, gz = turned_by(qx, qy, qz, qw, grip[1] * big, grip[2] * big, grip[3] * big)
	return (pcall(game.show_piece, pen.asset, x - gx, y - gy, z - gz, qx, qy, qz, qw, big, big, big, tint[1], tint[2], tint[3]))
end

-- A weapon in its hands: the game's own when it holds one, or a plain one
-- for a fighter whose game gives it nothing to hold. `turned` is how
-- draw_body turned the body over, if it did: the hands it reads are from
-- before that. Answers whether it drew one.
local function draw_weapon(pen, looks, f, move, now, turned, fx, fy, fz)
	local me = f.me
	local weapon = weapon_of(pen, looks, f)
	local fights = MOVING[me.doing] and move ~= nil
	if weapon == nil or (pen.world ~= DEEP and not fights) or game.seat_of(f.o) ~= nil then
		return false
	end
	local shown = game.get(f.o, FX.was)
	local how, shows = floor(shown / HOW), SHOWS[floor(shown / 1024) % 8]
	local drawn = now
	if how == POSED then
		-- The arms are where this tick put them, so the weapon is too.
		now = f.now
	end
	if looks.weapon == "auto" then
		-- Its own weapon comes first, and so do clips that may show one, unless
		-- the game says what it holds.
		local ok, thing = pcall(game.in_hand, f.o)
		if (ok and thing) or (pen.world ~= DEEP and how == PLAYED) or (how == PLAYED and not pen.asset) then
			return false
		end
	end
	local rig = if pen.world == DEEP then rig_of(game.get(f.o, FX.rig), f.o) else nil
	local pose = nil
	if how == POSED or fights then
		pose = pose_for(f, move, shows, (now - game.get(f.o, FX.when)) / f.rate, rig ~= nil)
	end
	local facing = Layer.facing(me.world, f.o) or me.angle
	local up = if rig then arms_up(f, drawn) else 0
	local sr, sg, sb = read_colour(looks.weapon_colour, 0.74, 0.79, 0.86)
	if pen.lie and (pen.tint[1] < 1 or pen.tint[2] < 1 or pen.tint[3] < 1) then
		sr, sg, sb = pen.tint[1], pen.tint[2], pen.tint[3]
	end
	pen.slips = {}
	-- Steel and wood take the light; only swings and sparks glow.
	pen.shape = "box"
	for hand = 1, -1, -2 do
		local name = if hand > 0 then "right" else "left"
		local parts = weapon[name]
		local shield = weapon.shield and hand < 0
		if parts or shield then
			-- Where the pose alone has it.
			local place = pose and pose[name] or { hand * 0.27, 0.86, 0.1 }
			local face = if how == POSED or not fights then facing else me.angle
			local wx, wy, wz = step_of(pen, face, place[1], place[2], place[3])
			wx, wy, wz = fx + wx, fy + wy, fz + wz
			local px, py, pf = past(place[1], place[2], place[3], hand * 0.18, 1.42, 0, 1)
			local hx, hy, hz = step_of(pen, face, px, py, pf)
			hx, hy, hz = fx + hx, fy + hy, fz + hz

			local tx, ty, tz, ex, ey, ez
			if shield then
				local guards = me.doing == "guard" or shows == "parry"
				local out = if guards then 0.15 elseif me.doing == "ready" and up == 0 and shows ~= "stance" then -0.9 else -0.45
				tx, ty, tz = way_in(pen, facing, out, 0, 1)
				ex, ey, ez = way_in(pen, facing, 0, 1, 0)
			else
				tx, ty, tz, ex, ey, ez = weapon_way(pen, f, weapon, move, shows, now, rig ~= nil, hand, place, up > 0)
				if rig and up < 1 and (how == POSED or me.doing == "ready") then
					-- On its way between hanging and held up.
					local x, y, z = way_in(pen, facing, weapon.hangs[1] * hand, weapon.hangs[2], weapon.hangs[3])
					tx, ty, tz = Poses.mix(x, tx, up), Poses.mix(y, ty, up), Poses.mix(z, tz, up)
				end
			end
			if rig then
				-- A clip of its own leads the weapon by the hand; anything else
				-- leads the hand by the weapon.
				local led = how == PLAYED and not shield
				local slot = if hand > 0 then 4 else 5
				local x, y, z, gx, gy, gz, gw
				if shield or led then
					x, y, z, gx, gy, gz, gw = grip_of(f, rig, name, slot, up, facing)
				else
					x, y, z, gx, gy, gz, gw = grip_of(f, rig, name, slot, up, facing, tx, ty, tz)
				end
				if x == nil and up < 1 then
					x, y, z = palm_of(f.o, rig, name, pen.scale)
				elseif x and led then
					tx, ty, tz = turned_by(gx, gy, gz, gw, 0, 1, 0)
				end
				if gw and not shield and (led or not fights) then
					-- Its edge is on the knuckles' side.
					ex, ey, ez = turned_by(gx, gy, gz, gw, 0, 0, 1)
				end
				if x then
					hx, hy, hz = x, y, z
				end
			end
			if turned then
				wx, wy, wz = turned.place(wx, wy, wz)
				hx, hy, hz = turned.place(hx, hy, hz)
				tx, ty, tz = turned.way(tx, ty, tz)
				ex, ey, ez = turned.way(ex, ey, ez)
			end
			-- How far from the pose's own place it is, for its streak to follow.
			pen.slips[hand] = { hx - wx, hy - wy, hz - wz }
			local far = sqrt(tx * tx + ty * ty + tz * tz)
			if far > 0.05 * pen.scale then
				tx, ty, tz = tx / far, ty / far, tz / far
				-- Drawn flat, it looks shorter as it swings towards the camera, and
				-- never longer than it is.
				local s = if pen.world == DEEP then pen.scale else min(far, pen.scale)
				if shield then
					draw_shield(pen, hx, hy, hz, tx, ty, tz, ex, ey, ez, s, sr, sg, sb)
				elseif not (pen.asset and draw_model(pen, hx, hy, hz, tx, ty, tz, ex, ey, ez, s)) then
					for _, bit in ipairs(parts) do
						local c = STUFF[bit.of]
						local r, g, b = sr, sg, sb
						if c then
							r, g, b = c[1], c[2], c[3]
						end
						local mid, long = (bit.from + bit.to) / 2 * s, (bit.to - bit.from) * s
						pen.thick = bit.thick * s
						local x, y, z = hx + tx * mid, hy + ty * mid, hz + tz * mid
						if bit.aside then
							-- The way its edge leads, square to the way it points.
							local along = ex * tx + ey * ty + ez * tz
							local wx, wy, wz = ex - tx * along, ey - ty * along, ez - tz * along
							local out = bit.aside * s / max(0.001, sqrt(wx * wx + wy * wy + wz * wz))
							x, y, z = x + wx * out, y + wy * out, z + wz * out
						end
						piece(pen, x, y, z, tx, ty, tz, ex, ey, ez, long, (bit.across or bit.wide) * s, r, g, b)
					end
				end
			end
		end
	end
	pen.thick, pen.shape = 0.02 * f.scale, pen.glow
	return true
end

-- Turns a whole body over: a roll, a fall or a spin. The turn is about a
-- line in the world through its hips, or `middle` of a body whose parts
-- share none; a bone keeps it in its own space. It answers the same turn
-- for a place and for a way in the world.
local function turn_body(o, tops, middle, lx, ly, lz, angle, drop)
	local s, c = sin(angle / 2), cos(angle / 2)
	-- The same turn for what is drawn beside the body.
	local function way(x, y, z)
		return turned_by(lx * s, ly * s, lz * s, c, x, y, z)
	end
	local hx, hy, hz = nil, nil, nil
	if #tops > 1 then
		hx, hy, hz = middle[1], middle[2], middle[3]
	end
	local function place(x, y, z)
		x, y, z = way(x - hx, y - hy, z - hz)
		return x + hx, y + hy - drop, z + hz
	end
	for _, bone in ipairs(tops) do
		local at = game.bone(o, bone)
		local x, y, z, qx, qy, qz, qw = game.bone_world(o, bone)
		if at == nil or qx == nil then
			return nil
		end
		if hx == nil then
			hx, hy, hz = x, y, z
		end
		local ax, ay, az, aw = times(lx * s, ly * s, lz * s, c, qx, qy, qz, qw)
		local bx, by, bz, bw = times(-qx, -qy, -qz, qw, ax, ay, az, aw)
		local tx, ty, tz = place(x, y, z)
		local mx, my, mz = turned_by(-qx, -qy, -qz, qw, tx - x, ty - y, tz - z)
		game.set_bone(o, at, mx, my, mz, bx, by, bz, bw)
	end
	return { way = way, place = place }
end

local function draw_body(pen, f, move, now, fx, fy, fz)
	local me = f.me
	local rig = rig_of(game.get(f.o, FX.rig), f.o)
	if rig == nil or floor(game.get(f.o, FX.was) / HOW) ~= POSED then
		return nil
	end
	local s = pen.scale
	local u = through(me, now)
	local middle = { fx, fy + 0.95 * s, fz }
	if move and move.path == "spin" and (me.doing == "wind_up" or me.doing == "strike") then
		local on = Poses.along("spin", me.doing, u, Core.LEAD)
		local side = if move.limb == "left" then -1 else 1
		return if on then turn_body(f.o, rig.tops, middle, 0, 1, 0, side * 2 * PI * on, 0) else nil
	end
	local dx, _, dz = Layer.way_of(me.world, me.angle)
	local ahead = way_from(Layer.facing(me.world, f.o) or me.angle, me.angle)
	if me.doing == "dodge" and f.rules.dodges == "roll" then
		local over, drop = Poses.over_in_roll(u, ahead)
		return turn_body(f.o, rig.tops, middle, dz, 0, -dx, over, drop * s)
	elseif me.doing == "down" then
		local over, drop = Poses.over_in_fall((now - me.began) / f.rate, (me.ends - now) / f.rate, ahead)
		return turn_body(f.o, rig.tops, middle, dz, 0, -dx, over, drop * s)
	end
	return nil
end

local function show(o, now, seconds, pen, glows)
	local at = game.get(o, FX.when)
	local f = Layer.see(o)
	local looks = looks_of(o)
	local tick = game.tick()
	if f == nil then
		return
	end
	local me = f.me
	local since = (now - at) / f.rate
	local armed = looks.weapon ~= "none"
	if me.world == 0 and armed then
		-- Before its first blow nothing has measured it yet.
		me.world = if pcall(game.world_position_xyz, o) then DEEP else 0
	end
	if me.world == 0 or (me.doing == "ready" and me.target == 0 and since > 0.6 and not (armed and me.world == DEEP)) then
		return
	end
	pen.world, pen.scale = me.world, f.scale
	pen.thick = 0.02 * f.scale
	pen.glow = looks.glow or "box"
	pen.spark, pen.haze = looks.spark or "sphere", looks.haze or pen.glow
	pen.shape = pen.glow
	local own, theirs = game.get(o, FX.under)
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

	take_weapon(pen, looks, f)
	local move = f.set.moves[me.move]
	local turned = draw_body(pen, f, move, now, fx, fy, fz)
	local drawn = armed and draw_weapon(pen, looks, f, move, now, turned, fx, fy, fz)
	if move and looks.swings then
		local how = floor(game.get(o, FX.was) / HOW)
		local follows = how == POSED or (drawn and how ~= PLAYED)
		local rigged = rig_of(game.get(o, FX.rig), o) ~= nil
		if me.doing == "wind_up" or me.doing == "strike" then
			local on = Poses.along(move.path, me.doing, through(me, if how == POSED then f.now else now), Core.LEAD)
			if on then
				draw_swing(pen, looks, f, move, on, 1, follows, rigged, fx, fy, fz)
			end
		elseif me.doing == "recover" then
			local left = 1 - (now - me.began) / f.rate / 0.14
			if left > 0 then
				draw_swing(pen, looks, f, move, 1, left, follows, rigged, fx, fy, fz)
			end
		end
	end
	local x, y = game.get(o, FX.at)
	local z, kind = game.get(o, FX.deep)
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
	Weapons.forget()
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
