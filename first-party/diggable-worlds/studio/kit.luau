-- Small helpers every tool of the kit shares: the popup's values, words,
-- and the edits they all make.
local Core = require("game/core")

local Kit = {}

-- The popup's page panel, which every tool shows what it did in.
Kit.PANEL = "kit"
-- The kit's behaviours, as the game knows them once it has taken them.
Kit.PREFIX = "cashel.diggable_worlds."

--- The popup's values, or an empty table.
function Kit.shown(): { [string]: any }
	local ok, state = pcall(studio.read_panel, { part = Kit.PANEL })
	return if ok and type(state) == "table" then state else {}
end

--- Writes `values` into the popup, keeping the rest as they are. A run
--- from the assistant has a popup too, so the person sees it there.
function Kit.show(values: { [string]: any })
	local state = studio.object()
	for key, value in Kit.shown() do
		state[key] = value
	end
	for key, value in values do
		state[key] = value
	end
	pcall(studio.write_panel, { part = Kit.PANEL, state = state })
end

--- Stops the run with `why`, and says it in the popup.
function Kit.stop(why: string): never
	error(why, 0)
end

--- The argument `name` given as words: trimmed, or nil when empty.
function Kit.given(arguments, name: string): string?
	local value = arguments[name]
	if type(value) ~= "string" then
		return nil
	end
	value = Core.trim(value)
	return if value == "" then nil else value
end

--- The argument `name` as a number held from `low` to `high`, or nil when
--- none was given.
function Kit.number(arguments, name: string, low: number, high: number): number?
	local value = arguments[name]
	if type(value) == "string" then
		value = tonumber(value)
	end
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	return math.clamp(value, low, high)
end

--- `Kit.number`, as a whole number.
function Kit.whole(arguments, name: string, low: number, high: number): number?
	local value = Kit.number(arguments, name, low, high)
	return value and math.floor(value + 0.5)
end

local YES = { yes = true, on = true, ["true"] = true, no = false, off = false, ["false"] = false }

--- The argument `name` as yes or no, or nil when none was given: true or
--- false, or the "on" and "off" of a list in the popup, which can also be
--- left alone.
function Kit.yes(arguments, name: string): boolean?
	local value = arguments[name]
	if type(value) == "boolean" then
		return value
	end
	return if type(value) == "string" then YES[string.lower(Core.trim(value))] else nil
end

--- The argument `name` as words, from a list or from one line with commas
--- between them. Nil when there are none.
function Kit.words(arguments, name: string): { string }?
	local value, out = arguments[name], {}
	if type(value) == "table" then
		value = table.concat(value, ",")
	end
	for word in string.gmatch(if type(value) == "string" then string.lower(value) else "", "[%a_]+") do
		table.insert(out, word)
	end
	return if #out > 0 then out else nil
end

--- The argument `name` as one of `choices`, `start` when none was given,
--- or the reason it is none of them.
function Kit.pick(arguments, name: string, choices: { string }, start: string): string
	local word = Kit.given(arguments, name)
	if word == nil then
		return start
	end
	local plain = string.gsub(string.lower(word), "[%s%-]+", "_")
	for _, choice in choices do
		if choice == plain then
			return choice
		end
	end
	Kit.stop(`{name} is one of {Kit.join(choices)}, not {word}.`)
	return start
end

--- The argument `name` as a list of rows, or nil when none was given.
function Kit.rows(arguments, name: string): { any }?
	local value = arguments[name]
	return if type(value) == "table" and #value > 0 then value else nil
end

--- The object a tool was run on: the argument `name`, or the one the
--- Studio handed it, as an id or a name.
function Kit.object(input, name: string): string?
	local arguments, handed = input.arguments or {}, input.handed
	return Kit.given(arguments, name) or Kit.given(arguments, "object") or (if type(handed) == "table" then Kit.given(handed, "object") else nil)
end

