-- What every tool of the workshop does the same way: read the game's kit,
-- change it as one step that can be undone, keep the bench's screen in step
-- with it, and put the workshop's parts on a game's objects.

local Rules = require("game/rules")
local bench_screen = require("./bench_screen")
local game = require("./game")
local kit_file = require("./kit_file")
local shapes = require("./shapes")
local states = require("./states")
local util = require("./util")

local common = {}

local BEHAVIOUR = "cashel.weapon_workshop."

--- The kinds of the workshop's behaviours, as an object's file names them.
common.KINDS = {
	gun = BEHAVIOUR .. "gun",
	player = BEHAVIOUR .. "player",
	table = BEHAVIOUR .. "table",
	part = BEHAVIOUR .. "part",
	find = BEHAVIOUR .. "find",
	blaster = BEHAVIOUR .. "blaster",
}

--- The controls the workshop reads, and what each starts on.
common.CONTROLS = {
	workshop = { label = "Work on your weapon", bindings = { "key:b", "pad:up" } },
	workshop_here = { label = "Stay at the bench", bindings = {} },
	aim = { label = "Aim", bindings = { "mouse:right", "pad:left_trigger" } },
	fire = { label = "Fire", bindings = { "mouse:left", "pad:right_trigger" } },
	reload = { label = "Reload", bindings = { "key:r", "pad:west" } },
}

--------------------------------------------------------------------------------
-- Reading the kit
--------------------------------------------------------------------------------

local cache = {}

--- The game's kit, or nil and why when it can't be read. Nil alone when the
--- game has none yet.
function common.read()
	if cache.read then
		return cache.kit, cache.why
	end
	cache.read = true
	local source = game.module(kit_file.ID)
	if source then
		cache.kit, cache.why = kit_file.read(source)
	end
	return cache.kit, cache.why
end

--- The game's kit, or an error a person can act on.
function common.need()
	local kit, why = common.read()
	if kit then
		return kit
	end
	if why then
		error(`The weapon kit can't be read: {why}`, 0)
	end
	error("This game has no weapon kit yet. Press Set up on the Weapon workshop's Overview (set_up), then try again.", 0)
end

--- An empty kit with the usual slots, ready for its first weapon.
function common.blank(name: string?)
	local slots = {}
	for _, slot in shapes.SLOTS do
		table.insert(slots, { id = slot.id, name = slot.name })
	end
	return { format = Rules.FORMAT, name = name, health = 100, slots = slots, weapons = {}, parts = {}, finishes = {}, builds = {} }
end

--- `kit` opened as a book, or nil when it isn't whole enough to open.
function common.book(kit)
	for _, entry in Rules.check(kit, 1) do
		if entry.level == "stops" then
			return nil, entry
		end
	end
	return Rules.open(kit), nil
end

--- The entry `id` of the kit's `list` and its place, by its id or its name.
function common.find(kit, list: string, id: string?)
	if not id then
		return nil, nil
	end
	for at, entry in kit[list] or {} do
		if entry.id == id then
			return entry, at
		end
	end
	local plain = string.lower(util.trim(id))
	for at, entry in kit[list] or {} do
		if string.lower(entry.name or "") == plain then
			return entry, at
		end
	end
	return nil, nil
end

--- The entry `id` of the kit's `list`, or an error that names the nearest.
function common.need_entry(kit, list: string, id: string?)
	local entry, at = common.find(kit, list, id)
	if entry then
		return entry, at
	end
	local one = string.sub(list, 1, -2)
	if list == "finishes" then
		one = "finish"
	end
	if not id then
		error(`Choose a {one} first.`, 0)
	end
	local names = {}
	for _, other in kit[list] or {} do
		table.insert(names, other.id)
	end
	local near = Rules.nearest(id, names)
	error(`The kit has no {one} called {id}.{if near then ` The nearest is {near}.` else ""}`, 0)
end

