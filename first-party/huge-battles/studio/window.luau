-- What the planner's window shows and what a person asked for in it: the
-- lists and tables its pages read live, and what stands in the way of a good
-- battle.
local Army = require("./army")
local Book = require("game/book")
local Plan = require("./plan")
local Say = require("./say")
local Scene = require("./scene")
local Screens = require("./screens")

local Window = {}

-- The most regiments for an online game in which every player's computer
-- works out the whole battle.
Window.TOGETHER = 3

-- What each way a battle is led is called.
Window.PLANS = {
	none = "Nobody: a player, or its own soldiers",
	hold = "Holds its ground",
	advance = "Marches at the enemy",
	envelop = "Goes round both sides",
	rush = "Rushes in",
}
local SHORT = { none = "Its own orders", hold = "Holds", advance = "Advances", envelop = "Goes round", rush = "Rushes" }

-- What one regiment is worth on the field.
function Window.worth(model, r): number
	local kind = model.kinds[Book.name(r.s.kind)]
	if not kind then
		return 0
	end
	local numbers = table.clone(kind)
	numbers.soldiers = Army.soldiers(model, r)
	return Book.worth(numbers)
end

-- The armies in the battle, one row each.
function Window.armies(model)
	local rows, total = {}, 0
	local s = model.battle and model.battle.s or Army.START.battle
	local by = {}
	for _, r in model.regiments do
		local army = r.s.army
		local row = by[army]
		if not row then
			row = { army = army, name = Army.name(model, army), side = s[`side_{army}`], tone = Army.TONES[army], regiments = 0, soldiers = 0, worth = 0, kinds = {}, order = {} }
			by[army] = row
		end
		row.regiments += 1
		row.soldiers += Army.soldiers(model, r)
		local worth = Window.worth(model, r)
		row.worth += worth
		total += worth
		if not row.kinds[r.s.kind] then
			row.kinds[r.s.kind] = 0
			table.insert(row.order, r.s.kind)
		end
		row.kinds[r.s.kind] += 1
	end
	local led = {}
	for _, commander in model.commanders do
		led[commander.s.army] = true
	end
	for army = 1, Army.MOST do
		local row = by[army]
		if row then
			local kinds = {}
			for _, kind in row.order do
				local words = string.gsub(kind, "_", " ")
				table.insert(kinds, if row.kinds[kind] > 1 then `{row.kinds[kind]} {words}` else words)
			end
			local plan = s[`plan_{army}`]
			table.insert(rows, {
				army = tostring(army), name = row.name, side = `Side {row.side}`, tone = row.tone, plan = plan,
				led = if led[army] then "The player" else SHORT[plan] or plan,
				regiments = row.regiments, soldiers = row.soldiers, soldiers_words = `{Say.count(row.soldiers)} soldiers`,
				regiments_words = Say.some(row.regiments, "regiment"),
				worth = math.floor(row.worth + 0.5), share = if total > 0 then math.floor(row.worth / total * 1000 + 0.5) / 1000 else 0,
				share_percent = if total > 0 then math.floor(row.worth / total * 100 + 0.5) else 0,
				kinds = table.concat(kinds, ", "),
			})
		end
	end
	return rows
end

-- What stands out about a regiment, in a few words.
function Window.note(r): string
	local notes = {}
	if r.s.general then
		table.insert(notes, "general")
	end
	if r.s.arrive > 0 then
		table.insert(notes, `comes after {r.s.arrive} s`)
	end
	if r.s.stands then
		table.insert(notes, "stands its ground")
	end
	return table.concat(notes, ", ")
end

-- Every regiment, one row each.
function Window.units(model, most: number)
	local rows = {}
	for i, r in model.regiments do
		if i > most then
			break
		end
		table.insert(rows, {
			object = r.object, name = r.name, army = Army.name(model, r.s.army), tone = Army.TONES[r.s.army],
			kind = Say.title(r.s.kind), soldiers = Army.soldiers(model, r), formation = Say.title(r.s.formation),
			worth = math.floor(Window.worth(model, r) + 0.5), notes = Window.note(r),
			place = string.format("%d, %d", math.floor(r.x + 0.5), math.floor(r.z + 0.5)),
		})
	end
	return rows
