-- The add-point tool: a point a grapple takes hold of first, as a small
-- bright ball where it is wanted, or on objects the game has already.
local kit = require("./shared")
local build = require("./build")

function run(input)
	local args, handed = input.arguments or {}, input.handed or {}
	if (kit.game().space or "2d") ~= "3d" then
		error("Grapple points are for 3D games: this one is flat.", 0)
	end
	local places = {}
	for _, one in args.at or {} do
		table.insert(places, kit.point(one))
	end
	for _, one in kit.clicks(args) do
		-- Off the face that was clicked, so the ball isn't buried in it.
		local at, out = one.at, one.normal or { 0, 1, 0 }
		table.insert(places, { at[1] + out[1] * 0.12, at[2] + out[2] * 0.12, at[3] + out[3] * 0.12 })
	end
	local onto = args.objects or {}
	local one = kit.given(args.object) or kit.given(handed.object)
	if #onto == 0 and #places == 0 and one then
		onto = { one }
	end
	if #onto == 0 and #places == 0 then
		error("Say where: at takes places as x, y and z in metres, and objects takes the ids of things to grapple.", 0)
	end

	studio.take_own_parts({})
	local edits, ids = {}, {}
	for _, id in onto do
		local object = kit.object(id)
		if not object then
			error(`The game has no object {id}.`, 0)
		end
		kit.behave(edits, id, kit.HOOK, "hook", {}, kit.on(id, kit.HOOK))
		table.insert(ids, id)
	end
	if #places > 0 then
		local object = kit.character(input)
		local scene = kit.given(args.scene) or (object and kit.scene_of(object)) or (kit.game().scenes or {})[1]
		local first = kit.new_id("grapple-point")
		for i, at in places do
			local id = if i == 1 then first else `{first}-{string.char(96 + i)}`
			build.hook(edits, scene, id, "Grapple point", at)
			table.insert(ids, id)
		end
	end
	if #edits > 0 then
		studio.apply_game_edits({ edits = edits, reason = "Add grapple points" })
	end
	local says = `A rope takes hold of {kit.join(ids)} first now.`
	kit.show({ said_status = "success", said_title = "Added grapple points", said_more = says })
	return { ids = ids, says = says }
end
