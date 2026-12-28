-- Loot: rolling the book's tables, laying what they give in the world or
-- in a pack, and giving out what beating or opening something earns.
local Rules = require(game.ReplicatedStorage["cashel-skills_loot-rules"])
local Book = require(game.ReplicatedStorage["cashel-skills_loot-book"])
local Common = require(game.ReplicatedStorage["cashel-skills_loot-common"])
local Looks = require(game.ReplicatedStorage["cashel-skills_loot-looks"])
local Gear = require(game.ReplicatedStorage["cashel-skills_loot-gear"])
local Heroes = require(game.ReplicatedStorage["cashel-skills_loot-heroes"])
local FLAT, tries, there = Common.FLAT, Common.tries, Common.there
local Strike, Drop, Treasure, Labels = Common.Strike, Common.Drop, Common.Treasure, Common.Labels

local Loot = {}

local TREASURE = "cashel.skills_loot.treasure"
-- How many drops the HUD can label at once, as `rpg_labels` keeps them.
local LABELS = 12

-- Lays one thing a table gave in the world: `one` is `{ item, count,
-- rarity }`. Gear rolls its numbers as it lands.
function Loot.lay(one, x, y, z, level, luck)
	local copy = Looks.put(one.item, x, if FLAT then y else y + 0.3, z, {})
	if not copy then
		game.log(`Skills and Loot: the game has no object called {one.item} for its loot to drop.`)
		return
	end
	local rarity = Book.by.rarities[one.rarity or ""]
	if pcall(game.set_copy, copy, Drop.count, one.count or 1) then
		game.set_copy(copy, Drop.level, level or 1)
		game.set_copy(copy, Drop.luck, luck or 0)
		game.set_copy(copy, Drop.least, if rarity then rarity.n else 0)
		-- Its `drop` behaviour rolls it as this ends.
		Looks.change(copy, Drop.landed, 0.05, "Linear", 1)
	end
end

