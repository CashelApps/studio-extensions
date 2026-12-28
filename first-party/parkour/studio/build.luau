-- Builds what parkour is done on: plain blocks, ziplines and rails between
-- two points, and grapple points, as edits. Each kind has its own colour,
-- the one the reach map draws it in.
local kit = require("./shared")

local build = {}
local sqrt, atan2, asin, deg = math.sqrt, math.atan2, math.asin, math.deg
local METAL = "parkour-metal"

build.COLOURS = {
	floor = "#b9c0c9ff",
	vault = "#f2a33cff",
	slide = "#4aa3dfff",
	wall = "#8c7ae6ff",
	zipline = "#23262bff",
	rail = "#dfe4eaff",
	post = "#5b6470ff",
	hook = "#ffc83dff",
}

build.LINES = { zipline = "Zipline", rail = "Rail" }

function build.shape(edits, scene, id, name, shape, at, size, colour, more)
	table.insert(edits, { edit = "create_object", object = id, name = name, parent = scene })
	local function set(key, value)
		table.insert(edits, kit.set(id, key, value))
	end
	set("shape", { text = shape })
	set("position", { vector3 = at })
	set("scale", { vector3 = size })
	set("colour", { colour = colour })
	set("body", { text = more and more.body or "static" })
	if more and more.turn then
		set("rotation", { vector3 = more.turn })
	end
	for key, value in more and more.set or {} do
		set(key, value)
	end
	return id
end

-- What a cable or a grapple point has: a body that blocks nothing, since a
-- held object with a behaviour and no body starts at its own numbers as if
-- nothing held it.
function build.passes()
	return { sensor = { bool = true } }
end

-- The brushed metal rails and posts are made of, made the first time.
function build.metal(edits)
	for _, edit in edits do
		if edit.edit == "set_material" and edit.material == METAL then
			return { material = METAL }
		end
	end
	table.insert(edits, 1, {
		edit = "set_material",
		material = METAL,
		definition = { name = "Parkour metal", colour = "#dfe4eaff", metalness = 0.85, roughness = 0.34 },
	})
	return { material = METAL }
end

-- The turn, in degrees, that points an object's own z from `a` to `b`, how
-- far that is, and the middle.
function build.between(a, b)
	local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
	local long = sqrt(dx * dx + dy * dy + dz * dz)
	if long < 1e-6 then
		return nil
	end
	return { deg(-asin(math.clamp(dy / long, -1, 1))), deg(atan2(dx, dz)), 0 }, long,
		{ (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2 }
end

-- What stands under `at` in the scene: how high it is, or nil.
function build.ground(scene, at, reach, skip)
	local ok, hit = pcall(studio.cast_ray, {
		from = { x = at[1], y = at[2], z = at[3] },
		toward = { x = 0, y = -1, z = 0 },
		reach = reach or 200,
		scene = scene,
		skip = skip,
	})
	if not ok or not hit.hit then
		return nil
	end
	return hit.point.y or hit.point[2]
end

-- A zipline or a rail from `a` to `b`, as an object with the Zipline or
-- rail behaviour. `more` may hold `speed`, `one_way`, `thick` and `parent`.
function build.line(edits, scene, id, name, kind, a, b, more)
	more = more or {}
	local turn, long, middle = build.between(a, b)
	if not turn then
		error("A line needs two ends that are apart.", 0)
	end
	local thick = more.thick or (if kind == "rail" then 0.09 else 0.045)
	-- A rail is ridden on its top, so its two ends are where feet go.
	if kind == "rail" then
		middle[2] -= thick / 2
	end
	build.shape(edits, more.parent or { scene = scene }, id, name, "box", middle, { thick, thick, long },
		build.COLOURS[kind], {
			turn = turn,
			set = if kind == "rail" then { material = build.metal(edits) } else build.passes(),
		})
	local settings = { kind = { text = kind }, along = { text = "z" } }
	if more.speed and more.speed > 0 then
		settings.speed = { number = more.speed }
	end
	if more.one_way then
		settings.one_way = { bool = true }
	end
	kit.behave(edits, id, kit.LINE, "line", settings)
	return long
end

-- The posts under a line: one at each end and, under a long rail, one every
-- `apart` metres, from `under(x, z, y)`'s ground up. Answers how many.
function build.posts(edits, scene, id, kind, a, b, under, more)
	more = more or {}
	local _, long = build.between(a, b)
	local apart = if kind == "rail" then 5 else 1e9
	local spans = math.max(1, math.ceil(long / apart))
	local made = 0
	for i = 0, spans do
		local k = i / spans
		-- A little in from the ends, so a rider is clear of the post.
		k = math.clamp(k, 0.15 / long, 1 - 0.15 / long)
		local x, y, z = a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k
		local side = 0
		if kind == "zipline" then
			-- Beside the cable, not in its rider's way.
			side = 0.7
			y += 0.12
		else
			y -= 0.09
		end
		local dx, dz = (b[3] - a[3]) / long, -(b[1] - a[1]) / long
		local flat = sqrt(dx * dx + dz * dz)
		if flat > 1e-6 then
			dx, dz = dx / flat, dz / flat
		else
			dx, dz = 1, 0
		end
		local px, pz = x + dx * side, z + dz * side
		local ground = under(px, pz, y)
		if ground and y - ground > 0.12 then
			made += 1
			local wide = if kind == "rail" then 0.07 else 0.14
			build.shape(edits, more.parent or { scene = scene }, `{id}-post-{made}`, `Post {made}`, "box",
				{ px, (y + ground) / 2, pz }, { wide, y - ground, wide }, build.COLOURS.post, {
					set = { material = build.metal(edits), material_tint = { colour = "#8a93a0ff" } },
				})
			if side > 0 then
				build.shape(edits, more.parent or { scene = scene }, `{id}-arm-{made}`, `Arm {made}`, "box",
					{ (px + x) / 2, y, (pz + z) / 2 }, { side + 0.14, 0.09, 0.09 }, build.COLOURS.post, {
						body = "none",
						turn = { 0, deg(atan2(-dz, dx)), 0 },
						set = { material = build.metal(edits), material_tint = { colour = "#8a93a0ff" } },
					})
			end
		end
	end
	return made
end

-- A grapple point: a small bright ring's worth of a ball a rope takes hold of.
function build.hook(edits, scene, id, name, at, more)
	more = more or {}
	local passes = build.passes()
	passes.glow_colour, passes.glow_strength = { colour = "#ffb020ff" }, { number = 0.8 }
	build.shape(edits, more.parent or { scene = scene }, id, name, "sphere", at, { 0.32, 0.32, 0.32 },
		build.COLOURS.hook, { set = passes })
	kit.behave(edits, id, kit.HOOK, "hook", {})
end

return build
