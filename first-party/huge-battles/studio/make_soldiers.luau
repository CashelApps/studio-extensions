-- Makes a game's own kind of soldier or formation, from one the battle
-- already has: the numbers written out, or each made a little more or less.
-- They are kept on the Battle object, as lines anybody can read and change.
local Army = require("./army")
local Book = require("game/book")
local Say = require("./say")
local Screens = require("./screens")
local Window = require("./window")

-- What each slider of the window changes, and how.
local SLIDERS = {
	{ "soldiers_percent", { "soldiers" } }, { "attack_percent", { "attack", "damage" } }, { "defence_percent", { "defence", "armour" } },
	{ "health_percent", { "health" } }, { "speed_percent", { "walk", "run" } }, { "charge_percent", { "charge" } },
	{ "morale_percent", { "morale" } }, { "range_percent", { "range" } }, { "fire_percent", { "accuracy", "ammo" } },
}

local ROW = {}
for _, row in Book.stats do
	ROW[row[1]] = row
end

-- The army book's text with the line for `name` taken out, and the names
-- of the ones that start from it.
local function without(text: string, name: string): (string, { string })
	local out, needs = {}, {}
	for line in string.gmatch(text .. "\n", "([^\n]*)\n") do
		local said = string.match(line, "^%s*(.-)%s*$")
		local head = string.match(said, "^([^:]+)") or ""
		local title, like = string.match(head, "^(.-)%s+like%s+(.-)%s*$")
		if said ~= "" and string.sub(said, 1, 1) ~= "#" and Book.name(title or head) == name then
			continue
		end
		if like and Book.name(like) == name then
			table.insert(needs, Book.name(title))
		end
		if said ~= "" then
			table.insert(out, line)
		end
	end
	return table.concat(out, "\n"), needs
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read(a.level)
	Army.need_read(model)
	local what = Window.one_of(a.what, { "kind", "formation" }, "something to make") or "kind"
	local form = what == "formation"
	local own, known, ready = if form then model.own_forms else model.own_kinds, if form then model.forms else model.kinds, if form then Book.formations else Book.kinds
	local key = if form then "own_formations" else "own_kinds"
	local text = (model.battle and model.battle.s or Army.START.battle)[key]
	-- Levels that share this army book go on sharing it.
	local sharing = Army.others(model, function(other)
		Army.need_read(other)
		return model.battle ~= nil and other.battle ~= nil and other.battle.s[key] == text
	end)
	local name = Book.name(Say.given(a.name) or "")
	if name == "" then
		error(`Give the {what} a name first, such as {if form then "phalanx" else "royal guard"}.`, 0)
	elseif #name > 32 then
		error("A name holds up to 32 letters.", 0)
	end
	local rest, needs = without(text, name)
	local title = Say.title(name)
	local edits = {}
	local words

	if a.remove == true then
		if not own[name] then
			error(`{title} isn't one of this game's own, so there is nothing to remove.`, 0)
		elseif #needs > 0 then
			error(`{Say.title(Say.list(needs, 3))} starts from {name}. Remove that first.`, 0)
		end
		local used = {}
		for _, level in sharing do
			for _, r in level.regiments do
				if Book.name(if form then r.s.formation else r.s.kind) == name then
					table.insert(used, r.name)
				end
			end
		end
		if #used > 0 and not ready[name] then
			error(`{Say.list(used, 3)} still {if #used == 1 then "uses" else "use"} it. Change them first, then remove {title}.`, 0)
		end
		for _, level in sharing do
			Army.set_battle(level, { [key] = rest }, edits)
		end
		words = `Removed {title} from the army book`
	else
		local like = Book.name(Say.given(a.like) or (own[name] and own[name].like) or (if form then "line" else "swordsmen"))
		if not known[like] then
			error(`There is no {what} called {like} to start from. Use one of {table.concat(if form then model.form_order else model.kind_order, ", ")}.`, 0)
		elseif like == name then
			-- Changing one from itself starts from what it started from.
			like = own[name] and own[name].like or like
		end
		local base = if form then Book.formation(like, model.own_forms) else Book.kind(like, model.own_kinds)
		local numbers = table.clone(base)
		local stats = Say.given(a.stats)
		if stats then
			local list = `{name} like {like}: {string.gsub(stats, "[\r\n]+", ", ")}`
			-- Read it as the battle will, next to the ones it may start from.
			local read, _, wrong
			if form then
				read, _, wrong = Book.formations_from(rest .. "\n" .. list)
			else
				read, _, wrong = Book.kinds_from(rest .. "\n" .. list)
			end
			if not read[name] then
				local why = string.gsub(wrong[#wrong] or "it doesn't read", "^line %d+: ", "")
				error(`Couldn't read those numbers: {why}.`, 0)
			end
			for stat in numbers do
				numbers[stat] = if read[name][stat] ~= nil then read[name][stat] else numbers[stat]
			end
		end
		if not form then
			for _, slider in SLIDERS do
				local by = Say.number(a[slider[1]])
				if by and by ~= 100 then
					for _, stat in slider[2] do
						local value = numbers[stat] * math.max(1, math.min(1000, by)) / 100
						local row = ROW[stat]
						if stat == "soldiers" then
							value = math.max(1, math.min(2000, math.floor(value + 0.5)))
						elseif row then
							value = math.max(row[3], math.min(row[4], math.floor(value * 10 + 0.5) / 10))
						end
						numbers[stat] = value
					end
				end
			end
		end
		local line = Book.write(numbers, base, if form then Book.traits else Book.stats)
		if line == "" and not own[name] then
			error(`{title} would be the same as {string.gsub(like, "_", " ")}. Change a number or two first.`, 0)
		end
		local new = `{string.gsub(name, "_", " ")} like {string.gsub(like, "_", " ")}: {line}`
		local whole = if rest == "" then new else `{rest}\n{new}`
		-- The ones that start from this one have to come after it.
		if #needs > 0 then
			whole = `{new}\n{rest}`
			if own[like] then
				error(`{Say.title(Say.list(needs, 3))} starts from {name}, so {name} has to start from a ready-made {what}.`, 0)
			end
		end
		local most = if form then 2000 else 4000
		if #whole > most then
			error("The army book is full. Remove one of the game's own first.", 0)
		end
		if not model.battle then
			Army.take_parts(model)
		end
		for _, level in sharing do
			Army.set_battle(level, { [key] = whole }, edits)
			-- Whoever is that already is drawn and sized by the new numbers.
			for _, r in level.regiments do
				if Book.name(if form then r.s.formation else r.s.kind) == name then
					Army.refresh(level, r, edits)
				end
			end
		end
		words = if own[name] then `Changed {title}: {line}` else `{title} is in the army book: like {string.gsub(like, "_", " ")}{if line ~= "" then `, with {line}` else ""}`
	end
	if #edits == 0 then
		return { says = `{title} is already like that.` }
	end
	local by_hand = Screens.refresh(model, edits)
	Army.apply(edits, words)
	if by_hand then
		words = `{words}. {string.sub(by_hand, 1, -2)}`
	end
	-- The window's form starts afresh for the next one.
	local values: any = { battle = (model.battle :: any).object, kind_name = "", kind_stats = "", form_name = "", form_stats = "" }
	for _, slider in SLIDERS do
		values[slider[1]] = 100
	end
	if a.remove ~= true then
		-- The page beside it shows the new one.
		values[if form then "pick_form" else "pick_kind"] = name
	end
	Window.show(model, "success", `{words}.`, if a.remove == true then "" else if form then "Give it to a regiment here or on the Battlefield page." else "Add a regiment of them here, or write their name in an army's words.", values)
	return { says = `{words}.` }
end
