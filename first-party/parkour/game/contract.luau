-- The `parkour` contract: what another plugin or a game's own script may ask
-- of a character that does parkour, whoever provides it. A game reaches it
-- as `require(game.ReplicatedStorage["contract-parkour-1"])`.
local Parkour = require(game.ReplicatedStorage["cashel-parkour-engine"])

local Contract = {}

local runs = Parkour.runs

-- Has a character do "slide", "grapple", "dash", "jump" (off a wall or a
-- line, or over what is ahead) or "stop" on its next step. Answers whether
-- it is one that can.
function Contract.ask(character, what)
  if not runs(character) then
    return false
  end
  Parkour.ask(character, what)
  return true
end

-- Keeps a character from any parkour while `held`, as in a cutscene or a move
-- of the game's own. Its jumps are not posed either, so its own clips show.
function Contract.hold(character, held)
  if runs(character) then
    Parkour.hold(character, held)
  end
end

-- Has a character nobody plays do its moves as one with a player would, while
-- `driven`: a rival in a race, a partner, a trainer. It costs more than one of
-- a crowd.
function Contract.drive(character, driven)
  if runs(character) then
    Parkour.drive(character, driven)
  end
end

-- The move a character is in: "slide", "vault", "wall_run", "wall_climb",
-- "zipline", "grapple", "rail", "roll" or "dash", "carry" while it keeps the
-- speed one won, "none" on foot, and "" for anything without parkour.
function Contract.doing(character)
  return if runs(character) then (Parkour.doing(character)) else ""
end

-- How much flow a character has built by stringing moves together, 0 to 1.
function Contract.flow(character)
  if not runs(character) then
    return 0
  end
  local _, _, flow = Parkour.doing(character)
  return flow
end

-- What a character's rope would take hold of now, or nil.
function Contract.aimed(character)
  return if runs(character) then (Parkour.aimed(character)) else nil
end

-- One of a character's numbers in metres and seconds, as its steps use it:
-- "grapple_reach", "vault_height" or any other that docs/tuning.md lists.
function Contract.number(character, name)
  local n = if runs(character) then Parkour.tuned(character)[name] else nil
  return if type(n) == "number" then n else 0
end

return Contract
