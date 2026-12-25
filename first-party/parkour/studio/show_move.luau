-- The show-move tool: a copy of a character does one move over and over in a
-- place made for it, as long, high and far as the character's own numbers
-- take it. The popup's stages show it as a try-out while a move is tuned;
-- kept, it is a trainer to put in the level, in one object and one character.
local kit = require("./shared")
local build = require("./build")
local Place = require("./place")
local Sets = require("./sets")

-- The switches each move's place needs on. All the others are off, so what
-- it shows is that move and no other.
local NEEDS = {
	slide = { "slide" }, vault = { "vault" }, wall_run = { "wall_run", "vault" }, wall_climb = { "wall_run", "vault" },
	zipline = { "zipline" }, grapple = { "grapple", "vault" }, rail = { "rail" }, roll = { "roll" }, dash = { "dash" },
}
local NAMES = {
	slide = "Slide", vault = "Vault", wall_run = "Wall run", wall_climb = "Wall climb", zipline = "Zipline",
	grapple = "Grapple", rail = "Rail grind", roll = "Landing roll", dash = "Dash",
}
-- What its measures are drawn in: read against sky, grass and stone.
local MARK, WORDS = "#ffc83dff", "#ffffffff"
-- How far from it the view of it is, for somebody 1.8 m tall: nothing may
-- stand between them.
local WATCHED = 6.4

