-- Behaviour trees for any game: the one-line tree words, the reader that
-- turns a tree's line into nodes, and the runner the `ai` behaviour thinks
-- with. The Studio tools read trees with the same file, so a tree the
-- popup says is fine is the tree the game plays.
--
-- The words follow the behaviour-tree designs of Beehave and LimboAI (both
-- MIT; see NOTICE-cashel.behaviour-trees.txt): composites, decorators,
-- conditions and actions, with their names accepted as other names. No
-- code is taken from either: this is Cashel's own, written for the
-- engine's script rules (no state of its own between ticks, the same
-- answer on every machine).
--
-- A tree is one line: a word, its arguments, then its children in
-- brackets, split by commas (or an outline of the same, one word a line,
-- which `outline_line` reads as its one line).
--
--   first(all(sees player, attack), all(heard, go_to heard), patrol 6)
--
-- A node answers success, failure or running. `first` tries its children
-- in turn until one doesn't fail; `all` runs them in turn while they
-- succeed. Both look again from the first child every think, so the
-- enemy drops what it was doing the moment a better branch applies.

local Trees = {}

local S, F, R = 1, 2, 3

-- How the object moves, the first part of `bt.how`.
local STILL, TO_GOAL, CHASE, FROM_GOAL, FROM_TARGET = 0, 1, 2, 3, 4
-- How it is moved, the second part of `bt.how`; 8 more when it turns to
-- face its way.
local SIDE_ON, GROUND, TOP_DOWN, FLYING, ORDERS = 1, 2, 3, 4, 5
local MODES = { side_on = SIDE_ON, ground = GROUND, top_down = TOP_DOWN, flying = FLYING, orders = ORDERS }

-- Every word, with what it takes and what it does. `kind` is `branch`
-- (any number of children), `wrap` (one child), `check` (a condition) or
-- `act` (an action); `takes` lists its arguments in order, each `{name,
-- type, default}`, where a default of nil means one of the behaviour's
-- settings fills it.
local WORDS = {
	first = { kind = "branch", takes = {}, does = "Tries its children in turn and answers with the first that doesn't fail. Looks again from the first every think." },
	all = { kind = "branch", takes = {}, does = "Runs its children in turn while they succeed. Looks again from the first every think." },
	steps = { kind = "branch", takes = {}, does = "Runs its children in turn while they succeed, carrying on from where it was while one runs." },
	one_of = { kind = "branch", takes = {}, does = "Picks one child at random each time it starts, and answers with it." },
	parallel = { kind = "branch", takes = {}, does = "Runs every child each think and answers with the first child's answer." },

	["not"] = { kind = "wrap", takes = {}, does = "Turns its child's success into failure and failure into success." },
	always = { kind = "wrap", takes = {}, does = "Succeeds whenever its child finishes, whatever it answered." },
	never = { kind = "wrap", takes = {}, does = "Fails whenever its child finishes, whatever it answered." },
	cooldown = { kind = "wrap", takes = { { "seconds", "num", 2 } }, does = "After its child finishes, fails for this many seconds before running it again." },
	delay = { kind = "wrap", takes = { { "seconds", "num", 1 } }, does = "Waits this many seconds, then runs its child." },
	["repeat"] = { kind = "wrap", takes = { { "times", "num", 0 } }, does = "Runs its child this many times in a row (0: for ever), failing if it fails." },
	until_fail = { kind = "wrap", takes = {}, does = "Runs its child again and again until it fails, then succeeds." },
	until_success = { kind = "wrap", takes = {}, does = "Runs its child again and again until it succeeds." },
	limit = { kind = "wrap", takes = { { "times", "num", 1 } }, does = "Lets its child run at most this many times in the whole game, then fails." },
	time_limit = { kind = "wrap", takes = { { "seconds", "num", 5 } }, does = "Fails if its child is still running after this many seconds." },

	sees = { kind = "check", takes = { { "who", "who", "player" }, { "range", "num", nil } }, does = "Succeeds when it can see who it looks for (in 3D, nothing solid in the way; a flat game sees through walls) within range, and makes them its target." },
	near = { kind = "check", takes = { { "who", "who", "player" }, { "range", "num", nil } }, does = "Succeeds when who it looks for is within range, seen or not, and makes them its target." },
	remembers = { kind = "check", takes = { { "seconds", "num", nil } }, does = "Succeeds when it saw its target within this many seconds." },
	heard = { kind = "check", takes = { { "seconds", "num", nil } }, does = "Succeeds when it heard a noise or was hit within this many seconds." },
	hurt = { kind = "check", takes = { { "share", "num", 0.5 } }, does = "Succeeds when its health is below this share of its most (0.5 is half)." },
	chance = { kind = "check", takes = { { "share", "num", 0.5 } }, does = "Succeeds this share of the times it is asked (0.25 is one time in four)." },
	has_target = { kind = "check", takes = {}, does = "Succeeds when it has a target still in play." },
	is = { kind = "check", takes = { { "key", "word", false }, { "value", "value", false } }, does = "Succeeds when its own note `key` holds `value` (set with `set`)." },
	check = { kind = "check", takes = { { "field", "word", false }, { "op", "op", false }, { "value", "value", false } }, does = "Compares one of its own shared values, such as `check health.points < 2`." },

	chase = { kind = "act", takes = { { "who", "who", "target" } }, does = "Runs after its target (or the nearest who it names within sight) until in reach." },
	go_to = { kind = "act", takes = { { "place", "place", "home" } }, does = "Goes to its target, where it last saw them (`seen`), last heard something (`heard`) or its starting place (`home`)." },
	patrol = { kind = "act", takes = { { "distance", "num", 6 } }, does = "Walks round its starting place, this far each way, for ever." },
	wander = { kind = "act", takes = { { "radius", "num", 6 } }, does = "Wanders to random places this near its starting place, for ever." },
	flee = { kind = "act", takes = { { "who", "who", "target" }, { "distance", "num", 10 } }, does = "Runs from who it names until this far away." },
	keep_away = { kind = "act", takes = { { "nearest", "num", 4 }, { "furthest", "num", 9 } }, does = "Keeps its target between these distances: backs off when closer, closes in when further." },
	attack = { kind = "act", takes = { { "reach", "num", nil } }, does = "Closes in on its target and hits it within reach, every `attack_every` seconds, taking `damage` from its health." },
	shoot = { kind = "act", takes = { { "every", "num", nil } }, does = "Fires a copy of its `shot` object at its target, at most every this many seconds." },
	face = { kind = "act", takes = {}, does = "Turns to look at its target." },
	wait = { kind = "act", takes = { { "seconds", "num", 1 } }, does = "Stands still for this many seconds, then succeeds." },
	hold = { kind = "act", takes = {}, does = "Stands still for as long as it is asked to." },
	alert = { kind = "act", takes = { { "range", "num", nil } }, does = "Tells every other tree-run object within range where its target is." },
	forget = { kind = "act", takes = {}, does = "Forgets its target and what it saw and heard." },
	animate = { kind = "act", takes = { { "name", "word", false } }, does = "Plays one of its object's named animations." },
	react = { kind = "act", takes = { { "word", "word", false } }, does = "Plays a body word on a character, such as `flinch`, `taunt` or `cheer`, towards its target." },
	emit = { kind = "act", takes = { { "name", "word", false } }, does = "Raises a game-wide event the game's rules and other objects hear." },
	["do"] = { kind = "act", takes = { { "name", "word", false } }, does = "Raises `bt_<name>` on its own object, so the object's own script can carry out an action of the game's own." },
	set = { kind = "act", takes = { { "key", "word", false }, { "value", "value", false } }, does = "Keeps a note under `key` for `is` to check later." },
}
Trees.WORDS = WORDS

