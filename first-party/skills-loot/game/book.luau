-- The game's own book, read once as the game starts: every stat, skill,
-- ability, item and loot table it plays by.
--
-- The book is the game's module `rpg_book`, which the plugin never changes
-- unless someone asks it to. A game without one plays with an empty book.
local Rules = require(game.ReplicatedStorage["cashel-skills_loot-rules"])

local made = game.ReplicatedStorage:FindFirstChild("rpg_book")

return Rules.read(if made then require(made) else {})
