-- The practice ground the pages' live views play on. A view runs its tool
-- on a copy of the game that is thrown away, so this clears the copy's
-- first scene and builds a plain, well-lit ground there with only what the
-- view is about: a hero of the book, straw dummies, a chest, what fell from
-- it. The game itself is never changed.
local Begin = require("./begin")
local Change = require("./change")
local Rules = require("game/rules")
local Script = require("./practice_script")
local Things = require("./things")
local game = require("./game")
local util = require("./util")

local Practice = {}
Practice.__index = Practice

-- What the ground's own things are called in the copy.
local WORLD, MAT, CHEST, HERO, SCRIPT = "practice-world", "practice-mat", "practice-chest", "practice-hero", "practice"
-- The scene that holds what the ground has no place for, and never plays.
local AWAY = "practice-away"
-- The object a view's camera looks at: as wide and deep as what happens.
Practice.MAT = MAT

-- Behaviours a hero keeps on the practice ground, beside the plugin's own:
-- what shows it, moves it, and what its book needs.
local KEPT = { health = true, status = true, stat = true, pack = true, inventory = true }
local function kept(kind: string): boolean
	return KEPT[kind] or string.find(kind, "cashel.skills_loot.", 1, true) ~= nil or string.find(kind, "%.move$") ~= nil or string.find(kind, "anim") ~= nil or string.find(kind, "sprite") ~= nil
end

-- What the practice script remembers, on the mat and on each dummy.
local function whole(label: string, most: number)
	return { label = label, kind = { kind = "int", min = 0, max = most }, default = { int = 0 } }
end
local STATE = {
	label = "Practice",
	fields = { begun = whole("Began", 1000000000), ready = whole("Steps of getting ready", 1000), shown = whole("Health shown", 10000), rocks = whole("Stands up again", 1000000000) },
}

local function put(edits, id: string, key: string, value)
	table.insert(edits, { edit = "set_setting", target = { on = "object", object = id, key = key }, value = value })
end

-- The most health there can be, as a hero's is. More than that makes each
-- hit take less instead.
local MOST_HEALTH = 999

--- The player in the scene the game starts in, or nil.
function Practice.first_player()
	local scene = game.start_scene()
	for _, player in game.players() do
		if player.scene == scene then
			return player
		end
	end
	return nil
end

-- A copy of the game with `book` as its book, with what the window's open
-- forms say in it already. `like` is what a new book's items and effects are
-- like.
local function begin(book, like)
	local B = Rules.read(book:given())
	local self = setmetatable({ B = B, edits = {}, flat = game.flat(), dummies = {}, plan = {} }, Practice)
	local edits = self.edits
	for _, edit in book:edits() do
		table.insert(edits, edit)
	end
	self.scene = game.start_scene()
	if not self.scene then
		self.scene = "main"
		table.insert(edits, { edit = "create_scene", scene = "main", name = "Main" })
	end
	Begin.shared(edits, B, Begin.parts())
	Begin.things(edits, B, like)
	table.insert(edits, { edit = "declare_state", component = "practice", declaration = STATE })
	local player = Practice.first_player() or game.players()[1]
	self.player = player
	self.side_on = self.flat and player ~= nil and self:_has(player, "platformer")
	return self
end

--- Clears the first scene of the copy and lights an empty ground in it.
function Practice.open(book, like)
	local self = begin(book, like)
	self:_clear()
	self:_light()
	return self
end

--- Leaves the copy's scene as it is, for a view of something in the game
--- itself, such as its screens. The hero is the game's own player, so the
--- scene must have one.
function Practice.over(book, like)
	local self = begin(book, like)
	self.stays = true
	self:make({ id = MAT, name = "Practice", set = { visible = false, body = "none" }, keeps = { "practice" } })
	return self
end

function Practice:_has(object, word: string): boolean
	for _, behaviour in object.behaviours do
		if string.find(behaviour.kind, word, 1, true) then
			return true
		end
	end
	return false
end

