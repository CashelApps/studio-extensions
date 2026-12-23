-- Makes, changes or removes a fight in the book.
local Game = require("./game")
local Window = require("./window")

-- Everybody a fight uses: who its waves bring, who stands in the scene for
-- it, and whoever those call in.
local function uses(book, fight, placed)
	local out = {}
	local function add(id)
		local sheet = book.fighters[id]
		if sheet and not out[id] then
			out[id] = true
			for _, phase in ipairs(sheet.phases) do
				add(phase.call)
			end
		end
	end
	for _, wave in ipairs(book.fights[fight].waves) do
		for _, call in ipairs(wave) do
			add(call.fighter)
		end
	end
	for _, one in ipairs(placed) do
		if one.settings.fight == fight and not one.template then
			add(one.settings.sheet)
		end
	end
	return out
end

-- Takes a fight's arena, its fighters in the scene and the fighters only it
-- uses out of the game.
local function clear(raw, book, id)
	local placed = Game.placed(Game.FIGHTER)
	local mine = uses(book, id, placed)
	for _, other in ipairs(book.fight_ids) do
		if other ~= id then
			for sheet in pairs(uses(book, other, placed)) do
				mine[sheet] = nil
			end
		end
	end
	for _, one in ipairs(placed) do
		if not one.template and one.settings.fight ~= id then
			mine[one.settings.sheet or ""] = nil
		end
	end
	local gone, objects = {}, {}
	local function drop(object)
		if not gone[object] then
			gone[object] = true
			objects[#objects + 1] = object
		end
	end
	for _, one in ipairs(placed) do
		if one.settings.fight == id and not one.template or mine[one.settings.sheet or ""] and one.template then
			drop(one.id)
		end
	end
	for _, one in ipairs(Game.placed(Game.ARENA)) do
		if one.settings.fight == id then
			for _, piece in ipairs(Game.pieces(one)) do
				drop(piece)
			end
		end
	end
	local names = {}
	for _, sheet in ipairs(book.fighter_ids) do
		if mine[sheet] then
			names[#names + 1] = book.fighters[sheet].name
			raw.fighters[sheet] = nil
		end
	end
	return objects, names
end

function run(input)
	local args = input.arguments or {}
	-- What the person changed in the window and hadn't saved goes with it.
	local raw, was, kept = Window.drafted(input)
	if args.new == true then
		local name = Game.given(args.name) or "New fight"
		local id = Game.free_word(raw.fights, Game.word(name, "fight"))
		raw.fights[id] = Window.merge("g", args, { name = name })
		raw.fights[id].name = name
		Window.apply({ raw = raw, reason = "Boss Fights: add " .. name, sel = { fight = id } })
		return { says = Window.saved(kept) .. `Added {name}. Bring its fighters in with waves or place them, and make it an arena.`, fight = id, page = "fights" }
	end
	local id = Window.fight(was, args.fight)
	local name = was.fights[id].name
	if args.remove == true then
		local objects, names = {}, {}
		if args.scene ~= false then
			objects, names = clear(raw, was, id)
		end
		raw.fights[id] = nil
		local edits = {}
		if #objects > 0 then
			edits[1] = { edit = "delete_objects", objects = objects }
		end
		Window.apply({ raw = raw, edits = edits, reason = "Boss Fights: remove " .. name, sel = { fight = "", fighter = "", attack = "", phase = "1" } })
		return { says = Window.saved(kept) .. `Removed {name}` .. (#objects > 0 and " with what it had in the scene." or ".")
			.. (#names > 0 and ` {Game.list(names)} left the book with it, as no other fight uses {#names == 1 and "that fighter" or "them"}.` or ""), page = "fights" }
	end
	raw.fights[id] = Window.merge("g", args, raw.fights[id])
	local changed, book = Window.apply({ raw = raw, reason = "Boss Fights: change " .. name, sel = { fight = id } })
	local fight = book.fights[id]
	if not changed then
		return { says = `{fight.name} says that already.`, fight = id }
	end
	return {
		says = `Saved {fight.name}: {fight.turns} up close and {fight.far_turns} from afar may attack at once.`, fight = id,
	}
end
