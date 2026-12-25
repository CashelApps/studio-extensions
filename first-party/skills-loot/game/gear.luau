-- The gear in a pack: the numbers each piece has rolled, what a hero wears,
-- and putting things on.
--
-- A piece of gear is one of the game's items whose type declares the
-- numbers below. The engine keeps them with each stack wherever it goes,
-- in a pack, a chest, a trade or a save, so a sword found rare stays that
-- sword.
local Rules = require(game.ReplicatedStorage["cashel-skills_loot-rules"])
local Book = require(game.ReplicatedStorage["cashel-skills_loot-book"])
local Common = require(game.ReplicatedStorage["cashel-skills_loot-common"])
local tries = Common.tries

local Gear = {}

-- The numbers gear keeps, in the order an item type declares them.
Gear.NUMBERS = Rules.NUMBERS
local NUMBERS = Gear.NUMBERS
local FIRST_AFFIX = table.find(NUMBERS, "affix_1")

-- The most slots a pack has.
local MOST_SLOTS = 200

-- Each question asked of a pack costs work, and a big one is read, sorted
-- or brought back within one tick, so the functions here ask only what they
-- need.

-- What a slot holds, with a piece of gear's numbers: `{ id, count, worn_on,
-- numbers }`, or nil when it is empty. `few` asks only its rarity and level.
function Gear.at(holder, slot, few)
	local id, count, _, worn_on = game.pack_item(holder, slot)
	if not id then
		return nil, worn_on
	end
	local numbers = {}
	local rarity = tries(game.pack_number, holder, slot, "rarity")
	if rarity ~= nil then
		numbers.rarity = rarity
		for i = 2, if few then 2 else #NUMBERS do
			local n = tries(game.pack_number, holder, slot, NUMBERS[i]) or 0
			numbers[NUMBERS[i]] = n
			-- Affixes fill from the first, so an empty one is the last.
			if n == 0 and i >= FIRST_AFFIX then
				break
			end
		end
	end
	return { id = id, count = count, worn_on = worn_on, numbers = numbers }, worn_on
end

-- What a hero wears: `{ slot, kind, id, numbers }` for each worn slot, with
-- no `id` for an empty one.
function Gear.worn(hero)
	local found = {}
	for slot = 1, MOST_SLOTS do
		local held, kind = Gear.at(hero, slot)
		if not kind then
			break
		end
		table.insert(found, { slot = slot, kind = kind, id = held and held.id, numbers = held and held.numbers })
	end
	return found
end

-- Writes a slot's numbers, its affixes from the first. A `fresh` piece has
-- none yet, so only what it gets is written.
local function write_numbers(holder, slot, numbers, fresh)
	local at = 1
	local function write(n)
		if n ~= 0 or not fresh then
			tries(game.pack_set_number, holder, slot, NUMBERS[at], n)
		end
		at += 1
	end
	for i, name in ipairs(NUMBERS) do
		local n = math.floor(numbers[name] or 0)
		if i < FIRST_AFFIX or n ~= 0 then
			write(n)
		end
	end
	while at <= #NUMBERS do
		write(0)
	end
end

-- Gives a slot's gear numbers, such as those of a saved piece. False when
-- it holds nothing that keeps them.
function Gear.set_numbers(holder, slot, numbers)
	if tries(game.pack_number, holder, slot, "rarity") == nil then
		return false
	end
	write_numbers(holder, slot, numbers, false)
	return true
end

-- Rolls the gear in a slot that has no rarity yet: what a trader sold, a
-- recipe made or a chest began with. `least` is the lowest rarity it may
-- have, by its id. Answers whether it rolled.
function Gear.roll(holder, slot, level, luck, least)
	local id = game.pack_item(holder, slot)
	local item = id and Book.by.items[id]
	if not item or not item.gear or tries(game.pack_number, holder, slot, "rarity") ~= 0 then
		return false
	end
	write_numbers(holder, slot, Rules.roll_gear(Book, id, level or 1, luck or 0, least, game.random), true)
	return true
end

-- The first and last slots of a pack that nothing is worn in. A pack made
-- smaller keeps what it held in the slots past its own, so those count too.
local function loose(holder)
	local first = 1
	while first <= MOST_SLOTS and select(4, game.pack_item(holder, first)) do
		first += 1
	end
	local last = first - 1 + (tonumber(tries(game.setting, holder, "slots", "pack")) or 0)
	while last < MOST_SLOTS and game.pack_item(holder, last + 1) do
		last += 1
	end
	return first, math.min(last, MOST_SLOTS)
end

-- Everything in a pack, worn or not: `{ slot, held }` for each full slot,
-- where `held` is what `Gear.at` answers.
function Gear.all(holder)
	local found = {}
	local _, last = loose(holder)
	for slot = 1, last do
		local held = Gear.at(holder, slot)
		if held then
			table.insert(found, { slot = slot, held = held })
		end
	end
	return found
end

-- Rolls everything in a pack that has no rarity yet.
function Gear.roll_all(holder, level, luck)
	local _, last = loose(holder)
	for slot = 1, last do
		Gear.roll(holder, slot, level, luck)
	end
end

-- The first empty slot from `slot` on that nothing is worn in, which is
-- where something new in a pack goes. Past the last when the pack is full.
local function empty_from(holder, slot)
	while slot <= MOST_SLOTS do
		local id, _, _, worn_on = game.pack_item(holder, slot)
		if not id and not worn_on then
			break
		end
		slot += 1
	end
	return slot
end

-- Puts something in a pack, as a piece with these numbers when it is gear.
-- Answers the slot it went to, true when it joined a stack, or false when
-- there was no room. Who gives many at once passes the last slot answered
-- as `from`, to look for the next one from there.
function Gear.give(holder, id, count, numbers, from)
	local slot = empty_from(holder, from or 1)
	if not tries(game.pack_give, holder, id, count) then
		return false
	elseif game.pack_item(holder, slot) ~= id then
		return true
	end
	if numbers and numbers.rarity and tries(game.pack_number, holder, slot, "rarity") ~= nil then
		write_numbers(holder, slot, numbers, true)
	end
	return slot
end

-- Puts what a slot holds on: in an empty worn slot of its kind, else in
-- place of what is worn there. Answers whether it did.
function Gear.wear(hero, slot)
	local worn = Gear.worn(hero)
	for _, full in ipairs({ false, true }) do
		for _, place in ipairs(worn) do
			-- A worn slot takes only its own kind, so asking is enough.
			if place.slot ~= slot and (place.id ~= nil) == full and tries(game.pack_move, hero, slot, hero, place.slot) then
				return true
			end
		end
	end
	return false
end

-- What sorting puts first: gear, the rarest and highest first, then what
-- piles up, by name and then the biggest pile.
local function rank_of(held)
	return {
		if held.numbers.rarity then 1 else 2,
		-(held.numbers.rarity or 0),
		-(held.numbers.level or 0),
		held.id,
		-held.count,
	}
end

local function before(a, b)
	for i = 1, #a do
		if a[i] ~= b[i] then
			return a[i] < b[i]
		end
	end
	return false
end

-- Puts what lies loose in a pack in order, with no gaps.
function Gear.sort(holder)
	local first, last = loose(holder)
	local at, order = {}, {}
	for slot = first, last do
		local held = Gear.at(holder, slot, true)
		if held then
			local thing = { rank = rank_of(held), slot = slot }
			at[slot] = thing
			table.insert(order, thing)
		end
	end
	table.sort(order, function(a, b)
		return before(a.rank, b.rank) or (not before(b.rank, a.rank) and a.slot < b.slot)
	end)
	for i, thing in ipairs(order) do
		local to = first + i - 1
		local from = thing.slot
		if from ~= to and tries(game.pack_move, holder, from, holder, to) then
			-- What lay there is now where this came from, unless the two
			-- joined in one pile.
			local other = at[to]
			at[to], at[from] = thing, nil
			thing.slot = to
			if other and game.pack_item(holder, from) then
				other.slot = from
				at[from] = other
			end
		end
	end
end

-- What a pack has loose, to move things to: `held`, the item in each full
-- slot from `first` to `last`, and `empty`, where to look for a free one.
local function room_in(holder)
	local first, last = loose(holder)
	local held = {}
	for slot = first, last do
		held[slot] = game.pack_item(holder, slot)
	end
	return { first = first, last = last, held = held, empty = first }
end

-- Moves what a slot holds to another pack with that `room`: on piles of its
-- own kind, then in the first empty slot. False when some of it is left.
local function move(from, slot, to, room)
	local id, had = game.pack_item(from, slot)
	if not id then
		return false
	end
	-- A piece of gear is never one of a pile.
	if tries(game.pack_number, from, slot, "rarity") == nil then
		for other = room.first, room.last do
			if room.held[other] == id then
				tries(game.pack_move, from, slot, to, other)
				local left, count = game.pack_item(from, slot)
				if left ~= id then
					return true
				elseif count >= had then
					-- Not the same after all, so the two swapped: back again.
					tries(game.pack_move, from, slot, to, other)
				else
					had = count
				end
			end
		end
	end
	while room.empty <= room.last and room.held[room.empty] do
		room.empty += 1
	end
	if room.empty > room.last or not tries(game.pack_move, from, slot, to, room.empty) then
		return false
	end
	room.held[room.empty] = id
	return true
end

-- Moves what a slot holds to another pack: on piles of its own kind with
-- room, then in the first empty slot. False when some of it is left.
function Gear.take(from, slot, to)
	return move(from, slot, to, room_in(to))
end

-- Moves everything loose in one pack to another, as far as it fits.
-- Answers whether nothing is left.
function Gear.take_all(from, to)
	local all = true
	local room = room_in(to)
	local first, last = loose(from)
	for slot = first, last do
		if game.pack_item(from, slot) and not move(from, slot, to, room) then
			all = false
		end
	end
	return all
end

-- Fills a pack with what `Gear.all` answered of one and nothing else, each
-- in its own slot when the pack still has it and otherwise where it fits.
function Gear.fill(holder, things)
	local _, last = loose(holder)
	local ids, counts = {}, {}
	for slot = 1, last do
		local id, count = game.pack_item(holder, slot)
		if id then
			if not counts[id] then
				table.insert(ids, id)
			end
			counts[id] = (counts[id] or 0) + count
		end
	end
	for _, id in ipairs(ids) do
		tries(game.pack_take, holder, id, counts[id])
	end
	table.sort(things, function(a, b)
		return a.slot < b.slot
	end)
	local from = 1
	for _, thing in ipairs(things) do
		local held = thing.held
		local slot = Gear.give(holder, held.id, held.count, held.numbers, from)
		if type(slot) == "number" then
			from = slot
			if slot ~= thing.slot then
				tries(game.pack_move, holder, slot, holder, thing.slot)
			end
		end
	end
end

return Gear