-- Takes everything out of the scene but what the book's things are copied
-- from and the player who is to be the hero. It goes to a scene that never
-- plays rather than for good, as the game's missions, its situations and its
-- other objects may name any of it.
function Practice:_clear()
	local edits, B = self.edits, self.B
	for _, rule in game.ids_in("rules") do
		table.insert(edits, { edit = "remove_rule", rule = rule })
	end
	-- An AI character needs its body in the scene it is bound to.
	for _, one in game.ids_in("ai_players") do
		table.insert(edits, { edit = "remove_ai_player", player = one })
	end
	local needed = {}
	for _, item in B.items do
		needed[item.id] = true
	end
	for _, buff in B.buffs do
		needed[buff.id] = true
	end
	for _, ability in B.abilities do
		for _, field in { "effect", "object", "burst" } do
			if ability[field] ~= "" then
				needed[ability[field]] = true
			end
		end
	end
	for _, look in Things.looks(self.flat) do
		needed[look.id] = true
	end
	needed["rpg-hits"], needed["rpg-labels"] = true, true
	-- What sits under one of those goes where it goes.
	local moved, home = {}, game.object(Things.HOME)
	local function under(object, id: string): boolean
		while object do
			if object.id == id then
				return true
			end
			object = object.parent
		end
		return false
	end
	local function held(object): boolean
		local one = object.parent
		while one do
			if needed[one.id] then
				return true
			end
			one = one.parent
		end
		return false
	end
	for id in needed do
		local object = game.object(id)
		if object and not (home and under(object, Things.HOME)) and not held(object) then
			table.insert(moved, id)
		end
	end
	table.sort(moved)
	if #moved > 0 then
		table.insert(edits, { edit = "reparent_objects", objects = moved, parent = { object = Things.HOME } })
	end
	if home and (home.scene ~= self.scene or home.parent) then
		table.insert(edits, { edit = "reparent_objects", objects = { Things.HOME }, parent = { scene = self.scene } })
	end
	if self.player and (self.player.scene ~= self.scene or self.player.parent) then
		table.insert(edits, { edit = "reparent_objects", objects = { self.player.id }, parent = { scene = self.scene } })
	end
	local goes = {}
	for _, object in game.objects() do
		local stays = object.id == Things.HOME or needed[object.id] or object == self.player
		if object.scene == self.scene and not object.parent and not stays then
			table.insert(goes, object.id)
		end
	end
	if #goes > 0 then
		table.insert(edits, { edit = "create_scene", scene = AWAY, name = "Not on the practice ground" })
		table.insert(edits, { edit = "reparent_objects", objects = goes, parent = { scene = AWAY } })
	end
end

-- What a flat thing holds is placed in the world, not from what holds it, so
-- a thing that isn't at the middle of the ground takes its parts with it.
local function carry(node, x: number, y: number)
	for _, one in node.holds or {} do
		local at = one.set.position or { 0, 0 }
		one.set.position = { at[1] + x, at[2] + y }
		carry(one, one.set.position[1], one.set.position[2])
	end
end

-- An object at the top of the scene, each of its parts placed from what
-- holds it.
function Practice:make(node)
	if self.flat and node.set.position then
		carry(node, node.set.position[1], node.set.position[2])
	end
	Things.make(self.edits, node, { scene = self.scene })
	return node.id
end

-- How things fall in the game, which the ground keeps: its characters are
-- made to move under it.
function Practice:_falls()
	local falls = nil
	for _, object in game.objects() do
		if object.node.gravity ~= nil and (falls == nil or object.node.world == true) then
			falls = object.node.gravity
		end
	end
	return falls
end

