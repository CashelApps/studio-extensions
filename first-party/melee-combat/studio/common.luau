-- What the Melee combat tools share: finding fighters, reading how one is
-- set up from its scene file, and bringing the plugin's parts into a game.
-- Move sets are read by the same `game/core.luau` the game plays by.
local Core = require("game/core")
local Weapons = require("game/weapons")

local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min

local Common = {}
Common.Core = Core

Common.FIGHTER = "cashel.melee_combat.fighter"
Common.LOOKS = "cashel.melee_combat.looks"
-- What the tools call the two behaviours on an object.
Common.FIGHT_ID, Common.LOOKS_ID = "fight", "fight-looks"
Common.TITLE = "Melee combat"
-- The popup, whose values every page but the combo editor keeps; the bar
-- above the combo editor; and the editor's own drawing.
Common.PANEL, Common.BAR, Common.EDITOR = "fight", "moves_bar", "combos"
-- The popup's page that each of its tabs is on. A page keeps the tab it is
-- turned to under its own id and `_tab`. The combo editor has none.
Common.TABS = {
	make = "fighters", fighters = "fighters", bars = "fighters",
	weapons = "weapons", compare = "weapons",
	frames = "practice", bout = "practice", blows = "practice",
}

-- WORDS ----------------------------------------------------------------

-- What an input holds, or nil when it was left empty.
function Common.given(value)
	return if type(value) == "string" and string.find(value, "%S") then value else nil
end

