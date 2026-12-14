-- The check tool: reads a tree (one written, a recipe's, or the one an
-- object's tree brain thinks with) the way the game will, draws it in the
-- popup and says what is wrong with it and how to fix it. It changes
-- nothing in the game.
local Common = require("./common")
local Trees = Common.Trees

local function given(value)
	return type(value) == "string" and value ~= "" and value or nil
end

function run(input)
	local args = input.arguments or {}
	local handed = input.handed or {}
	local object = given(args.object) or given(handed.object)
	local text, from
	local recipe = given(args.from)
	if recipe then
		text = Trees.RECIPES[recipe]
		if not text then
			error(`There's no {recipe} recipe. The recipes are {table.concat(Trees.RECIPE_ORDER, ", ")}.`, 0)
		end
		from = `The {recipe} recipe`
	elseif args.tree ~= nil then
		text, from = args.tree, "The tree"
	elseif object then
		local brain, found = Common.brain_of(object)
		if not found then
			error(`The game has no object {object}.`, 0)
		end
		if not brain then
			error(`{object} has no tree brain yet: make it an enemy first.`, 0)
		end
		local own = given(brain.settings.tree)
		local name = brain.settings.recipe or "guard"
		if own then
			text, from = own, `{object}'s own tree`
		else
			text, from = Trees.RECIPES[name] or Trees.RECIPES.guard, `{object}'s {name} recipe`
		end
	else
		text, from = given(args.tree) or Trees.RECIPES.guard, "The tree"
	end

	-- Keep the editor and diagram on the same tree. Oversized requests
	-- get a diagnostic without filling the popup with the rejected text.
	local into_box = if #text <= Trees.MOST_CHARS then text else nil
	local root, problems = Trees.read(text)
	if not root then
		Common.show({
			tree = into_box,
			check_status = "error",
			check_title = `{from} doesn't read`,
			check_more = table.concat(problems, " "),
			tree_items = {},
			tree_line = into_box or "",
		})
		return { reads = false, problems = problems, tree = into_box, says = `{from} doesn't read: {table.concat(problems, " ")}` }
	end
	local counts = Trees.counts(root)
	local line = Trees.write(root)
	local summary = `{counts.all} nodes: {counts.branch} branches, {counts.wrap} wrappers, {counts.check} conditions, {counts.act} actions.`
	Common.show({
		tree = into_box,
		check_status = "success",
		check_title = `{from} reads cleanly`,
		check_more = summary,
		tree_items = { Trees.items(root) },
		tree_line = line,
	})
	return { reads = true, tree = text, written = line, counts = counts, says = `{from} reads cleanly. {summary}` }
end
