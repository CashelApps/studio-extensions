-- A small sign for each kind of soldier, so a regiment reads at a glance on
-- the planner's map: steps of a drawing, on a square 24 wide round its
-- middle. The same signs are the pictures on the planner's Soldiers page.
local Signs = {}

-- What each step is: "fill" a shape, or "line" with how thick; then its
-- path, or "round" with a middle and how far it reaches.
Signs.of = {
	militia = {
		{ "line", 2, "path", { { "M", 0, 10 }, { "L", 0, -3 } } },
		{ "line", 2, "path", { { "M", -5.5, -9 }, { "L", -5.5, -5.5 }, { "Q", -5.5, -2, 0, -2 }, { "Q", 5.5, -2, 5.5, -5.5 }, { "L", 5.5, -9 } } },
		{ "line", 2, "path", { { "M", 0, -9 }, { "L", 0, -2 } } },
	},
	swordsmen = {
		{ "fill", 0, "path", { { "M", 8.5, -8.5 }, { "L", 8, -4.5 }, { "L", -1.5, 4 }, { "L", -4, 1.5 }, { "L", 4.5, -8 }, { "Z" } } },
		{ "line", 2.4, "path", { { "M", -6.5, -0.5 }, { "L", 0.5, 6.5 } } },
		{ "line", 2.6, "path", { { "M", -4, 4 }, { "L", -8, 8 } } },
	},
	spearmen = {
		{ "line", 2.2, "path", { { "M", -8, 8.5 }, { "L", 3.5, -3.5 } } },
		{ "fill", 0, "path", { { "M", 9, -9 }, { "L", 6.6, -1.4 }, { "L", 1.4, -6.6 }, { "Z" } } },
	},
	pikemen = {
		{ "line", 1.8, "path", { { "M", -6, 10 }, { "L", -6, -5 } } },
		{ "line", 1.8, "path", { { "M", 0, 10 }, { "L", 0, -5 } } },
		{ "line", 1.8, "path", { { "M", 6, 10 }, { "L", 6, -5 } } },
		{ "fill", 0, "path", { { "M", -6, -10.5 }, { "L", -3.6, -4.5 }, { "L", -8.4, -4.5 }, { "Z" } } },
		{ "fill", 0, "path", { { "M", 0, -10.5 }, { "L", 2.4, -4.5 }, { "L", -2.4, -4.5 }, { "Z" } } },
		{ "fill", 0, "path", { { "M", 6, -10.5 }, { "L", 8.4, -4.5 }, { "L", 3.6, -4.5 }, { "Z" } } },
	},
	heavy_infantry = {
		{ "fill", 0, "path", { { "M", 0, -10 }, { "L", 8, -7 }, { "L", 8, 0 }, { "Q", 7.5, 6.5, 0, 10 }, { "Q", -7.5, 6.5, -8, 0 }, { "L", -8, -7 }, { "Z" } } },
	},
	archers = {
		{ "line", 2.2, "path", { { "M", -4, -9.5 }, { "Q", 9, 0, -4, 9.5 } } },
		{ "line", 1.2, "path", { { "M", -4, -9.5 }, { "L", -4, 9.5 } } },
		{ "line", 1.8, "path", { { "M", -10, 0 }, { "L", 6, 0 } } },
		{ "fill", 0, "path", { { "M", 10, 0 }, { "L", 5, -2.8 }, { "L", 5, 2.8 }, { "Z" } } },
	},
	crossbowmen = {
		{ "line", 2.4, "path", { { "M", -9.5, -2 }, { "Q", 0, -10.5, 9.5, -2 } } },
		{ "line", 1.2, "path", { { "M", -9.5, -2 }, { "L", 0, 2 }, { "L", 9.5, -2 } } },
		{ "line", 2.8, "path", { { "M", 0, -5 }, { "L", 0, 10 } } },
		{ "fill", 0, "path", { { "M", 0, -11 }, { "L", 2.4, -6 }, { "L", -2.4, -6 }, { "Z" } } },
	},
	skirmishers = {
		{ "line", 1.8, "path", { { "M", -7, 9 }, { "L", 5, -5.5 } } },
		{ "line", 1.8, "path", { { "M", 7, 9 }, { "L", -5, -5.5 } } },
		{ "fill", 0, "path", { { "M", 8.5, -9.5 }, { "L", 6.8, -3.7 }, { "L", 2.7, -7.1 }, { "Z" } } },
		{ "fill", 0, "path", { { "M", -8.5, -9.5 }, { "L", -2.7, -7.1 }, { "L", -6.8, -3.7 }, { "Z" } } },
	},
	light_cavalry = {
		{ "line", 2, "path", { { "M", -4, 9 }, { "L", 6, 9 }, { "Q", 8, 2, 5.5, -3 }, { "Q", 3, -7.5, -1.5, -8 }, { "L", -3, -10.2 }, { "L", -4, -7 }, { "Q", -7.2, -3.5, -8.5, 1 }, { "L", -6, 3 }, { "L", -1, 0.5 }, { "Q", 0, 4, -4, 9 }, { "Z" } } },
	},
	heavy_cavalry = {
		{ "fill", 0, "path", { { "M", -4, 9.5 }, { "L", 6.5, 9.5 }, { "Q", 8.5, 2, 6, -3.5 }, { "Q", 3.5, -8, -1.5, -8.4 }, { "L", -3, -10.8 }, { "L", -4, -7.4 }, { "Q", -7.5, -3.8, -9, 1 }, { "L", -6, 3.4 }, { "L", -1, 0.6 }, { "Q", 0, 4.4, -4, 9.5 }, { "Z" } } },
	},
	gunners = {
		{ "line", 3, "path", { { "M", -9.5, 8.5 }, { "L", -4, 3.5 }, { "L", 4.5, -3.5 } } },
		{ "line", 1.6, "path", { { "M", -3, 3 }, { "L", -1.5, 6 } } },
		{ "fill", 0, "round", 7.5, -6.5, 2.6 },
		{ "fill", 0, "round", 3.4, -8.4, 1.7 },
		{ "fill", 0, "round", 9.4, -2.2, 1.5 },
	},
	riflemen = {
		{ "line", 2, "round", 0, 0, 7 },
		{ "line", 2, "path", { { "M", 0, -10.5 }, { "L", 0, -4.5 } } },
		{ "line", 2, "path", { { "M", 0, 4.5 }, { "L", 0, 10.5 } } },
		{ "line", 2, "path", { { "M", -10.5, 0 }, { "L", -4.5, 0 } } },
		{ "line", 2, "path", { { "M", 4.5, 0 }, { "L", 10.5, 0 } } },
	},
	artillery = {
		{ "fill", 0, "path", { { "M", -7.5, -0.5 }, { "L", 8.5, -8 }, { "L", 10, -4 }, { "L", -4.5, 4 }, { "Z" } } },
		{ "line", 2.2, "round", -2.5, 4.5, 5 },
		{ "fill", 0, "round", -2.5, 4.5, 1.2 },
	},
	beasts = {
		{ "line", 2.6, "path", { { "M", -4.5, -9 }, { "Q", -2.5, 0, -8.5, 8.5 } } },
		{ "line", 2.6, "path", { { "M", 1.5, -9 }, { "Q", 3.5, 0, -2.5, 9.5 } } },
		{ "line", 2.6, "path", { { "M", 7.5, -9 }, { "Q", 9.5, 0, 3.5, 8.5 } } },
	},
	giants = {
		{ "fill", 0, "round", -2, -7, 3.4 },
		{ "fill", 0, "path", { { "M", -9.5, 9.5 }, { "Q", -9.5, -2.2, -2, -2.2 }, { "Q", 5.5, -2.2, 5.5, 9.5 }, { "Z" } } },
		{ "fill", 0, "round", 9, 3.6, 1.5 },
		{ "fill", 0, "path", { { "M", 6.9, 9.5 }, { "Q", 6.9, 5.8, 9, 5.8 }, { "Q", 11.1, 5.8, 11.1, 9.5 }, { "Z" } } },
	},
	horde = {
		{ "fill", 0, "round", 0, -6.4, 2.6 },
		{ "fill", 0, "path", { { "M", -4.4, 2 }, { "Q", -4.4, -2.6, 0, -2.6 }, { "Q", 4.4, -2.6, 4.4, 2 }, { "Z" } } },
		{ "fill", 0, "round", -6.6, 0, 2.2 },
		{ "fill", 0, "path", { { "M", -10.6, 8 }, { "Q", -10.6, 3.4, -6.6, 3.4 }, { "Q", -2.6, 3.4, -2.6, 8 }, { "Z" } } },
		{ "fill", 0, "round", 6.6, 0, 2.2 },
		{ "fill", 0, "path", { { "M", 2.6, 8 }, { "Q", 2.6, 3.4, 6.6, 3.4 }, { "Q", 10.6, 3.4, 10.6, 8 }, { "Z" } } },
	},
}