function run(input)
	local args = input.arguments or {}
	local move = kit.given(args.move) or "wall_run"
	local needs = NEEDS[move]
	if not needs then
		error(`There's no {move} to show. The moves are slide, vault, wall_run, wall_climb, zipline, grapple, rail, roll and dash.`, 0)
	end
	if kit.flat() then
		error("Parkour moves are for 3D games: this one is flat.", 0)
	end
	local object, walker = kit.character(input)
	if not object then
		error("The game has no character yet: add one first, so there is somebody to show it.", 0)
	elseif not walker then
		error(`{object.name} has no Character movement, so it can't move yet: use give_parkour first.`, 0)
	end
	local runner = kit.on(object.id, kit.RUNNER)
	local settings = runner and runner.settings or { style = kit.given(args.style) or "arcade" }
	local scene = kit.scene_of(object)
	local me, read = kit.me(object, walker, scene), kit.reader(settings)
	local made = Sets[move](kit.alone(read, me), me)
	local tall, foot = kit.size(object)
	local s = tall / 1.8

	-- Where it goes: ahead of the character or beside it where there's room,
	-- with as much again on the side it is watched from, else over the level.
	local behind, ahead = made.lead + 1.2 * s, made.far - made.lead + 0.55 * me.run + s
	local yaw, at, blocked = tonumber(args.facing) or object.rotation[2] or 0, kit.point(args.at), nil
	if not at then
		at, yaw, blocked = Place.room(object, foot, yaw, behind + ahead, 0.5 * made.wide + s, s, made.right - 0.5 * made.wide + (WATCHED + 1) * s)
		-- The start of the strip is where its near edge is.
		at = Place.at(at, yaw, 0, 0, -behind)
		if blocked then
			at[2] += 30 * s
		end
	end

	studio.take_own_parts({})
	local edits = {}
	local root = kit.new_id("parkour-practice")
	table.insert(edits, { edit = "create_object", object = root, name = `{NAMES[move]} practice`, parent = { scene = scene } })
	table.insert(edits, kit.set(root, "shape", { text = "none" }))
	table.insert(edits, kit.set(root, "body", { text = "none" }))
	table.insert(edits, kit.set(root, "position", { vector3 = at }))
	table.insert(edits, kit.set(root, "rotation", { vector3 = { 0, yaw, 0 } }))
	local held, C = { object = root }, build.COLOURS

	-- Its own floor, a hand over the ground it stands on.
	local up = 0.04
	local left, right = -0.5 * made.wide, made.right
	for _, box in made.boxes do
		left, right = math.min(left, box[1]), math.max(right, box[4])
	end
	build.shape(edits, held, `{root}-floor`, "Practice floor", "box",
		{ (left + right) / 2, up - 0.25, (behind - ahead) / 2 }, { right - left + 0.6 * s, 0.5, behind + ahead }, C.floor,
		{ set = { colour = { colour = "#8f98a3ff" } } })
	for i, box in made.boxes do
		local x, y, z = box[4] - box[1], box[5] - box[2], box[6] - box[3]
		build.shape(edits, held, `{root}-{i}`, box.name, "box",
			{ box[1] + x / 2, box[2] + y / 2 + up, box[3] + z / 2 }, { x, y, z }, C[box.kind])
	end
	for i, line in made.lines do
		local a, b = { line[1], line[2] + up, line[3] }, { line[4], line[5] + up, line[6] }
		local id = `{root}-{line.kind}{if i > 1 then `-{i}` else ""}`
		build.line(edits, scene, id, build.LINES[line.kind], line.kind, a, b, { parent = held })
		build.posts(edits, scene, id, line.kind, a, b, function(_, z)
			-- Down to the block it starts from, where one stands there.
			for _, box in made.boxes do
				if z >= box[3] and z <= box[6] then
					return box[5] + up
				end
			end
			return up
		end, { parent = held })
	end
	for i, hook in made.hooks do
		build.hook(edits, scene, `{root}-point{if i > 1 then `-{i}` else ""}`, "Grapple point", { hook[1], hook[2] + up, hook[3] }, { parent = held })
	end

	-- Who does it: a copy that nobody plays, with this move on and no other.
	local id = kit.stand_in(edits, walker, `{object.name}, practising`, { [kit.RUNNER] = true, [kit.LOOKS] = true })
	table.insert(edits, kit.set(id, "position", { vector3 = Place.at(at, yaw, 0, made.up + up + foot, made.lead) }))
	table.insert(edits, kit.set(id, "rotation", { vector3 = { 0, yaw, 0 } }))
	-- The rules take a character nobody plays to run at its walking speed, and
	-- its running clip plays over that.
	kit.behave(edits, id, kit.WALK, "move", {
		walk_speed = { number = me.run }, run_speed = { number = me.run * 1.02 }, crouch_lowers = { bool = true },
	}, walker)
	local switches = {}
	for _, one in kit.MOVES do
		switches[one] = { text = if kit.has(needs, one) then "on" else "off" }
	end
	if not runner then
		switches.style = { text = settings.style }
	end
	kit.behave(edits, id, kit.RUNNER, "parkour", switches, runner)
	kit.behave(edits, id, kit.PRACTICE, "parkour-practice", {
		move = { text = move }, at = { number = made.at }, off = { number = made.off }, far = { number = made.far },
	})
	studio.apply_game_edits({ edits = edits, reason = `Show {object.name} the {string.lower(NAMES[move])}` })

	-- The one or two lengths worth reading, over it.
	local drawings = {}
	local function world(p)
		return Place.at(at, yaw, p[1], p[2] + up, p[3])
	end
	for _, mark in made.marks do
		local one = { kind = mark.kind, colour = if mark.kind == "label" then WORDS else MARK }
		if mark.kind == "box" then
			-- A box of the world's own is upright and square to it: a turned
			-- set's is drawn as its twelve edges.
			local a, b = mark.min, mark.max
			for _, edge in {
				{ 1, 1, 1, 2, 1, 1 }, { 1, 2, 1, 2, 2, 1 }, { 1, 1, 2, 2, 1, 2 }, { 1, 2, 2, 2, 2, 2 },
				{ 1, 1, 1, 1, 2, 1 }, { 2, 1, 1, 2, 2, 1 }, { 1, 1, 2, 1, 2, 2 }, { 2, 1, 2, 2, 2, 2 },
				{ 1, 1, 1, 1, 1, 2 }, { 2, 1, 1, 2, 1, 2 }, { 1, 2, 1, 1, 2, 2 }, { 2, 2, 1, 2, 2, 2 },
			} do
				local ends = { a, b }
				table.insert(drawings, {
					kind = "line", colour = MARK,
					from = world({ ends[edge[1]][1], ends[edge[2]][2], ends[edge[3]][3] }),
					to = world({ ends[edge[4]][1], ends[edge[5]][2], ends[edge[6]][3] }),
				})
			end
		else
			if mark.from then
				one.from, one.to = world(mark.from), world(mark.to)
			else
				one.at = world(mark.at)
			end
			one.text, one.radius = mark.text, mark.radius
			table.insert(drawings, one)
		end
	end

	local on = read(if move == "wall_climb" then "wall_run" else move) == true
	local says = made.says
	if runner and not on then
		says ..= ` It is switched off for {object.name} now.`
	end
	-- Watched from the side with room, and a little from behind, so the wall
	-- it runs on and the lengths over it face whoever looks.
	local look = {
		follow = id, distance = WATCHED * s, yaw = (yaw + 68 + 180) % 360 - 180, pitch = -9, ahead = 0.16 * me.run,
	}
	return {
		object = root, who = id, move = move, drawings = drawings, look = look, says = says,
		at = made.at, off = made.off, far = made.far,
	}
end