-- A plain ground under an even evening sky: dim enough for light to show,
-- bright enough to see everything by.
function Practice:_light()
	if self.flat then
		self:make({ id = WORLD, name = "Backdrop", set = { world = true, gravity = self:_falls(), shape = "box", size = { 400, 400 }, position = { 0, 0 }, colour = "#3b4554", layer = -10, body = "none" } })
		return
	end
	self:make({
		id = WORLD,
		name = "Practice ground",
		set = {
			world = true,
			gravity = self:_falls(),
			sky_top = "#0b101d",
			sky_horizon = "#46597f",
			sky_bottom = "#1b2434",
			ambient_lux = 5000,
			fog_colour = "#2d3a56",
			fog_near = 16,
			fog_far = 60,
			tone_mapping = "aces_filmic",
			bloom_strength = 0.35,
			bloom_threshold = 1,
		},
	})
	self:make({ id = "practice-sun", name = "Sun", set = { light = "directional", intensity = 34000, light_colour = "#ffe6c4", cast_shadow = true, rotation = { -48, 38, 0 } } })
	self:make({ id = "practice-ground", name = "Ground", set = { shape = "box", scale = { 240, 1, 240 }, position = { 0, -0.5, 0 }, colour = "#303a4d", body = "static" } })
end

--- A mat `wide` and `deep` that a view takes in whole, with what stands on
--- it up to `high`: the bar over a dummy's head when nothing is said. `foot`
--- is how much further down the view reaches, which keeps what is on the mat
--- clear of the Studio's own buttons over the middle of a view's foot.
function Practice:mat(wide: number, deep: number, high: number?, foot: number?)
	self.wide, self.deep, self.high, self.foot = wide, deep, high or 2.35, foot or 0
	if self.flat then
		if self.side_on then
			self:make({ id = MAT, name = "Floor", set = { shape = "box", size = { wide, 0.5 }, position = { 0, -0.25 }, colour = "#6c7a92", layer = 0, body = "fixed" }, keeps = { "practice" } })
			self:make({ id = "practice-floor", name = "Ground", set = { shape = "box", size = { 400, 40 }, position = { 0, -20.02 }, colour = "#2c3441", layer = -2, body = "fixed" } })
		else
			self:make({ id = MAT, name = "Mat", set = { shape = "box", size = { wide, deep }, position = { 0, 0 }, colour = "#4a566a", layer = -5, body = "none" }, keeps = { "practice" } })
			self:make({ id = "practice-edge", name = "Mat's edge", set = { shape = "box", size = { wide + 0.12, deep + 0.12 }, position = { 0, 0 }, colour = "#8d9bb3", layer = -6, body = "none" } })
		end
		return
	end
	self:make({ id = MAT, name = "Mat", set = { shape = "box", scale = { wide, 0.06, deep }, position = { 0, 0.01, 0 }, colour = "#465268", body = "none" }, keeps = { "practice" } })
	for i, z in { -1, 1 } do
		self:make({ id = `practice-edge-{i}`, name = "Mat's edge", set = { shape = "box", scale = { wide, 0.07, 0.07 }, position = { 0, 0.012, z * deep / 2 }, colour = "#c8d2e4", body = "none" } })
	end
	for i, x in { -1, 1 } do
		self:make({ id = `practice-end-{i}`, name = "Mat's edge", set = { shape = "box", scale = { 0.07, 0.07, deep }, position = { x * wide / 2, 0.012, 0 }, colour = "#c8d2e4", body = "none" } })
	end
end

-- Parts of something built of plain shapes, `{ shape, x, y, z, wide, high,
-- deep, colour, turn }` from its foot, flat or in 3D.
local function built(of: string, parts, flat: boolean, layer: number?)
	local out = {}
	for i, part in parts do
		local shape, x, y, z, wide, high, deep, colour, turn = table.unpack(part, 1, 9)
		local set
		if flat then
			set = { shape = if shape == "box" then "box" else "ball", position = { x, y }, size = { wide, high }, colour = colour, layer = (layer or 4) + (if z > 0 then 1 else 0), body = "none" }
			if turn then
				set.rotation = turn
			end
		else
			set = { shape = shape, position = { x, y, z }, scale = { wide, high, deep }, colour = colour, body = "none" }
			if turn then
				set.rotation = { 0, 0, turn }
			end
		end
		table.insert(out, { id = `{of}-{i}`, name = `Part {i}`, set = set })
	end
	return out
end

-- Where each of those parts stands from its foot, for the practice script: in
-- a flat game a part doesn't follow what holds it, so it is moved itself.
local function stands(parts)
	local out = {}
	for _, part in parts do
		table.insert(out, { part[2], part[3] })
	end
	return out