--- A number no entry of `list` has or had: one past the largest, as a save
--- or a share code may still name one that was taken out.
function common.next_number(kit, list: string): number
	local most = if type(kit.used) == "table" then tonumber(kit.used[list]) or 0 else 0
	for _, entry in kit[list] or {} do
		if type(entry.number) == "number" then
			most = math.max(most, entry.number)
		end
	end
	if most >= Rules.MOST_NUMBER then
		error(`The kit has used up its {Rules.MOST_NUMBER} numbers for {list}. Bring what it still needs into a new kit.`, 0)
	end
	return most + 1
end

--- An id made from `name` that no entry of `list` has.
function common.new_id(kit, list: string, name: string): string
	local base = util.snake(name, 40)
	local id, count = base, 1
	while common.find(kit, list, id) do
		count += 1
		id = `{base}_{count}`
	end
	return id
end

--- `name`, or with a number after it when `list` has that name already, so
--- two scopes drawn one after the other aren't both just Scope to a player.
function common.new_name(kit, list: string, name: string): string
	local had = {}
	for _, entry in kit[list] or {} do
		had[entry.name] = true
	end
	local new, count = name, 1
	while had[new] do
		count += 1
		new = `{name} {count}`
	end
	return new
end

--------------------------------------------------------------------------------
-- Changing it
--------------------------------------------------------------------------------

--- Puts the edits that keep the bench's screen in step with `after` on the
--- end of `edits`. A screen somebody changed by hand is left as it is and
--- said, since writing it again would lose their work.
local function follow_screen(edits, before, after, says)
	local found = bench_screen.find(game)
	if not found then
		return
	end
	local old, new = before and common.book(before), common.book(after)
	if not new then
		return
	end
	local ok, made = pcall(bench_screen.make, new, found.options)
	if not ok then
		error(tostring(made) .. "", 0)
	end
	local now = bench_screen.body(found.html)
	if bench_screen.body(made.html) == now then
		return
	end
	local same = old and bench_screen.body(bench_screen.make(old, found.options).html) == now
	if not same then
		table.insert(says, "The bench's screen was changed by hand, so it still shows the kit as it was. Make it again on the Workshop screen page to bring it up to date")
		return
	end
	table.insert(edits, { edit = "replace_screen", screen = bench_screen.ID, source = made.html })
end

--- Writes `kit` into the game as one change with `options.edits` before it.
--- Stops with what is wrong when the kit wouldn't work. Gives what else the
--- person should hear, as whole sentences without their full stops.
function common.save(kit, options)
	options = options or {}
	local before = common.read()
	-- Numbers a removed entry had are kept, so an old code never reads as a
	-- newer part.
	local used = if type(kit.used) == "table" then table.clone(kit.used) else {}
	for _, list in { "weapons", "parts", "finishes" } do
		for _, from in { before or {}, kit } do
			for _, entry in from[list] or {} do
				if type(entry.number) == "number" then
					used[list] = math.max(used[list] or 0, entry.number)
				end
			end
		end
	end
	kit.used = used

	local allow_empty = #(kit.weapons or {}) == 0
	for _, entry in Rules.check(kit, 100) do
		if entry.level == "stops" and not (allow_empty and entry.rule == "no_weapons") then
			error(`{entry.what} {entry.fix}`, 0)
		end
	end
	local edits, says = {}, {}
	for _, edit in options.edits or {} do
		table.insert(edits, edit)
	end
	local source = kit_file.write(kit)
	if source ~= game.module(kit_file.ID) then
		table.insert(edits, { edit = "replace_module", module = kit_file.ID, source = source })
	end
	if not allow_empty then
		follow_screen(edits, before, kit, says)
	end
	if #edits > 0 then
		common.apply(edits, options.reason or "Change the weapon kit")
	end
	cache.read, cache.kit, cache.why = true, kit, nil
	return says
end

--- Applies `edits` as one change, or stops with the Studio's own reason.
function common.apply(edits, reason: string)
	local answer = studio.apply_game_edits({ edits = edits, reason = reason })
	if type(answer) == "table" and (answer.applied == false or answer.accepted == false) then
		error(`The Studio turned the change down: {answer.text or "it gave no reason"}`, 0)
	end
	return answer
end

