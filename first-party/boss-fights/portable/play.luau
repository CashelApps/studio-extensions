-- Plays one scene of `scenes.json` in Cashel and logs PASS or FAIL. It is a
-- rule's script, in a game that has the plugin's parts, the scene's fighters
-- and arena in place, and the scene itself as the module `boss_scene`. A port
-- writes its own; README.md says what each step means.
local Scene = require(game.ReplicatedStorage["boss_scene"])
local Stage = require(game.ReplicatedStorage["cashel-boss_fights-stage"])
local Encounter = require(game.ReplicatedStorage["contract-encounter-1"])
local Rules = Stage.Rules
local bf, bf_fight = Stage.bf, Stage.bf_fight

local KEY = "boss_scene"
-- A hit is felt a tick or two later, so the next one waits this many.
local FELT = 6

local function player()
	for _, o in ipairs(game.objects("health")) do
		if game.player(o) then
			return o
		end
	end
	return nil
end

-- Everybody of a sheet who is still standing.
local function of(sheet)
	local list = {}
	local number = Stage.sheet(sheet).number
	for _, o in ipairs(Stage.all("bf")) do
		if game.get(o, bf.sheet) == number and Stage.alive(o) then
			list[#list + 1] = o
		end
	end
	return list
end

local function arena()
	return Stage.all("bf_fight")[1]
end

-- Moves the player across and along the ground; side-on there is only
-- across, so both numbers count.
local function put(to)
	local me = player()
	local x, y, z = game.position_xyz(me)
	local world = Stage.world()
	if world == Stage.GROUND then
		game.set_position_xyz(me, to[1], y, to[2])
	elseif world == Stage.SIDE then
		game.set_position_xyz(me, to[1] + to[2], y, z)
	else
		game.set_position_xyz(me, to[1], to[2], z)
	end
end

local function gates()
	local me = arena()
	local places = (game.kept("bf.arena." .. me) or { gates = {} }).gates
	local shut, open = 0, 0
	for id, place in pairs(places) do
		local o = game.find(id)
		if o then
			local x, y, z = game.position_xyz(o)
			local off = math.abs(x - place[1]) + math.abs(y - place[2]) + math.abs(z - place[3])
			-- A wall of light stays where it is and lets everybody through.
			if off < 0.05 and game.collides(o) then
				shut = shut + 1
			else
				open = open + 1
			end
		end
	end
	return open == 0 and shut > 0 and "shut" or shut == 0 and open > 0 and "open" or "between"
end

-- What isn't as `fact` says, or nothing when all of it is.
local function wrong(fact)
	if fact.player_health then
		local points = game.get(player(), "health.points")
		if math.abs(points - fact.player_health) > 0.5 then
			return "the player has " .. points .. " health, not " .. fact.player_health
		end
	end
	if fact.doing then
		local o = of(fact.doing[1])[1]
		local doing = o and Rules.MODES[game.get(o, bf.mode)] or "gone"
		if doing ~= fact.doing[2] then
			return fact.doing[1] .. " is " .. doing .. ", not " .. fact.doing[2]
		end
	end
	if fact.standing then
		local count = #of(fact.standing[1])
		if count ~= fact.standing[2] then
			return count .. " of " .. fact.standing[1] .. " stand, not " .. fact.standing[2]
		end
	end
	if fact.fight and Encounter.state(arena()).on ~= fact.fight then
		return "the fight is " .. Encounter.state(arena()).on .. ", not " .. fact.fight
	end
	if fact.gates and gates() ~= fact.gates then
		return "the gates are " .. gates() .. ", not " .. fact.gates
	end
	return nil
end

local function fits(want, event)
	for name, value in pairs(want) do
		if event[name] ~= value then
			return false
		end
	end
	return true
end

local function finish(s, why)
	s.done = true
	game.log((why and "FAIL " or "PASS ") .. Scene.name .. (why and ": step " .. s.step .. ", " .. why or ""))
end

local function next_step(s, now)
	s.step, s.since, s.said = s.step + 1, now, nil
end

function on_start()
	game.keep(KEY, { step = 0, since = 0, events = {}, last = 0 })
end

function on_event(name)
	local what = string.match(name, "^encounter_(.+)$")
	local s = what and game.kept(KEY)
	if not s or s.done then
		return
	end
	local data = game.event_data() or {}
	local event = { event = what, at = game.tick() }
	for key, value in pairs(data) do
		if type(value) ~= "table" then
			event[key] = value
		end
	end
	-- A scene names a fighter by its sheet.
	if data.who and what ~= "down" then
		event.who = Stage.sheet(game.get(data.who, bf.sheet)).id
	end
	s.events[#s.events + 1] = event
	game.keep(KEY, s)
end

function on_tick()
	local s = game.kept(KEY)
	local now, rate = game.tick(), game.tick_rate()
	if s.done then
		return
	end
	if s.step == 0 then
		if now < 3 then
			return
		end
		game.set(player(), "health.points", Scene.player.health or 100)
		put(Scene.player.at)
		next_step(s, now)
	end
	-- Steps that take no time follow each other at once, a few to a tick.
	for _ = 1, 4 do
		local step = Scene.steps[s.step]
		if not step then
			finish(s)
			break
		end
		local gone = (now - s.since) / rate
		if step.wait then
			if gone < step.wait then
				break
			end
			next_step(s, now)
		elseif step.move then
			put(step.to)
			next_step(s, now)
		elseif step.hit then
			if s.hit and now - s.hit < FELT then
				break
			end
			local o = of(step.hit)[1]
			if not o then
				finish(s, "nobody of " .. step.hit .. " stands to be hit")
				break
			end
			Encounter.hit(o, step.points, player(), 0)
			s.hit = now
			next_step(s, now)
			break
		elseif step["until"] then
			local found
			while #s.events > 0 and not found do
				local event = table.remove(s.events, 1)
				if fits(step["until"], event) then
					found = event
				end
			end
			if found then
				local after = (found.at - s.last) / rate
				if step.after and (after < step.after[1] or after > step.after[2]) then
					finish(s, string.format("%s came %.2f s after, not %.2f to %.2f", found.event, after, step.after[1], step.after[2]))
					break
				end
				s.last = found.at
				next_step(s, now)
			elseif gone > step.within then
				finish(s, "no " .. step["until"].event .. " in " .. step.within .. " s")
				break
			else
				break
			end
		elseif step.never then
			for _, event in ipairs(s.events) do
				if fits(step.never, event) then
					finish(s, event.event .. " came, and should not have")
				end
			end
			if s.done or gone < step["for"] then
				break
			end
			next_step(s, now)
		elseif step.check then
			local why = wrong(step.check)
			if why and gone >= (step.within or 0) then
				finish(s, why)
				break
			elseif why then
				break
			end
			next_step(s, now)
		elseif step.at_once then
			local count = 0
			for _, o in ipairs(Stage.all("bf")) do
				local mode = game.get(o, bf.mode)
				if mode == Rules.WARN or mode == Rules.STRIKE then
					count = count + 1
				end
			end
			s.said = s.said or {}
			for _, event in ipairs(s.events) do
				if event.event == "strike" then
					s.said[event.who] = true
				end
			end
			s.events = {}
			if count > step.at_once then
				finish(s, count .. " attack at once")
				break
			elseif gone < step["for"] then
				break
			end
			local missing
			for _, who in ipairs(step.seen or {}) do
				missing = missing or (not s.said[who] and who)
			end
			if missing then
				finish(s, missing .. " never had its turn")
				break
			end
			next_step(s, now)
		else
			finish(s, "a step this script can't read")
			break
		end
	end
	game.keep(KEY, s)
end
