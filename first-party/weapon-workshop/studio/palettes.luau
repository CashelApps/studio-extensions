-- Colours that go together: ideas for a finish, each its main colour, its
-- second and what its lights glow. They are starting points to change.

local palettes = {}

palettes.LIST = {
	{ name = "Harbour", main = "#2f4a5e", second = "#d9c7a0", glow = "#ffd27a" },
	{ name = "Coral reef", main = "#ff6f5e", second = "#1f4e5f", glow = "#7df5e6" },
	{ name = "Night bus", main = "#23233b", second = "#f2b632", glow = "#ffcf4d" },
	{ name = "Mint tin", main = "#a9e5c9", second = "#3d5a57", glow = "#c9fff0" },
	{ name = "Dust road", main = "#b89b72", second = "#4a3f35", glow = "#ffb066" },
	{ name = "Blackcurrant", main = "#4b2a55", second = "#d8a7c9", glow = "#ff8ae2" },
	{ name = "Pine", main = "#31533f", second = "#c8b78a", glow = "#b7ff8a" },
	{ name = "Arctic", main = "#e8eef2", second = "#5a7f9c", glow = "#8adcff" },
	{ name = "Ember", main = "#2b2a2c", second = "#d9471e", glow = "#ff6a2a" },
	{ name = "Lemon ice", main = "#f6e96b", second = "#3f6c8a", glow = "#8affef" },
	{ name = "Rose gold", main = "#d9a38f", second = "#5b3a3f", glow = "#ffc7b0" },
	{ name = "Deep sea", main = "#0f3b46", second = "#3fd0b6", glow = "#3ffff0" },
	{ name = "Brick", main = "#9c4a36", second = "#e9d9bf", glow = "#ffa65c" },
	{ name = "Lavender", main = "#b9a7e6", second = "#46407a", glow = "#d0b3ff" },
	{ name = "Moss stone", main = "#7d8468", second = "#35382f", glow = "#d2ff70" },
	{ name = "Candy stripe", main = "#ff8fc0", second = "#fff2e2", glow = "#ff5aa8" },
	{ name = "Copper roof", main = "#4f9d8b", second = "#a85f37", glow = "#9cffd9" },
	{ name = "Storm", main = "#596273", second = "#1f242c", glow = "#a9c8ff" },
	{ name = "Marigold", main = "#f29a1f", second = "#39304a", glow = "#ffe070" },
	{ name = "Paper crane", main = "#f4efe4", second = "#c0392b", glow = "#ff9a8a" },
}

--- `count` of them that none of `finishes` is already made of, starting from
--- the place `seed` picks.
function palettes.ideas(finishes, count: number, seed: number?)
	local used = {}
	for _, finish in finishes do
		if finish.colours and finish.colours.main then
			used[string.lower(string.sub(finish.colours.main, 1, 7))] = true
		end
	end
	local out = {}
	local start = math.floor(seed or 0)
	for at = 0, #palettes.LIST - 1 do
		local idea = palettes.LIST[(start + at * 7) % #palettes.LIST + 1]
		if #out < count and not used[idea.main] then
			table.insert(out, idea)
		end
	end
	return out
end

return palettes