--- Has the game take the workshop's parts `ids` in, unless this is a run on
--- a copy, where the Studio takes none. The text their behaviours remember
--- goes in first, as the parts can't bring it themselves.
function common.take(arguments, ids: { string })
	local edits = states.edits(ids)
	if #edits > 0 then
		common.apply(edits, "Give the workshop's weapons their memory")
	end
	if arguments.take_parts == false or type(studio.take_own_parts) ~= "function" then
		return
	end
	studio.take_own_parts({ parts = ids })
end

--- The parts a game needs for the workshop to run.
common.CORE = { "rules", "bench", "mounts", "workshop", "gun", "player", "table", "part" }

--------------------------------------------------------------------------------
-- A game's objects
--------------------------------------------------------------------------------

--- Edits that put behaviour `kind` on `object` with `settings`, or change it
--- when it has it. `object` is one of `game.objects()`, or `{ id, behaviours
--- = {} }` for one these edits make. The object is marked as having it, so a
--- later step of the same run finds it there.
function common.behave(object, kind: string, id: string, settings)
	local edits = {}
	local on = game.behaviour_of(object, kind)
	if not on then
		on = id
		local count = 1
		while object.behaviours[on] do
			count += 1
			on = `{id}_{count}`
		end
		table.insert(edits, { edit = "attach_behaviour", object = object.id, behaviour = on, kind = kind })
		object.behaviours[on] = { kind = kind, settings = {} }
	end
	if settings and next(settings) ~= nil then
		local now = table.clone(object.behaviours[on].settings)
		for name, value in settings do
			now[name] = value
		end
		object.behaviours[on] = { kind = kind, settings = now }
		table.insert(edits, { edit = "configure_behaviour", object = object.id, behaviour = on, settings = settings })
	end
	return edits
end

--- Edits that add each of the controls `names` the game doesn't have.
function common.controls(names: { string })
	local edits = {}
	for _, name in names do
		if not game.has_control(name) then
			table.insert(edits, { edit = "set_input", action = name, definition = common.CONTROLS[name] })
		end
	end
	return edits
end

--- Adds every edit of `more` to the end of `edits`.
function common.join(edits, more)
	for _, edit in more do
		table.insert(edits, edit)
	end
	return edits
end

--- The scene new objects go in: the one the game starts in.
function common.scene(): string
	local main = game.main()
	if type(main.start_scene) == "string" then
		return main.start_scene
	end
	local first = type(main.scenes) == "table" and main.scenes[1]
	if type(first) == "string" then
		return first
	elseif type(first) == "table" and type(first.id) == "string" then
		return first.id
	end
	local path = game.paths("scenes/")[1]
	return if path then string.match(path, "^scenes/(.-)%.json$") or "main" else "main"
end

--- Whether the game is flat.
function common.flat(): boolean
	local space = game.main().space
	if type(space) == "string" then
		return space == "2d"
	end
	return false
end

-- The game's assets, by id.
local function assets()
	local held = game.main().assets
	return if type(held) == "table" then held else {}
end

--- Whether the game has an asset with this id.
function common.has_asset(id: string): boolean
	return assets()[id] ~= nil
end

--- The set of moves the players' models have for a gun in hand, such as
--- `rifle` for one with `rifle_aim` and `rifle_idle`: the one named like
--- `class` where there is one. Or nil, with the name of a player whose model
--- moves and has none, so its arm hangs at its side.
function common.gun_moves(class: string?)
	local sets, without = {}, nil
	for _, player in game.players() do
		local any, some = false, false
		for _, object in game.objects() do
			if object.id == player.id or object.parent == player.id then
				local record = assets()[object.bind.model or ""]
				local moves = if type(record) == "table" and type(record.model) == "table" then record.model.animations else nil
				for _, move in if type(moves) == "table" then moves else {} do
					any = true
					local set = string.match(move, "^([%w_]+)_aim$")
					if set then
						some = true
						sets[set] = true
					end
				end
			end
		end
		if any and not some then
			without = without or player.name
		end
	end
	local small = class == "sidearm"
	for _, likely in { class or "rifle", if small then "pistol" else "rifle", if small then "rifle" else "gun", "pistol" } do
		if sets[likely] then
			return likely, without
		end
	end
	local rest = {}
	for set in sets do
		table.insert(rest, set)
	end
	table.sort(rest)
	return rest[1], without
