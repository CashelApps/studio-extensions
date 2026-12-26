-- The levels of a game and how hard each is: how often a player should win
-- it, how often one does when the forecast plays it, and the size the enemy
-- needs for the two to meet. A level is a scene with a battle of its own,
-- and what is known of it is kept in the plugin's store under its scene.
local Army = require("./army")
local Forecast = require("./forecast")
local Ground = require("./ground")
local Say = require("./say")
local Scene = require("./scene")
local Window = require("./window")

local Levels = {}

-- The players each level is played by: one that marches at the enemy and
-- fights whoever is nearest, as most people do before they know better, and
-- one that never gives an order.
Levels.players = { usual = "advance", idle = "none" }

-- How a game gets harder from its first level to its last.
Levels.SHAPES = { "steady", "late", "early", "waves" }

-- The battles a press plays of one level: the first few close in on the size
-- of the enemy, and then the most there are to find it, to measure a level as
-- it is, and with no orders. Only those a level is found and measured by are
-- played in the forecast's own steps: the others take the longer ones, for
-- half the work. A hundred battles tell how often a level is won within about
-- five in a hundred, so two levels come out the right way round.
local FEW, USUAL, PLAYED, IDLE = 5, 160, 60, 12
-- As many as a level is worth playing: more would hardly say more.
local MANY = 400
-- After how many battles the size is looked at again, how far from the size
-- it ends at, as a part of it, a battle still tells how that one goes, and by
-- how many wins in 100 it must be off to be worth changing: every change
-- starts the count of battles afresh.
local EACH, CLOSE, OFF = 6, 0.02, 3
-- The fewest battles that say how often a level is won.
Levels.ENOUGH = 12
local WORK = Forecast.WORK
-- The most work a press spends on all its levels together, in about as many
-- runs, and what all the battles of one level come to.
Levels.MOST = 180 * WORK
local ALL = (FEW / 2 + USUAL + IDLE / 2) * 1.1

-- How often the player should win level `i` of `n`, in 100, on the way from
-- `first` to `last`.
function Levels.aim(climb, i: number, n: number): number
	local function at(i: number): number
		local t = if n > 1 then math.max(0, math.min(1, (i - 1) / (n - 1))) else 0
		if climb.shape == "late" then
			t = t ^ 1.8
		elseif climb.shape == "early" then
			t = t ^ 0.55
		end
		return climb.first + (climb.last - climb.first) * t
	end
	-- Every third level is a rest, a little easier than the one before it.
	local rest = climb.shape == "waves" and i % 3 == 0 and i < n
	return math.max(3, math.min(98, math.floor(at(if rest then i - 1.6 else i) + 0.5)))
end

-- The climb the page or a tool asked for, over the one the game keeps.
function Levels.climb(a, kept): any
	local was = kept.climb or {}
	local function wins(value, otherwise)
		local n = Say.whole(value)
		if n and (n < 3 or n > 98) then
			error("How often a player should win is a number from 3 to 98, out of 100 battles.", 0)
		end
		return n or otherwise
	end
	return {
		first = wins(a.first, was.first or 95), last = wins(a.last, was.last or 40),
		shape = Window.one_of(a.shape, Levels.SHAPES, "a way for the levels to get harder") or was.shape or "steady",
	}
end

---------------------------------------------------------------------------
-- What the plugin remembers of the levels
---------------------------------------------------------------------------

-- `{climb = {first, last, shape}, of = {[scene] = {aim, mark, usual, idle}}}`:
-- `aim` only for a level with one of its own, and the two players' battles
-- as `{plays, wins, seconds, left}`, played while the level had `mark`.
function Levels.kept(): any
	local kept = studio.read_store({ key = "levels" })
	local out = if type(kept) == "table" then kept else {}
	out.of = if type(out.of) == "table" then out.of else {}
	return out
end

