-- The `melee` contract: what another plugin or a game's own script may ask
-- of a fight, whoever provides it. A game reaches it as
-- `require(game.ReplicatedStorage["contract-melee-1"])`, and names a fighter
-- by its number or by the part a script holds.
local Core = require(game.ReplicatedStorage["cashel-melee_combat-core"])
local Layer = require(game.ReplicatedStorage["cashel-melee_combat-layer"])

local Contract = {}

local function spot(o)
	local ok, x, y, z = pcall(game.world_position_xyz, o)
	if ok then
		return x, y, z
	end
	ok, x, y = pcall(game.position, o)
	return if ok then x else nil, y, 0
end

-- The number of an object given as a part a script holds, such as
-- `script.Parent` or what a `Touched` met. The game's own functions take
-- either, but a fight is kept and compared by number. nil for anything else.
local function number_of(o)
	if o == nil or type(o) == "number" then
		return o
	end
	local ok, kind = pcall(game.kind, o)
	if not ok or kind == nil then
		return nil
	end
	local alike = game.find_all(kind)
	if #alike > 1 then
		local x, y, z = spot(o)
		for _, one in ipairs(alike) do
			local ax, ay, az = spot(one)
			if ax == x and ay == y and az == z then
				return one
			end
		end
	end
	return alike[1]
end

-- Has a fighter nobody plays do something: "light", "heavy", "special",
-- "dodge", "parry", "guard" for so many seconds (60 at most), or "stop".
-- Answers whether it is a fighter that can.
function Contract.order(fighter, what, seconds)
	return Layer.order(number_of(fighter), what, seconds)
end

-- Strikes anything with health for `points`, from `by`, the way a named
-- blow such as "kick" or "slam" would. A fighter can block, parry or dodge
-- it. Answers "hit", "blocked", "parried", "dodged", "broken" or "missed".
function Contract.strike(target, by, points, shape)
	return Layer.hurt(number_of(target), number_of(by), points, shape)
end

-- Leaves a fighter open to blows for so many seconds, 60 at most.
function Contract.stagger(fighter, seconds)
	return Layer.stagger(number_of(fighter), seconds)
end

-- Puts another fighting style in a fighter's hands from now on, such as
-- "spear" when it picks one up, hitting with `power` (left out: its own).
-- "" gives it back the style and the moves it was made with. Answers whether
-- it is a fighter and there is such a style.
function Contract.take_up(fighter, style, power)
	return Layer.take_up(number_of(fighter), style, power)
end

-- Puts one of the game's Weapons in a fighter's hands from now on, by its id
-- or its name, such as "Iron Sword": what a shop, a chest or a pick-up hands
-- over. It hits with `power` (left out: its own). "" gives the fighter back
-- the one it was made with. Answers whether it is a fighter and the game has
-- such a Weapon.
function Contract.take_weapon(fighter, weapon, power)
	return Layer.take_weapon(number_of(fighter), weapon, power)
end

-- The id of the Weapon a fighter holds now, or nil when it fights with a
-- style alone or is no fighter. `game.data(id)` reads all it says.
function Contract.weapon(fighter)
	local f = Layer.see(number_of(fighter))
	return f and Layer.weapon_of(f)
end

-- The style a fighter fights with now, or nil for anything else.
function Contract.style(fighter)
	local f = Layer.see(number_of(fighter))
	return f and f.rules.style
end

-- What a fighter is doing: "ready", "wind_up", "strike", "recover",
-- "guard", "dodge", "hurt", "broken" or "down"; "" for anything else.
function Contract.doing(fighter)
	local me = Layer.peek(number_of(fighter))
	return if me then me.doing else ""
end

function Contract.is_guarding(fighter)
	return Contract.doing(fighter) == "guard"
end

-- Whom a fighter is fighting, or nil.
function Contract.target(fighter)
	local me = Layer.peek(number_of(fighter))
	if me and me.target ~= 0 and game.exists(me.target) then
		return me.target
	end
	return nil
end

-- The numbers of one of a fighter's moves by name: `wind`, `hit` and `rest`
-- in seconds, `damage`, `reach` in metres and the rest that `docs/moves.md`
-- lists. nil when it has no such move.
function Contract.move(fighter, name)
	local f = Layer.see(number_of(fighter))
	return f and f.set.moves[name]
end

Contract.STYLES = Core.STYLE_ORDER
Contract.SHAPES = Core.SHAPE_ORDER

return Contract