end

--- An id for a new object that nothing in the game and nothing in `taken`
--- has. One that is `shaped` also names its models, so no asset has it either.
function common.object_id(words: string, taken, shaped: boolean?): string
	local base = util.snake(words, 48)
	local held = if shaped then assets() else {}
	local id, count = base, 1
	local function used()
		local asset = string.gsub(id, "_", "-")
		return game.object(id) or taken[id] or held[asset] or held[`{asset}-second`]
	end
	while used() do
		count += 1
		id = `{base}_{count}`
	end
	taken[id] = true
	return id
end

--- An id for a new asset that nothing in the game and nothing in `taken` has.
function common.asset_id(words: string, taken): string
	local base = string.gsub(util.snake(words, 44), "_", "-")
	local held = assets()
	local id, count = base, 1
	while held[id] or taken["asset " .. id] do
		count += 1
		id = `{base}-{count}`
	end
	taken["asset " .. id] = true
	return id
end

--- One edit that sets `key` of `object` to a plain value of the setting's own
--- kind: a number, words, a colour as `#rrggbb` or a list of three numbers.
function common.set(object: string, key: string, value)
	return { edit = "set_setting", target = { on = "object", object = object, key = key }, value = value }
end

--- Edits that make an object of `options`: `id`, `name`, `parent` (an object)
--- or the scene, and `settings`.
function common.create(options)
	local parent = if options.parent then { object = options.parent } else { scene = common.scene() }
	local edits = { { edit = "create_object", object = options.id, name = options.name, parent = parent } }
	local keys = {}
	for key in options.settings or {} do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		table.insert(edits, common.set(options.id, key, options.settings[key]))
	end
	return edits
end

--- The group the workshop's models are kept in, made by `edits` when the game
--- has none. What is in it stays out of play until it is copied.
function common.models(edits, taken): string
	local id = "weapon_models"
	if not game.object(id) and not taken[id] then
		taken[id] = true
		common.join(edits, common.create({ id = id, name = "Weapon models" }))
	end
	return id
end

--- The three numbers of a vector as a game's file writes one, or nil.
function common.three(value): { number }?
	if type(value) ~= "table" then
		return nil
	end
	if type(value.x) == "number" then
		return { value.x, value.y or 0, value.z or 0 }
	end
	if type(value[1]) == "number" then
		return { value[1], value[2] or 0, value[3] or 0 }
	end
	return nil
end

--------------------------------------------------------------------------------
-- Stats and the engine's own weapon
--------------------------------------------------------------------------------

-- The weapon setting each stat becomes, and what the engine starts it at.
local WEAPON = {
	damage = { "damage", 20 },
	pellets = { "pellets", 1 },
	blast = { "blast", 0 },
	pierce = { "passes", 0 },
	knockback = { "knockback", 0 },
	fires = { "fires", "trigger" },
	automatic = { "automatic", true },
	burst_shots = { "burst_shots", 3 },
	charge_time = { "charge_time", 1 },
	range = { "range", 150 },
	full_damage_to = { "falloff_from", 0 },
	fades_by = { "falloff_to", 0 },
	least_damage = { "falloff_least", 100 },
	shot_speed = { "speed", 40 },
	spread_move = { "spread_moving", 0 },
	spread_grow = { "spread_grows", 0 },
	spread_most = { "spread_most", 5 },
	spread_settle = { "spread_settles", 10 },
	kick_up = { "recoil", 0.5 },
	kick_side = { "recoil_side", 0 },
	kick_run = { "recoil_run", 4 },
	kick_settle = { "recovery", 10 },
	magazine = { "magazine", 30 },
	spare = { "spare", 90 },
	reload_time = { "reload_time", 1.5 },
	loudness = { "loudness", 0 },
}

local function rounded(id: string, value: number): number
	local stat = Rules.STAT[id]
	local steps = math.floor(value / stat.step + 0.5) * stat.step
	return math.clamp(math.floor(steps * 1000 + 0.5) / 1000, stat.min, stat.max)
end

