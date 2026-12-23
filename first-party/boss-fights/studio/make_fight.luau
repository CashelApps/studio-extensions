-- Makes a whole fight from a ready-made one: its fighters and their attacks
-- in the book, set for this game's player, bodies for them in the scene, an
-- arena round them and the boss bar on the HUD. One change, one Undo.
local Bar = require("./bar")
local Figures = require("./figures")
local Game = require("./game")
local Places = require("./places")
local Recipes = require("./recipes")
local Window = require("./window")

-- Where the nth of `many` stands round the middle.
local function spot(look, x, y, z, n, many, apart)
	local off = (n - (many + 1) / 2) * apart
	return x + off, y, z
end

-- What the New fight page's fields say, by this tool's own words.
local WORDS = { "recipe", "name", "difficulty", "size", "arena", "round", "walls", "colour", "bar", "bar_look", "look" }

function run(input)
	local args = Window.tried(input.arguments or {}, "n_", WORDS)
	local handed = input.handed or {}
	local recipe = Game.given(args.recipe) or "guardian"
	local plan = Recipes.FIGHTS[recipe]
	if not plan then
		error("There is no " .. recipe .. " to start from. Pick one of " .. Game.list(Recipes.ORDER, "or") .. ".", 0)
	end
	local look = Game.look()
	if not look.scene then
		error("The game has no scene yet: make one first.", 0)
	end
	if args.trial == true and not Game.ready(look) then
		error(Game.NO_PARTS, 0)
	end
	Game.take_parts(look)

	-- What the person changed in the window and hadn't saved goes with it.
	local raw, was, kept = Window.drafted(input)
	local player, theirs = Window.player(look)
	local size = math.max(0.4, math.min(2.5, tonumber(args.size) or 1))
	local people, waves, fight = Recipes.fit(recipe, player, args.difficulty, size)
	local name = Game.given(args.name) or plan.name
	local with_arena, with_bar = args.arena ~= false, args.bar ~= false

	-- Ids nobody has yet, in the book and in the scene.
	local ids, taken = {}, {}
	for i, one in ipairs(people) do
		ids[i] = Game.free_word(raw.fighters, i == 1 and Game.given(args.name) and Game.word(name, one.id) or one.id)
		raw.fighters[ids[i]] = one.raw
	end
	local leads = {}
	for i, one in ipairs(people) do
		leads[i] = one.raw.role == "boss" or one.raw.role == "elite"
		for _, phase in ipairs(one.raw.phases or {}) do
			for j, other in ipairs(people) do
				if phase.call == other.id then
					phase.call = ids[j]
				end
			end
		end
	end
	if Game.given(args.name) and not plan.group then
		people[1].raw.name = name
	end
	local fight_id = Game.free_word(raw.fights, Game.word(name, recipe))
	fight.name = name

	-- Where it is fought.
	local wide = (plan.wide or 24) * size
	local half, deep = wide / 2, look.world == "side" and 10 * size or wide
	local colour = Game.given(args.colour)
	colour = colour and string.sub(colour, 1, 7)
	local given = { object = Game.given(args.object) or Game.given(handed.object), x = args.x, y = args.y, z = args.z }
	local picked = type(args.pointer) == "table" and type(args.pointer.picked) == "table" and args.pointer.picked
	local last = picked and picked[#picked]
	if type(last) == "table" and type(last.point) == "table" then
		given = { x = last.point[1] or last.point.x, y = last.point[2] or last.point.y, z = last.point[3] or last.point.z }
	end
	local x, y, z = Places.find(look, given, with_arena and half + 5 or 12 * size)

	local edits = {}
	Game.templates(edits, look, Game.given(args.look))
	local gave = Game.players_ready(edits, look, with_bar)

	-- Who stands there from the start, and who comes: leaders alone are seen
	-- waiting in the arena, and everybody else comes in as a copy.
	local standing = {}
	local only = #waves == 1
	for _, call in ipairs(waves[#waves]) do
		only = only and leads[call[1]]
	end
	if not with_arena or only then
		for _, call in ipairs(waves[#waves]) do
			for _ = 1, call[2] do
				standing[#standing + 1] = call[1]
			end
		end
	else
		fight.waves = {}
		for i, wave in ipairs(waves) do
			fight.waves[i] = {}
			for j, call in ipairs(wave) do
				fight.waves[i][j] = { fighter = ids[call[1]], count = call[2] }
			end
		end
	end
	local stands = {}
	for _, i in ipairs(standing) do
		stands[i] = true
	end
	local n = 0
	for i, one in ipairs(people) do
		if not stands[i] or fight.waves then
			n += 1
			-- Who only comes in waits beside the arena, unseen.
			local ax = x + half + 6 + (n - 1) * 3
			local id = Game.new_id(string.gsub(ids[i], "_", "-") .. "-copy", taken)
			one.raw.object = id
			Figures.make(edits, look, {
				id = id, name = one.raw.name, body = one.body, size = size, x = ax, y = y, z = z, template = true,
				sheet = ids[i], health = one.raw.health, stands = i == 1 and plan.stands or nil,
			})
		end
	end
	local widest = 0
	for _, i in ipairs(standing) do
		local shape = Figures.BODIES[people[i].body]
		widest = math.max(widest, (look.three_d and shape.size * 1.6 or shape.flat[1]) * size)
	end
	for at, i in ipairs(standing) do
		local one = people[i]
		local px, py, pz = spot(look, x, y, z, at, #standing, widest + 1.6)
		Figures.make(edits, look, {
			id = Game.new_id(string.gsub(ids[i], "_", "-"), taken), name = one.raw.name, body = one.body, size = size,
			x = px, y = py, z = pz, sheet = ids[i], fight = fight_id, health = one.raw.health,
			stands = i == 1 and plan.stands or nil,
		})
	end
	if with_arena then
		Places.arena(edits, look, {
			id = Game.new_id(string.gsub(fight_id, "_", "-") .. "-arena", taken), name = name .. ": arena", fight = fight_id,
			x = x, y = y, z = z, wide = wide, deep = deep, round = args.round ~= false, walls = args.walls ~= false, colour = colour,
		})
	end

	for i, one in ipairs(people) do
		raw.fighters[ids[i]] = Window.sheet(one.raw)
	end
	raw.fights[fight_id] = Window.lean("g", fight)
	-- The Arena page goes on with the arena made here.
	local show = { n_name = "", n_made = fight_id }
	if with_arena then
		show.r_wide, show.r_deep, show.r_round, show.r_walls = wide, deep, args.round ~= false, args.walls ~= false
		show.r_colour, show.r_starts, show.r_again = string.upper(colour or Places.COLOUR), "enter", false
	end
	local _, book = Window.apply({
		raw = raw, edits = edits, reason = "Boss Fights: make " .. name, show = show,
		sel = { fight = fight_id, fighter = ids[1], attack = "", phase = "1" },
		bar_look = with_bar and (Game.given(args.bar_look) or Bar.of(Game.hud()) or "plain") or nil,
		bar_place = with_bar and Game.given(args.bar_place) or nil,
	})
	local lead = book.fighters[ids[1]]
	local said = { `Made {name}: {#lead.attacks} attacks` .. (#lead.phases > 1 and ` in {#lead.phases} phases` or "") .. "." }
	if fight.waves then
		said[#said + 1] = `It comes in {#fight.waves} waves.`
	end
	if with_arena then
		said[#said + 1] = args.walls ~= false and "The arena shuts as a player walks in and opens when the fight is won."
			or "The fight starts as a player walks into its arena."
	end
	if gave > 0 then
		said[#said + 1] = "The player had no health, so they were given 100."
	end
	if with_bar and args.trial ~= true and not Game.lettered() then
		said[#said + 1] = Game.NO_FONT
	end
	if #look.players == 0 then
		said[#said + 1] = "The game has no player yet: it needs one to fight."
	elseif not theirs.speed and args.trial ~= true then
		said[#said + 1] = "Its warnings are timed for a player who walks 5 metres a second: tell the Check page how fast yours is."
	end
	return { says = Window.saved(kept) .. table.concat(said, " "), fight = fight_id, fighter = ids[1], page = args.trial ~= true and "fights" or nil }
end
