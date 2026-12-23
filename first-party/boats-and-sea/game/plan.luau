-- What a boat is made of, part by part, from its design: the solid boxes
-- it floats by, where its people sit, its propeller and rudder, the weight
-- that lists it as it fills, and the pieces it is drawn as. Any engine can
-- build the boat from this list; studio/yard.luau writes it as a Cashel
-- game's objects, and dress.luau draws it.
--
-- Plain rules and numbers in metres and kilograms, touching no game. The
-- other rules are handed in, so nothing here asks a game for a file.

local Plan = {}

local function clamp(x: number, low: number, high: number): number
	return math.max(low, math.min(high, x))
end

-- Where a boat's people stand: the floor of an open boat is under its deck.
local function floor_of(d: any): number
	local deck = d.depth / 2
	if d.shape == "tri" then
		return d.depth * 0.12
	elseif d.shape == "raft" then
		return deck + 0.12
	elseif d.top == "open" and d.length < 9 and d.shape ~= "twin" then
		return deck - math.min(d.depth * 0.5, 0.42)
	end
	return deck
end

export type Seat = {
	name: string,
	helm: boolean,
	x: number, y: number, z: number, -- the middle of the person sitting there
	inside: boolean, -- behind glass or a door
	out: { number }, -- where they stand once they get up: on her deck
}

-- How high a standing person's middle is over the floor.
local STANDS = 0.95

-- The helm first, then a place for each passenger the deck has room for.
function Plan.seats(d: any, boxes: { any }): { Seat }
	local floor = floor_of(d)
	local house = nil
	for _, box in boxes do
		if box.name == "top" then
			house = box
		end
	end
	local seats: { Seat } = {}
	local walled = house ~= nil and (d.top == "wheelhouse" or d.top == "bridge" or d.top == "sealed")
	local helm_z
	if walled then
		helm_z = house.z - house.d * 0.18
	elseif d.motor == "oars" and d.sail <= 0 then
		helm_z = d.length * 0.04
	elseif d.shape == "raft" then
		helm_z = d.length * 0.36
	elseif house and d.top == "castle" then
		helm_z = house.z - house.d * 0.7
	else
		helm_z = d.length * 0.33
	end
	-- Out of a wheelhouse is by its back door, or its front one when the
	-- house stands right at her stern.
	local out_z = helm_z
	if house and walled then
		local aft = house.z + house.d / 2 + 0.7
		out_z = if aft < d.length * 0.46 then aft else house.z - house.d / 2 - 0.7
	end
	table.insert(seats, { name = "helm", helm = true, x = 0, y = floor + 0.78, z = helm_z, inside = walled, out = { 0, floor + STANDS, out_z } })
	-- Two abreast from the helm forward, clear of the cabin and the mast.
	local width = if d.shape == "tri" then d.beam * 0.12 else d.beam
	local side = if width < 1.4 then 0 else clamp(width * 0.27, 0.3, 3)
	local most = clamp(math.floor(d.length * width / 5), 1, 8)
	if d.length < 3 then
		most = 0
	end
	local gap = math.max(1.1, d.length * 0.62 / math.max(most / (if side > 0 then 2 else 1), 1))
	local z = d.length * 0.3
	local tries = 0
	while #seats - 1 < most and tries < 24 do
		tries += 1
		local clear = math.abs(z - helm_z) > 0.85 or walled or side > 0.8
		if house and math.abs(z - house.z) < house.d / 2 + 0.45 and side < house.w / 2 + 0.35 then
			clear = false
		end
		if clear and z > -d.length * 0.36 then
			for _, at in (if side > 0 then { -side, side } else { 0 }) do
				if #seats - 1 < most then
					table.insert(seats, { name = "seat" .. #seats, helm = false, x = at, y = floor + 0.78, z = z, inside = false, out = { at, floor + STANDS, z } })
				end
			end
		end
		z -= if clear then gap else 0.5
	end
	return seats
end

export type Plan = {
	boxes: { any }, -- hulls.luau's, the first the boat's own body
	weights: { number }, -- each box's kilograms, all of them and the list weight the design's
	list: { mass: number, x: number, y: number, z: number, size: number }, -- a small weight fixed amidships, which the water aboard turns
	balance: number, -- how high the whole boat balances over the middle of its hull
	middle: number, -- the waterline over the middle of its hull
	drag: number,
	keel: number,
	planing: number,
	props: { { x: number, y: number, z: number, power: number, thrust: number, radius: number, steer: number, reverse: number } },
	rudder: { x: number, y: number, z: number, area: number }?,
	seats: { Seat },
}

function Plan.of(d: any, Hulls: any): Plan
	local boxes = Hulls.boxes(d)
	local set = Hulls.settings(d)
	local facts = Hulls.facts(d, 0.4)
	local volume = 0
	for _, box in boxes do
		volume += box.w * box.h * box.d
	end
	-- The list weight is a hundredth of her, so turning it turns her.
	local list = { mass = d.weight * 0.01, x = 0, y = Hulls.balance(d), z = 0, size = clamp(d.beam * 0.12, 0.1, 1.5) }
	local weights = {}
	local rest = d.weight - list.mass
	for i, box in boxes do
		if i > 1 then
			-- What stands on the deck is light; a hull's parts share her weight
			-- by their size.
			weights[i] = d.weight * (if box.hull then 0.5 * box.w * box.h * box.d / volume else 0.015)
			rest -= weights[i]
		end
	end
	weights[1] = rest

	local stern = d.length * 0.44
	local low = -d.depth / 2
	local props = {}
	if d.motor ~= "none" and d.power > 0 then
		local two = d.shape == "twin" or (d.beam > 2.6 and d.power > 120 and d.motor ~= "oars")
		local swing = if d.motor == "outboard" then 32 elseif d.motor == "jet" then 24 elseif d.motor == "oars" then 28 else 0
		local radius = clamp(d.depth * 0.18, 0.08, 1.6)
		local deep = if d.motor == "oars" then facts.middle - 0.12 elseif d.motor == "jet" then low + radius else low + radius * 0.4
		local out = if d.shape == "twin" then boxes[3].x elseif two then d.beam * 0.16 else 0
		for _, x in (if two then { -out, out } else { 0 }) do
			table.insert(props, {
				x = x, y = deep, z = if d.motor == "oars" then 0 else stern, power = d.power / (if two then 2 else 1),
				thrust = Hulls.thrust(d) / (if two then 2 else 1), radius = radius, steer = swing,
				reverse = if d.motor == "oars" then 0.8 elseif d.motor == "jet" then 0.35 else 0.6,
			})
		end
	end
	local rudder = nil
	if d.rudder > 0 then
		rudder = { x = 0, y = low + d.depth * 0.2, z = d.length * 0.47, area = d.rudder }
	end
	return {
		boxes = boxes, weights = weights, list = list, balance = Hulls.balance(d), middle = facts.middle,
		drag = set.drag, keel = set.keel, planing = set.planing, props = props, rudder = rudder, seats = Plan.seats(d, boxes),
	}
end

-- The camera's distance behind the helm, so the whole boat is in view.
function Plan.view(d: any): number
	return clamp(d.length * 0.95 + d.mast * 0.55, 6, 110)
end

return Plan
