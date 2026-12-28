-- Writes fighters and fights of one's own into the encounter book in one
-- change, and puts in the scene what they need to be fought: an object to
-- copy for whoever comes in, an arena, and who stands in it from the start.
local Bar = require("./bar")
local Book = require("./book")
local Figures = require("./figures")
local Game = require("./game")
local Places = require("./places")
local Recipes = require("./recipes")
local Rules = require("../game/rules")
local Window = require("./window")

-- An id as the book takes it.
local function named(id, name, what)
	local word = Game.word(Game.given(id) or Game.given(name))
	if not word then
		error("Every " .. what .. " needs an id, such as " .. (what == "fight" and "bridge_battle" or "stone_knight") .. ".", 0)
	end
	return word
end

-- What is given goes over what the book has; a list replaces the whole list.
local function over(was, given, skip)
	local out = type(was) == "table" and was or {}
	for key, value in pairs(given) do
		if not skip[key] then
			out[key] = value
		end
	end
	return out
end

local function many(n, word)
	return n .. " " .. (n == 1 and word or word .. "s")
end

function run(input)
	local args = input.arguments or {}
	local look = Game.look()
	local raw, was, kept = Window.drafted(input)
	local player = Window.player(look)
	local fighters, fights = args.fighters or {}, args.fights or {}
	if #fighters == 0 and #fights == 0 and #(args.remove or {}) == 0 then
		error("Give fighters, fights or ids to remove.", 0)
	end

	for _, id in ipairs(args.remove or {}) do
		if not raw.fights[id] and not raw.fighters[id] then
			error("The book has no fight or fighter called " .. id .. ".", 0)
		end
		raw.fights[id], raw.fighters[id] = nil, nil
	end
	local bodies, wrote, longer = {}, {}, 0
	for _, one in ipairs(fighters) do
		local id = named(one.id, one.name, "fighter")
		bodies[id] = Game.given(one.body)
		local sheet = over(raw.fighters[id], one, { id = true, body = true })
		sheet.attacks = type(sheet.attacks) == "table" and sheet.attacks or {}
		if args.fair ~= false then
			longer += Recipes.mend(sheet, player)
		end
		raw.fighters[id] = Window.sheet(sheet)
		wrote[#wrote + 1] = id
	end
	local list = {}
	for _, one in ipairs(fights) do
		local id = named(one.id, one.name, "fight")
		raw.fights[id] = Window.lean("g", over(raw.fights[id], one, { id = true, stands = true, arena = true, wide = true, x = true, y = true, z = true }))
		list[#list + 1] = { id = id, given = one }
	end
	-- The book is whole before the scene is touched.
	local book = Game.sound(raw)

	local edits, said, leads = {}, {}, false
	for _, id in ipairs(book.fighter_ids) do
		leads = leads or book.fighters[id].role == "boss" or book.fighters[id].role == "elite"
	end
	local bar
	if args.scene ~= false and look.scene then
		Game.take_parts(look)
		Game.templates(edits, look)
		local gave = Game.players_ready(edits, look, leads)
		if gave > 0 then
			said[#said + 1] = "The player had no health, so they were given 100."
		end
		if leads and not Bar.of(Game.hud()) then
			bar = "plain"
		end
		local taken, ahead, arenas, placed = {}, 0, 0, 0
		for _, one in ipairs(list) do
			local fight, given = book.fights[one.id], one.given
			local x, y, z
			if given.arena ~= false and not Game.arena(one.id) then
				-- Each new arena stands past the one before it.
				local wide = tonumber(given.wide) or 24
				ahead += wide / 2 + 5
				wide, _, _, x, y, z = Places.remake(edits, look, fight, one.id, { wide = wide, x = given.x, y = given.y, z = given.z, ahead = ahead }, {})
				ahead += wide / 2
				arenas += 1
			end
			local standing = {}
			for _, there in ipairs(Game.placed(Game.FIGHTER)) do
				if not there.template and there.settings.fight == one.id then
					standing[there.settings.sheet or ""] = true
				end
			end
			local come = {}
			for i, sheet in ipairs(given.stands or {}) do
				if not book.fighters[sheet] then
					error("The book has no fighter called " .. sheet .. " to stand in " .. fight.name .. ".", 0)
				end
				if not standing[sheet] then
					come[#come + 1] = sheet
				end
			end
			if #come > 0 and not x then
				local arena = Game.arena(one.id)
				x, y, z = Places.find(look, arena and { x = arena.x, y = arena.y, z = arena.z } or { x = given.x, y = given.y, z = given.z }, 10)
			end
			for i, sheet in ipairs(come) do
				Figures.place(edits, look, sheet, book.fighters[sheet], {
					id = string.gsub(sheet, "_", "-"), x = x + (i - (#come + 1) / 2) * 3.5, y = y, z = z, fight = one.id, body = bodies[sheet],
					name = book.fighters[sheet].name,
				}, taken)
				placed += 1
			end
		end
		-- Whoever a wave brings or a phase calls needs an object to copy.
		local who = {}
		for _, id in ipairs(book.fight_ids) do
			for _, wave in ipairs(book.fights[id].waves) do
				for _, call in ipairs(wave) do
					who[call.fighter] = true
				end
			end
		end
		for _, id in ipairs(book.fighter_ids) do
			for _, phase in ipairs(book.fighters[id].phases) do
				if phase.call ~= "" then
					who[phase.call] = true
				end
			end
		end
		Figures.needed(edits, look, raw, who, list[1] and list[1].id or "", bodies, taken)
		if arenas > 0 then
			said[#said + 1] = "Made " .. many(arenas, "arena") .. "."
		end
		if placed > 0 then
			said[#said + 1] = "Placed " .. many(placed, "fighter") .. "."
		end
	end
	local last = list[1] and list[1].id
	local _, now = Window.apply({
		raw = raw, edits = edits, bar_look = bar, reason = "Boss Fights: write " .. (#wrote > 0 and many(#wrote, "fighter") .. (#list > 0 and " and " or "") or "") .. (#list > 0 and many(#list, "fight") or #wrote == 0 and "the book" or ""),
		sel = { fight = last, fighter = wrote[1], attack = wrote[1] and "" or nil, phase = wrote[1] and "1" or nil },
	})
	if longer > 0 then
		table.insert(said, 1, many(longer, "attack") .. (longer == 1 and " was" or " were") .. " unfair to this player, so " .. (longer == 1 and "its" or "their") .. " warnings and sizes were put right.")
	end
	-- What is left to look at in what was written.
	local left = {}
	for _, id in ipairs(wrote) do
		for _, one in ipairs(Rules.check(now.fighters[id], player)) do
			if one.level ~= "tip" and #left < 3 then
				left[#left + 1] = now.fighters[id].name .. ": " .. one.what .. " " .. one.fix
			end
		end
	end
	return {
		says = Window.saved(kept) .. "Wrote " .. (#wrote > 0 and many(#wrote, "fighter") or "") .. (#wrote > 0 and #list > 0 and " and " or "") .. (#list > 0 and many(#list, "fight") or "")
			.. (#wrote + #list == 0 and "the book" or "") .. "." .. (#said > 0 and " " .. table.concat(said, " ") or "") .. (#left > 0 and " " .. table.concat(left, " ") or ""),
		fights = now.fight_ids, fighters = now.fighter_ids,
	}
end
