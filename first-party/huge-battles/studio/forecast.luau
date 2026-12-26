-- The forecast: plays the battle that is set up many times over with the
-- game's own rules and nobody watching, and adds up how it went. Every
-- player-led army is led by one of the battle plans while it does.
local Battle = require("game/core")
local Book = require("game/book")
local Ground = require("./ground")
local Say = require("./say")

local Forecast = {}

local min = math.min

-- How often an army's strength is written down and how long a battle may last
-- before it counts as undecided, seconds.
local EVERY, LONGEST = 15, 900
local SAMPLES = 40
-- How long a step is, seconds: battles come out as often as the game's own,
-- within what luck does. Past this many regiments, and to weigh the armies,
-- it is twice that, which can be out by one battle in ten: a great one would
-- otherwise play once or not at all in one press.
local DT, MANY = 0.5, 40

-- How much playing one press may take, by `step_work` below: about four
-- fifths of what the Studio gives a run, as some battles take a tenth more
-- than this makes of them. A press that plays only one battle may go a little
-- further with it.
Forecast.WORK = 32000
local ALONE = 1.1
-- A battle cut short by that is called as it stands after this long, seconds,
-- when one side has this many times the soldiers any other has left fighting.
local SOON, AHEAD = 60, 1.5

-- What a step of a battle takes with `live` regiments on the field: each one
-- moves and fights, and looks round at all the others. On `hilly` ground it
-- feels for the slope it is on as well.
local function step_work(live: number, hilly: boolean): number
	return live * ((if hilly then 1.2 else 1) + live / 66)
end

-- What the forecast is played from: the battle as `model` has it, with each
-- army's plan. `lead` is how the armies nobody leads by plan are played. The
-- ground it is on is only named: `ground`, from `Ground.read`, is added by
-- whoever plays it.
function Forecast.field(model, start, lead: string)
	local s = model.battle and model.battle.s or start
	local field = { rules = {}, list = {}, plans = {}, zones = {}, sides = {}, led = {}, on = Ground.mark(model) } :: any
	for _, row in Battle.rules do
		field.rules[row[1]] = s[row[1]]
	end
	-- The rules' speed is how fast it is watched, not how it goes.
	field.rules.speed = 1
	for _, zone in model.grounds do
		table.insert(field.zones, { x = zone.x, z = zone.z, radius = zone.s.radius, going = zone.s.going, cover = zone.s.cover })
	end
	for _, r in model.regiments do
		local army = r.s.army
		local kind = model.kinds[Book.name(r.s.kind)] or model.kinds.swordsmen
		if not field.plans[army] then
			local plan = s[`plan_{army}`]
			field.led[army] = plan == "none"
			field.plans[army] = if plan == "none" then lead else plan
			field.sides[army] = s[`side_{army}`]
		end
		table.insert(field.list, {
			object = r.object, name = r.name, kind = r.s.kind, k = kind,
			f = model.forms[Book.name(r.s.formation)] or model.forms.line,
			army = army, side = field.sides[army],
			soldiers = if r.s.soldiers > 0 then r.s.soldiers else kind.soldiers,
			general = r.s.general, stance = if r.s.stands then "stand" else "engage", arrive = r.s.arrive, files = r.s.files,
			x = r.x, z = r.z, fx = r.fx, fz = r.fz,
		})
	end
	return field
end

-- A short mark of everything the forecast was played from, so a tally is
-- only added to while nothing has changed.
function Forecast.mark(field): string
	local sum = 17
	local function add(words: string)
		for i = 1, #words do
			sum = (sum * 131 + string.byte(words, i)) % 4503599627
		end
	end
	for _, row in Battle.rules do
		add(`{row[1]}{field.rules[row[1]]}`)
	end
	add(field.on)
	for _, zone in field.zones do
		add(string.format("%.1f %.1f %.1f %.2f %.2f", zone.x, zone.z, zone.radius, zone.going, zone.cover))
	end
	for _, r in field.list do
		add(string.format("%s %s %d %d %.1f %.1f %.2f %.2f %d %d", r.object, r.kind, r.army, r.soldiers, r.x, r.z, r.fx, r.fz, r.arrive, r.files))
		add(`{r.side}{r.general}{r.stance}{field.plans[r.army]}`)
		for _, stat in Book.stats do
			add(tostring(r.k[stat[1]]))
		end
		for _, trait in Book.traits do
			add(tostring(r.f[trait[1]]))
		end
	end
	return string.format("%d", sum)