-- Whose sign `name` wears: its own or, for a kind the game made, that of
-- the kind it is like.
local function wears(kinds, name: string): string
	local at, tries = name, 0
	while not Signs.of[at] and kinds[at] and kinds[at].like and tries < 8 do
		at, tries = kinds[at].like, tries + 1
	end
	return if Signs.of[at] then at else "swordsmen"
end

-- The picture of a kind's sign, in the plugin's folder.
function Signs.picture(kinds, name: string): string
	return `pictures/kind-{string.gsub(wears(kinds, name), "_", "-")}.png`
end

-- The sign for `name` as steps of a drawing, `big` steps wide.
function Signs.steps(kinds, name: string, tone: string, big: number)
	local s = big / 24
	local function part(n: number): number
		return math.floor(n * s * 10 + 0.5) / 10
	end
	local out = {}
	for _, sign in Signs.of[wears(kinds, name)] do
		local step: any
		if sign[3] == "round" then
			step = { step = "circle", x = part(sign[4]), y = part(sign[5]), r = part(sign[6]) }
		else
			local d = {}
			for i, to in sign[4] do
				local one: any = { to[1] }
				for j = 2, #to do
					one[j] = part(to[j])
				end
				d[i] = one
			end
			step = { step = "path", d = d }
		end
		if sign[1] == "fill" then
			step.fill = tone
		else
			step.stroke, step.width = tone, math.max(1, part(sign[2]))
		end
		table.insert(out, step)
	end
	return out
end

return Signs
