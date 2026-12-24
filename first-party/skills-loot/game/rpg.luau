-- Skills and Loot for a game's own scripts: everything they may ask of
-- heroes, abilities, gear and loot, in one table.
--
--     local Rpg = require(game.ReplicatedStorage["cashel-skills_loot-rpg"])
--     Rpg.give_xp(hero, 50)
--
-- What it all adds up to is in the game's own `rpg_book`, which the
-- Studio's Skills and Loot window writes. An update to the plugin replaces
-- this module and never the book.
local Book = require(game.ReplicatedStorage["cashel-skills_loot-book"])
local Common = require(game.ReplicatedStorage["cashel-skills_loot-common"])
local Looks = require(game.ReplicatedStorage["cashel-skills_loot-looks"])
local Gear = require(game.ReplicatedStorage["cashel-skills_loot-gear"])
local Heroes = require(game.ReplicatedStorage["cashel-skills_loot-heroes"])
local Casting = require(game.ReplicatedStorage["cashel-skills_loot-casting"])
local Loot = require(game.ReplicatedStorage["cashel-skills_loot-loot"])

-- Puts on what a slot of a pack holds; what it gives counts at once.
local function wear(hero, slot)
	local did = Gear.wear(hero, slot)
	if did and Heroes.is_hero(hero) then
		Heroes.apply(hero)
	end
	return did
end

return {
	-- The book, read and checked: `book.by.items.sword`, `book.abilities`.
	book = Book,

	-- Heroes: anything with the Level and stats behaviour.
	is_hero = Heroes.is_hero,
	level = Heroes.level,
	set_level = Heroes.set_level,
	give_xp = Heroes.give_xp,
	stat = Heroes.stat,
	sheet = Heroes.sheet,
	refresh = Heroes.apply,
	raise = Heroes.raise,
	rank = Heroes.rank,
	learn = Heroes.learn,
	reset = Heroes.reset,
	set_class = Heroes.set_class,
	save = Heroes.save,
	forget = Heroes.forget,
	open = Heroes.open,
	close = Heroes.close,
	opened = Heroes.opened,

	-- Abilities.
	use = Casting.use,
	aim = Casting.aim,
	land = Casting.land,
	in_slot = Heroes.in_slot,
	set_slot = Heroes.set_slot,
	left = Heroes.left,
	friends = Common.friends,

	-- Gear and loot.
	gear_at = Gear.at,
	worn = Gear.worn,
	wear = wear,
	give = Gear.give,
	roll = Gear.roll,
	sort = Gear.sort,
	take = Gear.take,
	take_all = Gear.take_all,
	drop = Loot.drop,
	lay = Loot.lay,
	fill = Loot.fill,
	give_out = Loot.give_out,

	-- Looks.
	ring = Looks.ring,
	flash = Looks.flash,
	line = Looks.line,
	number = Looks.number,
}
