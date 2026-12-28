-- What the sci-fi book's items look like and do, the lasting effects its
-- abilities give, and the turret one of them summons.
return {
	items = {
		["breach-shotgun"] = { model = "gun", colour = "#c06a42" },
		["pulse-rifle"] = { model = "gun", colour = "#8f8a5a" },
		["arc-pistol"] = { model = "gun", colour = "#3f8fa8" },
		["combat-helmet"] = { model = "head", colour = "#6f7f8f" },
		["plated-vest"] = { model = "chest", colour = "#7f90a4" },
		["mag-boots"] = { model = "feet", colour = "#5a6674" },
		["signal-ring"] = { model = "ring", colour = "#4fd8ff" },
		["sunspot"] = { model = "gun", colour = "#ffb03a" },
		["med-stim"] = { model = "potion", colour = "#4fd07a", health = 45 },
		["power-cell"] = { model = "potion", colour = "#4fc8ff", restores = "energy", restores_by = 50 },
		["credits"] = { model = "coin", colour = "#ffd24a", stack = 9999, weight = 0 },
	},
	effects = {
		overshield = { name = "Overshield", lasts = 10 },
		scorched = { name = "Scorched", lasts = 3, stat = "health", a_second = -6, damage_type = "heat" },
		chilled = { name = "Chilled", lasts = 1.5, scales = "move_speed", by = 45 },
	},
	helpers = {
		["sentry-turret"] = {
			name = "Sentry turret",
			model = "turret",
			colour = "#3f8fa8",
			fights = { class = "sentry", health = 60, slots = 1, every = 0.7 },
		},
	},
}
