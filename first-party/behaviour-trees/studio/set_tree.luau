-- The set tool: reads a tree the way the game will and, only when it
-- reads cleanly, gives it to an object's tree brain (attaching the brain
-- when the object has none yet), as one change one Undo takes back.
local Common = require("./common")
local Trees = Common.Trees

local function given(value)
	return type(value) == "string" and value ~= "" and value or nil
end

function run(input)
	local args = input.arguments or {}
	local handed = input.handed or {}
	local object = given(args.object) or given(handed.object)
	if not object then
		error("Name the object whose tree brain should think with this tree, such as goblin-1.", 0)
	end
	local text = given(args.tree)
	local root, problems = Trees.read(text)
	if not root then
		Common.show({
			check_status = "error",
			check_title = "The tree doesn't read, so nothing changed",
			check_more = table.concat(problems, " "),
			tree_items = {},
		})
		error(`The tree doesn't read, so nothing changed: {table.concat(problems, " ")}`, 0)
	end
	local outline = Common.outline()
	if not Common.take_parts(outline) then
		error(Common.NO_PARTS, 0)
	end
	local brain, found = Common.brain_of(object)
	if not found then
		error(`The game has no object {object}.`, 0)
	end
	-- Keep the person's spelling and indentation. The preview expands
	-- defaults, which can make a short valid tree too long to save.
	local settings = { recipe = { text = "custom" }, tree = { text = text } }
	if not brain then
		settings.world = { text = outline.three_d and "three_d" or "two_d" }
	end
	studio.apply_game_edits({
		edits = Common.brain_edits(object, settings, brain and brain.id),
		reason = `Give {object} its own behaviour tree`,
	})
	local counts = Trees.counts(root)
	local summary = `{counts.all} nodes: {counts.branch} branches, {counts.wrap} wrappers, {counts.check} conditions, {counts.act} actions.`
	Common.show({
		tree = text,
		check_status = "success",
		check_title = `{object} thinks with this tree now`,
		check_more = summary,
		tree_items = { Trees.items(root) },
		tree_line = Trees.write(root),
	})
	return { object = object, tree = text, counts = counts, says = `{object} thinks with this tree now. {summary}` }
end