end

-- What stops a battle being played at all, in words, or nil.
function Forecast.wrong(field): string?
	local sides, n = {}, 0
	for _, r in field.list do
		if not sides[r.side] then
			sides[r.side] = true
			n += 1
		end
	end
	if #field.list == 0 then
		return "There are no regiments to fight."
	elseif n < 2 then
		return "Everybody is on one side, so there is nobody to fight. Add an enemy army, or put an army on another side."
	end
	return nil
end

-- An empty tally for `field`, with no mark of what it was played from.
local function empty(field)
	local tally = { plays = 0, undecided = 0, seconds = 0, armies = {}, regiments = {} } :: any
	for army = 1, 4 do
		if field.plans[army] then
			local soldiers = 0
			for _, r in field.list do
				soldiers += if r.army == army then r.soldiers else 0
			end
			table.insert(tally.armies, {
				army = army, side = field.sides[army], start = soldiers, wins = 0, left = 0, kills = 0, curve = table.create(SAMPLES, 0),
			})
		end
	end
	for i in field.list do
		tally.regiments[i] = { left = 0, kills = 0, ran = 0, first = 0 }
	end
	return tally
end

-- An empty tally for `field`.
function Forecast.new(field)
	local tally = empty(field)
	tally.mark = Forecast.mark(field)
	return tally
end

-- The side well ahead of every other as the battle stands, or 0.
local function ahead(b): number
	local sides = {}
	for _, now in b.armies do
		sides[now.side] = (sides[now.side] or 0) + now.fighting
	end
	local best, most, next = 0, 0, 0
	for side, fighting in sides do
		if fighting > most then
			best, most, next = side, fighting, most
		else
			next = math.max(next, fighting)
		end
	end
	return if most > next * AHEAD then best else 0
end

-- One battle, added to the tally, in steps of `dt` seconds. Answers how much
-- work it was, and whether it was played to its end: one that would take more
-- than `most` is left there and counts for nothing, but called as it stands
-- when it is played `alone`.
local function play(field, tally, seed: number, most: number, dt: number, alone: boolean?): (number, boolean)
	local b = Battle.new(field.rules, seed)
	b.zones = field.zones
	for i, r in field.list do
		Battle.add(b, {
			id = i, k = r.k, f = r.f, army = r.army, side = r.side, soldiers = r.soldiers, general = r.general, stance = r.stance,
			arrive = r.arrive, files = r.files, x = r.x, z = r.z, fx = r.fx, fz = r.fz,
		})
	end
	local work, sampled, hilly = 0, 0, field.ground and true or false
	local first = 0
	local ran = {}
	local curves = {}
	for i in tally.armies do
		curves[i] = table.create(SAMPLES, 0)
	end
	local function write_down()
		sampled += 1
		for i, army in tally.armies do
			local now = b.armies[army.army]
			curves[i][sampled] = if now then now.fighting else army.start
		end
	end
	local live = 0
	local function count_up()
		live = 0
		for i, r in b.regiments do
			if r.mode ~= "gone" and r.arrive <= b.time then
				live += 1
			end
			if not ran[i] and (r.mode == "fleeing" or r.mode == "gone" and r.arrive <= b.time) then
				ran[i] = true
				if first == 0 and b.phase ~= "over" then
					first = i
				end
			end
		end
	end
	count_up()
	while b.phase ~= "over" and b.time < LONGEST do
		if work > most then
			if not alone or b.time < SOON then
				return work, false
			end
			b.phase, b.winner = "over", ahead(b)
			break
		end
		if sampled < SAMPLES and b.time >= sampled * EVERY then
			write_down()
		end
		if hilly then
			for _, r in b.regiments do
				if r.mode ~= "gone" then
					Battle.stand(r, Ground.at(field.ground, r.x, r.z))
				end
			end
		end
		Battle.turn(b, dt, field.plans)
		work += step_work(live, hilly)
		count_up()
	end
	while sampled < SAMPLES do
		write_down()
	end
	tally.plays += 1
	tally.seconds += b.time
	if b.phase ~= "over" or b.winner == 0 then
		tally.undecided += 1
	end
	for i, army in tally.armies do
		local now = b.armies[army.army]
		for at, fighting in curves[i] do
			army.curve[at] += fighting
		end
		if b.phase == "over" and b.winner == army.side then
			army.wins += 1
		end
		if now then
			army.left += now.left
			army.kills += now.kills
		end
	end
	for i, r in b.regiments do
		local kept = tally.regiments[i]
		kept.left += r.strength / math.max(1, r.start)
		kept.kills += r.kills
		kept.ran += if ran[i] then 1 else 0
		kept.first += if first == i then 1 else 0
	end
	return work, true
