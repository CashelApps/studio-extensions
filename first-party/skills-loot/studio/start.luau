-- Sets a game up to be a role-playing game: its book, the looks abilities
-- share, an object for every item, the hero with everything it needs, its
-- controls and its screens. It makes only what is missing, so it is safe to
-- run again, and it is one change to undo.
local Board = require("./board")
local Begin = require("./begin")
local Change = require("./change")
local Heroes = require("./heroes")
local Things = require("./things")
local Rules = require("game/rules")
local Write = require("./screens/write")
local game = require("./game")
local util = require("./util")

-- The look that suits each starting book.
local SUITS = { fantasy = "dark_fantasy", sci_fi = "sci_fi", cosy = "storybook", empty = "clean" }

local function hero_of(wanted)
	if util.given(wanted) then
		local object = game.object(wanted)
		if not object then
			error(`This game has no object called "{wanted}".`, 0)
		end
		return object
	end
	return game.players()[1]
end

function run(input)
	local args = input.arguments or {}
	local handed = input.handed or {}
	local hero = hero_of(args.hero or handed.object)
	local ids = Begin.parts()
	local book, things, new = Begin.book(args.book or "fantasy")
	local B = Rules.read(book:given())

	local edits = {}
	for _, edit in book:edits() do
		table.insert(edits, edit)
	end
	Begin.shared(edits, B, ids)
	local made = if args.items == false then {} else Begin.things(edits, B, things)
	local slots = math.clamp(args.slots or 4, 1, 8)
	local controls = { "rpg", "use", "eat", "wear", "drop" }
	for slot = 1, slots do
		table.insert(controls, `skill_{slot}`)
	end
	Begin.controls(edits, controls)
	local gave = {}
	if hero then
		local clips = Heroes.clips(hero)
		gave = Things.hero(edits, B, hero, {
			class = util.given(args.class),
			level = args.level,
			slots = args.slots,
			saves = if hero.player then args.saves else nil,
			first = {
				slots = slots,
				saves = if hero.player then true else nil,
				clips = if #clips > 0 then table.concat(clips, ", ") else nil,
			},
		})
	end
	local wrote, left, fonts, wants = {}, {}, {}, nil
	if hero and hero.player and args.screens ~= false then
		local how = Write.last() or {}
		local look = util.given(args.look)
		how.look = (if look ~= "suits" then look else nil) or how.look or SUITS[args.book or "fantasy"]
		wrote, left = Write.edits(edits, B, hero, how)
		fonts, wants = Write.fonts(how)
	end
	if #edits > 0 then
		studio.apply_game_edits({ edits = edits, reason = "Skills and Loot sets the game up" })
		Board.again(B)
	end

	local says = {}
	table.insert(says, if new
		then `Began the game's book with {util.count(#B.stats, "stat")}, {util.count(#B.classes, "class", "classes")}, {util.count(#B.abilities, "ability", "abilities")} and {util.count(#B.items, "item")}.`
		else "The game already has its book, so it is as it was.")
	if #made > 0 then
		table.insert(says, `Made {util.count(#made, "object")} for its items and effects.`)
	end
	if hero then
		table.insert(says, if #gave > 0 then `{hero.name} now has {util.listed(gave)}.` else `{hero.name} already had everything it needs.`)
	else
		table.insert(says, "The game has no player yet: give one everything with give_hero once it has.")
	end
	if #wrote > 0 then
		table.insert(says, "Added the HUD and the hero, skills and chest screens; add_screens gives them another look.")
	end
	if table.find(wrote, "rpg_class") and #B.classes > 1 then
		table.insert(says, `The player picks one of {#B.classes} classes when the game begins; \`class\` picks it for them.`)
	end
	table.insert(says, Change.left(left))
	if wants then
		table.insert(says, wants)
	end
	return { says = table.concat(says, " "), made = made, hero = if hero then hero.id else nil, new_book = new, fonts = fonts }
end
