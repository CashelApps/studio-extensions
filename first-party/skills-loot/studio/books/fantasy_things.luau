-- What the fantasy book's items look like and do, and the lasting effects
-- its abilities give.
return {
	items = {
		["iron-sword"] = { model = "sword" },
		["hunting-bow"] = { model = "bow" },
		["ash-staff"] = { model = "staff", colour = "#ff9a4a" },
		["leather-cap"] = { model = "head" },
		["chain-shirt"] = { model = "chest", colour = "#aab4be" },
		["travel-boots"] = { model = "feet" },
		["silver-ring"] = { model = "ring", colour = "#6fb7ff" },
		["dawnbreaker"] = { model = "sword", colour = "#ffd98a" },
		["red-potion"] = { model = "potion", colour = "#d9433f", health = 45 },
		["blue-potion"] = { model = "potion", colour = "#3f7fe0", restores = "mana", restores_by = 50 },
		["gold-coin"] = { model = "coin", stack = 9999, weight = 0 },
	},
	effects = {
		battle_cry = { name = "Battle cry", lasts = 10 },
		burning = { name = "Burning", lasts = 3, stat = "health", a_second = -6, damage_type = "fire" },
		chilled = { name = "Chilled", lasts = 3, scales = "move_speed", by = 55 },
	},
}