end

local WOOD, DARK, STRAW, SACK = "#8a5f3d", "#5b3d27", "#dcb566", "#cfae7a"
-- A straw practice dummy, from its foot up. `sash` tells friends from foes.
local function straw(sash: string)
	return {
		{ "box", 0, 0.05, 0, 0.95, 0.1, 0.2, DARK },
		{ "box", 0, 0.05, 0, 0.2, 0.1, 0.95, DARK },
		{ "box", 0, 0.5, 0, 0.13, 1, 0.13, WOOD },
		{ "box", 0, 1.42, 0, 1.3, 0.11, 0.11, WOOD },
		{ "sphere", -0.5, 1.42, 0.01, 0.3, 0.24, 0.24, STRAW },
		{ "sphere", 0.5, 1.42, 0.01, 0.3, 0.24, 0.24, STRAW },
		{ "sphere", 0, 1.17, 0.01, 0.66, 0.92, 0.5, STRAW },
		{ "box", 0, 0.92, 0.02, 0.6, 0.09, 0.47, sash },
		{ "sphere", 0, 1.26, 0.2, 0.36, 0.36, 0.12, "#f2ead9" },
		{ "sphere", 0, 1.26, 0.22, 0.22, 0.22, 0.12, sash },
		{ "sphere", 0, 1.83, 0.01, 0.42, 0.44, 0.4, SACK },
		{ "box", 0, 1.63, 0.01, 0.26, 0.06, 0.26, DARK },
	}
end

-- A plain hero for a game that has no player yet, from its foot up. It faces
-- -Z, as a character does.
local TUNIC, SLEEVE, CAPE, LEATHER, SKIN, HAIR = "#4a7cc7", "#3f6cb0", "#2c4470", "#4b3526", "#e0b08a", "#4d3427"
local FIGURE = {
	{ "box", -0.12, 0.09, -0.04, 0.2, 0.18, 0.34, LEATHER },
	{ "box", 0.12, 0.09, -0.04, 0.2, 0.18, 0.34, LEATHER },
	{ "capsule", -0.12, 0.5, 0, 0.21, 0.42, 0.21, "#39435a" },
	{ "capsule", 0.12, 0.5, 0, 0.21, 0.42, 0.21, "#39435a" },
	{ "capsule", 0, 1.08, 0, 0.54, 0.42, 0.38, TUNIC },
	{ "box", 0, 0.88, 0, 0.5, 0.08, 0.38, LEATHER },
	{ "capsule", -0.34, 1.14, 0, 0.17, 0.34, 0.17, SLEEVE, -10 },
	{ "capsule", 0.34, 1.14, 0, 0.17, 0.34, 0.17, SLEEVE, 10 },
	{ "sphere", -0.4, 0.8, 0, 0.16, 0.16, 0.16, SKIN },
	{ "sphere", 0.4, 0.8, 0, 0.16, 0.16, 0.16, SKIN },
	{ "sphere", 0, 1.66, 0, 0.34, 0.4, 0.35, SKIN },
	{ "sphere", 0, 1.72, 0.05, 0.38, 0.36, 0.37, HAIR },
	{ "box", 0, 1.0, 0.22, 0.48, 0.96, 0.05, CAPE },
}

-- A bar over something's head that the practice script fills.
local function bar(of: string, high: number, flat: boolean, colour: string)
	local function part(id, wide, tall, deep, paint, z)
		local set = if flat
			then { shape = "box", size = { wide, tall }, position = { 0, high }, colour = paint, layer = 20 + z, body = "none" }
			else { shape = "box", scale = { wide, tall, deep }, position = { 0, high, z * 0.02 }, colour = paint, body = "none", cast_shadow = false, material = Practice.BAR, material_tint = paint }
		return { id = id, name = "Health", set = set }
	end
	return { part(`{of}-bar`, 1.18, 0.17, 0.02, "#161b24", 0), part(`{of}-fill`, 1.1, 0.1, 0.02, colour, 1) }
end
Practice.BAR = "practice-bar"