function Levels.keep(kept)
	for scene in kept.of do
		local found = false
		for _, level in Army.levels() do
			found = found or level.scene == scene
		end
		if not found then
			kept.of[scene] = nil
		end
	end
	studio.write_store({ key = "levels", value = kept })
end

-- A game that starts in a level starts in its first one, whichever that is
-- once levels are added, moved or taken out. One that starts in a menu stays
-- as it is.
function Levels.start_first(edits)
	local levels = Army.levels()
	local start = Scene.start()
	for i, level in levels do
		if i > 1 and level.scene == start then
			Scene.start_in(levels[1].scene, edits)
		end
	end
end

-- What a level is called where levels are counted: "Level 2, The ford".
function Levels.named(i: number, name: string): string
	return if string.match(string.lower(name), "^level%s*%d+$") then name else `Level {i}, {name}`
end

-- The battle of a level as the forecast plays it, with the player's army
-- led as `how` says.
function Levels.field(model, how: string)
	return Forecast.field(model, Army.START.battle, how)
end

-- The side the player is on.
function Levels.side(model): number
	local s = model.battle and model.battle.s or Army.START.battle
	local first = nil
	for army = 1, Army.MOST do
		for _, r in model.regiments do
			if r.s.army == army then
				if s[`plan_{army}`] == "none" then
					return s[`side_{army}`]
				end
				first = first or s[`side_{army}`]
				break
			end
		end
	end
	return first or 1
end

-- How many soldiers are with the player and against them.
function Levels.strength(model): (number, number)
	local s, side = model.battle and model.battle.s or Army.START.battle, Levels.side(model)
	local with, against = 0, 0
	for _, r in model.regiments do
		if s[`side_{r.s.army}`] == side then
			with += Army.soldiers(model, r)
		else
			against += Army.soldiers(model, r)
		end
	end
	return with, against
end

---------------------------------------------------------------------------
-- How big the enemy is
---------------------------------------------------------------------------

-- Makes the enemy of a level `exp(at)` times as big. One that no longer has
-- room where it stands is spread out as it is: wider and deeper, with every
-- regiment where it was in the line. Answers how many it was and is.
function Levels.resize(model, at: number, edits): (number, number)
	if at == 0 then
		local _, against = Levels.strength(model)
		return against, against
	end
	local s, side = model.battle and model.battle.s or Army.START.battle, Levels.side(model)
	local times = math.exp(at)
	local before, after = 0, 0
	local crowded = #Window.crowded(model)
	local armies = {}
	for _, r in model.regiments do
		if s[`side_{r.s.army}`] ~= side then
			local was = Army.soldiers(model, r)
			local now = math.max(1, math.min(2000, math.floor(was * times + 0.5)))
			-- A round number reads better on a card, where it is as close.
			now = if now >= 200 then math.floor(now / 5 + 0.5) * 5 else now
			local hw, hd = Army.block(model, r)
			if now ~= was then
				Army.change(model, r, { soldiers = now }, edits)
			end
			local wide, deep = Army.block(model, r)
			local army = armies[r.s.army] or { list = {}, wide = 1, deep = 1 }
			armies[r.s.army] = army
			table.insert(army.list, r)
			army.wide, army.deep = math.max(army.wide, wide / math.max(0.1, hw)), math.max(army.deep, deep / math.max(0.1, hd))
			before += was
			after += now
		end
	end
	if after <= before or #Window.crowded(model) <= crowded then
		return before, after
	end
	for _, army in armies do
		local fx, fz, x, z = 0, 0, 0, 0
		for _, r in army.list do
			fx, fz, x, z = fx + r.fx, fz + r.fz, x + r.x / #army.list, z + r.z / #army.list
		end
		local long = math.sqrt(fx * fx + fz * fz)
		if long < 0.1 then
			continue
		end
		fx, fz = fx / long, fz / long
		for _, r in army.list do
			local u, v = (r.x - x) * -fz + (r.z - z) * fx, (r.x - x) * fx + (r.z - z) * fz
			u, v = u * army.wide, v * army.deep
			-- To the decimetre, so the game has it back as it is here.
			r.x = math.floor((x - fz * u + fx * v) * 10 + 0.5) / 10
			r.z = math.floor((z + fx * u + fz * v) * 10 + 0.5) / 10
			r.y = Army.ground_y(model, r.x, r.z, r.y)
			for _, edit in Army.place_edits(model, r) do
				table.insert(edits, edit)
			end
		end
	end
	return before, after