--- `list` joined as words: "a", "a and b", "a, b and c".
function Kit.join(list: { string }, with: string?): string
	if #list < 2 then
		return list[1] or ""
	end
	return `{table.concat(list, ", ", 1, #list - 1)} {with or "and"} {list[#list]}`
end

--- "1 layer", "3 layers".
function Kit.count(n: number, one: string, many: string?): string
	return `{n} {if n == 1 then one else many or one .. "s"}`
end

--- `n` with no more digits than a person reads: 1250, 12.5, 0.35.
function Kit.figure(n: number): string
	if math.abs(n) >= 1000000 then
		return string.format("%.1f million", n / 1000000)
	elseif math.abs(n) >= 100 then
		return string.format("%.0f", n)
	elseif math.abs(n) >= 10 then
		return (string.gsub(string.format("%.1f", n), "%.0$", ""))
	end
	return (string.gsub(string.gsub(string.format("%.2f", n), "0+$", ""), "%.$", ""))
end

--- A length of play as a person says it: "40 seconds", "12 minutes",
--- "2.5 hours".
function Kit.minutes(n: number): string
	if n < 1 then
		return Kit.count(math.max(1, math.floor(n * 60 + 0.5)), "second")
	elseif n < 90 then
		return Kit.count(math.floor(n + 0.5), "minute")
	end
	return `{Kit.figure(math.floor(n / 6 + 0.5) / 10)} hours`
end

--- An edit that sets `object`'s setting `key` to `value`, which says its
--- own kind: `{number = 4}`.
function Kit.set(object: string, key: string, value: { [string]: any }): any
	return { edit = "set_setting", target = { on = "object", object = object, key = key }, value = value }
end

--- An edit that puts `object`'s setting `key` back as it started.
function Kit.clear(object: string, key: string): any
	return { edit = "set_setting", target = { on = "object", object = object, key = key } }
end

--- An edit that sets what `object`'s `field` of its state `part` starts at.
function Kit.start(object: string, part: string, field: string, value: { [string]: any }): any
	return { edit = "set_setting", target = { on = "state", object = object, component = part, field = field }, value = value }
end

-- The settings that count whole things, which the game keeps apart from
-- other numbers.
local WHOLE = { wide = true, deep = true, seed = true, bites = true, tier = true }

-- The settings that point at another object, by its id.
local OBJECTS = { seat = true, bag = true, charge = true, dust = true, burst = true, cell = true, ore_cell = true }

-- A behaviour's setting as the game keeps it, from plain words, a number
-- or yes and no.
local function kept(key, value)
	if OBJECTS[key] then
		return { object = value }
	elseif type(value) == "string" then
		return { text = value }
	elseif type(value) == "number" then
		return if WHOLE[key] then { int = math.floor(value + 0.5) } else { number = value }
	elseif type(value) == "boolean" then
		return { bool = value }
	end
	return value
end

--- The edits that give `object` the kit's behaviour `part` with
--- `settings`, plain values by name. `has` is the one it already has, as
--- `World.parts` gives it, whose other settings stay.
function Kit.give(object: string, part: string, settings: { [string]: any }, has: any?): { any }
	local edits = {}
	local id = has and has.id or part
	if not has then
		table.insert(edits, { edit = "attach_behaviour", object = object, behaviour = id, kind = Kit.PREFIX .. part })
	end
	local given = studio.object()
	local any = false
	for key, value in settings do
		if not has or has.settings[key] ~= value then
			given[key] = kept(key, value)
			any = true
		end
	end
	if any then
		table.insert(edits, { edit = "configure_behaviour", object = object, behaviour = id, settings = given })
	end
	return edits
end

--- Adds every one of `more` to `edits`.
function Kit.add(edits: { any }, more: { any })
	for _, edit in more do
		table.insert(edits, edit)
	end
end

--- What a tool answers: `says`, after a word that there was nothing to
--- change when `World.apply` said so.
function Kit.said(changed: boolean, says: string): string
	return if changed then says else `Nothing to change: your game is this way already. {says}`
end

return Kit
