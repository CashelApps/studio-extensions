-- The `melee` contract: what another plugin or a game's own script may ask
-- of a fight, whoever provides it. A game reaches it as
-- `require(game.ReplicatedStorage["contract-melee-1"])`.
local Core = require(game.ReplicatedStorage["cashel-melee_combat-core"])
local Layer = require(game.ReplicatedStorage["cashel-melee_combat-layer"])

local Contract = {}

-- Has a fighter nobody plays do something: "light", "heavy", "special",
-- "dodge", "parry", "guard" for so many seconds (60 at most), or "stop".
-- Answers whether it is a fighter that can.
function Contract.order(fighter, what, seconds)
	return Layer.order(fighter, what, seconds)
end

-- Strikes anything with health for `points`, from `by`, the way a named
-- blow such as "kick" or "slam" would. A fighter can block, parry or dodge
-- it. Answers "hit", "blocked", "parried", "dodged", "broken" or "missed".
function Contract.strike(target, by, points, shape)
	return Layer.hurt(target, by, points, shape)
end

-- Leaves a fighter open to blows for so many seconds, 60 at most.
function Contract.stagger(fighter, seconds)
	return Layer.stagger(fighter, seconds)
end

-- Puts another fighting style in a fighter's hands from now on, such as
-- "spear" when it picks one up, hitting with `power` (left out: its own).
-- "" gives it back the style and the moves it was made with. Answers whether
-- it is a fighter and there is such a style.
function Contract.take_up(fighter, style, power)
	return Layer.take_up(fighter, style, power)
end

-- The style a fighter fights with now, or nil for anything else.
function Contract.style(fighter)
	local f = Layer.see(fighter)
	return f and f.rules.style
end

-- What a fighter is doing: "ready", "wind_up", "strike", "recover",
-- "guard", "dodge", "hurt", "broken" or "down"; "" for anything else.
function Contract.doing(fighter)
	local me = Layer.peek(fighter)
	return if me then me.doing else ""
end

function Contract.is_guarding(fighter)
	return Contract.doing(fighter) == "guard"
end

-- Whom a fighter is fighting, or nil.
function Contract.target(fighter)
	local me = Layer.peek(fighter)
	if me and me.target ~= 0 and game.exists(me.target) then
		return me.target
	end
	return nil
end

-- The numbers of one of a fighter's moves by name: `wind`, `hit` and `rest`
-- in seconds, `damage`, `reach` in metres and the rest that `docs/moves.md`
-- lists. nil when it has no such move.
function Contract.move(fighter, name)
	local f = Layer.see(fighter)
	return f and f.set.moves[name]
end

Contract.STYLES = Core.STYLE_ORDER
Contract.SHAPES = Core.SHAPE_ORDER

return Contract
