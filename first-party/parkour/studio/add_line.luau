-- The add-line tool: a zipline or a rail between two points, on posts that
-- reach the ground, or an object of the game made into one.
local kit = require("./shared")
local build = require("./build")

local WORDS = { zipline = "Zipline", rail = "Rail" }

function run(input)
	local args, handed = input.arguments or {}, input.handed or {}
	local kind = kit.given(args.kind) or "zipline"
	if not WORDS[kind] then
		error(`A line is a zipline or a rail, not a {kind}.`, 0)
	end
	if kit.flat() then
		error("Ziplines and rails are for 3D games: this one is flat.", 0)
	end
	local speed = if type(args.speed) == "number" and args.speed > 0 then args.speed else nil

	-- An object that is one already: a cable, a pipe, a kerb.
	local onto = kit.given(args.object) or (args.from == nil and args.path == nil and args.pointer == nil and kit.given(handed.object))
	if onto then
		local object = kit.object(onto, { "collider" })
		if not object then
			error(`The game has no object {onto}.`, 0)
		end
		studio.take_own_parts({})
		local edits, already = {}, kit.on(onto, kit.LINE)
		local settings = { kind = { text = kind } }
		if speed then
			settings.speed = { number = speed }
		end
		if args.one_way ~= nil then
			settings.one_way = { bool = args.one_way == true }
		end
		-- The game measures an object by what is solid in it. A model that
		-- stops nothing has its length written down, from its own size.
		local scale, long = object.scale or { 1, 1, 1 }, nil
		if object.kind == "model" then
			local model, lowest = kit.model_size(onto)
			local size = model and { model[1] * scale[1], model[2] * scale[2], model[3] * scale[3] }
			if size then
				local which = if size[1] >= size[2] and size[1] >= size[3] then 1 elseif size[3] >= size[2] then 3 else 2
				long = size[which]
				if not kit.solid_model(object) then
					settings.along = { text = ({ "x", "y", "z" })[which] }
					settings.length = { number = math.min(2000, math.floor(long * 100 + 0.5) / 100) }
					-- Up from its origin to its middle, or to its top for feet: how
					-- far up each of its own ways goes, turned as it is.
					local rx, rz = math.rad(object.rotation[1] or 0), math.rad(object.rotation[3] or 0)
					local ways = { math.sin(rz) * math.cos(rx), math.cos(rz) * math.cos(rx), -math.sin(rx) }
					local up = (lowest + model[2] / 2) * scale[2] * ways[2]
					if kind == "rail" then
						local least = math.huge
						for i = 1, 3 do
							if i ~= which then
								up += math.abs(ways[i]) * size[i] / 2
								-- What the game adds itself, from its scale.
								least = math.min(least, scale[i] / 2)
							end
						end
						up -= least
					end
					settings.lift = { number = math.clamp(math.floor(up * 100 + 0.5) / 100, -100, 100) }
				end
			end
		else
			long = math.max(scale[1], scale[2] * (if object.kind == "capsule" then 2 else 1), scale[3])
		end
		kit.behave(edits, onto, kit.LINE, "line", settings, already)
		studio.apply_game_edits({ edits = edits, reason = `Make {object.name} a {kind}` })
		local how = if long then `, {kit.figure(long, 1)} m along its longest side` else ", along its longest side"
		local says = `{object.name} ({onto}) is a {kind} now{how}.`
		if settings.length then
			says ..= " Nothing in this model is solid, so the line is as far each way from the model's own origin. If that isn't its middle, give it a mesh collider: the line then follows its shape."
		end
		return { ids = { onto }, length = long, says = says }
	end

	-- The points it goes through, from the tool's own or the person's clicks.
	local path = {}
	for _, one in args.path or (args.from and { args.from, args.to }) or {} do
		table.insert(path, kit.point(one))
	end
	local clicked = false
	if #path == 0 then
		for _, one in kit.clicks(args) do
			clicked = true
			table.insert(path, one.at)
		end
	end
	local object, walker = kit.character(input)
	local tall, foot = 1.8, 0
	if object then
		tall, foot = kit.size(object)
	end
	local t = kit.tuned(object, walker, {}, not object and { tall = tall, run = 7, jump = 1.2, gravity = 9.81 } or nil)
	-- A clicked place is on the ground: the line goes over it, a zipline
	-- low enough at its start to jump to.
	if clicked then
		for i, at in path do
			if kind == "zipline" then
				at[2] += if i == 1 then tall + t.jump * 0.8 else tall + 0.35
			else
				at[2] += 0.45 * tall / 1.8
			end
		end
	end
	if #path < 2 then
		if clicked then
			error("Now click where it ends.", 0)
		elseif args.from or args.path then
			error("A line needs two points or more, each x, y and z in metres.", 0)
		end
		if not object then
			error("The game has no character to put a line in front of: give from and to, each x, y and z in metres.", 0)
		end
		-- In front of the character, the way it faces.
		local x, y, z = object.position[1], object.position[2] - foot, object.position[3]
		local yaw = math.rad(object.rotation[2] or 0)
		local fx, fz = -math.sin(yaw), -math.cos(yaw)
		local near, far = 6 * tall / 1.8, 26 * tall / 1.8
		if kind == "zipline" then
			path = {
				{ x + fx * near, y + tall + t.jump * 0.8, z + fz * near },
				{ x + fx * far, y + tall + 0.35, z + fz * far },
			}
		else
			path = {
				{ x + fx * near, y + 0.9 * tall / 1.8, z + fz * near },
				{ x + fx * far, y + 0.45 * tall / 1.8, z + fz * far },
			}
		end
	end
	if #path > 16 then
		error("A line has at most 16 points. Make more than one.", 0)
	end

	studio.take_own_parts({})
	local scene = kit.given(args.scene) or (object and kit.scene_of(object)) or kit.first_scene()
	local edits, ids, whole, posts = {}, {}, 0, 0
	local word = kit.given(args.name) or kind
	local stem = kit.new_id(string.gsub(string.lower(word), "[^%w]+", "-"))
	for i = 1, #path - 1 do
		-- The first has the id itself, so the next bent line finds it taken.
		local id = if i == 1 then stem else `{stem}-{string.char(96 + i)}`
		local name = kit.given(args.name) or WORDS[kind]
		whole += build.line(edits, scene, id, if #path == 2 then name else `{name} {i}`, kind, path[i], path[i + 1], {
			speed = speed,
			one_way = args.one_way == true,
		})
		if args.posts ~= false then
			posts += build.posts(edits, scene, id, kind, path[i], path[i + 1], function(x, z, y)
				return build.ground(scene, { x, y - 0.05, z }, 200)
			end)
		end
		table.insert(ids, id)
	end
	studio.apply_game_edits({ edits = edits, reason = `Add a {kind}` })

	-- What a rider makes of it.
	local first, last = path[1], path[#path]
	local drop = first[2] - last[2]
	local says = `Added a {kind} {kit.figure(whole, 1)} m long ({kit.join(ids)})`
	says ..= if posts > 0 then ` on {posts} posts.` else "."
	local notes = {}
	if kind == "zipline" then
		local ground = build.ground(scene, { first[1], first[2] - 0.05, first[3] }, 200)
		local over = ground and first[2] - ground
		local reach = tall * 1.05 + t.jump + t.zipline_reach * 0.8
		if over and over > reach then
			table.insert(notes, `its start is {kit.figure(over, 1)} m over the ground there, higher than the {kit.figure(reach, 1)} m a jump takes hold of, so it needs something to jump from`)
		end
		if drop <= 0.2 then
			table.insert(notes, "it hardly drops, so riders go at its set speed both ways")
		end
	end
	if #notes > 0 then
		says ..= ` Note that {kit.join(notes)}.`
	end
	if not kit.carriers(kit.RUNNER, 1)[1] then
		says ..= " No character has parkour yet, so nothing rides it: give_parkour gives one the moves."
	end
	return { ids = ids, length = whole, posts = posts, says = says }
end
