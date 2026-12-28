-- The army book: every stat a soldier has, the ready-made unit kinds, the
-- formations, and the reader for a game's own. It is plain data and text
-- reading, so the Studio tools, the battle rules and another engine's port
-- all use the same one.
local Book = {}

-- Every stat, in the order the planner shows them: its key, name, least,
-- most, what a kind that says nothing of it has, and what it does.
Book.stats = {
	{ "attack", "Attack", 0, 100, 30, "How well a soldier lands a blow." },
	{ "defence", "Defence", 0, 100, 30, "How well a soldier turns a blow from the front. Half counts on the flank, little from behind." },
	{ "armour", "Armour", 0, 100, 20, "How much of a wound armour takes." },
	{ "damage", "Damage", 1, 1000, 26, "How hard a blow or a shot wounds." },
	{ "pierce", "Armour piercing", 0, 100, 0, "How much of the enemy's armour a wound ignores, per cent." },
	{ "health", "Health", 1, 100000, 100, "What it takes to kill one soldier." },
	{ "reach", "Reach", 0.5, 30, 1.5, "How far a weapon reaches, metres. Long ones let the ranks behind fight too." },
	{ "walk", "Walk", 0.1, 60, 1.6, "Marching speed, metres a second." },
	{ "run", "Run", 0.1, 80, 3.6, "Running and charging speed, metres a second." },
	{ "charge", "Charge", 0, 200, 14, "How hard a charge at full run hits." },
	{ "brace", "Brace", 0, 100, 5, "How much of a frontal charge a standing regiment stops and turns back on it, and how well it fights riders and beasts." },
	{ "morale", "Morale", 1, 100, 60, "How much a regiment takes before it breaks." },
	{ "stamina", "Stamina", 1, 100, 60, "How slowly it tires." },
	{ "range", "Range", 0, 2000, 0, "How far it shoots, metres. 0 fights hand to hand only." },
	{ "accuracy", "Accuracy", 0, 100, 30, "How many of its shots hit, per cent, close up." },
	{ "reload", "Reload", 0.2, 120, 6, "Seconds between volleys." },
	{ "ammo", "Volleys", 0, 1000, 20, "How many volleys it carries." },
	{ "blast", "Blast", 0, 30, 0, "How wide a shot bursts, metres. 0 hits one soldier." },
	{ "file", "Side spacing", 0.2, 30, 1, "Metres from one soldier to the next beside it." },
	{ "rank", "Depth spacing", 0.2, 30, 1.2, "Metres from one soldier to the next behind it." },
	{ "fear", "Fear", 0, 100, 0, "How much it frightens the enemies it fights." },
}