end

---------------------------------------------------------------------------
-- Finding it
---------------------------------------------------------------------------

-- How steeply a level goes from won to lost as the enemy grows, from the
-- ready battles: a great one turns slowly, a skirmish all at once.
local STEEPS = { 2, 3.5, 5, 7, 10, 14, 20, 28 }
local USUALLY = math.log(11)

local function chance(even: number, steep: number, at: number): number
	return 1 / (1 + math.exp(steep * (at - even)))
end

-- How big to make the enemy for the player to win `want` in 100, and how
-- often they win as the level is and at the size `now`, from the battles
-- played at different sizes: `plays` is a list of `{at, won, lost}`. Every way the level may go
-- counts for as much as it is likely, with what battles usually do to go by
-- while there are few.
function Levels.fit(plays, want: number, now: number): (number, number, number)
	local odds = math.log(want / (100 - want))
	local ways, best = {}, -math.huge
	for _, steep in STEEPS do
		local off = (math.log(steep) - USUALLY) / 0.8
		for i = -44, 44 do
			local even = i * 0.05
			local sum = -0.5 * off * off - 0.5 * (even / 1.2) ^ 2
			for _, one in plays do
				local p = chance(even, steep, one[1])
				sum += one[2] * math.log(math.max(1e-6, p)) + one[3] * math.log(math.max(1e-6, 1 - p))
			end
			best = math.max(best, sum)
			table.insert(ways, { sum, even - odds / steep, chance(even, steep, 0), chance(even, steep, now) })
		end
	end
	local all, size, as_is, wins = 0, 0, 0, 0
	for _, way in ways do
		local likely = math.exp(way[1] - best)
		all, size = all + likely, size + likely * way[2]
		as_is, wins = as_is + likely * way[3], wins + likely * way[4]
	end
	return math.max(-2.3, math.min(2.3, size / all)), as_is / all * 100, wins / all * 100
end

-- Whether a level is won about as often as was asked, for as many battles as
-- were played of it.
function Levels.near(tally, want: number): boolean
	local p = want / 100
	return math.abs(tally.wins / tally.plays * 100 - want) <= math.max(6, 130 * math.sqrt(p * (1 - p) / tally.plays))
end

local function none()
	return { plays = 0, wins = 0, seconds = 0, left = 0 }
end

-- Works out the size of the enemy again, from every battle of the level so
-- far. One that is as hard as it should be stays as it is, and one that is
-- already being played at a size close enough goes on with it.
local function aim(job)
	if job.want then
		local size, as_is, now = Levels.fit(job.plays, job.want, job.at)
		if math.abs(as_is - job.want) <= 2 then
			job.at = 0
		elseif math.abs(now - job.want) > OFF then
			job.at = size
		end
	end
end

-- A level about to be tuned, or only played with no `want`, as a table that
-- can be handed from one run to the next. `share` is how much work it may
-- take. What is `known` of the level as it is now counts.
function Levels.begin(model, want: number?, share: number, known: any?): any
	local job: any = {
		scene = model.scene, mark = Forecast.mark(Levels.field(model, "advance")), want = want, share = share,
		doing = "usual", spent = 0, dear = 0, at = 0, plays = {}, count = 0, most = if want then USUAL else PLAYED,
		usual = none(), idle = none(), known = 0, had = 0,
	}
	local usual = known and known.mark == job.mark and known.usual
	if usual and usual.plays > 0 then
		job.plays[1] = { 0, usual.wins, usual.plays - usual.wins, usual.seconds, usual.left }
		job.usual, job.idle = table.clone(usual), table.clone(known.idle or none())
		job.known, job.had = usual.plays, job.idle.plays
		aim(job)
	elseif want then
		job.doing = "find"
	end
	return job
