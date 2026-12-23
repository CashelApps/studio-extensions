-- The whole encounter book for an assistant, in the shape write_fights takes
-- it, with what is in the scene and what the checks found.
local Bar = require("./bar")
local Book = require("./book")
local Findings = require("./findings")
local Game = require("./game")
local Rules = require("../game/rules")
local Window = require("./window")

local MOST_FINDINGS = 20
local MOST_NAMES = 8

function run(input)
	local args = input.arguments or {}
	local look, found = Game.look(), Game.book()
	local book = found.book
	local one_fight, one_fighter = Game.given(args.fight), Game.given(args.fighter)
	if one_fight then
		Window.fight(book, one_fight)
	end
	if one_fighter then
		Window.fighter(book, one_fighter)
	end
	local stands = {}
	for _, one in ipairs(Game.placed(Game.FIGHTER)) do
		local fight = one.settings.fight or ""
		if not one.template then
			stands[fight] = stands[fight] or {}
			local list = stands[fight]
			list[#list + 1] = { object = one.id, fighter = one.settings.sheet or "" }
		end
	end

	local fights, wanted, names = {}, {}, {}
	for _, id in ipairs(book.fight_ids) do
		if not one_fight or id == one_fight then
			local fight = Window.lean("g", Book.copy(found.raw.fights[id]))
			fight.id = id
			local arena = Game.arena(id)
			fight.arena = arena and arena.id or ""
			fight.stands = stands[id] or {}
			fights[#fights + 1] = fight
			names[#names + 1] = book.fights[id].name
			local there = {}
			for _, one in ipairs(fight.stands) do
				there[#there + 1] = one.fighter
			end
			for who in pairs(Book.who(book, book.fights[id].waves, there)) do
				wanted[who] = true
			end
		end
	end
	local fighters, told, called = {}, {}, {}
	for _, id in ipairs(book.fighter_ids) do
		if one_fighter and id == one_fighter or not one_fighter and (not one_fight or wanted[id]) then
			local sheet = Window.sheet(Book.copy(found.raw.fighters[id]))
			sheet.id = id
			fighters[#fighters + 1] = sheet
			called[#called + 1] = book.fighters[id].name
			for _, attack in ipairs(book.fighters[id].attacks) do
				told[#told + 1] = book.fighters[id].name .. ", " .. attack.name .. ": " .. Rules.describe(attack)
			end
		end
	end

	local list = {}
	for _, one in ipairs(Findings.list(look, found, {})) do
		local mine = (not one_fight or one.fight == one_fight or wanted[one.fighter]) and (not one_fighter or one.fighter == one_fighter)
		if mine and #list < MOST_FINDINGS then
			list[#list + 1] = { id = one.id, level = one.level, about = one.title, what = one.what, fix = one.fix, fixable = one.fixable }
		end
	end
	local player, theirs = Window.player(look, {})
	local bar, place = Bar.of(Game.hud())
	local says
	if #book.fight_ids == 0 and #book.fighter_ids == 0 then
		says = "The game has no fights yet. make_fight makes a whole one from a ready-made start; write_fights writes one of your own."
	else
		-- Names while they fit in a line, or how many there are.
		local function count(list_, one, many)
			return `{#list_} {#list_ == 1 and one or many}` .. ((#list_ == 0 or #list_ > MOST_NAMES) and "" or ` ({Game.list(list_)})`)
		end
		says = count(names, "fight", "fights") .. " and " .. count(called, "fighter", "fighters") .. ". "
			.. (#list == 0 and "The checks found nothing wrong." or `The checks found {#list} {#list == 1 and "thing" or "things"}, the worst first: {list[1].what} {list[1].fix}`)
	end
	return {
		says = says, fights = fights, fighters = fighters, attacks_told = told, findings = list,
		player = { speed = player.speed, health = player.health, speed_known = theirs.speed ~= nil, players = #look.players },
		parts_ready = Game.ready(look), boss_bar = bar and { look = bar, place = place or "top" } or nil,
	}
end
