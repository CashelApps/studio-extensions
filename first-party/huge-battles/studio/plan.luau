-- Planning a battle, with nothing of a game in it: reading an army written
-- as words, the classic ways to line one up, ready-made battles to start
-- from, and where each army stands on the field. Works in metres on flat
-- ground, so another engine's planner can use it as it is.
local Battle = require("game/core")
local Book = require("game/book")
local Say = require("./say")

local Plan = {}

---------------------------------------------------------------------------
-- An army in words
---------------------------------------------------------------------------

-- What else people call the ready-made kinds.
local ALSO = {
	swords = "swordsmen", swordsman = "swordsmen", infantry = "swordsmen", soldiers = "swordsmen", foot = "swordsmen",
	spears = "spearmen", spearman = "spearmen", pikes = "pikemen", pikeman = "pikemen", heavies = "heavy_infantry",
	knights = "heavy_cavalry", cavalry = "light_cavalry", riders = "light_cavalry", horsemen = "light_cavalry",
	horse = "light_cavalry", lancers = "heavy_cavalry", bows = "archers", bowmen = "archers", archer = "archers",
	crossbows = "crossbowmen", muskets = "gunners", musketeers = "gunners", rifles = "riflemen", snipers = "riflemen",
	guns = "artillery", cannons = "artillery", cannon = "artillery", catapults = "artillery", tanks = "heavy_cavalry",
	elephants = "beasts", monsters = "beasts", beast = "beasts", giant = "giants", zombies = "horde", swarm = "horde",
	peasants = "militia", levies = "militia", javelins = "skirmishers", scouts = "skirmishers",
}