-- Other names for words, from the behaviour-tree tools people know.
local ALIASES = {
	selector = "first", fallback = "first", select = "first", priority = "first",
	sequence = "all", sequence_reactive = "all",
	sequence_star = "steps", sequence_memory = "steps",
	random = "one_of", random_selector = "one_of",
	simple_parallel = "parallel",
	invert = "not", inverter = "not",
	succeed = "always", succeeder = "always", always_succeed = "always",
	fail = "never", failer = "never", always_fail = "never",
	delayer = "delay",
	repeater = "repeat",
	repeat_until_failure = "until_fail", repeat_until_success = "until_success",
	run_limit = "limit", limiter = "limit",
	time_limiter = "time_limit",
	probability = "chance",
	-- The engine's own fight trees' words.
	try = "always", hears = "heard",
	can_see = "sees", see = "sees",
	is_near = "near", within = "near",
	follow = "chase", pursue = "chase",
	move_to = "go_to", goto = "go_to", go = "go_to",
	run_away = "flee", evade = "flee",
	strafe = "keep_away", kite = "keep_away",
	hit = "attack", melee = "attack",
	fire = "shoot",
	look = "face",
	idle = "hold", stand = "hold",
	check_var = "is", set_var = "set",
}
Trees.ALIASES = ALIASES

-- The ready-made trees each `recipe` setting picks, one line each.
local RECIPES = {
	guard = "first(all(sees player, attack), all(remembers 4, go_to seen), all(heard 6, go_to heard), go_to home)",
	patroller = "first(all(sees player, attack), all(remembers 4, go_to seen), all(heard 6, go_to heard), patrol)",
	hunter = "first(all(sees player, always(cooldown 2(alert)), attack), all(remembers 6, go_to seen), all(heard 8, go_to heard), wander)",
	ranged = "first(all(sees player, parallel(keep_away 4 9, shoot)), all(remembers 4, go_to seen), patrol)",
	coward = "first(all(hurt 0.5, near player 14, flee player 12), all(sees player, attack), all(heard 5, go_to heard), wander)",
	critter = "first(all(sees player 7, flee player 12), wander 4)",
	turret = "first(all(sees player, face, shoot), hold)",
	swarm = "first(all(near player 25, attack), wander 8)",
	boss = "first(all(hurt 0.5, sees player, parallel(chase player, shoot 0.8)), all(sees player, steps(attack, attack, wait 0.6)), go_to home)",
	custom = "hold",
}
Trees.RECIPES = RECIPES
-- The recipes in the order the popup shows them.
Trees.RECIPE_ORDER = { "guard", "patroller", "hunter", "ranged", "coward", "critter", "turret", "swarm", "boss", "custom" }
Trees.RECIPE_ABOUT = {
	guard = "Stands at its post. Attacks a player it sees, searches where it lost them, checks noises, then goes back.",
	patroller = "Walks round its post. Attacks on sight, searches, checks noises, then carries on.",
	hunter = "Roams. Calls the others when it sees a player, then hunts them down.",
	ranged = "Keeps its distance and shoots its `shot` object at players it sees.",
	coward = "Fights, but runs once it is down to half its health.",
	critter = "Harmless: runs from players it sees.",
	turret = "Never moves: turns to a player it sees and shoots.",
	swarm = "Rushes any player nearby, seen or not, in a crowd.",
	boss = "Fights in two phases: hits in combos, then chases and shoots once hurt.",
	custom = "Runs the tree written in its `tree` setting.",
}

-- The longest tree, in characters; it is the `tree` setting's limit too.
Trees.MOST_CHARS = 1200
-- The most nodes one tree may have, and how deep it may nest.
Trees.MOST_NODES = 120
Trees.MOST_DEPTH = 16

---------------------------------------------------------------------------
-- What a tree keeps in mind
---------------------------------------------------------------------------

-- A tree's memory is a few numbered places on its object (the `bt.m1`
-- to `bt.m4` fields, two numbers each), handed out as the tree is read:
-- each word that remembers between thinks takes its own, and every note
-- key `set` and `is` name shares one. A behaviour's shared state holds
-- only numbers, so a note keeps which of the values the tree names for
-- its key it holds, not the value's words.
Trees.MOST_MEMORY = 8
local MEMORY_WORDS = "Each steps, one_of, cooldown, delay, repeat, limit, time_limit and wait keeps one thing, a wander two, and each key that set and is name one."
-- The words that remember, and whether what they remember lasts while
-- the tree runs other branches (a cooldown's end, a limit's count, a
-- note) or only while the word is visited every think.
local REMEMBERS = {
	steps = false, one_of = false, delay = false, ["repeat"] = false,
	time_limit = false, wait = false, cooldown = true, limit = true,
}

-- Hands out the tree's memory places, on `root.lasting` (which last) and
-- each node's `slot` (a wander's pause takes `slot2`, a note's `code` is
-- its value's number), and says how many it took.
local function keep_in_mind(root)
	local lasting = {}
	local notes = {}
	local n = 0
	local function take(lasts)
		n += 1
		lasting[n] = lasts
		return n
	end
	local function walk(nd)
		local word = nd.word
		if REMEMBERS[word] ~= nil then
			nd.slot = take(REMEMBERS[word])
		elseif word == "wander" then
			nd.slot = take(false)
			nd.slot2 = take(false)
		elseif word == "set" or word == "is" then
			local key = tostring(nd.args.key)
			local note = notes[key]
			if not note then
				note = { slot = take(true), codes = {}, count = 0 }
				notes[key] = note
			end
			local value = tostring(nd.args.value)
			if not note.codes[value] then
				note.count += 1
				note.codes[value] = note.count
			end
			nd.slot = note.slot
			nd.code = note.codes[value]
		end
		for _, kid in ipairs(nd.kids) do
			walk(kid)
		end
	end
	walk(root)
	root.lasting = lasting
	root.held = n
	return n
end

---------------------------------------------------------------------------
-- Reading a tree
---------------------------------------------------------------------------

local function finite(value)
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function tokens(text)
	local out = {}
	local i, n = 1, #text
	while i <= n do
		local c = string.sub(text, i, i)
		if c == " " or c == "\t" then
			i += 1
		elseif c == "(" or c == ")" or c == "," then
			table.insert(out, { t = c, at = i })
			i += 1
		elseif c == "<" or c == ">" or c == "=" or c == "!" then
			local two = string.sub(text, i, i + 1)
			if two == "<=" or two == ">=" or two == "!=" or two == "==" then
				table.insert(out, { t = "op", v = two, at = i })
				i += 2
			else
				if c == "!" then
					return nil, `"!" at character {i} needs "=" after it ("!=")`
				end
				table.insert(out, { t = "op", v = c, at = i })
				i += 1
			end
		else
			local s, e = string.find(text, "^[%w_%.@%-]+", i)
			if not s then
				-- Do not put one byte of a multibyte character in a diagnostic.
				return nil, `Unexpected symbol at character {i}. Use words, numbers, brackets and commas.`
			end
			local w = string.sub(text, s, e)
			local number = tonumber(w)
			if finite(number) then
				table.insert(out, { t = "num", v = number, at = i })
			elseif number ~= nil then
				return nil, `The number at character {i} must be finite.`
			else
				-- Words are read in any case; `raw` keeps it for an animation's name.
				table.insert(out, { t = "word", v = string.lower(w), raw = w, at = i })
			end
			i = e + 1
		end
	end
	return out
end

local PLACES = { target = true, seen = true, heard = true, home = true }

-- The words that raise an event, with the longest name each may give: a
-- game event's name is at most 32 letters, digits and _, and `do` puts
-- `bt_` before its own.
local EVENT_WORDS = { emit = 32, ["do"] = 29 }

-- Whether one argument fits a type.
local function fits(arg, kind)
	if kind == "num" then
		return arg.t == "num"
	elseif kind == "who" then
		return arg.t == "word"
	elseif kind == "place" then
		return arg.t == "word" and PLACES[arg.v] == true
	elseif kind == "word" then
		return arg.t == "word"
	elseif kind == "op" then
		return arg.t == "op"
	end
	return arg.t == "word" or arg.t == "num"
end

local TYPE_WORDS = {
	num = "a number",
	who = "who to look for (`player`, an object's kind or `@component`)",
	place = "`target`, `seen`, `heard` or `home`",
	word = "a word",
	op = "a comparison (<, <=, >, >=, =, !=)",
	value = "a word or a number",
}

