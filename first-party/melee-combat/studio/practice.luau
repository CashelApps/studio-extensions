-- The practice tool: two stand-ins who show something of a fight. `show`
-- says what: the strings of a move set or a Weapon, or a few of their moves,
-- one kind of blow, both sides of a bout, or the fight bars on the player's
-- own screen. The popup tries it out on a copy of the game, which is the only
-- place the bars play. Run by itself it adds the pair to the game. So it only
-- reads and answers edits.
local Armoury = require("./armoury")
local Bars = require("./bars")
local Bouts = require("./bouts")
local Common = require("./common")
local Frames = require("./frames")
local Moves = require("./moves")
local Core = Common.Core

-- How a stage looks at the pair: from the side, so neither hides the other,
-- and a little from above. It goes along with both of them and backs away
-- when they part.
local YAW, PITCH = 90, -8
-- Where the pair stands, in metres or tiles.
local AHEAD, ASIDE = 2.4, 2.5
-- What tells one side from the other: a tint on the body, and a stronger
-- colour for its blade and its swings, which show on clothes of any colour.
local BLUE, ORANGE = "#bcd6ffff", "#ffc7a6ff"
local BLUE_SWING, ORANGE_SWING = "#3f8cffff", "#ff7a1aff"
-- How many throws each side of a bout knows, to fit in a routine.
local TURNS = 6

local function feel_of(name)
	name = Common.given(name) or "balanced"
	if Common.FEELS[name] == nil then
		error("There is no feel called " .. name .. ". Pick " .. Common.list_of(Common.FEEL_ORDER, "or") .. ".", 0)
	end
	return name
end

