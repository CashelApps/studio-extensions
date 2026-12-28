-- The make-enemy tool: gives an object the tree brain with a ready-made
-- recipe, set for the game's world, or makes a new enemy for it beside
-- the first player. One change, which one Undo takes back.
local Common = require("./common")
local Trees = Common.Trees

local function given(value)
	return type(value) == "string" and value ~= "" and value or nil
end

-- The colour a recipe's new enemy is drawn in, so a few kinds read apart.
local COLOURS = {
	guard = "#d9534fff",
	patroller = "#e07b39ff",
	hunter = "#b03a48ff",
	ranged = "#8e5bd6ff",
	coward = "#e8c547ff",
	critter = "#7fbf6aff",
	turret = "#6c7a89ff",
	swarm = "#c94f9bff",
	boss = "#7a1f2bff",
}

-- A new object id that the game doesn't use yet.
local function new_id(word)
	local n = 0
	repeat
		n += 1
	until not Common.exists(`{word}-{n}`)
	return `{word}-{n}`, n
end

-- The edits that make a new enemy at `x, y, z`, in a flat game or not.
local function new_enemy(outline, id, n, recipe, x, y, z)
	local name = `{string.upper(string.sub(recipe, 1, 1))}{string.sub(recipe, 2)} {n}`
	local function set(key, value)
		return { edit = "set_setting", target = { on = "object", object = id, key = key }, value = value }
	end
	local edits = {
		{ edit = "create_object", object = id, name = name, parent = { scene = outline.scene } },
		set("body", { text = "dynamic" }),
		set("colour", { colour = COLOURS[recipe] or COLOURS.guard }),
	}
	if outline.three_d then
		table.insert(edits, set("shape", { text = "capsule" }))
		table.insert(edits, set("lock_rotations", { bool = true }))
		table.insert(edits, set("position", { vector3 = { x, y, z } }))
	else
		table.insert(edits, set("fixed_rotation", { bool = true }))
		table.insert(edits, set("size", { vector = { 0.8, 1.2 } }))
		table.insert(edits, set("position", { vector = { x, y } }))
	end
	-- Health, so the players can fight back and a `hurt` check means something.
	table.insert(edits, { edit = "attach_behaviour", object = id, behaviour = "health", kind = "health" })
	return edits
end

-- The recipes that fire shots.
local SHOOTS = { ranged = true, turret = true, boss = true }

-- The shot template a shooting enemy fires copies of: kept out of play, a
-- small ball with no physics of its own, carrying the Tree shot behaviour.
local SHOT_ID = "tree-shot"
local function shot_template(outline)
	local function set(key, value)
		return { edit = "set_setting", target = { on = "object", object = SHOT_ID, key = key }, value = value }
	end
	local edits = {
		{ edit = "create_object", object = SHOT_ID, name = "Tree shot", parent = { scene = outline.scene } },
		set("template", { bool = true }),
		set("body", { text = "none" }),
		set("colour", { colour = "#ffd166ff" }),
	}
	if outline.three_d then
		table.insert(edits, set("shape", { text = "sphere" }))
		table.insert(edits, set("scale", { vector3 = { 0.25, 0.25, 0.25 } }))
	else
		table.insert(edits, set("size", { vector = { 0.25, 0.25 } }))
	end
	table.insert(edits, { edit = "attach_behaviour", object = SHOT_ID, behaviour = "shot", kind = Common.SHOT })
	return edits
end

function run(input)
	local args = input.arguments or {}
	local handed = input.handed or {}
	local recipe = given(args.recipe) or "guard"
	if not Trees.RECIPES[recipe] or recipe == "custom" then
		error(`There's no {recipe} recipe. Pick one of {table.concat(Trees.RECIPE_ORDER, ", ", 1, #Trees.RECIPE_ORDER - 1)}, or write a tree with set_tree.`, 0)
	end
	local outline = Common.outline()
	if not outline.scene then
		error("The game has no scene yet: make one first.", 0)
	end
	if not Common.take_parts(outline) then
		error(Common.NO_PARTS, 0)
	end

	local settings = {
		recipe = { text = recipe },
		tree = { text = "" },
		world = { text = outline.three_d and "three_d" or "two_d" },
	}
	-- A number left at 0 (as the popup starts) keeps the brain's own.
	if type(args.speed) == "number" and args.speed > 0 then
		settings.speed = { number = args.speed }
		settings.run_speed = { number = math.min(args.speed * 1.5, 100) }
	end
	if type(args.sight) == "number" and args.sight > 0 then
		settings.sight = { number = args.sight }
	end
	if type(args.damage) == "number" and args.damage > 0 then
		settings.damage = { number = args.damage }
	end

	-- A shooting recipe fires the game's tree shot, made here the first
	-- time, unless it was given its own.
	local shot_edits = {}
	if given(args.shot) then
		settings.shot = { text = args.shot }
	elseif SHOOTS[recipe] then
		if not Common.exists(SHOT_ID) then
			shot_edits = shot_template(outline)
		end
		settings.shot = { text = SHOT_ID }
	end

	local object = given(args.object) or given(handed.object)
	local edits, made
	if object then
		local brain, found = Common.brain_of(object)
		if not found then
			error(`The game has no object {object}.`, 0)
		end
		edits = Common.brain_edits(object, settings, brain and brain.id)
	else
		local near = outline.player
		local x, y, z = 0, 1, 0
		if near then
			x, y, z = Common.position_of(near)
			if not x then
				error("The player position couldn't be read. Choose an existing object or check the scene and try again.", 0)
			end
		end
		local id, n = new_id(recipe)
		-- Beside the player, a little way off, so it notices them at once.
		edits = new_enemy(outline, id, n, recipe, x + 6, y + (outline.three_d and 1 or 0.5), z)
		for _, edit in Common.brain_edits(id, settings, nil) do
			table.insert(edits, edit)
		end
		object, made = id, true
	end
	for _, edit in shot_edits do
		table.insert(edits, edit)
	end
	studio.apply_game_edits({ edits = edits, reason = made and `Make a {recipe} enemy` or `Make {object} a {recipe} enemy` })

	local root = Trees.read(Trees.RECIPES[recipe])
	local says = `{object} is a {recipe} now: {Trees.RECIPE_ABOUT[recipe]}`
	if SHOOTS[recipe] then
		says ..= ` It fires copies of {settings.shot.text}; change that object to change its shots.`
	end
	Common.show({
		tree = Trees.RECIPES[recipe],
		made_status = "success",
		made_title = made and `Made {object}, a {recipe}` or `{object} is a {recipe} now`,
		made_more = Trees.RECIPE_ABOUT[recipe],
		check_status = "info",
		check_title = `{object}'s {recipe} recipe`,
		check_more = Trees.RECIPES[recipe],
		tree_items = root and { Trees.items(root) } or {},
		tree_line = Trees.RECIPES[recipe],
	})
	return { object = object, made = made == true, recipe = recipe, tree = Trees.RECIPES[recipe], says = says }
end
