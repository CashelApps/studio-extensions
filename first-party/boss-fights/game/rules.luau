-- The rules of a fight: who attacks when, where the warning on the ground
-- lies, who it hits, when a boss changes, and whether a player can win.
--
-- Nothing here knows an engine. There is no call into one, and the file
-- keeps to plain Lua 5.1, so the same file runs in any engine or tool that
-- runs Lua, and `portable/answers.json` holds a copy in another language to
-- the same answers. Places are flat (`x`, `y`): a top-down or side-on game
-- uses its own two axes, a 3D game its ground. Times in the book are
-- seconds; the rules count ticks, with the game's `rate` of ticks a second.
local Rules = {}

Rules.BOOK = 1
Rules.MOST_ATTACKS = 12
Rules.MOST_PHASES = 6
Rules.MOST_MARKS = 12
Rules.MOST_WAVES = 8
Rules.MOST_FIGHTERS = 24
Rules.MOST_FIGHTS = 24
-- How many fighters may be in play before a phase can call no more in.
Rules.CROWD = 48

Rules.SHAPES = { "circle", "ring", "cone", "line", "cross", "shot" }
Rules.PLACES = { "self", "ahead", "target", "around" }
Rules.ROLES = { "boss", "elite", "soldier", "shooter", "helper" }
Rules.WINS = { "all", "boss" }

-- What a fighter is doing.
Rules.IDLE = 0
Rules.READY = 1
Rules.WARN = 2
Rules.STRIKE = 3
Rules.REST = 4
Rules.DOWN = 5
Rules.ROAR = 6
Rules.HOME = 7
Rules.MODES = { [0] = "waiting", "ready", "warning", "striking", "resting", "staggered", "roaring", "going home" }

local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs
local sin, cos, sqrt, pi, huge = math.sin, math.cos, math.sqrt, math.pi, math.huge
-- Lua 5.3 and later give `math.atan` both parts.
local two_part = math.atan2 or function(y, x)
	return math.atan(y, x)
end

local function held(v, low, high)
	if v < low then
		return low
	elseif v > high then
		return high
	end
	return v
end

local function turned(a)
	a = a % (2 * pi)
	if a > pi then
		a = a - 2 * pi
	end
	return a
end

local function rounded(v, step)
	return floor(v / step + 0.5) * step
end

-- Seconds as whole ticks: nothing above zero is less than one tick.
local function ticks(seconds, rate)
	if seconds <= 0 then
		return 0
	end
	return max(1, floor(seconds * rate + 0.5))
end
Rules.ticks = ticks

-- The next number of a sequence: a value from 0 up to 1, and the seed to
-- pass next time. Whole numbers a double holds exactly, so every machine and
-- every language gets the same ones.
function Rules.random(seed)
	seed = floor(seed) % 2147483647
	if seed <= 0 then
		seed = 1
	end
	seed = (seed * 16807) % 2147483647
	return (seed - 1) / 2147483646, seed
end

---------------------------------------------------------------------------
-- The book: what may be written in it, and what each part starts at.
---------------------------------------------------------------------------

local function number(key, default, low, high, unit)
	return { key = key, kind = "number", default = default, min = low, max = high, unit = unit }
end
local function whole(key, default, low, high, unit)
	return { key = key, kind = "whole", default = default, min = low, max = high, unit = unit }
end
local function text(key, most)
	return { key = key, kind = "text", default = "", most = most }
end
local function choice(key, default, options)
	return { key = key, kind = "choice", default = default, options = options }
end

-- One attack: its warning on the ground, its strike and its rest.
Rules.ATTACK = {
	text("id", 24),
	text("name", 40),
	choice("shape", "circle", Rules.SHAPES),
	choice("at", "target", Rules.PLACES),
	number("radius", 2.5, 0.1, 60, "m"),
	number("inner", 1.5, 0, 59, "m"),
	number("angle", 90, 5, 360, "degrees"),
	number("length", 8, 0.2, 200, "m"),
	number("width", 1.5, 0.1, 60, "m"),
	number("speed", 10, 0.2, 200, "m a second"),
	number("near", 0, 0, 200, "m"),
	number("far", 6, 0.2, 200, "m"),
	number("warn", 1, 0, 10, "s"),
	number("lock", 0.5, 0, 10, "s"),
	number("strike", 0.15, 0.02, 10, "s"),
	number("rest", 0.7, 0, 10, "s"),
	number("cooldown", 3, 0, 120, "s"),
	whole("damage", 10, 0, 9999, "points"),
	number("push", 4, 0, 100, "m a second"),
	number("tall", 2.5, 0.1, 100, "m"),
	whole("count", 1, 1, Rules.MOST_MARKS),
	number("every", 0.25, 0, 5, "s"),
	number("spread", 3, 0, 60, "m"),
	number("fan", 20, 0, 180, "degrees"),
	number("lunge", 0, 0, 60, "m"),
	number("weight", 1, 0, 100),
	text("next", 24),
	text("play", 40),
	text("play_strike", 40),
	text("sound", 80),
	text("sound_strike", 80),
	text("effect", 80),
	text("colour", 9),
}

-- One phase: from what share of health it starts, and what it changes.
Rules.PHASE = {
	text("name", 40),
	number("at", 1, 0, 1),
	number("speed", 1, 0.1, 10),
	number("damage", 1, 0, 20),
	number("pace", 1, 0.1, 10),
	number("roar", 0, 0, 10, "s"),
	text("play", 40),
	text("sound", 80),
	text("call", 24),
	whole("count", 0, 0, 12),
}

Rules.FIGHTER = {
	text("name", 40),
	text("title", 60),
	choice("role", "soldier", Rules.ROLES),
	text("object", 64),
	whole("health", 50, 1, 999, "points"),
	number("sight", 12, 1, 500, "m"),
	number("keep", 1.8, 0, 200, "m"),
	number("wait", 4.5, 0, 200, "m"),
	number("speed", 3, 0, 60, "m a second"),
	number("turn", 260, 10, 3600, "degrees a second"),
	whole("stance", 0, 0, 9999, "points"),
	number("stance_back", 12, 0, 9999, "points a second"),
	number("stagger", 2, 0, 20, "s"),
}

Rules.FIGHT = {
	text("name", 40),
	whole("turns", 2, 1, 12),
	whole("far_turns", 1, 0, 12),
	number("rest", 0.4, 0, 10, "s"),
	number("hold", 4, 0.5, 30, "s"),
	number("leash", 30, 2, 500, "m"),
	choice("win", "all", Rules.WINS),
	number("between", 2, 0, 60, "s"),
}

local function one_of(options, value)
	for _, option in ipairs(options) do
		if option == value then
			return true
		end
	end
	return false
end

-- A name a book's parts go by: small letters, digits and `_`.
function Rules.good_id(id)
	return type(id) == "string" and #id >= 1 and #id <= 24 and string.find(id, "^[a-z][a-z0-9_]*$") ~= nil
end