--- Stands a straw dummy with its foot at a place: a foe, or with `friend`
--- one of the hero's own to help. It has `health` points and starts each
--- turn with `begins` of them.
function Practice:dummy(x: number, y: number, how)
	local n = #self.dummies + 1
	local id = `practice-dummy-{n}`
	local sash = if how.friend then "#4f9be8" else "#d9493f"
	local flat = self.flat
	local pivot = {
		id = `{id}-post`,
		name = "Post",
		set = if flat then { visible = false, position = { 0, -1 }, body = "none" } else { position = { 0, -1, 0 }, body = "none", rotation = { 0, how.turn or -28, 0 } },
		holds = built(`{id}-part`, straw(sash), flat, 4),
	}
	local holds = { pivot }
	for _, part in bar(id, 1.42, flat, if how.friend then "#6fc3ff" else "#ff4d3f") do
		table.insert(holds, part)
	end
	local health = math.max(1, math.floor(how.health + 0.5))
	self:make({
		id = id,
		name = if how.friend then "Straw friend" else "Straw dummy",
		set = if flat
			then { visible = false, position = { x, y + 1 }, size = { 0.9, 1.9 }, body = "fixed", layer = 4 }
			else { position = { x, 1, y }, body = "static", collider = "box", collider_size = { 0.7, 2, 0.6 } },
		does = {
			{ "health", "health", { most = math.min(health, MOST_HEALTH), when_out = "stay" } },
			-- What an ability leaves on whoever it strikes shows on it too.
			{ "status", "status", { damage_taken = math.clamp(math.floor(100 * MOST_HEALTH / health + 0.5), 1, 100) } },
		},
		keeps = if how.friend then { "practice", "rpg" } else { "practice" },
		holds = holds,
	})
	if flat then
		self.plan.straw = stands(straw(sash))
	end
	table.insert(self.dummies, { id = id, friend = how.friend == true, begins = how.begins or 1, turn = how.turn or -28 })
	return id
end

-- A wooden chest, from its foot up, and its lid from the hinge.
local BAND, GOLD = "#3f434d", "#e9b949"
local BOX = {
	{ "box", 0, 0.31, 0, 1.3, 0.62, 0.8, WOOD },
	{ "box", -0.5, 0.31, 0.01, 0.12, 0.64, 0.82, BAND },
	{ "box", 0.5, 0.31, 0.01, 0.12, 0.64, 0.82, BAND },
	{ "box", 0, 0.05, 0.01, 1.34, 0.1, 0.84, DARK },
	{ "box", 0, 0.48, 0.42, 0.2, 0.22, 0.06, GOLD },
}
local LID = {
	{ "box", 0, 0.12, 0.4, 1.34, 0.24, 0.84, "#9c6d47" },
	{ "box", 0, 0.26, 0.4, 1.2, 0.1, 0.6, "#9c6d47" },
	{ "box", -0.5, 0.16, 0.41, 0.12, 0.34, 0.86, BAND },
	{ "box", 0.5, 0.16, 0.41, 0.12, 0.34, 0.86, BAND },
	{ "box", 0, 0.05, 0.84, 0.16, 0.14, 0.05, GOLD },
}

-- What a flat chest shows over its box while its lid is up.
local INSIDE = {
	{ "box", 0, 0.72, 0, 1.2, 0.4, 0, "#2a1c12" },
	{ "box", 0, 0.66, 0, 1.06, 0.26, 0, "#ffcf6a" },
	{ "box", 0, 0.62, 0, 1.06, 0.1, 0, "#fff0c2" },
}

