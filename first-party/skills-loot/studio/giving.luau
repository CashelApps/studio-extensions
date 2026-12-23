-- Makes the game's characters heroes and foes of the book and gives them
-- its loot. The tools and the window's own buttons do it the same way.
local Begin = require("./begin")
local Heroes = require("./heroes")
local Rules = require("game/rules")
local Things = require("./things")
local Write = require("./screens/write")
local game = require("./game")
local util = require("./util")

local Giving = {}

local WHEN = { beaten = "when it is beaten", opened = "when it is opened", touched = "when it is touched", asked = "when a script asks for it" }

-- What a foe has beside a hero of its class and level, in percent, unless
-- it is said: a hero beats one in a few blows, and three are trouble.
Giving.FOE = { tough = 40, fierce = 35 }

--- Adds the edits that give a character levels, a class, abilities, health,
--- bars and a pack, whatever of them it lacks, and a player its controls.
--- One that has them has only the settings in `args` changed. Answers what it
--- gave, and the moves its model has.
function Giving.make(edits, B, object, args)
	Begin.shared(edits, B, Begin.parts())
	-- The moves of its model, so an ability never asks for one it lacks.
	local clips = if type(args.clips) == "table" then args.clips else Heroes.clips(object)
	local words = table.concat(clips, ", ")
	while #words > 1000 and #clips > 0 do
		table.remove(clips)
		words = table.concat(clips, ", ")
	end
	local foe = not object.player
	-- A foe of a class made for heroes has a share of one's health and
	-- damage, so a hero can beat several. A class only foes have is as its
	-- own numbers say.
	local class = B.by.classes[util.given(args.class) or ""]
	local lesser = foe and class ~= nil and class.playable
	local gave = Things.hero(edits, B, object, {
		class = util.given(args.class),
		level = args.level,
		varies = args.varies,
		tough = args.tough,
		fierce = args.fierce,
		saves = if object.player then args.saves else nil,
		slots = args.slots,
		aims = args.aims,
		by_itself = args.by_itself,
		sees = args.sees,
		every = args.every,
		clips = if args.clips and words ~= "" then words else nil,
		first = {
			saves = if object.player then true else nil,
			clips = if words ~= "" then words else nil,
			tough = if lesser then Giving.FOE.tough else nil,
			fierce = if lesser then Giving.FOE.fierce else nil,
		},
		pack = if args.pack == nil then (if foe then false else nil) else args.pack,
		abilities = args.abilities,
		health = args.health,
	})
	if object.player then
		local controls = { "rpg", "use", "eat", "wear", "drop" }
		for slot = 1, math.clamp(args.slots or 4, 1, 8) do
			table.insert(controls, `skill_{slot}`)
		end
		Begin.controls(edits, controls)
	end
	return gave, clips
end

--- Makes a character a hero or a foe of the book, as one change. Answers
--- what it did.
function Giving.hero(book, id: string?, args)
	local object = if id then game.object(id) else game.players()[1]
	if not object then
		error(if id then `This game has no object called "{id}".` else "Say which object is to be the hero.", 0)
	end
	local B = Rules.read(book:given())
	local class = util.given(args.class)
	if class and not B.by.classes[class] then
		error(`The book has no class called {class}.`, 0)
	end
	local foe = not object.player
	local edits = {}
	local gave, clips = Giving.make(edits, B, object, args)
	local last = if foe then nil else Write.last()
	if last then
		Write.edits(edits, B, object, last)
	end
	if #edits > 0 then
		studio.apply_game_edits({ edits = edits, reason = `Skills and Loot gives {object.name} levels and abilities` })
	end
	local entry = class and B.by.classes[class]
	local what = if entry then ` {entry.name}` elseif foe then " character of the book" else " hero"
	local _, levels = game.behaviour_of(object, Things.LEVELS)
	local level = levels and levels.settings.level or 1
	local says = {
		if #edits == 0
			then `{object.name} already is a level {level}{what}, so nothing changed.`
			else `{object.name} is a level {level}{what} now{if #gave > 0 then `, with {util.listed(gave)}` else ""}.`,
	}
	local tough = levels and levels.settings.tough or 100
	local fierce = levels and levels.settings.fierce or 100
	if #edits > 0 and (tough ~= 100 or fierce ~= 100) and not Rules.peaceful(B) then
		table.insert(says, `It has {tough}% of the health and {fierce}% of the damage of a hero like it.`)
	end
	if entry and #entry.abilities == 0 and foe then
		table.insert(says, `A {entry.name} knows no ability from the start, so it has none to use until its class is given one.`)
	end
	return { says = table.concat(says, " "), object = object.id, gave = gave, clips = clips }
