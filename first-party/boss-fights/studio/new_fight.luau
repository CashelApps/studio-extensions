-- What the New fight page shows: the ready-made fights, and what the picked
-- one comes to for this game's player.
local Bar = require("./bar")
local Game = require("./game")
local Recipes = require("./recipes")
local Rules = require("../game/rules")
local Window = require("./window")

local ROLES = { boss = "Boss", elite = "Elite", soldier = "Soldier", shooter = "Shooter", helper = "Helper" }

function run()
	local look, state = Game.look(), Game.window()
	local picked = Recipes.FIGHTS[state.n_recipe or ""] and state.n_recipe or Recipes.ORDER[1]
	local cards = {}
	for _, id in ipairs(Recipes.ORDER) do
		local one = Recipes.FIGHTS[id]
		cards[id] = { name = one.name, label = one.label, variant = id == picked and "blue" or "default" }
	end

	-- The picked one as it would be made, with this game's player and the
	-- page's own choices.
	local plan = Recipes.FIGHTS[picked]
	local size = type(state.n_size) == "number" and state.n_size or 1
	local player, theirs = Window.player(look, state)
	local people, waves = Recipes.fit(picked, player, state.n_difficulty, size)
	local times = {}
	for _, wave in ipairs(waves) do
		for _, call in ipairs(wave) do
			times[call[1]] = (times[call[1]] or 0) + call[2]
		end
	end
	local who, attacks, phases = {}, 0, 0
	for i, one in ipairs(people) do
		local sheet = Rules.fighter(one.raw, "fighter")
		attacks += #sheet.attacks
		phases = math.max(phases, #sheet.phases)
		local hurts = 0
		for _, attack in ipairs(sheet.attacks) do
			hurts = math.max(hurts, attack.damage)
		end
		who[i] = {
			id = one.id, name = sheet.name, role = ROLES[sheet.role], count = times[i] and "× " .. times[i] or "Called in",
			health = sheet.health, attacks = #sheet.attacks, hurts = hurts,
		}
	end
	local facts = { attacks .. " attacks" }
	if phases > 1 then
		facts[#facts + 1] = phases .. " phases"
	end
	facts[#facts + 1] = #waves > 1 and #waves .. " waves" or #waves[1] == 1 and waves[1][1][2] == 1 and "One against one" or "One wave"
	facts[#facts + 1] = Rules.tidy(math.floor((plan.wide or 24) * size + 0.5)) .. " m across"
	local made = Game.book().book.fights[state.n_made or ""]
	return {
		made_there = made ~= nil, made = made and made.name .. " is in your game" or "",
		says = "", ready = Game.ready(look), not_ready = not Game.ready(look), cards = cards, picked = picked,
		name = plan.name, about = plan.about, who = who, facts = table.concat(facts, "  ·  "),
		player = `Set for a player who walks {Rules.tidy(math.floor(player.speed * 10 + 0.5) / 10)} m a second and has {math.floor(player.health + 0.5)} health.`,
		player_from = theirs.speed and "Read from this game's player." or #look.players == 0 and "The game has no player yet." or "How fast yours walks couldn't be read: say it on the Check page.",
		player_sure = theirs.speed ~= nil, has_bar = Bar.of(Game.hud()) ~= nil,
	}
end
