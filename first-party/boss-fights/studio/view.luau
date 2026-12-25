-- The drawings of the Boss Fights window: an attack seen from above at one
-- moment of it, its moments along a line, and how far away each attack is
-- used. It answers numbers in the drawings' own units; the window's file
-- says what is drawn with them.
local Rules = require("../game/rules")

local View = {}

-- The attack's drawing, and the line of its moments under it.
View.WIDE, View.TALL = 640, 360
View.LINE = 616
local EDGE = 26
-- The most pixels a metre takes, so a small attack looks small.
local CLOSEST = 46
-- How far from the fighter the drawing shows, however far an attack goes.
local FURTHEST = 24
local RATE = 20
local MOST_FRAMES = 500

local WAYS = {}
for i = 0, 23 do
	WAYS[i + 1] = { math.cos(i * math.pi / 12), math.sin(i * math.pi / 12) }
end

-- What draws each shape: a ring, a lane, a cone or a cross.
local SEEN = { circle = "round", ring = "round", line = "lane", shot = "lane", cone = "cone", cross = "cross" }
-- The most lines the ground takes, up and down and across.
View.DOWN, View.ACROSS = 11, 6

local function tenth(v)
	return math.floor(v * 10 + 0.5) / 10
end
local function hundredth(v)
	return math.floor(v * 100 + 0.5) / 100
end

-- How far away the player stands when nobody says: the middle of where the
-- attack is used, and inside what it can touch.
function View.usual(attack)
	local far = math.min(attack.far, Rules.reaches(attack))
	return tenth(math.max(attack.near, math.min(12, attack.near + (far - attack.near) * 0.6)))
end

---------------------------------------------------------------------------
-- One use of an attack, moment by moment
---------------------------------------------------------------------------

-- Whether a spot is in a warning the player has seen.
local function threatened(attack, marks, t, x, y, react)
	for _, m in ipairs(marks) do
		if t >= m.show + react and t <= m.over then
			if attack.shape == "shot" then
				local c, s = math.cos(m.turn), math.sin(m.turn)
				local dx, dy = x - m.x, y - m.y
				local along, across = dx * c + dy * s, math.abs(dy * c - dx * s)
				local gone = t > m.strike and (t - m.strike) * attack.speed or 0
				if along > gone - 0.5 and along < attack.length and across < attack.radius + 0.5 then
					return true
				end
			elseif Rules.hits(attack, m, x, y, 0.2) then
				return true
			end
		end
	end
	return false
end

-- Plays an attack once on a player `far` metres away who stands still, or
-- walks out of it (`dodges`). It answers a record for each twentieth of a
-- second and when the player was hit, if they were.
function View.play(attack, player, far, dodges)
	local from, me = { x = 0, y = 0, turn = 0 }, { x = far, y = 0 }
	local marks = Rules.marks(attack, from, me, 7)
	local travel = attack.shape == "shot" and math.min(FURTHEST, attack.length) / attack.speed or attack.strike
	for _, m in ipairs(marks) do
		m.show = m.wait
		m.strike = m.wait + attack.warn
		m.lock = m.strike - attack.lock
		m.over = m.strike + travel
	end
	local strikes = attack.warn + (attack.count - 1) * attack.every
	local over = strikes + math.max(attack.strike, travel)
	local ends = strikes + attack.strike + attack.rest
	local long = math.max(over, ends)
	local rate = math.min(RATE, MOST_FRAMES / math.max(long, 0.1))
	local frames, hit, goal = {}, nil, nil
	local last = math.max(1, math.ceil(long * rate))
	for n = 0, last do
		local t = n / rate
		-- The fighter goes with a lunge while it strikes.
		if attack.lunge > 0 and t > attack.warn and t <= attack.warn + attack.strike + 1e-6 then
			local gap = me.x - from.x
			from.x = from.x + math.min(attack.lunge / math.max(1, attack.strike * rate), math.max(0, gap - 0.8))
		end
		for i, m in ipairs(marks) do
			if attack.at ~= "self" and t < m.lock then
				if m.follows then
					m.x, m.y = me.x + m.ox, me.y + m.oy
				elseif attack.count == 1 then
					local again = Rules.marks(attack, from, me, 7)[1]
					m.x, m.y, m.turn = again.x, again.y, again.turn
				end
			end
			if not hit and t >= m.strike and t <= m.over + 1e-6 then
				local struck
				if attack.shape == "shot" then
					local d = (t - m.strike) * attack.speed
					local c, s = math.cos(m.turn), math.sin(m.turn)
					local along = math.max(d - attack.speed / rate, math.min(d, (me.x - m.x) * c + (me.y - m.y) * s))
					local dx, dy = me.x - m.x - c * along, me.y - m.y - s * along
					struck = dx * dx + dy * dy <= (attack.radius + 0.35) ^ 2
				else
					struck = Rules.hits(attack, m, me.x, me.y, 0)
				end
				hit = struck and { at = t, mark = i } or nil
			end
		end
		if dodges and not hit and threatened(attack, marks, t, me.x, me.y, player.react) then
			if not goal or threatened(attack, marks, t, goal.x, goal.y, player.react) then
				goal = nil
				for k = 1, 48 do
					for _, way in ipairs(WAYS) do
						local x, y = me.x + way[1] * k * 0.25, me.y + way[2] * k * 0.25
						if not threatened(attack, marks, t, x, y, player.react) then
							goal = { x = x, y = y }
							break
						end
					end
					if goal then
						break
					end
				end
			end
			if goal then
				local dx, dy = goal.x - me.x, goal.y - me.y
				local d = math.sqrt(dx * dx + dy * dy)
				local step = math.min(d, player.speed / rate)
				if d > 1e-6 then
					me.x, me.y = me.x + dx / d * step, me.y + dy / d * step
				end
			end
		end
		local spots = {}
		for i, m in ipairs(marks) do
			spots[i] = { x = m.x, y = m.y, turn = m.turn }
		end
		frames[n + 1] = { t = t, from = from.x, x = me.x, y = me.y, goal = goal, marks = spots, hit = hit ~= nil }
	end
	return { frames = frames, marks = marks, hit = hit, long = long, strikes = strikes, over = over, rate = rate }