--- Stands a chest with its foot at a place, facing the viewer.
function Practice:chest(x: number, y: number)
	local flat = self.flat
	self:make({
		id = CHEST,
		name = "Chest",
		set = if flat then { visible = false, position = { x, y }, size = { 1.3, 0.9 }, body = "none", layer = 3 } else { position = { x, 0, y }, body = "none" },
		holds = {
			{ id = `{CHEST}-box`, name = "Box", set = if flat then { visible = false, position = { 0, 0 }, body = "none" } else { position = { 0, 0, 0 }, body = "none" }, holds = built(`{CHEST}-box`, BOX, flat, 3) },
			{ id = `{CHEST}-lid`, name = "Lid", set = if flat then { visible = false, position = { 0, 0.62 }, body = "none" } else { position = { 0, 0.62, -0.4 }, body = "none" }, holds = built(`{CHEST}-lid`, LID, flat, 5) },
		},
	})
	self.plan.chest = if flat then { x, y, 0 } else { x, 0, y }
	self.plan.lid = 0.62
	if flat then
		self.plan.lids = stands(LID)
		self:make({ id = `{CHEST}-inside`, name = "Inside", set = { visible = false, position = { x, y }, body = "none" }, holds = built(`{CHEST}-inside`, INSIDE, true, 1) })
	end
end

-- How high the middle of a character stands over its feet.
local function middle_of(object): number
	local node = object.node
	local size, scale = node.collider_size, node.scale
	local tall = if type(scale) == "table" and type(scale[2]) == "number" then scale[2] else 1
	if type(size) == "table" and type(size[2]) == "number" then
		local offset = node.collider_offset
		return (size[2] / 2 - (if type(offset) == "table" and type(offset[2]) == "number" then offset[2] else 0)) * tall
	end
	return if node.collider == "capsule" or node.shape == "capsule" then tall else tall / 2
end

-- What the practice script needs to know of the hero.
function Practice:_plan_hero(id: string, how)
	self.hero_id = id
	self.plan.hero = {
		id = id,
		class = how.class,
		level = how.level or 1,
		ranks = Rules.pack_ranks(self.B, how.ranks or {}),
		gear = how.gear,
		bag = how.bag,
		along = how.along,
		begins = how.begins,
	}
	return self.plan.hero
end

--- Makes the game's own player the hero of a view, where it stands and as
--- it moves. `how`: `class`, `level`, `ranks`, the `gear` it wears, what is
--- in its `bag` and `along`, how far it is to its next level, from 0 to 1.
--- Answers the player.
function Practice:own_hero(how)
	local object = self.player
	Things.hero(self.edits, self.B, object, { class = how.class, level = how.level, varies = 0, saves = false })
	self:_plan_hero(object.id, how)
	return object
end

-- Leaves the player only what a hero needs: what else it does is about the
-- rest of its game, which isn't here.
function Practice:_strip(object)
	if object.node.script then
		table.insert(self.edits, { edit = "use_script", object = object.id })
	end
	for _, id in util.keys(object.behaviours) do
		if not kept(object.behaviours[id].kind) then
			table.insert(self.edits, { edit = "detach_behaviour", object = object.id, behaviour = id })
			object.behaviours[id] = nil
		end
	end
end

--- Stands the hero with its feet at a place, facing the dummies: the
--- game's own player, or a plain figure in a game with none yet. `how`:
--- `class`, `level`, `ranks`, `begins` (its share of health) and `turn`.
function Practice:hero(x: number, y: number, how)
	local edits, B, flat = self.edits, self.B, self.flat
	local object, high = self.player, 1
	if object then
		self:_strip(object)
		high = if flat then 0 else middle_of(object)
		local size = object.node.size
		if flat and self.side_on then
			high = (if type(size) == "table" and type(size[2]) == "number" then size[2] else 1) / 2
		end
	else
		object = { id = HERO, name = "Hero", player = true, behaviours = {}, state = {} }
		self:make({
			id = HERO,
			name = "Hero",
			set = if flat
				then { player = 1, shape = "ball", size = { 1, 1 }, body = "fixed", colour = "#6f9bd8", layer = 5 }
				else { player = 1, body = "kinematic", collider = "capsule", collider_size = { 0.6, 1.8, 0.6 } },
			holds = if flat
				then nil
				else { { id = "practice-figure", name = "Figure", set = { position = { 0, -0.9, 0 }, body = "none" }, holds = built("practice-figure", FIGURE, false) } },
		})
		high = if flat then 0 else 0.9
	end
	Things.hero(edits, B, object, { class = how.class, level = how.level, varies = 0, tough = 100, fierce = 100, saves = false })
	local place = if flat then { x, y + high } else { x, high + 0.04, y }
	put(edits, object.id, "position", place)
	if not flat then
		-- A character faces -Z as it is made, and the dummies stand to its
		-- right.
		put(edits, object.id, "rotation", { 0, how.turn or -90, 0 })
	end
	local plan = self:_plan_hero(object.id, how)
	plan.at = if flat then { place[1], place[2], 0 } else place
	plan.turn = how.turn or -90
	return object
