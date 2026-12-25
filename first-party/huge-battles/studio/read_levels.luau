-- Reads the game's levels for the Levels page and for the assistant: how
-- hard each is meant to be, how often it is won when the Studio plays it,
-- and whether it has changed since. It changes nothing in the game.
local Army = require("./army")
local Forecast = require("./forecast")
local Levels = require("./levels")
local Say = require("./say")
local Scene = require("./scene")

-- What a tally says, in 100.
local function percent(tally): number?
	return if type(tally) == "table" and tally.plays > 0 then math.floor(tally.wins / tally.plays * 100 + 0.5) else nil
end

-- How hard a level is in a word, from how often it is won.
local function feels(wins: number): string
	return if wins >= 90 then "Almost always won" elseif wins >= 70 then "Usually won" elseif wins >= 45 then "Won about half the time" elseif wins >= 20 then "Usually lost" else "Almost always lost"
end

local function one_level(level, i: number, all: number, climb, of)
	local model = Army.read(level.scene)
	local with, against = Levels.strength(model)
	local aim = of.aim or Levels.aim(climb, i, all)
	local usual, idle = percent(of.usual), percent(of.idle)
	local state = "new"
	if usual then
		state = if Forecast.mark(Levels.field(model, "advance")) ~= of.mark then "changed" elseif Levels.near(of.usual, aim) then "good" else "off"
	end
	local badge = if state == "new" then { label = "Not played", tone = "neutral" }
		elseif state == "changed" then { label = "Changed", tone = "yellow" }
		else { label = `Won {usual} in 100`, tone = if state == "good" then "green" else "orange" }
	local minutes = if usual then of.usual.seconds / of.usual.plays else 0
	return {
		scene = level.scene, name = level.name, number = i, aim = aim, own_aim = of.aim ~= nil, state = state, badge = badge,
		usual = if state == "changed" then nil else usual, idle = if state == "changed" then nil else idle,
		plays = if usual then of.usual.plays else 0, with = with, against = against, long = if usual then Forecast.long(minutes) else nil,
	}
end

local function window(model)
	local kept, state = Levels.kept(), Say.kept()
	local climb = Levels.climb({ first = state.lv_first, last = state.lv_last, shape = state.lv_shape }, kept)
	local list, items, rows = Army.levels(), {}, {}
	local count = { good = 0, off = 0, new = 0, changed = 0 }
	local open = nil
	for i, level in list do
		local one = one_level(level, i, #list, climb, kept.of[level.scene] or {})
		count[one.state] += 1
		items[i] = {
			id = level.scene, label = `{i}. {level.name}`, icon = "flag", badge = one.badge,
			description = `{Say.count(one.with)} against {Say.count(one.against)}{if one.long then `, {one.long}` else ""}`,
		}
		rows[i] = { level = `{i}. {Say.cut(level.name, 18)}`, aim = one.aim, usual = one.usual, idle = one.idle }
		if level.scene == model.scene then
			open = one
		end
	end
	local waiting = #list - count.good
	local words = if #list == 0 then "" elseif waiting == 0 then "Every level is as hard as it is meant to be."
		elseif count.new == #list then "No level has been played yet. Tune them, and each enemy is made the size that fits."
		else `{Say.some(waiting, "level")} {if waiting == 1 then "isn't" else "aren't"} as hard as {if waiting == 1 then "it is" else "they are"} meant to be yet.`
	if open then
		open.title = Levels.named(open.number, open.name)
		open.first, open.last = open.number == 1, open.number == #list
		open.with_words, open.against_words = `{Say.count(open.with)} with the player`, `{Say.count(open.against)} against them`
		open.aim_words = `Meant to be won {open.aim} times in 100{if open.own_aim then ", a number of its own" else ""}`
		open.usual_words = if open.usual then `{feels(open.usual)}: {open.usual} of 100 for a player who marches at the enemy, after {Say.some(open.plays, "battle")}`
			elseif open.state == "changed" then "It has changed since it was played"
			else "Not played yet"
		open.idle_words = if open.idle then `{open.idle} of 100 for a player who never gives an order` else ""
		open.long_words = if open.long and open.state ~= "changed" then `About {open.long} long` else ""
		open.usual_share = (open.usual or 0) / 100
	end
	return {
		some = #list > 0, many = #list > 1, levels = items, rows = rows, words = words, all_good = #list > 0 and waiting == 0,
		title = Say.some(#list, "level"), open = open, climb = climb,
	}
end

function run(input)
	local a = input.arguments or {}
	local model = Army.read(a.level)
	if a.window == true then
		return window(model)
	end
	local kept, rows, words = Levels.kept(), {}, {}
	local climb = Levels.climb({}, kept)
	local list = Army.levels()
	for i, level in list do
		local one = one_level(level, i, #list, climb, kept.of[level.scene] or {})
		rows[i] = {
			level = one.scene, name = one.name, number = i, should_win_of_100 = one.aim, own_number = one.own_aim or nil, wins_of_100 = one.usual,
			wins_of_100_with_no_orders = one.idle, plays = one.plays, soldiers = one.with, enemy = one.against, length = one.long,
			state = if one.state == "good" then "as hard as asked" elseif one.state == "off" then "not as hard as asked" elseif one.state == "changed" then "changed since it was played" else "not played yet",
		}
		words[i] = `{i}. {one.name}: {if one.usual then `won {one.usual} of 100, {one.aim} asked` else `{rows[i].state}, {one.aim} asked`}`
	end
	if #list == 0 then
		return { says = "The game has no battle yet. set_up_battle makes the first level.", levels = {} }
	end
	return {
		says = `{Say.cut(table.concat(words, ". "), 1500)}. These are battles the Studio plays by itself with a player who marches at the enemy, not people's.`,
		levels = rows, climb = climb, starts_in = Scene.start(),
	}
end
