-- The weapon-range tool: a small scene of its own with the player holding one
-- of the game's Weapons, a floor under the sky the game already has, and
-- somebody and something to swing at. The try-out beside an open Weapon plays
-- it on a copy of the game, so the game itself never gets it from there.
local Common = require("./common")
local Armoury = require("./armoury")

local given = Common.given

local FLOOR = { colour = "#8f959cff", line = "#6c7178ff" }
local CRATE = "#a9794aff"

-- How far above the floor something stands, from its own size: a model's feet
-- are at its middle, a shape's half its height below.
local function stands(node, deep: boolean): number
	if deep and (node.model or node.asset or node.kind == "model") then
		return 0
	end
	local size = if deep then node.scale else node.size
	local tall = if type(size) == "table" then tonumber(size[2]) else nil
	tall = tall or 1
	return if deep and node.shape == "capsule" then tall else tall / 2
end

-- A free id for a new scene.
local function free_scene(base: string): string
	local had = {}
	for _, scene in studio.read_game({}).scenes or {} do
		had[scene.id] = true
	end
	local id, count = base, 1
	while had[id] do
		count += 1
		id = `{base}-{count}`
	end
	return id
end

local function free_object(base: string): string
	local id, count = base, 1
	while Common.exists(id) do
		count += 1
		id = `{base}-{count}`
	end
	return id
end

function run(input)
	local args = input.arguments or {}
	local weapon = Armoury.need(Armoury.meant(input))
	local drill = Common.drill(args.drill)
	local outline = Common.outline()
	local deep = outline.deep
	if outline.player == nil then
		error("The game has no player yet, so there is nobody to swing it.", 0)
	end
	if not outline.taken then
		error("Make the player a fighter first with make_fighter. Then this has moves to swing it with.", 0)
	end
	local node = Common.object(outline.player)
	local scene = free_scene("weapon-range")
	local edits = { { edit = "create_scene", scene = scene, name = "Weapon range" } }
	local function place(x, y, aside)
		return if deep then { vector3 = { aside or 0, y, -x } } else { vector = { x, y } }
	end
	local function box(base, name, size, at, colour, body)
		local id = free_object(base)
		table.insert(edits, { edit = "create_object", object = id, name = name, parent = { scene = scene } })
		if deep then
			table.insert(edits, Common.set(id, "shape", { text = "box" }))
			table.insert(edits, Common.set(id, "scale", { vector3 = size }))
		else
			table.insert(edits, Common.set(id, "size", { vector = { size[1], size[2] } }))
		end
		table.insert(edits, Common.set(id, "position", at))
		table.insert(edits, Common.set(id, "colour", { colour = colour }))
		table.insert(edits, Common.set(id, "body", { text = body }))
		return id
	end

	-- THE PLACE: the sky the game's own scene has, or late morning, and a
	-- floor to stand on.
	if deep then
		local sky = Common.worlds()[1]
		if sky then
			local n = 2
			while Common.exists(`{sky}-{n}`) do
				n += 1
			end
			table.insert(edits, { edit = "duplicate_objects", objects = { sky } })
			table.insert(edits, { edit = "reparent_objects", objects = { `{sky}-{n}` }, parent = { scene = scene } })
		else
			local id = free_object("range-sky")
			table.insert(edits, { edit = "create_object", object = id, name = "Sky", parent = { scene = scene } })
			table.insert(edits, Common.set(id, "world", { bool = true }))
			table.insert(edits, Common.set(id, "clock_time", { number = 10.5 }))
		end
	end
	box("range-floor", "Floor", if deep then { 24, 0.4, 24 } else { 24, 0.6 }, place(0, if deep then -0.2 else -0.3), FLOOR.colour, if deep then "static" else "fixed")

	-- WHO IS IN IT: the player, with the Weapon, and a partner on a drill.
	local tall = stands(node, deep)
	local one, more = Common.double(node, "You", place(-1, tall))
	table.move(more, 1, #more, #edits + 1, edits)
	local two
	two, more = Common.double(node, "Target", place(1.4, tall), "#bcd6ffff", true, one)
	table.move(more, 1, #more, #edits + 1, edits)
	table.insert(edits, { edit = "reparent_objects", objects = { one, two }, parent = { scene = scene } })
	table.insert(edits, Common.set(one, "player", { int = 1 }))
	local at, had = Common.behaviour(node, Common.FIGHTER)
	for _, side in { { id = one, holds = weapon.id }, { id = two, plays = Common.DRILLS[drill].plays } } do
		Common.give(edits, node, side.id, "health", "health", { most = { int = 100 }, when_out = { text = "stay" } })
		local settings = { hits = { text = "everyone" }, plays = { text = side.plays or "" } }
		if side.holds then
			settings.weapon = { data = side.holds }
		else
			settings.power = { number = 1 }
			if had and had.weapon then
				table.insert(edits, Armoury.let_go(side.id, at))
			end
		end
		-- The target goes for you and for nobody else.
		if side.plays and Common.knows("only") then
			settings.only = { object = one }
		end
		Common.give(edits, node, side.id, Common.FIGHT_ID, Common.FIGHTER, settings)
		Common.give_facing(edits, outline, node, side.id)
		Common.give_looks(edits, outline, node, side.id, { shake = 0 })
	end
	-- Something with no mind of its own, to see how far it throws things.
	box("range-crate", "Crate", if deep then { 0.8, 0.8, 0.8 } else { 0.8, 0.8 }, place(if deep then 0.6 else 4, 0.4, 2.4), CRATE, "dynamic")

	studio.apply_game_edits({ edits = edits, reason = `Set up a range for {weapon.name}` })
	local row = Armoury.row(weapon)
	return {
		stage = { scene = scene },
		reads = { damage = row.damage, swings = row.swings, reaches = row.reach },
		objects = { one, two },
		weapon = weapon.id,
		says = `A range with {weapon.name} in your hands: {Armoury.words(row)}. The target {string.lower(Common.DRILLS[drill].label)}, and gets back up.`,
	}
end
