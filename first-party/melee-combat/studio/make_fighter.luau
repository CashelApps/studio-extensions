-- The make-fighter tool: turns an object into a melee fighter in one press,
-- or makes a partner or a rival beside the player. It finds the buttons,
-- gives it health when it has none, sets how hard it hits by what it
-- fights, and draws and poses its blows. One change, which one Undo takes
-- back.
local Common = require("./common")
local Buttons = require("./buttons")
local Core = Common.Core

local given = Common.given

local WHO = { auto = true, player = true, partner = true, rival = true }
local COLOURS = { partner = "#9fc6ffff", rival = "#ff9a86ff" }
local GLOW = "fight-glow"

-- What makes up its own mind already, so a routine would only get in its way.
local MINDS = { "enem", "%f[%a]ai%f[%A]", "chase", "patrol", "brain", "bot", "hunt", "guard", "flock", "herd" }
local function has_mind(node)
	for _, behaviour in pairs(node.behaviours) do
		for _, word in ipairs(MINDS) do
			if behaviour.type ~= Common.FIGHTER and string.find(behaviour.type or "", word) then
				return true
			end
		end
	end
	return false
end

local function health_of(id)
	local ok, node = pcall(Common.object, id)
	if ok then
		local at, settings = Common.behaviour(node, "health")
		return at and (tonumber(settings.most) or 3)
	end
	return nil
end