end

-- Whether two blocks stand clear of each other: along one of their four
-- sides there is a gap between them.
local function apart(a, b): boolean
	local dx, dz = b.x - a.x, b.z - a.z
	local far = a.hw + a.hd + b.hw + b.hd
	if dx * dx + dz * dz > far * far then
		return true
	end
	for _, one in { a, b } do
		for turn = 1, 2 do
			local ux, uz = one.fx, one.fz
			if turn == 2 then
				ux, uz = -one.fz, one.fx
			end
			local function reach(r): number
				return math.abs(ux * r.fx + uz * r.fz) * r.hd + math.abs(ux * -r.fz + uz * r.fx) * r.hw
			end
			if math.abs(dx * ux + dz * uz) >= reach(a) + reach(b) - 0.5 then
				return true
			end
		end
	end
	return false
end

-- The pairs of regiments that start the battle inside each other.
function Window.crowded(model)
	local blocks, out = {}, {}
	for _, r in model.regiments do
		if r.s.arrive == 0 then
			local hw, hd = Army.block(model, r)
			table.insert(blocks, { r = r, x = r.x, z = r.z, fx = r.fx, fz = r.fz, hw = hw, hd = hd })
		end
	end
	for i, a in blocks do
		for j = i + 1, #blocks do
			if not apart(a, blocks[j]) then
				table.insert(out, { a.r, blocks[j].r })
				if #out >= 40 then
					return out
				end
			end
		end
	end
	return out
end

-- The way from a regiment to its nearest enemy.
function Window.enemy_way(model, r): (number, number)
	local s = model.battle and model.battle.s or Army.START.battle
	local side = s[`side_{r.s.army}`]
	local near, x, z = 1e18, r.fx, r.fz
	for _, other in model.regiments do
		if s[`side_{other.s.army}`] ~= side then
			local dx, dz = other.x - r.x, other.z - r.z
			local far = dx * dx + dz * dz
			if far < near and far > 0.01 then
				near = far
				x, z = dx / math.sqrt(far), dz / math.sqrt(far)
			end
		end
	end
	return x, z
end