end

-- About how much work one battle of a level is to measure.
function Levels.cost(model): number
	local n = #model.regiments
	return n * (1 + n / 66) * 300
end

-- Shares a press's work out between levels, whose battles cost `costs`, so
-- that each is played as often as the others: they are measured as well.
function Levels.shares(costs: { number }): { number }
	local all = 0
	for _, cost in costs do
		all += cost
	end
	local out = {}
	for i, cost in costs do
		out[i] = cost * math.min(ALL, Levels.MOST / all)
	end
	return out
end

-- The battles of a level that tell how it goes at the size it is now: those
-- played at that size, or so close to it that luck does more.
local function measured(job)
	local tally = none()
	for _, one in job.plays do
		if one[4] and math.abs(one[1] - job.at) <= CLOSE then
			tally.plays += one[2] + one[3]
			tally.wins += one[2]
			tally.seconds += one[4]
			tally.left += one[5]
		end
	end
	return tally
end

-- Ends a level's battles at the size its enemy should have. A size that was
-- hardly played says nothing of how often it is won, so then it is the one
-- nearest to it that was played enough, or else the one played most.
local function settle(job)
	aim(job)
	local want = job.at
	local at, tally = want, measured(job)
	for _, one in job.plays do
		job.at = one[1]
		local other = measured(job)
		local had, has = math.min(Levels.ENOUGH, tally.plays), math.min(Levels.ENOUGH, other.plays)
		if has > had or (has == had and math.abs(job.at - want) < math.abs(at - want)) then
			at, tally = job.at, other
		end
	end
	job.at, job.usual = at, tally
end

-- Has a level that was done played some more, for `work` more of it.
function Levels.again(job, work: number)
	job.doing, job.share, job.most = "usual", job.spent + work, job.count + USUAL
	job.again = (job.again or 0) + 1
	job.idle, job.had = none(), 0
end

-- How often one level is gone back to by itself.
local TWICE = 2

-- The level worth more battles, or nil when there is none: one that came out
-- easier than the one before it, though it is meant to be harder, or one
-- that isn't won about as often as was asked. Few battles say that much by
-- chance. Of two, it is the one that is further off for how much it was
-- played.
function Levels.unsettled(jobs): any
	local function rate(job): number?
		return if job.want and not job.big and not job.gone and job.usual.plays >= 6 then job.usual.wins / job.usual.plays * 100 else nil
	end
	local function off(job): number
		return math.abs((rate(job) or job.want) - job.want) * math.sqrt(job.usual.plays)
	end
	for i = 2, #jobs do
		local a, b = jobs[i - 1], jobs[i]
		local x, y = rate(a), rate(b)
		if x and y and a.want > b.want and y >= x then
			return if off(a) > off(b) then a else b
		end
	end
	local worst = nil
	for _, job in jobs do
		if rate(job) and (job.again or 0) < TWICE and not Levels.near(job.usual, job.want) and (not worst or off(job) > off(worst)) then
			worst = job
		end
	end
	return worst
end

