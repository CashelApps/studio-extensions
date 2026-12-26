-- Makes every level as hard as it is meant to be. Each level's battle is
-- played many times over with the game's own rules, its enemy is made bigger
-- or smaller until a usual player wins as often as the climb asks, and what
-- came of it is kept for the Levels page. It works in steps, so the game
-- stays free while a long one runs, and all of it is one change.
local Army = require("./army")
local Forecast = require("./forecast")
local Levels = require("./levels")
local Say = require("./say")
local Screens = require("./screens")
local Window = require("./window")

-- What stops a level from being played, in a few words, or nil.
local function wrong(model): string?
	if #model.unread > 0 then
		return "its scene's file couldn't be read"
	elseif not model.battle or #model.regiments == 0 then
		return "it has no battle"
	end
	return if Forecast.wrong(Levels.field(model, "advance")) then "it has nobody to fight" else nil
end

-- The levels to work on and how often a player should win each, worked out
-- in the first step and handed on from there.
local function begin(a): any
	local kept = Levels.kept()
	local climb = Levels.climb(a, kept)
	local only = if Say.given(a.only) then Army.read(a.only).scene else nil
	local levels, costs, at, skipped = Army.levels(), {}, { climb = climb, i = 1, jobs = {} } :: any, {}
	if #levels == 0 then
		error("The game has no battle to play yet. Set one up first.", 0)
	end
	local models = {}
	for i, level in levels do
		if only and level.scene ~= only then
			continue
		end
		local model = Army.read(level.scene)
		local why = wrong(model)
		if why then
			table.insert(skipped, `{level.name}: {why}`)
		else
			table.insert(models, { model = model, i = i, of = kept.of[level.scene] })
			table.insert(costs, Levels.cost(model))
		end
	end
	if #models == 0 then
		error(if only then `This level can't be played: {string.match(skipped[1] or "", ": (.*)$") or "it has no battle"}.` else `No level can be played. {Say.list(skipped, 3)}.`, 0)
	end
	for n, share in Levels.shares(costs) do
		local one = models[n]
		local want = (one.of and one.of.aim) or Levels.aim(climb, one.i, #levels)
		local job = Levels.begin(one.model, if a.only_play == true then nil else want, share, one.of)
		job.name, job.aim = levels[one.i].name, want
		at.jobs[n] = job
	end
	at.skipped = skipped
	return at
end

-- How many times a press goes back to a level that isn't settled yet, and the
-- runs' work each time is worth.
local BACK, WORTH = 5, 20

-- How far the whole press has got, from 0 to 1.
local function gone(at): number
	local share, spent = 0, 0
	for _, job in at.jobs do
		share += job.share
		spent += if job.doing == "done" or job.gone or job.big then job.share else math.min(job.spent, job.share)
	end
	at.gone = math.max(at.gone or 0, math.min(0.98, spent / math.max(1, share)))
	return at.gone
end

-- Plays the levels for as long as one step may. Answers whether any is left.
local function play(at): boolean
	local work = Forecast.WORK
	while work > 0 do
		if not at.jobs[at.i] then
			-- All are played. One that isn't as hard as it is meant to be, or is
			-- easier than the one before it, is played some more.
			local job = if (at.back or 0) < BACK then Levels.unsettled(at.jobs) else nil
			if not job then
				return false
			end
			at.back = (at.back or 0) + 1
			Levels.again(job, WORTH * Forecast.WORK)
			at.i = table.find(at.jobs, job) :: number
			return true
		end
		local job = at.jobs[at.i]
		studio.show_progress({ done = gone(at), words = `Playing {Say.cut(job.name, 60)}, {at.i} of {#at.jobs}` })
		local model = Army.read(job.scene)
		if wrong(model) or Forecast.mark(Levels.field(model, "advance")) ~= job.mark then
			job.gone = true
		elseif work < Forecast.WORK and work < 2 * Levels.cost(model) then
			return true
		else
			work = Levels.work(model, job, work)
			if job.doing ~= "done" and not job.big then
				-- No room for one more of its battles, or its enemy is to be made
				-- another size, for which the next step reads it afresh.
				return true
			end
		end
		repeat
			at.i += 1
			local after = at.jobs[at.i]
		until not after or not (after.doing == "done" or after.gone or after.big)
	end
	return true
end

local function percent(tally): number
	return math.floor(tally.wins / math.max(1, tally.plays) * 100 + 0.5)
end

function run(input)
	local a = input.arguments or {}
	local handed = if type(input.handed) == "table" then input.handed else {}
	if handed.trying then
		-- A live view has the time of one step: the levels as they are.
		return { says = "The levels as they are now." }
	end
	local at = handed.more
	if type(at) ~= "table" then
		at = begin(a)
	end
	if handed.last ~= true and not at.over then
		at.over = not play(at)
		-- What this step played, it made another size to play. The one that
		-- changes the game reads each level as the game has it.
		return { more = at }
	end

	studio.show_progress({ done = 0.99, words = if a.only_play == true then "Counting the wins" else "Making the armies that size" })
	local kept, edits = Levels.kept(), {}
	local rows, words, sized, left, moved = {}, {}, 0, 0, {}
	local plays, off = 0, 0
	if a.only_play ~= true then
		kept.climb = at.climb
	end
	for _, job in at.jobs do
		-- One the time ran out on counts if it was played enough to tell, and
		-- one that no battle was measured of never does.
		local enough = job.usual.plays >= if job.doing == "done" then 1 else Levels.ENOUGH
		if job.gone then
			table.insert(moved, job.name)
			continue
		elseif job.big then
			table.insert(at.skipped, `{job.name}: it has too many regiments to play out here`)
			continue
		elseif not enough then
			left += 1
			continue
		end
		local model = Army.read(job.scene)
		if wrong(model) or Forecast.mark(Levels.field(model, "advance")) ~= job.mark then
			table.insert(moved, job.name)
			continue
		end
		local before, after = Levels.resize(model, job.at, edits)
		sized += if after ~= before then 1 else 0
		local of = kept.of[job.scene] or {}
		of.mark, of.usual, of.idle = Forecast.mark(Levels.field(model, "advance")), job.usual, job.idle
		kept.of[job.scene] = of
		plays += job.count + job.idle.plays - job.had
		off += if job.aim and not Levels.near(job.usual, job.aim) then 1 else 0
		table.insert(words, tostring(percent(job.usual)))
		table.insert(rows, {
			level = job.scene, name = job.name, aim = if a.only_play == true then nil else job.aim, wins_of_100 = percent(job.usual), plays = job.usual.plays,
			wins_of_100_with_no_orders = if job.idle.plays > 0 then percent(job.idle) else nil,
			enemy = after, enemy_before = if after ~= before then before else nil,
			minutes = math.floor(job.usual.seconds / math.max(1, job.usual.plays) / 6 + 0.5) / 10,
		})
	end
	-- The page goes on with the level it was on.
	local model = Army.read(nil)
	local by_hand = Screens.refresh(model, edits)
	if #edits > 0 then
		Army.apply(edits, if #rows == 1 then `Make {rows[1].name} as hard as it is meant to be` else "Tune the levels")
	end
	Levels.keep(kept)
	Forecast.forget()

	local more = {}
	if #rows > 0 then
		table.insert(more, "These are battles the Studio played by itself, with a player who marches at the enemy. No people played.")
	end
	if left > 0 then
		table.insert(more, `{Say.some(left, "level")} took longer than one press has: press again to go on.`)
	end
	if #moved > 0 then
		table.insert(more, `{Say.list(moved, 3)} changed while it was being played, so it stays as it is.`)
	end
	if #at.skipped > 0 then
		table.insert(more, `Not played: {Say.list(at.skipped, 3)}.`)
	end
	if by_hand then
		table.insert(more, by_hand)
	end
	local title
	if #rows == 0 then
		title = "No level was played to the end"
	elseif #rows == 1 then
		title = `{rows[1].name} is won {words[1]} times in 100{if rows[1].aim then `, for {rows[1].aim} asked` else ""}`
	else
		title = `The levels are won {Say.list(words, 30)} times in 100, first to last`
	end
	-- Good news only when every level is as hard as it is meant to be.
	Window.show(model, if #rows == 0 then "warning" elseif off > 0 or left > 0 then "info" else "success", title, table.concat(more, " "), {
		lv_first = at.climb.first, lv_last = at.climb.last, lv_shape = at.climb.shape,
	})
	-- The page a person pressed it on says how it went, at length.
	local short = #rows > 0 and input.caller == "person"
	local says = if short then `{if a.only_play == true then "Played" else "Tuned"} {Say.some(#rows, "level")} with {Say.count(plays)} battles.` else `{title}. {table.concat(more, " ")}`
	return { says = says, battles = plays, levels = rows, changed = sized, page = "levels" }
end