-- One part of the book with every field it may have: what the book gives,
-- held to its limits, and the field's start where it gives none.
local function filled(fields, raw, where, problems)
	local out = {}
	local known = {}
	for _, field in ipairs(fields) do
		local key, value = field.key, raw[field.key]
		known[key] = true
		if value == nil then
			value = field.default
		elseif field.kind == "number" or field.kind == "whole" then
			if type(value) ~= "number" or value ~= value then
				problems[#problems + 1] = { where = where .. "." .. key, what = "should be a number" }
				value = field.default
			else
				local kept = held(value, field.min, field.max)
				if field.kind == "whole" then
					kept = floor(kept + 0.5)
				end
				if abs(kept - value) > 1e-9 then
					problems[#problems + 1] = {
						where = where .. "." .. key,
						what = "goes from " .. field.min .. " to " .. field.max .. ", so " .. kept .. " is used",
					}
				end
				value = kept
			end
		elseif type(value) ~= "string" then
			problems[#problems + 1] = { where = where .. "." .. key, what = "should be words" }
			value = field.default
		elseif field.kind == "choice" and not one_of(field.options, value) then
			problems[#problems + 1] = {
				where = where .. "." .. key,
				what = "is one of " .. table.concat(field.options, ", "),
			}
			value = field.default
		elseif field.most and #value > field.most then
			problems[#problems + 1] = { where = where .. "." .. key, what = "is at most " .. field.most .. " letters" }
			value = string.sub(value, 1, field.most)
		end
		out[key] = value
	end
	return out, known
end

-- Says which words of a part the book doesn't know, so a slip of the pen
-- is seen instead of quietly doing nothing.
local function strangers(raw, known, where, problems)
	local names = {}
	for key in pairs(raw) do
		if not known[key] then
			names[#names + 1] = tostring(key)
		end
	end
	table.sort(names)
	for _, name in ipairs(names) do
		problems[#problems + 1] = { where = where .. "." .. name, what = "is not a word this book knows" }
	end
end

local function list_of(raw, key, most, where, problems)
	local list = raw[key]
	if list == nil then
		return {}
	elseif type(list) ~= "table" then
		problems[#problems + 1] = { where = where .. "." .. key, what = "should be a list" }
		return {}
	end
	local out = {}
	for i, item in ipairs(list) do
		if i > most then
			problems[#problems + 1] = { where = where .. "." .. key, what = "holds at most " .. most }
			break
		end
		out[i] = item
	end
	return out
end

local function sorted_ids(map)
	local ids = {}
	for id in pairs(map) do
		ids[#ids + 1] = tostring(id)
	end
	table.sort(ids)
	return ids
end
Rules.ids = sorted_ids

local function read_attack(raw, where, problems)
	if type(raw) ~= "table" then
		problems[#problems + 1] = { where = where, what = "should be an attack" }
		raw = {}
	end
	local attack, known = filled(Rules.ATTACK, raw, where, problems)
	attack.phases = {}
	known.phases = true
	for _, n in ipairs(list_of(raw, "phases", Rules.MOST_PHASES, where, problems)) do
		if type(n) == "number" and n >= 1 and n <= Rules.MOST_PHASES then
			attack.phases[#attack.phases + 1] = floor(n)
		end
	end
	if attack.inner > attack.radius then
		attack.inner = attack.radius
	end
	if attack.lock > attack.warn then
		attack.lock = attack.warn
	end
	if attack.far < attack.near then
		attack.far = attack.near
	end
	strangers(raw, known, where, problems)
	return attack
end

local function read_fighter(raw, id, problems)
	local where = "fighters." .. id
	if type(raw) ~= "table" then
		problems[#problems + 1] = { where = where, what = "should be a fighter" }
		raw = {}
	end
	local fighter, known = filled(Rules.FIGHTER, raw, where, problems)
	known.attacks, known.phases = true, true
	fighter.id = id
	if fighter.name == "" then
		fighter.name = id
	end
	if raw.wait == nil then
		fighter.wait = fighter.keep + 2.7
	end
	fighter.attacks = {}
	local seen = {}
	for i, one in ipairs(list_of(raw, "attacks", Rules.MOST_ATTACKS, where, problems)) do
		local spot = where .. ".attacks[" .. i .. "]"
		local attack = read_attack(one, spot, problems)
		if not Rules.good_id(attack.id) then
			attack.id = "attack_" .. i
		end
		if seen[attack.id] then
			problems[#problems + 1] = { where = spot .. ".id", what = "is used twice" }
			attack.id = attack.id .. "_" .. i
		end
		seen[attack.id] = i
		if attack.name == "" then
			attack.name = attack.id
		end
		fighter.attacks[i] = attack
	end
	for i, attack in ipairs(fighter.attacks) do
		attack.follows = 0
		if attack.next ~= "" then
			attack.follows = seen[attack.next] or 0
			if attack.follows == 0 then
				problems[#problems + 1] = {
					where = where .. ".attacks[" .. i .. "].next",
					what = "names " .. attack.next .. ", and this fighter has no such attack",
				}
			end
		end
	end
	fighter.phases = {}
	for i, one in ipairs(list_of(raw, "phases", Rules.MOST_PHASES, where, problems)) do
		local spot = where .. ".phases[" .. i .. "]"
		if type(one) ~= "table" then
			problems[#problems + 1] = { where = spot, what = "should be a phase" }
			one = {}
		end
		local phase, phase_known = filled(Rules.PHASE, one, spot, problems)
		strangers(one, phase_known, spot, problems)
		fighter.phases[i] = phase
	end
	if #fighter.phases == 0 then
		fighter.phases[1] = filled(Rules.PHASE, {}, where, problems)
	end
	fighter.phases[1].at = 1
	for i = 2, #fighter.phases do
		if fighter.phases[i].at > fighter.phases[i - 1].at then
			problems[#problems + 1] = {
				where = where .. ".phases[" .. i .. "].at",
				what = "starts at more health than the phase before it",
			}
			fighter.phases[i].at = fighter.phases[i - 1].at
		end
	end
	strangers(raw, known, where, problems)
	return fighter
end

-- A fighter's or a fight's own number, from 1 to 2147483646, for a game that
-- keeps numbers but no text. It comes from the id alone, so a saved game
-- still knows who is who after the book gains or loses others.
function Rules.number(id)
	local n = 0
	for i = 1, #id do
		n = (n * 131 + string.byte(id, i)) % 2147483646
	end
	return n + 1
end

-- Numbers everything of a list, and gives the ids back by number. Two ids
-- that come to the same number, which a book hardly ever has, take the next.
local function numbered(things, ids)
	local of = {}
	for _, id in ipairs(ids) do
		local n = Rules.number(id)
		while of[n] do
			n = n % 2147483646 + 1
		end
		things[id].number, of[n] = n, id
	end
	return of
end

-- Marks the phases whose calls come round again: the one called can call,
-- itself or through others, the caller's own kind.
local function loops(book)
	local function back(from, to, been)
		if from == to then
			return true
		elseif been[from] then
			return false
		end
		been[from] = true
		for _, phase in ipairs(book.fighters[from].phases) do
			if phase.call ~= "" and phase.count > 0 and back(phase.call, to, been) then
				return true
			end
		end
		return false
	end
	for _, id in ipairs(book.fighter_ids) do
		for _, phase in ipairs(book.fighters[id].phases) do
			phase.loops = phase.call ~= "" and phase.count > 0 and back(phase.call, id, {})
		end
	end
end

local function read_fight(raw, id, book, problems)
	local where = "fights." .. id
	if type(raw) ~= "table" then
		problems[#problems + 1] = { where = where, what = "should be a fight" }
		raw = {}
	end
	local fight, known = filled(Rules.FIGHT, raw, where, problems)
	known.waves = true
	fight.id = id
	if fight.name == "" then
		fight.name = id
	end
	fight.waves = {}
	for i, wave in ipairs(list_of(raw, "waves", Rules.MOST_WAVES, where, problems)) do
		local spot = where .. ".waves[" .. i .. "]"
		local calls = {}
		if type(wave) == "table" then
			for _, call in ipairs(wave) do
				local who = type(call) == "table" and call.fighter
				if type(who) ~= "string" or not book.fighters[who] then
					local named = type(who) == "string" and #who <= 48 and who or "somebody"
					problems[#problems + 1] = { where = spot, what = "calls " .. named .. ", and the book has no such fighter" }
				else
					local many = type(call.count) == "number" and call.count or 1
					calls[#calls + 1] = { fighter = who, count = held(floor(many), 1, 12) }
				end
			end
		else
			problems[#problems + 1] = { where = spot, what = "should be a list of who comes" }
		end
		fight.waves[#fight.waves + 1] = calls
	end
	strangers(raw, known, where, problems)
	return fight
end

-- A book with everything in it that the rules read, and what is wrong with
-- it as written. It always gives a book that plays: a part that can't be
-- read starts as a new one would.
function Rules.read(raw)
	local problems = {}
	local book = { book = Rules.BOOK, fighters = {}, fights = {}, fighter_ids = {}, fight_ids = {} }
	if type(raw) ~= "table" then
		problems[1] = { where = "book", what = "should be a table" }
		return book, problems
	end
	if raw.book ~= nil and raw.book ~= Rules.BOOK then
		problems[#problems + 1] = { where = "book", what = "is written for another version of these rules" }
	end
	local fighters = type(raw.fighters) == "table" and raw.fighters or {}
	for i, id in ipairs(sorted_ids(fighters)) do
		if i > Rules.MOST_FIGHTERS then
			problems[#problems + 1] = { where = "fighters", what = "holds at most " .. Rules.MOST_FIGHTERS }
			break
		elseif not Rules.good_id(id) then
			problems[#problems + 1] = { where = "fighters." .. id, what = "needs an id of small letters, digits and _" }
		else
			book.fighters[id] = read_fighter(fighters[id], id, problems)
			book.fighter_ids[#book.fighter_ids + 1] = id
		end
	end
	for _, id in ipairs(book.fighter_ids) do
		for i, phase in ipairs(book.fighters[id].phases) do
			if phase.call ~= "" and not book.fighters[phase.call] then
				problems[#problems + 1] = {
					where = "fighters." .. id .. ".phases[" .. i .. "].call",
					what = "names " .. phase.call .. ", and the book has no such fighter",
				}
				phase.call = ""
			end
		end
	end
	local fights = type(raw.fights) == "table" and raw.fights or {}
	for i, id in ipairs(sorted_ids(fights)) do
		if i > Rules.MOST_FIGHTS then
			problems[#problems + 1] = { where = "fights", what = "holds at most " .. Rules.MOST_FIGHTS }
			break
		elseif not Rules.good_id(id) then
			problems[#problems + 1] = { where = "fights." .. id, what = "needs an id of small letters, digits and _" }
		else
			book.fights[id] = read_fight(fights[id], id, book, problems)
			book.fight_ids[#book.fight_ids + 1] = id
		end
	end
	book.fighter_of = numbered(book.fighters, book.fighter_ids)
	book.fight_of = numbered(book.fights, book.fight_ids)
	loops(book)
	return book, problems
end

-- The rules a group plays by when no fight of the book names it.
function Rules.plain_fight()
	return read_fight({}, "fight", { fighters = {} }, {})
end

-- One attack with everything filled in, from what little is written.
function Rules.attack(raw)
	return read_attack(raw or {}, "attack", {})
end

-- One fighter with everything filled in.
function Rules.fighter(raw, id)
	return read_fighter(raw or {}, id or "fighter", {})
end

---------------------------------------------------------------------------
-- Warnings on the ground: where they lie and who is in them.
---------------------------------------------------------------------------

-- Where an attack's marks lie, for a fighter at `from` whose target is at
-- `to`. Each is `{ x, y, turn, wait, inner, outer, ox, oy, follows }`: its
-- middle (or the end it starts from), the way it points, the seconds after
-- the first that it shows, its hole and its size, and, for one that follows,
-- what it keeps from the target. `seed` picks the spots of a scattered
-- attack; the seed to use next comes second.
function Rules.marks(attack, from, to, seed)
	local dx, dy = to.x - from.x, to.y - from.y
	local gap = sqrt(dx * dx + dy * dy)
	local aim = gap > 1e-6 and two_part(dy, dx) or (from.turn or 0)
	local ux, uy = cos(aim), sin(aim)
	local shape, at, count = attack.shape, attack.at, attack.count
	local reaches = shape == "cone" or shape == "line" or shape == "shot"
	local list = {}
	seed = seed or 1
	for i = 1, count do
		local mark = {
			wait = (i - 1) * attack.every,
			turn = aim,
			inner = shape == "ring" and attack.inner or 0,
			outer = attack.radius,
			ox = 0,
			oy = 0,
			follows = false,
		}
		local step = i - 1
		if reaches then
			-- These start at the fighter and reach out: several make a fan, or
			-- point every way round when they are the fighter's own.
			mark.x, mark.y = from.x, from.y
			if at == "self" then
				mark.turn = turned(aim + step * 2 * pi / count)
			elseif at == "target" and shape == "line" then
				mark.x, mark.y = to.x - ux * attack.length / 2, to.y - uy * attack.length / 2
				mark.turn = turned(aim + step * attack.fan * pi / 180)
				if step > 0 then
					local tx, ty = cos(mark.turn), sin(mark.turn)
					mark.x, mark.y = to.x - tx * attack.length / 2, to.y - ty * attack.length / 2
				end
			else
				mark.turn = turned(aim + (step - (count - 1) / 2) * attack.fan * pi / 180)
				if at == "around" then
					local r
					r, seed = Rules.random(seed)
					mark.turn = turned(aim + (r * 2 - 1) * attack.fan * pi / 180)
				end
			end
		elseif at == "self" then
			mark.x, mark.y = from.x, from.y
			if shape == "ring" then
				-- Several rings run outwards, each a step past the last.
				mark.inner = mark.inner + step * attack.spread
				mark.outer = mark.outer + step * attack.spread
			elseif count > 1 then
				local a = aim + step * 2 * pi / count
				mark.x = from.x + cos(a) * attack.spread
				mark.y = from.y + sin(a) * attack.spread
				mark.turn = turned(a)
			end
		elseif at == "ahead" then
			local size = shape == "cross" and attack.length or attack.radius
			local out = size + step * attack.spread
			mark.x, mark.y = from.x + ux * out, from.y + uy * out
		else
			mark.follows = true
			if at == "around" and step > 0 then
				-- The first lands on the target, so standing still is never safe.
				local r, a
				r, seed = Rules.random(seed)
				a, seed = Rules.random(seed)
				local far = sqrt(r) * attack.spread
				mark.ox, mark.oy = cos(a * 2 * pi) * far, sin(a * 2 * pi) * far
			end
			mark.x, mark.y = to.x + mark.ox, to.y + mark.oy
			if shape == "cross" then
				mark.turn = turned(aim + step * pi / 4)
			end
		end
		list[i] = mark
	end
	return list, seed
end

-- Whether a point is in a mark: `dx`, `dy` is the point from the mark's
-- middle (or its near end), `turn` the way the mark points, and `slack` how
-- far outside the edge still counts (a body's half width, or 0 for its feet).
-- What the ground shows is what it hits.
function Rules.inside(shape, outer, inner, angle, length, width, turn, dx, dy, slack)
	slack = slack or 0
	local d2 = dx * dx + dy * dy
	if shape == "circle" or shape == "shot" then
		local r = outer + slack
		return d2 <= r * r
	elseif shape == "ring" or shape == "cone" then
		local far, near = outer + slack, max(0, inner - slack)
		if d2 > far * far or d2 < near * near then
			return false
		end
		if shape == "ring" or angle >= 360 then
			return true
		end
		local off = abs(turned(two_part(dy, dx) - turn))
		if off <= angle * pi / 360 then
			return true
		end
		return slack > 0 and sqrt(d2) * sin(min(pi / 2, off - angle * pi / 360)) <= slack
	end
	local c, s = cos(turn), sin(turn)
	local along, across = dx * c + dy * s, dy * c - dx * s
	local half = width / 2 + slack
	if shape == "line" then
		return along >= -slack and along <= length + slack and abs(across) <= half
	end
	local reach = length + slack
	return (abs(along) <= reach and abs(across) <= half) or (abs(across) <= reach and abs(along) <= half)
end

-- The same for one mark of an attack.
function Rules.hits(attack, mark, x, y, slack)
	return Rules.inside(attack.shape, mark.outer, mark.inner, attack.angle, attack.length, attack.width,
		mark.turn, x - mark.x, y - mark.y, slack)
end

---------------------------------------------------------------------------
-- What a fighter does next.
---------------------------------------------------------------------------

-- The phase for a share of health left. A phase never goes back.
function Rules.phase(fighter, share, was)
	local found = was or 1
	for i, phase in ipairs(fighter.phases) do
		if i > found and share <= phase.at + 1e-9 then
			found = i
		end
	end
	return found
end

function Rules.used_in(attack, phase)
	if #attack.phases == 0 then
		return true
	end
	for _, n in ipairs(attack.phases) do
		if n == phase then
			return true
		end
	end
	return false
end

-- Which attack comes next at this distance, or nil. The ones that have
-- rested and reach are drawn by weight; the last one used seldom comes
-- twice running.
function Rules.choose(fighter, phase, distance, ready, now, last, roll)
	local total, picks, weights = 0, {}, {}
	for i, attack in ipairs(fighter.attacks) do
		if attack.weight > 0 and (ready[i] or 0) <= now and distance >= attack.near and distance <= attack.far
			and Rules.used_in(attack, phase)
		then
			local w = attack.weight
			if i == last then
				w = w * 0.3
			end
			total = total + w
			picks[#picks + 1] = i
			weights[#picks] = w
		end
	end
	if #picks == 0 then
		return nil
	end
	local at = roll * total
	for n, i in ipairs(picks) do
		at = at - weights[n]
		if at < 0 then
			return i
		end
	end
	return picks[#picks]
end

-- Whom it goes for next, out of several in reach: how far off each is, and
-- which it had last (0 for nobody). The near ones are likelier, and the one
-- it had is half as likely, so nobody in a group is left out of a fight.
function Rules.aim(gaps, last, roll)
	local total, weights = 0, {}
	for i, gap in ipairs(gaps) do
		weights[i] = (i == last and 0.5 or 1) / (2 + max(0, gap))
		total = total + weights[i]
	end
	local at = roll * total
	for i = 1, #gaps do
		at = at - weights[i]
		if at < 0 then
			return i
		end
	end
	return #gaps
end

-- How far from its target it should stand to use what has rested: where it
-- is when something reaches from there, else the nearest distance that does.
function Rules.stand(fighter, phase, distance, ready, now)
	local best, away = nil, huge
	for i, attack in ipairs(fighter.attacks) do
		if attack.weight > 0 and (ready[i] or 0) <= now and Rules.used_in(attack, phase) then
			local low = min(attack.near * 1.05, attack.far)
			local high = max(low, attack.far * 0.92)
			local goal = held(max(distance, 0), low, high)
			goal = max(goal, min(fighter.keep, high))
			local off = abs(goal - distance)
			if off < away - 1e-9 then
				best, away = goal, off
			end
		end
	end
	return best or fighter.keep
end

-- Which side of a group a role takes its turns on: near and far attackers
-- are counted apart, and a boss waits for nobody.
function Rules.side(role)
	if role == "boss" then
		return 0
	elseif role == "shooter" then
		return 2
	end
	return 1
end

-- How a fighter stands in its group's queue. `me` and each of `others` are
-- `{ id, side, mode, asked, began }`. It gives how many on its side are
-- attacking, how many wait ahead of it, and when any of the group last began.
function Rules.queue(me, others)
	local busy, before, began = 0, 0, -1
	for _, other in ipairs(others) do
		if other.id ~= me.id and other.side ~= 0 then
			if other.began > began then
				began = other.began
			end
			if other.side == me.side then
				if other.mode == Rules.WARN or other.mode == Rules.STRIKE then
					busy = busy + 1
				elseif other.mode == Rules.READY
					and (other.asked < me.asked or (other.asked == me.asked and other.id < me.id))
				then
					before = before + 1
				end
			end
		end
	end
	return busy, before, began
end

-- Which way round its target a waiting fighter drifts so the group spreads
-- out: 1, -1, or 0 when it has room. Angles are from the target, in radians.
function Rules.drift(mine, others)
	local left, right = 2 * pi, 2 * pi
	for _, angle in ipairs(others) do
		local off = (angle - mine) % (2 * pi)
		left = min(left, off)
		right = min(right, 2 * pi - off)
	end
	if #others == 0 or min(left, right) > 1.2 then
		return 0
	end
	return left > right and 1 or -1
end

-- A fighter's own record as a fight starts.
function Rules.fresh(fighter, now)
	return {
		mode = Rules.IDLE, from = now, till = now, attack = 0, last = 0, phase = 1,
		asked = now, began = -1, turn = 0, stance = fighter.stance, hurt = now, ready = {},
	}
end

-- How much stance it has left: it comes back a second after the last hit.
function Rules.stance(fighter, s, now, rate)
	if fighter.stance <= 0 then
		return 0
	end
	local calm = (now - s.hurt) / rate - 1
	if calm <= 0 then
		return s.stance
	end
	return min(fighter.stance, s.stance + calm * fighter.stance_back)
end

-- Counts a hit against its stance. True when that breaks it: it drops what
-- it was doing and stands open for a while.
function Rules.hurt(fighter, s, now, rate, amount)
	if fighter.stance <= 0 or s.mode == Rules.DOWN or s.mode == Rules.ROAR then
		return false
	end
	s.stance = max(0, Rules.stance(fighter, s, now, rate) - amount)
	s.hurt = now
	if s.stance > 0 then
		return false
	end
	s.stance = fighter.stance
	s.hurt = now + ticks(fighter.stagger, rate)
	s.mode, s.from, s.till = Rules.DOWN, now, now + ticks(fighter.stagger, rate)
	s.attack = 0
	s.asked = s.till
	return true
end

local function begin(fighter, s, now, rate, i)
	local attack = fighter.attacks[i]
	s.mode, s.from, s.attack, s.began = Rules.WARN, now, i, now
	s.till = now + max(1, ticks(attack.warn, rate))
	s.turn = 0
	return attack
end

-- How many ticks after the first the last mark of an attack strikes.
function Rules.last_mark(attack, rate)
	return floor((attack.count - 1) * attack.every * rate + 0.5)
end

-- How long an attack's strike lasts: until its last mark has struck.
function Rules.strike_ticks(attack, rate)
	return max(1, ticks(attack.strike, rate)) + Rules.last_mark(attack, rate)
end

-- Whether an attack goes the way its fighter faces, so it has to be turned
-- to its target to hit it.
function Rules.faces(attack)
	if attack.at == "ahead" then
		return true
	end
	return attack.at ~= "self" and (attack.shape == "cone" or attack.shape == "shot")
end

-- Whether an attack's marks keep in front of its fighter as it turns, until
-- each locks. The others lie still or follow the target itself.
function Rules.turns_with(attack)
	if attack.at == "ahead" then
		return true
	elseif attack.at == "self" or (attack.at == "target" and attack.shape == "line") then
		return false
	end
	return attack.shape == "cone" or attack.shape == "line" or attack.shape == "shot"
end

-- How long a fighter with its turn waits to face its target, seconds. Past
-- it, it strikes anyway, so running round a slow one works but never stops
-- it for good.
local TURNS = 0.8

-- Whether it would face its target by the time the attack locks. `off` is
-- how far it still has to turn, radians.
function Rules.turned_in_time(fighter, attack, off)
	return off <= fighter.turn * pi / 180 * (attack.warn - attack.lock) + 0.35
end

-- One thought. `s` is the fighter's own record, which it changes, and `see`
-- what it can tell of the world now:
--   seen   it has a target it knows the place of
--   gap    how far that target is
--   share  its own health left, 1 to 0
--   away   how far it stands from its home
--   off    how far it has to turn to face that target, radians, if it tells
--   busy, before, began   from `Rules.queue`
--   called  another fighter's phase called it in
--   crowd  how many fighters are in play, itself among them
--   roll   a random number from 0 up to 1
-- It answers what to do until the next thought: `go` (still, target, round
-- or home) with the `gap` to stand at, and what just happened as `event`
-- (wake, warn, strike, rest, phase, calm), with `attack`, `cancel` when a
-- warning it had begun is off, and `call` when others are called in.
function Rules.think(fighter, fight, s, now, rate, see)
	local out = { go = "still", gap = fighter.keep }
	if s.attack > #fighter.attacks or s.phase > #fighter.phases then
		-- The book lost what it was doing since this game was saved.
		s.mode, s.attack, s.phase = Rules.READY, 0, min(s.phase, #fighter.phases)
		s.from, s.till, s.asked, s.turn = now, now, now, 0
	end
	local mode = s.mode
	if (mode == Rules.DOWN or mode == Rules.ROAR) and now < s.till then
		return out
	end
	if mode ~= Rules.IDLE and mode ~= Rules.HOME and mode ~= Rules.STRIKE then
		local phase = Rules.phase(fighter, see.share, s.phase)
		if phase > s.phase then
			local new = fighter.phases[phase]
			s.phase = phase
			out.event, out.phase, out.cancel = "phase", phase, mode == Rules.WARN
			-- Those called in don't call their callers back, and a full stage
			-- takes no more, so a fight can always end.
			local more = min(new.count, Rules.CROWD - (see.crowd or 0))
			if new.call ~= "" and more > 0 and not (new.loops and see.called) then
				out.call, out.count = new.call, more
			end
			s.attack = 0
			s.asked = now
			if new.roar > 0 then
				s.mode, s.from, s.till = Rules.ROAR, now, now + ticks(new.roar, rate)
			else
				s.mode, s.from, s.till = Rules.READY, now, now
			end
			return out
		end
	end
	local phase = fighter.phases[s.phase]
	if mode == Rules.WARN then
		if now < s.till then
			return out
		end
		s.mode, s.from = Rules.STRIKE, now
		s.till = now + Rules.strike_ticks(fighter.attacks[s.attack], rate)
		out.event, out.attack = "strike", s.attack
		return out
	elseif mode == Rules.STRIKE then
		if now < s.till then
			return out
		end
		local done = s.attack
		local attack = fighter.attacks[done]
		s.ready[done] = now + ticks(attack.cooldown / phase.pace, rate)
		s.last = done
		if attack.follows > 0 and see.seen and Rules.used_in(fighter.attacks[attack.follows], s.phase) then
			begin(fighter, s, now, rate, attack.follows)
			out.event, out.attack = "warn", s.attack
			return out
		end
		s.mode, s.from, s.till, s.attack = Rules.REST, now, now + ticks(attack.rest / phase.pace, rate), 0
		out.event = "rest"
		return out
	elseif mode == Rules.REST or mode == Rules.DOWN or mode == Rules.ROAR then
		if now < s.till then
			return out
		end
		s.mode, s.from, s.till, s.asked, s.turn = Rules.READY, now, now, now, 0
		mode = Rules.READY
	end
	-- On its way home it comes back only for somebody well inside its reach,
	-- so it doesn't turn back and forth at the end of it.
	if not see.seen or see.away > fight.leash * (mode == Rules.HOME and 0.8 or 1) then
		if mode == Rules.READY then
			s.mode, s.from, s.till, s.turn = Rules.HOME, now, now, 0
			out.event = "calm"
		end
		if s.mode == Rules.HOME then
			if see.away <= 0.6 then
				s.mode, s.phase, s.last, s.stance, s.ready = Rules.IDLE, 1, 0, fighter.stance, {}
			else
				out.go, out.gap = "home", 0
			end
		end
		return out
	end
	if mode == Rules.IDLE or mode == Rules.HOME then
		-- It sees somebody: it comes on, and attacks from the next thought.
		s.mode, s.from, s.till, s.asked, s.turn = Rules.READY, now, now, now, 0
		out.event, out.go, out.gap = "wake", "target", fighter.wait
		return out
	end
	local side = Rules.side(fighter.role)
	local room = 1
	if side > 0 then
		room = (side == 2 and fight.far_turns or fight.turns) - see.busy - see.before
	end
	if room <= 0 then
		-- Not its turn: it keeps back and goes round.
		s.turn = 0
		out.go, out.gap = "round", fighter.wait
		return out
	end
	if s.turn == 0 then
		s.turn = max(1, now)
	end
	local rested = side == 0 or see.began < 0 or now - see.began >= ticks(fight.rest, rate)
	local pick = rested and Rules.choose(fighter, s.phase, see.gap, s.ready, now, s.last, see.roll)
	if pick and see.off and Rules.faces(fighter.attacks[pick]) and now - s.turn <= ticks(TURNS, rate)
		and not Rules.turned_in_time(fighter, fighter.attacks[pick], see.off)
	then
		-- It turns to them first, where it stands.
		out.gap = see.gap
		return out
	elseif pick then
		begin(fighter, s, now, rate, pick)
		out.event, out.attack = "warn", pick
		return out
	end
	if side > 0 and now - s.turn > ticks(fight.hold, rate) then
		-- It had its turn and never got there: the next one tries.
		s.asked, s.turn = now, 0
	end
	out.go, out.gap = "target", Rules.stand(fighter, s.phase, see.gap, s.ready, now)
	return out
end

---------------------------------------------------------------------------
-- Is it fair? A player on paper.
---------------------------------------------------------------------------

-- The player the checks think of. A game's own numbers make them right.
Rules.PLAYER = {
	number("speed", 5, 0.1, 100, "m a second"),
	number("health", 100, 1, 99999, "points"),
	number("hit", 10, 0.1, 99999, "points"),
	number("every", 0.6, 0.05, 20, "s"),
	number("reach", 2, 0.2, 200, "m"),
	number("react", 0.3, 0, 3, "s"),
	number("skill", 0.7, 0, 1),
}

function Rules.player(raw)
	return (filled(Rules.PLAYER, type(raw) == "table" and raw or {}, "player", {}))
end

-- How far a player caught in the worst place walks to be out of an attack.
function Rules.way_out(attack)
	local shape, at = attack.shape, attack.at
	if shape == "shot" then
		return attack.radius + 0.4
	elseif shape == "line" then
		return attack.width / 2
	elseif shape == "cross" then
		return attack.width * 0.7072
	elseif shape == "ring" then
		if at == "target" or at == "around" then
			-- It closes round the player: the hole is safe.
			return attack.inner > 0.3 and 0 or attack.radius
		end
		return (attack.radius - attack.inner) / 2
	elseif shape == "circle" then
		if at == "self" and attack.count == 1 then
			return max(0.2, attack.radius - attack.near)
		end
		return attack.radius
	end
	local half = attack.angle * pi / 360
	local worst = 0
	local from, to = min(attack.near, attack.radius), min(attack.far, attack.radius)
	for i = 0, 8 do
		local d = from + (to - from) * i / 8
		local out = attack.radius - d
		if half < pi / 2 then
			out = min(out, d * sin(half))
		end
		if attack.inner > 0 then
			out = min(out, max(0, d - attack.inner))
		end
		worst = max(worst, out)
	end
	return worst
end

-- The seconds a player has to be out of an attack, and the seconds it takes.
-- What follows the player counts from where it stops following.
function Rules.dodge(attack, player)
	local still = attack.at == "self" and attack.shape ~= "shot"
	local given = still and attack.warn or attack.lock
	if attack.shape == "shot" then
		given = attack.lock + max(attack.near, 1) / attack.speed
	end
	local out = Rules.way_out(attack)
	if out <= 0 then
		return given, 0
	end
	return given, player.react + out / player.speed
end

-- How far from the fighter an attack can still touch somebody.
function Rules.reaches(attack)
	local shape, at, more = attack.shape, attack.at, (attack.count - 1) * attack.spread
	if shape == "line" or shape == "shot" then
		return at == "target" and shape == "line" and huge or attack.length + attack.lunge
	elseif shape == "cone" then
		return attack.radius + attack.lunge
	elseif at == "target" or at == "around" then
		return huge
	elseif at == "self" then
		local size = shape == "cross" and attack.length or attack.radius
		return size + (attack.count > 1 and (shape == "ring" and more or attack.spread) or 0) + attack.lunge
	end
	local size = shape == "cross" and attack.length or attack.radius
	return size * 2 + more + attack.lunge
end

local function tidy(v)
	local s = string.format("%.2f", v)
	s = string.gsub(s, "0+$", "")
	return (string.gsub(s, "%.$", ""))
end
Rules.tidy = tidy

local function up_to(v, step)
	return ceil(v / step - 1e-9) * step
end

-- One line about an attack, for a list or an assistant to read.
function Rules.describe(attack)
	local size
	if attack.shape == "line" then
		size = tidy(attack.length) .. " by " .. tidy(attack.width) .. " m line"
	elseif attack.shape == "cross" then
		size = tidy(attack.length * 2) .. " m cross"
	elseif attack.shape == "cone" then
		size = tidy(attack.angle) .. " degree cone, " .. tidy(attack.radius) .. " m"
	elseif attack.shape == "ring" then
		size = "ring from " .. tidy(attack.inner) .. " to " .. tidy(attack.radius) .. " m"
	elseif attack.shape == "shot" then
		size = "shot at " .. tidy(attack.speed) .. " m a second"
	else
		size = tidy(attack.radius) .. " m circle"
	end
	local where = { self = "round the fighter", ahead = "ahead", target = "on the player", around = "round the player" }
	local many = attack.count > 1 and (attack.count .. " of them, ") or ""
	return size .. " " .. where[attack.at] .. ", " .. many .. tidy(attack.warn) .. " s warning, "
		.. attack.damage .. " damage"
end

-- What a player would call unfair or dull in a fighter, worst first. Each
-- is `{ level, rule, attack, phase, what, fix, set }`: `unfair`, `warn` or
-- `tip`, a word for what was looked at, where it is, what is wrong, what to
-- do, and the fields that would do it.
function Rules.check(fighter, player)
	local found = {}
	local function say(level, rule, attack, phase, what, fix, set)
		found[#found + 1] = {
			level = level, rule = rule, attack = attack or 0, phase = phase or 0, what = what, fix = fix or "", set = set or {},
		}
	end
	local hardest = 1
	for _, phase in ipairs(fighter.phases) do
		hardest = max(hardest, phase.damage)
	end
	if #fighter.attacks == 0 then
		say("unfair", "no_attacks", nil, nil, fighter.name .. " has no attacks.", "Add one, such as a circle on the player.")
		return found
	end
	for i, attack in ipairs(fighter.attacks) do
		local name = attack.name
		local given, need = Rules.dodge(attack, player)
		local hurts = attack.damage > 0
		if hurts and need > 0 and given + 1e-6 < need then
			local set = {}
			local still = attack.at == "self" and attack.shape ~= "shot"
			local lock = up_to(attack.shape == "shot" and max(0, need - (given - attack.lock)) or need, 0.05)
			if still then
				set = { { key = "warn", value = lock } }
			else
				set = { { key = "lock", value = lock } }
				if attack.warn < lock + 0.2 then
					set[2] = { key = "warn", value = lock + 0.2 }
				end
			end
			local how = (not still and attack.lock <= 0) and "It follows the player right up to the strike."
				or "A player has " .. tidy(given) .. " s to get out and needs " .. tidy(need) .. " s."
			say("unfair", "dodge", i, nil, name .. " can't be dodged. " .. how,
				still and "Warn for " .. tidy(lock) .. " s."
					or (set[2] and "Warn for " .. tidy(set[2].value) .. " s, and let" or "Let") .. " it stop following "
						.. tidy(lock) .. " s before it strikes.", set)
		elseif hurts and attack.damage * hardest >= player.health then
			if given < need * 1.5 + 0.2 then
				say("warn", "one_hit", i, nil, name .. " takes all of a player's health in one hit, with little time to see it.",
					"Take its damage to " .. floor(player.health * 0.4 / hardest) .. " or warn for longer.",
					{ { key = "damage", value = max(1, floor(player.health * 0.4 / hardest)) } })
			else
				say("tip", "one_hit", i, nil, name .. " takes all of a player's health in one hit.",
					"That suits one slow attack a player learns to fear, not a common one.")
			end
		elseif hurts and given > need + 2.5 then
			say("tip", "easy_dodge", i, nil, name .. " gives " .. tidy(given) .. " s to walk away, so it rarely lands.",
				"Warn for about " .. tidy(up_to(need + 0.6, 0.1)) .. " s.",
				{ { key = "warn", value = up_to(need + 0.6, 0.1) } })
		end
		local reach = Rules.reaches(attack)
		if attack.far > reach + 0.6 then
			say("warn", "reach", i, nil, name .. " is used from up to " .. tidy(attack.far) .. " m but only reaches "
				.. tidy(reach) .. " m, so it often hits nothing.",
				"Use it up to " .. tidy(rounded(reach, 0.1)) .. " m.", { { key = "far", value = rounded(reach, 0.1) } })
		end
		if attack.shape == "ring" and attack.at == "self" and attack.near + 0.3 < attack.inner and attack.count == 1 then
			say("tip", "hole", i, nil, name .. " leaves a safe hole, and it is used on players already in it.",
				"Use it from " .. tidy(attack.inner) .. " m, or keep it as a reward for standing close.",
				{ { key = "near", value = attack.inner } })
		end
		if attack.at == "around" and attack.count > 2 and attack.shape == "circle" and attack.every < 0.2 then
			local cover = attack.count * attack.radius * attack.radius
			if cover > 0.75 * attack.spread * attack.spread then
				say("warn", "cover", i, nil, name .. " covers nearly all of the ground at once.",
					"Spread it over " .. tidy(up_to(sqrt(cover / 0.5), 0.5)) .. " m.",
					{ { key = "spread", value = up_to(sqrt(cover / 0.5), 0.5) } })
			end
		end
	end
	for p, phase in ipairs(fighter.phases) do
		local called = #fighter.phases > 1 and (phase.name ~= "" and phase.name or "Phase " .. p) or fighter.name
		local many, open, near, far, lunges = 0, 0, huge, 0, false
		local only
		for i, attack in ipairs(fighter.attacks) do
			if Rules.used_in(attack, p) and attack.weight > 0 then
				many = many + 1
				only = i
				open = max(open, attack.rest / phase.pace)
				near = min(near, attack.near)
				far = max(far, attack.far)
				lunges = lunges or attack.lunge > 0
			end
		end
		if many == 0 then
			say("unfair", "idle_phase", nil, p, called .. " has no attack to use, so it just stands there.",
				"Give one of the attacks this phase.")
		else
			if open < player.every then
				say("warn", "no_rest", nil, p, called .. " never rests long enough to be hit back.",
					"Rest " .. tidy(up_to(player.every * 1.3, 0.1)) .. " s after its biggest attack.")
			end
			if near > 1 and player.reach < near + 1 and fighter.role ~= "shooter" then
				say("warn", "close_gap", nil, p, called .. " can't touch a player closer than " .. tidy(near) .. " m.",
					"Give it an attack used from 0 m, such as a circle round itself.")
			end
			if fighter.role ~= "shooter" and far <= 4.5 and not lunges and fighter.speed * phase.speed < player.speed then
				say("tip", "outrun", nil, p, called .. " is slower than the player and reaches " .. tidy(far)
					.. " m, so a player can walk away for ever.", "Give it one attack that lunges or reaches 8 m.")
			end
			if fighter.role == "boss" and many == 1 then
				say("tip", "one_attack", only, p, called .. " has one attack, so the fight soon feels the same.",
					"Two to four attacks a phase keep a player reading it.")
			end
		end
	end
	local order = { unfair = 1, warn = 2, tip = 3 }
	for i, one in ipairs(found) do
		one.place = i
	end
	table.sort(found, function(a, b)
		if order[a.level] ~= order[b.level] then
			return order[a.level] < order[b.level]
		end
		return a.place < b.place
	end)
	return found
end

---------------------------------------------------------------------------
-- A fight on paper.
---------------------------------------------------------------------------

-- The steps a second a fight on paper is played at.
Rules.PAPER_RATE = 10

local WAYS = {}
for i = 0, 11 do
	WAYS[i + 1] = { cos(i * pi / 6), sin(i * pi / 6) }
end

-- Where a shot is, `t` seconds after it left.
local function shot_at(attack, mark, t)
	local d = attack.speed * t
	return mark.x + cos(mark.turn) * d, mark.y + sin(mark.turn) * d, d
end

-- Whether a place is in a mark the player has seen, now or soon.
local function threatened(marks, now, x, y)
	for _, m in ipairs(marks) do
		if now >= m.notice and now <= m.over then
			if m.attack.shape == "shot" then
				local c, s = cos(m.mark.turn), sin(m.mark.turn)
				local dx, dy = x - m.mark.x, y - m.mark.y
				local along, across = dx * c + dy * s, abs(dy * c - dx * s)
				local gone = now > m.strike and (now - m.strike) / Rules.PAPER_RATE * m.attack.speed or 0
				if along > gone - 0.5 and along < m.attack.length and across < m.attack.radius + 0.5 then
					return true
				end
			elseif Rules.hits(m.attack, m.mark, x, y, 0.15) then
				return true
			end
		end
	end
	return false
end

-- Plays one fight between a player and `cast`, a list of `{ fighter, count }`
-- waves, and says how it went: `won`, `seconds`, `hits` taken, `left` (the
-- player's share of health), `uses` for each attack, a line of both healths
-- once a second, and what the first fighter did when.
function Rules.play(book, fight, waves, player, seed, longest)
	local rate = Rules.PAPER_RATE
	local roll
	local function random()
		roll, seed = Rules.random(seed)
		return roll
	end
	local me = { x = 0, y = 0, health = player.health, next_hit = 0, safe = -1, busy = -1 }
	local all, marks, uses, line, story = {}, {}, {}, {}, {}
	local hits, wave, next_wave, now = 0, 0, 0, 0
	local step = player.speed / rate
	local pool, spent = 0, 0
	-- How much there was to work out, so a caller with little time can stop.
	local work = 0

	local function use_of(id, i)
		local key = id .. "." .. i
		if not uses[key] then
			uses[key] = { fighter = id, attack = i, used = 0, hit = 0, damage = 0 }
		end
		return uses[key]
	end
	-- How much there is to beat: everybody the waves bring. The ones a phase
	-- calls in come on top.
	for _, calls in ipairs(waves) do
		for _, c in ipairs(calls) do
			pool = pool + (book.fighters[c.fighter] and book.fighters[c.fighter].health * c.count or 0)
		end
	end
	local function join(id, far, extra)
		local sheet = book.fighters[id]
		if not sheet or #all >= 40 then
			return
		end
		local a = random() * 2 * pi
		local one = {
			id = #all + 1, sheet = sheet, s = Rules.fresh(sheet, now), side = Rules.side(sheet.role),
			x = me.x + cos(a) * far, y = me.y + sin(a) * far, health = sheet.health, extra = extra,
		}
		all[one.id] = one
	end
	local function call(calls, extra)
		for _, c in ipairs(calls) do
			for _ = 1, c.count do
				local sheet = book.fighters[c.fighter]
				join(c.fighter, sheet and min(sheet.sight * 0.7, 9) or 6, extra)
			end
		end
	end

	local limit = (longest or 180) * rate
	local alive = 0
	while now < limit do
		if alive == 0 and now >= next_wave then
			if wave >= #waves then
				break
			end
			wave = wave + 1
			call(waves[wave])
		end
		-- The fighters think and move.
		local others = {}
		for _, one in ipairs(all) do
			if one.health > 0 then
				others[#others + 1] = {
					id = one.id, side = one.side, mode = one.s.mode, asked = one.s.asked, began = one.s.began, at = one,
				}
			end
		end
		work = work + 4 + #others * 7 + #marks * 2
		for _, entry in ipairs(others) do
			local one = entry.at
			local sheet, s = one.sheet, one.s
			local dx, dy = me.x - one.x, me.y - one.y
			local gap = sqrt(dx * dx + dy * dy)
			local busy, before, began = Rules.queue(entry, others)
			local was = s.mode
			local out = Rules.think(sheet, fight, s, now, rate, {
				seen = true, gap = gap, share = one.health / sheet.health, away = 0,
				busy = busy, before = before, began = began, roll = random(),
				called = one.extra, crowd = #others,
			})
			entry.mode, entry.asked, entry.began = s.mode, s.asked, s.began
			local phase = sheet.phases[s.phase]
			if out.cancel then
				for n = #marks, 1, -1 do
					if marks[n].by == one.id and marks[n].strike > now then
						table.remove(marks, n)
					end
				end
			end
			if out.call then
				call({ { fighter = out.call, count = out.count } }, true)
			end
			if out.event == "warn" then
				local attack = sheet.attacks[out.attack]
				local list
				list, seed = Rules.marks(attack, one, me, seed)
				local turns = Rules.turns_with(attack)
				local aim = two_part(me.y - one.y, me.x - one.x)
				for _, mark in ipairs(list) do
					if turns then
						mark.far, mark.off = sqrt((mark.x - one.x) ^ 2 + (mark.y - one.y) ^ 2), mark.turn - aim
					end
					local show = now + ticks(mark.wait, rate)
					local strike = show + max(1, ticks(attack.warn, rate))
					-- Nobody sees every warning at once: it takes a moment, longer
					-- with more of them about, and now and then one is missed.
					local late = player.react * random() + min(#marks, 6) * 0.05 * (1.5 - player.skill)
					if random() < (1 - player.skill) * 0.7 then
						late = late + attack.warn * 0.7
					end
					local over = strike + ticks(attack.shape == "shot" and attack.length / attack.speed or attack.strike, rate)
					marks[#marks + 1] = {
						attack = attack, mark = mark, by = one.id, show = show, strike = strike, over = over,
						lock = strike - ticks(attack.lock, rate), notice = show + ticks(player.react + late, rate),
						damage = floor(attack.damage * phase.damage + 0.5), hit = false, use = use_of(sheet.id, out.attack),
						moves = turns or mark.follows,
					}
				end
				use_of(sheet.id, out.attack).used = use_of(sheet.id, out.attack).used + 1
			end
			if one.id == 1 and s.mode ~= was then
				story[#story + 1] = { at = now / rate, mode = s.mode, attack = s.attack, phase = s.phase }
			end
			local pace = sheet.speed * phase.speed / rate
			if s.mode == Rules.STRIKE and sheet.attacks[s.attack].lunge > 0 and gap > 0.8 then
				local far = sheet.attacks[s.attack].lunge / max(1, s.till - s.from)
				one.x, one.y = one.x + dx / gap * min(far, gap - 0.8), one.y + dy / gap * min(far, gap - 0.8)
			elseif out.go == "target" or out.go == "round" then
				local want = out.gap
				if gap > 1e-6 and abs(gap - want) > 0.3 then
					local by = held(gap - want, -pace, pace)
					one.x, one.y = one.x + dx / gap * by, one.y + dy / gap * by
				end
			end
		end
		-- The marks follow until they lock, then strike.
		for n = #marks, 1, -1 do
			local m = marks[n]
			local owner = all[m.by]
			if now > m.over then
				table.remove(marks, n)
			else
				if m.moves and now < m.lock then
					local mark = m.mark
					if mark.follows then
						mark.x, mark.y = me.x + mark.ox, me.y + mark.oy
					else
						mark.turn = turned(two_part(me.y - owner.y, me.x - owner.x) + mark.off)
						mark.x, mark.y = owner.x + cos(mark.turn) * mark.far, owner.y + sin(mark.turn) * mark.far
					end
				end
				if now >= m.strike and not m.hit and now >= me.safe then
					local touched
					if m.attack.shape == "shot" then
						local t = (now - m.strike) / rate
						local sx, sy = shot_at(m.attack, m.mark, t)
						local ex, ey = shot_at(m.attack, m.mark, t + 1 / rate)
						local lx, ly = ex - sx, ey - sy
						local along = held(((me.x - sx) * lx + (me.y - sy) * ly) / max(1e-9, lx * lx + ly * ly), 0, 1)
						local ox, oy = me.x - sx - lx * along, me.y - sy - ly * along
						touched = ox * ox + oy * oy <= (m.attack.radius + 0.35) ^ 2
					else
						touched = Rules.hits(m.attack, m.mark, me.x, me.y, 0)
					end
					if touched and m.damage > 0 then
						m.hit = true
						me.health = me.health - m.damage
						me.safe = now + rate
						hits = hits + 1
						m.use.hit = m.use.hit + 1
						m.use.damage = m.use.damage + m.damage
					end
				end
			end
		end
		if me.health <= 0 then
			break
		end
		-- The player gets out of what they have seen, or goes and hits.
		local swinging = now < me.busy
		if not swinging and threatened(marks, now, me.x, me.y) then
			local best = nil
			for k = 1, 14 do
				for w, way in ipairs(WAYS) do
					work = work + #marks
					if not threatened(marks, now, me.x + way[1] * step * k, me.y + way[2] * step * k) then
						best = w
						break
					end
				end
				if best then
					break
				end
			end
			best = best or 1
			me.x, me.y = me.x + WAYS[best][1] * step, me.y + WAYS[best][2] * step
		elseif not swinging then
			local near, at = huge, nil
			for _, entry in ipairs(others) do
				local one = entry.at
				local d = sqrt((one.x - me.x) ^ 2 + (one.y - me.y) ^ 2)
				if one.health > 0 and d < near then
					near, at = d, one
				end
			end
			if at and near > player.reach then
				local x, y = me.x + (at.x - me.x) / near * step, me.y + (at.y - me.y) / near * step
				if not threatened(marks, now, x, y) then
					me.x, me.y = x, y
				end
			elseif at and now >= me.next_hit then
				me.next_hit = now + ticks(player.every, rate)
				me.busy = now + ticks(player.every * (1.1 - player.skill * 0.6), rate)
				local dealt = min(player.hit, at.health)
				at.health = at.health - dealt
				spent = spent + (at.extra and 0 or dealt)
				if at.health > 0 then
					if Rules.hurt(at.sheet, at.s, now, rate, player.hit) then
						for n = #marks, 1, -1 do
							if marks[n].by == at.id and marks[n].strike > now then
								table.remove(marks, n)
							end
						end
						if at.id == 1 then
							story[#story + 1] = { at = now / rate, mode = Rules.DOWN, attack = 0, phase = at.s.phase }
						end
					end
				else
					for n = #marks, 1, -1 do
						if marks[n].by == at.id then
							table.remove(marks, n)
						end
					end
				end
			end
		end
		alive = 0
		for _, one in ipairs(all) do
			if one.health > 0 then
				alive = alive + 1
			end
		end
		if alive == 0 and next_wave <= now then
			next_wave = now + ticks(fight.between, rate)
			if wave >= #waves then
				next_wave = now + 1
			end
		end
		if now % rate == 0 then
			line[#line + 1] = {
				at = now / rate, player = max(0, me.health / player.health), foes = pool > 0 and 1 - spent / pool or 0,
			}
		end
		now = now + 1
	end
	local won = me.health > 0 and alive == 0 and wave >= #waves
	line[#line + 1] = { at = now / rate, player = max(0, me.health / player.health), foes = pool > 0 and 1 - spent / pool or 0 }
	return {
		won = won, seconds = now / rate, hits = hits, left = max(0, me.health / player.health),
		uses = uses, line = line, story = story, seed = seed, work = work,
	}
end

-- Who a fight on paper is against: a fight's waves, or one fighter alone.
function Rules.cast(book, fight, ids)
	if fight and #fight.waves > 0 then
		return fight.waves
	end
	local calls = {}
	for _, id in ipairs(ids or {}) do
		calls[#calls + 1] = { fighter = id, count = 1 }
	end
	return { calls }
end

-- Plays a fight `runs` times and adds it up: the share won, the middle
-- length and hits, each attack's record, and the fight nearest the middle.
-- With `most` it stops early once that much has been worked out (a fight of
-- a minute against one boss is about 8,000), and `runs` says how many it was.
function Rules.odds(book, fight, waves, player, runs, seed, longest, most)
	local wins, list, uses, work = 0, {}, {}, 0
	seed = seed or 1
	for i = 1, runs do
		if most and i > 1 and work >= most then
			runs = i - 1
			break
		end
		local one = Rules.play(book, fight, waves, player, seed, longest)
		seed = one.seed
		one.run = i
		work = work + one.work
		list[i] = one
		if one.won then
			wins = wins + 1
		end
		for key, use in pairs(one.uses) do
			local sum = uses[key]
			if not sum then
				sum = { fighter = use.fighter, attack = use.attack, used = 0, hit = 0, damage = 0 }
				uses[key] = sum
			end
			sum.used, sum.hit, sum.damage = sum.used + use.used, sum.hit + use.hit, sum.damage + use.damage
		end
	end
	table.sort(list, function(a, b)
		if a.seconds ~= b.seconds then
			return a.seconds < b.seconds
		end
		return a.run < b.run
	end)
	local middle = list[floor((runs + 1) / 2)]
	local hits = 0
	for _, one in ipairs(list) do
		hits = hits + one.hits
	end
	local rows = {}
	for _, key in ipairs(sorted_ids(uses)) do
		rows[#rows + 1] = uses[key]
	end
	return { won = wins / runs, seconds = middle.seconds, hits = hits / runs, uses = rows, middle = middle, runs = runs }
end

-- What a share of fights won means, in words.
function Rules.verdict(won)
	if won >= 0.95 then
		return "Very easy"
	elseif won >= 0.75 then
		return "Easy"
	elseif won >= 0.45 then
		return "Fair"
	elseif won >= 0.15 then
		return "Hard"
	end
	return "Very hard"
end

return Rules
