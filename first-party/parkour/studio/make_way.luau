-- The make-way tool: puts something a character's own moves can use
-- between a place it can stand and one it can't get to: blocks to jump, a
-- zipline, a rail or a grapple point, sized by its own numbers.
local kit = require("./shared")
local build = require("./build")
local Moves = kit.Moves

local min, max, ceil, sqrt = math.min, math.max, math.ceil, math.sqrt
local WORDS = { blocks = "blocks to jump", zipline = "a zipline", rail = "a rail", grapple = "a grapple point" }

function run(input)
	local args = input.arguments or {}
	local from, to = kit.point(args.from), kit.point(args.to)
	local title
	-- One of the last map's, as the popup names them.
	if kit.given(args.miss) then
		local ok, state = pcall(studio.read_panel, { part = kit.PANEL })
		for _, one in ok and type(state) == "table" and state.map_misses or {} do
			if one.id == args.miss then
				from, to, title = kit.point(one.from), kit.point(one.to), one.title
			end
		end
		if not from or not to then
			error("That place isn't on the map any more: map it again.", 0)
		end
	end
	if not from or not to then
		error("Say from where to where, each x, y and z in metres: map_moves lists both for every place out of reach.", 0)
	end
	local object, walker = kit.character(input)
	local runner = object and kit.on(object.id, kit.RUNNER)
	if not runner then
		error("No character has parkour yet: give_parkour gives one the moves.", 0)
	end
	local scene = runner.scene or kit.scene_of(object)
	local me = kit.me(object, walker, scene)
	local t = kit.tuned(object, walker, runner.settings, me)
	local r, s, tall = Moves.reaches(t), me.tall / 1.8, me.tall
	local dx, dy, dz = to[1] - from[1], to[2] - from[2], to[3] - from[3]
	local flat = max(0.01, sqrt(dx * dx + dz * dz))
	local ux, uz = dx / flat, dz / flat

	local can = {
		blocks = true,
		zipline = t.zipline and dy < -0.5 * s and flat > 4 * s,
		rail = t.rail and flat > 6 * s and dy < 0.4 * flat and dy < r.jump_up + t.rail_reach * 0.5,
		grapple = t.grapple and sqrt(flat * flat + dy * dy) < t.grapple_reach * 0.8,
	}
	local with = kit.given(args.with)
	if with and with ~= "best" then
		if not WORDS[with] then
			error(`with is blocks, zipline, rail, grapple or best, not {with}.`, 0)
		elseif not can[with] then
			error(`{object.name} couldn't use {WORDS[with]} there: `
				.. (if with == "zipline" then (if t.zipline then "a zipline goes down, and needs 4 m or more" else "its ziplines are off")
					elseif with == "rail" then (if t.rail then "it is too steep or too short for a rail" else "its rail grind is off")
					else (if t.grapple then "it is further than its rope reaches" else "its grapple is off")) .. ".", 0)
		end
	else
		with = if can.grapple and dy > 0 then "grapple" elseif can.zipline then "zipline" elseif can.rail and flat > r.jump_over * 1.5 then "rail"
			elseif can.grapple then "grapple" else "blocks"
	end

	studio.take_own_parts({})
	local edits, ids, note = {}, {}, ""
	if with == "zipline" then
		local id = kit.new_id("zipline")
		local a = { from[1] + ux * s, from[2] + tall + t.jump * 0.8, from[3] + uz * s }
		local b = { to[1], to[2] + tall + 0.35 * s, to[3] }
		build.line(edits, scene, id, "Zipline", "zipline", a, b, {})
		build.posts(edits, scene, id, "zipline", a, b, function(x, z, y)
			return build.ground(scene, { x, y - 0.05, z }, 200)
		end)
		table.insert(ids, id)
	elseif with == "rail" then
		local id = kit.new_id("rail")
		local a = { from[1] - ux * 0.6 * s, from[2] + 0.42 * s, from[3] - uz * 0.6 * s }
		local b = { to[1], to[2] + 0.42 * s, to[3] }
		build.line(edits, scene, id, "Rail", "rail", a, b, {})
		build.posts(edits, scene, id, "rail", a, b, function(x, z, y)
			return build.ground(scene, { x, y - 0.12, z }, 60)
		end)
		table.insert(ids, id)
	elseif with == "grapple" then
		local id = kit.new_id("grapple-point")
		local swing = t.grapple_way == "swing"
		local k = if swing then 0.5 else 1
		local at = { from[1] + dx * k + (if swing then 0 else ux * 0.6 * s), max(from[2], to[2]) + (if swing then min(8 * s, max(4 * s, flat * 0.5)) else 3.4 * s), from[3] + dz * k + (if swing then 0 else uz * 0.6 * s) }
		build.hook(edits, scene, id, "Grapple point", at)
		table.insert(ids, id)
	else
		-- Blocks no more than an easy jump apart and up.
		local size, up = 1.7 * s, max(0.2 * s, r.jump_up * 0.8)
		local across = r.jump_over * 0.62
		local n = math.clamp(max(ceil((flat - size) / (across + size)), ceil(dy / up) - 1, 1), 1, 40)
		local spots = {}
		if n >= 3 and flat / (n + 1) < size * 0.95 then
			-- Too steep for a line: stairs that go out along the face and
			-- back, an even number of legs so they end where they began.
			local px, pz = -uz, ux
			local pitch, row = size + 0.45 * s, size + 0.4 * s
			local legs = 2 * ceil(n / 12)
			local long = ceil(n / legs)
			local function free(side)
				local hit = studio.cast_ray({
					from = { x = from[1] - ux * row, y = from[2] + tall * 0.6, z = from[3] - uz * row },
					toward = { x = px * side, y = 0, z = pz * side },
					reach = pitch * (long + 0.5),
					scene = scene,
					skip = { object.id },
				})
				return if hit.hit then hit.distance else math.huge
			end
			local side = if free(1) >= free(-1) then 1 else -1
			-- Over a gap they stand as near as lets the last one reach.
			local over = max(0, flat - 1.2 * s - across * 0.5)
			for i = 1, n do
				local leg = (i - 1) // long
				local k = (i - 1) % long
				local along = (if leg % 2 == 0 then k else long - 1 - k) * pitch * side
				-- The way out is clear of the face, the way back is by it.
				local out = 0.35 * size + (if leg % 2 == 0 then row else 0) - over
				table.insert(spots, { from[1] - ux * out + px * along, from[2] + dy * i / (n + 1), from[3] - uz * out + pz * along })
			end
		else
			for i = 1, n do
				local k = i / (n + 1)
				-- A steep way winds, so one block isn't in the way of the next.
				local wind = max(0, size * 1.25 - flat / (n + 1)) * 1.2
				local turn = if wind > 0 then (if i % 2 == 0 then 0.5 else -0.5) * (size + 0.6 * s) else 0
				table.insert(spots, { from[1] + dx * k - uz * turn, from[2] + dy * k, from[3] + dz * k + ux * turn })
			end
		end
		local stem = kit.new_id("parkour-block")
		for i, at in spots do
			local x, y, z = at[1], at[2], at[3]
			local ground = build.ground(scene, { x, y + 0.2, z }, 7 * s)
			-- A pillar where there is ground near to stand it on, else a slab.
			local deep = if n < 6 and ground and ground < y - 0.35 * s then y - ground else 0.35 * s
			local id = if i == 1 then stem else `{stem}-{i}`
			build.shape(edits, { scene = scene }, id, `Parkour block {i}`, "box", { x, y - deep / 2, z }, { size, deep, size }, build.COLOURS.vault, {
				turn = { 0, math.deg(math.atan2(ux, uz)), 0 },
			})
			table.insert(ids, id)
		end
		note = if n > 1 then ` {n} of them, each an easy jump from the last.` else ""
	end
	studio.apply_game_edits({ edits = edits, reason = `Make a way{if title then ` to {title}` else ""} for {object.name}` })
	local says = `Added {WORDS[with]} ({ids[1]}) from {kit.figure(from[1], 1)}, {kit.figure(from[2], 1)}, {kit.figure(from[3], 1)} to {kit.figure(to[1], 1)}, {kit.figure(to[2], 1)}, {kit.figure(to[3], 1)}.{note} map_moves shows whether it gets there now.`
	kit.show({
		map_old = "The level has changed since this map was drawn.",
		said_status = "success", said_title = `Added {WORDS[with]}`,
		said_more = `{if title then `A way to {title}.` else "A way across."} Map it again to check.`,
	})
	return { ids = ids, with = with, says = says }
end
