-- Makes, copies, changes or removes a fighter of the book.
local Book = require("./book")
local Game = require("./game")
local Recipes = require("./recipes")
local Rules = require("../game/rules")
local Window = require("./window")

-- Takes a fighter out of every wave and call that names it.
local function forget(raw, id)
	for _, fight in pairs(raw.fights) do
		local waves = type(fight) == "table" and fight.waves
		for w = type(waves) == "table" and #waves or 0, 1, -1 do
			for c = #waves[w], 1, -1 do
				if waves[w][c].fighter == id then
					table.remove(waves[w], c)
				end
			end
			if #waves[w] == 0 then
				table.remove(waves, w)
			end
		end
		if type(waves) == "table" and #waves == 0 then
			fight.waves = nil
		end
	end
	for _, sheet in pairs(raw.fighters) do
		for _, phase in ipairs(type(sheet) == "table" and sheet.phases or {}) do
			if phase.call == id then
				phase.call, phase.count = nil, nil
			end
		end
	end
end

function run(input)
	local args = input.arguments or {}
	-- What the person changed in the window and hadn't saved goes with it.
	local raw, was, kept = Window.drafted(input)

	if args.new == true then
		local from = Game.given(args.from) or "soldier"
		if not table.find(Recipes.SHEETS, from) then
			error("There is no " .. from .. " to start from. Pick one of " .. Game.list(Recipes.SHEETS, "or") .. ".", 0)
		end
		local sheet = Recipes.fit_sheet(from, (Window.player(Game.look())))
		sheet = Window.merge("f", args, Window.sheet(sheet))
		local id = Game.free_word(raw.fighters, Game.word(sheet.name, "fighter"))
		raw.fighters[id] = sheet
		local _, book = Window.apply({ raw = raw, reason = "Boss Fights: add " .. sheet.name, sel = { fighter = id, attack = "", phase = "1" } })
		return {
			says = Window.saved(kept) .. `Added {sheet.name} with {#book.fighters[id].attacks} {#book.fighters[id].attacks == 1 and "attack" or "attacks"}. Place it in the scene, or bring it in with a wave.`,
			fighter = id, page = "fighters",
		}
	end

	local id = Window.fighter(was, args.fighter)
	local name = was.fighters[id].name
	if args.copy == true then
		local sheet = Book.copy(raw.fighters[id])
		sheet.name = Game.given(args.name) or string.sub(name, 1, 34) .. " copy"
		sheet.object = nil
		local new = Game.free_word(raw.fighters, Game.word(sheet.name, "fighter"))
		raw.fighters[new] = sheet
		Window.apply({ raw = raw, reason = "Boss Fights: copy " .. name, sel = { fighter = new, attack = "", phase = "1" } })
		return { says = Window.saved(kept) .. `Made {sheet.name}, a copy of {name} with its attacks and phases.`, fighter = new, page = "fighters" }
	elseif args.remove == true then
		raw.fighters[id] = nil
		forget(raw, id)
		local edits, objects = {}, {}
		if args.scene ~= false then
			for _, one in ipairs(Game.placed(Game.FIGHTER)) do
				if one.settings.sheet == id then
					objects[#objects + 1] = one.id
				end
			end
		end
		if #objects > 0 then
			edits[1] = { edit = "delete_objects", objects = objects }
		end
		Window.apply({ raw = raw, edits = edits, reason = "Boss Fights: remove " .. name, sel = { fighter = "", attack = "", phase = "1" } })
		return {
			says = Window.saved(kept) .. `Removed {name}` .. (#objects > 0 and ` and {#objects} of it in the scene.` or "."), page = "fighters",
		}
	end

	raw.fighters[id] = Window.merge("f", args, raw.fighters[id])
	local changed, book = Window.apply({ raw = raw, reason = "Boss Fights: change " .. name, sel = { fighter = id } })
	local sheet = book.fighters[id]
	return {
		says = changed and `Saved {sheet.name}: {sheet.health} health, walks {Rules.tidy(sheet.speed)} metres a second.`
			or `{sheet.name} says that already.`,
		fighter = id,
	}
end
