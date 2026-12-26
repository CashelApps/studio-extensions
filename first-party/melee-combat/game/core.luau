-- Melee combat's rules, for any fighter in any game: reading a move set
-- from its text, what a fighter may do next, and what a blow does to
-- whoever it meets (a hit, a block, a parry, a dodge, a broken guard).
--
-- Nothing here touches a game. It takes plain tables and numbers and
-- changes the fighter's table it is given, so the same file runs a fight
-- in a Cashel game, works out frame data for the Studio's popup, plays a
-- whole bout with no game at all, and can be carried to another engine.
-- `fighter.luau` is the thin layer that joins it to Cashel.
--
-- Times in a move set are seconds, distances metres for a person 1.8 m
-- tall (the layer scales them to the fighter's own size), and damage is
-- points for something with 100 health. Inside, time is counted in ticks,
-- so every machine plays the same fight.

local Core = {}

local abs, floor, max, min = math.abs, math.floor, math.max, math.min
local PI = math.pi

-- The buttons a fighter presses, by number as its state keeps them.
local BUTTONS = { "light", "heavy", "special", "dodge", "block" }
local CODES = { light = 1, heavy = 2, special = 3, dodge = 4, block = 5 }
Core.BUTTONS = BUTTONS
Core.ATTACKS = { "light", "heavy", "special" }

-- What a fighter is doing, as its state names it.
local DOING = { "ready", "wind_up", "strike", "recover", "guard", "dodge", "hurt", "broken", "down" }
Core.DOING = DOING
-- The same, by the number a game's state keeps: ready is 0.
Core.DOES = {}
for i, doing in ipairs(DOING) do
	Core.DOES[doing] = i - 1
end

-- The short chances a fighter can have, by number: after a parry, after a
-- dodge just in time, after any dodge, and the moment it can't be hit
-- while it gets up.
local PARRIED, PERFECT, DODGED, RISING = 1, 2, 3, 4
Core.PARRIED, Core.PERFECT, Core.DODGED, Core.RISING = PARRIED, PERFECT, DODGED, RISING

-- What has to be so for a follow-up to be the one taken.
local WHEN_ORDER = { "run", "air", "forward", "back", "side", "block", "dodge", "perfect", "parry", "hit", "blocked", "behind", "stunned", "down", "low" }
local WHEN = {
	run = "it is running",
	air = "it is off the ground",
	forward = "the way it is facing is held",
	back = "the way behind it is held",
	side = "a way to either side is held",
	block = "it is blocking",
	dodge = "it has just dodged",
	perfect = "it has just dodged a blow at the last moment",
	parry = "it has just parried",
	hit = "its last move landed cleanly",
	blocked = "its last move was blocked",
	behind = "its target has its back to it",
	stunned = "its target is reeling or its guard is broken",
	down = "its target is on the ground",
	low = "its target has under a quarter of its health",
}
Core.WHEN, Core.WHEN_ORDER = WHEN, WHEN_ORDER

-- The numbers a move can set: its name in the text, its label, the least
-- and the most, and what it is.
local NUMBERS = {
	{ "wind", "Wind-up", 0, 3, "Seconds before it can hit." },
	{ "hit", "Hitting", 0.02, 3, "Seconds it can hit for." },
	{ "rest", "Recovery", 0, 3, "Seconds before it is ready again. A follow-up, a dodge or a block cuts it short." },
	{ "damage", "Damage", 0, 999, "Points it takes from something with 100 health." },
	{ "balance", "Balance", 0, 999, "How hard it is to stay standing through it." },
	{ "stamina", "Stamina", 0, 999, "What it costs to throw." },
	{ "reach", "Reach", 0.1, 30, "How far it reaches, in metres for a person's size." },
	{ "arc", "Arc", 5, 360, "How wide it sweeps, in degrees." },
	{ "step", "Step", -10, 20, "How far it carries the fighter forward, in metres. Below 0 steps back." },
	{ "push", "Push", 0, 60, "How fast it throws back what it hits, in metres a second." },
	{ "lift", "Lift", 0, 40, "How fast it throws up what it hits, in metres a second." },
	{ "stun", "Stun", 0, 5, "Seconds what it hits can't act for." },
	{ "stop", "Hit stop", 0, 0.5, "Seconds both freeze for as it lands." },
	{ "charge", "Charge", 0, 5, "Seconds it can be held for, up to twice the damage. 0: it can't." },
	{ "hits", "Hits", 1, 12, "How many times it can hit the same thing." },
	{ "guard", "Guard cost", 0, 999, "Stamina it takes to block it." },
	{ "chain", "Chain", 0, 3, "Seconds after it ends in which a follow-up still counts." },
}
Core.NUMBERS = NUMBERS
local NUMBER = {}
for i, row in ipairs(NUMBERS) do
	NUMBER[row[1]] = { at = i, label = row[2], least = row[3], most = row[4], about = row[5] }
end

-- The yes-or-no words a move can carry.
local FLAGS = {
	{ "armour", "Armour", "Hits don't stop it once it has started." },
	{ "unblockable", "Unblockable", "It goes through a block and can't be parried." },
	{ "breaks", "Breaks guard", "Blocking it breaks the guard. It can still be parried." },
	{ "down", "Knocks down", "It knocks what it hits to the ground." },
	{ "floor", "Hits the ground", "It can hit a fighter lying on the ground." },
	{ "cancel", "Can be cancelled", "A dodge or a block stops it before it hits." },
	{ "still", "Doesn't turn", "It keeps the way it started in, so it can be walked round." },
}
Core.FLAGS = FLAGS
local FLAG = {}
for i, row in ipairs(FLAGS) do
	FLAG[row[1]] = { at = i, label = row[2], about = row[3] }
end

-- Every shape a blow can have: the way it goes (`path`) and what throws it
-- (`limb`), which the looks pose and draw it by, and the numbers a move of
-- that shape has until it says otherwise.
local SHAPES, SHAPE_ORDER = {}, {}
local function shape(name, about, path, limb, n, more)
	local s = {
		about = about,
		path = path,
		limb = limb,
		wind = n[1],
		hit = n[2],
		rest = n[3],
		damage = n[4],
		balance = n[5],
		stamina = n[6],
		reach = n[7],
		arc = n[8],
		step = n[9],
		push = n[10],
		stun = n[11],
		stop = n[12],
		lift = 0,
		charge = 0,
		hits = 1,
		chain = 0.3,
	}
	for key, value in pairs(more or {}) do
		s[key] = value
	end
	SHAPES[name] = s
	SHAPE_ORDER[#SHAPE_ORDER + 1] = name
end

-- wind, hit, rest, damage, balance, stamina, reach, arc, step, push, stun, stop
shape("jab", "A quick straight punch with the leading hand.", "straight", "left", { 0.07, 0.07, 0.18, 5, 8, 4, 1.3, 55, 0.35, 0.8, 0.3, 0.04 })
shape("cross", "A straight punch with the strong hand.", "straight", "right", { 0.1, 0.08, 0.24, 8, 12, 6, 1.45, 55, 0.5, 1.2, 0.34, 0.05 })
shape("hook", "A punch that comes round from the side.", "swing", "right", { 0.14, 0.09, 0.28, 10, 18, 8, 1.3, 110, 0.35, 1.8, 0.38, 0.06 })
shape("uppercut", "A punch from below that lifts what it hits.", "rise", "right", { 0.18, 0.09, 0.34, 13, 24, 10, 1.25, 65, 0.3, 0.8, 0.55, 0.08 }, { lift = 4.5 })
shape("elbow", "A short, hard blow from very close.", "swing", "left", { 0.09, 0.07, 0.22, 9, 20, 6, 1.0, 90, 0.3, 1.2, 0.36, 0.06 })
shape("knee", "A driving knee from very close.", "rise", "foot", { 0.12, 0.08, 0.26, 11, 24, 8, 1.05, 60, 0.6, 1.2, 0.42, 0.07 })
shape("kick", "A straight kick that pushes back.", "straight", "foot", { 0.16, 0.09, 0.32, 11, 22, 9, 1.7, 50, 0.4, 4, 0.38, 0.06 })
shape("roundhouse", "A wide, heavy kick.", "swing", "foot", { 0.22, 0.11, 0.38, 15, 30, 12, 1.75, 150, 0.4, 3.2, 0.44, 0.08 })
shape("sweep", "A low kick that takes the legs away.", "low", "foot", { 0.2, 0.1, 0.38, 8, 30, 10, 1.6, 170, 0.2, 0.5, 0.3, 0.06 }, { down = true, floor = true })
shape("stomp", "A foot brought down on something lying there.", "over", "foot", { 0.24, 0.09, 0.4, 18, 20, 10, 1.2, 90, 0.4, 0.4, 0.4, 0.09 }, { floor = true })
shape("bash", "A shove with a shield or a shoulder.", "straight", "body", { 0.16, 0.09, 0.32, 6, 42, 10, 1.4, 85, 0.8, 3.4, 0.55, 0.07 })
shape("tackle", "A running charge with the whole body.", "straight", "body", { 0.14, 0.24, 0.42, 12, 50, 16, 1.3, 85, 3, 4.5, 0.55, 0.08 })
shape("flurry", "A burst of fast blows.", "flurry", "both", { 0.12, 0.45, 0.32, 3, 6, 16, 1.4, 70, 0.6, 0.4, 0.34, 0.02 }, { hits = 5 })
shape("dive", "A blow brought down from the air.", "over", "foot", { 0.08, 0.32, 0.36, 14, 26, 10, 1.5, 120, 1.4, 2.6, 0.45, 0.07 }, { floor = true })
shape("slash", "A cut from right to left.", "swing", "right", { 0.14, 0.1, 0.28, 12, 16, 8, 2.0, 130, 0.6, 1.4, 0.36, 0.06 })
shape("backslash", "A cut from left to right.", "back", "right", { 0.12, 0.1, 0.28, 12, 16, 8, 2.0, 130, 0.6, 1.4, 0.36, 0.06 })
shape("rising", "A cut from the ground up that lifts what it hits.", "rise", "right", { 0.17, 0.1, 0.34, 14, 22, 10, 1.95, 80, 0.5, 0.8, 0.55, 0.07 }, { lift = 5 })
shape("overhead", "A heavy cut brought straight down.", "over", "right", { 0.28, 0.1, 0.44, 20, 36, 14, 2.1, 65, 0.7, 1.8, 0.5, 0.1 }, { floor = true })
shape("thrust", "A fast, narrow stab with a long reach.", "straight", "right", { 0.17, 0.09, 0.32, 14, 14, 9, 2.6, 32, 0.9, 1.6, 0.34, 0.06 })
shape("spin", "A cut all the way round.", "spin", "right", { 0.22, 0.26, 0.42, 11, 20, 16, 2.1, 360, 0.5, 2.8, 0.38, 0.05 }, { hits = 2 })
shape("slam", "The heaviest blow, brought down on the ground.", "over", "both", { 0.42, 0.12, 0.62, 28, 60, 22, 2.4, 150, 0.8, 4.5, 0.6, 0.14 }, { down = true, floor = true })
shape("swipe", "A claw or a paw across the front.", "swing", "right", { 0.16, 0.1, 0.3, 9, 16, 6, 1.7, 130, 0.5, 1.6, 0.36, 0.06 })
shape("bite", "A lunge with the jaws.", "straight", "body", { 0.2, 0.1, 0.36, 13, 22, 8, 1.5, 60, 0.9, 0.6, 0.42, 0.08 })
shape("pounce", "A leap onto something a long way off.", "straight", "body", { 0.34, 0.3, 0.5, 16, 46, 14, 1.5, 90, 4.5, 3, 0.55, 0.09 }, { down = true })
Core.SHAPES, Core.SHAPE_ORDER = SHAPES, SHAPE_ORDER

-- What a block of a move costs when the move doesn't say.
local function guard_cost(move)
	return move.guard or floor(move.damage * 0.9 + move.balance * 0.35 + 0.5)
end
Core.guard_cost = guard_cost

-- The most a move set holds.
local MOST_MOVES, MOST_LINKS, MOST_STARTS, MOST_NAME = 48, 8, 16, 24
Core.MOST_MOVES, Core.MOST_LINKS, Core.MOST_STARTS = MOST_MOVES, MOST_LINKS, MOST_STARTS

-- READING A MOVE SET ---------------------------------------------------

-- How far apart two words are, for a helpful guess at a misspelt one.
local function apart(a, b)
	local row = {}
	for j = 0, #b do
		row[j] = j
	end
	for i = 1, #a do
		local last = row[0]
		row[0] = i
		for j = 1, #b do
			local keep = row[j]
			local cost = if string.sub(a, i, i) == string.sub(b, j, j) then 0 else 1
			row[j] = min(row[j] + 1, row[j - 1] + 1, last + cost)
			last = keep
		end
	end
	return row[#b]
end

local function nearest(word, ...)
	local best, by = nil, 3
	for _, words in ipairs({ ... }) do
		for key, value in pairs(words) do
			local name = if type(key) == "number" then value else key
			if type(name) == "string" then
				local d = apart(word, name)
				if d < by or (d == by and best ~= nil and name < best) then
					best, by = name, d
				end
			end
		end
	end
	return if best then ' Did you mean "' .. best .. '"?' else ""
end
Core.nearest = nearest

local function trim(text)
	return (string.gsub(string.gsub(text, "^%s+", ""), "%s+$", ""))
end

local function is_name(word)
	return #word <= MOST_NAME and string.find(word, "^[a-z][a-z0-9_%-]*$") ~= nil
end
Core.is_name = is_name

-- One follow-up, such as `parry+light riposte`: its button, what has to be
-- so, and the move it leads to.
local function read_link(text, owner, wrong)
	local words = {}
	for word in string.gmatch(text, "%S+") do
		words[#words + 1] = word
	end
	if #words ~= 2 then
		wrong(owner, 'Write a follow-up as a button and a move, such as "light cross", not "' .. text .. '".')
		return nil
	end
	local parts = string.split(string.lower(words[1]), "+")
	local button = parts[#parts]
	if CODES[button] == nil or CODES[button] > 3 then
		wrong(owner, '"' .. button .. '" is not an attack button. They are light, heavy and special.' .. nearest(button, Core.ATTACKS))
		return nil
	end
	local when = {}
	for i = 1, #parts - 1 do
		if WHEN[parts[i]] == nil then
			wrong(owner, '"' .. parts[i] .. '" is not something a follow-up can wait for.' .. nearest(parts[i], WHEN))
			return nil
		end
		if table.find(when, parts[i]) == nil then
			when[#when + 1] = parts[i]
		end
	end
	return { button = button, when = when, to = string.lower(words[2]) }
end

local function read_links(text, owner, wrong)
	local links = {}
	local most = if owner == "start" then MOST_STARTS else MOST_LINKS
	for _, part in ipairs(string.split(text, ",")) do
		part = trim(part)
		if part ~= "" then
			local link = read_link(part, owner, wrong)
			if link and #links < most then
				links[#links + 1] = link
			elseif link then
				wrong(owner, "It has more than " .. most .. " follow-ups, the most one can have.")
				break
			end
		end
	end
	return links
end

-- Fills a move in from its shape and what it says itself.
function Core.fill(name, shape_name, own)
	local base = SHAPES[shape_name] or SHAPES.jab
	local move = { name = name, shape = shape_name, path = base.path, limb = base.limb, own = own, links = {} }
	for _, row in ipairs(NUMBERS) do
		local key = row[1]
		local value = own[key]
		if value == nil then
			value = base[key]
		end
		move[key] = value
	end
	for _, row in ipairs(FLAGS) do
		local key = row[1]
		if own[key] ~= nil then
			move[key] = own[key]
		else
			move[key] = base[key] == true
		end
	end
	move.guard = guard_cost(move)
	move.clip = own.clip
	move.sound = own.sound
	return move
end

local function read_move(name, body, quoted, wrong)
	local own, shape_name = {}, nil
	local words = {}
	for word in string.gmatch(body, "%S+") do
		words[#words + 1] = word
	end
	local i = 1
	while i <= #words do
		local word = string.lower(words[i])
		local after = words[i + 1]
		if word == "clip" or word == "sound" then
			local at = after and string.match(after, "^\1(%d+)$")
			if at then
				own[word] = quoted[tonumber(at)]
			elseif after then
				own[word] = after
			else
				wrong(name, 'Say which ' .. word .. ', in quotes, such as ' .. word .. ' "Slash 1".')
			end
			i += 2
		elseif NUMBER[word] then
			local row = NUMBER[word]
			local value = after and tonumber(after)
			-- "hit" is a number's name and a shape could be written after it,
			-- so only a number counts as its value.
			if value == nil or value ~= value then
				wrong(name, '"' .. word .. '" needs a number after it, such as "' .. word .. " " .. tostring(SHAPES.jab[word] or 1) .. '".')
				i += 1
			else
				if value < row.least or value > row.most then
					wrong(name, row.label .. " goes from " .. row.least .. " to " .. row.most .. ", so " .. after .. " was kept inside that.", "yellow")
				end
				value = min(max(value, row.least), row.most)
				own[word] = if word == "hits" then floor(value + 0.5) else value
				i += 2
			end
		elseif SHAPES[word] and shape_name == nil then
			shape_name = word
			i += 1
		elseif FLAG[word] then
			own[word] = true
			i += 1
		elseif word == "not" and after and FLAG[string.lower(after)] then
			own[string.lower(after)] = false
			i += 2
		else
			wrong(name, '"' .. word .. '" is not a shape, a number or a word a move knows.' .. nearest(word, SHAPES, NUMBER, FLAG))
			i += if after and tonumber(after) then 2 else 1
		end
	end
	if shape_name == nil then
		if SHAPES[name] then
			shape_name = name
		else
			wrong(name, "Give it a shape first, such as jab, slash or kick.")
			shape_name = "jab"
		end
	end
	return Core.fill(name, shape_name, own)
end

-- Reads a move set from its text. It always answers a set, holding
-- everything it understood, and the list of what it didn't: each `{ move,
-- words, tone }`, red for something wrong and yellow for something worth a
-- look.
function Core.read(text)
	local set = { start = {}, moves = {}, order = {}, at = {} }
	local problems = {}
	local function wrong(move, words, tone)
		if #problems < 40 then
			problems[#problems + 1] = { move = move, words = words, tone = tone or "red" }
		end
	end
	local quoted = {}
	text = string.gsub(text, "[\1\r]", " ")
	text = string.gsub(text, '"([^"\n]*)"', function(words)
		quoted[#quoted + 1] = string.sub(words, 1, 32)
		return "\1" .. #quoted
	end)
	text = string.gsub(text, "\n", ";")
	for _, entry in ipairs(string.split(text, ";")) do
		entry = trim(entry)
		if entry ~= "" and string.sub(entry, 1, 2) ~= "--" then
			local name, body = string.match(entry, "^([^:]+):(.*)$")
			if name == nil then
				wrong("", 'Start each move with its name and a colon, such as "jab: jab", not "' .. string.sub(entry, 1, 40) .. '".')
			else
				name = string.lower(trim(name))
				if name == "start" then
					set.start = read_links(body, "start", wrong)
				elseif not is_name(name) then
					wrong(name, "A move's name is small letters, digits, _ or -, up to " .. MOST_NAME .. " of them, and starts with a letter.")
				elseif set.moves[name] then
					wrong(name, "There are two moves called " .. name .. ". The first one is used.")
				elseif #set.order >= MOST_MOVES then
					wrong(name, "A move set holds up to " .. MOST_MOVES .. " moves.")
				else
					local what, links = string.match(body, "^([^>]*)>(.*)$")
					local move = read_move(name, what or body, quoted, wrong)
					if links then
						move.links = read_links(links, name, wrong)
					end
					set.moves[name] = move
					set.order[#set.order + 1] = name
					set.at[name] = #set.order
				end
			end
		end
	end
	-- Follow-ups to moves it doesn't have.
	local function kept(links, owner)
		local out = {}
		for _, link in ipairs(links) do
			if set.moves[link.to] then
				out[#out + 1] = link
			else
				wrong(owner, 'There is no move called "' .. link.to .. '".' .. nearest(link.to, set.order))
			end
		end
		return out
	end
	set.start = kept(set.start, "start")
	for _, name in ipairs(set.order) do
		set.moves[name].links = kept(set.moves[name].links, name)
	end
	return set, problems
end

-- The same set read as it is asked for: what a game uses, since most ticks
-- a fighter needs none of a long text, and otherwise its first moves and the
-- one it is on. It says nothing about mistakes and leaves them out, as
-- `Core.read` does. A text with nothing to start with answers `instead`.
local function unsaid() end
local function opened_text(text)
	local quoted = {}
	for _, odd in ipairs({ "\1", "\r" }) do
		if string.find(text, odd, 1, true) then
			text = string.gsub(text, odd, " ")
		end
	end
	if string.find(text, '"', 1, true) then
		text = string.gsub(text, '"([^"\n]*)"', function(words)
			quoted[#quoted + 1] = string.sub(words, 1, 32)
			return "\1" .. #quoted
		end)
	end
	local bodies, order, at, first = {}, {}, {}, ""
	for _, line in ipairs(string.split(text, "\n")) do
		for _, entry in ipairs(string.split(line, ";")) do
			local colon = string.find(entry, ":", 1, true)
			if colon then
				local name = string.lower(trim(string.sub(entry, 1, colon - 1)))
				if name == "start" then
					first = string.sub(entry, colon + 1)
				elseif bodies[name] == nil and #order < MOST_MOVES and is_name(name) then
					bodies[name] = string.sub(entry, colon + 1)
					order[#order + 1] = name
					at[name] = #order
				end
			end
		end
	end
	return { quoted = quoted, bodies = bodies, order = order, at = at, first = first }
end

function Core.open(text, instead)
	local read = nil
	local function links(body, owner)
		local out = {}
		for _, link in ipairs(read_links(body, owner, unsaid)) do
			if read.bodies[link.to] then
				out[#out + 1] = link
			end
		end
		return out
	end
	local function move_of(moves, name)
		local body = read.bodies[name]
		if body == nil then
			return nil
		end
		local more = string.find(body, ">", 1, true)
		local move = read_move(name, if more then string.sub(body, 1, more - 1) else body, read.quoted, unsaid)
		move.links = if more then links(string.sub(body, more + 1), name) else {}
		rawset(moves, name, move)
		return move
	end
	-- Whether anything it starts with is a move it has.
	local function starts()
		for _, part in ipairs(string.split(read.first, ",")) do
			local to = string.match(part, "(%S+)%s*$")
			if to and read.bodies[string.lower(to)] and #links(part, "start") > 0 then
				return true
			end
		end
		return false
	end
	return setmetatable({}, {
		__index = function(set, key)
			if read == nil then
				read = opened_text(text)
				if instead == nil or starts() then
					set.order, set.at, set.moves = read.order, read.at, setmetatable({}, { __index = move_of })
				else
					set.order, set.at, set.moves, set.start = instead.order, instead.at, instead.moves, instead.start
				end
				if rawget(set, key) ~= nil then
					return rawget(set, key)
				end
			end
			if key == "start" then
				set.start = links(read.first, "start")
				return set.start
			end
			return nil
		end,
	})
end

local function plain(value)
	local text = string.format("%.3f", value)
	text = string.gsub(text, "0+$", "")
	return (string.gsub(text, "%.$", ""))
end
Core.plain = plain

local function link_words(link)
	local words = {}
	for _, when in ipairs(WHEN_ORDER) do
		if table.find(link.when, when) then
			words[#words + 1] = when
		end
	end
	words[#words + 1] = link.button
	return table.concat(words, "+")
end
Core.link_words = link_words

-- A move set as its text, saying only what differs from each shape. `sep`
-- goes between the moves: "; " for one line, ";\n" for a readable list.
function Core.write(set, sep)
	local entries = {}
	local function links(list)
		local out = {}
		for _, link in ipairs(list) do
			out[#out + 1] = link_words(link) .. " " .. link.to
		end
		return table.concat(out, ", ")
	end
	entries[1] = "start: " .. links(set.start)
	for _, name in ipairs(set.order) do
		local move = set.moves[name]
		local base = SHAPES[move.shape]
		local words = { name .. ": " .. move.shape }
		for _, row in ipairs(NUMBERS) do
			local key = row[1]
			local value = move.own[key]
			if value ~= nil and value ~= base[key] then
				words[#words + 1] = key .. " " .. plain(value)
			end
		end
		for _, row in ipairs(FLAGS) do
			local key = row[1]
			local value = move.own[key]
			if value ~= nil and value ~= (base[key] == true) then
				words[#words + 1] = if value then key else "not " .. key
			end
		end
		for _, key in ipairs({ "clip", "sound" }) do
			if move.own[key] then
				words[#words + 1] = key .. ' "' .. string.gsub(move.own[key], '[";\n]', "") .. '"'
			end
		end
		local line = table.concat(words, " ")
		if #move.links > 0 then
			line = line .. " > " .. links(move.links)
		end
		entries[#entries + 1] = line
	end
	return table.concat(entries, sep or "; ")
end

-- THE BUILT-IN STYLES --------------------------------------------------

-- Each is a whole move set in the same words anyone writes their own in,
-- so any of them can be opened in the combo editor and changed.
local STYLES = {
	{
		"fists",
		"Fists",
		"A brawler: quick jabs into hooks, a launcher after a parry and a shoulder charge from a run.",
		[[
start: light jab, heavy hook, special flurry, forward+heavy uppercut, run+light shoulder, run+heavy shoulder, air+light drop, air+heavy drop, dodge+light elbow, perfect+heavy launch, parry+light elbow, parry+heavy launch, block+light shove, down+heavy stomp;
jab: jab > light cross, heavy uppercut;
cross: cross > light body, heavy hook, special flurry;
body: hook damage 9 arc 80 push 0.8 > light elbow, heavy launch;
elbow: elbow > light cross, heavy smash, special flurry;
hook: hook charge 0.6 > light cross, heavy smash;
uppercut: uppercut > light elbow, heavy smash;
launch: uppercut damage 15 balance 40 lift 6.5 > light drop;
smash: hook wind 0.26 rest 0.44 damage 20 balance 44 stamina 14 push 5 stun 0.5 stop 0.1 down;
flurry: flurry > light body, heavy smash;
shoulder: tackle;
shove: bash cancel;
drop: dive;
stomp: stomp]],
	},
	{
		"kickboxer",
		"Kickboxer",
		"Long legs: kicks that keep people away, a sweep, and knees up close.",
		[[
start: light jab, heavy kick, special spinning, side+heavy roundhouse, back+heavy sweep, run+light flying, run+heavy flying, air+light drop, air+heavy drop, dodge+light low, perfect+heavy roundhouse, parry+light knee, parry+heavy spinning, block+light push, down+heavy stomp;
jab: jab > light cross, heavy low;
cross: cross > light low, heavy roundhouse, forward+heavy knee;
low: kick wind 0.12 rest 0.24 damage 10 reach 1.6 push 0.6 > light knee, heavy roundhouse;
knee: knee > light cross, heavy spinning;
kick: kick wind 0.15 damage 15 reach 1.8 > light low, heavy roundhouse;
roundhouse: roundhouse damage 18 reach 1.8 charge 0.5 > light low, heavy spinning;
spinning: roundhouse wind 0.3 damage 20 balance 42 arc 220 step 0.9 push 5 down;
sweep: sweep > light low, heavy stomp;
push: kick wind 0.1 damage 6 balance 30 push 6 cancel;
flying: tackle damage 15 step 3.4 lift 1.5;
drop: dive;
stomp: stomp]],
	},
	{
		"sword",
		"Sword",
		"A fair fight: three quick cuts, a thrust for reach and a held overhead.",
		[[
start: light cut, heavy cleave, special whirl, forward+heavy thrust, run+light dash, run+heavy dash, air+light plunge, air+heavy plunge, dodge+light quick, perfect+heavy riposte, parry+light riposte, parry+heavy riposte, block+light pommel, down+heavy finish;
cut: slash > light back_cut, heavy rise;
back_cut: backslash > light third, heavy cleave;
third: slash damage 16 balance 26 step 0.9 push 3 stun 0.42 rest 0.36 > heavy whirl;
rise: rising > light plunge, heavy cleave;
cleave: overhead charge 0.8 > light quick;
thrust: thrust > light back_cut, heavy whirl;
quick: backslash wind 0.08 damage 10 > light third, heavy thrust;
whirl: spin;
riposte: thrust wind 0.1 damage 30 balance 50 step 1.2 stun 0.6 stop 0.12;
pommel: bash damage 5 step 0.5 reach 1.2;
dash: thrust step 2.8 damage 17 balance 30;
plunge: dive reach 1.9 damage 18;
finish: overhead wind 0.3 damage 30 reach 1.8]],
	},
	{
		"greatsword",
		"Greatsword",
		"Slow and unstoppable: wide swings that shrug off hits once they start, and a slam that cracks a guard.",
		[[
start: light sweep_cut, heavy crush, special storm, forward+heavy lunge, run+light charge_cut, run+heavy charge_cut, air+light plunge, air+heavy plunge, dodge+light rise, parry+light lunge, parry+heavy crush, block+light shoulder, down+heavy crush;
sweep_cut: slash wind 0.32 hit 0.14 rest 0.46 damage 19 balance 38 stamina 14 reach 2.7 arc 150 step 0.9 push 3 stun 0.42 stop 0.1 armour > light return_cut, heavy crush;
return_cut: backslash wind 0.28 hit 0.14 rest 0.48 damage 19 balance 38 stamina 14 reach 2.7 arc 150 step 0.9 push 3 stun 0.42 stop 0.1 armour > light sweep_cut, heavy storm;
crush: slam wind 0.46 damage 34 reach 2.8 charge 1 armour breaks;
rise: rising wind 0.24 damage 22 balance 36 reach 2.6 lift 6 stop 0.1 armour > heavy crush;
storm: spin wind 0.36 hit 0.6 rest 0.6 damage 11 stamina 26 reach 2.8 hits 3 armour;
lunge: thrust wind 0.28 damage 24 balance 34 reach 3.2 step 1.4 stop 0.1 armour;
charge_cut: slash wind 0.24 damage 26 balance 48 reach 2.8 step 3 push 5 stop 0.12 armour;
shoulder: bash damage 9;
plunge: dive reach 2.4 damage 28 balance 46 down]],
	},
	{
		"daggers",
		"Daggers",
		"Fast and close: long strings of small cuts, and far more from behind.",
		[[
start: light nick, heavy stab, special dance, behind+light backstab, behind+heavy backstab, forward+heavy dash, run+light dash, run+heavy dash, air+light plunge, air+heavy plunge, dodge+light slip, perfect+heavy backstab, parry+light backstab, block+light shove, down+heavy finish;
nick: slash wind 0.06 hit 0.06 rest 0.16 damage 5 balance 7 stamina 4 reach 1.4 step 0.4 push 0.4 stun 0.28 stop 0.03 > light nick_two, heavy stab;
nick_two: backslash wind 0.06 hit 0.06 rest 0.16 damage 5 balance 7 stamina 4 reach 1.4 step 0.4 push 0.4 stun 0.28 stop 0.03 > light nick_three, heavy stab;
nick_three: slash wind 0.07 hit 0.06 rest 0.18 damage 6 balance 8 stamina 4 reach 1.4 step 0.5 push 0.4 stun 0.3 stop 0.03 > light cross_cut, heavy dance;
cross_cut: backslash wind 0.1 rest 0.24 damage 10 balance 16 reach 1.5 push 1.6 stun 0.36 > heavy dash;
stab: thrust wind 0.12 damage 11 reach 1.7 > light nick_two, heavy dance;
dance: flurry hit 0.5 damage 4 hits 6 reach 1.6 step 1 stamina 18;
dash: thrust wind 0.1 damage 12 reach 1.6 step 3 > light nick;
slip: slash wind 0.05 damage 9 reach 1.5 step 1.2 > light nick_two, heavy stab;
backstab: thrust wind 0.12 damage 34 balance 40 reach 1.5 stun 0.7 stop 0.12;
shove: bash damage 4 push 4;
plunge: dive damage 15;
finish: thrust wind 0.2 damage 26 reach 1.4 floor]],
	},
	{
		"spear",
		"Spear",
		"Keeps its distance: the longest reach, a sweep for crowds and a vault for closing in.",
		[[
start: light poke, heavy drive, special wheel, back+light retreat, side+heavy sweep_low, run+light rush, run+heavy rush, air+light plunge, air+heavy plunge, dodge+light poke, perfect+heavy drive, parry+light drive, parry+heavy wheel, block+light shaft, down+heavy pin;
poke: thrust wind 0.13 damage 9 reach 3 step 0.4 > light poke_two, heavy sweep_low;
poke_two: thrust wind 0.12 damage 10 reach 3 step 0.5 > light poke_three, heavy drive;
poke_three: thrust wind 0.16 damage 14 balance 22 reach 3.2 step 0.8 push 3.4;
drive: thrust wind 0.26 damage 22 balance 34 reach 3.4 step 1.6 push 4 stop 0.09 charge 0.6;
retreat: thrust wind 0.12 damage 8 reach 3 step -1.4 cancel;
sweep_low: sweep wind 0.24 damage 11 reach 2.8 > light poke, heavy pin;
wheel: spin damage 12 reach 2.9 hit 0.4 hits 3;
rush: thrust wind 0.16 damage 20 balance 36 reach 3 step 4 push 4;
shaft: bash damage 5 reach 1.6 push 4.5;
plunge: dive reach 2.4 damage 22 down;
pin: overhead wind 0.26 damage 26 reach 2.6 arc 40]],
	},
	{
		"sword_and_shield",
		"Sword and shield",
		"Defence first: a shield that hits back, and a thrust from behind it.",
		[[
start: light cut, heavy chop, special charge, block+light bash, block+heavy cover, run+light dash, run+heavy charge, air+light plunge, air+heavy plunge, dodge+light cut, parry+light riposte, parry+heavy riposte, down+heavy finish;
cut: slash damage 13 reach 1.95 rest 0.24 > light back_cut, heavy bash;
back_cut: backslash damage 13 reach 1.95 rest 0.24 > light chop, heavy bash;
chop: overhead wind 0.24 damage 20 reach 2 > heavy charge;
bash: bash > light cut, heavy chop;
cover: thrust wind 0.18 damage 13 reach 2 armour;
charge: tackle damage 14 step 3.2 armour;
riposte: thrust wind 0.1 damage 28 balance 50 stun 0.6 stop 0.12;
dash: thrust damage 15 step 2.4;
plunge: dive reach 1.8 damage 17;
finish: overhead wind 0.28 damage 28 reach 1.7]],
	},
	{
		"hammer",
		"Hammer",
		"Every blow counts: it knocks down, breaks guards and can be held for twice as much.",
		[[
start: light swing, heavy pound, special quake, forward+heavy upswing, run+light barge, run+heavy barge, air+light drop, air+heavy drop, dodge+light swing, parry+light upswing, parry+heavy pound, block+light shove, down+heavy pound;
swing: slash wind 0.26 hit 0.12 rest 0.4 damage 18 balance 40 stamina 12 reach 2.1 push 3.6 stun 0.48 stop 0.1 > light backswing, heavy upswing;
backswing: backslash wind 0.24 hit 0.12 rest 0.42 damage 18 balance 40 stamina 12 reach 2.1 push 3.6 stun 0.48 stop 0.1 > light pound, heavy pound;
upswing: rising wind 0.26 damage 20 balance 46 reach 2.1 lift 7 stop 0.12 > heavy pound;
pound: slam charge 0.9 reach 2.3 armour breaks;
quake: slam wind 0.6 damage 24 reach 3.6 arc 360 stamina 30 lift 4 armour breaks;
barge: tackle damage 14 step 2.8 armour;
shove: bash damage 7 push 5;
drop: dive reach 2.1 damage 26 balance 60 down]],
	},
	{
		"axe",
		"Axe",
		"Chops that bite: slower than a sword, harder to stand up to, and a held cleave that splits a guard.",
		[[
start: light chop, heavy cleave, special whirl, forward+heavy split, run+light leap, run+heavy leap, air+light drop, air+heavy drop, dodge+light hew, perfect+heavy split, parry+light hew, parry+heavy split, block+light haft, down+heavy split;
chop: overhead wind 0.2 rest 0.32 damage 15 balance 26 stamina 9 reach 1.9 push 1.6 stop 0.07 > light hew, heavy cleave;
hew: slash wind 0.17 rest 0.32 damage 14 balance 24 stamina 9 push 2 stop 0.07 > light back_hew, heavy split;
back_hew: backslash wind 0.17 rest 0.36 damage 16 balance 28 stamina 9 push 3 stun 0.42 stop 0.07 > light chop, heavy whirl;
cleave: slash wind 0.3 hit 0.14 rest 0.44 damage 24 balance 42 stamina 15 reach 2.1 arc 140 push 3.6 stun 0.46 stop 0.1 charge 0.7 > light back_hew;
split: overhead wind 0.34 rest 0.5 damage 30 balance 50 stamina 17 reach 2 push 2 stun 0.5 stop 0.12 breaks;
whirl: spin wind 0.26 damage 12 reach 2.1 hits 2;
leap: overhead wind 0.2 damage 20 balance 38 stamina 14 reach 1.9 step 2.8 lift 0 push 3 stop 0.09;
haft: bash damage 5 reach 1.3;
drop: dive reach 1.9 damage 20 balance 44]],
	},
	{
		"claws",
		"Claws",
		"For beasts and monsters: swipes, a bite, and a leap from a long way off.",
		[[
start: light swipe, heavy maul, special pounce, run+light pounce, run+heavy pounce, air+light rake, air+heavy rake, dodge+light bite, parry+light bite, stunned+heavy bite, down+heavy maul_down;
swipe: swipe wind 0.13 damage 11 reach 1.9 > light swipe_two, heavy bite;
swipe_two: swipe wind 0.12 damage 12 reach 1.9 > light bite, heavy maul;
bite: bite wind 0.14 damage 15 > light swipe;
maul: swipe wind 0.26 hit 0.14 rest 0.4 damage 22 reach 2.1 balance 36 step 1 push 3.4 stun 0.48 stop 0.1;
pounce: pounce;
rake: dive damage 12;
maul_down: stomp wind 0.2 damage 20 reach 1.5]],
	},
	{
		"staff",
		"Staff",
		"Flowing circles: spins and sweeps that hold off a crowd from every side.",
		[[
start: light tap, heavy arc, special cyclone, forward+heavy jab, back+heavy sweep_low, run+light vault, run+heavy vault, air+light drop, air+heavy drop, dodge+light tap, perfect+heavy cyclone, parry+light jab, parry+heavy arc, block+light shaft, down+heavy tap_down;
tap: slash wind 0.1 damage 8 balance 12 reach 2.3 stun 0.32 > light tap_back, heavy arc;
tap_back: backslash wind 0.1 damage 8 balance 12 reach 2.3 stun 0.32 > light jab, heavy sweep_low;
jab: thrust wind 0.12 damage 11 reach 2.8 push 3 > light turn, heavy cyclone;
turn: spin wind 0.16 hit 0.18 rest 0.3 damage 12 hits 1 reach 2.4 > heavy arc;
arc: overhead wind 0.24 damage 18 reach 2.5 charge 0.6 > light tap_back;
sweep_low: sweep reach 2.4 damage 10 > light jab, heavy tap_down;
cyclone: spin hit 0.7 rest 0.5 damage 7 hits 5 reach 2.6 step 1.6 stamina 26;
shaft: bash damage 5 reach 1.6 push 5;
vault: tackle damage 13 reach 1.9 step 3.6;
drop: dive reach 2.2;
tap_down: overhead wind 0.22 damage 20 reach 2.3]],
	},
}
Core.STYLES = {}
Core.STYLE_ORDER = {}
for i, row in ipairs(STYLES) do
	local set, problems = Core.read(row[4])
	set.name = row[1]
	Core.STYLES[row[1]] = { label = row[2], about = row[3], text = row[4], set = set, problems = problems }
	Core.STYLE_ORDER[i] = row[1]
end

-- The move set a fighter uses: its own text when that can be played, else
-- its style's.
function Core.set_for(style, text)
	local set = (Core.STYLES[style] or Core.STYLES.fists).set
	if type(text) == "string" and string.find(text, "%S") then
		return Core.open(text, set)
	end
	return set
end

-- One word of what a fighter carries: a style, or one of the game's Weapons
-- by its id, with how hard it hits after either. A Weapon with a style's own
-- word for an id is written "weapon:axe".
local function read_carried(item)
	local word, power = string.match(item, "^%s*([%a_]+)%s*([%d%.]*)%s*$")
	local at = if word then table.find(Core.STYLE_ORDER, word) else nil
	if at == nil then
		word, power = string.match(item, "^%s*([%w_:%-]+)%s*([%d%.]*)%s*$")
		if word == nil then
			return nil
		end
		word = string.match(word, "^weapon:(.+)$") or word
	end
	return { style = at or 0, weapon = if at then "" else word, power = max(0, min(1000, tonumber(power) or 0)) }
end

-- What a fighter carries besides its own, from its setting's words:
-- "spear, axe 1.4, iron-sword" is a spear, an axe that hits with a power of
-- 1.4 and one of the game's Weapons. Each is a style by its place in the
-- list, 0 for a Weapon by its id, and its power, or 0 to keep the fighter's
-- own. `known` says whether the game has a Weapon: a word that is neither
-- one nor a style is left out, and takes the place of nothing.
function Core.carried(text, known)
	local list = {}
	for item in string.gmatch(text or "", "[^,]+") do
		local one = read_carried(item)
		if one and #list < 8 and (one.style > 0 or known == nil or known(one.weapon)) then
			list[#list + 1] = one
		end
	end
	return list
end

-- The word that carries the Weapon with this id.
function Core.carry_word(id)
	local plain = read_carried(id)
	return if plain and plain.weapon == id then id else "weapon:" .. id
end

-- THE FIGHT ------------------------------------------------------------

-- What a fighter is made of. The layer fills these from its settings; a
-- part left out has the value here.
local RULES = {
	rate = 60, -- ticks a second
	pace = 1, -- how fast its moves go
	power = 1, -- how much of a move's damage it does
	reach = 1, -- how much of a move's reach it has
	knock = 1, -- how much of a move's push and lift it gives
	stamina = 100, -- the most it has; 0 is never tired
	stamina_back = 28, -- points a second it gets back
	balance = 0, -- what it can take before a hit staggers it; 0: every hit does
	guards = 0.8, -- the share of a blocked blow its guard stops
	parry = 0.18, -- seconds at the start of a block that parry
	dodges = "roll", -- "step", "roll", "dash" or "none"
	dodge_cost = 14,
	dodge_distance = 3,
	dodge_safe = 0.28, -- seconds of a dodge nothing can hit it
	tough = 1, -- the share of a stun and a push it takes
	hit_stop = 1, -- how much of a move's hit stop it has
	buffer = 0.25, -- seconds a press is remembered for
	snap = 1.2, -- metres further than its step it goes to reach a target
}
Core.RULES = RULES
function Core.rules(over)
	local rules = {}
	for key, value in pairs(RULES) do
		rules[key] = value
	end
	for key, value in pairs(over or {}) do
		rules[key] = value
	end
	return rules
end

local GUARD_ARC = math.rad(210)
Core.GUARD_ARC = GUARD_ARC
local BROKEN, STAGGERED, GROUNDED = 1.2, 0.9, 1.1
local STAMINA_WAIT, BALANCE_WAIT, COMBO_WAIT, TAKEN_WAIT = 0.6, 2.5, 1.5, 0.9
local PARRY_WAIT = 0.4
local BLOCK_STUN = 0.55
Core.BLOCK_STUN, Core.BLOCK_MORE = BLOCK_STUN, 0.08
local DODGES = { step = 0.3, roll = 0.55, dash = 0.26 }
Core.DODGES = DODGES

local function ticks(rules, seconds)
	return max(1, floor(seconds * rules.rate + 0.5))
end
Core.ticks = ticks

-- How much of a wind-up is the blow already coming round, so it gets there
-- as the wind-up ends. A blow that is held to charge it waits before that.
local LEAD = 0.36
Core.LEAD = LEAD

local function let_go(me)
	return max(1, floor((me.ends - me.began) * (1 - LEAD)))
end

-- A fighter with nothing happening to it.
function Core.fresh(rules)
	return {
		doing = "ready",
		move = "",
		began = 0,
		ends = 0,
		freeze = 0,
		chain = 0,
		open = 0,
		open_until = 0,
		stamina = rules.stamina,
		balance = rules.balance,
		combo = 0,
		combo_at = 0,
		spent_at = 0,
		hurt_at = 0,
		guard_at = 0,
		want = 0,
		want_at = 0,
		button = 0,
		charge = 0,
		speed = 0,
		strikes = 0,
		landed = 0,
		struck = {},
		taken = 0,
		angle = 0,
	}
end

local function enter(me, doing, now, long)
	me.doing, me.began, me.ends = doing, now, now + long
end

local function opened(me, now)
	return if me.open ~= 0 and now <= me.open_until then me.open else 0
end
Core.opened = opened

-- Whether it has the breath to act: anything above nothing will do.
local function able(me, rules)
	return rules.stamina <= 0 or me.stamina > 0
end

local function spend(me, rules, points, now)
	if rules.stamina > 0 and points > 0 then
		me.stamina = max(0, me.stamina - points)
		me.spent_at = now
	end
end

-- The follow-up a press takes, of a list: the one that asks for the most of
-- what is so, and of two that ask as much, the first written.
local function pick(links, button, has)
	local best, most = nil, -1
	for _, link in ipairs(links) do
		if link.button == button and #link.when > most then
			local so = true
			for _, word in ipairs(link.when) do
				if not has[word] then
					so = false
					break
				end
			end
			if so then
				best, most = link, #link.when
			end
		end
	end
	return best and best.to
end
Core.pick = pick

-- What is so for a fighter now, by the words a follow-up waits for.
-- `input` says how it moves and what its target is doing.
local function facts(me, input, now)
	local open = opened(me, now)
	local way = input.way
	local target = input.target
	local rolling = me.doing == "dodge"
	return {
		run = input.running == true,
		air = input.air == true,
		forward = way == "forward",
		back = way == "back",
		side = way == "side",
		block = me.doing == "guard",
		dodge = rolling or open == DODGED or open == PERFECT,
		perfect = open == PERFECT,
		parry = open == PARRIED,
		hit = me.landed == 1,
		blocked = me.landed == 2,
		behind = target ~= nil and target.behind == true,
		stunned = target ~= nil and target.stunned == true,
		down = target ~= nil and target.down == true,
		low = target ~= nil and target.low == true,
	}
end

-- The move a press would start now, or nil.
function Core.next_move(me, input, set, now, button)
	local has = facts(me, input, now)
	local last = set.moves[me.move]
	local doing = me.doing
	if last and (doing == "recover" or (doing == "ready" and now <= me.chain)) then
		local to = pick(last.links, button, has)
		if to then
			return to
		end
	end
	if doing == "recover" then
		return nil
	end
	if doing == "dodge" then
		-- Out of a dodge, only what the set gives a dodge.
		local to = pick(set.start, button, has)
		if to then
			for _, link in ipairs(set.start) do
				if link.to == to and (table.find(link.when, "dodge") or table.find(link.when, "perfect")) then
					return to
				end
			end
		end
		return nil
	end
	return pick(set.start, button, has)
end

local function throw(me, name, button, set, rules, now, news)
	local move = set.moves[name]
	me.move = name
	me.button = button
	me.charge, me.landed, me.strikes, me.struck = 0, 0, 0, {}
	me.want, me.open, me.chain, me.speed = 0, 0, 0, 0
	enter(me, "wind_up", now, ticks(rules, move.wind / rules.pace))
	spend(me, rules, move.stamina, now)
	news[#news + 1] = { what = "swing", move = name }
end

-- Holds a blow drawn back while its button is down, for as long as the move
-- can be charged: its wind-up waits, a tick for each tick.
local function hold_back(me, input, set, rules, now)
	local move = set.moves[me.move]
	if me.doing ~= "wind_up" or move == nil or move.charge <= 0 or me.charge >= 1 or now - me.began ~= let_go(me) then
		return
	end
	if input.hold and input.hold[BUTTONS[me.button]] then
		me.charge = min(1, me.charge + 1 / ticks(rules, move.charge))
		me.began += 1
		me.ends += 1
	end
end

-- How many seconds the blow it winds up has been held for.
function Core.held(me, set)
	local move = set.moves[me.move]
	return if me.doing == "wind_up" and move then me.charge * move.charge else 0
end

-- Moves on to whatever comes after what it was doing, as many times as its
-- time has run out.
local function advance(me, set, rules, now, news)
	for _ = 1, 8 do
		local doing = me.doing
		if doing == "ready" or doing == "guard" or now < me.ends then
			return
		end
		local move = set.moves[me.move]
		if doing == "wind_up" and move then
			enter(me, "strike", me.ends, ticks(rules, move.hit / rules.pace))
			me.strikes, me.struck = 0, {}
			news[#news + 1] = { what = "strike", move = me.move, charge = me.charge }
		elseif doing == "strike" and move then
			local more = if me.landed == 2 then Core.BLOCK_MORE else 0
			enter(me, "recover", me.ends, ticks(rules, move.rest / rules.pace + more))
			me.struck = {}
		elseif doing == "recover" and move then
			me.chain = me.ends + ticks(rules, move.chain)
			enter(me, "ready", me.ends, 0)
			me.charge = 0
			return
		elseif doing == "dodge" then
			if opened(me, now) ~= PERFECT then
				me.open, me.open_until = DODGED, me.ends + ticks(rules, 0.35)
			end
			enter(me, "ready", me.ends, 0)
			me.speed = 0
			return
		elseif doing == "down" then
			me.open, me.open_until = RISING, me.ends + ticks(rules, 0.5)
			enter(me, "ready", me.ends, 0)
			me.speed = 0
			return
		elseif doing == "broken" then
			me.stamina = max(me.stamina, rules.stamina * 0.4)
			enter(me, "ready", me.ends, 0)
			me.speed = 0
			return
		else
			enter(me, "ready", me.ends, 0)
			me.speed = 0
			return
		end
	end
end

-- One tick of a fighter: moves `me` on and starts what was asked of it.
-- `input` holds the presses this tick (`light`, `heavy`, `special`,
-- `dodge`), `blocking` while block is held, `hold` with the attack buttons
-- held down, `running`, `air`, `way` ("forward", "back", "side" or nil),
-- `dodge_way` (the angle to dodge along) and `target`, what its target is
-- doing. Answers what happened, for the layer to act on and the looks to
-- show.
function Core.step(me, input, set, rules, now)
	local news = {}
	for code = 1, 4 do
		if input[BUTTONS[code]] then
			me.want, me.want_at = code, now
		end
	end
	if now < me.freeze then
		return news
	end

	-- What comes back with time.
	if me.combo > 0 and now - me.combo_at > COMBO_WAIT * rules.rate then
		me.combo = 0
	end
	if me.taken > 0 and me.doing ~= "hurt" and now - me.hurt_at > TAKEN_WAIT * rules.rate then
		me.taken = 0
	end
	if rules.balance > 0 and me.balance < rules.balance and now - me.hurt_at > BALANCE_WAIT * rules.rate then
		me.balance = rules.balance
	end

	hold_back(me, input, set, rules, now)
	advance(me, set, rules, now, news)

	local doing = me.doing
	if doing == "ready" and me.move ~= "" and now > me.chain then
		-- Nothing can follow its last move any more.
		me.move, me.struck = "", {}
		me.button, me.landed, me.strikes, me.charge = 0, 0, 0, 0
	end
	if me.open ~= 0 and now > me.open_until then
		me.open = 0
	end
	if rules.stamina > 0 and me.stamina < rules.stamina and now - me.spent_at >= STAMINA_WAIT * rules.rate then
		if doing == "ready" or doing == "guard" then
			local share = if doing == "guard" then 0.35 else 1
			me.stamina = min(rules.stamina, me.stamina + rules.stamina_back * share / rules.rate)
		end
	end

	-- What was asked, while it is still remembered.
	local move = set.moves[me.move]
	local shut = doing == "guard" and now < me.chain
	local free = doing == "ready"
	local after = doing == "recover"
	local early = doing == "wind_up" and move ~= nil and move.cancel == true
	local rolling = doing == "dodge" and now >= me.began + floor((me.ends - me.began) * 0.55)
	local asked = me.want ~= 0 and now - me.want_at <= rules.buffer * rules.rate
	if me.want ~= 0 and not asked then
		me.want = 0
	end
	if asked and me.want == CODES.dodge then
		if (free or after or early or doing == "guard") and not shut and DODGES[rules.dodges] and able(me, rules) then
			me.want, me.chain, me.charge = 0, 0, 0
			me.move = ""
			me.open = 0
			enter(me, "dodge", now, ticks(rules, DODGES[rules.dodges]))
			me.angle = input.dodge_way or me.angle
			spend(me, rules, rules.dodge_cost, now)
			news[#news + 1] = { what = "dodge" }
		end
	elseif asked and me.want <= 3 then
		if (free or after or rolling or doing == "guard") and not shut and able(me, rules) then
			local button = me.want
			local name = Core.next_move(me, input, set, now, BUTTONS[button])
			if name and set.moves[name] then
				if doing == "guard" then
					me.guard_at = now
				end
				throw(me, name, button, set, rules, now, news)
			end
		end
	end

	-- A block: up while it is held, whenever it isn't doing something else.
	doing = me.doing
	if doing == "guard" then
		if not input.blocking and not shut and now >= me.began + ticks(rules, 0.1) then
			enter(me, "ready", now, 0)
			me.guard_at = now
		end
	elseif input.blocking and (doing == "ready" or doing == "recover" or (early and doing == "wind_up")) then
		-- Tapping block over and over doesn't keep parrying.
		local quick = now - me.guard_at < PARRY_WAIT * rules.rate and me.guard_at > 0
		enter(me, "guard", now, if quick then 0 else ticks(rules, rules.parry))
		me.move, me.chain, me.charge, me.speed = "", 0, 0, 0
		if me.open ~= PARRIED then
			me.open = 0
		end
		news[#news + 1] = { what = "guard" }
	end
	return news
end

-- Whether a blow of the move it is making can land now, and which one of
-- its hits it is. A move with several hits forgets whom it hit between
-- them.
function Core.striking(me, set, now)
	if me.doing ~= "strike" or now < me.freeze then
		return nil
	end
	local move = set.moves[me.move]
	if move == nil then
		return nil
	end
	if move.hits > 1 then
		local each = max(1, (me.ends - me.began) / move.hits)
		local at = min(move.hits - 1, floor((now - me.began) / each))
		if at ~= me.strikes then
			me.strikes, me.struck = at, {}
		end
	end
	return move
end

-- How fast it goes along `me.angle` now, in metres a second for a person's
-- size: a move's step, a dodge, or being thrown back. Nil when nothing
-- moves it, so it walks as it likes. `gap` is how far short of its target
-- the blow would fall, when it has one: it steps just far enough to land,
-- up to `snap` further than the move's own step, and never past it.
function Core.speed(me, set, rules, now, gap)
	if now < me.freeze then
		return 0
	end
	local doing = me.doing
	local rate = rules.rate
	if doing == "wind_up" or doing == "strike" or doing == "recover" then
		local move = set.moves[me.move]
		if move == nil then
			return nil
		end
		if doing == "recover" or doing == "wind_up" and me.charge > 0 and now - me.began <= let_go(me) then
			return 0
		end
		-- The step goes through the second half of the wind-up and the
		-- first part of the blow.
		local wind = ticks(rules, move.wind / rules.pace)
		local hit = ticks(rules, move.hit / rules.pace)
		local from = floor(wind / 2)
		local long = (wind - from) + max(1, floor(hit * 0.6))
		local at = if doing == "wind_up" then now - me.began - from else (wind - from) + now - me.began
		if at < 0 or at >= long then
			return 0
		end
		if gap and move.step >= 0 then
			return min(move.step + rules.snap, max(0, gap) * long / (long - at)) * rate / long
		end
		return move.step * rate / long
	elseif doing == "dodge" then
		local long = max(1, me.ends - me.began)
		local at = (now - me.began + 0.5) / long
		return rules.dodge_distance * rate / long * max(0, 1.7 - 1.4 * at)
	elseif doing == "hurt" or doing == "down" or doing == "broken" then
		if me.speed == 0 then
			return 0
		end
		local long = 0.28 * rate
		return me.speed * max(0, 1 - (now - me.began) / long)
	end
	return nil
end

-- WHAT A BLOW MEETS ----------------------------------------------------

-- Whether a blow reaches something. `ahead` and `aside` are how far it is
-- from the fighter along the way the blow goes and across it, `wide` is
-- half its width, and `scale` turns the move's metres into the fighter's
-- size and reach.
function Core.touches(move, scale, ahead, aside, wide)
	local far = math.sqrt(ahead * ahead + aside * aside)
	local reach = move.reach * scale
	if far - wide > reach then
		return false
	end
	if move.arc >= 360 then
		return true
	end
	-- All but touching: anything not behind it.
	if far <= wide + 0.25 * scale then
		return ahead >= -0.5 * wide
	end
	local angle = abs(math.atan2(aside, ahead))
	local spread = math.asin(min(1, wide / far))
	return angle - spread <= math.rad(move.arc) / 2
end

-- How many things one blow meets in one tick. A swing into a crowd meets the
-- rest in the ticks after, while it hangs on the first, so it never asks more
-- of one tick than a game allows, online too.
function Core.meets(rate)
	return max(2, 180 // rate)
end

-- The share of its stun the nth hit in a row still has.
function Core.less(taken)
	return max(0.3, 1 - 0.15 * max(0, taken - 3))
end

-- The points a blow is worth before whatever it meets has its say.
function Core.points(move, rules, charge)
	return move.damage * rules.power * (1 + min(1, max(0, charge or 0)))
end

-- Whether nothing can touch it now, in the first part of a dodge.
function Core.dodging(me, rules, now)
	return me.doing == "dodge" and now >= me.began and now < me.began + ticks(rules, rules.dodge_safe)
end

-- What a blow does to a fighter, whose own move set is `set`. `hit` holds
-- the `move`, its `charge`, the `points` it is worth, `from` (the angle
-- between the way this fighter faces and the way to whoever hit it, 0 to
-- pi), `way` (the angle it would be thrown along) and `knock` (how much of
-- the move's push and lift it has, 1 unless said). Changes `him`, and
-- answers:
--   how     "hit", "blocked", "parried", "dodged", "broken" or "missed"
--   points  what is left to take from its health
--   push    how fast it is thrown back; lift, how fast up
--   heavy   true when it staggers
function Core.take(him, set, rules, hit, now)
	local move = hit.move
	local doing = him.doing
	if Core.dodging(him, rules, now) then
		-- Dodged at the last moment: a chance to hit back hard.
		if now - him.began <= ticks(rules, 0.16) and him.open ~= PERFECT then
			him.open, him.open_until = PERFECT, now + ticks(rules, 1.1)
			return { how = "dodged", points = 0, push = 0, lift = 0, perfect = true }
		end
		return { how = "dodged", points = 0, push = 0, lift = 0 }
	end
	if opened(him, now) == RISING or (doing == "down" and not move.floor) then
		return { how = "missed", points = 0, push = 0, lift = 0 }
	end

	local freeze = floor(move.stop * rules.hit_stop * rules.rate + 0.5)
	local function hold(n)
		if n > 0 then
			him.freeze = now + n
			him.began += n
			him.ends += n
		end
	end

	local knock = hit.knock or 1
	local points, push, lift = hit.points, move.push * knock, move.lift * knock
	local how = "hit"
	if doing == "guard" and hit.from <= GUARD_ARC / 2 and not move.unblockable then
		if now < him.ends then
			-- Parried: whoever swung is left open.
			him.open, him.open_until = PARRIED, now + ticks(rules, 1)
			him.guard_at = 0
			if rules.stamina > 0 then
				him.stamina = min(rules.stamina, him.stamina + rules.stamina * 0.1)
			end
			enter(him, "ready", now, 0)
			him.move, him.chain = "", 0
			return { how = "parried", points = 0, push = 0, lift = 0 }
		end
		local full = move.charge > 0 and (hit.charge or 0) >= 0.98
		spend(him, rules, move.guard * (1 + (hit.charge or 0) * 0.5), now)
		if not (move.breaks or full) and (rules.stamina <= 0 or him.stamina > 0) then
			-- Behind its guard it can't act for a moment, so a quick string
			-- is safe to throw at a block and a slow blow is not.
			him.chain = now + freeze + ticks(rules, move.stun * BLOCK_STUN)
			him.guard_at = now
			local kept = max(0, 1 - rules.guards)
			return { how = "blocked", points = points * kept, push = push * 0.45 * rules.tough, lift = 0 }
		end
		-- The guard gives way.
		enter(him, "broken", now, ticks(rules, BROKEN))
		him.move, him.chain, him.want = "", 0, 0
		him.angle, him.speed = hit.way, push * rules.tough
		him.stamina = 0
		him.hurt_at = now
		him.taken += 1
		hold(freeze)
		return { how = "broken", points = points * max(0.5, 1 - rules.guards), push = push * rules.tough, lift = 0, heavy = true }
	end

	if doing == "broken" then
		points *= 1.5
	end
	him.hurt_at = now
	him.taken += 1

	-- Armour: a move that shrugs a hit off still hurts.
	local own = set.moves[him.move]
	local armoured = (doing == "wind_up" or doing == "strike") and own ~= nil and own.armour == true
	if rules.balance > 0 then
		him.balance = max(0, him.balance - move.balance * (1 + (hit.charge or 0) * 0.5))
	end
	if (armoured or (rules.balance > 0 and him.balance > 0)) and doing ~= "broken" and doing ~= "hurt" then
		return { how = how, points = points, push = 0, lift = 0, heavy = false }
	end
	if rules.balance > 0 then
		him.balance = rules.balance
	end

	-- It staggers. After three in a row each holds it less, so nobody is
	-- held for ever.
	local stun = move.stun * (1 + (hit.charge or 0) * 0.4) * rules.tough * Core.less(him.taken)
	him.angle, him.speed = hit.way, push * rules.tough
	him.want, him.chain, him.charge, him.open = 0, 0, 0, 0
	him.move, him.struck = "", {}
	if move.down and rules.tough > 0 then
		enter(him, "down", now, ticks(rules, GROUNDED))
	elseif stun > 0.02 then
		if lift > 0 then
			stun = max(stun, lift * 0.09)
		end
		enter(him, "hurt", now, ticks(rules, stun))
	end
	hold(freeze)
	return { how = how, points = points, push = push * rules.tough, lift = lift * rules.tough, heavy = true }
end

-- What landing a blow does to whoever threw it.
function Core.landed(me, set, rules, how, now)
	local move = set.moves[me.move]
	if move == nil then
		return
	end
	if how == "parried" then
		me.combo, me.landed, me.struck = 0, 0, {}
		me.want, me.chain, me.charge, me.speed = 0, 0, 0, 0
		me.move = ""
		enter(me, "broken", now, ticks(rules, STAGGERED))
		return
	end
	if how == "missed" or how == "dodged" then
		return
	end
	if how == "blocked" then
		if me.landed == 0 then
			me.landed = 2
		end
	else
		me.landed = 1
		me.combo += 1
		me.combo_at = now
	end
	local share = if how == "blocked" then 0.5 else 1
	local n = floor(move.stop * share * rules.hit_stop * rules.rate + 0.5)
	if n > 0 and now >= me.freeze then
		me.freeze = now + n
		me.began += n
		me.ends += n
	end
end

-- ROUTINES -------------------------------------------------------------

-- A routine is what a fighter does by itself, over and over: a partner to
-- practise on, a training dummy that blocks, a guard that swings when
-- someone comes near. `near 3, light, light, heavy, wait 1, guard 0.8`.
local STEPS = {
	light = "Presses light. A number after it holds the button for that many seconds.",
	heavy = "Presses heavy. A number after it holds the button for that many seconds.",
	special = "Presses special.",
	dodge = "Dodges: back, forward, left or right.",
	guard = "Blocks for this many seconds.",
	parry = "Waits up to this many seconds for a blow and parries it.",
	wait = "Does nothing for this many seconds.",
	near = "Waits until its target is this close, in metres.",
	come = "Walks up to its target until it is this close, in metres.",
	home = "Walks back to where it began, for up to this many seconds. It goes on to the next step when its target is in the way.",
	rise = "Gets back up this many seconds after its health runs out, with all of it back.",
}
local STEP_ORDER = { "light", "heavy", "special", "dodge", "guard", "parry", "wait", "near", "come", "home", "rise" }
Core.STEPS, Core.STEP_ORDER = STEPS, STEP_ORDER
local STEP_NUMBER = { light = 0, heavy = 0, special = 0, guard = 1, parry = 3, wait = 1, near = 3, come = 1.5, home = 4, rise = 2 }
local WAYS = { back = true, forward = true, left = true, right = true }

-- A routine's steps, and what is wrong with it. `rise` is no step of its
-- own: it goes on the list as `steps.rise`.
function Core.routine(text)
	local steps, problems = {}, {}
	local listed = string.gsub(text or "", "[;\n]", ",")
	for _, part in ipairs(string.split(listed, ",")) do
		local words = {}
		for word in string.gmatch(string.lower(part), "%S+") do
			words[#words + 1] = word
		end
		local what = words[1]
		if what == nil then
			-- An empty place between commas is nothing.
		elseif STEPS[what] == nil then
			problems[#problems + 1] = '"' .. what .. '" is not a step of a routine.' .. nearest(what, STEPS)
		elseif #steps >= 64 then
			problems[#problems + 1] = "A routine holds up to 64 steps."
			break
		elseif what == "dodge" then
			local way = words[2] or "back"
			if not WAYS[way] then
				problems[#problems + 1] = 'It dodges back, forward, left or right, not "' .. way .. '".'
				way = "back"
			end
			steps[#steps + 1] = { what = what, way = way }
		else
			local value = tonumber(words[2] or "")
			if words[2] and value == nil then
				problems[#problems + 1] = '"' .. what .. '" takes a number, not "' .. words[2] .. '".'
			end
			value = min(60, max(0, value or STEP_NUMBER[what]))
			if what == "rise" then
				steps.rise = value
			else
				steps[#steps + 1] = { what = what, value = value }
			end
		end
	end
	return steps, problems
end

-- What a routine presses this tick. `at` is the step it is on and `since`
-- the tick that step began. `sees` says how far its target is, whether a
-- blow is about to land on it, how long it has held its own blow back and
-- how far it is from where it began, unless something is in the way.
-- Answers the input, then the new `at` and `since`.
function Core.play(steps, at, since, me, rules, sees, now)
	local input = { hold = {} }
	if #steps == 0 or now < me.freeze then
		return input, at, since
	end
	if at < 1 or at > #steps then
		at, since = 1, now
	end
	local step = steps[at]
	local gone = (now - since) / rules.rate
	local done = false
	local what = step.what
	if what == "light" or what == "heavy" or what == "special" then
		local code = CODES[what]
		input.hold[what] = true
		-- The blow it asked for, not the one before it.
		if me.button == code and me.doing == "strike" and me.began > since or me.doing == "hurt" or gone > 2.5 then
			done = true
		elseif me.button == code and me.doing == "wind_up" and step.value > 0 and (sees.held or 0) >= step.value then
			input.hold[what] = nil
		elseif me.doing == "ready" or me.doing == "recover" or me.doing == "guard" then
			input[what] = me.want ~= code
		end
		if step.value == 0 then
			input.hold[what] = nil
		end
	elseif what == "dodge" then
		input.dodge = me.doing ~= "dodge" and me.want ~= CODES.dodge
		input.way = step.way
		done = me.doing == "dodge" or gone > 1.5
	elseif what == "guard" then
		input.blocking = true
		done = gone >= step.value
	elseif what == "parry" then
		input.blocking = sees.threat == true
		done = gone >= step.value or opened(me, now) == PARRIED
	elseif what == "wait" then
		done = gone >= step.value
	elseif what == "near" or what == "come" then
		done = sees.far ~= nil and sees.far <= step.value
		input.come = if what == "come" and not done then step.value else nil
	elseif what == "home" then
		done = sees.home == nil or sees.home <= 0.4 or gone >= step.value
		input.home = not done
	end
	if done then
		at = if at >= #steps then 1 else at + 1
		since = now
	end
	return input, at, since
end

return Core
