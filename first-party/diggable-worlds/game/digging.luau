-- What other plugins and the game's own scripts may ask of its digging:
-- how much of an ore somebody carries, giving and taking some, and lighting
-- a charge. A quest asks for ten iron, a workbench takes them, a chest
-- gives some, without any of them knowing how bags work.
local Digs = require(game.ReplicatedStorage["cashel-diggable_worlds-digs"])

local Digging = {}

-- The bag somebody carries, and which of the game's items `name` is.
local function look_up(who, name)
	local bag = game.has(who, "dig_bag") and who or (game.has(who, "digger") and Digs.bag_of(who)) or nil
	local sheet = Digs.sheet(Digs.site())
	return bag, sheet and Digs.Core.sheet_item(sheet, tostring(name))
end

-- How many of `item` somebody's bag holds: 0 for one they never dug, or
-- for somebody with no bag.
function Digging.holds(who, item)
	local bag, found = look_up(who, item)
	return if bag and found then game.get(bag, Digs.COUNTS[found.place]) or 0 else 0
end

-- Puts up to `amount` of `item` in somebody's bag, and says how many fit.
function Digging.give(who, item, amount)
	local bag, found = look_up(who, item)
	if not (bag and found) or amount <= 0 then
		return 0
	end
	found.count = math.min(amount, Digs.room(bag))
	if found.count > 0 then
		Digs.put(bag, { found })
	end
	return found.count
end

-- Takes `amount` of `item` out of somebody's bag. Takes none, and says so,
-- when they carry fewer.
function Digging.take(who, item, amount)
	local bag, found = look_up(who, item)
	if not (bag and found) or amount < 0 then
		return false
	end
	local field = Digs.COUNTS[found.place]
	local has = game.get(bag, field) or 0
	if has + 1e-6 < amount then
		return false
	end
	game.set(bag, field, math.max(has - amount, 0))
	Digs.recount(bag)
	return true
end

-- Lights a charge that waits, and says whether there was one to light.
function Digging.light(charge)
	if not game.has(charge, "dig_charge") or (game.get(charge, "dig_charge.left") or -1) >= 0 then
		return false
	end
	game.set(charge, "dig_charge.left", Digs.setting(charge, "charge", "fuse") or 0)
	return true
end

return Digging