end

--- Gives an object a loot table and its experience, for when it is beaten,
--- opened or touched.
function Giving.loot(book, id: string?, args)
	if not id then
		error("Say which object is to give the loot.", 0)
	end
	local object = game.object(id)
	if not object then
		error(`This game has no object called "{id}".`, 0)
	end
	local B = Rules.read(book:given())
	local had, treasure = game.behaviour_of(object, Things.TREASURE)
	local wanted = util.given(args.table) or (treasure and util.given(treasure.settings.table))
	local loot = B.by.loot[wanted or ""]
	if not loot then
		local names = {}
		for _, one in B.loot do
			table.insert(names, one.id)
		end
		local has = if #names > 0 then ` The book has {util.listed(names)}.` else " The book has none yet."
		error((if wanted then `The book has no loot table called {wanted}.` else "Say which loot table it gives from.") .. has, 0)
	end
	-- What has health is beaten, and what hasn't is opened.
	local when = args.when or (treasure and treasure.settings.when) or (if game.behaviour_of(object, "health") then "beaten" else "opened")
	local settings = { table = loot.id, when = when }
	for _, key in { "into", "level", "scatter", "shares", "key", "clip" } do
		if args[key] ~= nil then
			settings[key] = args[key]
		end
	end
	local key = if util.given(args.key) then game.object(args.key) else nil
	if util.given(args.key) and not B.by.items[args.key] and not (key and game.behaviour_of(key, "item")) then
		error(`Nothing called {args.key} is an item, so it can't be the key.`, 0)
	end
	local locked = nil
	if util.given(args.key) then
		local item = B.by.items[args.key] or key
		locked = `one {if item then item.name else args.key}`
	end
	-- A lid that lifts, for a model that has one.
	local clips = Heroes.clips(object)
	if util.given(args.clip) and not table.find(clips, args.clip) then
		error(`{object.name} has no animation called {args.clip}{if #clips > 0 then `: it has {util.listed(clips)}` else ""}.`, 0)
	elseif args.clip == nil and not had and when ~= "beaten" then
		for _, clip in clips do
			if string.lower(clip) == "open" then
				settings.clip = clip
			end
		end
	end
	-- What the engine opens for a character's hand opens itself.
	if object.use_as and not had then
		settings.by_hand = false
	end
	local edits = {}
	Begin.shared(edits, B, Begin.parts())
	local gave = {}
	if when == "beaten" and not game.behaviour_of(object, "health") then
		Things.give_behaviour(edits, object.id, "health", "health", { most = 100 })
		table.insert(gave, "health, so it can be beaten")
	end
	if args.into == "own_pack" and not game.behaviour_of(object, "pack") then
		Things.give_behaviour(edits, object.id, "pack", "pack", { slots = 12, picks_up = "never" })
		table.insert(gave, "a pack for the chest screen")
	end
	local new = {}
	for key, value in settings do
		if not had or treasure.settings[key] ~= value then
			new[key] = value
		end
	end
	if had and next(new) ~= nil then
		table.insert(edits, { edit = "configure_behaviour", object = object.id, behaviour = had, settings = new })
	elseif not had then
		local name, n = "treasure", 2
		while object.behaviours[name] do
			name = `treasure_{n}`
			n += 1
		end
		Things.give_behaviour(edits, object.id, name, Things.TREASURE, settings)
	end
	if #edits > 0 then
		studio.apply_game_edits({ edits = edits, reason = `Skills and Loot gives {object.name} its loot` })
	end
	return {
		says = `{object.name} {if #edits > 0 then "gives" else "already gives"} from {loot.name} {WHEN[when]}{if locked then ` with {locked}` else ""}{if #gave > 0 then `, and has {util.listed(gave)}` else ""}.`,
		object = object.id,
		table = loot.id,
	}
end

return Giving