local function find_kind(model, words: { string }, at: number): (string?, number)
	-- The longest name wins: "heavy cavalry" before "cavalry".
	for long = math.min(6, #words - at + 1), 1, -1 do
		local name = table.concat(words, "_", at, at + long - 1)
		if model.kinds[name] then
			return name, long
		elseif model.kinds[name .. "s"] then
			return name .. "s", long
		elseif ALSO[name] and model.kinds[ALSO[name]] then
			return ALSO[name], long
		end
	end
	return nil, 0
end

local function find_form(model, words: { string }, at: number): (string?, number)
	for long = math.min(6, #words - at + 1), 1, -1 do
		local name = table.concat(words, "_", at, at + long - 1)
		if model.forms[name] then
			return name, long
		end
	end
	return nil, 0
end

-- Reads "3 spearmen, 2 archers loose, heavy cavalry of 60 general" into a
-- list of regiments' settings. Each part is how many regiments, the kind,
-- and then any of: a formation, `of 120` soldiers, `general`, `standing`,
-- `after 60` seconds and `12 wide`. Stops with the words it can't read.
function Plan.read_army(model, text: string, most: number?)
	local out = {}
	for part in string.gmatch(text, "[^,;\n]+") do
		local words = {}
		for word in string.gmatch(string.lower(part), "[%w_]+") do
			table.insert(words, word)
		end
		if #words == 0 then
			continue
		end
		local at, many = 1, 1
		local first = string.match(words[1], "^x?(%d+)x?$")
		if first then
			many = tonumber(first) :: number
			at = 2
		elseif words[1] == "a" or words[1] == "an" or words[1] == "one" then
			at = 2
		end
		local kind, long = find_kind(model, words, at)
		if not kind then
			error(`There is no kind of soldier in "{Say.cut(string.match(part, "^%s*(.-)%s*$"), 60)}". The kinds are {table.concat(model.kind_order, ", ")}. Write each part as "3 spearmen" or "2 archers loose".`, 0)
		end
		at += long
		local said: any = { kind = kind }
		while at <= #words do
			local word, after = words[at], tonumber(words[at + 1] or "")
			local form, wide = find_form(model, words, at)
			if form then
				said.formation = form
				at += wide
			elseif word == "of" and after then
				said.soldiers = math.max(1, math.min(2000, after))
				at += 2
			elseif (word == "after" or word == "at") and after then
				said.arrive = math.max(0, math.min(4000, after))
				at += 2
			elseif tonumber(word) and (words[at + 1] == "wide" or words[at + 1] == "files") then
				said.files = math.max(0, math.min(500, tonumber(word) :: number))
				at += 2
			elseif tonumber(word) and (words[at + 1] == "strong" or words[at + 1] == "soldiers" or words[at + 1] == "men") then
				said.soldiers = math.max(1, math.min(2000, tonumber(word) :: number))
				at += 2
			elseif word == "general" then
				said.general = true
				at += 1
			elseif word == "standing" or word == "stands" or word == "stand" then
				said.stands = true
				at += 1
			elseif word == "with" or word == "in" or word == "a" or word == "the" or word == "seconds" or word == "regiments"
				or word == "regiment" or word == "formation" or word == "each" or word == "s" then
				at += 1
			else
				error(`"{Say.cut(word, 40)}" in "{Say.cut(string.match(part, "^%s*(.-)%s*$"), 60)}" isn't something a regiment can be. After the kind, say a formation ({table.concat(model.form_order, ", ")}), "of 120", "general", "standing", "after 60" or "20 wide".`, 0)
			end
		end
		if many < 1 then
			error(`"{Say.cut(string.match(part, "^%s*(.-)%s*$"), 60)}" is nobody. Leave that part out, or ask for one or more.`, 0)
		end
		for i = 1, many do
			if #out >= (most or 120) then
				error(`That is more than {most or 120} regiments in one army. Use fewer, bigger ones: a regiment holds up to 2,000 soldiers.`, 0)
			end
			local one = table.clone(said)
			-- One general to an army is enough.
			one.general = if said.general and i == 1 then true else nil
			table.insert(out, one)
		end
	end
	if #out == 0 then
		error('An army needs somebody in it. Write it as "3 spearmen, 2 archers, heavy cavalry, swordsmen general".', 0)
	end
	return out
end

-- An army written back as the words that make it.
function Plan.write_army(list): string
	local out, last, many = {}, nil, 0
	local function close()
		if last then
			table.insert(out, if many > 1 then `{many} {last}` else last)
		end
	end
	for _, s in list do
		local words = string.gsub(s.kind, "_", " ")
		if s.formation and s.formation ~= "line" then
			words ..= " " .. string.gsub(s.formation, "_", " ")
		end
		if s.soldiers and s.soldiers > 0 then
			words ..= ` of {s.soldiers}`
		end
		if s.general then
			words ..= " general"
		end
		if words == last then
			many += 1
		else
			close()
			last, many = words, 1
		end
	end
	close()
	return table.concat(out, ", ")
end

---------------------------------------------------------------------------
-- Lining an army up
---------------------------------------------------------------------------

Plan.styles = {
	line = { name = "Battle line", about = "Foot in one long line, shooters behind it, riders on both wings." },
	two_lines = { name = "Two lines", about = "Half the foot waits behind the other half to fill a gap." },
	checkerboard = { name = "Checkerboard", about = "Gaps in the front that the second line stands behind." },
	strong_centre = { name = "Strong centre", about = "The best foot massed deep in the middle to break through." },
	strong_wing = { name = "Strong wing", about = "One heavy wing leads and the rest hangs back." },
	crescent = { name = "Crescent", about = "The wings lean forward to close round the enemy." },
	column = { name = "Marching column", about = "One behind the other, for an ambush or a long road." },
}
Plan.style_order = { "line", "two_lines", "checkerboard", "strong_centre", "strong_wing", "crescent", "column" }

-- Metres between regiments side by side, and between one line and the next.
local ASIDE, BEHIND = 5, 9

-- What a regiment is for, from its numbers alone, so a game's own kinds
-- find their place too.
function Plan.role(kind): string
	if kind.blast > 0 then
		return "guns"
	elseif kind.skirmish == 1 then
		return "screen"
	elseif kind.range > 0 then
		return "shoot"
	elseif kind.charge >= 40 and kind.run >= 6 then
		return "ride"
	end
	return "foot"
end

-- Sorts by worth, best first; the same worth keeps the order it was in.
local function best_first(list)
	for i, unit in list do
		unit.order = i
	end
	table.sort(list, function(a, b)
		if a.worth ~= b.worth then
			return a.worth > b.worth
		end
		return a.order < b.order
	end)
	return list
end

-- The best in the middle and the rest out to each side in turn.
local function from_middle(list)
	local out = {}
	for i, unit in best_first(list) do
		if i % 2 == 0 then
			table.insert(out, 1, unit)
		else
			table.insert(out, unit)
		end
	end
	return out
end

-- Puts `list` side by side, middled on `u`, their fronts on `v`. Answers
-- how wide they stand and how deep the deepest is.
local function row(list, u: number, v: number, gap: number?): (number, number)
	local aside = gap or ASIDE
	local wide, deep = -aside, 0
	for _, unit in list do
		wide += unit.hw * 2 + aside
		deep = math.max(deep, unit.hd * 2)
	end
	local at = u - wide / 2
	for _, unit in list do
		unit.u = at + unit.hw
		unit.v = v - unit.hd
		at += unit.hw * 2 + aside
	end
	return math.max(0, wide), deep
end

-- `row`, in as many lines as it takes to keep within `most` metres wide.
local function rows(list, u: number, v: number, most: number): (number, number)
	local widest, deep = 0, 0
	local line, wide = {}, 0
	local function close()
		if #line > 0 then
			local w, d = row(line, u, v - deep)
			widest = math.max(widest, w)
			deep += d + BEHIND
		end
		line, wide = {}, 0
	end
	for _, unit in list do
		if #line > 0 and wide + unit.hw * 2 + ASIDE > most then
			close()
		end
		table.insert(line, unit)
		wide += unit.hw * 2 + ASIDE
	end
	close()
	return widest, math.max(0, deep - BEHIND)
end

-- Lines up `units`, each with `hw`, `hd`, `role`, `worth` and maybe
-- `general`: gives each its `u` to the right and `v` ahead of the army's
-- front middle. Answers half how wide the army is and how deep.
function Plan.line_up(units, style: string, most: number?): (number, number)
	local widest = most or 360
	local foot, shoot, ride, screen, guns, general = {}, {}, {}, {}, {}, {}
	local roles = { foot = foot, shoot = shoot, ride = ride, screen = screen, guns = guns }
	for _, unit in units do
		if unit.general then
			table.insert(general, unit)
		else
			table.insert(roles[unit.role] or foot, unit)
		end
	end
	if style == "column" then
		-- Riders lead and guns come last, one behind the other.
		local v = 0
		for _, list in { screen, ride, foot, general, shoot, guns } do
			for _, unit in list do
				unit.u, unit.v = 0, v - unit.hd
				v -= unit.hd * 2 + ASIDE
			end
		end
	else
		if #foot == 0 then
			-- An army with no foot puts what it has in front.
			foot, shoot = if #shoot > 0 then shoot else ride, if #shoot > 0 then {} else shoot
			if foot == ride then
				ride = {}
			end
		end
		foot = from_middle(foot)
		local wide, deep = 0, 0
		if style == "two_lines" or style == "checkerboard" then
			local front, back = {}, {}
			for i, unit in best_first(foot) do
				table.insert(if i <= math.ceil(#foot / 2) then front else back, unit)
			end
			front, back = from_middle(front), from_middle(back)
			local gap = ASIDE
			if style == "checkerboard" and #back > 0 then
				-- Room in the front for a second line's regiment to come up.
				local room = 0
				for _, unit in back do
					room = math.max(room, unit.hw * 2)
				end
				gap = room + ASIDE
			end
			local w1, d1 = row(front, 0, 0, gap)
			local w2, d2 = row(back, 0, -d1 - BEHIND * 1.6, gap)
			wide, deep = math.max(w1, w2), d1 + (if #back > 0 then BEHIND * 1.6 + d2 else 0)
		elseif style == "strong_centre" and #foot >= 3 then
			-- A third of them, the best, two deep in the middle.
			best_first(foot)
			local core, rest = {}, {}
			for i, unit in foot do
				table.insert(if i <= math.max(2, math.ceil(#foot / 3)) then core else rest, unit)
			end
			local lead, follow = {}, {}
			for i, unit in core do
				table.insert(if i % 2 == 1 then lead else follow, unit)
			end
			local w1, d1 = row(lead, 0, 6)
			local w2, d2 = row(follow, 0, 6 - d1 - ASIDE)
			local middle = math.max(w1, w2)
			local left, right = {}, {}
			for i, unit in rest do
				table.insert(if i % 2 == 1 then left else right, unit)
			end
			local wl, wr = 0, 0
			for _, unit in left do
				wl += unit.hw * 2 + ASIDE
			end
			for _, unit in right do
				wr += unit.hw * 2 + ASIDE
			end
			local _, dl = row(left, -middle / 2 - wl / 2, 0)
			local _, dr = row(right, middle / 2 + wr / 2, 0)
			wide, deep = middle + 2 * math.max(wl, wr), math.max(d1 + ASIDE + d2 - 6, dl, dr)
		elseif style == "strong_wing" and #foot >= 2 then
			-- The best on the right and ahead; each to its left hangs back.
			best_first(foot)
			local line = {}
			for i = #foot, 1, -1 do
				table.insert(line, foot[i])
			end
			local w, d = row(line, 0, 0)
			for i, unit in line do
				unit.v -= (#line - i) * math.min(9, 60 / #line)
			end
			wide, deep = w, d + (#line - 1) * math.min(9, 60 / #line)
		else
			wide, deep = rows(foot, 0, 0, widest)
			if style == "crescent" then
				local reach = math.max(1, wide / 2)
				for _, unit in foot do
					local out = math.abs(unit.u) / reach
					unit.v += out * out * math.min(45, reach * 0.4)
					-- And turned in a little.
					unit.lean = -unit.u / reach * 0.35
				end
			end
		end
		if #screen > 0 then
			-- Out in front of everybody.
			local ahead = 0
			for _, unit in screen do
				ahead = math.max(ahead, unit.hd * 2)
			end
			rows(screen, 0, BEHIND + 6 + ahead, widest)
		end
		if #shoot > 0 then
			local w, d = rows(from_middle(shoot), 0, -deep - BEHIND, widest)
			wide, deep = math.max(wide, w), deep + BEHIND + d
		end
		if #ride > 0 then
			-- Half on each wing; a strong wing takes most of them.
			local left, right = {}, {}
			for i, unit in best_first(ride) do
				local to_right = i % 2 == 1
				if style == "strong_wing" then
					to_right = i % 3 ~= 0
				end
				table.insert(if to_right then right else left, unit)
			end
			local ahead = if style == "crescent" then math.min(45, wide * 0.2) else -3
			local more = 0
			for i, wing in { right, left } do
				local out = wide / 2 + ASIDE * 1.6
				for _, unit in wing do
					unit.u = (out + unit.hw) * (if i == 1 then 1 else -1)
					unit.v = ahead - unit.hd
					unit.lean = if style == "crescent" then (if i == 1 then -0.35 else 0.35) else nil
					out += unit.hw * 2 + ASIDE
				end
				more = math.max(more, out - wide / 2)
			end
			wide += more * 2
		end
		if #guns > 0 then
			local w, d = rows(guns, 0, -deep - BEHIND, widest)
			wide, deep = math.max(wide, w), deep + BEHIND + d
		end
		if #general > 0 then
			local _, d = row(general, 0, -deep - BEHIND)
			deep += BEHIND + d
		end
	end
	-- What it takes up in all, and its front brought to 0.
	local left, right, front, back = 1e9, -1e9, -1e9, 1e9
	for _, unit in units do
		left, right = math.min(left, unit.u - unit.hw), math.max(right, unit.u + unit.hw)
		front, back = math.max(front, unit.v + unit.hd), math.min(back, unit.v - unit.hd)
	end
	if #units == 0 then
		return 0, 0
	end
	for _, unit in units do
		unit.u -= (left + right) / 2
		unit.v -= front
	end
	return (right - left) / 2, front - back
end

-- A regiment's settings as something to line up.
function Plan.unit(model, s)
	local kind = model.kinds[Book.name(s.kind)] or model.kinds.swordsmen
	local form = model.forms[Book.name(s.formation or "line")] or model.forms.line
	local soldiers = if s.soldiers and s.soldiers > 0 then s.soldiers else kind.soldiers
	local sized = { k = kind, f = form, strength = soldiers, want_files = s.files or 0 } :: any
	Battle.shape(sized)
	local numbers = table.clone(kind)
	numbers.soldiers = soldiers
	return {
		s = s, hw = sized.hw, hd = sized.hd, role = Plan.role(kind), worth = Book.worth(numbers), general = s.general,
		soldiers = soldiers, u = 0, v = 0,
	}
end

-- Turns a facing `lean` radians to its right.
local function turned(fx: number, fz: number, lean: number): (number, number)
	local c, s = math.cos(lean), math.sin(lean)
	return fx * c - fz * s, fx * s + fz * c
end

-- Puts lined-up units on the field: the middle of their front at (x, z),
-- facing (fx, fz). Fills in each one's `x`, `z`, `fx` and `fz`.
function Plan.stand(units, x: number, z: number, fx: number, fz: number)
	local rx, rz = -fz, fx
	for _, unit in units do
		unit.x = x + rx * unit.u + fx * unit.v
		unit.z = z + rz * unit.u + fz * unit.v
		unit.fx, unit.fz = turned(fx, fz, unit.lean or 0)
	end
end

-- Which way each side looks: the first two at each other, north and south,
-- and the next two in from the west and the east.
local LOOKS = { { 0, -1 }, { 0, 1 }, { 1, 0 }, { -1, 0 } }

-- Stands whole armies on the field round (x, z), `gap` metres between the
-- fronts that face each other. `armies` is a list of `{side, units, style}`;
-- armies of one side stand beside each other. Answers how far the field
-- reaches from its middle.
function Plan.field(armies, x: number, z: number, gap: number): number
	local sides, order = {}, {}
	for _, army in armies do
		army.hw, army.deep = Plan.line_up(army.units, army.style or "line")
		if not sides[army.side] then
			sides[army.side] = {}
			table.insert(order, army.side)
		end
		table.insert(sides[army.side], army)
	end
	-- Sides that come in from the west and east stand clear of the others.
	local widest = 0
	for i, side in order do
		if i <= 2 then
			local wide = 0
			for _, army in sides[side] do
				wide += army.hw * 2 + 12
			end
			widest = math.max(widest, wide / 2)
		end
	end
	local reach = 0
	for i, side in order do
		local look = LOOKS[(i - 1) % 4 + 1]
		local fx, fz = look[1], look[2]
		local back = if i <= 2 then gap / 2 else math.max(gap / 2, widest + 20)
		local wide = -12
		for _, army in sides[side] do
			wide += army.hw * 2 + 12
		end
		local at = -wide / 2
		for _, army in sides[side] do
			local u = at + army.hw
			at += army.hw * 2 + 12
			Plan.stand(army.units, x - fz * u - fx * back, z + fx * u - fz * back, fx, fz)
			reach = math.max(reach, math.abs(u) + army.hw, back + army.deep)
		end
	end
	return reach
end

---------------------------------------------------------------------------
-- Battles to start from
---------------------------------------------------------------------------

-- Each is a whole battle to change from: its armies in words, how each
-- lines up and who leads it.
Plan.ready = {
	clash = {
		name = "Field battle", about = "Two even armies of every arm meet in the open.",
		armies = {
			"3 spearmen, 2 swordsmen, heavy infantry, 2 archers, light cavalry, heavy cavalry, swordsmen general",
			"4 swordsmen, 3 spearmen, 2 archers, crossbowmen, 2 light cavalry, heavy infantry general",
		},
		styles = { "line", "line" }, plans = { "none", "advance" }, gap = 90,
	},
	charge = {
		name = "The charge", about = "Riders against a wall of spears: go round it or break on it.",
		armies = { "3 heavy cavalry wedge, 3 light cavalry, 2 skirmishers, heavy cavalry general", "3 spearmen shield wall, 2 pikemen, 2 archers, swordsmen general" },
		styles = { "crescent", "line" }, plans = { "none", "hold" }, gap = 120,
	},
	last_stand = {
		name = "Last stand", about = "A few of the best hold on while wave after wave comes at them.",
		armies = {
			"2 heavy infantry shield wall standing, spearmen shield wall standing, 2 archers standing, heavy infantry ring general",
			"5 militia, 3 swordsmen, 4 militia after 60, swordsmen after 60, 3 militia after 130, 3 heavy infantry after 130, light cavalry after 180",
		},
		styles = { "line", "two_lines" }, plans = { "none", "rush" }, gap = 110,
	},
	horde = {
		name = "Against the horde", about = "Good soldiers and guns against a tide that never runs.",
		armies = { "3 heavy infantry, 3 spearmen, 3 crossbowmen, 2 artillery, heavy cavalry, light cavalry, swordsmen general", "8 horde, beasts" },
		styles = { "line", "two_lines" }, plans = { "none", "rush" }, gap = 130,
	},
	powder = {
		name = "Shot and smoke", about = "Volleys, big guns and a charge once the line is thin.",
		armies = {
			"4 gunners, 2 riflemen, 2 artillery, pikemen, light cavalry, heavy cavalry, gunners general",
			"6 gunners, 2 riflemen, 2 artillery, pikemen, 2 light cavalry, gunners general",
		},
		styles = { "line", "line" }, plans = { "none", "advance" }, gap = 170,
	},
	ambush = {
		name = "Ambush", about = "A column on the road, and an enemy who closes in on it.",
		armies = { "4 swordsmen, 2 archers, spearmen, light cavalry, heavy infantry general", "3 skirmishers, 3 light cavalry, 4 swordsmen, 2 archers" },
		styles = { "column", "crescent" }, plans = { "none", "envelop" }, gap = 70,
	},
	free_for_all = {
		name = "Four armies", about = "Everybody against everybody.",
		armies = {
			"2 swordsmen, spearmen, archers, light cavalry general", "2 swordsmen, spearmen, archers, light cavalry general",
			"2 swordsmen, spearmen, archers, light cavalry general", "2 swordsmen, spearmen, archers, light cavalry general",
		},
		styles = { "line", "line", "line", "line" }, plans = { "none", "advance", "hold", "envelop" }, gap = 90,
	},
	great_battle = {
		name = "The great battle", about = "Over 4,000 soldiers. Each figure stands for two.",
		armies = {
			"6 spearmen, 7 swordsmen, 4 heavy infantry, 5 archers, 2 crossbowmen, 3 light cavalry, 3 heavy cavalry, heavy cavalry general",
			"7 swordsmen, 5 spearmen, 2 pikemen, 5 archers, 3 heavy infantry, 4 light cavalry, 2 heavy cavalry, heavy infantry general",
		},
		styles = { "line", "two_lines" }, plans = { "none", "envelop" }, gap = 130, per_figure = 2,
	},
}
Plan.ready_order = { "clash", "charge", "last_stand", "horde", "powder", "ambush", "free_for_all", "great_battle" }

return Plan
