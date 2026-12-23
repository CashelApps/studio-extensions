-- The list-parkour tool: who does parkour and how, what each move is worth
-- in metres for one of them, and every zipline, rail and grapple point.
-- With `show` it also traces those moves for the popup's drawings. It only
-- reads the game.
local kit = require("./shared")
local Pictures = require("./pictures")
local Moves = kit.Moves

local STYLE_NAMES = { arcade = "Arcade", realistic = "Realistic", cartoon = "Cartoon" }
-- The switches a drawing turns on for its own moves alone.
local SWITCHES = { flow = true }
for _, move in kit.MOVES do
	SWITCHES[move] = true
end

local function metres(n)
	return `{kit.figure(n, if n < 10 then 2 else 1)} m`
end

-- What a character can do with its own numbers, in words a maker plans
-- levels by.
local function reaches(has, t)
	local r = Moves.reaches(t)
	local out = {}
	local function say(name, words)
		table.insert(out, { name = name, words = words })
	end
	say("Running jump", `clears a {metres(r.jump_over)} gap and gets {metres(r.jump_up)} up`)
	if has("slide") then
		say("Slide", `jumping out of one clears {metres(r.slide_jump_over)}`)
	end
	if has("vault") then
		say("Vault", `over things up to {metres(r.vault_up)} high and {metres(r.vault_over)} deep, and up onto deeper ones`)
	end
	if r.edge_up > r.jump_up then
		say("Getting up a wall", `the top of one {metres(r.edge_up)} high`)
	end
	if has("wall_run") then
		say("Wall run", `{metres(r.wall_along)} along one wall, then a {metres(r.wall_jump_over)} jump off it`)
	end
	if has("zipline") then
		say("Zipline", `takes hold {metres(r.zipline)} from its hands`)
	end
	if has("grapple") then
		say("Grapple", `{metres(r.grapple)} of rope that {if t.grapple_way == "swing" then "swings it" else "pulls it in"}`)
	end
	if has("rail") then
		say("Rail", `never faster than {kit.figure(t.rail_top, 1)} m/s`)
	end
	if has("roll") then
		say("Landing roll", `from a fall of {metres(t.roll_drop)}`)
	end
	if has("dash") then
		say("Dash", `{metres(t.dash_speed * t.dash_time)}, every {kit.figure(t.dash_rest, 2)} s`)
	end
	return out
end

function run(input)
	local args = input.arguments or {}
	if kit.given(args.pick) then
		local one = kit.object(args.pick)
		if not one then
			error(`The game has no object {args.pick}.`, 0)
		end
		kit.show({ who = one.id })
		return { ready = true, says = `The window shows {one.name} now.` }
	end
	-- What the window's parts show, said with nothing in it until a character
	-- has the moves.
	local out = {
		ready = false,
		flat = kit.flat(),
		people = {},
		lines = {},
		points = {},
		who = "",
		who_name = "",
		match = false,
		style = "",
		style_name = "",
		walks = false,
		short = false,
		tall = "",
		run = "",
		reaches = {},
	}
	if out.flat then
		out.says = "Parkour moves are for 3D games: this one is flat."
		return out
	end

	-- Who has it.
	local wanted = kit.given(args.object) or kit.given(args.who)
	local shown
	for _, runner in kit.carriers(kit.RUNNER, 40) do
		local has, off, on = kit.reader(runner.settings), {}, 0
		for _, move in kit.MOVES do
			if has(move) then
				on += 1
			else
				table.insert(off, string.lower(kit.MOVE_NAMES[move]))
			end
		end
		local style = kit.given(runner.settings.style) or "arcade"
		table.insert(out.people, {
			id = runner.id,
			name = runner.name,
			style = STYLE_NAMES[style] or style,
			says = `{STYLE_NAMES[style] or style} style, {on} of {#kit.MOVES} moves on`
				.. (if #off > 0 then `. Off: {kit.join(off)}` else ""),
		})
		if not shown or runner.id == wanted then
			shown = runner
		end
	end

	-- Every line and grapple point.
	for _, line in kit.carriers(kit.LINE, 100) do
		local kind = kit.given(line.settings.kind) or "zipline"
		local speed = tonumber(line.settings.speed) or 0
		table.insert(out.lines, {
			id = line.id,
			name = line.name,
			kind = if kind == "rail" then "Rail" else "Zipline",
			says = (if speed > 0 then `{kit.figure(speed, 1)} m/s` else "Rider's own speed")
				.. (if line.settings.one_way == true then ", one way" else ", both ways"),
		})
	end
	for _, hook in kit.carriers(kit.HOOK, 100) do
		table.insert(out.points, { id = hook.id, name = hook.name })
	end
	out.several = #out.people > 1
	out.has_lines, out.has_points = #out.lines > 0, #out.points > 0

	if not shown then
		out.says = "No character has parkour yet. give_parkour gives one the moves."
		return out
	end
	local object = kit.object(shown.id, kit.BODY)
	local walker
	for _, one in kit.carriers(kit.WALK) do
		if one.id == shown.id then
			walker = one
		end
	end
	if not object then
		out.says = `{shown.name} isn't in a scene.`
		return out
	end
	local me = kit.me(object, walker, shown.scene)
	local read = kit.reader(shown.settings)
	local style = kit.given(shown.settings.style) or "arcade"
	out.ready = true
	out.who, out.who_name = shown.id, shown.name
	-- Whether the popup's own choice is the one shown here.
	out.match = kit.given(args.who) == shown.id
	out.style, out.style_name = style, STYLE_NAMES[style] or style
	out.walks = walker ~= nil
	out.on = {}
	for _, move in kit.MOVES do
		out.on[move] = read(move) == true
	end
	out.keys = kit.keys(shown.settings, walker, kit.inputs())
	out.short = kit.short_of_work(shown.scene) ~= nil
	out.round = kit.round(shown.scene)
	out.keyless = (out.on.grapple and not out.keys.grapple) or (out.on.dash and not out.keys.dash) or false
	out.tall, out.run = metres(me.tall), `{kit.figure(me.run, 1)} m/s`
	out.reaches = reaches(function(move)
		return out.on[move]
	end, Moves.tuned(read, me))

	-- The drawings the page asks for, each of its own move alone.
	local function tuned(only)
		return Moves.tuned(function(key)
			if SWITCHES[key] then
				return only[key] == true
			end
			return read(key)
		end, me)
	end
	for _, name in args.show or {} do
		local draw = Pictures[name]
		if type(draw) == "function" and name ~= "said" then
			out[name] = draw(tuned, me)
		end
	end

	local words = {}
	for _, one in out.reaches do
		table.insert(words, `{one.name}: {one.words}`)
	end
	out.says = `{shown.name} ({shown.id}), {kit.figure(me.tall, 2)} m tall and running at {out.run}, does parkour in the {style} style. `
		.. table.concat(words, "; ")
		.. `. The game has {#out.lines} ziplines and rails and {#out.points} grapple points.`
	if not walker then
		out.says ..= " It has no Character movement, so it can't move yet: give_parkour adds one."
	end
	if out.short then
		out.says ..= " This world's steps are short, so its moves could be cut off in an online game: give_parkour gives them more of each step."
	end
	if out.round then
		out.says ..= ` {out.round}`
	end
	return out
end