-- The closest word to a misspelt one, for a hint.
local function closest(word)
	local best, score = nil, 3
	for name in WORDS do
		-- A cheap likeness: shared leading letters and length.
		local same = 0
		for i = 1, math.min(#name, #word) do
			if string.sub(name, i, i) == string.sub(word, i, i) then
				same += 1
			else
				break
			end
		end
		local off = math.abs(#name - #word) + (math.min(#name, #word) - same)
		if off < score or (off == score and best ~= nil and name < best) then
			best, score = name, off
		end
	end
	return best
end

-- Reads a tree's line into nodes: the root node and a list of problems
-- (empty when it reads cleanly). Each node is `{word, said, args, kids,
-- id, at}`, ids counted from 1 in reading order, and `args` holds each
-- argument by name with its default filled in where it has one.
-- Reads a tree written as an outline, one word a line and its children
-- indented under it, as the one line it stands for:
--
--   first
--     all
--       sees player
--       attack
--     patrol
--
-- is `first(all(sees player, attack), patrol)`. Answers the line, or nil
-- and what is wrong, and where each line starts in it.
local function outline_line(text)
	local rows = {}
	local n = 0
	for raw in string.gmatch(text .. "\n", "([^\n]*)\n") do
		n += 1
		local row = string.gsub(raw, "\r$", "")
		local lead, rest = string.match(row, "^([ \t]*)(.-)%s*$")
		if rest ~= "" then
			local _, tabs = string.gsub(lead, "\t", "")
			table.insert(rows, { line = n, indent = #lead + tabs, words = rest, kids = {} })
		end
	end
	if #rows == 0 then
		return nil, "The tree is empty: give it at least one word, such as `hold`."
	end
	local top = rows[1]
	local stack = { top }
	for i = 2, #rows do
		local row = rows[i]
		if row.indent <= top.indent then
			return nil, `Line {row.line} is as far left as the tree's first word: an outline has one word at the top, so put both under first or all.`
		end
		while #stack > 1 and row.indent <= stack[#stack].indent do
			local gone = table.remove(stack)
			if row.indent > stack[#stack].indent and row.indent < gone.indent then
				return nil, `Line {row.line} is indented less than line {gone.line} but more than line {stack[#stack].line}: line it up with one of them.`
			end
		end
		local parent = stack[#stack]
		local siblings = parent.kids
		if #siblings > 0 and siblings[1].indent ~= row.indent then
			return nil, `Line {row.line} is indented differently from line {siblings[1].line} above it: children of one word line up.`
		end
		if string.find(parent.words, "[(),]") then
			return nil, `Line {parent.line} already has its children in brackets, so line {row.line} can't go under it too.`
		end
		if #stack >= Trees.MOST_DEPTH then
			return nil, `The tree nests more than {Trees.MOST_DEPTH} deep on line {row.line}.`
		end
		table.insert(siblings, row)
		table.insert(stack, row)
	end
	local parts, starts, length = {}, {}, 0
	local function put(piece)
		table.insert(parts, piece)
		length += #piece
	end
	local function emit(row)
		table.insert(starts, { from = length + 1, line = row.line })
		put(row.words)
		if #row.kids > 0 then
			put("(")
			for k, kid in ipairs(row.kids) do
				if k > 1 then
					put(", ")
				end
				emit(kid)
			end
			put(")")
		end
	end
	emit(top)
	return table.concat(parts), nil, starts
end

-- A problem's "at character N" in an outline's line, said as its line.
local function on_lines(words, starts)
	return (string.gsub(words, "at character (%d+)", function(at)
		local n = tonumber(at)
		local line = starts[1].line
		for _, start in ipairs(starts) do
			if start.from <= n then
				line = start.line
			end
		end
		return `on line {line}`
	end))
end

function Trees.read(text)
	local problems = {}
	if type(text) ~= "string" or string.find(text, "%S") == nil then
		return nil, { "The tree is empty: give it at least one word, such as `hold`." }
	end
	if #text > Trees.MOST_CHARS then
		return nil, { `The tree is {#text} characters long; the most is {Trees.MOST_CHARS}.` }
	end
	-- An outline, one word a line with its children indented under it, is
	-- read as the one line it stands for, and its problems name its lines.
	local lines
	if string.find(text, "[\n\r]") then
		local line, why
		line, why, lines = outline_line(text)
		if not line then
			return nil, { why }
		end
		text = line
	end
	local toks, why = tokens(text)
	if not toks then
		return nil, { lines and on_lines(why, lines) or why }
	end
	local count = { n = 0 }

	local function node(pos, depth)
		local tk = toks[pos]
		if not tk then
			return nil, pos, "The tree ends where a word was due."
		end
		if tk.t ~= "word" then
			local shown = tk.v ~= nil and tostring(tk.v) or tk.t
			return nil, pos, `"{shown}" at character {tk.at} is where a word was due.`
		end
		if depth > Trees.MOST_DEPTH then
			return nil, pos, `The tree nests more than {Trees.MOST_DEPTH} deep at character {tk.at}.`
		end
		count.n += 1
		local word = ALIASES[tk.v] or tk.v
		local nd = { word = word, said = tk.v, args = {}, kids = {}, id = count.n, at = tk.at }
		pos += 1
		local given = {}
		while toks[pos] and (toks[pos].t == "word" or toks[pos].t == "num" or toks[pos].t == "op") do
			table.insert(given, toks[pos])
			pos += 1
		end
		local spec = WORDS[word]
		if not spec then
			local near = closest(word)
			local hint = near and ` Did you mean \`{near}\`?` or ""
			table.insert(problems, `\`{tk.v}\` at character {tk.at} isn't a tree word.{hint}`)
		else
			local next_arg = 1
			for _, take in ipairs(spec.takes) do
				local name, kind, default = take[1], take[2], take[3]
				local arg = given[next_arg]
				if arg and fits(arg, kind) then
					if kind == "num" and arg.v < 0 then
						-- Every number a word takes is a time, a range, a count or a share.
						table.insert(problems, `\`{tk.v}\` at character {tk.at} takes {arg.v} for its {name}; it can't be below 0.`)
					elseif name == "share" and arg.v > 1 then
						table.insert(problems, `{tk.v} at character {tk.at} needs a share from 0 to 1, such as 0.25.`)
					elseif name == "times" and arg.v % 1 ~= 0 then
						table.insert(problems, `{tk.v} at character {tk.at} needs a whole number of times.`)
					elseif kind == "who" and string.sub(arg.v, 1, 1) == "@" and not string.match(arg.v, "^@[%w_]+$") then
						table.insert(problems, `{tk.v} at character {tk.at} needs a component name after @, such as @health.`)
					elseif EVENT_WORDS[word] and not string.match(arg.v, "^[a-z0-9_]+$") then
						table.insert(problems, `\`{tk.v}\` at character {tk.at} names an event "{arg.v}": use letters, digits and _ only.`)
					elseif EVENT_WORDS[word] and #arg.v > EVENT_WORDS[word] then
						table.insert(problems, `\`{tk.v}\` at character {tk.at} names an event of {#arg.v} letters; the most is {EVENT_WORDS[word]}.`)
					end
					nd.args[name] = (word == "animate" and arg.raw) or arg.v
					next_arg += 1
				elseif default == false then
					table.insert(problems, `\`{tk.v}\` at character {tk.at} needs {TYPE_WORDS[kind]} for its {name}.`)
				else
					nd.args[name] = default
				end
			end
			if word == "keep_away" and nd.args.nearest > nd.args.furthest then
				table.insert(problems, `{tk.v} at character {tk.at} needs its nearest distance first, then an equal or greater distance.`)
			end
			if next_arg <= #given then
				local extra = given[next_arg]
				table.insert(problems, `\`{tk.v}\` at character {tk.at} doesn't take "{tostring(extra.v)}".`)
			end
		end
		if toks[pos] and toks[pos].t == "(" then
			pos += 1
			while true do
				local kid, at, err = node(pos, depth + 1)
				if not kid then
					return nil, at, err
				end
				table.insert(nd.kids, kid)
				pos = at
				local t = toks[pos]
				if t and t.t == "," then
					pos += 1
				elseif t and t.t == ")" then
					pos += 1
					break
				elseif t then
					return nil, pos, `"{tostring(t.v or t.t)}" at character {t.at}: a "," or ")" was due.`
				else
					return nil, pos, `\`{tk.v}\` at character {tk.at} opens a bracket that never closes.`
				end
			end
		end
		if spec then
			local kids = #nd.kids
			if spec.kind == "branch" and kids == 0 then
				table.insert(problems, `\`{tk.v}\` at character {tk.at} needs children in brackets, such as {tk.v}(sees player, hold).`)
			elseif spec.kind == "wrap" and kids ~= 1 then
				table.insert(problems, `\`{tk.v}\` at character {tk.at} takes exactly one child in brackets; it has {kids}.`)
			elseif (spec.kind == "check" or spec.kind == "act") and kids > 0 then
				table.insert(problems, `\`{tk.v}\` at character {tk.at} is a {spec.kind == "check" and "condition" or "action"} and takes no children.`)
			end
		end
		return nd, pos
	end

	local root, at, err = node(1, 1)
	if not root then
		return nil, { lines and on_lines(err, lines) or err }
	end
	if toks[at] then
		local t = toks[at]
		table.insert(problems, `"{tostring(t.v or t.t)}" at character {t.at} comes after the tree has ended: wrap both in first(...) or all(...).`)
	end
	if count.n > Trees.MOST_NODES then
		table.insert(problems, `The tree has {count.n} nodes; the most is {Trees.MOST_NODES}.`)
	end
	if #problems > 0 then
		if lines then
			for i, words in problems do
				problems[i] = on_lines(words, lines)
			end
		end
		return nil, problems
	end
	local held = keep_in_mind(root)
	if held > Trees.MOST_MEMORY then
		return nil, { `The tree keeps {held} things in mind; the most is {Trees.MOST_MEMORY}. {MEMORY_WORDS}` }
	end
	return root, {}
end

-- A node's words as written back: its word (as the person wrote it, or
-- the plugin's own name for it when `own` is set) and arguments.
local function args_words(nd, own)
	local spec = WORDS[nd.word]
	local parts = { own and nd.word or nd.said }
	if spec then
		for _, take in ipairs(spec.takes) do
			local v = nd.args[take[1]]
			if v ~= nil then
				-- The tokenizer accepts negative exponents. A plus sign
				-- in a large positive exponent is unnecessary.
				local shown = tostring(v)
				if type(v) == "number" then
					shown = string.gsub(shown, "([eE])%+", "%1")
				end
				table.insert(parts, shown)
			end
		end
	end
	return table.concat(parts, " ")
end
Trees.args_words = args_words

-- The tree written back on one line, with every default spelt out.
function Trees.write(nd)
	local text = args_words(nd, true)
	if #nd.kids > 0 then
		local kids = {}
		for _, kid in ipairs(nd.kids) do
			table.insert(kids, Trees.write(kid))
		end
		text ..= "(" .. table.concat(kids, ", ") .. ")"
	end
	return text
end

local KIND_WORDS = { branch = "Branch", wrap = "Wrapper", check = "Condition", act = "Action" }
Trees.KIND_WORDS = KIND_WORDS

-- The tree as rows that fold, for the popup's tree list: each `{id,
-- label, description, children}`.
-- The popup's tree list folds at most this deep.
local MOST_DRAWN = 8

-- `words` cut to at most `most` bytes, whole characters only, ending in
-- "..." when cut.
local function clip(words, most)
	if #words <= most then
		return words
	end
	local cut = most - 3
	-- Back off to the start of a character: a byte 0x80-0xBF continues one.
	while cut > 0 do
		local next_byte = string.byte(words, cut + 1)
		if next_byte == nil or next_byte < 0x80 or next_byte >= 0xC0 then
			break
		end
		cut -= 1
	end
	return string.sub(words, 1, cut) .. "..."
end

-- Each row of the drawn tree carries its kind's icon, as the key above the
-- tree in the popup shows: branches, wrappers, conditions and actions.
local KIND_ICONS = { branch = "gitBranch", wrap = "layers", check = "eye", act = "bolt" }
Trees.KIND_ICONS = KIND_ICONS

function Trees.items(nd, depth)
	depth = depth or 1
	local spec = WORDS[nd.word]
	local item = {
		id = `n{nd.id}`,
		label = clip(args_words(nd), 200),
		description = clip(spec and `{KIND_WORDS[spec.kind]}: {spec.does}` or "", 300),
		icon = spec and KIND_ICONS[spec.kind] or nil,
	}
	if #nd.kids > 0 then
		if depth >= MOST_DRAWN then
			item.description = clip(`{item.description} ({#nd.kids} more inside: see the line below.)`, 300)
		else
			item.children = {}
			for _, kid in ipairs(nd.kids) do
				table.insert(item.children, Trees.items(kid, depth + 1))
			end
		end
	end
	return item
end

-- Counts a tree's nodes by kind: `{branch, wrap, check, act, all}`.
function Trees.counts(nd, into)
	into = into or { branch = 0, wrap = 0, check = 0, act = 0, all = 0 }
	local spec = WORDS[nd.word]
	if spec then
		into[spec.kind] += 1
	end
	into.all += 1
	for _, kid in ipairs(nd.kids) do
		Trees.counts(kid, into)
	end
	return into
end

-- The words as rows for a table: `{word, kind, takes, does}`, sorted.
function Trees.word_rows()
	local names = {}
	for name in WORDS do
		table.insert(names, name)
	end
	table.sort(names)
	local rows = {}
	for _, name in ipairs(names) do
		local spec = WORDS[name]
		local takes = {}
		for _, take in ipairs(spec.takes) do
			table.insert(takes, take[3] == false and take[1] or `[{take[1]}]`)
		end
		table.insert(rows, { word = name, kind = KIND_WORDS[spec.kind], takes = table.concat(takes, " "), does = spec.does })
	end
	return rows
end

-- The recipes read once as the script loads, so thinking with one costs
-- no reading. They are never changed after.
local READ = {}
for name, line in RECIPES do
	READ[name] = Trees.read(line)
end

---------------------------------------------------------------------------
-- Thinking
---------------------------------------------------------------------------

-- The tree's memory as it was at the last think: `[place] = number`,
-- an empty place being nil. Each number is kept one up, so 0 is empty.
local function read_memory(me)
	local memory = {}
	for i = 1, Trees.MOST_MEMORY // 2 do
		local a, b = game.get(me, `bt.m{i}`)
		if a and a > 0 then
			memory[i * 2 - 1] = a - 1
		end
		if b and b > 0 then
			memory[i * 2] = b - 1
		end
	end
	return memory
end

local function write_memory(me, memory)
	for i = 1, Trees.MOST_MEMORY // 2 do
		local a, b = memory[i * 2 - 1], memory[i * 2]
		game.set(me, `bt.m{i}`, a and a + 1 or 0, b and b + 1 or 0)
	end
end

-- The places it keeps (`seen`, `heard`, `home`, `goal`): x and y in the
-- place's own field, depth in a field it shares with another, since a
-- behaviour's shared state keeps 2D vectors.
local DEPTH = {
	seen = { "bt.depth_seen_heard", 1 }, heard = { "bt.depth_seen_heard", 2 },
	home = { "bt.depth_home_goal", 1 }, goal = { "bt.depth_home_goal", 2 },
}

local function place(me, name)
	local x, y = game.get(me, `bt.{name}`)
	local depth = DEPTH[name]
	local a, b = game.get(me, depth[1])
	return x or 0, y or 0, (depth[2] == 1 and a or b) or 0
end

local function set_place(me, name, x, y, z)
	game.set(me, `bt.{name}`, x, y)
	local depth = DEPTH[name]
	local a, b = game.get(me, depth[1])
	if depth[2] == 1 then
		game.set(me, depth[1], z, b or 0)
	else
		game.set(me, depth[1], a or 0, z)
	end
end

-- Where a noise or a hit was last heard, on the tick after this one.
local function heard_at(me, x, y, z, tick)
	set_place(me, "heard", x, y, z)
	local seen = game.get(me, "bt.when")
	game.set(me, "bt.when", seen or 0, tick + 1)
end

-- `bt.how` packs what the object does between thinks: its move (0 to
-- 4), its way of moving with 8 for turning to face its way (eight up),
-- 128 once its home is kept, and the action it is doing (256 up).
local function unpack_how(how)
	return how % 8, (how // 8) % 16, (how // 128) % 2, how // 256
end

local function pack_how(move, way, homed, doing)
	return move + way * 8 + homed * 128 + doing * 256
end

local function distance(ax, ay, az, bx, by, bz)
	local dx, dy, dz = bx - ax, by - ay, bz - az
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- The world's up: against gravity, or y with none.
local function up_axis()
	local gx, gy, gz = game.gravity()
	local length = math.sqrt(gx * gx + gy * gy + gz * gz)
	if length < 1e-6 then
		return 0, 1, 0, true
	end
	return -gx / length, -gy / length, -gz / length, false
end

-- How far from a place, along the ground where it walks.
local function ground_distance(cx, tx, ty, tz)
	local dx, dy, dz = tx - cx.x, ty - cx.y, tz - cx.z
	if cx.walks then
		local along = dx * cx.ux + dy * cx.uy + dz * cx.uz
		dx, dy, dz = dx - along * cx.ux, dy - along * cx.uy, dz - along * cx.uz
	end
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- The axes it patrols and wanders along, for its way of moving.
local function ground_axes(mode)
	if mode == SIDE_ON then
		return { { 1, 0, 0 } }
	elseif mode == TOP_DOWN then
		return { { 1, 0, 0 }, { 0, 1, 0 } }
	end
	return { { 1, 0, 0 }, { 0, 0, 1 } }
end

-- Whether an object is who a word names.
local function matches(cx, o, who)
	if o == cx.me or not game.exists(o) then
		return false
	end
	if who == "player" then
		return game.player(o) ~= nil
	elseif who == "target" then
		return o == cx.st.target
	elseif who == "any" then
		return true
	elseif string.sub(who, 1, 1) == "@" then
		local ok, has = pcall(game.has, o, string.sub(who, 2))
		return ok and has == true
	end
	return game.kind(o) == who
end

-- Whether nothing solid stands between it and an object.
local function visible(cx, o)
	local tx, ty, tz = game.position_xyz(o)
	-- A stage past its rays is one too busy to look: it sees nothing new.
	local ok, hit = pcall(game.cast_ray, cx.x, cx.y, cx.z, tx - cx.x, ty - cx.y, tz - cx.z, { cx.me })
	return ok and (hit == nil or hit == o)
end

-- The nearest object a word names, within range and, with `sight`, in
-- sight. Its own target comes first when it still fits.
local function find(cx, who, range, sight)
	local t = cx.st.target
	if t ~= 0 and game.exists(t) and (who == "target" or matches(cx, t, who)) then
		local tx, ty, tz = game.position_xyz(t)
		if distance(cx.x, cx.y, cx.z, tx, ty, tz) <= range and (not sight or visible(cx, t)) then
			return t
		end
	end
	if who == "target" then
		return nil
	end
	local component = nil
	if string.sub(who, 1, 1) == "@" then
		component = string.sub(who, 2)
	end
	local ok, list = pcall(game.nearby_xyz, cx.x, cx.y, cx.z, range, component)
	if not ok then
		return nil
	end
	local looked = 0
	for _, o in ipairs(list) do
		if o ~= t and matches(cx, o, who) then
			if not sight then
				return o
			end
			looked += 1
			if visible(cx, o) then
				return o
			end
			-- Each look is a ray: a crowd is looked through only so far.
			if looked >= 6 then
				return nil
			end
		end
	end
	return nil
end

local function aim(cx, t)
	cx.st.target = t
	return game.position_xyz(t)
end

local function move_to(cx, how, x, y, z, pace, stop)
	cx.st.move = how
	if x ~= nil then
		cx.st.gx, cx.st.gy, cx.st.gz = x, y or 0, z or 0
	end
	cx.st.pace = pace or 0
	cx.st.stop = stop or 0
end

local function target_of(cx)
	local t = cx.st.target
	if t ~= 0 and game.exists(t) then
		return t
	end
	cx.st.target = 0
	return nil
end

-- The health behaviour's fields, named through a table: a field named in
-- the script's own words must be one the game declares, and a game whose
-- enemies have no health still runs their trees.
local HEALTH = { points = "health.points", safe = "health.safe" }

-- Takes `damage` from a target's health, as the engine's own `health`
-- counts it: not while it is still safe from its last hit. It tells the
-- target who hurt it with `attacked`, so a tree that is hit turns on
-- whoever hit it, even from a shot.
local function hurt(t, damage, by)
	local ok, points = pcall(game.get, t, HEALTH.points)
	if ok and type(points) == "number" then
		local _, safe = pcall(game.get, t, HEALTH.safe)
		if type(safe) ~= "number" or safe <= 0 then
			-- Health counts whole points: a fraction of damage rounds to the nearest.
			local left = math.max(0, math.floor(points - damage + 0.5))
			pcall(game.set, t, HEALTH.points, left)
			local seconds = game.setting(t, "safe_time", "health")
			if type(seconds) == "number" and seconds > 0 then
				pcall(game.set, t, HEALTH.safe, game.ticks(seconds))
			end
		end
	end
	game.emit_with("attacked", by, t)
end
Trees.hurt = hurt

local RUN = {}

local function run(nd, cx)
	local answer = RUN[nd.word](nd, cx)
	local kind = WORDS[nd.word].kind
	if kind == "act" and answer ~= F then
		cx.doing = nd.id
	end
	return answer
end

RUN.first = function(nd, cx)
	for _, kid in ipairs(nd.kids) do
		local answer = run(kid, cx)
		if answer ~= F then
			return answer
		end
	end
	return F
end

RUN.all = function(nd, cx)
	for _, kid in ipairs(nd.kids) do
		local answer = run(kid, cx)
		if answer ~= S then
			return answer
		end
	end
	return S
end

RUN.steps = function(nd, cx)
	local key = nd.slot
	local at = cx.om[key] or 1
	-- What it kept may be from a tree written since: start again then.
	if at < 1 or at > #nd.kids or at ~= math.floor(at) then
		at = 1
	end
	while at <= #nd.kids do
		local answer = run(nd.kids[at], cx)
		if answer == R then
			cx.nm[key] = at
			return R
		elseif answer == F then
			return F
		end
		at += 1
	end
	return S
end

RUN.one_of = function(nd, cx)
	local key = nd.slot
	local pick = cx.om[key]
	if pick == nil or pick < 1 or pick > #nd.kids or pick ~= math.floor(pick) then
		pick = game.random(1, #nd.kids)
	end
	local answer = run(nd.kids[pick], cx)
	if answer == R then
		cx.nm[key] = pick
	end
	return answer
end

RUN.parallel = function(nd, cx)
	local first = F
	for i, kid in ipairs(nd.kids) do
		local answer = run(kid, cx)
		if i == 1 then
			first = answer
		end
	end
	return first
end

RUN["not"] = function(nd, cx)
	local answer = run(nd.kids[1], cx)
	if answer == S then
		return F
	elseif answer == F then
		return S
	end
	return R
end

RUN.always = function(nd, cx)
	local answer = run(nd.kids[1], cx)
	return answer == R and R or S
end

RUN.never = function(nd, cx)
	local answer = run(nd.kids[1], cx)
	return answer == R and R or F
end

RUN.cooldown = function(nd, cx)
	local key = nd.slot
	local until_tick = cx.om[key]
	if until_tick and cx.tick < until_tick then
		cx.nm[key] = until_tick
		return F
	end
	local answer = run(nd.kids[1], cx)
	if answer ~= R then
		cx.nm[key] = cx.tick + game.ticks(nd.args.seconds)
	end
	return answer
end

RUN.delay = function(nd, cx)
	local key = nd.slot
	local start = cx.om[key] or cx.tick
	cx.nm[key] = start
	if cx.tick - start < game.ticks(nd.args.seconds) then
		move_to(cx, STILL)
		return R
	end
	local answer = run(nd.kids[1], cx)
	if answer ~= R then
		cx.nm[key] = nil
	end
	return answer
end

RUN["repeat"] = function(nd, cx)
	local key = nd.slot
	local done = cx.om[key] or 0
	local answer = run(nd.kids[1], cx)
	if answer == F then
		return F
	elseif answer == S then
		done += 1
		if nd.args.times > 0 and done >= nd.args.times then
			return S
		end
	end
	cx.nm[key] = done
	return R
end

RUN.until_fail = function(nd, cx)
	local answer = run(nd.kids[1], cx)
	return answer == F and S or R
end

RUN.until_success = function(nd, cx)
	local answer = run(nd.kids[1], cx)
	return answer == S and S or R
end

RUN.limit = function(nd, cx)
	local key = nd.slot
	local runs = cx.om[key] or 0
	cx.nm[key] = runs
	if runs >= nd.args.times then
		return F
	end
	local answer = run(nd.kids[1], cx)
	if answer ~= R then
		cx.nm[key] = runs + 1
	end
	return answer
end

RUN.time_limit = function(nd, cx)
	local key = nd.slot
	local start = cx.om[key] or cx.tick
	if cx.tick - start > game.ticks(nd.args.seconds) then
		return F
	end
	local answer = run(nd.kids[1], cx)
	if answer == R then
		cx.nm[key] = start
	end
	return answer
end

RUN.sees = function(nd, cx)
	local found = find(cx, nd.args.who, nd.args.range or cx.set.sight, true)
	if not found then
		return F
	end
	-- Approaching or retreating from a target can happen without sight.
	-- Only an actual sighting updates the remembered position.
	cx.st.sx, cx.st.sy, cx.st.sz = aim(cx, found)
	cx.st.seen_at = cx.tick + 1
	return S
end

RUN.near = function(nd, cx)
	local found = find(cx, nd.args.who, nd.args.range or cx.set.reach, false)
	if not found then
		return F
	end
	cx.st.target = found
	return S
end

RUN.remembers = function(nd, cx)
	local seen = cx.st.seen_at
	return (seen > 0 and cx.tick + 1 - seen <= game.ticks(nd.args.seconds or cx.set.memory)) and S or F
end

RUN.heard = function(nd, cx)
	local heard = cx.st.heard_at
	return (heard > 0 and cx.tick + 1 - heard <= game.ticks(nd.args.seconds or cx.set.memory)) and S or F
end

RUN.hurt = function(nd, cx)
	local ok, points = pcall(game.get, cx.me, HEALTH.points)
	if not ok or type(points) ~= "number" then
		return F
	end
	local most = game.setting(cx.me, "most", "health")
	if type(most) ~= "number" or most <= 0 then
		return F
	end
	return points < most * nd.args.share and S or F
end

RUN.chance = function(nd, cx)
	return game.random() < nd.args.share and S or F
end

RUN.has_target = function(_, cx)
	return target_of(cx) and S or F
end

RUN.is = function(nd, cx)
	return cx.nm[nd.slot] == nd.code and S or F
end

RUN.check = function(nd, cx)
	local ok, value = pcall(game.get, cx.me, nd.args.field)
	if not ok or value == nil then
		return F
	end
	local want = nd.args.value
	local op = nd.args.op
	if type(value) == "boolean" then
		value = value and "true" or "false"
	end
	if op == "=" or op == "==" then
		return tostring(value) == tostring(want) and S or F
	elseif op == "!=" then
		return tostring(value) ~= tostring(want) and S or F
	end
	if type(value) ~= "number" or type(want) ~= "number" then
		return F
	end
	if op == "<" then
		return value < want and S or F
	elseif op == "<=" then
		return value <= want and S or F
	elseif op == ">" then
		return value > want and S or F
	end
	return value >= want and S or F
end

RUN.chase = function(nd, cx)
	local t = find(cx, nd.args.who, cx.set.sight * 2, false)
	if not t then
		return F
	end
	local x, y, z = aim(cx, t)
	local reach = cx.set.reach
	move_to(cx, CHASE, x, y, z, cx.set.run_speed, reach * 0.8)
	return ground_distance(cx, x, y, z) <= reach and S or R
end

RUN.go_to = function(nd, cx)
	local place = nd.args.place
	local x, y, z
	local pace = cx.set.speed
	if place == "target" then
		local t = target_of(cx)
		if not t then
			return F
		end
		x, y, z = aim(cx, t)
		pace = cx.set.run_speed
	elseif place == "seen" then
		if cx.st.seen_at == 0 then
			return F
		end
		x, y, z = cx.st.sx, cx.st.sy, cx.st.sz
		pace = cx.set.run_speed
	elseif place == "heard" then
		if cx.st.heard_at == 0 then
			return F
		end
		x, y, z = cx.st.hx, cx.st.hy, cx.st.hz
	else
		x, y, z = cx.st.ox, cx.st.oy, cx.st.oz
	end
	if ground_distance(cx, x, y, z) <= 0.5 then
		move_to(cx, STILL)
		return S
	end
	move_to(cx, TO_GOAL, x, y, z, pace)
	return R
end

local function leg_goal(cx, leg, d)
	local axes = ground_axes(cx.mode)
	local legs = #axes * 2
	local i = (leg % legs)
	local axis = axes[math.floor(i / 2) + 1]
	local sign = (i % 2 == 0) and 1 or -1
	return cx.st.ox + axis[1] * d * sign, cx.st.oy + axis[2] * d * sign, cx.st.oz + axis[3] * d * sign
end

RUN.patrol = function(nd, cx)
	local leg = cx.st.leg
	local x, y, z = leg_goal(cx, leg, nd.args.distance)
	if ground_distance(cx, x, y, z) <= 0.5 then
		leg += 1
		cx.st.leg = leg % 64
		x, y, z = leg_goal(cx, leg, nd.args.distance)
	end
	move_to(cx, TO_GOAL, x, y, z, cx.set.speed)
	return R
end

RUN.wander = function(nd, cx)
	local key = nd.slot
	local x, y, z = cx.st.gx, cx.st.gy, cx.st.gz
	local pause = cx.om[nd.slot2]
	if pause and cx.tick < pause then
		cx.nm[nd.slot2] = pause
		move_to(cx, STILL)
		return R
	end
	if not cx.om[key] or ground_distance(cx, x, y, z) <= 0.5 then
		if cx.om[key] then
			-- Arrived: stand a moment before the next place.
			cx.nm[nd.slot2] = cx.tick + game.ticks(0.5 + game.random() * 1.5)
			move_to(cx, STILL)
			return R
		end
		local r = nd.args.radius
		x, y, z = cx.st.ox, cx.st.oy, cx.st.oz
		for _, axis in ipairs(ground_axes(cx.mode)) do
			local off = (game.random() * 2 - 1) * r
			x += axis[1] * off
			y += axis[2] * off
			z += axis[3] * off
		end
	end
	cx.nm[key] = 1
	move_to(cx, TO_GOAL, x, y, z, cx.set.speed)
	return R
end

RUN.flee = function(nd, cx)
	local threat = find(cx, nd.args.who, cx.set.sight * 2, false)
	if not threat then
		return S
	end
	local x, y, z = aim(cx, threat)
	if ground_distance(cx, x, y, z) >= nd.args.distance then
		move_to(cx, STILL)
		return S
	end
	move_to(cx, FROM_TARGET, x, y, z, cx.set.run_speed)
	return R
end

RUN.keep_away = function(nd, cx)
	local t = target_of(cx)
	if not t then
		return F
	end
	local x, y, z = aim(cx, t)
	local d = ground_distance(cx, x, y, z)
	if d < nd.args.nearest then
		move_to(cx, FROM_TARGET, x, y, z, cx.set.run_speed)
		return R
	elseif d > nd.args.furthest then
		move_to(cx, CHASE, x, y, z, cx.set.speed, nd.args.furthest * 0.9)
		return R
	end
	move_to(cx, STILL)
	return S
end

RUN.attack = function(nd, cx)
	local t = target_of(cx)
	if not t then
		return F
	end
	local x, y, z = aim(cx, t)
	local reach = nd.args.reach or cx.set.reach
	move_to(cx, CHASE, x, y, z, cx.set.run_speed, reach * 0.8)
	if ground_distance(cx, x, y, z) > reach then
		return R
	end
	local next_hit = cx.st.next_hit
	if cx.tick < next_hit then
		return R
	end
	cx.st.next_hit = cx.tick + math.max(1, game.ticks(cx.set.attack_every))
	hurt(t, cx.set.damage, cx.me)
	pcall(game.react, cx.me, "taunt", t, 0.3)
	return S
end

-- The Tree shot's fields, named through a table: a game only declares
-- them once something carries the Tree shot, and a field named in the
-- code's own words must be declared for the script to load at all.
local SHOT = { aim = "shot.aim", aim_z = "shot.aim_z", by = "shot.by", born = "shot.born", damage = "shot.damage" }

RUN.shoot = function(nd, cx)
	local t = target_of(cx)
	local shot = cx.set.shot
	if not t or type(shot) ~= "string" or shot == "" then
		return F
	end
	local next_shot = cx.st.next_shot
	if cx.tick < next_shot then
		return R
	end
	local x, y, z = game.position_xyz(t)
	local dx, dy, dz = x - cx.x, y - cx.y, z - cx.z
	local d = math.sqrt(dx * dx + dy * dy + dz * dz)
	if d < 1e-4 then
		return F
	end
	dx, dy, dz = dx / d, dy / d, dz / d
	local speed = cx.set.shot_speed
	local ok = pcall(function()
		local copy = game.spawn_xyz(shot, cx.x + dx * 0.9, cx.y + dy * 0.9, cx.z + dz * 0.9)
		game.set_copy(copy, SHOT.aim, dx * speed, dy * speed)
		game.set_copy(copy, SHOT.aim_z, dz * speed)
		game.set_copy(copy, SHOT.by, cx.me)
		game.set_copy(copy, SHOT.born, cx.tick)
		game.set_copy(copy, SHOT.damage, cx.set.damage)
	end)
	if not ok then
		if cx.tick % (game.tick_rate() * 10) < cx.period then
			game.log(`{game.kind(cx.me) or "ai"}: can't fire {shot}: make it an object that carries the Shot behaviour.`)
		end
		return F
	end
	cx.st.next_shot = cx.tick + math.max(1, game.ticks(nd.args.every or cx.set.attack_every))
	return S
end

RUN.face = function(_, cx)
	local t = target_of(cx)
	if not t then
		return F
	end
	-- A character turns with its own look; anything else in a 3D game is
	-- turned about its up, the way it turns to face where it walks.
	if not pcall(game.look_at, cx.me, t, 1) and (cx.mode == GROUND or cx.mode == FLYING) then
		local tx, _, tz = game.position_xyz(t)
		local fx, fz = tx - cx.x, tz - cx.z
		if fx * fx + fz * fz > 1e-4 then
			local yaw = math.atan2(fx, fz)
			pcall(game.set_rotation, cx.me, 0, math.sin(yaw / 2), 0, math.cos(yaw / 2))
		end
	end
	return S
end

RUN.wait = function(nd, cx)
	local key = nd.slot
	local until_tick = cx.om[key] or (cx.tick + game.ticks(nd.args.seconds))
	move_to(cx, STILL)
	if cx.tick >= until_tick then
		return S
	end
	cx.nm[key] = until_tick
	return R
end

RUN.hold = function(_, cx)
	move_to(cx, STILL)
	return R
end

RUN.alert = function(nd, cx)
	local t = target_of(cx)
	local x, y, z = cx.x, cx.y, cx.z
	if t then
		x, y, z = game.position_xyz(t)
	end
	local ok, list = pcall(game.nearby_xyz, cx.x, cx.y, cx.z, nd.args.range or cx.set.hearing, "bt")
	if not ok then
		return F
	end
	for _, o in ipairs(list) do
		if o ~= cx.me then
			heard_at(o, x, y, z, cx.tick)
			if t and game.get(o, "bt.target") == 0 then
				game.set(o, "bt.target", t)
			end
		end
	end
	return S
end

RUN.forget = function(_, cx)
	cx.st.target = 0
	cx.st.seen_at = 0
	cx.st.heard_at = 0
	return S
end

RUN.animate = function(nd, cx)
	pcall(game.play_animation, cx.me, nd.args.name)
	return S
end

RUN.react = function(nd, cx)
	pcall(game.react, cx.me, nd.args.word, target_of(cx))
	return S
end

RUN.emit = function(nd, _)
	game.emit(nd.args.name)
	return S
end

RUN["do"] = function(nd, cx)
	game.emit(`bt_{nd.args.name}`, cx.me)
	return S
end

RUN.set = function(nd, cx)
	cx.nm[nd.slot] = nd.code
	return S
end

-- The behaviour's settings for one object.
local function settings_of(me)
	local function number(key, fallback)
		local v = game.setting(me, key)
		return type(v) == "number" and v or fallback
	end
	local function text(key, fallback)
		local v = game.setting(me, key)
		return type(v) == "string" and v or fallback
	end
	local faces = game.setting(me, "faces_way")
	return {
		recipe = text("recipe", "guard"),
		tree = text("tree", ""),
		moves = text("moves", "auto"),
		world = text("world", "auto"),
		faces = faces == true,
		think_hz = math.max(0.5, number("think_hz", 5)),
		speed = number("speed", 3),
		run_speed = number("run_speed", 5),
		sight = number("sight", 10),
		hearing = number("hearing", 15),
		reach = number("reach", 1.5),
		damage = number("damage", 1),
		attack_every = number("attack_every", 1),
		memory = number("memory", 5),
		shot = text("shot", ""),
		shot_speed = number("shot_speed", 12),
	}
end

-- How it moves, from its `moves` setting; `auto` reads the world: no
-- gravity flies (or moves freely in a flat top-down game), gravity walks
-- (along x in a flat side-on game).
local function mode_of(set, flat)
	local named = MODES[set.moves]
	if named then
		return named
	end
	local _, _, _, still = up_axis()
	if still then
		return flat and TOP_DOWN or FLYING
	end
	return flat and SIDE_ON or GROUND
end

-- The tree an object thinks with: its own `tree` when it reads cleanly,
-- else its recipe's. A script keeps nothing between calls, so a written
-- tree is read at each think; the recipes were read as the module loaded.
local function tree_of(me, set, tick, period)
	if set.tree ~= "" then
		local root, problems = Trees.read(set.tree)
		if root then
			return root
		end
		if tick % (game.tick_rate() * 10) < period then
			game.log(`{game.kind(me) or "ai"}: its tree doesn't read, so it uses its recipe: {problems[1]}`)
		end
	end
	return READ[set.recipe] or READ.guard
end

-- Gives an AI character the order its tree's move asks for, when it
-- differs from the last one given.
local function give_order(me, st, old)
	if st.move == old.move and st.target == old.target and distance(st.gx, st.gy, st.gz, old.gx, old.gy, old.gz) < 0.5 then
		return
	end
	if st.move == CHASE then
		pcall(game.order, me, "follow", st.target, st.stop)
	elseif st.move == FROM_TARGET then
		pcall(game.order, me, "flee", st.target)
	elseif st.move == TO_GOAL then
		pcall(game.order_place, me, "go_to", st.gx, st.gy, st.gz)
	elseif st.move == FROM_GOAL then
		pcall(game.order_place, me, "flee", st.gx, st.gy, st.gz)
	else
		pcall(game.order, me, "hold")
	end
end

-- One think: runs the tree once and keeps what it decided. It runs on
-- `think_hz` ticks a second, each object on its own ticks so a crowd's
-- thinking is spread out; between thinks the object keeps moving the
-- way it last decided ([`Trees.step`]).
function Trees.think(me, tick)
	-- Most ticks are not its own to think on, so it reads how often it
	-- thinks before the rest of its settings.
	local hz = game.setting(me, "think_hz")
	hz = math.max(0.5, type(hz) == "number" and hz or 5)
	local period = math.max(1, math.floor(game.tick_rate() / hz + 0.5))
	if (tick + me) % period ~= 0 then
		return false
	end
	local set = settings_of(me)
	local x, y, z = game.position_xyz(me)
	local root = tree_of(me, set, tick, period)
	local om = read_memory(me)
	local nm = {}
	for i, lasts in root.lasting do
		if lasts then
			nm[i] = om[i]
		end
	end
	local how = game.get(me, "bt.how")
	local old_move, _, homed = unpack_how(how)
	local ox, oy, oz = place(me, "home")
	if homed == 0 then
		ox, oy, oz = x, y, z
		set_place(me, "home", x, y, z)
	end
	-- A flat game is told by its `world`; left to guess, things that all
	-- stand at depth 0 are taken to be in one.
	local flat = set.world == "two_d" or (set.world ~= "three_d" and z == 0 and oz == 0)
	local ux, uy, uz, still = up_axis()
	local mode = mode_of(set, flat)
	local sx, sy, sz = place(me, "seen")
	local hx, hy, hz = place(me, "heard")
	local gx, gy, gz = place(me, "goal")
	local seen_at, heard_at_tick = game.get(me, "bt.when")
	local next_hit, next_shot = game.get(me, "bt.ready")
	local old = {
		move = old_move,
		target = game.get(me, "bt.target"),
		gx = gx, gy = gy, gz = gz,
	}
	local st = {
		target = old.target,
		sx = sx, sy = sy, sz = sz,
		seen_at = seen_at or 0,
		hx = hx, hy = hy, hz = hz,
		heard_at = heard_at_tick or 0,
		ox = ox, oy = oy, oz = oz,
		gx = gx, gy = gy, gz = gz,
		move = STILL,
		pace = 0,
		stop = 0,
		leg = game.get(me, "bt.leg"),
		next_hit = next_hit or 0,
		next_shot = next_shot or 0,
	}
	local cx = {
		me = me, tick = tick, period = period, set = set,
		x = x, y = y, z = z,
		ux = ux, uy = uy, uz = uz,
		walks = not still and (mode == SIDE_ON or mode == GROUND),
		mode = mode,
		st = st, om = om, nm = nm,
		doing = 0,
	}
	if st.target ~= 0 and not game.exists(st.target) then
		st.target = 0
	end
	run(root, cx)

	game.set(me, "bt.target", st.target)
	set_place(me, "seen", st.sx, st.sy, st.sz)
	game.set(me, "bt.when", st.seen_at, st.heard_at)
	set_place(me, "goal", st.gx, st.gy, st.gz)
	game.set(me, "bt.pace", st.pace, st.stop)
	game.set(me, "bt.leg", st.leg)
	game.set(me, "bt.ready", st.next_hit, st.next_shot)
	local way = mode + ((set.faces and mode ~= SIDE_ON and mode ~= TOP_DOWN) and 8 or 0)
	game.set(me, "bt.how", pack_how(st.move, way, 1, math.min(cx.doing, 1000)))
	write_memory(me, nm)
	if mode == ORDERS then
		give_order(me, st, old)
	elseif st.move == STILL and old.move ~= STILL then
		Trees.halt(me, ux, uy, uz, not still and (mode == SIDE_ON or mode == GROUND))
	end
	return true
end

-- Stops its own moving along the ground (or every way when it flies),
-- keeping a fall.
function Trees.halt(me, ux, uy, uz, walks)
	local vx, vy, vz = game.velocity_xyz(me)
	if walks then
		local along = vx * ux + vy * uy + vz * uz
		vx, vy, vz = along * ux, along * uy, along * uz
	else
		vx, vy, vz = 0, 0, 0
	end
	pcall(game.set_velocity_xyz, me, vx, vy, vz)
end

-- One tick's moving, the way the last think decided: towards its goal or
-- target, or away, at its pace, along the ground when it walks.
function Trees.step(me, dt)
	local how = game.get(me, "bt.how")
	local move, code = unpack_how(how)
	if move == STILL then
		return
	end
	local mode = code % 8
	if mode == ORDERS then
		return
	end
	local x, y, z = game.position_xyz(me)
	local tx, ty, tz
	if move == CHASE or move == FROM_TARGET then
		local t = game.get(me, "bt.target")
		if t == 0 or not game.exists(t) then
			game.set(me, "bt.how", how - move)
			local ux, uy, uz, still = up_axis()
			Trees.halt(me, ux, uy, uz, not still and (mode == SIDE_ON or mode == GROUND))
			return
		end
		tx, ty, tz = game.position_xyz(t)
	else
		tx, ty, tz = place(me, "goal")
	end
	local dx, dy, dz = tx - x, ty - y, tz - z
	local ux, uy, uz, still = up_axis()
	local walks = not still and (mode == SIDE_ON or mode == GROUND)
	if walks then
		local along = dx * ux + dy * uy + dz * uz
		dx, dy, dz = dx - along * ux, dy - along * uy, dz - along * uz
	end
	if mode == SIDE_ON then
		dz = 0
	end
	local d = math.sqrt(dx * dx + dy * dy + dz * dz)
	local pace, stop = game.get(me, "bt.pace")
	local wx, wy, wz = 0, 0, 0
	if move == FROM_TARGET or move == FROM_GOAL then
		if d > 1e-4 then
			wx, wy, wz = -dx / d * pace, -dy / d * pace, -dz / d * pace
		end
	elseif move == TO_GOAL and d <= 0.25 then
		game.set(me, "bt.how", how - move)
	elseif d > math.max(stop, 0.05) then
		-- Slows over the last stretch so it doesn't overshoot.
		local speed = math.min(pace, d / math.max(dt, 1e-3))
		wx, wy, wz = dx / d * speed, dy / d * speed, dz / d * speed
	end
	local vx, vy, vz = game.velocity_xyz(me)
	if walks then
		local along = vx * ux + vy * uy + vz * uz
		wx, wy, wz = wx + along * ux, wy + along * uy, wz + along * uz
	end
	if not pcall(game.set_velocity_xyz, me, wx, wy, wz) then
		-- No moving body: it steps itself.
		game.set_position_xyz(me, x + wx * dt, y + wy * dt, z + wz * dt)
	end
	if code >= 8 then
		local fx, fz = dx, dz
		if move == FROM_TARGET or move == FROM_GOAL then
			fx, fz = -fx, -fz
		end
		if fx * fx + fz * fz > 1e-4 then
			local yaw = math.atan2(fx, fz)
			game.set_rotation(me, 0, math.sin(yaw / 2), 0, math.cos(yaw / 2))
		end
	end
end

-- What it hears: a hit makes whoever landed it its target, an attack by
-- another tree the same, and a game-wide `noise` (with `{x, y, z}` as
-- its data, or from its source) within hearing is worth a look.
function Trees.hear(me, name, source)
	local tick = game.tick()
	if name == "hit" or name == "attacked" then
		local by = source
		if name == "hit" then
			by = game.event_hit()
		else
			local data = game.event_data()
			if type(data) == "number" then
				by = data
			end
		end
		if finite(by) and by > 0 and by <= 2147483647 and by % 1 == 0 and by ~= me and game.exists(by) then
			local x, y, z = game.position_xyz(by)
			game.set(me, "bt.target", by)
			heard_at(me, x, y, z, tick)
		end
	elseif name == "noise" then
		local data = game.event_data()
		local x, y, z
		if type(data) == "table" and data.x ~= nil then
			if not finite(data.x) or (data.y ~= nil and not finite(data.y)) or (data.z ~= nil and not finite(data.z)) then
				return
			end
			x, y, z = data.x, data.y or 0, data.z or 0
		elseif source and game.exists(source) then
			x, y, z = game.position_xyz(source)
		else
			return
		end
		local mx, my, mz = game.position_xyz(me)
		local hearing = game.setting(me, "hearing")
		if type(hearing) ~= "number" then
			hearing = 15
		end
		if distance(mx, my, mz, x, y, z) <= hearing then
			heard_at(me, x, y, z, tick)
		end
	end
end

-- Every word runs and every other name is for a word, checked once as
-- the module loads, so a word added to one list and not the other is
-- found by the first test that loads it.
for name in WORDS do
	if RUN[name] == nil then
		error(`behaviour trees: the word {name} has no way to run`)
	end
end
for name, word in ALIASES do
	if WORDS[word] == nil or WORDS[name] ~= nil then
		error(`behaviour trees: the other name {name} isn't for one word`)
	end
end

return Trees
