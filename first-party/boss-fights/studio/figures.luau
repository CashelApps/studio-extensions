-- Bodies for new fighters: a few plain shapes each stands in until the game
-- gives it a model or a sprite. In 3D the first is the capsule it walks as,
-- 1 wide and 2 tall before `size`, facing -z, and the rest are held by it.
-- In a flat game it is a box, `flat` wide and tall in metres, and the fighter
-- itself draws the rest over it, as nothing there moves with what holds it.
local Game = require("./game")
local Places = require("./places")

local Figures = {}

local BODIES = {
	giant = {
		size = 1.5, colour = "#4b5260", flat = { 1.7, 2.3 },
		parts = {
			{ "box", 0, 0.42, 0, 1.25, 0.8, 0.8, "#59616f" }, { "box", 0, 0.94, -0.08, 0.5, 0.42, 0.5, "#6d7686" },
			{ "box", 0, 0.94, -0.35, 0.34, 0.07, 0.04, "#ffb14a", true },
			{ "box", -0.82, 0.55, 0, 0.42, 0.5, 0.62, "#6d7686" }, { "box", 0.82, 0.55, 0, 0.42, 0.5, 0.62, "#6d7686" },
			{ "box", -0.84, -0.1, -0.1, 0.3, 0.95, 0.34, "#4b5260" }, { "box", 0.84, -0.1, -0.1, 0.3, 0.95, 0.34, "#4b5260" },
			{ "box", 0.86, -0.42, -0.85, 0.26, 0.26, 1.5, "#8a93a3" },
		},
	},
	beast = {
		size = 1.25, colour = "#5a3b2e", flat = { 2.2, 1.5 },
		parts = {
			{ "box", 0, -0.12, 0.25, 0.95, 0.78, 1.7, "#6b4637" }, { "box", 0, 0.18, -0.85, 0.66, 0.6, 0.66, "#7a5141" },
			{ "box", 0, 0.06, -1.25, 0.42, 0.3, 0.3, "#4a2f25" },
			{ "sphere", -0.2, 0.32, -1.16, 0.12, 0.12, 0.12, "#ffd34d", true }, { "sphere", 0.2, 0.32, -1.16, 0.12, 0.12, 0.12, "#ffd34d", true },
			{ "box", 0, 0.42, 0.2, 0.16, 0.5, 1.2, "#c9b48a" },
			{ "box", -0.34, -0.72, -0.35, 0.24, 0.56, 0.24, "#4a2f25" }, { "box", 0.34, -0.72, -0.35, 0.24, 0.56, 0.24, "#4a2f25" },
			{ "box", -0.34, -0.72, 0.85, 0.24, 0.56, 0.24, "#4a2f25" }, { "box", 0.34, -0.72, 0.85, 0.24, 0.56, 0.24, "#4a2f25" },
		},
	},
	robed = {
		size = 1.15, colour = "#3a2b52", flat = { 1.1, 2 },
		parts = {
			{ "box", 0, -0.55, 0, 0.95, 0.9, 0.95, "#4a3768" }, { "box", 0, 0.2, 0, 0.8, 0.7, 0.55, "#5b4580" },
			{ "sphere", 0, 0.82, 0, 0.62, 0.66, 0.62, "#2a1f3d" },
			{ "sphere", -0.12, 0.84, -0.27, 0.1, 0.1, 0.1, "#ff8a3d", true }, { "sphere", 0.12, 0.84, -0.27, 0.1, 0.1, 0.1, "#ff8a3d", true },
			{ "box", 0.62, 0.05, -0.35, 0.07, 1.9, 0.07, "#b89a63" }, { "sphere", 0.62, 1.08, -0.35, 0.3, 0.3, 0.3, "#ff8a3d", true },
		},
	},
	engine = {
		size = 1.6, colour = "#39444a", flat = { 2.4, 2.4 },
		parts = {
			{ "sphere", 0, -0.86, 0, 2, 0.6, 2, "#2d363b" }, { "box", 0, -0.12, 0, 1.05, 0.8, 1.05, "#4b5a61" },
			{ "sphere", 0, 0.62, 0, 0.95, 0.95, 0.95, "#5f7079" }, { "sphere", 0, 0.62, -0.32, 0.42, 0.42, 0.42, "#6fe3ff", true },
			{ "box", -0.72, -0.1, 0, 0.22, 0.9, 0.3, "#b0792f" }, { "box", 0.72, -0.1, 0, 0.22, 0.9, 0.3, "#b0792f" },
		},
	},
	knight = {
		size = 1.05, colour = "#5b6270", flat = { 0.95, 1.8 },
		parts = {
			{ "box", 0, 0.22, 0, 0.82, 0.78, 0.46, "#8b94a6" }, { "box", 0, 0.86, 0, 0.4, 0.44, 0.44, "#a4adbd" },
			{ "box", 0, 0.88, -0.22, 0.3, 0.06, 0.04, "#8fe3ff", true }, { "box", 0, 1.16, 0.06, 0.08, 0.26, 0.5, "#b3283a" },
			{ "box", 0, 0.05, 0.28, 0.76, 1.3, 0.05, "#b3283a" },
			{ "box", 0.52, 0, -0.75, 0.07, 0.12, 1.5, "#dfe7f2" }, { "box", 0.52, 0, 0.02, 0.1, 0.12, 0.36, "#b0792f" },
		},
	},
	soldier = {
		size = 0.92, colour = "#5a5148", flat = { 0.8, 1.5 },
		parts = {
			{ "box", 0, 0.18, 0, 0.74, 0.7, 0.44, "#7a6d5f" }, { "box", 0, 0.8, 0, 0.4, 0.38, 0.4, "#a08f7c" },
			{ "box", 0, 0.82, -0.2, 0.26, 0.05, 0.04, "#ff7a4a", true },
			{ "box", 0.48, 0, -0.5, 0.07, 0.1, 1, "#c8ccd2" }, { "box", -0.5, 0.05, -0.28, 0.1, 0.72, 0.56, "#6a4a36" },
		},
	},
	archer = {
		size = 0.88, colour = "#46543c", flat = { 0.75, 1.5 },
		parts = {
			{ "box", 0, 0.16, 0, 0.66, 0.7, 0.4, "#5f7350" }, { "sphere", 0, 0.82, 0, 0.46, 0.46, 0.46, "#46543c" },
			{ "box", 0, 0.82, -0.21, 0.24, 0.05, 0.04, "#d8ff6a", true },
			{ "box", 0.42, 0.1, -0.45, 0.06, 1.2, 0.06, "#8a6a3f" }, { "box", -0.12, 0.2, 0.3, 0.2, 0.7, 0.18, "#8a6a3f" },
		},
	},
	critter = {
		size = 0.62, colour = "#5b2f45", flat = { 0.85, 0.7 },
		parts = {
			{ "sphere", 0, -0.35, 0, 1.15, 0.95, 1.3, "#7a3f5d" },
			{ "sphere", -0.22, -0.18, -0.52, 0.2, 0.2, 0.2, "#ffe14d", true }, { "sphere", 0.22, -0.18, -0.52, 0.2, 0.2, 0.2, "#ffe14d", true },
			{ "box", -0.52, -0.75, 0, 0.14, 0.5, 0.14, "#3f1f30" }, { "box", 0.52, -0.75, 0, 0.14, 0.5, 0.14, "#3f1f30" },
		},
	},
}
Figures.BODIES = BODIES

