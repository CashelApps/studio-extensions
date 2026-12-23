-- Heroes: everything with a level. The player's character, a companion, a
-- foe or a boss each carry the `levels` behaviour, whose state `rpg` keeps
-- what they have grown into; this reads that state, works their stats out
-- by the book, and gives them to the game.
local Rules = require(game.ReplicatedStorage["cashel-skills_loot-rules"])
local Book = require(game.ReplicatedStorage["cashel-skills_loot-book"])
local Common = require(game.ReplicatedStorage["cashel-skills_loot-common"])
local Looks = require(game.ReplicatedStorage["cashel-skills_loot-looks"])
local Gear = require(game.ReplicatedStorage["cashel-skills_loot-gear"])
local tries, has, whole, HEALTH = Common.tries, Common.has, Common.whole, Common.HEALTH
local Level, Cast, Treasure = Common.Level, Common.Cast, Common.Treasure

local Heroes = {}

-- How often a hero looks over its gear and effects, in ticks.
local LOOKS_EVERY = 10
-- The most slots a pack has.
local MOST_SLOTS = 200
-- The most health the engine's `health` keeps.
local MOST_HEALTH = 999
local LEVELS = "cashel.skills_loot.levels"
local ABILITIES = "cashel.skills_loot.abilities"
local RANKS = { Level.ranks_1, Level.ranks_2, Level.ranks_3, Level.ranks_4 }
local RAISED = { Level.raised_1, Level.raised_2 }
local WAITS = { Cast.wait_1, Cast.wait_2, Cast.wait_3, Cast.wait_4 }
-- What the HUD shows as an effect with no end.
local FOREVER = 99999999
local EFFECTS = Rules.effects(Book)
-- A wait is kept as the tick it is over and how long it is, in one number.
local WAIT = 1000000

-- Shared state keeps two numbers in a field; these read and write a list
-- of them over several.
local function read_pairs(object, fields)
	local packed = {}
	for _, field in ipairs(fields) do
		local a, b = game.get(object, field)
		table.insert(packed, a)
		table.insert(packed, b)
	end
	return packed
end

local function write_pairs(object, fields, packed)
	for i, field in ipairs(fields) do
		game.set(object, field, packed[i * 2 - 1] or 0, packed[i * 2] or 0)
	end
end

------------------------------------------------------------ what a hero is

function Heroes.is_hero(object)
	return has(object, "rpg")
end
local is_hero = Heroes.is_hero

-- A setting of a hero's `levels` behaviour.
local function set_to(hero, key)
	return tries(game.setting, hero, key, LEVELS)
end

function Heroes.level(hero)
	return if is_hero(hero) then math.max(1, game.get(hero, Level.level)) else 1
end
local level_of = Heroes.level

function Heroes.ranks(hero)
	return Rules.read_ranks(Book, read_pairs(hero, RANKS))
end

function Heroes.raised(hero)
	return Rules.read_raised(Book, read_pairs(hero, RAISED))
end

local function total(list)
	local sum = 0
	for _, n in pairs(list) do
		sum += n
	end
	return sum
end

-- Everything the rules need to know of a hero.
function Heroes.hero(hero)
	local class = Book.numbered.classes[game.get(hero, Level.class)]
	local gear, buffs = {}, {}
	for _, piece in ipairs(Gear.worn(hero)) do
		if piece.id then
			table.insert(gear, { id = piece.id, numbers = piece.numbers })
		end
	end
	for _, buff in ipairs(Book.buffs) do
		local seconds, stacks = tries(game.effect, hero, buff.id)
		if seconds then
			buffs[buff.id] = stacks or 1
		end
	end
	return {
		level = level_of(hero),
		class = class and class.id,
		ranks = Heroes.ranks(hero),
		raised = Heroes.raised(hero),
		gear = gear,
		buffs = buffs,
	}
end

-- A hero's stats, abilities and weapon worked out now. Anything that is no
-- hero has the book's own at level 1.
function Heroes.sheet(hero)
	return Rules.sheet(Book, if is_hero(hero) then Heroes.hero(hero) else { level = 1 })
end

-- One of a hero's stats; 0 for anything that is no hero.
function Heroes.stat(hero, id)
	if not is_hero(hero) then
		return 0
	end
	return tries(game.get, hero, "stats." .. id) or Heroes.sheet(hero).stats[id] or 0
end
local stat_of = Heroes.stat

