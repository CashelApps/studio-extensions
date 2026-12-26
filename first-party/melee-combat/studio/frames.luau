-- What a move set is like to fight with, worked out from the same rules the
-- game plays: how long each move takes, who can act first after it lands or
-- is blocked, which follow-ups can't be blocked, and the best string of
-- them. It also plays a whole bout between two fighters with no game, so
-- the popup and the plugin's tests can see a fight from start to end.
local Core = require("game/core")

local Frames = {}

local floor, max, min = math.floor, math.max, math.min

-- One row for each move, in the order they were written.
function Frames.rows(set, rules)
	local function t(seconds)
		return Core.ticks(rules, seconds)
	end
	-- Which moves lead to each.
	local from = {}
	for _, link in ipairs(set.start) do
		from[link.to] = from[link.to] or {}
		table.insert(from[link.to], Core.link_words(link))
	end
	for _, name in ipairs(set.order) do
		for _, link in ipairs(set.moves[name].links) do
			from[link.to] = from[link.to] or {}
			table.insert(from[link.to], name .. ", " .. Core.link_words(link))
		end
	end
	local rows = {}
	for i, name in ipairs(set.order) do
		local move = set.moves[name]
		local wind, hit, rest = t(move.wind / rules.pace), t(move.hit / rules.pace), t(move.rest / rules.pace)
		local stun = t(max(move.stun, if move.lift > 0 then move.lift * 0.09 else 0))
		if move.down then
			stun = t(1.1)
		end
		local held = t(move.stun * Core.BLOCK_STUN)
		local follow = {}
		for _, link in ipairs(move.links) do
			local next_move = set.moves[link.to]
			local gap = hit + t(next_move.wind / rules.pace) - stun
			follow[#follow + 1] = {
				words = Core.link_words(link),
				button = link.button,
				to = link.to,
				gap = gap,
				sure = gap < 0,
			}
		end
		rows[i] = {
			move = name,
			shape = move.shape,
			wind = wind,
			hit = hit,
			rest = rest,
			total = wind + hit + rest,
			damage = move.damage * move.hits * rules.power,
			on_hit = stun - hit - rest,
			on_block = held - hit - rest - t(Core.BLOCK_MORE),
			reach = move.reach * rules.reach,
			stamina = move.stamina,
			from = from[name] or {},
			follow = follow,
		}
	end
	return rows
end

