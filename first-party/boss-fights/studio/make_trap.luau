-- Puts a trap in the scene, or a row that takes turns; or changes one that is
-- there, or takes it out.
local Game = require("./game")
local Places = require("./places")
local Traps = require("./traps")

local function given(args)
	local out = {}
	for _, n in ipairs(Traps.NUMBERS) do
		out[n[1]] = tonumber(args[n[1]])
	end
	for key in pairs(Traps.WORDS) do
		out[key] = Game.given(args[key])
	end
	if out.colour and not string.find(out.colour, "^#%x%x%x%x%x%x") then
		error("A trap's colour is written as #rrggbb.", 0)
	end
	return out
end

function run(input)
	local args = input.arguments or {}
	local handed = input.handed or {}
	local look = Game.look()
	if not look.scene then
		error("The game has no scene yet: make one first.", 0)
	end
	if args.trial == true and not Game.ready(look) then
		error(Game.NO_PARTS, 0)
	end

	-- The trap named, or the one chosen in the Studio when nothing says to
	-- make a new one.
	local picked = type(args.pointer) == "table" and type(args.pointer.picked) == "table" and args.pointer.picked or {}
	local point = type(picked[#picked]) == "table" and picked[#picked].point
	local on = Game.given(args.object)
	local fresh = args.new == true or type(point) == "table"
	local there
	for _, one in ipairs(Traps.placed()) do
		if one.id == (on or (not fresh and Game.given(handed.object))) then
			there = one
		end
	end
	local set = given(args)

	if args.remove == true then
		if not there then
			error((on or "What is chosen") .. " isn't a trap. Say which one with object.", 0)
		end
		studio.apply_game_edits({ edits = { { edit = "delete_objects", objects = { there.id } } }, reason = "Boss Fights: take out a trap" })
		return { says = "Took " .. there.name .. " out." }
	end

	local edits = {}
	if there and not fresh then
		local trap = {}
		for key, value in pairs(there.settings) do
			trap[key] = value
		end
		local kind = Traps.KINDS[Game.given(args.from) or ""]
		for key, value in pairs(kind or {}) do
			trap[key] = value
			if key ~= "name" and set[key] == nil then
				set[key] = value
			end
		end
		for key, value in pairs(set) do
			trap[key] = value
		end
		trap = Traps.read(trap)
		Game.behave(edits, there.id, there.behaviour, Game.MARK, Traps.settings(trap, set), there.behaviour)
		Traps.dress(edits, look, there.id, trap)
		if args.facing ~= nil then
			Traps.turn(edits, look, there.id, args.facing)
			edits[#edits + 1] = { edit = "configure_behaviour", object = there.id, behaviour = there.behaviour, settings = { turn = { number = look.three_d and 0 or args.facing } } }
		end
		if Game.given(args.name) then
			edits[#edits + 1] = { edit = "rename_object", object = there.id, name = Game.given(args.name) }
		end
		studio.apply_game_edits({ edits = edits, reason = "Boss Fights: change a trap" })
		return { says = `Changed {Game.given(args.name) or there.name}: {Traps.about(trap)}.`, object = there.id }
	end
	if on and not Game.exists(on) then
		error("The game has no object " .. on .. ".", 0)
	end

	local kind = Traps.KINDS[Game.given(args.from) or "spikes"]
	if not kind then
		error("There is no trap called " .. args.from .. ". Pick one of " .. Game.list(Traps.ORDER, "or") .. ".", 0)
	end
	Game.take_parts(look)
	local trap = {}
	for key, value in pairs(kind) do
		trap[key] = value
	end
	for key, value in pairs(set) do
		trap[key] = value
	end
	trap = Traps.read(trap)
	local facing = tonumber(args.facing) or (look.world == "side" and trap.shape == "cone" and 90 or 0)
	local x, y, z
	if type(point) == "table" then
		x, y, z = Places.find(look, { x = point[1] or point.x, y = point[2] or point.y, z = point[3] or point.z }, 0)
	else
		x, y, z = Places.find(look, { object = on, x = args.x, y = args.y, z = args.z }, 5)
	end
	if look.three_d then
		y += 0.05
	elseif look.world == "side" then
		y += trap.shape == "line" and trap.width / 2 + 0.2 or trap.shape == "cross" and trap.width / 2 or trap.shape == "cone" and 0 or trap.radius * 0.5
	end

	-- A row runs the way the trap faces, or side by side when it points.
	local count = math.max(1, math.min(12, math.floor(tonumber(args.count) or 1)))
	local w, h = Traps.sides(trap)
	local points = trap.shape == "line" or trap.shape == "cone"
	local apart = tonumber(args.apart) or (points and (trap.shape == "line" and h + 1.5 or 3) or w + 0.4)
	local along = (facing + (points and look.world ~= "side" and 90 or 0)) * math.pi / 180
	if look.world == "side" then
		along = 0
	end
	local cycle = Traps.cycle(trap)
	local taken, ids = {}, {}
	local name = Game.given(args.name) or kind.name
	for i = 1, count do
		local off = (i - (count + 1) / 2) * apart
		local dx, dy = math.cos(along) * off, math.sin(along) * off
		local id = Game.new_id(name, taken)
		ids[i] = id
		edits[#edits + 1] = Game.create(id, count > 1 and name .. " " .. i or name, { scene = look.scene })
		if look.three_d then
			edits[#edits + 1] = Game.at(look, id, x + dx, y, z + dy)
			edits[#edits + 1] = Game.set(id, "shape", { text = "plane" })
			edits[#edits + 1] = Game.set(id, "body", { text = "none" })
			edits[#edits + 1] = Game.set(id, "cast_shadow", { bool = false })
		else
			edits[#edits + 1] = Game.at(look, id, x + dx, y + dy)
			edits[#edits + 1] = Game.set(id, "body", { text = "none" })
			edits[#edits + 1] = Game.set(id, "layer", { int = -1 })
		end
		local own = Traps.read(trap)
		own.wait = trap.wait + (trap.starts == "always" and (i - 1) * math.floor(cycle / count * 100 + 0.5) / 100 or 0)
		Traps.dress(edits, look, id, own)
		if facing ~= 0 then
			Traps.turn(edits, look, id, facing)
		end
		local settings = Traps.settings(own)
		if not look.three_d then
			settings.turn = { number = facing }
		end
		Game.behave(edits, id, "mark", Game.MARK, settings)
	end
	local gave = Game.players_ready(edits, look, false)
	studio.apply_game_edits({ edits = edits, reason = "Boss Fights: make " .. (count > 1 and count .. " traps" or "a trap") })
	return {
		says = (count > 1 and `Made {count} of {name} that take turns: ` or `Made {name}: `) .. Traps.about(trap) .. "."
			.. (trap.starts == "near" and " It goes off once a player comes near." or trap.starts == "asked" and " It waits until a script raises boss_mark_go at it." or "")
			.. (gave > 0 and " Players had no health, so they got 100." or ""),
		object = ids[1], objects = ids,
	}
end
