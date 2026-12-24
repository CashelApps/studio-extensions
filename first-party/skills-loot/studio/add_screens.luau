-- Puts the plugin's screens in the game in one of its looks, or writes them
-- again after the book changed or in another look. Anything outside the
-- plugin's own marks stays, and so does a screen somebody changed by hand.
local Begin = require("./begin")
local Giving = require("./giving")
local Things = require("./things")
local Rules = require("game/rules")
local Looks = require("./screens/looks")
local Write = require("./screens/write")
local game = require("./game")
local util = require("./util")

local CALLED = {
	theme = "the shared style",
	hud = "the HUD",
	rpg_hero = "the hero and bag screen",
	rpg_skills = "the skills screen",
	rpg_chest = "the chest screen",
	rpg_class = "the class screen",
}

local function called(screens: { string }): string
	local words = {}
	for _, screen in screens do
		table.insert(words, CALLED[screen] or screen)
	end
	return util.listed(words)
end

function run(input)
	local args = input.arguments or {}
	local handed = input.handed or {}
	local book = Begin.open()
	if not book then
		error("This game has no book yet. Set the game up first.", 0)
	end
	local id = util.given(args.hero) or handed.object
	local hero = if id then game.object(id) else nil
	if id and not hero then
		error(`This game has no object called "{id}".`, 0)
	end
	for _, object in game.players() do
		if not hero and game.behaviour_of(object, Things.LEVELS) then
			hero = object
		end
	end
	hero = hero or game.players()[1]
	if not hero then
		error("The screens show a player's hero, and this game has no player yet. Make one first, then add the screens.", 0)
	end
	if not hero.player then
		error(`{hero.name} isn't a player's, and these screens show a player's hero.`, 0)
	end

	-- What isn't said stays as it was.
	local how = Write.last() or {}
	how.look = util.given(args.look) or how.look
	if args.own then
		how.own = args.own
	end
	if args.leave_out then
		how.leave = args.leave_out
	end
	how.corner = util.given(args.buttons_at) or how.corner
	how.lift = args.lift or how.lift
	how.redo = args.redo == true

	local B = Rules.read(book:given())
	local edits = {}
	local says = {}
	if game.behaviour_of(hero, Things.LEVELS) then
		Begin.controls(edits, { "rpg", "eat", "wear", "drop" })
	else
		local gave = Giving.make(edits, B, hero, {})
		table.insert(says, `{hero.name} is a hero now, with {util.listed(gave)}.`)
	end
	local wrote, left = Write.edits(edits, B, hero, how)
	if #edits > 0 then
		studio.apply_game_edits({ edits = edits, reason = "Skills and Loot writes its screens" })
		table.insert(says, `Wrote {called(wrote)} in the {Looks.by[how.look or Looks.IDS[1]].name} look.`)
	else
		table.insert(says, "The screens are up to date.")
	end
	if #left > 0 then
		table.insert(says, `Somebody changed {called(left)} by hand, so {if #left == 1 then "it was" else "they were"} left alone. Call this again with redo on to write {if #left == 1 then "it" else "them"} anew.`)
	end
	local fonts, wants = Write.fonts(how)
	if wants then
		table.insert(says, wants)
	end
	return { says = table.concat(says, " "), wrote = wrote, left = left, fonts = fonts }
end