end

---------------------------------------------------------------------------
-- The drawing from above
---------------------------------------------------------------------------

-- The room an attack takes: how far left, right and to the sides anything
-- of it reaches, in metres.
local function bounds(attack, played)
	local left, right, side = -1, 1, 1
	local function take(x, y, r)
		left, right = math.min(left, x - r), math.max(right, x + r)
		side = math.max(side, math.abs(y) + r)
	end
	local first, last = played.frames[1], played.frames[#played.frames]
	for i, m in ipairs(played.marks) do
		for _, frame in ipairs({ first, last }) do
			local at = frame.marks[i]
			if attack.shape == "line" or attack.shape == "shot" then
				take(at.x, at.y, attack.width / 2)
				local long = attack.length
				take(at.x + math.cos(at.turn) * long, at.y + math.sin(at.turn) * long, 0.6)
			elseif attack.shape == "cross" then
				take(at.x, at.y, attack.length)
			elseif attack.shape == "cone" then
				local half = math.min(180, attack.angle / 2)
				for _, off in ipairs({ -half, -half / 2, 0, half / 2, half }) do
					local a = at.turn + math.rad(off)
					take(at.x + math.cos(a) * m.outer, at.y + math.sin(a) * m.outer, 0.2)
				end
			else
				take(at.x, at.y, m.outer)
			end
		end
	end
	for _, frame in ipairs(played.frames) do
		take(frame.x, frame.y, 0.9)
		take(frame.from, 0, 0.9)
	end
	return math.max(left, -FURTHEST), math.min(right, FURTHEST), math.min(side, FURTHEST * 0.6)
end

-- A round number of metres that takes about `px` pixels.
local function ruler(scale, px)
	for _, metres in ipairs({ 1, 2, 5, 10, 20, 50 }) do
		if metres * scale >= px then
			return metres
		end
	end
	return 100
end

-- One moment of an attack, `share` of the way through it from 0 to 1, for
-- the window to draw. `m1` to `m12` are its marks and `off` ones don't show.
function View.moment(attack, player, played, share)
	local n = math.floor(math.max(0, math.min(1, share)) * (#played.frames - 1) + 0.5) + 1
	local frame = played.frames[n]
	local t = frame.t
	local left, right, side = bounds(attack, played)
	local scale = math.min(CLOSEST, (View.WIDE - EDGE * 2) / (right - left), (View.TALL - EDGE * 2) / (side * 2))
	local ox, oy = View.WIDE / 2 - (left + right) / 2 * scale, View.TALL / 2
	local function X(x)
		return tenth(ox + x * scale)
	end
	local function Y(y)
		return tenth(oy + y * scale)
	end
	local metres = ruler(scale, 60)
	local step = metres * scale
	local start = played.frames[1]
	local out = {
		shape = SEEN[attack.shape],
		-- The fighter, and how near and far from it this is used.
		fx = X(frame.from), fy = Y(0), he = tenth(math.max(8, 0.55 * scale)),
		near = tenth(attack.near * scale), far = tenth(math.min(FURTHEST * 1.5, attack.far) * scale),
		-- The player, where they stood first and where they are off to.
		px = X(frame.x), py = Y(frame.y), me = tenth(math.max(5, 0.35 * scale)), hx = X(start.x), hy = Y(start.y),
		goes = frame.goal and not frame.hit and 1 or 0, moved = (math.abs(frame.x - start.x) + math.abs(frame.y - start.y)) > 0.1 and 0.5 or 0,
		tx = X(frame.goal and frame.goal.x or frame.x), ty = Y(frame.goal and frame.goal.y or frame.y),
		hit = frame.hit and 1 or 0,
		ruler = tenth(step), metres = metres .. " m",
	}
	-- Lines on the ground a step of the ruler apart, counted from the fighter.
	for i = 1, View.DOWN do
		local x = ox % step + (i - 1) * step
		out["v" .. i] = x <= View.WIDE and tenth(x) or -9
	end
	for i = 1, View.ACROSS do
		local y = oy % step + (i - 1) * step
		out["l" .. i] = y <= View.TALL and tenth(y) or -9
	end
	for i = 1, Rules.MOST_MARKS do
		local m, at = played.marks[i], frame.marks[i]
		-- `on` and `fill` are how strongly its ground and its filling show.
		local one = { on = 0, fill = 0, x = 0, y = 0, turn = 0, c = 0, w = 0, fc = 0, fw = 0, r = 0, l = 0, h = 0, g = 0, b = 0, s = 0 }
		if m and t + 1e-6 >= m.show then
			local struck, gone = t + 1e-6 >= m.strike, t > m.over + 1e-6
			local ready = math.max(0.02, math.min(1, (t - m.show) / math.max(0.05, attack.warn)))
			one.on = gone and 0.15 or 1
			one.fill = gone and 0 or struck and 0.95 or 0.45
			one.x, one.y, one.turn = X(at.x), Y(at.y), tenth(math.deg(at.turn))
			local outer = m.outer * scale
			if out.shape == "round" then
				-- A ring is a thick circle, and a full one is as thick as it is wide.
				local inner = m.inner * scale
				local grown = (outer - inner) * ready
				one.c, one.w, one.r = tenth((inner + outer) / 2), tenth(outer - inner), tenth(outer)
				one.fc, one.fw = tenth(inner + grown / 2), tenth(grown)
			elseif out.shape == "cone" then
				one.r, one.g = tenth(outer), tenth(outer * ready)
			elseif out.shape == "cross" then
				one.l, one.w = tenth(attack.length * scale), tenth(attack.width * scale)
				one.g = tenth(math.max(attack.width / 2, attack.length * ready) * scale)
			else
				one.l = tenth(math.min(attack.length, FURTHEST * 1.5) * scale)
				one.w = tenth(math.max(3, (attack.shape == "shot" and attack.radius * 2 or attack.width) * scale))
				one.h = tenth(-one.w / 2)
				if attack.shape == "shot" then
					one.on = gone and 0 or struck and 0.4 or 1
					one.b = tenth(math.max(0, math.min(attack.length, (t - m.strike) * attack.speed)) * scale)
					one.s = struck and not gone and tenth(math.max(4, attack.radius * scale)) or 0
				else
					one.g = tenth(one.l * ready)
				end
			end
		end
		out["m" .. i] = one
	end
	-- A cone's edge, for a cone 100 across: points on it, with one between
	-- each two for the curve to bend by.
	local half = math.rad(math.min(359.9, attack.shape == "cone" and attack.angle or 90) / 2)
	for i = 0, 8 do
		local a = -half + half * i / 4
		local far = i % 2 == 1 and 100 / math.cos(half / 4) or 100
		out["ax" .. i + 1], out["ay" .. i + 1] = tenth(math.cos(a) * far), tenth(math.sin(a) * far)
	end
	return out, t
end

-- The line of an attack's moments: where each begins and how long it lasts,
-- with the player's own time to get out laid under the warning.
function View.moments(attack, player, played, t)
	local scale = View.LINE / math.max(0.1, played.long)
	local function X(s)
		return tenth(s * scale)
	end
	local given, need = Rules.dodge(attack, player)
	local still = attack.at == "self" and attack.shape ~= "shot"
	local lock = still and 0 or math.max(0, attack.warn - attack.lock)
	local from = attack.warn - math.min(attack.warn, attack.shape == "shot" and attack.lock or given)
	local react = need > 0 and math.min(player.react, need) or 0
	local out = {
		at = X(math.min(t, played.long)), lock = X(lock), locked = X(attack.warn - lock), warn = X(attack.warn),
		strike = X(played.strikes + attack.strike - attack.warn),
		over = X(played.strikes + attack.strike), rest = X(attack.rest), ends = X(played.long),
		sees = X(from), react = X(react), walk = X(math.max(0, math.min(need, played.long - from) - react)),
		late = need > given + 1e-6 and 1 or 0, out_by = X(math.min(played.long, from + need)),
		walks = need > 0 and 1 or 0,
		says_warn = Rules.tidy(attack.warn) .. " s", says_end = Rules.tidy(hundredth(played.strikes + attack.strike + attack.rest)) .. " s",
	}
	for i = 2, 12 do
		local there = i <= attack.count
		out["k" .. i] = there and X(attack.warn + (i - 1) * attack.every) or 0
	end
	return out, given, need
end

---------------------------------------------------------------------------
-- How far away each attack is used
---------------------------------------------------------------------------

View.REACH_LINE = 440

-- A bar for each attack of a fighter from where it starts being used to
-- where it stops, and where the fighter likes to stand.
function View.reaches(fighter, picked)
	local most = math.max(4, fighter.wait * 1.15, fighter.keep * 1.15)
	for _, attack in ipairs(fighter.attacks) do
		most = math.max(most, math.min(40, attack.far))
	end
	local step = ruler(1, most / 5)
	most = math.min(40, math.ceil(most / step) * step)
	local scale = View.REACH_LINE / most
	local out = { keep = tenth(fighter.keep * scale), wait = tenth(math.min(most, fighter.wait) * scale), waits = 1 }
	for i = 1, 5 do
		local at = step * i
		out["t" .. i] = { on = at <= most + 1e-6 and 1 or 0, x = tenth(math.min(most, at) * scale), says = at .. " m" }
	end
	for i = 1, Rules.MOST_ATTACKS do
		local attack = fighter.attacks[i]
		out["r" .. i] = attack and {
			on = 1, name = #attack.name > 18 and string.sub(attack.name, 1, 17) .. "…" or attack.name,
			x = tenth(math.min(most, attack.near) * scale),
			w = tenth(math.max(3, (math.min(most, attack.far) - math.min(most, attack.near)) * scale)),
			me = attack.id == picked and 1 or 0,
		} or { on = 0, name = "", x = 0, w = 0, me = 0 }
	end
	return out
end

---------------------------------------------------------------------------
-- A fighter's phases along its health
---------------------------------------------------------------------------

View.HEALTH_LINE = 616

function View.health(fighter, picked)
	local out = {}
	for i = 1, Rules.MOST_PHASES do
		local phase, after = fighter.phases[i], fighter.phases[i + 1]
		local from, to = phase and (i == 1 and 1 or phase.at) or 0, after and after.at or 0
		out["b" .. i] = {
			on = phase and 1 or 0,
			-- Health runs out to the left, so a phase starts at its right end.
			x = tenth(to * View.HEALTH_LINE), w = tenth(math.max(0, (from - to) * View.HEALTH_LINE - 2)),
			mid = tenth((from + to) / 2 * View.HEALTH_LINE), cut = tenth(from * View.HEALTH_LINE),
			says = phase and (from - to > 0.09 and tostring(i) or "") or "",
			at = phase and math.floor(from * 100 + 0.5) .. "%" or "",
			me = i == picked and 1 or 0,
		}
	end
	return out
end

---------------------------------------------------------------------------
-- The small drawing of a group: who attacks the player at once
---------------------------------------------------------------------------

-- Who attacks at once: a player in the middle at 110, 90, whoever has their
-- turn close by, the rest waiting on a wider ring, and shooters further out.
-- `near` and `far` are how many of each there are at the most.
function View.turns(fight, near, far)
	local out = {}
	near, far = math.min(near, 8), math.min(far, 4)
	local turns = math.min(near, fight.turns)
	for i = 1, 8 do
		local there, goes = i <= near, i <= turns
		local a
		if goes then
			a = -math.pi / 2 + (i - (turns + 1) / 2) * math.min(0.85, 5.6 / math.max(1, turns))
		else
			local rest = near - turns
			a = math.pi / 2 + (i - turns - (rest + 1) / 2) * math.min(0.8, 5.2 / math.max(1, rest))
		end
		local r = goes and 32 or 60
		out["t" .. i] = {
			on = there and 1 or 0, goes = goes, x = tenth(110 + math.cos(a) * r), y = tenth(90 + math.sin(a) * r),
			ix = tenth(110 + math.cos(a) * 14), iy = tenth(90 + math.sin(a) * 14),
		}
	end
	local shoot = math.min(far, fight.far_turns)
	for i = 1, 4 do
		local side = i % 2 == 1 and -1 or 1
		local y = i <= 2 and 34 or 146
		out["s" .. i] = { on = i <= far and 1 or 0, goes = i <= shoot, x = 110 + side * 92, y = y, ix = 110 + side * 16, iy = tenth(90 + (y - 90) * 0.17) }
	end
	return out
end

return View