-- The string of moves worth the most that nobody caught by its first blow
-- can get out of, on the ground with nothing else going on. `pressed`
-- leaves out what takes more than pressing buttons, for a routine to throw.
-- `first` is the one follow-up of the start to begin with.
function Frames.best(set, rules, pressed, first)
	local best, spent = { damage = 0, moves = {}, presses = {} }, 0
	local function t(seconds)
		return Core.ticks(rules, seconds)
	end
	local function go(name, words, moves, presses, damage, stamina, landed)
		spent += 1
		local move = set.moves[name]
		if spent > 6000 or (rules.stamina > 0 and stamina <= 0) then
			return
		end
		moves[#moves + 1], presses[#presses + 1] = name, words
		damage += move.damage * move.hits * rules.power
		landed += move.hits
		if damage > best.damage then
			best = { damage = damage, moves = table.clone(moves), presses = table.clone(presses), hits = landed }
		end
		if #moves < 10 and not move.down then
			local stun = max(move.stun, if move.lift > 0 then move.lift * 0.09 else 0)
			for _, link in ipairs(move.links) do
				local simple = true
				for _, when in ipairs(link.when) do
					simple = simple and (when == "hit" or when == "stunned" or when == "forward" and not pressed)
				end
				local next_move = set.moves[link.to]
				if simple and t(move.hit / rules.pace) + t(next_move.wind / rules.pace) < t(stun * Core.less(landed)) then
					go(link.to, Core.link_words(link), moves, presses, damage, stamina - move.stamina, landed)
				end
			end
		end
		moves[#moves], presses[#presses] = nil, nil
	end
	for _, link in ipairs(if first then { first } else set.start) do
		if first or #link.when == 0 then
			go(link.to, Core.link_words(link), {}, {}, 0, if rules.stamina > 0 then rules.stamina else 1e9, 0)
		end
	end
	return best
end

-- What a move set is like, in raw numbers: how quickly its opening blows come
-- out, how hard one of those blows hits, and how far its blows reach: the
-- furthest that leads on to another, or of its openings where none does.
function Frames.weigh(set, rules)
	local rows = {}
	for _, row in ipairs(Frames.rows(set, rules)) do
		rows[row.move] = row
	end
	local quick, hard, n, reach, opens = 0, 0, 0, 0, 0
	for _, link in ipairs(set.start) do
		if #link.when == 0 and link.button ~= "special" then
			quick += rows[link.to].total
			hard += rows[link.to].damage
			opens = max(opens, rows[link.to].reach)
			n += 1
		end
	end
	for _, name in ipairs(set.order) do
		if #set.moves[name].links > 0 then
			reach = max(reach, set.moves[name].reach * rules.reach)
		end
	end
	return { speed = n / max(1, quick), reach = if reach > 0 then reach else opens, power = hard / max(1, n), best = Frames.best(set, rules) }
end

-- What has to be so before the first blow of a string, said shortly.
local FIRST = {
	run = "running", air = "in the air", forward = "forward held", back = "back held", side = "left or right held",
	block = "while blocking", dodge = "after a dodge", perfect = "after a perfect dodge", parry = "after a parry",
	behind = "from behind", stunned = "on a reeling rival", down = "on one that is down", low = "on a weak rival",
	hit = "after a hit", blocked = "after a blocked blow",
}

-- A move set as strings to read: for each way a fight starts, the one worth
-- the most, what is pressed for it and when.
function Frames.strings(set, rules)
	local strings, seen = {}, {}
	for _, link in ipairs(set.start) do
		local best = Frames.best(set, rules, false, link)
		local moves = table.concat(best.moves, ", ")
		if moves ~= "" and not seen[moves] then
			seen[moves] = true
			local presses, whens = { link.button }, {}
			for i = 2, #best.presses do
				-- Every blow of the string lands, so it goes without saying.
				local press = string.gsub(string.gsub(best.presses[i], "hit%+", ""), "stunned%+", "")
				presses[i] = (string.gsub(press, "%+", " "))
			end
			for i, when in ipairs(link.when) do
				whens[i] = FIRST[when]
			end
			local press, when = table.concat(presses, ", "), table.concat(whens, ", ")
			local words = if when == "" then press else when .. ": " .. press
			strings[#strings + 1] = {
				moves = moves,
				press = string.upper(string.sub(words, 1, 1)) .. string.sub(words, 2),
				damage = best.damage,
				hits = best.hits,
			}
		end
	end
	return strings
end

-- Walking up to where a move reaches, as a step of a routine.
local function come(move, rules)
	return "come " .. Core.plain(floor(max(0.8, (if move then move.reach * rules.reach else 1.4) * 0.75) * 10 + 0.5) / 10)
end

-- A routine that throws a set of moves that each follow on light, over and
-- over: `Moves.alone` makes such a set.
function Frames.throws(set, rules)
	return come(set.moves[set.order[1]], rules) .. string.rep(", light", #set.order) .. ", wait 1.2, home, rise 2"
end

-- A routine that shows a move set off: walk up, its best string, what heavy
-- and special start with, a dodge and a guard, over and over.
function Frames.show_off(set, rules)
	local words = {}
	local best = Frames.best(set, rules, true)
	if best.moves[1] then
		words[1] = come(set.moves[best.moves[1]], rules)
		for _, press in ipairs(best.presses) do
			words[#words + 1] = string.match(press, "(%a+)$")
		end
		words[#words + 1] = "wait 0.9"
	end
	for _, button in ipairs({ "light", "heavy", "special" }) do
		for _, link in ipairs(set.start) do
			if link.button == button and #link.when == 0 then
				-- Three of a button in a row, as far as its follow-ups go.
				local name, n = link.to, 0
				words[#words + 1] = come(set.moves[name], rules)
				while name and n < 3 do
					words[#words + 1] = button
					n += 1
					local after
					for _, more in ipairs(set.moves[name].links) do
						if more.button == button and #more.when == 0 then
							after = more.to
							break
						end
					end
					name = after
				end
				words[#words + 1] = "wait 0.8"
				break
			end
		end
	end
	words[#words + 1] = "dodge back, wait 0.4, guard 0.6, home, rise 2"
	return table.concat(words, ", ")
end

-- What is worth fixing in a move set that reads cleanly: moves nothing
-- leads to, a button that does nothing, a move too slow to ever land.
function Frames.look_over(set)
	local notes = {}
	local function note(move, words, tone)
		notes[#notes + 1] = { move = move, words = words, tone = tone or "yellow" }
	end
	local plain = {}
	local reached, queue = {}, {}
	local function reach(links)
		for _, link in ipairs(links) do
			if not reached[link.to] then
				reached[link.to] = true
				queue[#queue + 1] = link.to
			end
		end
	end
	for _, link in ipairs(set.start) do
		if #link.when == 0 then
			plain[link.button] = true
		end
	end
	reach(set.start)
	local at = 1
	while queue[at] do
		reach(set.moves[queue[at]].links)
		at += 1
	end
	if #set.start == 0 then
		note("start", "Nothing starts a fight yet. Join Start to a move, on light or heavy.", "red")
	else
		for _, button in ipairs({ "light", "heavy" }) do
			if not plain[button] then
				note("start", "Pressing " .. button .. " on its own does nothing.")
			end
		end
	end
	for _, name in ipairs(set.order) do
		local move = set.moves[name]
		if not reached[name] then
			note(name, "Nothing leads to " .. name .. ", so it is never used.")
		end
		if move.wind + move.hit + move.rest > 2.5 then
			note(name, name .. " takes " .. Core.plain(move.wind + move.hit + move.rest) .. " seconds. Most people will walk away from it.")
		end
		if move.damage == 0 and move.balance == 0 and move.push == 0 then
			note(name, name .. " does nothing to what it hits.")
		end
		local seen = {}
		for _, link in ipairs(move.links) do
			local words = Core.link_words(link)
			if seen[words] then
				note(name, "Two follow-ups of " .. name .. " wait for " .. words .. ". Only the first is used.")
			end
			seen[words] = true
		end
	end
	return notes
end

-- How fast a fighter walks up to the other, in metres a second.
local WALK = 3

-- Plays two fighters against each other on a line, with no game. Each is
-- `{ set, rules, routine, health, x }`; answers what happened, as `{ at,
-- who, what, move, points }`, and each one's health at the end.
function Frames.bout(a, b, seconds)
	local sides = { a, b }
	local told = {}
	for i, side in ipairs(sides) do
		side.me = Core.fresh(side.rules)
		side.steps = Core.routine(side.routine)
		side.at, side.since = 0, 0
		side.health = side.health or 100
		side.x = side.x or (if i == 1 then 0 else 1.6)
		side.done = 0
	end
	local rate = a.rules.rate
	for now = 1, floor(seconds * rate) do
		for i, side in ipairs(sides) do
			local other = sides[3 - i]
			local toward = if other.x >= side.x then 1 else -1
			local me = side.me
			local far = math.abs(other.x - side.x)
			local threat = other.me.doing == "wind_up" and other.me.ends - now <= rate * 0.12 or other.me.doing == "strike"
			local input
			input, side.at, side.since = Core.play(side.steps, side.at, side.since, me, side.rules, { far = far, threat = threat, held = Core.held(me, side.set) }, now)
			input.dodge_way = if input.way == "forward" then 0 else math.pi
			input.target = { stunned = other.me.doing == "hurt" or other.me.doing == "broken", down = other.me.doing == "down" }
			for _, news in ipairs(Core.step(me, input, side.set, side.rules, now)) do
				told[#told + 1] = { at = now, who = i, what = news.what, move = news.move }
			end
			local speed = Core.speed(me, side.set, side.rules, now)
			if input.come and me.doing == "ready" and far > input.come then
				side.x += toward * min(WALK / rate, far - input.come)
			elseif speed and speed ~= 0 then
				local way = toward
				if me.doing == "dodge" then
					way = toward * math.cos(me.angle)
				elseif me.doing == "hurt" or me.doing == "down" or me.doing == "broken" then
					way = -toward
				end
				side.x += way * speed / rate
				if math.abs(other.x - side.x) < 0.7 and way == toward then
					side.x = other.x - toward * 0.7
				end
			end
			local move = Core.striking(me, side.set, now)
			if move and #me.struck == 0 and Core.touches(move, side.rules.reach, far, 0, 0.35) then
				me.struck = { 1 }
				local hit = { move = move, charge = me.charge, points = Core.points(move, side.rules, me.charge), from = 0, way = 0 }
				local got = Core.take(other.me, other.set, other.rules, hit, now)
				Core.landed(me, side.set, side.rules, got.how, now)
				other.health = max(0, other.health - got.points)
				side.done += got.points
				told[#told + 1] = { at = now, who = i, what = got.how, move = move.name, points = got.points, health = other.health, combo = me.combo }
			end
		end
		if a.health <= 0 or b.health <= 0 then
			break
		end
	end
	return told
end

return Frames