-- Works on a level for as long as `work` allows. `model` is its table as
-- this run read it; the enemy is made the size being tried in it, so nobody
-- else should use it after. Answers what is left of `work`, and says in
-- `job.doing` what comes next: "done" when nothing does. One too great to be
-- played out in a run has `job.big`.
function Levels.work(model, job, work: number): number
	local side = Levels.side(model)
	if job.ground == nil then
		job.ground = Ground.read(model) or false
	end
	local first, whole = true, work >= WORK
	local function fits(rough: boolean): boolean
		return first or job.dear * (if rough then 0.5 else 1) <= work
	end
	-- What a battle cost, and whether it was played to an end. One that a run
	-- of its own isn't enough for never will be. Two rough ones are the work of
	-- one that is measured.
	local function took(cost: number, ended: boolean, rough: boolean): boolean
		job.big = first and whole and not ended
		first = false
		work -= cost
		job.spent += cost
		job.dear = math.max(job.dear, if rough then 2 * cost else cost)
		return ended
	end
	local function field_for(how: string)
		local field = Levels.field(model, how)
		field.ground = job.ground
		return field
	end
	if job.doing == "find" then
		-- The first few close in on an even fight, by less each time. They count
		-- for half of what the others do.
		local field = field_for("advance")
		local usual = {}
		for i, r in field.list do
			usual[i] = r.soldiers
		end
		while job.doing == "find" and fits(true) do
			for i, r in field.list do
				if r.side ~= side then
					r.soldiers = math.max(1, math.min(2000, math.floor(usual[i] * math.exp(job.at) + 0.5)))
				end
			end
			local n = job.count + 1
			local cost, ended, won, went = Forecast.one(field, side, n, if first then work * 1.1 else work, first, true)
			if not took(cost, ended, true) then
				break
			end
			table.insert(job.plays, { job.at, if won then 0.5 else 0, if won then 0 else 0.5 })
			job.count = n
			job.at = math.max(-1.8, math.min(1.8, job.at + 0.5 / n * went))
			if n == FEW then
				job.doing = "usual"
				aim(job)
			end
		end
	end
	-- The others are played as the game will have them: round numbers, and room
	-- for all.
	local stood = {}
	for i, r in model.regiments do
		stood[i] = { r.s.soldiers, r.x, r.y, r.z }
	end
	local at, field, last = nil, nil, nil
	local function stand(rough: boolean)
		if at ~= job.at then
			for i, r in model.regiments do
				r.s.soldiers, r.x, r.y, r.z = stood[i][1], stood[i][2], stood[i][3], stood[i][4]
			end
			at, last = job.at, nil
			Levels.resize(model, at, {})
		end
		field = field_for(if rough then Levels.players.idle else Levels.players.usual)
	end
	while job.doing == "usual" and fits(false) do
		if job.spent + 2 * job.dear >= job.share * 0.9 or job.count >= job.most or job.usual.plays >= MANY then
			settle(job)
			job.doing = "idle"
			break
		end
		if at ~= job.at then
			stand(false)
		end
		-- Never the same battle twice of one level.
		local cost, ended, won, _, left, seconds = Forecast.one(field, side, 1000 + job.known + job.count, if first then work * 1.1 else work, first, false)
		if not took(cost, ended, false) then
			break
		end
		if not last then
			last = { at, 0, 0, 0, 0 }
			table.insert(job.plays, last)
		end
		last[2] += if won then 1 else 0
		last[3] += if won then 0 else 1
		last[4] += seconds
		last[5] += left
		job.count += 1
		-- Not once there is no time left to play another size enough.
		if job.count % EACH == 0 and job.count + Levels.ENOUGH <= job.most and job.spent + (Levels.ENOUGH + 2) * job.dear < job.share * 0.9 then
			aim(job)
		end
		job.usual = measured(job)
	end
	if job.doing == "idle" and fits(true) then
		stand(true)
		while job.doing == "idle" and fits(true) do
			local tally = job.idle
			if tally.plays - job.had >= IDLE or job.spent >= job.share then
				job.doing = "done"
				break
			end
			local cost, ended, won, _, left, seconds = Forecast.one(field, side, 5000 + tally.plays, if first then work * 1.1 else work, first, true)
			if not took(cost, ended, true) then
				break
			end
			tally.plays += 1
			tally.wins += if won then 1 else 0
			tally.seconds += seconds
			tally.left += left
		end
	end

	if job.doing == "done" then
		-- It is read again should the level be worth another round.
		job.ground = nil
	end
	return work
end

return Levels