-- Has `id`, which is `node` or a copy of it, fight by a routine. What `as`
-- leaves out stays as it is on the fighter. `as.weapon` is a Weapon's id, or
-- false to put down the one a copy was made holding.
local function fights(edits, outline, node, id, as)
	Common.give(edits, node, id, "health", "health", { most = if as.feel then { int = 100 } else nil, when_out = { text = "stay" } })
	local settings = if as.feel then Common.feel_settings(as.feel) else {}
	if as.style then
		settings.style, settings.power = { text = as.style }, { number = 1 }
	end
	if as.moves then
		-- The combo editor writes one move to a line, and a setting is one line.
		settings.moves = { text = (string.gsub(as.moves, "%s*\n%s*", " ")) }
	end
	settings.plays = { text = string.sub(as.plays, 1, 400) }
	-- Nobody plays either of them, so each has to be told whom to fight. With
	-- one name to go by, neither turns on whoever is watching. A game with an
	-- older fighter in it only knows how to fight everyone.
	if Common.knows("only") then
		settings.only = { object = as.only }
	else
		settings.hits = { text = "everyone" }
	end
	local at, had = Common.behaviour(node, Common.FIGHTER)
	if as.weapon then
		settings.weapon = { data = as.weapon }
	elseif as.weapon == false and had and had.weapon then
		edits[#edits + 1] = Armoury.let_go(id, at)
	end
	Common.give(edits, node, id, Common.FIGHT_ID, Common.FIGHTER, settings)
	Common.give_facing(edits, outline, node, id)
	local felt = if as.feel then Common.feel_looks(as.feel) else {}
	felt.shake = 0
	Common.give_looks(edits, outline, node, id, felt, as.swing)
end

-- WHAT IT SHOWS --------------------------------------------------------

-- Each answers who stands there, `one` and `two`: how each fights, whom it
-- is a copy of when that isn't the player, how far apart they start and
-- their colours.
local SHOWS = {}

function SHOWS.moves(args, handed)
	local drill = Common.given(args.drill) or Common.given(args.against) or "stands"
	if Common.DRILLS[drill] == nil then
		error("Pick a drill from the list: " .. Common.list_of(Common.DRILL_ORDER, "or") .. ".", 0)
	end
	-- Until a Weapon is picked, the fighter shows what it has in its hands.
	if args.from == "weapon" and Common.given(args.weapon) == nil then
		args = table.clone(args)
		args.from, args.fighter = "fighter", nil
	end
	local f = Common.meant(args, handed)
	if #f.set.order == 0 then
		error("There are no moves to practise yet.", 0)
	end
	local one = { node = f.node, plays = Common.given(args.plays), moves = if f.own then f.text else "", weapon = f.holds and f.holds.id }
	local names = Moves.named(f.set, args.string)
	if #names > 0 then
		one.moves = Moves.alone(f.set, names)
		one.plays = Frames.throws(Core.set_for(f.style, one.moves), f.rules)
	end
	one.plays = one.plays or Frames.show_off(f.set, f.rules)
	-- A Weapon brings its own moves. To throw others with it, or only some of
	-- its own, they hold one just like it that knows those.
	if f.brings and (#names > 0 or f.drawn) then
		one.weapon = Armoury.knowing(f.holds, one.moves)
	end
	-- A fighter of the game's own is shown as it is set up.
	if f.id == nil then
		one.style, one.feel, one.weapon = f.style, feel_of(args.feel), one.weapon or false
	end
	local two = { style = f.style, moves = if f.own then f.text else "", feel = one.feel or "balanced", plays = Common.DRILLS[drill].plays, colour = BLUE, weapon = false }
	return one, two, f.name .. (if #names > 0 then ", only " .. table.concat(names, ", ") else "")
		.. ", played against a partner that " .. string.lower(Common.DRILLS[drill].label) .. ". It does: " .. one.plays .. "."
end

function SHOWS.blow(args)
	local blow = Common.given(args.blow) or Core.SHAPE_ORDER[1]
	if Core.SHAPES[blow] == nil then
		error("There is no blow called " .. blow .. ". Pick " .. Common.list_of(Core.SHAPE_ORDER, "or") .. ".", 0)
	end
	-- Held as a style that uses it holds it.
	local style = Moves.used_by(blow)[1] or Core.STYLE_ORDER[1]
	local moves = "start: light " .. blow .. "; " .. blow .. ": " .. blow
	local set = Core.set_for(style, moves)
	return { style = style, moves = moves, feel = "balanced", plays = Frames.throws(set, Core.rules()), weapon = false },
		{ style = style, moves = "", feel = "balanced", plays = Common.DRILLS.stands.plays, colour = BLUE, weapon = false },
		"One " .. blow .. " over and over. " .. Core.SHAPES[blow].about
end

function SHOWS.bout(args)
	local feels = { feel_of(args.one_feel), feel_of(args.two_feel) }
	local a = Bouts.side(Common.given(args.one) or "sword", feels[1], nil, args.one_weapon)
	local b = Bouts.side(Common.given(args.two) or "fists", feels[2], nil, args.two_weapon)
	local first, second = Bouts.routines(a, b, math.floor(tonumber(args.bout_nth) or 1), TURNS)
	return { style = a.style, moves = "", feel = feels[1], plays = first .. ", rise 3", apart = 2.6, colour = BLUE, swing = BLUE_SWING, weapon = a.weapon or false },
		{ style = b.style, moves = "", feel = feels[2], plays = second .. ", rise 3", colour = ORANGE, swing = ORANGE_SWING, weapon = b.weapon or false },
		a.name .. " in blue against " .. b.name .. " in orange."
end

-- The player's own fight, with the bars on screen: a routine plays them,
-- and somebody stands in front of them who fights back.
local function on_screen(args, outline, node)
	local at, own = Common.behaviour(node, Common.FIGHTER)
	local f = Common.set_up(own or {})
	local style, moves, feel
	if at == nil then
		style, moves, feel = f.style, "", "balanced"
	end
	local edits = {}
	-- The camera in a 3D game is often behind the player, who would hide a
	-- rival straight ahead, so the rival stands to one side there.
	local place = if outline.deep then Common.beside(outline, node, 1.7, 1.9) else Common.beside(outline, node, 3)
	local rival, more = Common.double(node, "Rival", place, ORANGE, true)
	table.move(more, 1, #more, #edits + 1, edits)
	fights(edits, outline, node, node.id, { only = rival, style = style, moves = moves, feel = feel, plays = Frames.show_off(f.set, f.rules) })
	fights(edits, outline, node, rival, { only = node.id, style = f.style, moves = if f.own then f.text else "", feel = "balanced", plays = Common.DRILLS.fights.plays, swing = ORANGE_SWING })
	local bars = Bars.wanted(args)
	edits[#edits + 1] = Bars.edit(bars)
	studio.apply_game_edits({ edits = edits, reason = "Show the bars in a fight" })
	return { objects = { node.id, rival }, says = "The player and a rival fight by themselves, with " .. Common.list_of(bars.shows) .. " on screen." }
end

function run(input)
	local args = input.arguments or {}
	local show = Common.given(args.show) or "moves"
	if show ~= "bars" and SHOWS[show] == nil then
		error("It can show moves, blow, bout or bars, not " .. show .. ".", 0)
	end
	local outline = Common.outline()
	if outline.player == nil then
		error("The game has no player yet, so there is nobody to stand in for.", 0)
	end
	if not outline.taken then
		error("Press Make the fighter first. It brings the fighter into your game, and then this plays.", 0)
	end
	local player = Common.object(outline.player)
	if show == "bars" then
		-- A routine plays the person's own fighter here, which no game wants kept.
		if not (input.handed or {}).trying then
			error("The bars play on a copy of the game, on the popup's Bars on screen page. To put them in the game, use add_bars.", 0)
		end
		return on_screen(args, outline, player)
	end
	local one, two, says = SHOWS[show](args, input.handed)
	-- Both stand ahead of whoever it is about and to one side, out of its way.
	local of = one.node or player
	local first, edits = Common.double(of, "Practice fighter", Common.beside(outline, of, AHEAD, ASIDE), one.colour)
	local second, more = Common.double(
		player, "Practice partner", Common.beside(outline, of, AHEAD + (one.apart or 2), ASIDE), two.colour, true,
		if of.id == player.id then first else nil)
	table.move(more, 1, #more, #edits + 1, edits)
	one.only, two.only = second, first
	fights(edits, outline, of, first, one)
	fights(edits, outline, player, second, two)
	studio.apply_game_edits({ edits = edits, reason = "Add a pair to practise with" })
	return {
		objects = { first, second },
		look = { follow = { first, second }, yaw = YAW, pitch = PITCH },
		plays = one.plays,
		says = says,
	}
end
