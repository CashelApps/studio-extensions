-- Tries the book without playing: what a hero of a class comes to at a
-- level, with its damage each second and how it grows, or what a loot table
-- gives when it is rolled many times. It changes nothing.
local Begin = require("./begin")
local Heroes = require("./heroes")
local Rules = require("game/rules")
local Trials = require("./trials")
local game = require("./game")
local util = require("./util")

-- The ids in what one of the window's lists keeps.
local function ids_of(list)
	local out = {}
	for _, one in list or {} do
		table.insert(out, if type(one) == "table" then one.value else one)
	end
	return out
end

local function picked(value): string?
	return util.given(if type(value) == "table" then value.value else value)
end

-- What the window's page shows, each name there even with nothing to show.
local function for_window(B)
	local out = {
		hero = {
			name = "",
			words = "",
			learnt = "",
			stats = {},
			abilities = {},
			charts = { first = { name = "", rows = {} }, second = { name = "", rows = {} } },
		},
		loot = { name = "", words = "", drops = {}, rarities = {}, one = {}, bare = false },
		-- Whether there is a book to try at all.
		ready = B ~= nil,
		empty = B == nil,
	}
	if not B then
		return out
	end
	local panel = studio.read_panel({ part = "try" }) or {}
	local class = B.by.classes[picked(panel.try_class) or ""] or B.classes[1]
	local gear = {}
	for _, id in ids_of(panel.try_gear) do
		if B.by.items[id] then
			table.insert(gear, id)
		end
	end
	out.hero = Trials.hero(B, { class = class and class.id, level = panel.try_level or 10, gear = gear })
	local loot = B.by.loot[picked(panel.roll_table) or ""] or B.loot[1]
	if loot then
		out.loot = Trials.loot(B, {
			table = loot.id,
			level = panel.roll_level or 10,
			luck = panel.roll_luck or 0,
			seed = tonumber(string.match(panel.roll_again or "", "%d+$")) or 0,
			times = 400,
		})
		out.loot.bare = #out.loot.one == 0
	end
	return out
end

function run(input)
	local args = input.arguments or {}
	local book = Begin.open()
	local B = book and Rules.read(book:given())
	if args.for_window then
		return for_window(B)
	end
	if not B then
		error("This game has no book yet. Set the game up first.", 0)
	end
	if util.given(args.table) then
		local out = Trials.loot(B, args)
		out.says = out.words
		return out
	end
	local class, level = util.given(args.class), args.level
	local tough, fierce = nil, nil
	if util.given(args.object) then
		local object = game.object(args.object)
		if not object then
			error(`This game has no object called "{args.object}".`, 0)
		end
		local hero = Heroes.of(B, object)
		if not hero or not hero.levels then
			error(`{object.name} has no levels yet: give_hero gives it them.`, 0)
		end
		class = class or util.given(hero.class)
		level = level or hero.level
		tough, fierce = hero.tough, hero.fierce
	end
	if class and not B.by.classes[class] then
		error(`The book has no class called {class}.`, 0)
	end
	local out = Trials.hero(B, { class = class, level = level, skills = args.skills, stats = args.stats, gear = args.gear, tough = tough, fierce = fierce })
	out.says = `{out.name}: {out.words} {out.learnt}{if out.points ~= "" then " " .. out.points else ""}`
	return out
end