--- The stats of a weapon the game already has, from its `weapon` settings:
--- only those that aren't what the workshop starts them at.
function common.stats_of(settings)
	local stats = {}
	local function give(id, value)
		local stat = Rules.STAT[id]
		if type(value) == "number" and stat.kind == "number" then
			value = rounded(id, value)
		end
		if type(value) == type(stat.default) and value ~= stat.default then
			stats[id] = value
		end
	end
	for id, pair in WEAPON do
		local value = settings[pair[1]]
		if value == nil then
			value = pair[2]
		end
		give(id, value)
	end
	local every = tonumber(settings.every) or 0.1
	give("fire_rate", 60 / math.max(every, 0.02))
	local spread = tonumber(settings.spread) or 0.5
	give("spread_hip", spread)
	give("spread_aim", math.min(spread, 0.35 * spread + 0.02))
	return stats
end

--- The stats a weapon's settings give in so many words, for another to take
--- over. No spread at all isn't one of them: parts could never narrow it.
function common.said_stats(settings)
	local all, out = common.stats_of(settings), {}
	local function say(id)
		out[id] = if all[id] == nil then Rules.STAT[id].default else all[id]
	end
	for id, pair in WEAPON do
		if settings[pair[1]] ~= nil then
			say(id)
		end
	end
	if settings.every then
		say("fire_rate")
	end
	if (tonumber(settings.spread) or 0) > 0 then
		say("spread_hip")
		say("spread_aim")
	end
	return out
end

--- The `weapon` settings a build with `stats` starts with. Those the engine
--- starts the same way are left out, unless `now`, the settings an object
--- already has, says something else.
function common.settings_of(stats, now)
	now = now or {}
	local settings = {}
	for id, pair in WEAPON do
		if stats[id] ~= nil and (stats[id] ~= pair[2] or now[pair[1]] ~= nil) then
			settings[pair[1]] = stats[id]
		end
	end
	settings.every = math.clamp(math.floor(60 / stats.fire_rate * 1000 + 0.5) / 1000, 0.02, 60)
	settings.spread = stats.spread_hip
	return settings
end

--- The edits that make the kit weapon's own object say what its stats and
--- name are now, for the Studio's page about it and for the moment before it
--- wears its build. None when the game has no such object.
function common.follow_weapon(weapon, name_was: string?)
	local edits = {}
	local object = weapon.look and weapon.look.object and game.object(weapon.look.object)
	if not object then
		return edits
	end
	local on, behaviour = game.behaviour_of(object, "weapon")
	if on then
		local settings = common.settings_of(Rules.base(weapon), behaviour.settings)
		local changed = false
		for name, value in settings do
			changed = changed or behaviour.settings[name] ~= value
		end
		if changed then
			table.insert(edits, { edit = "configure_behaviour", object = object.id, behaviour = on, settings = settings })
		end
	end
	if name_was and weapon.name ~= name_was and object.name == name_was then
		table.insert(edits, { edit = "rename_object", object = object.id, name = weapon.name })
	end
	return edits
end

--------------------------------------------------------------------------------
-- Words
--------------------------------------------------------------------------------

--- The popup's pages that say what a tool did, each under `said_` and its id.
common.PAGES = { "overview", "weapons", "parts", "finishes", "fitting", "balance", "screen", "share" }

--- `values` with `words` said on the popup's `page`, and nothing on the rest.
function common.saying(values, page: string?, words: string)
	for _, one in common.PAGES do
		values["said_" .. one] = if one == page then words else ""
	end
	return values
end

--- A tool's answer: its words, also shown on the popup's `page` with whatever
--- else of the popup's values it changed. A run on a copy shows nothing.
function common.tell(arguments, page: string, words: string, shown)
	if arguments.take_parts ~= false then
		util.show(common.saying(if shown then table.clone(shown) else {}, page, words))
	end
	return { says = words }
end

--- A tool's words: `first`, then each of `more` as a sentence of its own.
function common.say(first: string, more: { string }?): string
	local out = { first }
	for _, line in more or {} do
		table.insert(out, if string.match(line, "[%.!?]$") then line else line .. ".")
	end
	return table.concat(out, " ")
end

return common