-- The ready-made kinds. Their names say how they fight, not what they look
-- like: a game's own models make "heavy_cavalry" knights, tanks or beetles.
Book.kinds = {
	militia = { about = "Cheap and shaky. Fills a line.", soldiers = 120, attack = 20, defence = 18, armour = 5, damage = 22, morale = 40, stamina = 50 },
	swordsmen = { about = "Steady hand to hand fighters.", soldiers = 100, attack = 36, defence = 38, armour = 35, damage = 28, morale = 62, charge = 18 },
	spearmen = { about = "Hold a line and stop cavalry.", soldiers = 100, attack = 26, defence = 42, armour = 25, damage = 24, reach = 2.6, brace = 70, charge = 8, morale = 60, walk = 1.5, run = 3.2 },
	pikemen = { about = "Deep, slow, and deadly from the front.", soldiers = 140, attack = 28, defence = 34, armour = 20, damage = 26, reach = 5, brace = 90, charge = 6, morale = 62, walk = 1.3, run = 2.6 },
	heavy_infantry = { about = "Armoured shock troops.", soldiers = 80, attack = 48, defence = 44, armour = 65, damage = 36, pierce = 25, morale = 78, walk = 1.4, run = 3, charge = 26, stamina = 65 },
	archers = { about = "Long volleys, weak up close.", soldiers = 80, attack = 16, defence = 14, armour = 5, damage = 20, morale = 46, range = 90, accuracy = 32, reload = 6, ammo = 24, file = 1.2 },
	crossbowmen = { about = "Slow shots that go through armour.", soldiers = 70, attack = 20, defence = 20, armour = 20, damage = 36, pierce = 55, morale = 52, range = 75, accuracy = 38, reload = 10, ammo = 18, file = 1.2 },
	skirmishers = { about = "Loose, quick, and gone before you reach them.", soldiers = 50, attack = 22, defence = 18, armour = 5, damage = 22, morale = 50, walk = 2, run = 4.6, range = 40, accuracy = 36, reload = 5, ammo = 10, file = 2, rank = 2, stamina = 80, skirmish = 1 },
	light_cavalry = { about = "Fast flankers and hunters of archers.", soldiers = 40, attack = 34, defence = 28, armour = 20, damage = 30, health = 160, morale = 60, walk = 3, run = 10, charge = 45, file = 1.8, rank = 3, stamina = 80 },
	heavy_cavalry = { about = "One great charge that breaks a flank.", soldiers = 40, attack = 46, defence = 36, armour = 60, damage = 40, pierce = 20, health = 220, morale = 76, walk = 2.6, run = 8.5, charge = 90, reach = 2.5, file = 1.8, rank = 3.2, stamina = 60 },
	gunners = { about = "Short, frightening volleys.", soldiers = 80, attack = 22, defence = 20, armour = 5, damage = 60, pierce = 70, morale = 56, range = 70, accuracy = 26, reload = 14, ammo = 16, fear = 12, brace = 30 },
	riflemen = { about = "Long range fire from loose cover.", soldiers = 40, attack = 22, defence = 20, armour = 15, damage = 55, pierce = 60, morale = 66, range = 160, accuracy = 30, reload = 3, ammo = 60, file = 2.2, rank = 2.6 },
	artillery = { about = "Few, slow, and felt across the field.", soldiers = 8, attack = 10, defence = 10, armour = 10, damage = 180, pierce = 80, morale = 60, walk = 0.8, run = 1.2, range = 320, accuracy = 15, reload = 16, ammo = 30, blast = 2.5, file = 6, rank = 6, fear = 20 },
	beasts = { about = "Big animals that trample and terrify.", soldiers = 12, attack = 42, defence = 22, armour = 40, damage = 90, health = 1400, morale = 58, walk = 2.2, run = 6, charge = 140, reach = 3, file = 4.5, rank = 6, fear = 40 },
	giants = { about = "A handful that take a whole regiment to bring down.", soldiers = 3, attack = 60, defence = 34, armour = 45, damage = 260, pierce = 40, health = 4500, morale = 90, walk = 2.4, run = 4.6, charge = 120, reach = 6, file = 8, rank = 8, fear = 55 },
	horde = { about = "A tide with no nerves and no plan.", soldiers = 240, attack = 24, defence = 8, armour = 0, damage = 20, health = 70, morale = 100, walk = 1.4, run = 3.8, charge = 10, file = 0.9, rank = 0.9, fear = 25, stamina = 100 },
}
Book.kind_order = {
	"militia", "swordsmen", "spearmen", "pikemen", "heavy_infantry", "archers", "crossbowmen", "skirmishers",
	"light_cavalry", "heavy_cavalry", "gunners", "riflemen", "artillery", "beasts", "giants", "horde",
}

-- What a formation changes, in the order the planner shows them.
Book.traits = {
	{ "wide", "Width to depth", 0.05, 60, 5, "How many files wide it stands for each rank deep." },
	{ "spread", "Spread", 0.4, 6, 1, "How far apart its soldiers stand, times their own spacing." },
	{ "speed", "Speed", 0.1, 2, 1, "How fast it moves, times its soldiers' speed." },
	{ "front", "Front guard", -60, 60, 0, "Added to defence from the front." },
	{ "sides", "Weak sides", 0, 1.5, 1, "How much a flank or rear attack hurts it. 0 has no flank." },
	{ "press", "Charge", 0, 3, 1, "How hard it charges, times its soldiers' charge." },
	{ "hold", "Brace", -60, 60, 0, "Added to how well it stops a charge." },
	{ "cover", "Shots taken", 0.1, 2, 1, "How many shots find it, times the usual." },
	{ "turn", "Turning", 0.1, 3, 1, "How fast it wheels, times the usual." },
}