end

local function too_big(field)
	error(`{#field.list} regiments are more than the planner can play out at once. Try the battle with Play instead, or use fewer, bigger regiments: a regiment holds up to 2,000 soldiers.`, 0)
end

-- The battles played so far, kept in the plugin's store so the next press adds
-- to them: a regiment is one row of numbers, or a big battle's wouldn't fit.
function Forecast.keep(tally)
	local rows = {}
	for i, r in tally.regiments do
		rows[i] = { math.floor(r.left * 1000 + 0.5) / 1000, r.kills, r.ran, r.first }
	end
	local kept = table.clone(tally)
	kept.regiments = rows
	studio.write_store({ key = "forecast", value = kept })
end

function Forecast.kept(): any
	local kept = studio.read_store({ key = "forecast" })
	if type(kept) ~= "table" or type(kept.mark) ~= "string" or type(kept.regiments) ~= "table" then
		return nil
	end
	local tally = table.clone(kept)
	tally.regiments = {}
	for i, r in kept.regiments do
		tally.regiments[i] = { left = r[1], kills = r[2], ran = r[3], first = r[4] }
	end
	return tally
end

function Forecast.forget()
	studio.write_store({ key = "forecast" })
end

-- Plays as many battles as one press allows, up to `most`, onto `tally`.
-- `quick` plays them in the longer steps, as weighing does.
function Forecast.play(field, tally, most: number, work: number, quick: boolean?)
	local dt = if quick or #field.list > MANY then 2 * DT else DT
	local spent, dearest = 0, 0
	for i = 1, most do
		if i > 1 and spent + dearest > work then
			break
		end
		-- Far apart seeds, and never the same one twice in a tally.
		local seed = ((tally.plays + 1) * 7919 * 104729) % 2147483646 + 1
		local cost, ended = play(field, tally, seed, if i == 1 then work * ALONE else work - spent, dt, i == 1)
		if not ended then
			if tally.plays == 0 then
				too_big(field)
			end
			break
		end
		spent += cost
		dearest = math.max(dearest, cost)
	end
	return tally
end

-- How the battles of `tally` went for `side`, all in all: how much of it was
-- still on its feet at the end less what was of the best of the others, from
-- 1, not a man lost, to -1.
local function went(tally, side: number): number
	local mine, theirs = 0, 0
	for _, army in tally.armies do
		local stands = army.curve[SAMPLES] / math.max(1, army.start)
		if army.side == side then
			mine = math.max(mine, stands)
		else
			theirs = math.max(theirs, stands)
		end
	end
	return (mine - theirs) / math.max(1, tally.plays)
end