end

--- Leaves the game's player out of a view that isn't about them: a long way
--- off on the same ground, behind whoever looks.
function Practice:aside()
	local object = self.player
	if not object then
		return
	end
	self:_strip(object)
	local high = 0
	if not self.flat then
		high = middle_of(object) + 0.04
	elseif self.side_on then
		local size = object.node.size
		high = (if type(size) == "table" and type(size[2]) == "number" then size[2] else 1) / 2
	end
	put(self.edits, object.id, "position", if not self.flat then { 0, high, 90 } elseif self.side_on then { -90, high } else { 0, -90 })
end

-- How a view looks down on the ground: a little to one side, so things
-- stand out from what is behind them.
local TURNED, TILTED = 7, -19

--- Where a view of the ground starts: near enough for the mat, and what
--- stands on it, to fill the picture. It looks from a little to one side
--- unless `straight`.
function Practice:look(straight: boolean?)
	local x, z, foot = self.wide / 2, self.deep / 2, self.foot
	if not self.flat then
		return { min = { -x, -foot, -z }, max = { x, self.high, z }, yaw = if straight then 0 else TURNED, pitch = TILTED }
	elseif self.side_on then
		return { min = { -x, -0.5 - foot }, max = { x, self.high } }
	end
	return { min = { -x, -z - foot }, max = { x, z } }
end

--- A camera of the ground's own, for a view that looks through the game's.
function Practice:_camera()
	if self.flat then
		self:make({ id = "practice-camera", name = "Camera", set = { camera = true, position = { 0, if self.side_on then 1.6 else 0 }, visible = false } })
		return
	end
	local far = math.max((self.wide or 8) * 0.95, (self.deep or 6) * 1.2, 5)
	self:make({ id = "practice-camera", name = "Camera", set = { camera = true, fov = 40, auto_exposure = false, exposure = 13.2, position = { far * 0.12, 1 + far * 0.42, far }, rotation = { -20, 7, 0 } } })
end

-- A value as the script's own Luau.
local function written(value): string
	if type(value) == "table" then
		local out = {}
		if #value > 0 then
			for _, one in value do
				table.insert(out, written(one))
			end
		else
			for _, key in util.keys(value) do
				table.insert(out, `[{string.format("%q", key)}] = {written(value[key])}`)
			end
		end
		return `\{ {table.concat(out, ", ")} }`
	elseif type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end
Practice.written = written

--- Puts it all in the copy, with the script that plays `plan` on it.
--- Answers what a view shows: the ground's objects.
function Practice:finish(plan)
	local edits = self.edits
	for key, value in plan do
		self.plan[key] = value
	end
	self.plan.dummies = self.dummies
	if not self.stays then
		self:_camera()
	end
	if not self.flat then
		table.insert(edits, 1, { edit = "set_material", material = Practice.BAR, definition = { name = "Health bar", type = "basic", colour = "#ffffffff" } })
	end
	table.insert(edits, { edit = "replace_script", script = SCRIPT, source = (string.gsub(Script, "%-%-PLAN%-%-", function()
		return written(self.plan)
	end)) })
	table.insert(edits, { edit = "set_rule", rule = SCRIPT, definition = { name = "Practice", order = 0, script = SCRIPT } })
	studio.apply_game_edits({ edits = edits, reason = "Skills and Loot lays out a practice ground" })
	local shown = if self.stays then {} else { MAT }
	if self.hero_id then
		table.insert(shown, self.hero_id)
	end
	for _, dummy in self.dummies do
		table.insert(shown, dummy.id)
	end
	return shown
end

return Practice
