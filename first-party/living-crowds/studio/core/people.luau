-- People made from a few plain shapes, so a crowd can be seen and played
-- before anybody has drawn its characters. Each person is a list of parts
-- { name, shape, size = { across, up, along }, at = { x, y, z }, colour },
-- standing on 0 and facing along -z, in metres.

local people = {}

people.STYLES = {
	{ id = "rounded", label = "Rounded", about = "Soft pill shapes, for cartoon and low-poly games." },
	{ id = "blocky", label = "Blocky", about = "Square shapes, for voxel and block-built games." },
}

local SKINS = { "#f1c9a5", "#8d5a3a", "#d9a47a", "#5f3b26", "#e8b48c", "#b47a50" }
local HAIRS = { "#2b1d17", "#7a4a26", "#1c1c22", "#c9a35a", "#a9a4a0", "#54301e" }

people.PALETTES = {
	{
		id = "everyday",
		label = "Everyday",
		tops = { "#4f7dc9", "#c9574f", "#e8e4da", "#3f8f6b", "#e0a93b", "#6b5a8e", "#39424e", "#d98a9b" },
		bottoms = { "#2f3a4f", "#6e6259", "#24262b", "#8a8f98" },
	},
	{
		id = "festival",
		label = "Festival",
		tops = { "#ff5d8f", "#ffb02e", "#24c1a5", "#7a5cff", "#ff7a3d", "#35a7ff", "#f4f1e6", "#c3e24a" },
		bottoms = { "#30304a", "#f4f1e6", "#41627e", "#7b4b6b" },
	},
	{
		id = "medieval",
		label = "Old town",
		tops = { "#8b5a3c", "#6f7a4b", "#a8743c", "#7c3f34", "#cdbb93", "#4d5a68", "#927b5a", "#5d4a63" },
		bottoms = { "#4a3a2c", "#6b5b45", "#3a352e", "#7d6a4e" },
	},
	{
		id = "future",
		label = "Future",
		tops = { "#e9eef2", "#1fd1c7", "#2a2f3d", "#ff3d7f", "#8e9bb0", "#5b6cff", "#f2b705", "#171a22" },
		bottoms = { "#171a22", "#3c4457", "#d5dbe3", "#262b38" },
	},
	{
		id = "plain",
		label = "Plain grey",
		tops = { "#b8bcc2", "#9da2aa", "#cfd2d6", "#878d96" },
		bottoms = { "#6f757e", "#5d636c" },
	},
}

local function find(list, id)
	for _, entry in ipairs(list) do
		if entry.id == id then
			return entry
		end
	end
	return list[1]
end

-- Who a crowd is made of, first to last: their name, how tall they are,
-- how broad, how many there are of them beside the others, what is on
-- their head and whether they wear something long.
local WHO = {
	{ name = "Woman", tall = 1.66, broad = 0.92, share = 3, hair = "long" },
	{ name = "Man", tall = 1.78, broad = 1.05, share = 3, hair = "short" },
	{ name = "Child", tall = 1.18, broad = 0.8, share = 1, hair = "short" },
	{ name = "Woman in a coat", tall = 1.7, broad = 0.98, share = 2, hair = "bun", long = true },
	{ name = "Man in a hat", tall = 1.74, broad = 1.1, share = 2, hair = "hat" },
	{ name = "Older woman", tall = 1.58, broad = 1, share = 1, hair = "bun" },
	{ name = "Tall man", tall = 1.92, broad = 1, share = 1, hair = "short" },
	{ name = "Teenager", tall = 1.56, broad = 0.84, share = 1, hair = "long" },
	{ name = "Woman in a hat", tall = 1.64, broad = 0.94, share = 1, hair = "hat", long = true },
	{ name = "Broad man", tall = 1.76, broad = 1.22, share = 1, hair = "none" },
	{ name = "Little child", tall = 0.98, broad = 0.78, share = 1, hair = "long" },
	{ name = "Older man", tall = 1.68, broad = 1.04, share = 1, hair = "none" },
}
people.MOST = #WHO

local function part(name, shape, size, at, colour)
	return { name = name, shape = shape, size = size, at = at, colour = colour }
end

-- One person `who`, in the shapes of `style`.
local function build(who, style, skin, hair, top, bottom)
	local tall, broad = who.tall, who.broad
	-- A child's head is bigger beside the rest of them.
	local head = 0.13 * tall + 0.045
	local neck = tall - head
	local legs = if who.long then neck * 0.3 else neck * 0.5
	local wide = 0.25 * tall * broad
	local deep = wide * 0.62
	local block = style == "blocky"
	local shape = if block then "box" else "capsule"
	local ball = if block then "box" else "sphere"
	local parts = {
		part("Legs", shape, { wide * 0.8, legs + (if block then 0 else wide * 0.3), deep * 0.9 }, { 0, legs / 2, 0 }, bottom),
		part("Body", shape, { wide, neck - legs + (if block then 0 else 0.04), deep }, { 0, (neck + legs) / 2, 0 }, top),
		part("Arms", shape, { wide * 1.36, (neck - legs) * 0.62, deep * 0.55 }, { 0, neck - (neck - legs) * 0.42, 0 }, top),
		part("Head", ball, { head * 0.92, head, head * 0.96 }, { 0, neck + head / 2 - 0.02, 0 }, skin),
	}
	local over = neck + head
	if who.hair == "hat" then
		table.insert(parts, part("Hat", shape, { head * 0.95, head * 0.5, head * 0.95 }, { 0, over + head * 0.05, 0 }, bottom))
		table.insert(parts, part("Brim", ball, { head * 1.5, head * 0.1, head * 1.5 }, { 0, over - head * 0.16, 0 }, bottom))
	elseif who.hair ~= "none" then
		table.insert(parts, part("Hair", ball, { head * 1.02, head * 0.72, head * 1.02 }, { 0, over - head * 0.22, head * 0.1 }, hair))
		if who.hair == "long" then
			table.insert(parts, part("Hair behind", ball, { head * 0.9, head * 0.95, head * 0.4 }, { 0, over - head * 0.62, head * 0.42 }, hair))
		elseif who.hair == "bun" then
			table.insert(parts, part("Bun", ball, { head * 0.42, head * 0.42, head * 0.42 }, { 0, over - head * 0.12, head * 0.56 }, hair))
		end
	end
	return parts
end

-- `many` different people in a style and a palette, or in `tops`, a team's
-- or a guild's own colours. Each is { name, share, parts }, with what they
-- are like in words and colours for whoever draws them another way, and the
-- same asked again is the same people. `style` of the answer is the style.
function people.make(many, style, palette, tops)
	local wears = find(people.PALETTES, palette)
	if tops == nil or #tops == 0 then
		tops = wears.tops
	end
	local made = { style = find(people.STYLES, style).id }
	for i = 1, math.clamp(math.floor(many), 1, people.MOST) do
		local who = WHO[i]
		-- Steps that share no factor with the lists' lengths, so that skin,
		-- hair and clothes don't repeat together.
		local function pick(list, step)
			return list[((i - 1) * step) % #list + 1]
		end
		local hair = if string.find(who.name, "Older") then "#b9b5b0" else pick(HAIRS, 5)
		local skin, top, bottom = pick(SKINS, 5), pick(tops, 1), pick(wears.bottoms, 3)
		table.insert(made, {
			name = who.name,
			share = who.share,
			parts = build(who, made.style, skin, hair, top, bottom),
			tall = who.tall,
			broad = who.broad,
			hair = who.hair,
			long = who.long == true,
			skin = skin,
			hairs = hair,
			top = top,
			bottom = bottom,
		})
	end
	return made
end

return people
