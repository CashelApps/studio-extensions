-- The plain words a quest is written in: its tasks ("collect oil 2: Find
-- two cans of oil"), its tests ("standing.mara >= 10") and its changes
-- ("coins.count +10"), read into plain tables and written back as words.
--
-- This file and the others in `core` know nothing of Cashel: no Studio
-- call, no game call, only text and tables. They are the half of the kit
-- that another engine keeps as it is.

local words = {}

--- The most a count, a time and a distance may be, everywhere.
words.MOST_COUNT = 999
words.MOST_SECONDS = 3600
words.MOST_DISTANCE = 1000

--- `text` without spaces at either end.
function words.trim(text: string): string
	return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

--- The lines of `text` that hold something, trimmed.
function words.lines(text: any): { string }
	local out = {}
	if type(text) ~= "string" then
		return out
	end
	for line in string.gmatch(string.gsub(text, "\r\n?", "\n") .. "\n", "(.-)\n") do
		line = words.trim(line)
		if line ~= "" then
			table.insert(out, line)
		end
	end
	return out
end

--- The words of `line`, keeping "words in quotes" together.
local function split(line: string): { string }
	local out = {}
	local at = 1
	while true do
		local start = string.find(line, "%S", at)
		if not start then
			return out
		end
		if string.sub(line, start, start) == '"' then
			local stop = string.find(line, '"', start + 1, true)
			if stop then
				table.insert(out, string.sub(line, start + 1, stop - 1))
				at = stop + 1
				continue
			end
		end
		local stop = string.find(line, "%s", start) or #line + 1
		table.insert(out, string.sub(line, start, stop - 1))
		at = stop
	end
end

--- A name as it is written in a line: in quotes when it has spaces.
local function name(text: string): string
	if string.find(text, "%s") then
		return '"' .. text .. '"'
	end
	return text
end

local function plain_number(n: number): string
	if n % 1 == 0 and math.abs(n) < 1e15 then
		return string.format("%d", n)
	end
	return (string.gsub(string.format("%.4f", n), "0+$", ""))
end
words.number = plain_number

local function finite(text: string?): number?
	local n = text and tonumber(text)
	if n and n == n and math.abs(n) ~= math.huge then
		return n
	end
	return nil
end

-- Tests -----------------------------------------------------------------

local STATES = { open = "open", waiting = "open", taken = "taken", active = "taken", done = "done", passed = "done", failed = "failed" }

--- One value of a test or a change: its group, its name and, before them,
--- whose it is when not the player's: "coins.count", "gate.door.open".
local function value_path(text: string)
	local parts = string.split(text, ".")
	if #parts < 2 or #parts > 3 then
		return nil
	end
	for i, part in parts do
		if part == "" or (i > #parts - 2 and not string.match(part, "^%a[%w_]*$")) then
			return nil
		end
	end
	return {
		of = if #parts == 3 then parts[1] else nil,
		group = string.lower(parts[#parts - 1]),
		name = string.lower(parts[#parts]),
	}
end

local YES = { yes = true, ["true"] = true, on = true, no = false, ["false"] = false, off = false }

local HOW_TEST =
	"write <group>.<name> then >=, <= or = and a number, yes or no, such as coins.count >= 5, or quest <id> done"

--- A test read from words: `{group, name, of?, op, value}`, or `{quest,
--- is, ending?}` for how another quest stands. Nil and why when it isn't one.
function words.read_test(text: string)
	text = words.trim(text)
	local quest, is, ending = string.match(text, "^[Qq]uest%s+([%w_]+)%s+(%a+)%s*([%w_]*)$")
	if quest then
		is = string.lower(is)
		if is == "is" and ending ~= "" then
			is, ending = string.lower(ending), ""
		end
		if is == "ended" and ending ~= "" then
			return { quest = string.lower(quest), is = "ended", ending = string.lower(ending) }, nil
		elseif STATES[is] and ending == "" then
			return { quest = string.lower(quest), is = STATES[is] }, nil
		end
		return nil,
			'"' .. text .. '": say quest ' .. quest .. " open, taken, done or failed, or ended <ending>"
	end
	local path, op, value = string.match(text, "^([^%s<>=]+)%s*([<>=]+)%s*(%S+)$")
	if not path then
		-- A yes-or-no value on its own: "facts.told_truth", "not facts.told_truth".
		local negated, alone = string.match(text, "^([Nn]ot)%s+(%S+)$")
		alone = alone or string.match(text, "^(%S+)$")
		local found = alone and value_path(alone)
		if found then
			found.op = "="
			found.value = negated == nil
			return found, nil
		end
		return nil, '"' .. text .. '": ' .. HOW_TEST
	end
	local found = value_path(path)
	if not found then
		return nil, '"' .. text .. '": ' .. HOW_TEST
	end
	if op == "==" then
		op = "="
	elseif op == "=>" then
		op = ">="
	elseif op == "=<" then
		op = "<="
	end
	local truth = YES[string.lower(value)]
	if truth ~= nil then
		if op ~= "=" then
			return nil, '"' .. text .. '": compare yes or no with ='
		end
		found.op = "="
		found.value = truth
		return found, nil
	end
	local number = finite(value)
	if not number then
		return nil, '"' .. text .. '": ' .. value .. " is not a number, yes or no"
	end
	-- More than and less than read as the next whole number, so every
	-- test an engine meets is one of three.
	if op == ">" or op == "<" then
		if number % 1 ~= 0 then
			return nil, '"' .. text .. '": use >= or <= with a number that isn\'t whole'
		end
		number += if op == ">" then 1 else -1
		op = if op == ">" then ">=" else "<="
	end
	if op ~= ">=" and op ~= "<=" and op ~= "=" then
		return nil, '"' .. text .. '": ' .. HOW_TEST
	end
	found.op = op
	found.value = number
	return found, nil
end

local function path_words(value): string
	return (if value.of then value.of .. "." else "") .. value.group .. "." .. value.name
end

local function value_words(value: any): string
	if type(value) == "boolean" then
		return if value then "yes" else "no"
	end
	return plain_number(value)
end

--- A test as the words it reads from.
function words.write_test(test): string
	if test.quest then
		return "quest " .. test.quest .. " " .. test.is .. (if test.ending then " " .. test.ending else "")
	end
	return path_words(test) .. " " .. test.op .. " " .. value_words(test.value)
end

--- Whether `test` passes, where `read(test)` gives the value it looks at:
--- a number or yes-or-no for a value, and `{state, ending}` for a quest.
function words.passes(test, read: (any) -> any): boolean
	local now = read(test)
	if test.quest then
		if type(now) ~= "table" then
			return test.is == "open"
		elseif test.is == "ended" then
			return now.ending == test.ending
		end
		return now.state == test.is
	end
	local want = test.value
	if type(want) == "boolean" then
		return (now == true or (type(now) == "number" and now ~= 0)) == want
	end
	if type(now) == "boolean" then
		now = if now then 1 else 0
	end
	now = now or 0
	if test.op == ">=" then
		return now >= want
	elseif test.op == "<=" then
		return now <= want
	end
	return now == want
end

-- Changes ---------------------------------------------------------------

local HOW_CHANGE = "write <group>.<name> then +<n>, -<n> or = and a number, yes or no, such as coins.count +10"

--- A change read from words: `{group, name, of?, op = "+" or "=", value}`.
--- A name on its own, "facts.told_truth", says yes, and one after "not" no.
function words.read_change(text: string)
	text = words.trim(text)
	local negated, alone = string.match(text, "^([Nn]ot)%s+(%S+)$")
	local found = value_path(alone or text)
	if found then
		found.op = "="
		found.value = negated == nil
		return found, nil
	end
	local path, op, value = string.match(text, "^([^%s=+%-]+)%s*([=+%-]?)%s*(%S+)$")
	if not path or value == nil then
		return nil, '"' .. text .. '": ' .. HOW_CHANGE
	end
	found = value_path(path)
	if not found then
		return nil, '"' .. text .. '": ' .. HOW_CHANGE
	end
	local truth = YES[string.lower(value)]
	if truth ~= nil then
		if op == "+" or op == "-" then
			return nil, '"' .. text .. '": set yes or no with ='
		end
		found.op = "="
		found.value = truth
		return found, nil
	end
	local number = finite(value)
	if not number then
		return nil, '"' .. text .. '": ' .. value .. " is not a number, such as coins.count +10"
	end
	if op ~= "=" and op ~= "" and number < 0 then
		return nil, '"' .. text .. '": use one sign, such as coins.count -10'
	end
	if op == "=" then
		found.op = "="
		found.value = number
	else
		found.op = "+"
		found.value = if op == "-" then -number else number
	end
	return found, nil
end

--- A change as the words it reads from.
function words.write_change(change): string
	if change.op == "=" then
		return path_words(change) .. " = " .. value_words(change.value)
	end
	local sign = if change.value < 0 then "-" else "+"
	return path_words(change) .. " " .. sign .. plain_number(math.abs(change.value))
end

-- Tasks -----------------------------------------------------------------

--- Every kind of task, with how to write it and an example.
words.TASKS = {
	{ kind = "talk", how = "talk <who>", example = "talk mara" },
	{ kind = "reach", how = "reach <place> [within <distance>]", example = "reach dock within 4" },
	{ kind = "stay", how = "stay <place> <seconds> [within <distance>]", example = "stay dock 10" },
	{ kind = "collect", how = "collect <item> [count]", example = "collect lamp 3" },
	{ kind = "deliver", how = "deliver <item> [count] to <who or where>", example = "deliver lamp 3 to mara" },
	{ kind = "defeat", how = "defeat <who>", example = "defeat wolf" },
	{ kind = "defend", how = "defend <what> <seconds>", example = "defend gate 90" },
	{ kind = "survive", how = "survive <seconds>", example = "survive 60" },
	{ kind = "ride", how = "ride <vehicle>", example = "ride boat" },
	{ kind = "leave", how = "leave <place> [beyond <distance>]", example = "leave harbour beyond 30" },
	{ kind = "until", how = "until <test>", example = "until coins.count >= 5" },
}

local HOW = {}
for _, entry in words.TASKS do
	HOW[entry.kind] = entry
end

local ALIASES = {
	go = "reach",
	find = "reach",
	visit = "reach",
	wait = "stay",
	hold = "stay",
	gather = "collect",
	get = "collect",
	bring = "deliver",
	take = "deliver",
	kill = "defeat",
	beat = "defeat",
	protect = "defend",
	drive = "ride",
	board = "ride",
	escape = "leave",
	have = "until",
}

local function kinds_words(): string
	local out = {}
	for _, entry in words.TASKS do
		table.insert(out, entry.kind)
	end
	return table.concat(out, ", ", 1, #out - 1) .. " or " .. out[#out]
end

--- A task checked and made whole: nil and why when something it needs is
--- missing or out of range.
function words.check_task(task)
	local kind = task["do"]
	local entry = HOW[kind]
	if not entry then
		return nil, "a task starts with " .. kinds_words() .. ', not "' .. tostring(kind) .. '"'
	end
	local function example(): string
		return ", such as " .. entry.example
	end
	if (kind == "collect" or kind == "deliver") and not task.item then
		return nil, kind .. " needs the item" .. example()
	end
	local placeless = kind == "collect" or kind == "survive" or kind == "until"
	if not placeless and not task.object then
		return nil, kind .. " needs who, what or where" .. example()
	end
	if (kind == "stay" or kind == "defend" or kind == "survive") and not task.seconds then
		return nil, kind .. " needs the seconds" .. example()
	end
	if kind == "until" and not task.test then
		return nil, "until needs a test" .. example()
	end
	if task.count ~= nil and not (task.count >= 1 and task.count <= words.MOST_COUNT and task.count % 1 == 0) then
		return nil, "the count is a whole number from 1 to " .. words.MOST_COUNT
	end
	if task.seconds ~= nil and not (task.seconds >= 1 and task.seconds <= words.MOST_SECONDS) then
		return nil, "the seconds are 1 to " .. words.MOST_SECONDS
	end
	for _, key in { "within", "beyond" } do
		local far = task[key]
		if far ~= nil and not (far >= 0.5 and far <= words.MOST_DISTANCE) then
			return nil, key .. " is a distance from 0.5 to " .. words.MOST_DISTANCE
		end
	end
	return task, nil
end

--- One task line read: `{do, object?, item?, count?, seconds?, within?,
--- beyond?, test?, says?}`, or nil and why.
function words.read_task(line: string)
	-- What the player is told comes after the first colon outside quotes.
	local body, says = line, nil
	local quoted = false
	for i = 1, #line do
		local c = string.sub(line, i, i)
		if c == '"' then
			quoted = not quoted
		elseif c == ":" and not quoted then
			body = string.sub(line, 1, i - 1)
			says = words.trim(string.sub(line, i + 1))
			break
		end
	end
	if says == "" then
		says = nil
	end
	local parts = split(body)
	local kind = string.lower(parts[1] or "")
	kind = ALIASES[kind] or kind
	if not HOW[kind] then
		return nil, "a task starts with " .. kinds_words() .. ', not "' .. (parts[1] or "") .. '"'
	end
	local task = { ["do"] = kind, says = says }
	if kind == "until" then
		local rest = string.match(body, "^%s*%S+%s+(.-)%s*$")
		local test, why = words.read_test(rest or "")
		if not test then
			return nil, why
		end
		task.test = test
		return words.check_task(task)
	end
	local at = 2
	local function skip(word: string)
		if string.lower(parts[at] or "") == word then
			at += 1
		end
	end
	local function number(): number?
		local n = finite(parts[at])
		if n then
			at += 1
		end
		return n
	end
	-- A name of one word or more: it ends at a word in `stops`, or at a number
	-- where one may follow.
	local function called(stops: { [string]: boolean }, numbers: boolean): string?
		local out = {}
		while parts[at] and not (#out > 0 and (stops[string.lower(parts[at])] or (numbers and finite(parts[at])))) do
			table.insert(out, parts[at])
			at += 1
		end
		return if #out > 0 then table.concat(out, " ") else nil
	end
	if kind == "collect" or kind == "deliver" then
		-- "3 lamps" and "lamp 3" both read.
		local before = number()
		task.item = called({ to = true }, not before)
		task.count = before or number() or 1
		if kind == "deliver" then
			skip("to")
			task.object = called({ within = true }, false)
		end
	elseif kind ~= "survive" then
		skip("to")
		skip("at")
		local timed = kind == "stay" or kind == "defend"
		task.object = called({ within = true, beyond = true, ["for"] = timed }, timed)
	end
	-- "stay dock 10 within 4" and "stay dock within 4 for 10" both read.
	local key = if kind == "leave" then "beyond" else "within"
	local far = kind == "reach" or kind == "stay" or kind == "deliver" or kind == "leave"
	for _ = 1, 2 do
		if far and not task[key] and string.lower(parts[at] or "") == key then
			at += 1
			task[key] = number()
			if not task[key] then
				return nil, key .. " is a distance from 0.5 to " .. words.MOST_DISTANCE
			end
		end
		if not task.seconds and (kind == "stay" or kind == "defend" or kind == "survive") then
			skip("for")
			task.seconds = number()
			skip("seconds")
		end
	end
	local whole, why = words.check_task(task)
	if not whole then
		return nil, why
	end
	if parts[at] then
		return nil,
			"it doesn't understand \""
				.. table.concat(parts, " ", at)
				.. "\": write "
				.. HOW[kind].how
				.. ', and what the player is told after a colon'
	end
	return whole, nil
end

--- A task as the line it reads from.
function words.write_task(task): string
	local kind = task["do"]
	local out = { kind }
	local function add(text: string)
		table.insert(out, text)
	end
	if kind == "until" then
		add(words.write_test(task.test))
	elseif kind == "collect" or kind == "deliver" then
		add(name(task.item))
		if (task.count or 1) ~= 1 then
			add(plain_number(task.count))
		end
		if kind == "deliver" then
			add("to")
			add(name(task.object))
		end
	elseif task.object then
		add(name(task.object))
	end
	if task.seconds then
		add(plain_number(task.seconds))
	end
	for _, key in { "within", "beyond" } do
		if task[key] then
			add(key)
			add(plain_number(task[key]))
		end
	end
	local line = table.concat(out, " ")
	if task.says then
		line ..= ": " .. task.says
	end
	return line
end

--- What the player is told for a task that says nothing of its own, where
--- `called(id)` gives the name people see for an object.
function words.task_says(task, called: (string) -> string): string
	if task.says then
		return task.says
	end
	local kind = task["do"]
	local function many(): string
		if (task.count or 1) == 1 then
			return "the " .. called(task.item)
		end
		return plain_number(task.count) .. " of " .. called(task.item)
	end
	if kind == "talk" then
		return "Talk to " .. called(task.object)
	elseif kind == "reach" then
		return "Go to " .. called(task.object)
	elseif kind == "stay" then
		return "Stay at " .. called(task.object) .. " for " .. plain_number(task.seconds) .. " seconds"
	elseif kind == "collect" then
		return "Collect " .. many()
	elseif kind == "deliver" then
		return "Bring " .. many() .. " to " .. called(task.object)
	elseif kind == "defeat" then
		return "Defeat " .. called(task.object)
	elseif kind == "defend" then
		return "Keep " .. called(task.object) .. " safe for " .. plain_number(task.seconds) .. " seconds"
	elseif kind == "survive" then
		return "Survive for " .. plain_number(task.seconds) .. " seconds"
	elseif kind == "ride" then
		return "Get into " .. called(task.object)
	elseif kind == "leave" then
		return "Get away from " .. called(task.object)
	end
	return "Until " .. words.write_test(task.test)
end

-- What people say -------------------------------------------------------

--- What people say, a line each: "Name: words", or only words for `who`,
--- as `{who, says}` in order. `who` may be nil: then every line names one.
function words.read_lines(text: any, who: string?)
	local out = {}
	for _, line in words.lines(text) do
		local speaker, says = string.match(line, "^([^:]+):%s*(.+)$")
		if speaker and #speaker <= 40 and not string.find(speaker, "[%.!%?]") then
			table.insert(out, { who = words.trim(speaker), says = words.trim(says) })
		elseif who then
			table.insert(out, { who = who, says = line })
		else
			return nil, '"' .. line .. '": start it with who says it and a colon, such as mara: Hurry!'
		end
	end
	return out, nil
end

--- Lines as the text they read from, leaving out `who`'s own name.
function words.write_lines(lines, who: string?): string
	local out = {}
	for _, line in lines do
		-- A line whose words would read as a speaker's keeps the name.
		local bare = line.who == who and not string.match(line.says, "^[^:]+:%s*.+$")
		table.insert(out, if bare then line.says else line.who .. ": " .. line.says)
	end
	return table.concat(out, "\n")
end

return words
