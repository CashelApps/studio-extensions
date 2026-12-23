-- Makes the arena a fight is fought in, or makes the one it has anew.
local Book = require("./book")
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
	local found = Game.book()
	local id = Window.fight(found.book, args.fight)
	local fight = found.book.fights[id]
	Game.take_parts(look)
	local old = Game.arena(id)
	local edits = {}

	-- Where the old one stood, unless a new place is given.
	local wide = math.max(4, math.min(200, tonumber(args.wide) or (old and (Places.size(look, old))) or 24))
	local deep = tonumber(args.deep)
	if not deep then
		local _, was = Places.size(look, old or {})
		deep = old and was or look.world == "side" and 10 or wide
	end
	deep = math.max(3, math.min(200, deep))
	local picked = type(args.pointer) == "table" and type(args.pointer.picked) == "table" and args.pointer.picked or {}
	local point = type(picked[#picked]) == "table" and picked[#picked].point
	local on = Game.given(args.object) or Game.given(handed.object)
	local x, y, z
	if type(point) == "table" then
		x, y, z = Places.find(look, { x = point[1] or point.x, y = point[2] or point.y, z = point[3] or point.z }, 0)
	elseif old and not on and args.x == nil and args.y == nil and args.z == nil then
		x, y, z = old.x or 0, old.y or 0, old.z or 0
		if look.three_d then
			y -= 4.5
		elseif look.world == "side" then
			local _, was = Places.size(look, old)
			y -= was / 2
		end
	else
		local leads
		for _, one in ipairs(Game.placed(Game.FIGHTER)) do
			if not leads and not one.template and one.settings.fight == id then
				leads = one
			end
		end
		if leads and not on and args.x == nil and args.y == nil and args.z == nil then
			-- Round whoever waits there for the fight.
			x, z = leads.x or 0, leads.z or 0
			y = look.world == "top" and (leads.y or 0) or Game.ground(look, x, leads.y or 0, z, leads.id) or leads.y or 0
		else
			x, y, z = Places.find(look, { object = on, x = args.x, y = args.y, z = args.z }, wide / 2 + 5)
		end
	end

	local settings = old and old.settings or {}
	local taken = {}
	if old then
		edits[#edits + 1] = { edit = "delete_objects", objects = Game.pieces(old) }
	end
	local arena_id = old and old.id or Game.new_id(string.gsub(id, "_", "-") .. "-arena", taken)
	local round = args.round
	if round == nil then
		round = old == nil or settings.round == true
	end
	Places.arena(edits, look, {
		id = arena_id, name = fight.name .. ": arena", fight = id, x = x, y = y, z = z, wide = wide, deep = deep, round = round,
		walls = args.walls ~= false, colour = Game.given(args.colour) and string.sub(args.colour, 1, 7) or nil,
		starts = Game.given(args.starts) or settings.starts, again = args.again == true or args.again == nil and settings.again == true,
	})
	Window.apply({ raw = Book.copy(found.raw), edits = edits, reason = "Boss Fights: arena of " .. fight.name, sel = { fight = id } })
	return {
		says = `{old and "Made the arena anew" or "Made an arena"} for {fight.name}, {math.floor(wide + 0.5)} metres across. `
			.. (args.walls ~= false and "It shuts as a player walks in and opens when the fight is won." or "It has no walls: the fight begins as a player walks in."),
		fight = id,
	}
end
