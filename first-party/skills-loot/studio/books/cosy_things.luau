-- What the cosy book's items look like and do, and the lasting effects its
-- knacks give.
return {
	items = {
		["watering-can"] = { model = "can" },
		["fishing-rod"] = { model = "rod" },
		["straw-hat"] = { model = "head", colour = "#e2c06a" },
		["work-gloves"] = { model = "hand", colour = "#b98552" },
		["rain-boots"] = { model = "feet", colour = "#e0b23a" },
		["lucky-charm"] = { model = "ring", colour = "#7fc48a" },
		["grandmas-can"] = { model = "can", colour = "#ffd06a" },
		["honey-jar"] = { model = "potion", colour = "#f0a83a", restores = "energy", restores_by = 40 },
		["berry-pie"] = { model = "pie", colour = "#a8486a", restores = "energy", restores_by = 70 },
		["wildflower-seeds"] = { model = "sprout", colour = "#8fc46a", stack = 99, weight = 0 },
		["river-trout"] = { model = "fish", restores = "energy", restores_by = 25 },
		["coin"] = { model = "coin", stack = 9999, weight = 0 },
	},
	effects = {
		well_fed = { name = "Well fed", lasts = 20 },
		cup_of_tea = { name = "Cup of tea", lasts = 8 },
	},
}
