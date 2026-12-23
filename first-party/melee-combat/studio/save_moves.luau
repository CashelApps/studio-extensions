-- The save-moves tool: gives a fighter a move set, from the combo editor,
-- from words or from a style. One change, which one Undo takes back.
local Common = require("./common")
local Moves = require("./moves")
local Core = Common.Core

-- The most the fighter's "moves" setting holds.
local MOST = 8000

function run(input)
	local args, handed = input.arguments or {}, input.handed or {}
	local text, style = Common.given(args.moves), Common.given(args.style)
	local id = Common.given(args.fighter) or Common.given(args.object) or Common.given(handed.object)
	local graph
	if text == nil and style == nil then
		graph = Moves.find(studio.read_panel({ part = Common.EDITOR }), args.graph or handed.graph)
		if graph == nil then
			error("The combo editor is empty. Open a fighter's moves or a style in it first, or give the moves in words.", 0)
		end
		local notes
		local written, _, marks = Moves.text(graph)
		text, notes = written, marks
		for _, note in ipairs(notes) do
			if note.tone ~= "yellow" then
				error("The drawing isn't finished. " .. note.words, 0)
			end
		end
		-- A drawing opened from a fighter goes back to it.
		if id == nil and Common.exists(graph.id) then
			id = graph.id
		end
	end
	id = id or Common.pick(input, Common.BAR)
	if id == nil then
		error("The game has no fighter to give these moves to. Make one first with make_fighter.", 0)
	end
	local f = Common.fighter(id)

	local set
	if text then
		local problems
		set, problems = Core.read(text)
		for _, problem in ipairs(problems) do
			if problem.tone ~= "yellow" then
				error("These moves don't read yet. " .. problem.words, 0)
			end
		end
		-- Written the same way every time, so a style nobody changed is kept
		-- as the style.
		text = Core.write(set)
		for _, key in ipairs(Core.STYLE_ORDER) do
			if Core.write(Core.set_for(key, "")) == text then
				style, text = key, ""
				break
			end
		end
		if #text > MOST then
			text = Core.write(set, ";")
			if #text > MOST then
				error("These moves are " .. #text .. " letters long and a fighter holds " .. MOST .. ". Take a few moves out.", 0)
			end
		end
	else
		if Core.STYLES[style] == nil then
			error("There is no style called " .. style .. ". Pick " .. Common.list_of(Core.STYLE_ORDER, "or") .. ".", 0)
		end
		set, text = Core.set_for(style, ""), ""
	end
	style = style or f.style
	local what = if text == "" then "the " .. string.lower(Core.STYLES[style].label) .. " style" else #set.order .. " moves of its own"
	if (f.settings.style or Core.STYLE_ORDER[1]) == style and (f.settings.moves or "") == text then
		local says = f.name .. " already has these moves."
		Common.show(Common.BAR, Common.said({ fighter = id }, "checked", "info", says))
		return { object = id, says = says }
	end
	studio.apply_game_edits({
		edits = { Common.configure(id, f.at, { style = { text = style }, moves = { text = text } }) },
		reason = "Give " .. f.name .. " new moves",
	})
	local says = f.name .. " fights with " .. what .. " now."
	Common.show(Common.BAR, Common.said({ fighter = id }, "checked", "success", says, "One Undo takes it back."))
	return { object = id, says = says }
end
