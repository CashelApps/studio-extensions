-- The battles in the open game, one to a scene: finding a battle's
-- regiments, armies and rules, and the edits that change them. Every tool of
-- the planner works on the plain table `Army.read` answers, so nothing else
-- here knows how a Cashel game keeps its objects.
local Battle = require("game/core")
local Book = require("game/book")
local Json = require("./json")
local Say = require("./say")
local Scene = require("./scene")

local Army = {}

Army.PREFIX = "cashel.huge_battles."
Army.REGIMENT = Army.PREFIX .. "regiment"
Army.BATTLE = Army.PREFIX .. "battle"
Army.COMMANDER = Army.PREFIX .. "commander"
Army.GROUND = Army.PREFIX .. "ground"
Army.HERO = Army.PREFIX .. "hero"
Army.MOST = 4

-- What an army is called in ids, and the colour its banners fly.
Army.WORDS = { "blue", "red", "gold", "green" }
Army.COLOURS = { "#4a90e2ff", "#d9483bff", "#e0a526ff", "#4fa65aff" }
-- The same colours, light enough to read as words on a dark plate.
Army.INKS = { "#8fc1ffff", "#ff9a8fff", "#ffd166ff", "#93e09eff" }
Army.TONES = { "blue", "red", "yellow", "green" }

-- What each part starts with, as its settings in the plugin say. A game's
-- file only holds the ones that were changed.
local START = {
	regiment = {
		kind = "swordsmen", soldiers = 0, army = 1, formation = "line", files = 0, stands = false, general = false,
		arrive = 0, per_figure = 1, fits = false,
	},
	battle = {
		pace = 1, nerve = 1, flank = 1, tire = 1, height = 1, rallies = 2, breaks = 20, luck = 0.35, speed = 1, seed = 1,
		starts = "at_once", world = "auto", routes = true, players_pace = true, own_kinds = "", own_formations = "",
		name_1 = "Blue army", side_1 = 1, plan_1 = "none",
		name_2 = "Red army", side_2 = 2, plan_2 = "advance",
		name_3 = "Gold army", side_3 = 3, plan_3 = "advance",
		name_4 = "Green army", side_4 = 4, plan_4 = "advance",
	},
	commander = { army = 1, tap_orders = true, pan_speed = 40, edge_pan = false, bounds = 300, marks = true },
	ground = { radius = 20, going = 0.6, cover = 0.6 },
}
Army.START = START

-- Which settings are whole numbers, so an edit writes them as one.
local WHOLE = {
	soldiers = true, army = true, files = true, arrive = true, per_figure = true, rallies = true, breaks = true,
	seed = true, side_1 = true, side_2 = true, side_3 = true, side_4 = true, count = true,
}

Army.NO_PARTS = "This game doesn't have the battle parts yet. Take the Huge battles plugin's parts into it first (Customize, Huge battles, Take its parts), then press again."

-- A setting's value as an edit writes it.
local function typed(key: string, value)
	if type(value) == "boolean" then
		return { bool = value }
	elseif type(value) == "number" then
		return if WHOLE[key] then { int = math.floor(value + 0.5) } else { number = value }
	end
	return { text = value }
end

-- Every setting `what` has: those given, and a new one's for the rest.
local function filled(what: string, settings)
	local out = table.clone(START[what])
	for key, value in settings do
		out[key] = value
	end
	return out
end
Army.filled = filled

---------------------------------------------------------------------------
-- Reading the game
---------------------------------------------------------------------------

-- The parts of the scene files read so far.
local chunks = {}

local function chunk_of(path: string, line: number)
	local answer = studio.read_game_file({ path = path, offset = line, limit = 2000 })
	local text = answer.content or ""
	local starts, at, n = {}, 1, 0
	while at do
		n += 1
		starts[n] = at
		local ending = string.find(text, "\n", at, true)
		at = ending and ending < #text and ending + 1 or nil
	end
	local chunk = { text = text, starts = starts, from = answer.from or line, lines = n }
	chunks[path] = chunk
	return chunk
end

-- The object the index says is on `line` of a scene file, as the file has
-- it. The line holds its id, inside its `{`.
local function node_at(path: string, line: number, id: string)
	local want = math.max(1, line - 1)
	local kept = chunks[path]
	for try = 1, 2 do
		local chunk = if try == 1 then kept else chunk_of(path, want)
		local start = chunk and chunk.starts[want - chunk.from + 1]
		if start then
			local open = string.find(chunk.text, "{", start, true)
			local node = open and Json.read(chunk.text, open)
			if type(node) == "table" and node.id == id then
				return node
			end
		end
	end
	return nil
end

-- Every battle the game has, and the scene and the line of its file each is
-- on. A battle is read from there: an army book is too long for a query.
local battles = nil

local function find_battles(): { any }
	if battles then
		return battles
	end
	battles = {}
	local ask: any = { ask = "objects", behaviour = Army.BATTLE, fields = { "behaviours" }, group = false, limit = 200 }
	for _ = 1, 40 do
		local answer = studio.query_game(ask)
		for _, line in answer.objects or answer.groups or {} do
			local id = string.match(line, "^(%S+)")
			local path, at = string.match(line, " (scenes/%S+%.json):(%d+)")
			if id and path then
				table.insert(battles, { id = id, path = path, line = tonumber(at), scene = string.match(path, "([^/]+)%.json$") })
			end
		end
		if not answer.next then
			break
		end
		ask = table.clone(ask)
		ask.cursor = answer.next
	end
	return battles
end

-- Where objects stand in the world, by id, as far as they were read, and
-- the ones this run takes out of the game.
local seen, gone = {}, {}

local function look_up(id: string)
	if gone[id] then
		return nil
	elseif seen[id] then
		return seen[id]
	end
	local ask: any = { name = id, limit = 200 }
	for _ = 1, 20 do
		local answer = studio.query_objects(ask)
		for _, object in answer.objects or {} do
			seen[object.id] = object
		end
		if seen[id] or not answer.next then
			break
		end
		ask = table.clone(ask)
		ask.cursor = answer.next
	end
	return seen[id]