-- The health of what it will fight: a player's for everyone else, and the
-- middle one of the first few others for a player.
local function rivals_health(outline, id, played)
	if not played then
		return outline.player and health_of(outline.player)
	end
	local found = {}
	for _, other in ipairs(Common.carrying("health")) do
		if other.player == 0 and other.id ~= id and #found < 5 then
			found[#found + 1] = health_of(other.id)
		end
	end
	table.sort(found)
	return found[(#found + 1) // 2]
end

-- Moves are written for something with 100 health. A game that counts in a
-- few hearts needs blows that each take about one.
local function power_for(most)
	if most == nil then
		return 1
	elseif most < 20 then
		return math.max(0.01, math.floor(most / 30 * 100 + 0.5) / 100)
	end
	return math.floor(most + 0.5) / 100
end

-- A bright box kept out of sight, which streaks and bursts are drawn with.
local function glow_edits(outline)
	return {
		{
			edit = "set_material",
			material = GLOW,
			definition = { name = "Fight glow", type = "basic", colour = "#ffffffff", emissive = "#ffffffff", emissive_nits = 40 },
		},
		{ edit = "create_object", object = GLOW, name = "Fight glow", parent = { scene = outline.scene } },
		Common.set(GLOW, "template", { bool = true }),
		Common.set(GLOW, "body", { text = "none" }),
		Common.set(GLOW, "shape", { text = "box" }),
		Common.set(GLOW, "material", { material = GLOW }),
	}
end

function run(input)
	local args, handed = input.arguments or {}, input.handed or {}
	local who = given(args.who) or "auto"
	if not WHO[who] then
		error('Say who it is: "player", "partner" or "rival", or leave it out.', 0)
	end
	local style = given(args.style)
	if style and Core.STYLES[style] == nil then
		error("There is no style called " .. style .. ". Pick " .. Common.list_of(Core.STYLE_ORDER, "or") .. ".", 0)
	end
	local feel = given(args.feel)
	if feel and Common.FEELS[feel] == nil then
		error("There is no feel called " .. feel .. ". Pick " .. Common.list_of(Common.FEEL_ORDER, "or") .. ".", 0)
	end
	local drill = given(args.drill)
	if drill and Common.DRILLS[drill] == nil then
		error("There is no routine called " .. drill .. ". Pick " .. Common.list_of(Common.DRILL_ORDER, "or") .. ".", 0)
	end
	local moves = given(args.moves)
	if moves then
		local _, problems = Core.read(moves)
		if problems[1] and problems[1].tone ~= "yellow" then
			error("These moves don't read yet. " .. problems[1].words, 0)
		end
	end

	local outline = Common.outline()
	if not outline.scene then
		error("The game has no scene yet: make one first.", 0)
	end

	-- WHOM: the object named or pressed on, the player, or somebody new.
	local id = given(args.object) or given(handed.object)
	if id == nil and (who == "auto" or who == "player") then
		id = outline.player
		if id == nil then
			error("The game has no player yet. Make one first, or name an object to turn into a fighter.", 0)
		end
	end
	local edits, node, made
	if id then
		node, edits = Common.object(id), {}
	else
		if outline.player == nil then
			error("The game has no player to fight yet. Make one first, or name an object to turn into a " .. who .. ".", 0)
		end
		node = Common.object(outline.player)
		local name = given(args.name) or if who == "partner" then "Sparring partner" else "Rival"
		id, edits = Common.double(node, name, if who == "partner" then 3 else 5, COLOURS[who])
		made = name
	end
	local played = not made and (tonumber(node.player) or 0) > 0
	if who == "player" and not played then
		error(id .. " has no player. Give it to a player first, or make it a partner or a rival.", 0)
	end
	Common.take_parts(outline)
	local function add(edit)
		edits[#edits + 1] = edit
	end
	local says = {}
	local name = made or node.name or id

	-- WHAT IT HAS ALREADY.
	local at, had = Common.behaviour(node, Common.FIGHTER)
	local fresh = at == nil
	local swung
	for weapon, behaviour in pairs(node.behaviours) do
		if behaviour.type == "weapon" and (behaviour.settings or {}).kind == "melee" then
			swung = (behaviour.settings or {}).fire or "fire"
			if not made then
				add({ edit = "detach_behaviour", object = id, behaviour = weapon })
				says[#says + 1] = "It no longer has the engine's melee weapon, which these moves take the place of."
			end
		end
	end

	-- HEALTH.
	local rival = rivals_health(outline, id, played)
	local when_out = if played or who == "partner" then "stay" else "remove"
	local health = Common.behaviour(node, "health")
	if health == nil then
		add(Common.attach(id, "health", "health"))
		local most = if rival and rival < 20 then math.max(5, math.floor(rival)) else 100
		add(Common.configure(id, "health", { most = { int = most }, when_out = { text = when_out } }))
		says[#says + 1] = "It had no health, so it has " .. most .. " now."
	elseif made then
		add(Common.configure(id, health, { when_out = { text = when_out } }))
	end

	-- HOW IT FIGHTS.
	local settings = {}
	if fresh or style or moves then
		settings.style = { text = style or (had and had.style) or Core.STYLE_ORDER[1] }
		settings.moves = { text = moves or "" }
	end
	if fresh or feel then
		local values = Common.FEELS[feel or "balanced"]
		for key, value in pairs(values) do
			if key ~= "label" and key ~= "about" and key ~= "shake" then
				settings[key] = if type(value) == "string" then { text = value } else { number = value }
			end
		end
	end
	local power = tonumber(args.power)
	if power and power > 0 or fresh then
		settings.power = { number = if power and power > 0 then power else power_for(rival) }
	end
	local pressed
	if played then
		settings.plays = { text = "" }
		local inputs = outline.head.inputs or {}
		local chosen, more
		chosen, more, pressed = Buttons.plan(inputs, had or {}, swung)
		-- The third-person camera has a lock-on of its own, which the
		-- fighter follows: the button goes there.
		local camera = outline.deep and Common.carrying("camera.third_person")[1]
		if camera then
			local seen = Common.object(camera.id)
			local lens, values = Common.behaviour(seen, "camera.third_person")
			if given(values.lock_on) then
				pressed.lock = (inputs[values.lock_on] or {}).bindings
				for i, edit in ipairs(more) do
					if edit.action == chosen.lock then
						table.remove(more, i)
						break
					end
				end
			else
				add(Common.configure(camera.id, lens, { lock_on = { text = chosen.lock }, lock_range = { number = 15 } }))
			end
			chosen.lock = ""
		end
		for _, edit in ipairs(more) do
			add(edit)
		end
		for job, action in pairs(chosen) do
			settings[job] = { text = action }
		end
	else
		for _, row in ipairs(Buttons.JOBS) do
			if made and had then
				settings[row.job] = { text = "" }
			end
		end
		if drill or made or fresh and not has_mind(node) then
			settings.plays = { text = Common.DRILLS[drill or if who == "partner" then "stands" else "fights"].plays }
		elseif fresh then
			says[#says + 1] = "It already thinks for itself, so nothing makes it swing yet: have its brain order light, heavy, dodge or guard."
		end
	end
	if fresh then
		at = Common.FIGHT_ID
		add(Common.attach(id, at, Common.FIGHTER))
	end
	add(Common.configure(id, at, settings))

	-- HOW IT LOOKS.
	if not outline.deep and not (node.state and node.state.facing) then
		add({ edit = "attach_state", object = id, component = "facing" })
	end
	local looks = Common.behaviour(node, Common.LOOKS)
	if args.looks ~= false or looks then
		local shown = {}
		if looks == nil then
			looks = Common.LOOKS_ID
			add(Common.attach(id, looks, Common.LOOKS))
			if outline.deep then
				if not Common.exists(GLOW) then
					for _, edit in ipairs(glow_edits(outline)) do
						add(edit)
					end
				end
				shown.glow = { object = GLOW }
			end
			shown.shake = { number = Common.FEELS[feel or "balanced"].shake }
		elseif feel then
			shown.shake = { number = Common.FEELS[feel].shake }
		end
		if next(shown) then
			add(Common.configure(id, looks, shown))
		end
	end

	studio.apply_game_edits({ edits = edits, reason = if made then "Make " .. made else "Make " .. id .. " a melee fighter" })

	-- WHAT TO SAY.
	local called = Core.STYLES[style or (had and had.style) or Core.STYLE_ORDER[1]].label
	local title = if made then "Made " .. made else name .. (if fresh then " can fight now" else " is set up again")
	local first = title .. ", with " .. (if moves then "its own moves" else "the " .. string.lower(called) .. " style") .. "."
	table.insert(says, 1, first)
	local rows = {}
	if pressed then
		local words = {}
		for _, row in ipairs(Buttons.JOBS) do
			local with = Buttons.words(pressed[row.job])
			rows[#rows + 1] = { button = row.label, press = with }
			words[#words + 1] = row.label .. ": " .. with
		end
		says[#says + 1] = table.concat(words, ". ") .. "."
	end
	local line = table.concat(says, " ")
	Common.show("make", {
		made = Common.said("success", title, line),
		made_buttons = rows,
	})
	return { object = id, made = made ~= nil, buttons = rows, says = line }
end