-- "a, b and c".
function Common.list_of(words, last)
	if #words < 2 then
		return words[1] or ""
	end
	return table.concat(words, ", ", 1, #words - 1) .. " " .. (last or "and") .. " " .. words[#words]
end

-- A banner's three values, which the popup shows under `name`, added to
-- `values`.
function Common.said(values, name, status, title, more)
	values[name .. "_status"], values[name .. "_title"], values[name .. "_more"] = status, title, more or ""
	return values
end

-- READY-MADE FEELS AND ROUTINES ----------------------------------------

-- How a whole fight feels, as settings of the fighter (`hit_stop` and
-- `shake` of its looks). Any of them can be changed one by one afterwards.
Common.FEEL_ORDER = { "balanced", "arcade", "weighty", "duel", "brawl" }
Common.FEELS = {
	balanced = {
		label = "Balanced",
		about = "Blows as written: some stamina, a roll, a fair parry.",
		pace = 1, stamina = 100, stamina_back = 28, balance = 0, guards = 0.8, parry = 0.18, dodges = "roll",
		dodge_distance = 3, dodge_safe = 0.28, snap = 1.2, tough = 1, knock = 1, slows = 0.45, hit_stop = 1, shake = 0.35,
	},
	arcade = {
		label = "Arcade",
		about = "Fast and forgiving: never tires, dashes far and flies to its rival.",
		pace = 1.2, stamina = 0, stamina_back = 28, balance = 0, guards = 1, parry = 0.24, dodges = "dash",
		dodge_distance = 4, dodge_safe = 0.36, snap = 2.6, tough = 1, knock = 1.3, slows = 0.6, hit_stop = 0.8, shake = 0.3,
	},
	weighty = {
		label = "Weighty",
		about = "Slow and heavy: every swing costs stamina and a mistake hurts.",
		pace = 0.85, stamina = 100, stamina_back = 22, balance = 0, guards = 0.75, parry = 0.14, dodges = "roll",
		dodge_distance = 3, dodge_safe = 0.24, snap = 0.8, tough = 1, knock = 1.2, slows = 0.35, hit_stop = 1.6, shake = 0.5,
	},
	duel = {
		label = "Duel",
		about = "One against one: strong guards, quick sidesteps, and parries that win the fight.",
		pace = 1, stamina = 80, stamina_back = 26, balance = 24, guards = 0.9, parry = 0.2, dodges = "step",
		dodge_distance = 2.2, dodge_safe = 0.22, snap = 0.8, tough = 1, knock = 0.6, slows = 0.55, hit_stop = 1.2, shake = 0.3,
	},
	brawl = {
		label = "Brawl",
		about = "One against a crowd: hard to stagger, leaps from rival to rival and sends them flying.",
		pace = 1.1, stamina = 0, stamina_back = 28, balance = 40, guards = 0.9, parry = 0.22, dodges = "dash",
		dodge_distance = 3.5, dodge_safe = 0.32, snap = 3.2, tough = 0.6, knock = 1.6, slows = 0.6, hit_stop = 0.9, shake = 0.4,
	},
}

-- What a partner nobody plays does over and over.
Common.DRILL_ORDER = { "stands", "blocks", "swings", "parries", "dodges", "fights" }
Common.DRILLS = {
	stands = { label = "Stands still", about = "Takes every blow, gets back up and walks back to its place.", plays = "wait 1, home, rise 2" },
	blocks = { label = "Blocks", about = "Holds its guard up, with a short gap to slip through.", plays = "guard 3, wait 0.4, rise 2" },
	swings = { label = "Swings slowly", about = "One blow at a time, to practise blocks, parries and dodges on.", plays = "near 2.5, light, wait 1.4, heavy, wait 1.6, rise 2" },
	parries = { label = "Parries", about = "Parries what it sees coming and answers.", plays = "parry 4, light, wait 0.5, rise 2" },
	dodges = { label = "Dodges", about = "Steps out of the way, left, right and back.", plays = "near 3, dodge left, wait 0.8, dodge right, wait 0.8, dodge back, wait 0.8, rise 2" },
	fights = { label = "Fights back", about = "Walks up, strings blows together, guards and rolls away.", plays = "come 1.5, light, light, heavy, wait 0.7, guard 0.9, dodge back, wait 0.6, rise 3" },
}

-- What somebody to practise on does, by its id or by the words on its
-- button. They stand still when nothing is said.
function Common.drill(named)
	local said = Common.given(named) or "stands"
	if Common.DRILLS[said] then
		return said
	end
	for id, one in pairs(Common.DRILLS) do
		if string.lower(one.label) == string.lower(said) then
			return id
		end
	end
	error(`There is no routine called {said}. Pick {Common.list_of(Common.DRILL_ORDER, "or")}.`, 0)
end

-- READING --------------------------------------------------------------

local ESCAPES = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" }

-- Reads one JSON value of `text` from `at`: the value, where it ends, and
-- whether the text ran out inside it, which leaves what was read so far.
-- `null` reads as nil.
local function read_value(text, at, deep)
	at = string.find(text, "%S", at)
	if at == nil or deep > 100 then
		return nil, #text + 1, true
	end
	local c = string.sub(text, at, at)
	if c == "{" or c == "[" then
		local out = {}
		local close = if c == "{" then "}" else "]"
		at += 1
		while true do
			at = string.find(text, "[^%s,]", at)
			if at == nil then
				return out, #text + 1, true
			elseif string.sub(text, at, at) == close then
				return out, at + 1, false
			end
			local key, value, cut
			if c == "{" then
				key, at, cut = read_value(text, at, deep + 1)
				at = not cut and string.find(text, "[^%s:]", at) or nil
				if at == nil or type(key) ~= "string" then
					return out, #text + 1, true
				end
			else
				key = #out + 1
			end
			value, at, cut = read_value(text, at, deep + 1)
			if cut and type(value) ~= "table" then
				return out, at, true
			end
			out[key] = value
			if cut then
				return out, at, true
			end
		end
	elseif c == '"' then
		local parts, from = {}, at + 1
		while true do
			local stop = string.find(text, '["\\]', from)
			if stop == nil then
				return nil, #text + 1, true
			end
			parts[#parts + 1] = string.sub(text, from, stop - 1)
			if string.sub(text, stop, stop) == '"' then
				return table.concat(parts), stop + 1, false
			end
			local mark = string.sub(text, stop + 1, stop + 1)
			from = stop + 2
			if mark == "u" then
				local code = tonumber(string.sub(text, from, from + 3), 16) or 63
				from += 4
				if code >= 0xD800 and code < 0xDC00 then
					local low = tonumber(string.match(text, "^\\u(%x%x%x%x)", from) or "", 16)
					if low and low >= 0xDC00 and low < 0xE000 then
						code = 0x10000 + (code - 0xD800) * 0x400 + low - 0xDC00
						from += 6
					end
				end
				parts[#parts + 1] = if code >= 0xD800 and code < 0xE000 then "?" else utf8.char(code)
			else
				parts[#parts + 1] = ESCAPES[mark] or mark
			end
		end
	end
	local word = string.match(text, "^[%w%.+-]+", at)
	if word == nil then
		return nil, #text + 1, true
	end
	local ends = at + #word
	if word == "true" or word == "false" then
		return word == "true", ends, false
	end
	return tonumber(word), ends, ends > #text
end
Common.read_value = read_value

-- The index lines of the objects a question finds, whole.
local function lines(ask)
	ask.ask, ask.group, ask.limit = "objects", false, 200
	local found = {}
	for _ = 1, 10 do
		local answer = studio.query_game(ask)
		for _, line in ipairs(answer.objects or answer.groups or {}) do
			found[#found + 1] = line
		end
		if answer.next == nil then
			break
		end
		ask.cursor = answer.next
	end
	return found
end

-- One object's index line, or nil when the game has no such object. A line
-- says where the object is written only when a field is asked for too.
local function line_of(id)
	for _, line in ipairs(lines({ name = id .. "*", fields = { "player" } })) do
		if string.match(line, "^(%S+)") == id then
			return line
		end
	end
	return nil
end

function Common.exists(id)
	return line_of(id) ~= nil
end

-- What an object's scene file says of it, as a table: its settings under
-- their own names, and `behaviours`, each `{ type, settings }`. Errors in
-- words when the game has no such object.
function Common.object(id)
	local line = line_of(id)
	if line == nil then
		error("The game has no object called " .. id .. ".", 0)
	end
	local path, at = string.match(line, " (scenes/%S+%.json):(%d+)")
	for _, most in ipairs({ 300, 2000 }) do
		-- The index points at the line of its id, just inside its brace.
		local file = path and studio.read_game_file({ path = path, offset = max(1, tonumber(at) - 1), limit = most })
		local text = file and file.content or ""
		local open = string.find(text, "{", 1, true)
		local node, _, cut = nil, nil, true
		if open then
			node, _, cut = read_value(text, open, 0)
		end
		-- An object's children come last, so once they start all of its own
		-- settings have been read.
		if type(node) == "table" and node.id == id and (not cut or node.children) then
			node.behaviours = node.behaviours or {}
			node.line = line
			return node
		end
	end
	error("Couldn't read how " .. id .. " is set up. Look at it in its scene before changing it.", 0)
end

-- The id and the settings of an object's first behaviour of a kind.
function Common.behaviour(node, kind)
	local ids = {}
	for id in pairs(node.behaviours) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local behaviour = node.behaviours[id]
		if type(behaviour) == "table" and behaviour.type == kind then
			return id, behaviour.settings or {}
		end
	end
	return nil, nil
end

-- The game's own file, as a table: its `inputs`, `space`, `assets` and the
-- rest.
function Common.head()
	local head = studio.read_game_json({ path = "game.json" })
	return if type(head) == "table" then head else {}
end

-- The objects carrying a behaviour of a kind, nearest the top first.
function Common.carrying(kind)
	local found = {}
	for _, line in ipairs(lines({ behaviour = kind, fields = { "player" } })) do
		found[#found + 1] = {
			id = string.match(line, "^(%S+)"),
			player = tonumber(string.match(line, "player (%d+)")) or 0,
		}
	end
	return found
end

-- Every fighter in the game: `{ id, player }`.
function Common.fighters()
	return Common.carrying(Common.FIGHTER)
end

-- The ids of the objects that carry a scene's sky, sun and air.
function Common.worlds()
	local found = {}
	for _, line in ipairs(lines({ settings = { "world" } })) do
		found[#found + 1] = string.match(line, "^(%S+)")
	end
	return found
end

-- The work a swing that lands asks of one script call, in the engine's own
-- units, and what each of those it meets in the same tick adds.
local SWING_WORK, EACH_WORK = 1700000, 550000

-- Online, a player's computer may run eight ticks again in one, so a script
-- call has a ninth of the work it has in a game played alone, and one that
-- needs more is stopped with nothing done: a swing that hits nobody. Gives
-- the scene's World the `call_share` a swing needs, in percent of a tick's
-- script work, and answers it, or nil when a call has enough already.
function Common.make_room(edits, scene)
	for _, line in ipairs(lines({ settings = { "world" }, fields = { "tick_rate", "script_share", "call_share" } })) do
		if string.match(line, " scenes/([%w_%-]+)%.json:%d+") == scene then
			local function whole(key, unset, low, high)
				return min(high, max(low, floor(tonumber(string.match(line, key .. " (%d+)")) or unset)))
			end
			local rate = whole("tick_rate", 60, 10, 240)
			local each = 1000000 // rate * whole("script_share", 25, 5, 50) // 100
			local work = max(1000000, each // 9 * 10000)
			local share = min(100, ceil((SWING_WORK + EACH_WORK * Core.meets(rate)) * 100 / work))
			if share > whole("call_share", 25, 25, 100) then
				edits[#edits + 1] = Common.set(string.match(line, "^(%S+)"), "call_share", { int = share })
				return share
			end
		end
	end
	return nil
end

-- Whether the plugin's parts are in the game yet.
function Common.taken()
	for _, file in ipairs(studio.list_game_files({}).files or {}) do
		if file.path == "behaviours/" .. Common.FIGHTER .. ".json" then
			return true
		end
	end
	return false
end

-- Whether the fighter this game has knows a setting. A game keeps the parts
-- it took until the person takes a newer version.
function Common.knows(setting)
	local file = studio.read_game_file({ path = "behaviours/" .. Common.FIGHTER .. ".json", limit = 2000 })
	return string.find(file.content or "", '"' .. setting .. '"', 1, true) ~= nil
end

-- What the tools need to know of the whole game.
function Common.outline()
	local read = studio.read_game({})
	local head = Common.head()
	local player, seat, scene
	for _, line in ipairs(lines({ settings = { "player > 0" }, fields = { "player" } })) do
		local n = tonumber(string.match(line, "player (%d+)"))
		if n and (seat == nil or n < seat) then
			player, seat = string.match(line, "^(%S+)"), n
			scene = string.match(line, " scenes/([%w_%-]+)%.json:%d+")
		end
	end
	local first = read.scenes and read.scenes[1]
	return {
		scene = scene or (first and first.id) or nil,
		head = head,
		deep = head.space == "3d",
		player = player,
		taken = Common.taken(),
	}
end

-- Brings the plugin's game parts into the game when they aren't there yet.
function Common.take_parts(outline)
	if outline.taken then
		return
	end
	local has, take = pcall(function()
		return studio.take_own_parts
	end)
	if has and type(take) == "function" and pcall(take, {}) then
		return
	end
	error("This game doesn't have the fighter yet. Take the Melee combat plugin's parts into it first (Customize, Melee combat, Take its parts), then press again.", 0)
end

-- The fighter a press means: the one named, the one it was pressed on, the
-- one the popup has picked, or the only one there is.
function Common.pick(input, panel)
	local args, handed = input.arguments or {}, input.handed or {}
	local id = Common.given(args.fighter) or Common.given(args.object) or Common.given(handed.object)
	if id == nil and panel then
		local kept = studio.read_panel({ part = panel })
		id = type(kept) == "table" and Common.given(kept.fighter) or nil
	end
	if id then
		return id
	end
	local all = Common.fighters()
	for _, f in ipairs(all) do
		if f.player > 0 then
			return f.id
		end
	end
	return all[1] and all[1].id or nil
end

-- FIGHTERS -------------------------------------------------------------

-- What a fighter's settings make it: its move set, the rules it fights by
-- and where its moves come from. The rules are at 60 ticks a second, so a
-- number of ticks is a number of frames.
function Common.set_up(settings)
	local over = {}
	for key, value in pairs(Core.RULES) do
		if settings[key] ~= nil and type(settings[key]) == type(value) then
			over[key] = settings[key]
		end
	end
	local text = Common.given(settings.moves)
	local style = settings.style or Core.STYLE_ORDER[1]
	return {
		rules = Core.rules(over),
		set = Core.set_for(style, text),
		text = text or Core.STYLES[style].text,
		own = text ~= nil,
		style = style,
	}
end

-- One of the game's own Weapons by its id or its name, `{ id, name, values }`,
-- or nil.
function Common.weapon(named)
	if not Common.given(named) then
		return nil
	end
	return (studio.read_data_assets({ kind = "weapon", asset = named }).assets or {})[1]
end

-- A fighter's settings as they count while it holds a Weapon: the moves the
-- Weapon brings, and its share of how hard, how fast and how far.
local function holding(settings, weapon)
	local over, values = table.clone(settings), weapon.values
	over.style, over.moves = Weapons.fights_as(values, settings.style or Core.STYLE_ORDER[1], settings.moves or "")
	for share in pairs(Weapons.SHARES) do
		over[share] = (tonumber(settings[share]) or Core.RULES[share]) * values[share]
	end
	return over
end

-- What a Weapon makes of somebody whose own numbers are `settings`, or of
-- anybody: what `Common.set_up` answers, with the Weapon as `holds`, and
-- whether it `brings` moves of its own.
function Common.armed(weapon, settings)
	local f = Common.set_up(holding(settings or {}, weapon))
	f.holds = weapon
	f.brings = weapon.values.style ~= "own" or Common.given(weapon.values.moves) ~= nil
	f.name = weapon.name
	return f
end

-- The fighter called `id`, read from the game.
function Common.fighter(id)
	local node = Common.object(id)
	local at, settings = Common.behaviour(node, Common.FIGHTER)
	if at == nil then
		error(id .. " isn't a melee fighter yet. Make it one first with make_fighter.", 0)
	end
	-- How long a blow holds both still is one of its looks.
	local _, looks = Common.behaviour(node, Common.LOOKS)
	settings = table.clone(settings)
	settings.hit_stop = looks and looks.hit_stop
	local weapon = Common.weapon(settings.weapon)
	local f = if weapon then Common.armed(weapon, settings) else Common.set_up(settings)
	f.id, f.node, f.at, f.settings = id, node, at, settings
	f.name = node.name or id
	return f
end

-- The move set a press means: words of its own, a Weapon's, a style's, or a
-- fighter's. `args.from` picks one when several are filled in, as a popup's
-- are.
function Common.meant(args, handed)
	local from = Common.given(args.from)
	local moves, style = Common.given(args.moves), Common.given(args.style)
	local item = (handed or {}).item
	local held = Common.given(args.weapon) or if type(item) == "table" and item.kind == "data" then Common.given(item.id) else nil
	if from == "weapon" or from == nil and held and moves == nil then
		local weapon = Common.weapon(held)
		if weapon == nil then
			error(if held then "The game has no Weapon called " .. held .. "." else "Say which Weapon.", 0)
		end
		return Common.armed(weapon)
	end
	local id = Common.given(args.fighter) or Common.given(args.object) or Common.given((handed or {}).object)
	if from == "fighter" or from == nil and moves == nil and style == nil then
		id = id or Common.pick({ arguments = {}, handed = {} })
		if id == nil then
			error("The game has no fighter yet. Make one first, or name a style.", 0)
		end
		return Common.fighter(id)
	end
	if from == "moves" and moves == nil then
		error("The combo editor is empty. Open a style or a fighter in it first.", 0)
	end
	if from ~= "style" and moves then
		-- Drawn from a Weapon's, they are thrown with it in hand.
		local drawn = Common.weapon(args.holds)
		if drawn then
			drawn.values.moves = moves
		end
		local f = if drawn then Common.armed(drawn) else Common.set_up({ style = style, moves = moves })
		f.name, f.drawn = "These moves", drawn ~= nil
		return f
	end
	style = style or Core.STYLE_ORDER[1]
	if Core.STYLES[style] == nil then
		error("There is no style called " .. style .. ". Pick " .. Common.list_of(Core.STYLE_ORDER, "or") .. ".", 0)
	end
	local f = Common.set_up({ style = style })
	f.name = Core.STYLES[style].label
	return f
end

-- The rules of a ready-made feel laid over a fighter's own.
function Common.felt(settings, feel)
	local over = table.clone(settings or {})
	for key, value in pairs(Common.FEELS[feel] or {}) do
		if Core.RULES[key] ~= nil then
			over[key] = value
		end
	end
	return over
end

-- EDITS ----------------------------------------------------------------

function Common.set(object, key, value)
	return { edit = "set_setting", target = { on = "object", object = object, key = key }, value = value }
end

function Common.attach(object, behaviour, kind)
	return { edit = "attach_behaviour", object = object, behaviour = behaviour, kind = kind }
end

function Common.configure(object, behaviour, settings)
	return { edit = "configure_behaviour", object = object, behaviour = behaviour, settings = settings }
end

local MOVERS = { "character.move", "platformer.move", "topdown.move" }

-- What walks an object about: the id of the behaviour, and its kind.
function Common.mover(node)
	for _, kind in ipairs(MOVERS) do
		local id = Common.behaviour(node, kind)
		if id then
			return id, kind
		end
	end
	return nil, nil
end

-- A place beside `node` to put somebody, `far` metres or tiles away: in
-- front of it in 3D, where its camera looks, and to its right otherwise.
-- `aside` moves it across, to the right in 3D and up in a flat game.
function Common.beside(outline, node, far, aside)
	local at = if type(node.position) == "table" then node.position else {}
	local x, y, z = tonumber(at[1]) or 0, tonumber(at[2]) or 0, tonumber(at[3]) or 0
	aside = aside or 0
	if not outline.deep then
		return { vector = { x + far, y + aside } }
	end
	return { vector3 = { x + aside, y, z - far } }
end

-- The edits that put a copy of `node` at a place for nobody to play, with
-- only what it needs to be fought: how it looks, walks and stands. `turned`
-- has it face back towards where it was put from, and `after` is a copy's id
-- made in the same change. Answers the copy's id and the edits.
function Common.double(node, name, place, colour, turned, after)
	local n = if after then tonumber(string.match(after, "%-(%d+)$")) + 1 else 2
	while Common.exists(node.id .. "-" .. n) do
		n += 1
	end
	local id = node.id .. "-" .. n
	local edits = {
		{ edit = "duplicate_objects", objects = { node.id } },
		{ edit = "rename_object", object = id, name = name },
		Common.set(id, "player", { int = 0 }),
		Common.set(id, "position", place),
	}
	local deep = type(node.position) == "table" and #node.position == 3
	-- A flat game's fighter turns by itself as the game starts.
	if turned and deep then
		edits[#edits + 1] = Common.set(id, "rotation", { vector3 = { 0, 180, 0 } })
	end
	if colour then
		-- A 3D character is drawn by its model, which only a tint colours.
		edits[#edits + 1] = Common.set(id, if deep then "material_tint" else "colour", { colour = colour })
	end
	-- On the player's own side, nobody could hit it.
	if type(node.state) == "table" and node.state.team then
		edits[#edits + 1] = { edit = "detach_state", object = id, component = "team" }
	end
	local kept = { [Common.mover(node) or ""] = true }
	for _, kind in ipairs({ Common.FIGHTER, Common.LOOKS, "health" }) do
		kept[Common.behaviour(node, kind) or ""] = true
	end
	local ids = {}
	for at in pairs(node.behaviours) do
		ids[#ids + 1] = at
	end
	table.sort(ids)
	for _, at in ipairs(ids) do
		local kind = node.behaviours[at].type or ""
		-- What only shows it, such as a sprite's or a model's animation, stays.
		if not kept[at] and not string.find(kind, "anim") and not string.find(kind, "sprite") then
			edits[#edits + 1] = { edit = "detach_behaviour", object = id, behaviour = at }
		end
	end
	return id, edits
end

-- What the looks say of a ready-made feel, the rest being the fighter's.
function Common.feel_looks(feel)
	return { shake = Common.FEELS[feel].shake, hit_stop = Common.FEELS[feel].hit_stop }
end

-- A ready-made feel as the fighter's settings.
function Common.feel_settings(feel)
	local settings, shown = {}, Common.feel_looks(feel)
	for key, value in pairs(Common.FEELS[feel]) do
		if key ~= "label" and key ~= "about" and shown[key] == nil then
			settings[key] = if type(value) == "string" then { text = value } else { number = value }
		end
	end
	return settings
end

-- Adds a behaviour of a kind to `id`, a copy of `node` or `node` itself,
-- unless it has one, and sets it. Answers whether it is new.
local function give(edits, node, id, behaviour, kind, settings)
	local at = Common.behaviour(node, kind)
	if at == nil then
		edits[#edits + 1] = Common.attach(id, behaviour, kind)
	end
	if next(settings) then
		edits[#edits + 1] = Common.configure(id, at or behaviour, settings)
	end
	return at == nil
end
Common.give = give

-- What the looks draw with in a 3D game, each a glowing shape kept out of
-- sight: bright edges, sparks, and the see-through part of a streak.
local DRAWN_WITH = {
	{ setting = "glow", id = "fight-glow", name = "Fight glow", shape = "box", colour = "#ffffffff" },
	{ setting = "spark", id = "fight-spark", name = "Fight spark", shape = "sphere", colour = "#ffffffff" },
	{ setting = "haze", id = "fight-haze", name = "Fight haze", shape = "box", colour = "#ffffff52" },
}

-- Adds the looks: the drawn swings and bursts, and in 3D what they are
-- drawn with. `felt` is what they say of how the fight feels, by setting.
function Common.give_looks(edits, outline, node, id, felt, swing)
	local settings = {}
	local fresh = Common.behaviour(node, Common.LOOKS) == nil
	for key, value in pairs(felt or {}) do
		settings[key] = { number = value }
	end
	-- One colour for its blade and the streak it leaves.
	if swing then
		settings.swing_colour, settings.weapon_colour = { colour = swing }, { colour = swing }
	end
	if fresh and outline.deep then
		for _, one in ipairs(DRAWN_WITH) do
			local kind = one.id
			if not outline.glow and not Common.exists(kind) then
				for _, edit in ipairs({
					{
						edit = "set_material",
						material = kind,
						definition = { name = one.name, type = "basic", colour = one.colour },
					},
					{ edit = "create_object", object = kind, name = one.name, parent = { scene = outline.scene } },
					Common.set(kind, "template", { bool = true }),
					Common.set(kind, "body", { text = "none" }),
					Common.set(kind, "shape", { text = one.shape }),
					Common.set(kind, "material", { material = kind }),
					Common.set(kind, "position", Common.beside(outline, node, 0)),
				}) do
					edits[#edits + 1] = edit
				end
			end
			settings[one.setting] = { object = kind }
		end
		outline.glow = true
	end
	give(edits, node, id, Common.LOOKS_ID, Common.LOOKS, settings)
end

-- A flat game's fighter keeps which way it faces, in the state the engine's
-- own flat walkers use. A game that has none of those yet is given it.
local FACING = {
	label = "Facing",
	fields = {
		x = { label = "Facing across", kind = { kind = "int", min = -1, max = 1 }, default = { int = 1 } },
		y = { label = "Facing up or down", kind = { kind = "int", min = -1, max = 1 }, default = { int = 0 } },
	},
}

function Common.give_facing(edits, outline, node, id)
	if outline.deep or type(node.state) == "table" and node.state.facing then
		return
	end
	local declared = outline.head.state
	if not outline.faces and not (type(declared) == "table" and declared.facing) then
		edits[#edits + 1] = { edit = "declare_state", component = "facing", declaration = FACING }
	end
	outline.faces = true
	edits[#edits + 1] = { edit = "attach_state", object = id, component = "facing" }
end

-- POPUP ----------------------------------------------------------------

-- Writes some of a panel's values and empties the ones `emptied` names,
-- keeping the rest the person set.
function Common.show(panel, values, emptied)
	local state = studio.read_panel({ part = panel })
	state = if type(state) == "table" then state else {}
	for key, value in pairs(values) do
		state[key] = value
	end
	for _, key in ipairs(emptied or {}) do
		state[key] = nil
	end
	studio.write_panel({ part = panel, state = state })
end

-- Puts the combo editor's moves on show under Frame data in Practice, every
-- string of them, held as a fighter of `style` holds them, or with the
-- Weapon they were drawn from, by its id.
function Common.practise(moves, style, weapon)
	local shown = { from = "moves", moves = moves, style = style, holds = weapon, string = "", practice_tab = "frames" }
	Common.show(Common.PANEL, shown, if weapon then nil else { "holds" })
end

return Common