-- The ready-made formations. `shape` is how the ranks are drawn.
Book.formations = {
	line = { about = "Wide and shallow. Every file fights.", shape = "block", wide = 6 },
	deep = { about = "Half as wide, twice as deep. Hard to break through.", shape = "block", wide = 1.8, front = 3, hold = 8, turn = 1.1 },
	column = { about = "Narrow and quick. For marching, not fighting.", shape = "block", wide = 0.3, speed = 1.25, front = -10, press = 0.5, sides = 1.25, turn = 1.7 },
	square = { about = "Faces every way. Cavalry can't find a flank.", shape = "hollow", wide = 1, speed = 0.45, front = 14, sides = 0.15, press = 0.2, hold = 30, cover = 1.35 },
	wedge = { about = "Drives a charge through a line.", shape = "wedge", wide = 1.4, front = -6, press = 1.45, hold = -20, sides = 1.1 },
	loose = { about = "Half the shots miss. Weak hand to hand.", shape = "scatter", wide = 4, spread = 2.1, speed = 1.1, front = -10, press = 0.7, hold = -30, cover = 0.45, turn = 1.4 },
	shield_wall = { about = "Slow and locked together. Shrugs off arrows.", shape = "block", wide = 5, spread = 0.85, speed = 0.55, front = 16, press = 0.3, hold = 20, cover = 0.4, sides = 1.2, turn = 0.7 },
	ring = { about = "A last stand round the banner.", shape = "ring", wide = 1, speed = 0.25, front = 8, sides = 0, press = 0, hold = 20 },
}
Book.formation_order = { "line", "deep", "column", "square", "wedge", "loose", "shield_wall", "ring" }
Book.shapes = { "block", "hollow", "wedge", "ring", "scatter" }

local STAT, TRAIT = {}, {}
for _, row in Book.stats do
	STAT[row[1]] = row
end
for _, row in Book.traits do
	TRAIT[row[1]] = row
end
-- Words people write for a stat.
local ALSO = {
	armor = "armour", defense = "defence", speed = "walk", hp = "health", spears = "brace", shots = "ammo",
	volleys = "ammo", size = "soldiers", count = "soldiers", spacing = "file", depth = "rank", nerve = "morale",
	piercing = "pierce",
}

-- A name as the book keeps it: small letters, digits and `_`.
function Book.name(words: string): string
	local name = string.gsub(string.lower(words), "[^%w]+", "_")
	name = string.gsub(name, "^_+", "")
	return (string.gsub(name, "_+$", ""))
end

