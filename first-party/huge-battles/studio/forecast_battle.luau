-- Plays the battle that is set up many times over, with the game's own
-- rules, and shows who usually wins, what it costs and what would change
-- it. With `fair` it first makes the enemy as big as a good fight needs.
local Army = require("./army")
local Forecast = require("./forecast")
local Ground = require("./ground")
local Say = require("./say")
local Window = require("./window")

-- The most battles one press plays, and one page adds up.
local PRESS, ALL = 24, 400

-- How often the player should win, for each word.
local FAIR = { hard = 0.35, even = 0.5, easy = 0.7 }
local FAIR_WORDS = { hard = "a hard fight", even = "an even fight", easy = "a fight you should win" }

local function percent(part: number): number
	return math.floor(part * 100 + 0.5)
end

-- The forecast as the page draws it.
local function shown(model, field, tally)
	local function name(army: number): string
		return Army.name(model, army)
	end
	local mine = Forecast.mine(field, tally)
	local plays = math.max(1, tally.plays)
	local rows, curve = {}, {}
	local best, second = nil, nil
	for _, army in tally.armies do
		local left = army.left / plays
		table.insert(rows, {
			army = name(army.army), tone = Army.TONES[army.army], wins = `{percent(army.wins / plays)}%`, start = army.start,
			left = math.floor(left + 0.5), lost = math.floor(army.start - left + 0.5), kills = math.floor(army.kills / plays + 0.5),
			lost_share = `{percent(1 - left / math.max(1, army.start))}%`,
		})
		if not best or army.wins > best.wins then
			best, second = army, best
		elseif not second or army.wins > second.wins then
			second = army
		end
	end
	-- Nothing happens on the chart after the longest usual battle is over.
	local last = math.min(Forecast.SAMPLES, math.ceil(tally.seconds / plays * 1.35 / Forecast.EVERY) + 1)
	for i = 1, last do
		local row: any = { minute = math.floor((i - 1) * Forecast.EVERY / 6 + 0.5) / 10 }
		for _, army in tally.armies do
			row[`army_{army.army}`] = math.floor(army.curve[i] / plays + 0.5)
		end
		table.insert(curve, row)
	end
	local series = {}
	for _, army in tally.armies do
		table.insert(series, { field = `army_{army.army}`, label = name(army.army), colour = string.sub(Army.COLOURS[army.army], 1, 7) })
	end
	local losses = {}
	for i, r in field.list do
		local kept = tally.regiments[i]
		if kept then
			table.insert(losses, {
				object = r.object, name = r.name, tone = Army.TONES[r.army], army = name(r.army),
				standing = `{percent(kept.left / plays)}%`, share = kept.left / plays, kills = math.floor(kept.kills / plays + 0.5),
				ran = `{percent(kept.ran / plays)}%`,
			})
		end
	end
	-- The ones that matter most first: who brings down the most.
	for i, row in losses do
		row.order = i
	end
	table.sort(losses, function(x, y)
		if x.kills ~= y.kills then
			return x.kills > y.kills
		end
		return x.order < y.order
	end)
	for _, row in losses do
		row.order = nil
	end
	local advice = {}
	for i, one in Forecast.advice(field, tally, name) do
		if i <= 6 then
			table.insert(advice, { title = one.title, text = one.text, status = one.tone })
		end
	end
	local chance = Forecast.chance(tally, mine.side)
	local long = Forecast.long(tally.seconds / plays)
	-- A few battles are counted, not turned into a chance they can't show.
	local function share(wins: number): string
		return if plays < 10 then `{wins} of {plays}` else `{percent(wins / plays)} of 100`
	end
	local title
	if best.wins == 0 then
		title = "Nobody wins it"
	elseif second and best.wins - second.wins <= plays * 0.12 and best.side ~= second.side then
		title = `It could go either way: {name(best.army)} won {share(best.wins)}`
	else
		title = `{name(best.army)} won {share(best.wins)}`
	end
	return {
		fc_title = title,
		fc_text = `{Say.some(tally.plays, "battle")} played, {long} long as a rule.`
			.. (if tally.undecided > 0 then ` {tally.undecided} had no winner after 15 minutes.` else ""),
		fc_chance = percent(chance), fc_armies = rows, fc_curve = curve, fc_series = series,
		fc_losses = losses, fc_advice = advice,
	}, title, long
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read(a.level)
	Army.need_battle(model)
	local lead = Window.one_of(a.fc_lead, Forecast.leads, "a way to lead your army") or "advance"
	local fair = Window.one_of(a.fair, { "hard", "even", "easy" }, "how hard the fight should be")
	local field = Forecast.field(model, Army.START.battle, lead)
	local wrong = Forecast.wrong(field)
	if wrong then
		error(wrong, 0)
	end
	local start = if fair then "Weighing the armies" else "Playing the battle"
	studio.show_progress({ done = 0.1, words = start })
	field.ground = Ground.read(model)
	local changed, work = nil, Forecast.WORK
	-- Each press adds to what was played before, while nothing has changed.
	local tally = if a.fresh == true then nil else Forecast.kept()
	if tally and tally.mark ~= Forecast.mark(field) then
		tally = nil
	end
	if fair then
		local mine = Forecast.mine(field, Forecast.new(field))
		local times
		times, work = Forecast.balance(field, mine.side, FAIR[fair], 14, work, tally)
		local edits, before, after = {}, 0, 0
		local s = model.battle and model.battle.s or Army.START.battle
		for _, r in model.regiments do
			if s[`side_{r.s.army}`] ~= mine.side then
				local was = Army.soldiers(model, r)
				local now = math.max(1, math.min(2000, math.floor(was * times + 0.5)))
				-- A round number reads better on a card.
				now = if now >= 40 then math.floor(now / 5 + 0.5) * 5 else now
				before += was
				after += now
				if now ~= was then
					Army.change(model, r, { soldiers = now }, edits)
				end
			end
		end
		changed = if #edits == 0
			then `It already was {FAIR_WORDS[fair]}`
			else `The enemy has {Say.count(after)} soldiers now, not {Say.count(before)}`
		Army.apply(edits, `Make it {FAIR_WORDS[fair]}`)
		local ground = field.ground
		field = Forecast.field(model, Army.START.battle, lead)
		field.ground = ground
		if #edits > 0 then
			tally = nil
		end
		studio.show_progress({ done = 0.6, words = "Playing the battle" })
	end
	if work <= 0 then
		-- Weighing a great battle leaves no room in this press to play it.
		Forecast.forget()
		Window.show(model, "success", `{changed}.`, "Press Play it out to see how it goes now.", { fc_lead = lead })
		return { says = `{changed}. Play it out to see how it goes now.`, page = "forecast" }
	end
	tally = tally or Forecast.new(field)
	if tally.plays < ALL then
		tally = Forecast.play(field, tally, PRESS, work, fair ~= nil)
	end
	tally.scene = model.scene
	Forecast.keep(tally)
	local values, title, long = shown(model, field, tally)
	values.fc_lead = lead
	if changed then
		Window.show(model, "success", `{changed}.`, `{title}. {values.fc_text}`, values)
	else
		values.banner_title, values.level = "", model.scene
		Say.show(values)
	end
	local advice = {}
	for _, one in values.fc_advice do
		table.insert(advice, `{one.title}: {one.text}`)
	end
	return {
		says = (if changed then `{changed}. ` else "") .. `{title}, after {Say.some(tally.plays, "battle")} of about {long}.`
			.. (if advice[1] then ` {advice[1]}` else ""),
		armies = values.fc_armies, advice = advice, page = "forecast",
	}
end
