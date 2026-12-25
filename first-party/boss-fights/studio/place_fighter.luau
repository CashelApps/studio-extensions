-- Puts a fighter of the book into the scene, or makes an object that is
-- there already one.
local Figures = require("./figures")
local Game = require("./game")
local Places = require("./places")
local Window = require("./window")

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
	-- What the person changed in the window and hadn't saved goes with it.
	local raw, was, kept = Window.drafted(input)
	local id = Window.fighter(was, args.fighter)
	local sheet = was.fighters[id]
	local fight = Game.given(args.fight)
	if fight ~= nil then
		Window.fight(was, fight)
	end
	Game.take_parts(look)
	local edits = {}
	local on = Game.given(args.object) or Game.given(handed.object)
	local says

	if on and args.beside ~= true then
		local one = Game.object(on)
		if not one then
			error("This game has no object called " .. on .. ".", 0)
		end
		for _, player in ipairs(look.players) do
			if player.id == on then
				error(one.name .. " is a player. Pick the object that should fight them.", 0)
			end
		end
		local node = Game.node(one)
		if not node then
			error(one.name .. " can't be read, so nothing was changed.", 0)
		end
		-- It walks by the engine's own walker, which moves a body it carries.
		local walks = args.stands ~= true
		if look.three_d and walks and not Game.carries(node, "character.move") then
			edits[#edits + 1] = Game.set(on, "body", { text = "kinematic" })
			-- It turns to where it walks, where the engine's own walker leaves it.
			Game.behave(edits, on, "move", "character.move", { facing = { text = "movement" } })
		elseif not look.three_d and walks and (node.body == nil or node.body == "none" or node.body == "fixed") then
			edits[#edits + 1] = Game.set(on, "body", { text = "dynamic" })
			edits[#edits + 1] = Game.set(on, "fixed_rotation", { bool = true })
		end
		if args.template == true then
			edits[#edits + 1] = Game.set(on, "template", { bool = true })
			raw.fighters[id].object = on
		end
		Figures.fights(edits, on, node, {
			sheet = id, fight = fight or "", health = sheet.health, stands = args.stands == true and true or nil,
			parts = args.template ~= true and Figures.parts_text(on, Figures.holds(on)) or nil,
		})
		says = `{one.name} fights as {sheet.name} now.`
	else
		local picked = type(args.pointer) == "table" and type(args.pointer.picked) == "table" and args.pointer.picked or {}
		local last = picked[#picked]
		local point = type(last) == "table" and last.point
		local x, y, z = Places.find(look, type(point) == "table" and {
			x = point[1] or point.x, y = point[2] or point.y, z = point[3] or point.z,
		} or { object = on, x = args.x, y = args.y, z = args.z }, 8)
		if on and not point then
			x += 2.5
		end
		local new = Figures.place(edits, look, id, was.fighters[id], {
			id = string.gsub(id, "_", "-"), x = x, y = y, z = z, fight = fight or "", template = args.template == true or nil,
			stands = args.stands == true and true or nil, body = Game.given(args.body), name = sheet.name,
		}, {})
		if args.template == true then
			raw.fighters[id].object = new
		end
		says = `Placed {sheet.name}` .. (fight and ` for {was.fights[fight].name}` or "") .. "."
	end
	Game.templates(edits, look)
	local gave = Game.players_ready(edits, look, false)
	Window.apply({ raw = raw, edits = edits, reason = "Boss Fights: place " .. sheet.name, sel = { fighter = id, fight = fight } })
	if gave > 0 then
		says ..= " The player had no health, so they were given 100."
	end
	return { says = Window.saved(kept) .. says, fighter = id }
end