-- Rolls one of the book's tables and lays what it gives round a place, for
-- whoever finds it. `luck` is in percent, `scatter` how wide it falls.
-- Answers how many things it laid.
function Loot.drop(id, x, y, z, level, luck, scatter)
	local found = Rules.roll_table(Book, id, level or 1, luck or 0, game.random)
	for i, one in ipairs(found) do
		local angle = (i + game.random()) / #found * math.pi * 2
		local out = (scatter or 1) * (if #found == 1 then 0.4 else 0.6 + game.random() * 0.5)
		local dx, dy = math.cos(angle) * out, math.sin(angle) * out
		if FLAT then
			Loot.lay(one, x + dx, y + dy * 0.4, z, level, luck)
		else
			Loot.lay(one, x + dx, y, z + dy, level, luck)
		end
	end
	return #found
end

-- Puts what a table gives straight into a pack, laying what doesn't fit
-- beside it. Answers how many things there were.
function Loot.fill(holder, id, level, luck)
	local x, y, z = game.position_xyz(holder)
	local found = Rules.roll_table(Book, id, level or 1, luck or 0, game.random)
	local from = nil
	for _, one in ipairs(found) do
		local slot = Gear.give(holder, one.item, one.count, nil, from)
		if type(slot) == "number" then
			from = slot
			Gear.roll(holder, slot, level, luck, one.rarity)
		elseif not slot then
			Loot.lay(one, x, y, z, level, luck)
		end
	end
	return #found
end

-- Who should have what a beaten or opened thing gives: whoever `source`
-- is, or whoever fired or holds it, else the nearest player's hero.
function Loot.finder(thing, source)
	for _, by in { (tries(game.event_hit)) or -1, source or -1 } do
		if by ~= thing and there(by) then
			if Heroes.is_hero(by) then
				-- What a summoned creature beats is its summoner's.
				local master = game.get(by, Common.Level.master)
				return if there(master) then master else by
			end
			local from = tries(game.get, by, Strike.by) or tries(game.holder, by)
			if from ~= thing and there(from) and Heroes.is_hero(from) then
				return from
			end
		end
	end
	local x, y, z = game.position_xyz(thing)
	for _, one in tries(game.nearby_xyz, x, y, z, 60, "rpg") or {} do
		if one ~= thing and game.player(one) then
			return one
		end
	end
	return nil
end

-- Gives out what a thing holds by one of the book's tables: experience to
-- its finder and every player's hero within `shares`, and its loot `into`
-- the world, its own pack or the finder's.
function Loot.give_out(thing, finder, id, level, shares, into, scatter)
	local loot = Book.by.loot[id]
	if not loot then
		game.log(`Skills and Loot: there is no loot table called {id}.`)
		return
	end
	local x, y, z = game.position_xyz(thing)
	local luck = if finder then Heroes.driven(finder, "luck", 0) else 0
	if loot.steps then
		local xp = Rules.work_out(loot.steps, { level = level })
		if finder then
			Heroes.give_xp(finder, xp)
		end
		for _, one in tries(game.nearby_xyz, x, y, z, shares, "rpg") or {} do
			if one ~= finder and one ~= thing and game.player(one) then
				Heroes.give_xp(one, xp)
			end
		end
	end
	if into == "own_pack" then
		Loot.fill(thing, id, level, luck)
	elseif into == "finder" and finder then
		Loot.fill(finder, id, level, luck)
	else
		Loot.drop(id, x, y, z, level, luck, scatter)
	end
end

---------------------------------------------------------------- treasure

-- The events that open something, and those that give a treasure out for
-- each choice of its `when`.
local OPENS = { used = true, clicked = true, open_treasure = true }
local WHEN = {
	beaten = { eliminated = true },
	opened = { used = true, clicked = true },
	touched = { touched = true },
	asked = {},
}

-- An event aimed at something with the `treasure` behaviour: the first of
-- its kind gives out what it holds, once. What stays in its own pack is
-- shown to whoever opens it, each time.
function Loot.treasure_event(self, name, source)
	local when = WHEN[game.setting(self, "when", TREASURE)]
	if not when then
		return
	end
	local gives = when[name] or name == "open_treasure"
	local into = game.setting(self, "into", TREASURE)
	local given = game.get(self, Treasure.given) > 0
	local opens = into == "own_pack" and (gives or OPENS[name]) and name ~= "eliminated" and (gives or given)
	if not opens and (given or not gives) then
		return
	end
	local finder = Loot.finder(self, source)
	local key = if name ~= "eliminated" and name ~= "open_treasure" then Heroes.key_of(self) else nil
	if key and not (finder and tries(game.pack_take, finder, key, 1)) then
		game.emit_with("treasure_locked", { by = finder, needs = key }, self)
		return
	end
	if gives and not given then
		game.set(self, Treasure.given, math.max(1, game.tick()))
		local level = game.setting(self, "level", TREASURE)
		if level < 1 then
			level = if Heroes.is_hero(self) then Heroes.level(self) elseif finder then Heroes.level(finder) else 1
		end
		Loot.give_out(self, finder, game.setting(self, "table", TREASURE), level, game.setting(self, "shares", TREASURE), into, game.setting(self, "scatter", TREASURE))
		if name ~= "eliminated" then
			local clip = game.setting(self, "clip", TREASURE)
			if clip ~= "" then
				Common.play(self, clip, true)
			end
			game.emit_with("treasure_opened", { by = finder }, self)
		end
	end
	if opens and finder then
		Heroes.open(finder, self)
	end
end

------------------------------------------------------------ gear that lies

-- What has just landed holds as many as its table gave, rolls its numbers
-- when it is gear, and shows its rarity: its glow, a beam for the better
-- ones, and a label for the HUD to draw.
function Loot.landed(self)
	local held = Gear.at(self, 1)
	if not held then
		return
	end
	local more = game.get(self, Drop.count) - held.count
	if more > 0 then
		tries(game.pack_give, self, held.id, more)
	elseif more < 0 then
		tries(game.pack_take, self, held.id, -more)
	end
	local least = Book.numbered.rarities[game.get(self, Drop.least)]
	Gear.roll(self, 1, game.get(self, Drop.level), game.get(self, Drop.luck), least and least.id)
	local rarity = Book.numbered.rarities[tries(game.pack_number, self, 1, "rarity") or 0]
	local x, y, z = game.position_xyz(self)
	if rarity then
		if not FLAT then
			local r, g, b = Common.rgb(rarity.colour)
			tries(game.set_glow, self, 0.25 + rarity.n * 0.15, r, g, b)
		end
		if rarity.beam then
			Looks.beam(self, x, y, z, rarity.colour)
			Looks.sound(rarity.sound)
		end
	end
	local board = tries(game.first_object, "rpg_labels")
	if board then
		local n = game.get(board, Labels.next) % LABELS + 1
		game.set(board, Labels.next, n)
		-- Its place in the book's items, for the label's words, before its
		-- rarity's number.
		local place = table.find(Book.items, Book.by.items[held.id]) or 0
		game.set_value(board, `rpg_labels.drop_{n}`, self, if rarity then place * 100 + rarity.n else 0, game.tick())
	end
end

return Loot