-- What a hero's stats of one drive add up to, as they were last worked out.
function Heroes.driven(hero, drive, default)
	local sum = nil
	for _, stat in ipairs(Book.stats) do
		if stat.drives == drive then
			sum = (sum or 0) + stat_of(hero, stat.id)
		end
	end
	return sum or default
end

function Heroes.rank(hero, skill)
	return if is_hero(hero) then Heroes.ranks(hero)[skill] or 0 else 0
end

-- One number that changes whenever anything a hero's stats come from does,
-- and which of its slots hold something, as another.
local function mark_of(hero)
	local mark = game.get(hero, Level.level) * 7 + game.get(hero, Level.class) + 1
	local function mix(n)
		mark = (mark * 31 + n) % 1000000007
	end
	for _, fields in ipairs({ RANKS, RAISED }) do
		for _, n in ipairs(read_pairs(hero, fields)) do
			mix(n % 1000003)
			mix(n // 1000003 % 1000003)
		end
	end
	for _, piece in ipairs(Gear.worn(hero)) do
		if piece.id then
			for i = 1, #piece.id do
				mix(string.byte(piece.id, i))
			end
			for _, name in ipairs(Gear.NUMBERS) do
				mix(piece.numbers[name] or 0)
			end
		else
			mix(1)
		end
	end
	for i, buff in ipairs(Book.buffs) do
		local seconds, stacks = tries(game.effect, hero, buff.id)
		mix(if seconds then i * 100 + (stacks or 1) else 0)
	end
	return mark
end

---------------------------------------------------- giving stats to the game

-- Sets one of the engine's own settings on a hero while the game plays,
-- when the hero carries it and it isn't so already. Answers what it was.
local function live(hero, key, value, behaviour)
	local was = tries(game.setting, hero, key, behaviour)
	if type(was) ~= "number" then
		return nil
	end
	if was ~= value then
		tries(game.set_setting, hero, key, value, behaviour)
	end
	return was
end

-- Fills what a bar or health gained, so gear and levels never leave a hero
-- looking hurt: all of it, or only the room that is new.
local function room(points, was, most, fill)
	return if fill then most else math.min(most, points + math.max(0, most - was))
end

-- Works a hero out again and gives it to the game: its stats for screens
-- and scripts, its health, bars, speed, and the hits it lands and takes.
-- `fill` fills its health and bars too, as a new level does.
function Heroes.apply(hero, fill)
	local sheet = Heroes.sheet(hero)
	if has(hero, "stats") then
		for _, stat in ipairs(Book.stats) do
			tries(game.set, hero, "stats." .. stat.id, sheet.stats[stat.id])
		end
	end
	-- A foe may have a share of a hero's health and damage, or many times it.
	local tough = (set_to(hero, "tough") or 100) / 100
	local fierce = (set_to(hero, "fierce") or 100) / 100
	local health = Rules.driven(Book, sheet, "max_health", nil)
	-- Health past the most there can be makes each hit take less instead.
	local spread = 1
	if health and has(hero, "health") then
		health *= tough
		spread = math.min(1, MOST_HEALTH / math.max(1, health))
		local most = math.clamp(whole(health), 1, MOST_HEALTH)
		local was = live(hero, "most", most, "health")
		local points = game.get(hero, HEALTH)
		if was and points > 0 then
			game.set(hero, HEALTH, room(points, was, most, fill))
		end
	end
	for _, bar in ipairs(Rules.bars(Book)) do
		local most = Rules.driven(Book, sheet, "max_bar", nil, bar)
		if most and has(hero, bar) then
			most = math.clamp(whole(most), 1, 1000000)
			local was = live(hero, "most", most, bar)
			if was then
				tries(game.set, hero, bar .. ".points", room(game.get(hero, bar .. ".points"), was, most, fill))
			end
		end
		local back = Rules.driven(Book, sheet, "bar_regen", nil, bar)
		if back then
			live(hero, "rises", math.max(0, back), bar)
		end
	end
	-- What a stat makes of one of its status settings, in percent, `times`
	-- something else. With neither, the setting is the game's own.
	local function percent(drive, key, times, least, change)
		local value = Rules.driven(Book, sheet, drive, nil)
		if value or times ~= 1 then
			value = if not value then 100 elseif change then change(value) else value
			live(hero, key, math.clamp(whole(value * times), least, 1000), "status")
		end
	end
	percent("damage", "damage_dealt", fierce, 0)
	percent("defence", "damage_taken", spread, 1, Rules.left_of_hit)
	percent("speed", "move_speed", 1, 0)
	local xp = game.get(hero, Level.xp)
	game.set(hero, Level.xp, xp, Rules.xp_for(Book, level_of(hero)))
	local _, filled = game.get(hero, Level.seen)
	game.set(hero, Level.seen, mark_of(hero), filled)
	Heroes.settle_slots(hero, sheet.known)
	return sheet
end
local apply = Heroes.apply

------------------------------------------------------------------- growing

-- Gives a hero experience, more with a stat that drives `xp_gain`. Answers
-- how many levels it rose by.
function Heroes.give_xp(hero, amount)
	if not is_hero(hero) or type(amount) ~= "number" or amount <= 0 then
		return 0
	end
	amount *= 1 + Heroes.driven(hero, "xp_gain", 0) / 100
	local level, xp, gained = Rules.gain(Book, level_of(hero), game.get(hero, Level.xp), amount)
	game.set(hero, Level.level, level)
	game.set(hero, Level.xp, xp, Rules.xp_for(Book, level))
	if gained > 0 then
		game.set(hero, Level.points, game.get(hero, Level.points) + Book.levels.skill_points * gained)
		game.set(hero, Level.raises, game.get(hero, Level.raises) + Book.levels.stat_points * gained)
		local _, beside = game.get(hero, Level.rose)
		game.set(hero, Level.rose, game.tick(), beside)
		apply(hero, Book.levels.heals)
		local x, y, z = game.position_xyz(hero)
		Looks.ring(x, y, z, 2.6, "#ffd76a", 0.8, false)
		Looks.flash(x, y, z, 2.4, "#ffe9a8", 0.6)
		Looks.sound(Book.levels.sound)
		game.emit_with("level_up", { level = level, gained = gained }, hero)
	end
	return gained
end

-- Sets a hero's level outright, with the points it brings when `points` is
-- true: for a foe of a level, or a hero who starts further on.
function Heroes.set_level(hero, level, points)
	level = math.clamp(math.floor(level), 1, Book.levels.most)
	game.set(hero, Level.level, level)
	game.set(hero, Level.xp, 0, 0)
	if points then
		local skill, stat = Rules.points_at(Book, level)
		local _, spent = Rules.spent(Book, Heroes.ranks(hero))
		game.set(hero, Level.points, math.max(0, skill - spent))
		game.set(hero, Level.raises, math.max(0, stat - total(Heroes.raised(hero))))
	end
	apply(hero, true)
end

-- Learns a skill's next rank with the hero's points. False and why not
-- when it can't.
function Heroes.learn(hero, id)
	local of = Heroes.hero(hero)
	local points = game.get(hero, Level.points)
	local can, why = Rules.can_learn(Book, of, points, id)
	if not can then
		return false, why
	end
	of.ranks[id] = (of.ranks[id] or 0) + 1
	write_pairs(hero, RANKS, Rules.pack_ranks(Book, of.ranks))
	game.set(hero, Level.points, points - Book.by.skills[id].cost)
	apply(hero, false)
	game.emit_with("skill_learnt", { skill = id, rank = of.ranks[id] }, hero)
	return true
end

-- Puts stat points in a stat players may raise. Answers whether it did.
function Heroes.raise(hero, id, points)
	local stat = Book.by.stats[id]
	local left = game.get(hero, Level.raises)
	points = math.min(left, math.max(1, math.floor(points or 1)))
	if not stat or not stat.raise or points < 1 then
		return false
	end
	local raised = Heroes.raised(hero)
	local was = raised[id] or 0
	raised[id] = math.min(999, was + points)
	write_pairs(hero, RAISED, Rules.pack_raised(Book, raised))
	game.set(hero, Level.raises, left - (raised[id] - was))
	apply(hero, false)
	return raised[id] > was
end

-- Gives back every point a hero has spent on skills and stats.
function Heroes.reset(hero)
	local _, spent = Rules.spent(Book, Heroes.ranks(hero))
	local raised = total(Heroes.raised(hero))
	write_pairs(hero, RANKS, {})
	write_pairs(hero, RAISED, {})
	game.set(hero, Level.points, game.get(hero, Level.points) + spent)
	game.set(hero, Level.raises, game.get(hero, Level.raises) + raised)
	apply(hero, false)
end

-- Makes a hero one of the book's classes. The first class a hero takes
-- brings what the class starts with, worn where it can be.
function Heroes.set_class(hero, id)
	local class = Book.by.classes[id]
	if not class then
		return false
	end
	local first = game.get(hero, Level.class) == 0
	game.set(hero, Level.class, class.n)
	if first then
		for _, item in ipairs(class.items) do
			local slot = Gear.give(hero, item, 1)
			if type(slot) == "number" then
				Gear.roll(hero, slot, level_of(hero), 0, Book.rarities[1] and Book.rarities[1].id)
				Gear.wear(hero, slot)
			end
		end
	end
	apply(hero, true)
	game.emit_with("class_chosen", { class = id }, hero)
	return true
end

-- The one class a player may pick, or nil when there is a choice to make.
local function only_class()
	local only
	for _, class in ipairs(Book.classes) do
		if class.playable then
			if only then
				return nil
			end
			only = class
		end
	end
	return only
end

------------------------------------------------------ the slots of a hotbar

function Heroes.has_slots(hero)
	return has(hero, "rpg_abilities")
end
local has_slots = Heroes.has_slots

-- How many ability slots a hero has.
function Heroes.slots(hero)
	local slots = if has_slots(hero) then tries(game.setting, hero, "slots", ABILITIES) else nil
	return if type(slots) == "number" then slots else 0
end
local slots_of = Heroes.slots

-- The book's ability in a slot from 1 to 8, or nil.
function Heroes.in_slot(hero, slot)
	local low, high = game.get(hero, Cast.slots)
	return Book.numbered.abilities[(if slot <= 4 then low else high) // 1000 ^ ((slot - 1) % 4) % 1000]
end
local in_slot = Heroes.in_slot

local function wait_at(hero, slot)
	local low, high = game.get(hero, WAITS[(slot - 1) // 2 + 1])
	return if slot % 2 == 1 then low else high
end

-- Makes a slot wait some seconds before it is ready again.
function Heroes.set_wait(hero, slot, seconds)
	local length = math.clamp(game.ticks(seconds), 0, WAIT - 1)
	local wait = (game.tick() + length) * WAIT + length
	local field = WAITS[(slot - 1) // 2 + 1]
	local low, high = game.get(hero, field)
	if slot % 2 == 1 then
		game.set(hero, field, wait, high)
	else
		game.set(hero, field, low, wait)
	end
end

-- The seconds until a slot's ability is ready; 0 when it is.
function Heroes.left(hero, slot)
	return math.max(0, wait_at(hero, slot) // WAIT - game.tick()) / game.tick_rate()
end

-- Eight abilities by their numbers, 0 for none, in the two numbers of one
-- field: the slots, or what was taken out of them.
local function read_eight(hero, field)
	local low, high = game.get(hero, field)
	local list = {}
	for i = 0, 7 do
		list[i + 1] = (if i < 4 then low else high) // 1000 ^ (i % 4) % 1000
	end
	return list
end

local function write_eight(hero, field, list)
	local parts = { 0, 0 }
	for i = 1, 8 do
		parts[(i - 1) // 4 + 1] += (list[i] or 0) * 1000 ^ ((i - 1) % 4)
	end
	game.set(hero, field, parts[1], parts[2])
end

-- Remembers that a hero has an ability in no slot by choice, so nothing
-- puts it back, or forgets that once it is in one again.
local function set_out(hero, n, out)
	local list = read_eight(hero, Cast.out)
	local at = table.find(list, n)
	if at then
		table.remove(list, at)
	elseif not out then
		return
	end
	if out then
		table.insert(list, 1, n)
	end
	write_eight(hero, Cast.out, list)
end

-- Puts an ability in a slot, or empties the slot with nil. One already in
-- another slot swaps with what is here and takes its wait along, so moving
-- an ability never readies it, and a slot emptied while it waits goes on
-- waiting.
function Heroes.set_slot(hero, slot, id)
	local ability = if id then Book.by.abilities[id] else nil
	if slot < 1 or slot > 8 or (id and not ability) then
		return false
	end
	local now, waits = read_eight(hero, Cast.slots), read_pairs(hero, WAITS)
	local from = if ability then table.find(now, ability.n) else nil
	if from then
		now[from], now[slot] = now[slot], now[from]
		waits[from], waits[slot] = waits[slot], waits[from]
	else
		if now[slot] > 0 then
			set_out(hero, now[slot], true)
		end
		now[slot] = if ability then ability.n else 0
		if ability then
			set_out(hero, ability.n, false)
			waits[slot] = 0
		end
	end
	write_eight(hero, Cast.slots, now)
	write_pairs(hero, WAITS, waits)
	return true
end

-- Keeps a hero's slots in step with what it knows: an ability it no longer
-- knows leaves its slot, and one it has just come to know takes a free one,
-- but for those its player took out. What takes a free slot waits out what
-- the free ones still had to wait, so forgetting an ability and learning it
-- again never readies it.
function Heroes.settle_slots(hero, known)
	local slots = slots_of(hero)
	if slots < 1 then
		return
	end
	local knows = {}
	for _, id in ipairs(known) do
		knows[Book.by.abilities[id].n] = true
	end
	local now, out = read_eight(hero, Cast.slots), read_eight(hero, Cast.out)
	local waits = read_pairs(hero, WAITS)
	local held, free, longest, changed = {}, {}, 0, false
	for slot = 1, 8 do
		if now[slot] > 0 and (slot > slots or not knows[now[slot]]) then
			now[slot], changed = 0, true
		end
		if now[slot] > 0 then
			held[now[slot]] = true
		elseif slot <= slots then
			table.insert(free, slot)
			longest = math.max(longest, waits[slot])
		end
	end
	local kept, forgot = {}, false
	for _, n in ipairs(out) do
		if n > 0 and knows[n] and not held[n] then
			table.insert(kept, n)
			held[n] = true
		elseif n > 0 then
			forgot = true
		end
	end
	for _, id in ipairs(known) do
		local n = Book.by.abilities[id].n
		if not held[n] and free[1] then
			local slot = table.remove(free, 1)
			now[slot], waits[slot], changed = n, longest, true
		end
	end
	if changed then
		write_eight(hero, Cast.slots, now)
		write_pairs(hero, WAITS, waits)
	end
	if forgot then
		write_eight(hero, Cast.out, kept)
	end
end

--------------------------------------------------------- packs and chests

-- How far a hero may stand from the chest it has open.
local REACH = 5
-- How near a hero stands to what they open by hand.
local BESIDE = 2.5
local TREASURE = "cashel.skills_loot.treasure"
local BUFFS = { Cast.buffs_1, Cast.buffs_2 }

-- The chest a hero has open and still stands by, or nil.
function Heroes.opened(hero)
	local chest = game.get(hero, Level.open)
	if not Common.there(chest) then
		return nil
	end
	local ax, ay, az = game.position_xyz(hero)
	local bx, by, bz = game.position_xyz(chest)
	local _, _, _, far = Common.toward(ax, ay, az, bx, by, bz)
	return if far <= REACH then chest else nil
end

-- Shows a hero's player what something's pack holds, on the chest screen.
function Heroes.open(hero, chest)
	game.set(hero, Level.open, chest, game.tick())
end

function Heroes.close(hero)
	if game.get(hero, Level.open) >= 0 then
		game.set(hero, Level.open, -1, 0)
	end
end

-- What a hero's player can open where they stand: the nearest treasure that
-- opens by hand and still has something to show, or nil.
local function beside(hero)
	local x, y, z = game.position_xyz(hero)
	for _, one in tries(game.nearby_xyz, x, y, z, BESIDE, "rpg_treasure") or {} do
		if one ~= hero and game.setting(one, "by_hand", TREASURE) then
			local given = game.get(one, Treasure.given) > 0
			if given and game.setting(one, "into", TREASURE) == "own_pack" or not given and game.setting(one, "when", TREASURE) == "opened" then
				return one
			end
		end
	end
	return nil
end

-- The key a treasure still wants, or nil.
function Heroes.key_of(treasure)
	local key = game.setting(treasure, "key", TREASURE)
	return if key ~= "" and game.get(treasure, Treasure.given) == 0 then key else nil
end

-- Shows the HUD what a hero can open, as twice its number, and one more
-- while they lack its key.
local function show_beside(hero)
	local rose, was = game.get(hero, Level.rose)
	local one = beside(hero)
	local now = -1
	if one then
		local key = Heroes.key_of(one)
		now = 2 * one + (if key and (tries(game.pack_count, hero, key) or 0) < 1 then 1 else 0)
	end
	if now ~= was then
		game.set(hero, Level.rose, rose, now)
	end
end

-- The effects on a hero for the HUD: four at most, each as the tick it
-- ends, its number and its stacks in one number. One that stays until it
-- is taken away ends at the last tick there is.
local function show_buffs(hero)
	local shown = {}
	for _, effect in ipairs(EFFECTS) do
		local seconds, stacks = tries(game.effect, hero, effect.id)
		if seconds and #shown < #BUFFS * 2 then
			local ends = if seconds < 0 then FOREVER else game.tick() + game.ticks(seconds)
			table.insert(shown, (ends * 100 + effect.n) * 100 + math.clamp(stacks or 1, 1, 99))
		end
	end
	local held = read_pairs(hero, BUFFS)
	for i = 1, #BUFFS * 2 do
		if held[i] ~= (shown[i] or 0) then
			write_pairs(hero, BUFFS, shown)
			return
		end
	end
end

-- Puts an ability a hero knows in a slot for its player. One that comes
-- from no slot starts its wait, so taking it out and putting it back never
-- readies it sooner.
local function put(hero, slot, id)
	local sheet = Heroes.sheet(hero)
	if not table.find(sheet.known, id) then
		return
	end
	local new = true
	for i = 1, slots_of(hero) do
		local held = in_slot(hero, i)
		new = new and not (held and held.id == id)
	end
	if Heroes.set_slot(hero, slot, id) and new then
		Heroes.set_wait(hero, slot, Rules.ability(Book, sheet, id).cooldown)
	end
end

-- A place a screen names, as a whole number from 1 to `most`; nil when it
-- is anything else.
local function place(n, most)
	n = tonumber(n)
	n = if n then math.floor(n) else nil
	return if n and n >= 1 and n <= most then n else nil
end

-- Moves something a player dragged on a screen. `move` is what the screen
-- says of it: the groups and places it went from and to.
local function dragged(hero, move)
	local from, to = move.from_group, move.to_group
	local slots = slots_of(hero)
	-- The hotbar: an ability put in a slot, moved to another or taken out.
	-- One the hero knows but has in no slot is called "k-" and its id.
	if from == "known" and to == "hotbar" then
		local slot = place(move.to, slots)
		if slot and type(move.item) == "string" then
			put(hero, slot, string.sub(move.item, 3))
		end
		return
	elseif from == "hotbar" then
		local slot, other = place(move.from, slots), place(move.to, slots)
		local ability = slot and in_slot(hero, slot)
		if ability and to == "known" then
			Heroes.set_slot(hero, slot, nil)
		elseif ability and to == "hotbar" and other then
			Heroes.set_slot(hero, other, ability.id)
		end
		return
	end
	-- Packs: the hero's own, and the chest it has open.
	local function pack(group)
		if group == "bag" or group == "worn" then
			return hero
		end
		return if group == "chest" then Heroes.opened(hero) else nil
	end
	local one, other = pack(from), pack(to)
	local a, b = place(move.from, MOST_SLOTS), place(move.to, MOST_SLOTS)
	if one and other and a and b then
		tries(game.pack_move, one, a, other, b)
	end
end

------------------------------------------------------------- keeping a hero

-- A hero in text, to save: its numbers on the first line, then a line for
-- each slot of its pack. The points it had in all are kept, not those it
-- has left, so what it spent on a skill the book has lost comes back.
function Heroes.saved(hero)
	local first = { "1" }
	local function add(n)
		table.insert(first, string.format("%.0f", n))
	end
	local _, spent = Rules.spent(Book, Heroes.ranks(hero))
	add(game.get(hero, Level.level))
	local xp = game.get(hero, Level.xp)
	add(xp)
	add(game.get(hero, Level.points) + spent)
	add(game.get(hero, Level.raises) + total(Heroes.raised(hero)))
	add(game.get(hero, Level.class))
	for _, fields in ipairs({ RANKS, RAISED }) do
		for _, n in ipairs(read_pairs(hero, fields)) do
			add(n)
		end
	end
	for _, n in ipairs(if has_slots(hero) then read_pairs(hero, { Cast.slots, Cast.out }) else { 0, 0, 0, 0 }) do
		add(n)
	end
	local lines = { table.concat(first, " ") }
	for _, thing in ipairs(Gear.all(hero)) do
		local held = thing.held
		local row = { tostring(thing.slot), held.id, tostring(held.count) }
		if held.numbers.rarity then
			for _, name in ipairs(Gear.NUMBERS) do
				table.insert(row, tostring(held.numbers[name] or 0))
			end
		end
		table.insert(lines, table.concat(row, " "))
	end
	return table.concat(lines, "\n")
end

-- Makes a hero what `saved` wrote, by the book as it is now: a class,
-- skill, stat or item it no longer has is let go, and the points spent on
-- them come back. False, changing nothing, when it can't be read.
function Heroes.restore(hero, text)
	local lines = string.split(text, "\n")
	local first = string.split(lines[1], " ")
	if first[1] ~= "1" or #first ~= 22 then
		return false
	end
	local n = {}
	for i, part in ipairs(first) do
		n[i] = tonumber(part)
		if not n[i] then
			return false
		end
	end
	local ranks = Rules.read_ranks(Book, { table.unpack(n, 7, 14) })
	local raised = Rules.read_raised(Book, { table.unpack(n, 15, 18) })
	local _, spent = Rules.spent(Book, ranks)
	game.set(hero, Level.level, math.clamp(n[2], 1, Book.levels.most))
	game.set(hero, Level.xp, n[3], 0)
	game.set(hero, Level.points, math.max(0, n[4] - spent))
	game.set(hero, Level.raises, math.max(0, n[5] - total(raised)))
	game.set(hero, Level.class, if Book.numbered.classes[n[6]] then n[6] else 0)
	write_pairs(hero, RANKS, Rules.pack_ranks(Book, ranks))
	write_pairs(hero, RAISED, Rules.pack_raised(Book, raised))
	if has_slots(hero) then
		write_pairs(hero, { Cast.slots, Cast.out }, { table.unpack(n, 19, 22) })
	end
	local things = {}
	for i = 2, #lines do
		local row = string.split(lines[i], " ")
		local slot, count = place(row[1], MOST_SLOTS), tonumber(row[3])
		if slot and count then
			local numbers = {}
			for j, name in ipairs(Gear.NUMBERS) do
				numbers[name] = tonumber(row[3 + j]) or 0
			end
			table.insert(things, { slot = slot, held = { id = row[2], count = count, numbers = numbers } })
		end
	end
	Gear.fill(hero, things)
	return true
end

-- Where a player's hero is kept on their computer.
local function place_of(hero)
	return `hero_{game.player(hero) or 1}`
end

-- Saves a hero when its `saves` is on, and answers whether it is saved as
-- it is now. A match online keeps nothing.
function Heroes.save(hero)
	if set_to(hero, "saves") ~= true or not game.player(hero) or not Common.up(hero) then
		return false
	end
	local text = Heroes.saved(hero)
	local keeps, was = pcall(game.save_get, "rpg", place_of(hero))
	if not keeps then
		return false
	elseif was == text then
		return true
	end
	local done, why = pcall(game.save_set, "rpg", place_of(hero), text)
	if not done then
		game.log(`Skills and Loot: a hero could not be saved: {why}`)
	end
	return done
end

-- Forgets a saved hero, for a game that starts anew.
function Heroes.forget(hero)
	tries(game.save_set, "rpg", place_of(hero), "")
end

------------------------------------------------------------- tick by tick

-- What a hero is as it comes into play: the one saved, else one of its
-- `class` and `level`.
local function begin(hero)
	local saved = if set_to(hero, "saves") == true and game.player(hero) then tries(game.save_get, "rpg", place_of(hero)) else nil
	if type(saved) == "string" and saved ~= "" and Heroes.restore(hero, saved) then
		local class = if game.get(hero, Level.class) == 0 then only_class() else nil
		if class then
			Heroes.set_class(hero, class.id)
		end
		apply(hero, true)
		return
	end
	-- What brought it into play may have given it a level.
	local level = game.get(hero, Level.level)
	if level < 1 then
		level = (set_to(hero, "level") or 1) + math.floor(game.random() * ((set_to(hero, "varies") or 0) + 1))
	end
	game.set(hero, Level.level, math.clamp(level, 1, Book.levels.most))
	Gear.roll_all(hero, level, 0)
	local class = Book.by.classes[set_to(hero, "class") or ""]
	if not class and game.player(hero) ~= nil then
		class = only_class()
	end
	if class then
		Heroes.set_class(hero, class.id)
	end
	Heroes.set_level(hero, level, true)
end

-- What a player asked of their hero on a screen. The words come from their
-- machine, so everything is checked here.
local function asked(hero, words)
	local what, a, b = words[1], words[2], words[3]
	if what == "learn" and type(a) == "string" then
		Heroes.learn(hero, a)
	elseif what == "raise" and type(a) == "string" then
		Heroes.raise(hero, a, place(b, 999) or 1)
	elseif what == "slot" then
		local slot = place(a, slots_of(hero))
		if slot and type(b) == "string" then
			put(hero, slot, b)
		elseif slot then
			Heroes.set_slot(hero, slot, nil)
		end
	elseif what == "class" and type(a) == "string" and game.get(hero, Level.class) == 0 then
		local class = Book.by.classes[a]
		if class and class.playable then
			Heroes.set_class(hero, a)
		end
	elseif what == "reset" and set_to(hero, "resets") ~= false then
		Heroes.reset(hero)
	elseif what == "move" and type(a) == "table" then
		dragged(hero, a)
	elseif what == "sort" then
		Gear.sort(hero)
	elseif what == "take" or what == "put" or what == "take_all" then
		local chest = Heroes.opened(hero)
		if chest and what == "take_all" then
			Gear.take_all(chest, hero)
		elseif chest and place(a, MOST_SLOTS) then
			local from, to = chest, hero
			if what == "put" then
				from, to = hero, chest
			end
			Gear.take(from, place(a, MOST_SLOTS), to)
		end
	elseif what == "close" then
		Heroes.close(hero)
	end
end

-- The slots that hold something, one bit each for the first fifty, and
-- those that didn't last time, lowest first.
local function filled_of(hero, was)
	local filled, news = 0, {}
	for slot = 1, 50 do
		if game.pack_item(hero, slot) then
			local bit = 2 ^ (slot - 1)
			filled += bit
			if was // bit % 2 == 0 then
				table.insert(news, slot)
			end
		end
	end
	return filled, news
end

-- One tick of a hero.
function Heroes.tick(hero)
	local now = game.tick()
	local player = game.player(hero)
	local mark, filled = game.get(hero, Level.seen)
	if mark == 0 then
		begin(hero)
		if player then
			local seen = game.get(hero, Level.seen)
			game.set(hero, Level.seen, seen, (filled_of(hero, 0)))
		end
		return
	end
	if player then
		local words = tries(game.pressed_with, hero, "rpg")
		if words then
			asked(hero, words)
		end
		if tries(game.pressed, hero, "use") and Common.up(hero) then
			local one = beside(hero)
			if one then
				game.emit("used", one, hero)
			end
		end
	end
	if (now + hero) % LOOKS_EVERY ~= 0 then
		return
	end
	local _, leaves = game.get(hero, Level.master)
	if leaves > 0 and now >= leaves then
		local x, y, z = game.position_xyz(hero)
		Looks.flash(x, y, z, 1.4, "#c8d4ff", 0.4)
		game.despawn(hero)
		return
	end
	if not Common.up(hero) then
		Heroes.close(hero)
		return
	end
	if player then
		if not Heroes.opened(hero) then
			Heroes.close(hero)
		end
		show_beside(hero)
		if has_slots(hero) then
			show_buffs(hero)
		end
		local filled_now, news = filled_of(hero, filled)
		if filled_now ~= filled then
			-- What came with no numbers yet, from a trader or a recipe, rolls.
			local luck = if news[1] then Heroes.driven(hero, "luck", 0) else 0
			for _, slot in ipairs(news) do
				Gear.roll(hero, slot, level_of(hero), luck)
			end
			if news[1] then
				game.set(hero, Level.news, news[1], now)
			end
			game.set(hero, Level.seen, mark, filled_now)
		end
		-- A bigger pack fills its later slots once the first fifty are full.
		local slot = 50
		while slot < MOST_SLOTS and game.pack_item(hero, slot) do
			slot += 1
			Gear.roll(hero, slot, level_of(hero), 0)
		end
	end
	if mark_of(hero) ~= mark then
		apply(hero, false)
	end
	local back = Heroes.driven(hero, "health_regen", 0)
	if back > 0 and has(hero, "health") then
		-- Whole points, as many over time as the stat says.
		local rate = game.tick_rate()
		local points = math.floor(back * now / rate) - math.floor(back * (now - LOOKS_EVERY) / rate)
		if points > 0 then
			local most = tries(game.setting, hero, "most", "health") or MOST_HEALTH
			game.set(hero, HEALTH, math.max(game.get(hero, HEALTH), math.min(most, game.get(hero, HEALTH) + points)))
		end
	end
	if (now + hero) % (LOOKS_EVERY * 30) == 0 then
		Heroes.save(hero)
	end
end

-- Something hurt a hero: the number over it, unless an ability showed one.
function Heroes.hurt(hero, points)
	if set_to(hero, "numbers") ~= false and points and points > 0 and not Looks.numbered(hero) then
		Looks.number(hero, points, 0)
	end
end

return Heroes
