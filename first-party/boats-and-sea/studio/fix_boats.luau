-- Mends what the Dockyard's checks found: all of it, or one finding's `fix`
-- on one `object`. It never touches a boat that has nothing wrong with it.

local kit = require("./shared")
local yard = require("./yard")
local place = require("./place")
local harbour = require("./harbour")
local checks = require("./checks")

-- Someone to take a helm in a game with no player: a plain sailor who walks,
-- stood on the first boat's deck.
local function sailor(w, boat, scene)
	local taken = {}
	for _, line in kit.lines({ name = "sailor" }) do
		taken[kit.line(line).id] = true
	end
	local id = kit.free(taken, "sailor")
	local x, y, z = boat.where.position[1], boat.where.position[2], boat.where.position[3]
	w:object(id, "Sailor", { scene = scene })
	w:set(id, {
		body = "kinematic", collider = "capsule", collider_size = { 0.6, 1.8, 0.6 }, shape = "capsule", scale = { 0.6, 1.8, 0.6 },
		colour = "#f0b429",
	})
	harbour.stand(w, boat.d, boat.where.position, harbour.heading(boat.where.rotation), { { id = id, scale = { 0.6, 1.8, 0.6 } } })
	table.insert(w.edits, { edit = "set_setting", target = { on = "object", object = id, key = "player" }, value = { int = 1 } })
	table.insert(w.edits, { edit = "attach_behaviour", object = id, behaviour = "walk", kind = "character.move" })
	table.insert(w.edits, { edit = "attach_behaviour", object = id, behaviour = "boats_crew", kind = kit.CREW })
	-- A camera to see them by, unless one here already moves by itself.
	local cameras = kit.query({ "camera" }, { "camera" })
	for _, camera in cameras do
		if #(kit.lines({ name = camera.id, behaviour = "camera.third_person" })) + #(kit.lines({ name = camera.id, behaviour = "camera.orbit" })) > 0 then
			return
		end
	end
	local camera = cameras[1] and cameras[1].id
	if not camera then
		camera = kit.free(taken, "sailor-camera")
		w:object(camera, "Camera", { scene = scene })
		w:set(camera, { camera = true, position = { x + boat.d.length, y + 4, z + boat.d.length }, rotation = { -14, 45, 0 }, far = 4000 })
	end
	table.insert(w.edits, { edit = "attach_behaviour", object = camera, behaviour = "follow", kind = "camera.third_person" })
end

function run(input)
	local args = input.arguments
	local row = args.row or {}
	local function said(words)
		return if words ~= "" then words else nil
	end
	local only, on = said(args.fix or row.fix), said(args.object or row.object)
	local seen = checks.look()
	if seen.flat then
		error("Boats float in 3D games, and this one is 2D.", 0)
	end
	local fixes = {}
	for _, p in seen.problems do
		if p.fix and (not only or p.fix == only) and (not on or p.object == nil or p.object == on) then
			table.insert(fixes, p)
		end
	end
	if #fixes == 0 then
		return { says = if #seen.problems > 0 then "Nothing left here is something the Dockyard can mend by itself." else "All shipshape: there was nothing to mend." }
	end
	harbour.parts(false)
	local w = yard.writer()
	local did, couldnt = {}, {}
	local byid = {}
	for _, boat in seen.boats do
		byid[boat.id] = boat
	end
	local moved, others, coming = {}, nil, {}
	for _, p in fixes do
		local boat = p.object and byid[p.object]
		if p.fix == "sea" then
			local water = harbour.sea(w, args.level)
			table.insert(seen.waters, water)
			table.insert(did, "added a sea")
		elseif p.fix == "parts" then
			table.insert(did, "took the boats' game parts")
		elseif p.fix == "refit" and boat and boat.d then
			yard.materials(w, kit.main().materials or {})
			yard.car(w, (kit.main().state or {}).car)
			yard.refit(w, boat.d, boat.id, boat.name, boat.behaviour, {})
			table.insert(did, "refitted " .. boat.name)
		elseif p.fix == "berth" and boat and boat.d and not moved[boat.id] then
			moved[boat.id] = true
			local x, z = boat.where.position[1], boat.where.position[3]
			-- One after another, each clear of where the last was put.
			others = others or place.boats(nil)
			local rest = {}
			for _, other in others do
				if other.id ~= boat.id then
					table.insert(rest, other)
				end
			end
			local berth = place.berth(seen.waters, x, z, place.needs(boat.d), rest, checks.skip(boat.id))
			if berth then
				local was, at = boat.where, { berth.x, berth.water.level + yard.height(boat.d), berth.z }
				local aboard = harbour.aboard(boat.d, was.position, harbour.heading(was.rotation))
				w:set(boat.id, { position = at, rotation = { 0, -berth.heading, 0 } })
				harbour.stand(w, boat.d, at, berth.heading, aboard)
				table.insert(rest, { id = boat.id, name = boat.name, x = berth.x, z = berth.z, long = boat.d.length })
				others = rest
				table.insert(did, `moved {boat.name} {math.floor(berth.away + 0.5)} m to open water`)
			else
				table.insert(couldnt, `no open water within a mile is deep enough for {boat.name}`)
			end
		elseif p.fix == "to_come" and boat then
			local scene = boat.scene or ""
			coming[scene] = coming[scene] or {}
			table.insert(coming[scene], boat)
		elseif p.fix == "hull" then
			yard.car(w, (kit.main().state or {}).car)
			local one = seen.hulls[p.object]
			if not one.car then
				table.insert(w.edits, { edit = "attach_state", object = p.object, component = "car" })
			end
			-- Her Hull fills her from now on.
			w:set(p.object, { hull_flood_rate = 0 })
			table.insert(did, `gave {one.name} room for the water that comes aboard`)
		elseif p.fix == "crew" then
			harbour.crew(w, #(seen.races or {}) > 0)
			table.insert(did, "gave the players a Crew")
		elseif p.fix == "controls" then
			harbour.controls(w, seen.by_hand)
			table.insert(did, "added the controls")
		elseif p.fix == "sailor" and seen.first then
			sailor(w, seen.first, harbour.scene(seen.waters))
			harbour.controls(w, seen.by_hand)
			table.insert(did, `put a sailor aboard {seen.first.name}`)
		end
	end
	for scene, boats in coming do
		local designs, names = {}, {}
		for _, boat in boats do
			table.insert(designs, boat.design)
			table.insert(names, boat.name)
		end
		local all = table.concat(names, " and ")
		if harbour.expect(w, seen.waters, if scene ~= "" then scene else nil, designs) then
			table.insert(did, `named {all} in Boats to come`)
		else
			table.insert(couldnt, `there is no water to put a Boats to come on for {all}, or no room left in it`)
		end
	end
	if #w.edits > 0 then
		studio.apply_game_edits({ edits = w.edits, reason = "Mend the boats" })
	end
	local says = {}
	if #did > 0 then
		local all = table.concat(did, ", ")
		table.insert(says, string.upper(string.sub(all, 1, 1)) .. string.sub(all, 2) .. ".")
	end
	if #couldnt > 0 then
		local all = table.concat(couldnt, "; ")
		table.insert(says, string.upper(string.sub(all, 1, 1)) .. string.sub(all, 2) .. ".")
	end
	return { says = table.concat(says, " ") }
end