local function near(word: string, known): string?
	local best, least = nil, 4
	for name in known do
		-- Letters shared in order, a cheap likeness that catches a slip.
		local at, missed = 1, 0
		for i = 1, #word do
			local found = string.find(name, string.sub(word, i, i), at, true)
			if found and found - at < 3 then
				at = found + 1
			else
				missed += 1
			end
		end
		missed += math.abs(#name - #word)
		if missed < least or (missed == least and best and name < best) then
			best, least = name, missed
		end
	end
	return best
end

-- Reads "attack 40, armour 60%, run 5" into a table of numbers. With
-- `known` the stats or the traits. Answers nil and what is wrong.
local function read_numbers(text: string, known, words)
	local out = {}
	for part in string.gmatch(text, "[^,;\n]+") do
		local item = string.match(part, "^%s*(.-)%s*$")
		if item ~= "" then
			local word, number = string.match(item, "^([%a][%a_ ]-)%s*[:=]?%s*(%-?%d*%.?%d+)%%?$")
			if not word then
				return nil, `"{item}" should be a word and a number, such as {if known == TRAIT then "speed 0.8" else "attack 40"}`
			end
			local key = Book.name(word)
			if not known[key] and key ~= "soldiers" and key ~= "skirmish" then
				key = words and words[key] or key
			end
			local value = tonumber(number)
			local row = known[key]
			if row then
				if value < row[3] or value > row[4] then
					return nil, `{row[2]} is from {row[3]} to {row[4]}, not {number}`
				end
			elseif key == "soldiers" and known == STAT then
				if value < 1 or value > 2000 or value % 1 ~= 0 then
					return nil, `soldiers is a whole number from 1 to 2000, not {number}`
				end
			elseif key == "skirmish" and known == STAT then
				value = if value > 0 then 1 else 0
			else
				local like = near(key, known)
				return nil, `there is no "{word}"{if like then `; did you mean {like}?` else ""}`
			end
			out[key] = value
		end
	end
	return out
end

-- Reads one line of a regiment's own stats.
function Book.read(line: string)
	return read_numbers(line, STAT, ALSO)
end

-- The numbers of a kind, whole: its own over what a kind that says nothing
-- has. `own` are the game's own kinds.
function Book.kind(name: string, own)
	local said = own and own[name] or Book.kinds[name]
	if not said then
		return nil
	end
	local out = { soldiers = said.soldiers or 100, skirmish = said.skirmish or 0 }
	for _, row in Book.stats do
		out[row[1]] = said[row[1]] or row[5]
	end
	return out
end

-- The numbers of a formation, whole.
function Book.formation(name: string, own)
	local said = own and own[name] or Book.formations[name]
	if not said then
		return nil
	end
	local out = { shape = said.shape or "block" }
	for _, row in Book.traits do
		out[row[1]] = said[row[1]] or row[5]
	end
	return out
end

-- Reads a game's own list, a line for each: "ogres like beasts: soldiers
-- 20, attack 50". `like` starts from another; without it a kind starts from
-- swordsmen and a formation from a line. Lines that start with # are notes.
local function read_list(text: string, ready, known, words, starts: string, what: string)
	local out, order, wrong = {}, {}, {}
	local at = 0
	for line in string.gmatch(text .. "\n", "([^\n]*)\n") do
		at += 1
		local said = string.match(line, "^%s*(.-)%s*$")
		if said ~= "" and string.sub(said, 1, 1) ~= "#" then
			local head, numbers = string.match(said, "^([^:]+):%s*(.*)$")
			if not head then
				head, numbers = said, ""
			end
			local title, like = string.match(head, "^(.-)%s+like%s+(.-)%s*$")
			local name = Book.name(title or head)
			local from = Book.name(like or starts)
			local base = out[from] or ready[from]
			local shape = nil
			if known == TRAIT then
				local word = string.match(numbers, "shape%s*[:=]?%s*(%a+)")
				if word then
					shape = word
					numbers = string.gsub(numbers, ",?%s*shape%s*[:=]?%s*%a+", "", 1)
				end
			end
			local read, why = read_numbers(numbers, known, words)
			if name == "" then
				table.insert(wrong, `line {at}: name the {what} first, such as ogres: attack 50`)
			elseif not base then
				table.insert(wrong, `line {at}: there is no {what} called {from} to start from`)
			elseif not read then
				table.insert(wrong, `line {at}: {why}`)
			elseif shape and not table.find(Book.shapes, shape) then
				table.insert(wrong, `line {at}: the shape is one of {table.concat(Book.shapes, ", ")}, not {shape}`)
			elseif #order >= 32 and not out[name] then
				table.insert(wrong, `line {at}: a game keeps at most 32 of its own`)
			else
				local made = table.clone(base)
				made.about = nil
				made.like = from
				for key, value in read do
					made[key] = value
				end
				made.shape = shape or made.shape
				if not out[name] then
					table.insert(order, name)
				end
				out[name] = made
			end
		end
	end
	return out, order, wrong
end

-- A game's own kinds and the lines of `text` that don't read.
function Book.kinds_from(text: string)
	return read_list(text, Book.kinds, STAT, ALSO, "swordsmen", "kind")
end

-- A game's own formations and the lines of `text` that don't read.
function Book.formations_from(text: string)
	return read_list(text, Book.formations, TRAIT, nil, "line", "formation")
end

local function number(value: number): string
	if value % 1 == 0 then
		return string.format("%d", value)
	end
	return (string.gsub(string.gsub(string.format("%.3f", value), "0+$", ""), "%.$", ""))
end
Book.number = number

-- What a set of numbers changes from the kind or formation it starts from,
-- as the line that reads back to it.
function Book.write(numbers, from, rows): string
	local out = {}
	if rows == Book.stats and numbers.soldiers and numbers.soldiers ~= from.soldiers then
		table.insert(out, `soldiers {number(numbers.soldiers)}`)
	end
	for _, row in rows do
		local key = row[1]
		if numbers[key] and numbers[key] ~= (from[key] or row[5]) then
			table.insert(out, `{key} {number(numbers[key])}`)
		end
	end
	if rows == Book.stats and numbers.skirmish and numbers.skirmish ~= (from.skirmish or 0) then
		table.insert(out, `skirmish {number(numbers.skirmish)}`)
	end
	if rows == Book.traits and numbers.shape and numbers.shape ~= (from.shape or "block") then
		table.insert(out, `shape {numbers.shape}`)
	end
	return table.concat(out, ", ")
end

-- A rough worth of one regiment, for even sides: what it deals and how long
-- it lasts, by its own numbers.
function Book.worth(kind): number
	local soldiers = kind.soldiers or 100
	local blow = kind.damage * (0.45 + (kind.attack - 30) * 0.006) * (1 + kind.pierce * 0.004)
	local lasts = kind.health * (1 + kind.armour * 0.012) / (0.45 - math.min(kind.defence - 30, 60) * 0.005)
	local worth = math.sqrt(blow * lasts) * soldiers ^ 0.9
	worth *= 1 + (kind.morale - 60) * 0.006 + kind.charge * 0.002 + kind.brace * 0.0015 + (kind.run - 3.6) * 0.03 + kind.fear * 0.003
	if kind.range > 0 then
		worth *= 1 + kind.range * 0.002 + kind.accuracy * kind.damage / kind.reload * 0.0015 * (1 + kind.blast)
	end
	return math.floor(worth / 10 + 0.5)
end

return Book