-- What would stop the battle, or spoil it, worst first. Each has a `rule`
-- a check can name, a `title`, what to do about it and how bad it is:
-- "error" when there would be no battle, else "warning".
function Window.problems(model)
	local out = {}
	local function say(rule: string, status: string, title: string, text: string)
		table.insert(out, { rule = rule, status = status, title = Say.cut(title, 200), text = Say.cut(text, 280) })
	end
	if #model.regiments == 0 then
		if model.battle then
			say("empty", "error", "The battle has no regiments", "Set up a battle, or add regiments to both armies.")
		end
		return out
	end
	local s = model.battle and model.battle.s or Army.START.battle
	if not model.battle then
		say("no_battle", "error", "The regiments have no battle to fight", "Nothing steps the fight without the Battle object. Change anything on the Rules page, or set up the battle again.")
	elseif model.battles > 1 then
		say("two_battles", "error", if #model.levels > 1 then `{Scene.name(model.scene)} has more than one Battle object` else "The game has more than one Battle object", "One battle at a time is fought in a scene. Delete all but one.")
	end
	local sides, names, now = {}, 0, {}
	for _, r in model.regiments do
		local side = s[`side_{r.s.army}`]
		if not sides[side] then
			sides[side] = true
			names += 1
		end
		if r.s.arrive == 0 then
			now[side] = true
		end
	end
	if names < 2 then
		say("one_side", "error", "Everybody is on the same side", "A battle needs an enemy: add another army, or change an army's side on the Rules page.")
	end
	local unknown, had = {}, {}
	for _, r in model.regiments do
		for _, pair in { { "kinds", r.s.kind }, { "forms", r.s.formation } } do
			if not model[pair[1]][Book.name(pair[2])] and not had[pair[2]] then
				had[pair[2]] = true
				table.insert(unknown, pair[2])
			end
		end
	end
	if #unknown > 0 then
		say("unknown_kind", "error", `Nobody knows what {Say.list(unknown, 4)} is`, "These regiments fight as swordsmen in a line. Pick another kind or formation, or make one with that name in the army book.")
	end
	for _, list in { model.wrong_kinds, model.wrong_forms } do
		if #list > 0 then
			say("army_book", "error", `The army book has {Say.some(#list, "line")} it can't read`, `{Say.list(list, 3)}.`)
		end
	end
	local commanded, led = {}, false
	for _, commander in model.commanders do
		commanded[commander.s.army] = true
	end
	for army = 1, Army.MOST do
		led = led or (s[`plan_{army}`] ~= "none" and s[`plan_{army}`] ~= "hold")
	end
	for army in commanded do
		local any = false
		for _, r in model.regiments do
			any = any or r.s.army == army
		end
		if not any then
			say("no_army", "error", `The player leads army {army}, which has no regiments`, "Change which army the Commander leads, or give that army some regiments.")
		elseif s[`plan_{army}`] ~= "none" then
			say("two_leaders", "warning", `The computer leads the player's own army`, `{Army.name(model, army)} follows a plan, which gives orders over the player's. Set its plan to nobody.`)
		end
	end
	if not led and next(commanded) == nil then
		say("nobody_leads", "warning", "No army goes forward", "Nobody leads and every army holds, so the two may never meet. Give one a plan on the Rules page.")
	end
	local crowded = Window.crowded(model)
	if #crowded > 0 then
		local a, b = crowded[1][1], crowded[1][2]
		say("crowded", "warning", if #crowded == 1 then `{a.name} and {b.name} start inside each other` else `{#crowded} pairs of regiments start inside each other`, `{if #crowded > 1 then `{a.name} and {b.name}, for one. ` else ""}Drag them apart on the Battlefield page, or line the army up again.`)
	end
	local plain, own, unseen = 0, 0, 0
	for _, r in model.regiments do
		local drawn = math.ceil(Army.soldiers(model, r) / math.max(1, r.s.per_figure))
		if model.three_d and not r.ranks then
			unseen += 1
		elseif r.ranks and not Army.is_plain(r.ranks.s.figure) then
			own += drawn
		else
			plain += drawn
		end
	end
	if model.three_d and Army.each_stands_for(plain, own) > 1 then
		local each = 1
		for _, r in model.regiments do
			each = math.max(each, r.s.per_figure)
		end
		say("many_figures", "warning", `{Say.count(plain + own)} figures are more than can be drawn at once`, `Those farthest off would be missing. Set Soldiers to a figure to {each * Army.each_stands_for(plain, own)} on every regiment and the battle plays the same.`)
	end
	if #model.regiments > Window.TOGETHER and Scene.everybody_runs_it() then
		say("online", "warning", "Online, every player's computer would fight the whole battle", `That is too much for {#model.regiments} regiments. On the world object set online_runs to own: the host then fights the battle for everybody, and it can be as big as in a game played alone.`)
	end
	if Screens.has() then
		local why = Screens.wordless()
		if why then
			say("no_font", "warning", "The battle's screens show no words", why)
		end
	end
	if unseen > 0 then
		say("no_ranks", "warning", `{Say.some(unseen, "regiment")} would show no soldiers`, "They have no Ranks behaviour to draw them. Change their kind in the planner, which adds it.")
	end
	return out
end

-- How full a bar is, out of 100.
local function part(value: number, most: number): number
	return math.floor(math.max(0, math.min(1, value / most)) * 100 + 0.5)
end

-- What is said of a kind or a formation: the game's own words, those it came
-- with, or what the game made it like.
local function about(one, own, ready): string
	if one.about then
		return one.about
	elseif not own then
		return ready and ready.about or ""
	end
	return if own.like then `Like {string.gsub(own.like, "_", " ")}, in this game's own way.` else "One of this game's own."
end

-- The army book's kinds, with a bar for each thing that sets them apart.
function Window.kinds(model)
	local rows = {}
	for _, name in model.kind_order do
		local kind = model.kinds[name]
		table.insert(rows, {
			id = name, name = Say.title(name), own = model.own_kinds[name] ~= nil, soldiers = kind.soldiers,
			about = about(kind, model.own_kinds[name], Book.kinds[name]),
			worth = math.floor(Book.worth(kind) + 0.5),
			attack = part(kind.attack, 60), defence = part(kind.defence + kind.armour, 110), charge = part(kind.charge, 90),
			morale = part(kind.morale, 100), speed = part(kind.run, 11), reach = part(kind.range, 160),
			shoots = kind.range > 0, reach_words = if kind.range > 0 then `Shoots {Book.number(kind.range)} m` else "Fights hand to hand",
		})
	end
	return rows
end

function Window.forms(model)
	local rows = {}
	for _, name in model.form_order do
		local form = model.forms[name]
		table.insert(rows, {
			id = name, name = Say.title(name), own = model.own_forms[name] ~= nil,
			about = about(form, model.own_forms[name], Book.formations[name]),
			front = part(form.front + 30, 60), flanks = part(1.5 - form.sides, 1.5), charge = part(form.press, 1.5),
			speed = part(form.speed, 1.5), shots = part(1.5 - form.cover, 1.5),
		})
	end
	return rows
end

-- The planner's lists. A row's id is what the page keeps when a person picks
-- it: a regiment's object, `army:2` for a whole army, or the name of a kind
-- or a formation.
function Window.army_list(model)
	local rows, by = {}, {}
	for _, row in Window.armies(model) do
		local army = { id = `army:{row.army}`, label = row.name, description = `{row.regiments_words}, {row.soldiers_words}`, icon = "flag", badge = { label = row.side, tone = row.tone }, children = {} }
		by[tonumber(row.army)] = army
		table.insert(rows, army)
	end
	for _, r in model.regiments do
		local note = Window.note(r)
		table.insert(by[r.s.army].children, {
			id = r.object, label = r.name, description = `{Say.count(Army.soldiers(model, r))} in {string.lower(Say.title(r.s.formation))}{if note ~= "" then `, {note}` else ""}`,
			icon = if r.s.general then "star" else nil,
		})
	end
	return rows
end

local function named(rows)
	local list = {}
	for _, row in rows do
		table.insert(list, { id = row.id, label = row.name, description = row.about, badge = if row.own then { label = "Yours", tone = "blue" } else nil })
	end
	return list
end

function Window.kind_list(model)
	return named(Window.kinds(model))
end

function Window.form_list(model)
	return named(Window.forms(model))
end

-- The row of such a list that is picked: the one kept, else the first.
function Window.picked(rows, id)
	for _, row in rows do
		if row.id == id then
			return row
		end
	end
	return rows[1]
end

-- Shows what a tool did: the banner, and any other values the window keeps.
function Window.show(model, status: string, title: string, more: string?, values)
	local state = Say.kept()
	state.banner_status, state.banner_title = status, Say.cut(title, 200)
	state.banner_more = Say.cut(more or "", 300)
	for key, value in values or {} do
		state[key] = value
	end
	state.level = model.scene
	studio.write_panel({ part = Say.PANEL, state = state })
end

-- Whether a person's words are one of the known ones.
function Window.one_of(value, words: { string }, what: string): string?
	local said = Say.given(value)
	if not said then
		return nil
	end
	local name = string.gsub(string.lower(said), "[%s%-]+", "_")
	if not table.find(words, name) then
		error(`"{Say.cut(said, 40)}" isn't {what}. Use one of: {table.concat(words, ", ")}.`, 0)
	end
	return name
end

Window.PLAN_ORDER = { "none", "hold", "advance", "envelop", "rush" }
Window.STYLE_ORDER = Plan.style_order

return Window
