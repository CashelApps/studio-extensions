-- What the Boss Fights window works out about an attack: how far away a
-- player usually stands for it, and one use of it played on a player who
-- stands still or walks out. The window's live views show the fight itself;
-- this says in words and numbers whether anybody gets out.
local Rules = require("../game/rules")

local View = {}

-- How far a shot is followed, however far it flies.
local FURTHEST = 24
local RATE = 20
local MOST_STEPS = 500

local WAYS = {}
for i = 0, 23 do
	WAYS[i + 1] = { math.cos(i * math.pi / 12), math.sin(i * math.pi / 12) }
end

local function tenth(v)
	return math.floor(v * 10 + 0.5) / 10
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
-- walks out of it (`dodges`). It answers whether the player was hit, and when
-- its last strike begins and it is over.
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
	local rate = math.min(RATE, MOST_STEPS / math.max(long, 0.1))
	local hit, goal = false, nil
	local last = math.max(1, math.ceil(long * rate))
	for n = 0, last do
		local t = n / rate
		-- The fighter goes with a lunge while it strikes.
		if attack.lunge > 0 and t > attack.warn and t <= attack.warn + attack.strike + 1e-6 then
			local gap = me.x - from.x
			from.x = from.x + math.min(attack.lunge / math.max(1, attack.strike * rate), math.max(0, gap - 0.8))
		end
		for _, m in ipairs(marks) do
			if attack.at ~= "self" and t < m.lock then
				if m.follows then
					m.x, m.y = me.x + m.ox, me.y + m.oy
				elseif attack.count == 1 then
					local again = Rules.marks(attack, from, me, 7)[1]
					m.x, m.y, m.turn = again.x, again.y, again.turn
				end
			end
			if not hit and t >= m.strike and t <= m.over + 1e-6 then
				if attack.shape == "shot" then
					local d = (t - m.strike) * attack.speed
					local c, s = math.cos(m.turn), math.sin(m.turn)
					local along = math.max(d - attack.speed / rate, math.min(d, (me.x - m.x) * c + (me.y - m.y) * s))
					local dx, dy = me.x - m.x - c * along, me.y - m.y - s * along
					hit = dx * dx + dy * dy <= (attack.radius + 0.35) ^ 2
				else
					hit = Rules.hits(attack, m, me.x, me.y, 0)
				end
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
	end
	return { hit = hit, strikes = strikes, over = over }
end

return View
