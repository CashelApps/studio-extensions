-- What the names in a quest are in the open game: who and what its
-- objects are, which items players carry, and the values its tests and
-- changes read. `place.new` gives the `ctx` that the other files here ask.

local progress = require("./progress")
local quest = require("../core/quest")
local talk = require("../talk")

local place = {}

local YOU = { you = true, player = true, me = true, ["the player"] = true }

-- Whether players can carry `object`.
local function carried(object): boolean
	if object.item then
		return true
	end
	for _, behaviour in object.behaviours do
		if behaviour.kind == "item" then
			return true
		end
	end
	return false
end

--- The names of `game` (the kit's reader of it), with its quests by id
--- in `quests` and those of the kit's first version in `old`.
function place.new(game, quests, old)
	local ctx = {
		quests = quests,
		old = old,
		-- Who can speak: everything in the game but its players.
		people = {},
		-- The values the kit adds for its quests: {[group] = {[name] = true}}.
		wants = { standing = {}, facts = {} },
	}
	local players = {}
	for _, object in game.objects() do
		if object.player or object.template then
			players[object.id] = true
		else
			ctx.people[object.id] = true
		end
	end
	local declared = game.state()

	local found = {}
	local function find(name: string)
		local got = found[name]
		if not got then
			got = {}
			local ok, object, near = pcall(talk.find, game, name)
			if not ok then
				got.why = object
			elseif object then
				got.object = object
			else
				got.why = talk.missing(name, near)
			end
			found[name] = got
		end
		return got.object, got.why
	end

	--- The id of the object `name` means, or nil and why.
	function ctx.object(name: string): (string?, string?)
		if name == "" then
			return nil, "say who or what"
		end
		local object, why = find(name)
		if not object then
			return nil, why
		end
		return object.id, nil
	end

	--- The id of the item `name` means: an object players can carry.
	function ctx.item(name: string): (string?, string?)
		local ok, object = pcall(talk.find, game, name)
		if not ok or not object or not carried(object) then
			-- Written as a value, "pack.oil_can" is the Oil Can.
			local wanted = quest.id_of(name, 64)
			local other = nil
			for _, one in game.objects() do
				if carried(one) and (quest.id_of(one.id, 64) == wanted or quest.id_of(one.name, 64) == wanted) then
					other = one
					break
				end
			end
			if not other then
				if ok and object then
					return nil, object.name .. " isn't something a player can carry yet: give it the item behaviour first"
				end
				return nil, "the game has no item called " .. name .. " yet: add it first"
			end
			object = other
		end
		for _, player in game.players() do
			if not game.behaviour_of(player, "pack") then
				return nil, player.name .. " has nothing to carry " .. object.name .. " in: give them the pack behaviour first"
			end
		end
		return object.id, nil
	end

	--- Who someone is on the screen: an object's name, "You" for the
	--- player, or the name as it is written.
	function ctx.called(who: string): string
		if YOU[string.lower(who)] or players[who] then
			return "You"
		end
		local object = game.object(who)
		return if object then object.name else who
	end

	--- What the value a test or a change names is as the game starts: a
	--- number, yes or no, or nil when the game doesn't have it yet.
	function ctx.starts(one): any
		local function plain(value: any): any
			if type(value) == "table" then
				local _, inside = next(value)
				value = inside
			end
			return if type(value) == "number" or type(value) == "boolean" then value else nil
		end
		local group = declared[one.group]
		local field = group and group.fields[one.name]
		local object = if one.of then find(one.of) else game.players()[1]
		local set = object and object.state[one.group]
		local own = set and plain(set[one.name])
		if own ~= nil then
			return own
		end
		return if field then plain(field.default) else nil
	end

	--- Who the standing `name` is with, as people read it: the object it is
	--- the id or the name of, else its own words.
	function ctx.person(name: string): string
		for _, object in game.objects() do
			if quest.id_of(object.id, 64) == name or quest.id_of(object.name, 64) == name then
				return object.name
			end
		end
		local said = string.gsub(name, "_", " ")
		return string.upper(string.sub(said, 1, 1)) .. string.sub(said, 2)
	end

	--- What kind of value a test or a change names, `bool` or a number's,
	--- or nil and why it can't be one. The kit's own groups are added to
	--- the player as they are named.
	function ctx.value(one): (string?, string?)
		local path = one.group .. "." .. one.name
		local own = progress.OWN[one.group]
		local group = declared[one.group]
		local field = if group then group.fields[one.name] else nil
		if field == nil then
			if own and not one.of then
				ctx.wants[one.group][one.name] = true
				return own.kind, nil
			elseif not group then
				return nil,
					"the game has no value called "
						.. path
						.. ": use standing.<who> or facts.<what>, which the kit adds for you, or add "
						.. one.group
						.. " to the game first"
			end
			local names = {}
			for name in group.fields do
				table.insert(names, name)
			end
			table.sort(names)
			return nil, one.group .. " has no value called " .. one.name .. ": it has " .. table.concat(names, ", ")
		end
		local kind = field.kind.kind
		if kind ~= "bool" and kind ~= "int" and kind ~= "number" then
			return nil, path .. " holds words, and a quest reads numbers and yes or no"
		end
		local of = one.of and find(one.of)
		if one.of and of and not of.state[one.group] then
			return nil, of.name .. " doesn't carry " .. one.group .. ": give it that first"
		elseif own and not one.of then
			ctx.wants[one.group][one.name] = true
		elseif not one.of then
			for _, player in game.players() do
				if not player.state[one.group] then
					return nil, "the player doesn't carry " .. one.group .. ": give it to the player first"
				end
			end
		end
		return kind, nil
	end

	return ctx
end

--- Puts the game's own ids in place of the names `q` was written with,
--- and gives what it couldn't find: `{step?, words, stops}` each.
function place.settle(q, ctx)
	local problems = {}
	local at = nil
	local said = {}
	local function problem(what: string?)
		local key = (at or "") .. "\0" .. tostring(what)
		if not said[key] then
			said[key] = true
			table.insert(problems, { step = at, words = what, stops = true })
		end
	end
	local function object(name: string?): string?
		if not name then
			return nil
		end
		local id, why = ctx.object(name)
		if not id then
			problem(why)
			return name
		end
		return id
	end
	-- A speaker may be anyone: someone in the game, or only a name.
	local function lines(list)
		for _, line in list do
			if not YOU[string.lower(line.who)] then
				line.who = ctx.object(line.who) or line.who
			end
		end
	end
	local function of(list)
		for _, one in list do
			if one.of then
				one.of = object(one.of)
			end
		end
	end
	local function task(one)
		if not one then
			return
		end
		one.object = object(one.object)
		if one.item then
			local item, why = ctx.item(one.item)
			if item then
				one.item = item
			else
				problem(why)
			end
		end
		if one.test then
			of({ one.test })
		end
		if one["do"] == "talk" and one.object and not ctx.people[one.object] and ctx.object(one.object) then
			problem("a player can't be talked to: name someone else")
		end
	end
	local start = q.start
	start.who = object(start.who)
	of(start.needs)
	for _, list in { start.offer, start.accepted, start.declined, start.waiting, start.later } do
		lines(list)
	end
	for _, fail in q.fails do
		if fail.object then
			fail.object = object(fail.object)
		elseif fail.test then
			of({ fail.test })
		end
	end
	for _, step in q.steps do
		at = step.id
		if step.kind == "objective" then
			for _, one in step.tasks do
				task(one)
			end
			lines(step.lines)
		elseif step.kind == "choice" then
			local who = step.who
			step.who = object(who)
			lines(step.asks)
			for _, option in step.options do
				-- What was written with nobody named is whoever is asked.
				lines(option.reply)
				of(option.needs)
				of(option.changes)
			end
		elseif step.kind == "race" then
			for _, route in step.routes do
				task(route.task)
			end
		elseif step.kind == "check" then
			for _, case in step.cases do
				if case.test then
					of({ case.test })
				end
			end
		elseif step.kind == "change" then
			of(step.changes)
		elseif step.kind == "ending" then
			lines(step.lines)
			of(step.changes)
		end
	end
	return problems
end

return place