-- How far its middle stands above the ground.
function Figures.stands(look, body, size)
	local shape = BODIES[body] or BODIES.soldier
	if look.three_d then
		return shape.size * size
	elseif look.world == "side" then
		return shape.flat[2] * size / 2
	end
	return 0
end

-- The same of an object as its scene writes it. A plain body's place is its
-- middle; a model's is wherever the model has it, mostly between its feet.
local function rests(look, node)
	local body = look.three_d and node.scale or node.size
	local tall = type(body) == "table" and tonumber(body[2]) or 1
	if not look.three_d then
		return tall / 2
	end
	local model = type(node.bind) == "table" and node.bind.model
	return type(model) == "string" and -Game.lowest(model) * tall or tall
end
Figures.rests = rests

-- How tall a fighter is, by the model or the plain body it wears.
function Figures.tall(look, node)
	local body = look.three_d and node.scale or node.size
	local tall = type(body) == "table" and tonumber(body[2]) or 1
	local model = look.three_d and type(node.bind) == "table" and node.bind.model
	if type(model) == "string" then
		return Game.model(model).tall * tall
	end
	return look.three_d and tall * 2 or tall
end

-- Stands a 3D fighter that got a model on the model's own feet, where it
-- still stood as its plain body did. One the person moved since stays put.
function Figures.on_its_feet(edits, look, id)
	local one = Game.object(id)
	local node = Game.node(one)
	if not node or not look.three_d or not one.y or type(node.bind) ~= "table" or not node.bind.model then
		return
	end
	local was = type(node.scale) == "table" and tonumber(node.scale[2]) or 1
	local under = Game.ground(look, one.x, one.y, one.z, id) or one.y - was
	if math.abs(one.y - under - was) < 0.1 + was * 0.2 then
		edits[#edits + 1] = Game.at(look, id, one.x, math.floor((under + rests(look, node)) * 1000 + 0.5) / 1000, one.z)
	end
end

-- Turns a new 3D fighter at `x, z` to the first player.
local function faces(edits, look, id, x, z)
	local player = look.three_d and look.players[1]
	if player and player.x and player.z and (player.x ~= x or player.z ~= z) then
		local yaw = math.deg(math.atan2(x - player.x, z - player.z))
		edits[#edits + 1] = Game.set(id, "rotation", { vector3 = { 0, math.floor(yaw * 10 + 0.5) / 10, 0 } })
	end
end

local function part(edits, look, id, parent, name, shape, x, y, z, wide, tall, deep, colour, glows)
	edits[#edits + 1] = Game.create(id, name, { object = parent })
	edits[#edits + 1] = Game.at(look, id, x, y, z)
	edits[#edits + 1] = Game.sized(look, id, wide, tall, deep)
	edits[#edits + 1] = Game.set(id, "colour", { colour = colour .. "ff" })
	edits[#edits + 1] = Game.set(id, "body", { text = "none" })
	edits[#edits + 1] = Game.set(id, "shape", { text = shape })
	if glows then
		edits[#edits + 1] = Game.set(id, "glow_strength", { number = 0.7 })
	end
end

-- Everything an object holds, by id.
function Figures.holds(id)
	local out = {}
	for i, one in ipairs(Game.ask({ under = id, fields = {} })) do
		out[i] = one.id
	end
	return out
end

-- The parts of a fighter as its behaviour lists them, so that they leave with
-- it: whose they are, then each, short where its id goes on from the
-- fighter's own.
function Figures.parts_text(id, parts)
	if #parts == 0 then
		return ""
	end
	local words, long = { id .. ":" }, #id + 1
	for _, part in ipairs(parts) do
		local word = string.sub(part, 1, #id + 1) == id .. "-" and string.sub(part, #id + 1) or part
		long += #word + 1
		if long > 2000 then
			break
		end
		words[#words + 1] = word
	end
	return table.concat(words, " ")
end

-- The ids that text lists, when it is that fighter's own.
function Figures.parts_listed(id, text)
	local out = {}
	local whose, rest = string.match(text or "", "^([^%s:]+):(.*)$")
	if whose == id then
		for word in string.gmatch(rest, "%S+") do
			out[string.sub(word, 1, 1) == "-" and id .. word or word] = true
		end
	end
	return out
end

-- Makes a fighter's object. `one` has its `id`, `name`, `body`, `size`,
-- `x, y, z` (the ground it stands on), `template`, and what its behaviour is
-- set to: `sheet`, `fight`, `stands` and `health`.
function Figures.make(edits, look, one)
	local id = one.id
	local shape = BODIES[one.body] or BODIES.soldier
	local size = one.size or 1
	local lift = Figures.stands(look, one.body, size)
	edits[#edits + 1] = Game.create(id, one.name, { scene = look.scene })
	if one.template then
		edits[#edits + 1] = Game.set(id, "template", { bool = true })
	end
	edits[#edits + 1] = Game.at(look, id, one.x, one.y + lift, one.z)
	edits[#edits + 1] = Game.set(id, "colour", { colour = shape.colour .. "ff" })
	if look.three_d then
		local s = shape.size * size
		edits[#edits + 1] = Game.set(id, "shape", { text = "capsule" })
		edits[#edits + 1] = Game.set(id, "body", { text = "kinematic" })
		edits[#edits + 1] = Game.sized(look, id, s, s, s)
		Game.behave(edits, id, "move", "character.move", { facing = { text = "movement" } })
		local parts = {}
		for i, p in ipairs(shape.parts) do
			parts[i] = id .. "-part-" .. i
			part(edits, look, parts[i], id, "Part " .. i, p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[8], p[9])
		end
		if not one.template then
			one.parts = Figures.parts_text(id, parts)
			faces(edits, look, id, one.x, one.z)
		end
	else
		local wide, tall = shape.flat[1] * size, shape.flat[2] * size
		edits[#edits + 1] = Game.set(id, "body", { text = "dynamic" })
		edits[#edits + 1] = Game.set(id, "fixed_rotation", { bool = true })
		edits[#edits + 1] = Game.sized(look, id, wide, tall)
		one.drawn = BODIES[one.body] and one.body or "soldier"
	end
	Figures.fights(edits, id, nil, one)
end

-- Gives an object the behaviours that make it fight. `node` is the object as
-- it is, or nil for a new one.
function Figures.fights(edits, id, node, one)
	local had = node and Game.carries(node, "health")
	Game.behave(edits, id, "health", "health", {
		most = { int = math.max(1, math.min(999, math.floor((one.health or 50) + 0.5))) }, safe_time = { number = 0 },
	}, had)
	local settings = { sheet = { text = one.sheet }, fight = { text = one.fight or "" } }
	if one.stands ~= nil then
		settings.moves = { text = one.stands and "stands" or "walks" }
	end
	if one.drawn then
		settings.body = { text = one.drawn }
	end
	if one.parts then
		settings.parts = { text = one.parts }
	end
	Game.behave(edits, id, "fighter", Game.FIGHTER, settings, node and Game.carries(node, Game.FIGHTER))
end

---------------------------------------------------------------------------
-- Copies
---------------------------------------------------------------------------

-- The body a new fighter of a role stands in.
Figures.OF = { boss = "giant", elite = "knight", soldier = "soldier", shooter = "archer", helper = "critter" }

-- An object that fights by a sheet already, its template before one that is
-- in play, or nil.
function Figures.source(sheet)
	local found
	for _, one in ipairs(Game.placed(Game.FIGHTER)) do
		if one.settings.sheet == sheet then
			if one.template then
				return one
			end
			found = found or one
		end
	end
	return found
end

-- The first free number after an object's id, which is what its copy goes by.
function Figures.next_id(id, taken)
	local word = string.sub(id, 1, 52)
	local used = {}
	for _, one in ipairs(Game.ask({ name = word .. "*", fields = {} })) do
		used[one.id] = true
	end
	local n = 2
	while used[word .. "-" .. n] or taken[word .. "-" .. n] do
		n += 1
	end
	taken[word .. "-" .. n] = true
	return word .. "-" .. n
end

-- Copies an object with everything it holds. It answers the ids the edit
-- gives the copy and what that holds.
function Figures.copy(edits, source, taken)
	local id, parts = Figures.next_id(source.id, taken), {}
	for i, part in ipairs(Figures.holds(source.id)) do
		parts[i] = Figures.next_id(part, taken)
	end
	edits[#edits + 1] = { edit = "duplicate_objects", objects = { source.id } }
	return id, parts
end

-- Puts one more of a fighter in the scene: a copy of one that is there, so
-- a model the game gave it comes too, or a new plain body. `one` is as
-- `make` takes it, with `x, y, z` on the ground.
function Figures.place(edits, look, sheet, raw, one, taken)
	local source = Figures.source(sheet)
	local role = raw.role or "soldier"
	if not source then
		one.id = Game.new_id(one.id or sheet, taken)
		one.name = one.name or raw.name or sheet
		one.body = one.body or Figures.OF[role]
		one.sheet, one.health = sheet, raw.health
		Figures.make(edits, look, one)
		return one.id
	end
	local id, parts = Figures.copy(edits, source, taken)
	edits[#edits + 1] = Game.set(id, "template", { bool = one.template == true })
	-- As high over the ground as the one it is a copy of.
	local lift = 0
	if look.world ~= "top" and not source.template then
		local under = Game.ground(look, source.x or 0, source.y or 0, source.z or 0, source.id)
		lift = under and math.max(0, math.min(20, (source.y or 0) - under)) or 0
	elseif look.world ~= "top" then
		lift = rests(look, source.node or {})
	end
	edits[#edits + 1] = Game.at(look, id, one.x, one.y + lift, one.z)
	if source.template and not one.template then
		faces(edits, look, id, one.x, one.z)
	end
	local behaviour = source.behaviour or "fighter"
	edits[#edits + 1] = {
		edit = "configure_behaviour", object = id, behaviour = behaviour,
		settings = {
			sheet = { text = sheet }, fight = { text = one.fight or "" },
			parts = { text = one.template and "" or Figures.parts_text(id, parts) },
		},
	}
	return id
end

-- Makes sure waves and calls have an object to copy for a fighter, and that
-- its sheet names it. It answers whether it made one.
local function template(edits, look, sheet, raw, x, y, z, taken, body)
	local named = raw.object ~= nil and raw.object ~= "" and Game.object(raw.object, {})
	if named or (raw.object and taken[raw.object]) then
		return false
	end
	local source = Figures.source(sheet)
	if source and source.template then
		raw.object = source.id
		return false
	end
	raw.object = Figures.place(edits, look, sheet, raw, {
		id = string.gsub(sheet, "_", "-") .. "-copy", x = x, y = y, z = z, template = true, body = body,
	}, taken)
	return true
end

-- The same for every fighter of `who`, made beside the arena of `fight`.
-- `bodies` names the plain body of those that should have one of their own.
function Figures.needed(edits, look, raw, who, fight, bodies, taken)
	local ids, made = {}, 0
	taken = taken or {}
	for id in pairs(who) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local sheet = raw.fighters[id]
		if type(sheet) == "table" then
			local x, y, z = Places.aside(look, fight, made + 1)
			if template(edits, look, id, sheet, x, y, z, taken, bodies and bodies[id]) then
				made += 1
			end
		end
	end
	if made > 0 then
		Game.templates(edits, look)
	end
	return made
end

return Figures