-- One battle of `field`, that no tally keeps, in the longer steps when it is
-- `rough`: how much work it was, whether it was played to its end, whether
-- `side` won it, how it went as `went` says, how much of that side was left,
-- from 0 to 1, and how long it took, seconds. The same `seed` is the same
-- battle.
function Forecast.one(field, side: number, seed: number, most: number, alone: boolean, rough: boolean): (number, boolean, boolean, number, number, number)
	local tally = empty(field)
	local cost, ended = play(field, tally, (seed * 7919 * 104729) % 2147483646 + 1, most, if rough or #field.list > MANY then 2 * DT else DT, alone)
	local won, left, start = false, 0, 0
	for _, army in tally.armies do
		if army.side == side then
			won = won or army.wins > 0
			left, start = left + army.left, start + army.start
		end
	end
	return cost, ended, won, went(tally, side), left / math.max(1, start), tally.seconds
end

-- How far one side's chance moves with the size of the other: from the
-- ready battles, a tenth bigger is about a chance of 50 in 100 to 31.
local STEEP = 8
-- How far the first battle weighed moves the others' size, for a win or a
-- loss without a man lost; the second moves it half as far, the third a third.
local MOVES = 0.5
-- However many were played before, they count as no more than this many.
local KNOWN = 6

-- Finds how many soldiers the other sides need for `want` (0 to 1) of the
-- battles to go to `side`: plays one battle after another, and makes them
-- bigger after each it wins and smaller after each it loses, by less each
-- time. What `known` holds, a tally of the battle as it is, counts too.
-- Answers what to multiply their numbers by, and how much of `work` is left.
-- It takes two thirds of it, or less, so there is a battle's worth left to
-- play the new armies out. A great battle is weighed by half of its
-- regiments, every other one of each army, and takes all of it: none is left.
function Forecast.balance(field, side: number, want: number, most: number, work: number, known: any?): (number, number)
	local great = #field.list > MANY
	if great then
		local half, seen = {}, {}
		for _, r in field.list do
			seen[r.army] = (seen[r.army] or 0) + 1
			if seen[r.army] % 2 == 1 then
				table.insert(half, r)
			end
		end
		field.list = half
	end
	local usual, sides, others = {}, {}, 0
	for i, r in field.list do
		usual[i] = r.soldiers
		if not sides[r.side] then
			sides[r.side] = true
			others += if r.side == side then 0 else 1
		end
	end
	local at, weighed = 0, 0
	if known and known.plays > 0 then
		at, weighed = MOVES * went(known, side), math.min(KNOWN, known.plays)
	end
	local spent, dearest = 0, 0
	for i = 1, most do
		if i > 1 and (if great then spent + dearest > work else spent + dearest > work * 0.65) then
			break
		end
		for j, r in field.list do
			if r.side ~= side then
				r.soldiers = math.max(1, math.min(2000, math.floor(usual[j] * math.exp(at) + 0.5)))
			end
		end
		local one = Forecast.new(field)
		local cost, ended = play(field, one, (i * 7919 * 104729) % 2147483646 + 1, if i == 1 and not great then work * 0.5 else work - spent, 2 * DT, i == 1)
		if not ended then
			if i == 1 then
				too_big(field)
			end
			break
		end
		spent += cost
		dearest = math.max(dearest, cost)
		weighed += 1
		at = math.max(-1.8, math.min(1.8, at + MOVES / weighed * went(one, side)))
	end
	for i, r in field.list do
		r.soldiers = usual[i]
	end
	-- Even against several sides is a fair share of the wins, not half.
	local fair = if others > 1 and want == 0.5 then 1 / (others + 1) else want
	return math.exp(at - math.log(fair / (1 - fair)) / STEEP), if great then 0 else work - spent
end

-- The chance, from 0 to 1, that `side` wins, by the tally.
function Forecast.chance(tally, side: number): number
	for _, army in tally.armies do
		if army.side == side then
			return army.wins / math.max(1, tally.plays)
		end
	end
	return 0
end

-- "4 min 20 s".
function Forecast.long(seconds: number): string
	local whole = math.floor(seconds / 5 + 0.5) * 5
	if whole < 60 then
		return `{whole} s`
	end
	local rest = whole % 60
	return if rest == 0 then `{whole // 60} min` else `{whole // 60} min {rest} s`
end

-- The army a person cares about: the one they lead, or else the first.
function Forecast.mine(field, tally): any
	for _, army in tally.armies do
		if field.led[army.army] then
			return army
		end
	end
	return tally.armies[1]
end

-- What would change how it goes, most useful first, as
-- `{title, text, tone}`. `name(army)` is what an army is called.
function Forecast.advice(field, tally, name)
	local out = {}
	local function say(title: string, text: string, tone: string)
		table.insert(out, { title = title, text = text, tone = tone })
	end
	local mine = Forecast.mine(field, tally)
	local chance = Forecast.chance(tally, mine.side)
	-- Where there are several enemies, the strongest is the one to beat.
	local worths, soldiers_of = {}, {}
	local riders, brace, shots, fast, general = 0, 0, 0, 0, false
	for _, r in field.list do
		local numbers = table.clone(r.k)
		numbers.soldiers = r.soldiers
		local own = r.side == mine.side
		worths[r.side] = (worths[r.side] or 0) + Book.worth(numbers)
		soldiers_of[r.side] = (soldiers_of[r.side] or 0) + r.soldiers
		if own then
			general = general or r.general
			if r.k.brace + r.f.hold >= 60 then
				brace += 1
			end
			if r.k.run >= 6 then
				fast += 1
			end
		else
			if r.k.charge >= 40 and r.k.run >= 6 then
				riders += 1
			end
			if r.k.range >= 60 then
				shots += 1
			end
		end
	end
	local who = name(mine.army)
	local sides, strongest, foes = 0, 0, 0
	for side, worth in worths do
		sides += 1
		if side ~= mine.side then
			strongest = math.max(strongest, worth)
			foes += soldiers_of[side]
		end
	end
	if chance <= 0.7 / math.max(2, sides) then
		local short = strongest / math.max(1, worths[mine.side] or 0)
		if short > 1.12 then
			say("Outweighed", `The enemy is worth {string.format("%.1f", short)} times as much as {who}. Add a regiment or two, or make some bigger.`, "warning")
		else
			say("Even on paper, lost on the field", `The two are worth about the same, so it is how {who} stands and is led that loses it. Try another way to line up, or lead it yourself.`, "info")
		end
	elseif chance >= 0.85 and tally.plays < 8 then
		say("Too few battles to say", "Press Play it out again: each press plays more of them and adds them up.", "info")
	elseif chance >= 0.85 then
		say("Hardly a fight", `{who} won nearly every time. For a closer battle, give the enemy more regiments or a better plan.`, "info")
	end
	if riders > 0 and brace == 0 then
		say("Nothing stops their riders", `They have {Say.some(riders, "regiment")} that charge, and {who} has no spears. Spearmen, pikemen or a shield wall stop a charge dead.`, "warning")
	end
	if shots >= 3 and fast == 0 then
		say("Shot at for free", `They have {Say.some(shots, "regiment")} of shooters and nobody in {who} is quick enough to reach them. Light cavalry rides them down.`, "warning")
	end
	if not general then
		say("Nobody leads", `{who} has no general. Regiments near one hold their nerve longer.`, "info")
	end
	-- Who breaks first, and who does all the work.
	local weakest, times = nil, 0
	local best, kills = nil, 0
	for i, r in field.list do
		local kept = tally.regiments[i]
		if r.side == mine.side then
			if kept.first > times then
				weakest, times = r, kept.first
			end
			if kept.kills > kills then
				best, kills = r, kept.kills
			end
		end
	end
	if weakest and tally.plays >= 4 and times >= tally.plays * 0.4 then
		say(`{weakest.name} runs first`, `It is the first of everybody to break in {times} of {tally.plays} battles. Put a stronger regiment there, or somebody beside it.`, "warning")
	end
	if best and tally.plays > 0 and kills / tally.plays >= 0.3 * foes then
		say(`{best.name} wins it`, `It brings down {Say.count(kills / tally.plays)} of the enemy in a usual battle. Keep it alive.`, "success")
	end
	local long = tally.seconds / math.max(1, tally.plays)
	if long < 60 then
		say("Over in a minute", "Turn the killing pace or the loss of nerve down on the Rules page for a longer battle, or start the armies further apart.", "info")
	elseif long > 480 or tally.undecided > tally.plays * 0.3 then
		say("A very long battle", "Turn the killing pace up on the Rules page, or give the armies plans that go forward.", "info")
	end
	return out
end

Forecast.EVERY, Forecast.SAMPLES = EVERY, SAMPLES
-- The ways a person's own army can be led while it is forecast.
Forecast.leads = { "advance", "envelop", "hold", "rush", "none" }

return Forecast