end
Army.look_up = look_up

-- Every object in a scene with the behaviour `kind`, or with one of a kind
-- when it ends in a dot. Each has the ones it matched, with their settings.
local function carrying(kind: string, scene: string?): { any }
	local out = {}
	local ask: any = { behaviour = kind, under = scene, limit = 200 }
	for _ = 1, 400 do
		local answer = studio.query_objects(ask)
		for _, object in answer.objects or {} do
			seen[object.id] = object
			table.insert(out, object)
		end
		if not answer.next then
			break
		end
		ask = table.clone(ask)
		ask.cursor = answer.next
	end
	return out
end

-- A behaviour's settings as plain values: `{ number = 3 }` is 3.
local function plain(settings)
	local out = {}
	for key, value in settings or {} do
		if type(value) == "table" then
			local _, inside = next(value)
			value = inside
		end
		out[key] = value
	end
	return out
end

-- The id a copy of an object was copied from: a copy of a scene has every
-- object of it again as `soldier-2`.
local function original(id: string): string
	local again = 1
	while again > 0 do
		id, again = string.gsub(id, "%-%d+$", "")
	end
	return id
end
Army.original = original

-- The objects of a scene whose ids start with `words`, by the id each was
-- first called.
local kin = {}

local function kin_of(scene: string?, words: string)
	local key = `{scene or ""}/{words}`
	if kin[key] then
		return kin[key]
	end
	local out = {}
	kin[key] = out
	if not scene or Scene.is_new(scene) then
		return out
	end
	local ask: any = { name = words, under = scene, limit = 200 }
	for _ = 1, 40 do
		local answer = studio.query_objects(ask)
		for _, object in answer.objects or {} do
			seen[object.id] = object
			if string.sub(object.id, 1, #words) == words then
				local first = original(object.id)
				if object.id == first or not out[first] then
					out[first] = object.id
				end
			end
		end
		if not answer.next then
			break
		end
		ask = table.clone(ask)
		ask.cursor = answer.next
	end
	return out
end

-- The object a scene has for `id`: that one, or the scene's own copy of it.
local function own(model, id: string): string?
	if model.made[id] then
		return model.made[id]
	end
	if model.copy_of then
		-- The game doesn't have this scene yet: what the one it is copied
		-- from has, it will have again.
		local first = own(model.copy_of, id)
		local copy = first and Army.copied(first, model.scene)
		return if copy and not gone[copy] then copy else nil
	end
	local words = string.match(id, "^%a+_?") or id
	local found = kin_of(model.scene, words)[id]
	return if found and not gone[found] then found else nil
end
Army.own = own

-- The ids this run gave out.
local given = {}

-- An id for a new object: `id` itself, or the first copy of it that is free
-- in the whole game.
function Army.free(id: string): string
	local out, n = id, 1
	while look_up(out) or gone[out] or given[out] do
		n += 1
		out = `{id}-{n}`
	end
	given[out] = true
	return out
end

-- Whether the game is 3D, from the head of its main file.
local function deep(): boolean
	local head = studio.read_game_file({ path = "game.json", limit = 80 }).content or ""
	return string.find(head, '"space"%s*:%s*"3d"') ~= nil
end

-- The battle's own book: the ready-made kinds and formations with the
-- game's own over them.
local function read_book(model)
	local s = model.battle and model.battle.s or START.battle
	model.own_kinds, model.own_kind_order, model.wrong_kinds = Book.kinds_from(s.own_kinds)
	model.own_forms, model.own_form_order, model.wrong_forms = Book.formations_from(s.own_formations)
	model.kinds, model.kind_order = {}, {}
	model.forms, model.form_order = {}, {}
	for _, list in { Book.kind_order, model.own_kind_order } do
		for _, name in list do
			if not model.kinds[name] then
				table.insert(model.kind_order, name)
				model.kinds[name] = Book.kind(name, model.own_kinds)
			end
		end
	end
	for _, list in { Book.formation_order, model.own_form_order } do
		for _, name in list do
			if not model.forms[name] then
				table.insert(model.form_order, name)
				model.forms[name] = Book.formation(name, model.own_forms)
			end
		end
	end
end
Army.read_book = read_book

-- How many soldiers a regiment starts with.
function Army.soldiers(model, r): number
	local kind = model.kinds[Book.name(r.s.kind)]
	return if r.s.soldiers > 0 then r.s.soldiers else kind and kind.soldiers or 100
end

-- The scenes with a battle, in the game's own order: its levels. Each is
-- `{scene, name, battle}`. One list for the whole run, so a level a tool
-- adds is in every model's.
local all_levels = nil

function Army.levels(): { any }
	if all_levels then
		return all_levels
	end
	local by, out = {}, {}
	for _, found in find_battles() do
		by[found.scene] = by[found.scene] or found.id
	end
	for _, one in Scene.all() do
		if by[one.id] then
			table.insert(out, { scene = one.id, name = Scene.name(one.id), battle = by[one.id] })
		end
	end
	all_levels = out
	return out
end

-- The levels read so far, by scene.
local models = {}

-- Puts the levels in the game's order again, after one was added, moved or
-- taken out, and tells every model which it is.
function Army.sort_levels()
	local at = {}
	for i, one in Scene.all() do
		at[one.id] = i
	end
	local levels = Army.levels()
	for i = #levels, 1, -1 do
		if not at[levels[i].scene] then
			table.remove(levels, i)
		end
	end
	table.sort(levels, function(a, b)
		return at[a.scene] < at[b.scene]
	end)
	for _, model in models do
		model.level = nil
		for i, level in levels do
			if level.scene == model.scene then
				model.level = i
			end
		end
	end
end

-- A level's table before anything of its battle is in it.
local function blank(scene: string?): any
	return {
		scene = scene,
		level = nil,
		levels = Army.levels(),
		three_d = deep(),
		has_parts = false,
		battles = 0,
		battle = nil,
		commanders = {},
		regiments = {},
		grounds = {},
		heroes = {},
		groups = {},
		unread = {},
		made = {},
		banners = {},
	}
end

-- Which scene to work on: the one asked for, the one the planner is on, the
-- one the game starts in if it has a battle, or the first that has.
local function choose(levels, asked: string?): string?
	local kept = Say.kept().level
	local start = Scene.start()
	if asked then
		local low = string.lower(asked)
		for i, level in levels do
			if level.scene == asked or string.lower(level.name) == low or `level {i}` == low or tostring(i) == low then
				return level.scene
			end
		end
		for _, one in Scene.all() do
			if one.id == asked or string.lower(Scene.name(one.id)) == low then
				return one.id
			end
		end
		local names = {}
		for i, level in levels do
			names[i] = `{level.scene} ({level.name})`
		end
		error(`There is no level "{Say.cut(asked, 60)}".{if #names > 0 then ` The game has {Say.list(names, 12)}.` else ""}`, 0)
	end
	for _, wanted in { kept, start } do
		for _, level in levels do
			if level.scene == wanted then
				return wanted
			end
		end
	end
	if levels[1] then
		return levels[1].scene
	end
	-- Regiments nobody has a battle for yet are still worth finding.
	local stray = studio.query_game({ ask = "objects", behaviour = Army.REGIMENT, group = false, limit = 1 })
	for _, line in stray.objects or stray.groups or {} do
		return string.match(line, " scenes/(%S+)%.json:%d+") or start
	end
	return start
end

-- One level's battle as the open game has it: the scene `asked` for by its
-- id, its name or its number, or the one the planner is on. Reads see the
-- game as the run started, so a tool that changes it changes this table too.
function Army.read(asked: string?)
	local levels = Army.levels()
	local scene = choose(levels, Say.given(asked))
	if models[scene or ""] then
		return models[scene or ""]
	end
	local model = blank(scene)
	models[scene or ""] = model
	for i, level in levels do
		if level.scene == scene then
			model.level = i
		end
	end
	for _, file in studio.list_game_files({}).files or {} do
		if file.path == `behaviours/{Army.REGIMENT}.json` then
			model.has_parts = true
		end
	end
	for _, found in find_battles() do
		if found.scene ~= scene or gone[found.id] then
			continue
		end
		local node = node_at(found.path, found.line, found.id)
		if not node or type(node.behaviours) ~= "table" then
			table.insert(model.unread, found.id)
			continue
		end
		for id, behaviour in node.behaviours do
			if type(behaviour) == "table" and behaviour.type == Army.BATTLE then
				model.battles += 1
				if not model.battle then
					model.battle = {
						object = found.id, name = node.name or found.id, behaviour = id, scene = scene,
						s = filled("battle", if type(behaviour.settings) == "table" then behaviour.settings else {}),
					}
				end
			end
		end
	end
	local drawn = {}
	for _, object in if scene then carrying("ranks", scene) else {} do
		local ranks = object.behaviours[1]
		drawn[object.id] = { id = ranks.id, s = plain(ranks.settings) }
	end
	for _, object in if scene then carrying(Army.PREFIX, scene) else {} do
		if gone[object.id] then
			continue
		end
		for _, behaviour in object.behaviours do
			local what = string.match(behaviour.kind, "^cashel%.huge_battles%.(%a+)$")
			local entry = { object = object.id, name = object.name, behaviour = behaviour.id, scene = scene } :: any
			if what == "regiment" or what == "ground" or what == "commander" then
				entry.s = filled(what, plain(behaviour.settings))
				local at, turn = object.position, object.rotation
				entry.x, entry.y = at[1], if model.three_d then at[2] else 0
				entry.z = if model.three_d then at[3] else -at[2]
				local tilt, round = math.rad(turn[1]), math.rad(turn[2])
				entry.fx, entry.fz = -math.cos(tilt) * math.sin(round), -math.cos(tilt) * math.cos(round)
				entry.parent = object.parent
				if what == "regiment" then
					entry.ranks = drawn[object.id]
					entry.s.army = math.max(1, math.min(Army.MOST, entry.s.army))
					table.insert(model.regiments, entry)
				elseif what == "ground" then
					table.insert(model.grounds, entry)
				else
					table.insert(model.commanders, entry)
				end
			elseif what == "hero" then
				entry.s = plain(behaviour.settings)
				table.insert(model.heroes, entry)
			end
		end
	end
	read_book(model)
	-- Where new regiments of an army go: beside the ones it has.
	for _, r in model.regiments do
		if r.parent and r.parent.kind == "object" and not model.groups[r.s.army] then
			model.groups[r.s.army] = r.parent.id
		end
	end
	if not model.three_d then
		Army.face_enemies(model.regiments)
	end
	return model
end

-- What the next copy of an object is called: the game's own rule for one. It
-- is found from here as if the game had it already.
function Army.again(id: string): string
	local first, words, n = look_up(id), string.sub(id, 1, 52), 2
	while given[`{words}-{n}`] or look_up(`{words}-{n}`) do
		n += 1
	end
	local copy = `{words}-{n}`
	given[copy] = true
	if first then
		seen[copy] = table.clone(first)
		seen[copy].id = copy
	end
	return copy
end

-- The one copy of an object that a new scene gets.
local copies = {}

function Army.copied(id: string, scene: string): string
	local key = `{scene}/{id}`
	if copies[key] then
		return copies[key]
	end
	copies[key] = Army.again(id)
	return copies[key]
end

-- The table of a level this run adds as the scene `scene`, a copy of
-- `model`'s with the same battle in it.
function Army.copy(model, scene: string)
	local out = blank(scene)
	out.has_parts, out.copy_of = model.has_parts, model
	models[scene] = out
	local function entry(old)
		local new = table.clone(old)
		new.object, new.scene, new.s = Army.copied(old.object, scene), scene, table.clone(old.s)
		if old.parent then
			new.parent = if old.parent.kind == "object"
				then { kind = "object", id = Army.copied(old.parent.id, scene) }
				else { kind = "scene", id = scene }
		end
		if old.ranks then
			new.ranks = { id = old.ranks.id, s = table.clone(old.ranks.s) }
			if type(new.ranks.s.figure) == "string" then
				new.ranks.s.figure = Army.copied(new.ranks.s.figure, scene)
			end
		end
		return new
	end
	for _, list in { "commanders", "regiments", "grounds", "heroes" } do
		for i, old in model[list] do
			out[list][i] = entry(old)
		end
	end
	for army, group in model.groups do
		out.groups[army] = Army.copied(group, scene)
	end
	out.battle, out.battles = entry(model.battle), 1
	table.insert(out.levels, { scene = scene, name = Scene.name(scene), battle = out.battle.object })
	Army.sort_levels()
	read_book(out)
	return out
end

-- The ids of what stands in the model's scene of one sort, which `which`
-- finds in a scene the game has: `Scene.players` and the like. A copy of a
-- scene has the copies of what stands in that one.
function Army.standing(model, which: (string?) -> { string }): { string }
	if model.copy_of then
		local out = {}
		for i, id in Army.standing(model.copy_of, which) do
			out[i] = Army.copied(id, model.scene)
		end
		return out
	end
	return if model.scene and not Scene.is_new(model.scene) then which(model.scene) else {}
end

-- Every level's table, this one's first, in which `same` says yes of it.
function Army.others(model, same: (any) -> boolean): { any }
	local out = { model }
	for _, level in Army.levels() do
		if level.scene ~= model.scene then
			local other = Army.read(level.scene)
			if same(other) then
				table.insert(out, other)
			end
		end
	end
	return out
end

-- A flat object has no turn: each army looks at the middle of the others,
-- as the battle itself has it.
function Army.face_enemies(regiments)
	local sums = {}
	for _, r in regiments do
		local s = sums[r.s.army] or { 0, 0, 0 }
		s[1] += r.x
		s[2] += r.z
		s[3] += 1
		sums[r.s.army] = s
	end
	for army, s in sums do
		local x, z, n = 0, 0, 0
		for other, o in sums do
			if other ~= army then
				x += o[1]
				z += o[2]
				n += o[3]
			end
		end
		local fx, fz = 0, -1
		if n > 0 then
			local dx, dz = x / n - s[1] / s[3], z / n - s[2] / s[3]
			local long = math.sqrt(dx * dx + dz * dz)
			if long > 1e-6 then
				fx, fz = dx / long, dz / long
			end
		end
		for _, r in regiments do
			if r.s.army == army then
				r.fx, r.fz = fx, fz
			end
		end
	end
end

-- The battle's own words for an army.
function Army.name(model, army: number): string
	local s = model.battle and model.battle.s or START.battle
	return s[`name_{army}`]
end

-- Stops a tool when part of the battle couldn't be read, so it never writes
-- over what it didn't see.
function Army.need_read(model)
	if #model.unread > 0 then
		error(`Couldn't read {Say.list(model.unread)} in the scene's file. Check that the game opens, then try again. Nothing changed.`, 0)
	end
end

-- Stops a tool that needs a battle where there is none.
function Army.need_battle(model)
	Army.need_read(model)
	if not model.battle and #model.regiments == 0 then
		error(
			if #model.levels > 0
				then `{Scene.name(model.scene)} has no battle yet. Set one up there first, with set_up_battle, or name a level that has one.`
				else "The game has no battle yet. Set one up first, with the planner's Set up a battle or the set_up_battle tool.",
			0
		)
	end
end

-- Brings the plugin's parts into the game when they aren't there yet.
function Army.take_parts(model)
	if model.has_parts then
		return
	end
	-- A Studio without the call refuses even the asking.
	local has, take = pcall(function()
		return studio.take_own_parts
	end)
	if not (has and type(take) == "function" and (pcall(take, {}))) then
		error(Army.NO_PARTS, 0)
	end
	model.has_parts = true
end

-- The regiments named by `which`: ids, kinds, army names or words such as
-- "blue archers", "army 2", "all", parted by commas.
function Army.pick(model, which: string)
	local out, had = {}, {}
	local function keep(r)
		if not had[r.object] then
			had[r.object] = true
			table.insert(out, r)
		end
	end
	for part in string.gmatch(which, "[^,\n]+") do
		local said = string.match(part, "^%s*(.-)%s*$")
		if said == "" then
			continue
		end
		local before = #out
		for _, r in model.regiments do
			if r.object == said then
				keep(r)
			end
		end
		if #out == before then
			-- Every word has to fit: an army, a kind, a formation or "all".
			local low = " " .. string.gsub(string.lower(said), "[^%w]+", " ") .. " "
			for _, r in model.regiments do
				local army = r.s.army
				local left = low
				local fits = false
				local function drop(words: string)
					local plain = " " .. string.gsub(string.lower(words), "[^%w]+", " ") .. " "
					local at, stop = string.find(left, plain, 1, true)
					if at then
						left = string.sub(left, 1, at) .. string.sub(left, stop)
						fits = true
					end
				end
				if string.lower(r.name) == string.lower(said) then
					keep(r)
					continue
				end
				drop(Army.name(model, army))
				drop(`army {army}`)
				drop(Army.WORDS[army])
				drop(r.s.kind)
				drop(r.s.formation)
				drop("all")
				drop("army")
				drop("regiments")
				if fits and string.match(left, "^%s*$") then
					keep(r)
				end
			end
		end
		if #out == before then
			local names = {}
			for _, r in model.regiments do
				table.insert(names, r.object)
			end
			error(`There is no regiment "{Say.cut(said, 60)}". The game has {Say.list(names, 12)}.`, 0)
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Changing the game
---------------------------------------------------------------------------

local function set(object: string, key: string, value)
	return { edit = "set_setting", target = { on = "object", object = object, key = key }, value = value }
end

local function configure(object: string, behaviour: string, settings)
	local out = {}
	for key, value in settings do
		out[key] = typed(key, value)
	end
	return { edit = "configure_behaviour", object = object, behaviour = behaviour, settings = out }
end
Army.configure = configure

-- Ids the game has or this run gave out, by the words they start with.
local taken = {}

-- A new id: the words, then the first number nobody has.
function Army.new_id(words: string): (string, number)
	local base = Book.name(words)
	if not taken[base] then
		local ids = {}
		local ask: any = { name = base, limit = 200 }
		for _ = 1, 40 do
			local answer = studio.query_objects(ask)
			for _, object in answer.objects or {} do
				ids[object.id] = true
				seen[object.id] = object
			end
			if not answer.next then
				break
			end
			ask = table.clone(ask)
			ask.cursor = answer.next
		end
		taken[base] = ids
	end
	local n = 1
	while taken[base][`{base}_{n}`] and not gone[`{base}_{n}`] do
		n += 1
	end
	local id = `{base}_{n}`
	taken[base][id], gone[id] = true, nil
	return id, n
end

function Army.exists(id: string): boolean
	return look_up(id) ~= nil
end

-- How high the ground is under a place, from the open game's own ground.
-- Regiments' poles are looked through; they have no body anyway.
function Army.ground_y(model, x: number, z: number, otherwise: number?): number
	if not model.three_d then
		return 0
	end
	local ok, hit = pcall(function()
		return studio.cast_ray({
			from = { x = x, y = 2000, z = z },
			toward = { x = 0, y = -1, z = 0 },
			reach = 4000,
			-- A new level's ground is that of the one it is copied from.
			scene = if model.copy_of then model.copy_of.scene else model.scene,
		})
	end)
	if ok and type(hit) == "table" and hit.hit then
		return hit.point.y
	end
	return otherwise or 0
end

local function round(n: number, step: number): number
	return math.floor(n / step + 0.5) * step
end

-- The turn, in degrees, that faces (fx, fz).
function Army.turn_of(fx: number, fz: number): number
	local turn = round(math.deg(math.atan2(-fx, -fz)), 0.1)
	return if turn <= -180 then turn + 360 else turn
end

-- A place on the field as its army's own object has it: a person may have
-- moved, turned or sized the group the regiments hang from.
local function inside(model, r): (number, number, number, number)
	local x, y, z = r.x, if model.three_d then r.y else -r.z, r.z
	local group = r.parent and r.parent.kind == "object" and seen[r.parent.id]
	if not group and r.parent and r.parent.kind == "object" and not given[r.parent.id] then
		group = look_up(r.parent.id)
	end
	if not group then
		return x, y, z, 0
	end
	local at, size = group.position or { 0, 0, 0 }, group.scale or { 1, 1, 1 }
	local turn = if model.three_d and group.rotation then group.rotation[2] or 0 else 0
	local dx, dy, dz = x - at[1], y - at[2], if model.three_d then z - at[3] else 0
	local c, s = math.cos(math.rad(turn)), math.sin(math.rad(turn))
	local function by(n: number, one: number?): number
		return if one and one ~= 0 then n / one else n
	end
	return by(dx * c - dz * s, size[1]), by(dy, size[2]), by(dx * s + dz * c, size[3]), turn
end

-- Where a regiment stands, as edits.
function Army.place_edits(model, r)
	local x, y, z, turn = inside(model, r)
	if not model.three_d then
		return { set(r.object, "position", { vector = { round(x, 0.01), round(y, 0.01) } }) }
	end
	local facing = round((Army.turn_of(r.fx, r.fz) - turn + 180) % 360 - 180, 0.1)
	return {
		set(r.object, "position", { vector3 = { round(x, 0.01), round(y, 0.01), round(z, 0.01) } }),
		set(r.object, "rotation", { vector3 = { 0, facing, 0 } }),
	}
end

-- The banner's pole: a thin box that stands half in the ground, so it shows
-- this much over it.
local POLE, THICK = 8, 0.12

-- The sorts of figure a battle's ranks are drawn with until the game has its
-- own: what each is called, its plain shape and its size.
Army.FIGURES = {
	soldier = { name = "Foot soldier", shape = "capsule", size = { 0.55, 0.9, 0.45 } },
	rider = { name = "Rider", shape = "box", size = { 0.6, 2.3, 2 } },
	beast = { name = "Beast", shape = "box", size = { 2.2, 3, 4 } },
	giant = { name = "Giant", shape = "capsule", size = { 2.6, 3.2, 2.2 } },
	engine = { name = "War engine", shape = "box", size = { 1.4, 1.2, 2.6 } },
}
local SORT = {
	light_cavalry = "rider", heavy_cavalry = "rider", beasts = "beast", giants = "giant", artillery = "engine",
}

-- Which sort of figure a kind is drawn with: a game's own kind goes with
-- the one it is like.
function Army.sort_of(model, kind: string): string
	local name = Book.name(kind)
	for _ = 1, 32 do
		local own = model.own_kinds[name]
		if not own or not own.like or own.like == name then
			break
		end
		name = own.like
	end
	return SORT[name] or "soldier"
end

-- How many soldiers each figure should stand for, for a battle that would
-- draw this many plain shapes and this many of the game's own soldiers.
-- Shapes past about 3,000 aren't drawn; a model with clips can also be shown
-- as a moving picture of itself far off, so there is room for more of them.
function Army.each_stands_for(plain: number, own: number): number
	return math.max(1, math.ceil(plain / 3000), math.ceil((plain + own) / 8000))
end

-- Whether the object a regiment's ranks look like is one of the plain ones.
function Army.is_plain(figure: any): boolean
	if type(figure) ~= "string" then
		return true
	end
	local sort = string.match(original(figure), "^figure_(.+)$")
	return sort ~= nil and Army.FIGURES[sort] ~= nil
end

-- Where a new object goes: the level's scene, which this makes when a game
-- has none yet.
function Army.home(model, edits)
	if not model.scene then
		model.scene = "main"
		table.insert(edits, { edit = "create_scene", scene = "main", name = "Main" })
		Scene.add("main", "Main", 1)
	end
	return { scene = model.scene }
end

-- Which other kinds a kind may borrow its look from, the most alike first.
local ALIKE = {
	militia = { "swordsmen", "spearmen" }, swordsmen = { "heavy_infantry", "militia", "spearmen" },
	spearmen = { "pikemen", "militia", "swordsmen" }, pikemen = { "spearmen" },
	heavy_infantry = { "swordsmen", "spearmen" }, horde = { "militia", "swordsmen" },
	archers = { "crossbowmen", "skirmishers" }, crossbowmen = { "archers" }, skirmishers = { "archers", "militia" },
	gunners = { "riflemen", "crossbowmen" }, riflemen = { "gunners" },
	light_cavalry = { "heavy_cavalry" }, heavy_cavalry = { "light_cavalry" },
}

-- The look a game has made for a kind, if this level has it: its own for
-- that kind in that army (`figure_red_archers`), else one every army wears
-- (`figure_archers`), else that of the kind a game's own is like, else that
-- of the most alike kind, so one kind without a look isn't a plain shape
-- among the game's own soldiers.
function Army.own_figure(model, army: number, kind: string): string?
	local function of(name: string): string?
		return own(model, `figure_{Army.WORDS[army]}_{name}`) or own(model, `figure_{name}`)
	end
	local name = Book.name(kind)
	for _ = 1, 32 do
		local look = of(name)
		if look then
			return look
		end
		local mine = model.own_kinds[name]
		if not mine or not mine.like or mine.like == name then
			break
		end
		name = mine.like
	end
	for _, near in ALIKE[name] or {} do
		local look = of(near)
		if look then
			return look
		end
	end
	return nil
end

-- Whether a look is made for one army, so it has that army's colours in it
-- and none is laid over it. A kind of the game's own may start with a
-- colour's name too (`figure_gold_guard` for the kind gold_guard).
function Army.keeps_colours(model, figure: string): boolean
	local word, rest = string.match(original(figure), "^figure_(%a+)_(.+)$")
	return word ~= nil and table.find(Army.WORDS, word) ~= nil and model.kinds[`{word}_{rest}`] == nil
end

-- The object a kind's ranks look like: the game's own when it has one, else
-- the one for its sort. Adds the edits that make the plain one the first
-- time.
function Army.figure_for(model, army: number, kind: string, edits): string
	local look = Army.own_figure(model, army, kind)
	if look then
		return look
	end
	local sort = Army.sort_of(model, kind)
	local had = own(model, `figure_{sort}`)
	if had then
		return had
	end
	local said = Army.FIGURES[sort]
	local holder = Army.holder(model, "battle_figures", "Battle figures", edits)
	local id = Army.free(`figure_{sort}`)
	table.insert(edits, { edit = "create_object", object = id, name = said.name, parent = { object = holder } })
	table.insert(edits, set(id, "shape", { text = said.shape }))
	table.insert(edits, set(id, "scale", { vector3 = said.size }))
	-- An original the ranks are copied from, out of play itself.
	table.insert(edits, set(id, "template", { bool = true }))
	table.insert(edits, set(id, "body", { text = "none" }))
	table.insert(edits, set(id, "collider", { text = "none" }))
	model.made[`figure_{sort}`] = id
	return id
end

-- The object this level keeps others under, by the id it is first called;
-- made when it has none.
function Army.holder(model, id: string, name: string, edits): string
	local had = own(model, id)
	if not had then
		had = Army.free(id)
		table.insert(edits, { edit = "create_object", object = had, name = name, parent = Army.home(model, edits) })
		model.made[id] = had
	end
	return had
end

-- Which clip each of a block's motions is, and how it stands, for `ranks`.
local SHAPE = { block = "block", wedge = "wedge", ring = "ring", hollow = "square", scatter = "scatter" }

-- A regiment's block as the battle works it out: its kind, its formation, how
-- many files, and half its width and depth.
local function shaped(model, r): any
	local sized = {
		k = model.kinds[Book.name(r.s.kind)] or model.kinds.swordsmen, f = model.forms[Book.name(r.s.formation)] or model.forms.line,
		strength = Army.soldiers(model, r), want_files = r.s.files,
	} :: any
	Battle.shape(sized)
	return sized
end

-- What `ranks` is told so the drawn block matches the regiment. `figure` is
-- a new look for it; whether the army's colour is laid over that goes by the
-- look's name unless `own_colours` says.
local function ranks_settings(model, r, figure: string?, own_colours: boolean?)
	-- They stand as the battle has them, so nobody shifts as it starts.
	local sized = shaped(model, r)
	local kind, form = sized.k, sized.f
	local each = math.max(1, r.s.per_figure)
	local out: any = {
		count = math.max(1, math.min(2000, math.ceil(Army.soldiers(model, r) / each))),
		shape = SHAPE[form.shape] or "block",
		files = math.max(1, math.min(500, math.floor(sized.files / math.sqrt(each) + 0.5))),
		side_gap = round(kind.file * form.spread * math.sqrt(each), 0.01),
		row_gap = round(kind.rank * form.spread * math.sqrt(each), 0.01),
		untidy = if kind.morale >= 100 then 1 elseif form.shape == "scatter" then 0.6 else 0.25,
		reach = math.max(1, math.min(10, 1 + math.floor(math.max(0, kind.reach - 1.5) / kind.rank))),
		walk_speed = kind.walk,
		run_speed = math.max(kind.walk + 0.5, kind.run),
	}
	if own_colours == nil and figure then
		own_colours = Army.keeps_colours(model, figure)
	end
	if own_colours ~= nil then
		out.coloured = not own_colours
		r.ranks.s.coloured = out.coloured
	end
	local edit = configure(r.object, r.ranks.id, out)
	if figure then
		edit.settings.figure = { object = figure }
	end
	return edit
end

-- What a regiment is called until a person names it.
local function usual_name(r, n: any): string
	return `{Say.title(Army.WORDS[r.s.army])} {string.gsub(string.lower(r.s.kind), "_", " ")} {n}`
end

-- The first number no regiment of this level has with that army and kind.
local function new_number(model, r): number
	local names = {}
	for _, other in model.regiments do
		names[other.name] = true
	end
	local n = 1
	while names[usual_name(r, n)] do
		n += 1
	end
	return n
end

-- Each regiment's flag as the game has it, by the regiment's object. A copied
-- level's flags have ids of their own.
local flags = {}

function Army.flags(model): any
	local scene = model.scene
	if not scene or not model.three_d or Scene.is_new(scene) then
		return {}
	elseif flags[scene] then
		return flags[scene]
	end
	local out = {}
	flags[scene] = out
	local ask: any = { name = "_flag", under = scene, limit = 200 }
	for _ = 1, 40 do
		local answer = studio.query_objects(ask)
		for _, object in answer.objects or {} do
			if object.parent.kind == "object" then
				out[object.parent.id] = object
			end
		end
		if not answer.next then
			break
		end
		ask = table.clone(ask)
		ask.cursor = answer.next
	end
	return out
end

-- The banner an army carries once the game has given one of its regiments
-- one of its own, such as a model, in place of the plain flag: which flag to
-- copy, and the colour and size of its pole. A new level takes it from the
-- one it is copied from.
function Army.banner(model, army: number): any
	if model.banners[army] == nil then
		model.banners[army] = false
		local from = model
		while from and not model.banners[army] do
			local has = Army.flags(from)
			for _, r in from.regiments do
				local flag = has[r.object]
				if r.s.army == army and flag and flag.kind ~= "box" and not gone[flag.id] then
					local pole
					for _, object in studio.query_objects({ name = r.object, under = from.scene, fields = { "colour", "scale" }, limit = 200 }).objects or {} do
						pole = if object.id == r.object then object.fields else pole
					end
					model.banners[army] = { flag = flag.id, on = r.object, pole = pole or {} }
					break
				end
			end
			from = from.copy_of
		end
	end
	return model.banners[army] or nil
end

-- Hangs an army's flag on a regiment's pole: a copy of the banner its other
-- regiments carry, or a plain one in the army's colour.
local function hang(model, object: string, army: number, edits)
	local banner = Army.banner(model, army)
	if banner then
		local flag = Army.again(banner.flag)
		table.insert(edits, { edit = "duplicate_objects", objects = { banner.flag } })
		table.insert(edits, { edit = "reparent_objects", objects = { flag }, parent = { object = object } })
		table.insert(edits, { edit = "rename_object", object = flag, name = "Flag" })
		for key, value in banner.pole do
			table.insert(edits, set(object, key, value))
		end
		return
	end
	-- The flag hangs from the pole, so its place and size are in poles.
	local flag = `{object}_flag`
	table.insert(edits, { edit = "create_object", object = flag, name = "Flag", parent = { object = object } })
	table.insert(edits, set(flag, "shape", { text = "box" }))
	table.insert(edits, set(flag, "colour", { colour = Army.COLOURS[army] }))
	table.insert(edits, set(flag, "scale", { vector3 = { 1.7 / THICK, 1.1 / POLE, 0.4 } }))
	table.insert(edits, set(flag, "position", { vector3 = { 0.92 / THICK, 3.4 / POLE, 0 } }))
	table.insert(edits, set(flag, "body", { text = "none" }))
	table.insert(edits, set(flag, "collider", { text = "none" }))
end

-- A new regiment, as edits: `r` holds where it stands, which way it faces
-- and `s`, the settings that differ from the usual. Fills in its ids.
function Army.make(model, r, edits)
	local army = r.s.army
	local base = `{Army.WORDS[army]}_{Book.name(r.s.kind)}`
	-- Long names of a game's own still leave room for what the battle adds.
	local id = Army.new_id(string.sub(base, 1, 40))
	r.object, r.behaviour, r.scene = id, "regiment", model.scene
	r.name = r.name or usual_name(r, new_number(model, r))
	local group = model.groups[army]
	if not group then
		group = Army.holder(model, `{Army.WORDS[army]}_army`, Army.name(model, army), edits)
		model.groups[army] = group
	end
	r.parent = { kind = "object", id = group }
	table.insert(edits, { edit = "create_object", object = id, name = r.name, parent = { object = group } })
	table.insert(edits, set(id, "colour", { colour = Army.COLOURS[army] }))
	if model.three_d then
		table.insert(edits, set(id, "shape", { text = "box" }))
		table.insert(edits, set(id, "scale", { vector3 = { THICK, POLE, THICK } }))
		table.insert(edits, set(id, "body", { text = "none" }))
		table.insert(edits, set(id, "collider", { text = "none" }))
		hang(model, id, army, edits)
	else
		table.insert(edits, set(id, "body", { text = "none" }))
	end
	for _, edit in Army.place_edits(model, r) do
		table.insert(edits, edit)
	end
	table.insert(edits, { edit = "attach_behaviour", object = id, behaviour = "regiment", kind = Army.REGIMENT })
	local changed = {}
	r.s = filled("regiment", r.s)
	if not model.three_d then
		r.s.fits = true
	end
	for key, value in r.s do
		if value ~= START.regiment[key] then
			changed[key] = value
		end
	end
	if next(changed) then
		table.insert(edits, configure(id, "regiment", changed))
	end
	if model.three_d then
		r.ranks = { id = "ranks", s = {} }
		local figure = r.figure or Army.figure_for(model, r.s.army, r.s.kind, edits)
		table.insert(edits, { edit = "attach_behaviour", object = id, behaviour = "ranks", kind = "ranks" })
		table.insert(edits, ranks_settings(model, r, figure, r.own_colours))
		r.ranks.s.figure = figure
	else
		table.insert(edits, Army.flat_size(model, r))
	end
	table.insert(model.regiments, r)
	return r
end

-- How much ground a regiment takes up: half its width and half its depth.
function Army.block(model, r): (number, number)
	local sized = shaped(model, r)
	return sized.hw, sized.hd
end

-- Which way an army looks and where the middle of its front is.
function Army.front_of(model, list): (number, number, number, number)
	local fx, fz = 0, 0
	for _, r in list do
		fx += r.fx
		fz += r.fz
	end
	local long = math.sqrt(fx * fx + fz * fz)
	fx, fz = if long > 0.1 then fx / long else list[1].fx, if long > 0.1 then fz / long else list[1].fz
	local left, right, front = 1e9, -1e9, -1e9
	for _, r in list do
		local hw, hd = Army.block(model, r)
		local u, v = r.x * -fz + r.z * fx, r.x * fx + r.z * fz
		left, right = math.min(left, u - hw), math.max(right, u + hw)
		front = math.max(front, v + hd)
	end
	local u = (left + right) / 2
	return -fz * u + fx * front, fx * u + fz * front, fx, fz
end

-- A flat regiment is as big as its block, across and up the picture.
function Army.flat_size(model, r)
	local hw, hd = Army.block(model, r)
	local fx, fz = math.abs(r.fx), math.abs(r.fz)
	return set(r.object, "size", { vector = { round(2 * (fx * hd + fz * hw), 0.01), round(2 * (fx * hw + fz * hd), 0.01) } })
end

-- Changes a regiment's settings, and what its ranks are told with them.
-- `figure` is a new object for them to look like, or nil for as they were,
-- and `own_colours` whether it keeps its own, or nil to go by its name.
function Army.change(model, r, settings, edits, figure: string?, own_colours: boolean?)
	local changed = {}
	local number = string.match(r.name or "", "%d+$")
	local usual = number ~= nil and r.name == usual_name(r, number)
	for key, value in settings do
		if r.s[key] ~= value then
			changed[key] = value
			r.s[key] = value
		end
	end
	if usual and (changed.army or changed.kind) then
		-- It never had a name of its own, so its new one says what it is.
		r.name = usual_name(r, new_number(model, r))
		table.insert(edits, { edit = "rename_object", object = r.object, name = r.name })
	end
	if next(changed) then
		table.insert(edits, configure(r.object, r.behaviour, changed))
	end
	if changed.army then
		table.insert(edits, set(r.object, "colour", { colour = Army.COLOURS[r.s.army] }))
		-- One that changes sides carries its new army's flag.
		local flag = Army.flags(model)[r.object]
		if flag and flag.kind == "box" and not Army.banner(model, r.s.army) then
			table.insert(edits, set(flag.id, "colour", { colour = Army.COLOURS[r.s.army] }))
		elseif flag then
			table.insert(edits, { edit = "delete_objects", objects = { flag.id } })
			gone[flag.id] = true
			table.insert(edits, set(r.object, "scale", { vector3 = { THICK, POLE, THICK } }))
			hang(model, r.object, r.s.army, edits)
		end
	end
	if model.three_d and r.ranks then
		-- A new kind of soldier looks like its own kind, and one that
		-- changes sides like its new army, unless the game gave this
		-- regiment a look of its own.
		if (changed.kind or changed.army) and not figure then
			local worn = r.ranks.s.figure
			if type(worn) ~= "string" or string.sub(worn, 1, 7) == "figure_" then
				figure = Army.figure_for(model, r.s.army, r.s.kind, edits)
			end
		end
		if figure or own_colours ~= nil or changed.kind or changed.soldiers or changed.formation or changed.files or changed.per_figure then
			table.insert(edits, ranks_settings(model, r, figure, own_colours))
			if figure then
				r.ranks.s.figure = figure
			end
		end
	elseif not model.three_d and r.s.fits and (changed.kind or changed.soldiers or changed.formation or changed.files) then
		table.insert(edits, Army.flat_size(model, r))
	end
	return next(changed) ~= nil or figure ~= nil or own_colours ~= nil
end

-- Draws a regiment as its kind and formation are now, after the army book
-- changed under it.
function Army.refresh(model, r, edits)
	if model.three_d and r.ranks then
		table.insert(edits, ranks_settings(model, r, nil))
	elseif not model.three_d and r.s.fits then
		table.insert(edits, Army.flat_size(model, r))
	end
end

-- Takes a regiment out of the battle. Given `late`, one whose banner new
-- regiments are about to copy goes in there instead, to be taken out last.
function Army.remove(model, r, edits, late: any?)
	local banner = late and Army.banner(model, r.s.army)
	local into = if banner and banner.on == r.object then late else edits
	table.insert(into, { edit = "delete_objects", objects = { r.object } })
	if into ~= late then
		local flag = Army.flags(model)[r.object]
		gone[r.object], gone[if flag then flag.id else `{r.object}_flag`] = true, true
	end
	local at = table.find(model.regiments, r)
	if at then
		table.remove(model.regiments, at)
	end
end

-- Changes the battle's own settings, putting a battle in the scene first
-- when there is none.
function Army.set_battle(model, settings, edits): boolean
	if not model.battle then
		local id = Army.free("battle")
		table.insert(edits, { edit = "create_object", object = id, name = "Battle", parent = Army.home(model, edits) })
		table.insert(edits, { edit = "attach_behaviour", object = id, behaviour = "battle", kind = Army.BATTLE })
		model.battle = { object = id, name = "Battle", behaviour = "battle", scene = model.scene, s = table.clone(START.battle) }
		model.battles = 1
		table.insert(model.levels, { scene = model.scene, name = Scene.name(model.scene), battle = id })
		Army.sort_levels()
		if not model.three_d then
			model.battle.s.world = "two_d"
			table.insert(edits, configure(id, "battle", { world = "two_d" }))
		end
	end
	local changed = {}
	for key, value in settings do
		if model.battle.s[key] ~= value then
			changed[key] = value
			model.battle.s[key] = value
		end
	end
	if next(changed) then
		table.insert(edits, configure(model.battle.object, model.battle.behaviour, changed))
		if changed.own_kinds or changed.own_formations then
			read_book(model)
		end
		return true
	end
	return false
end

-- Everything a tool changed, as one change that one Undo takes back.
function Army.apply(edits, reason: string)
	if #edits > 0 then
		studio.apply_game_edits({ edits = edits, reason = Say.cut(reason, 200) })
	end
end

return Army
