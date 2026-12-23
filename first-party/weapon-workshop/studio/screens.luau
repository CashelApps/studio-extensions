-- The bench's screen and the HUD's block in the open game: adding them,
-- making them again, and telling the players' objects where the game keeps
-- levels and money.

local bench_screen = require("./bench_screen")
local common = require("./common")
local game = require("./game")
local lettering = require("./lettering")
local sizes = require("./sizes")

local screens = {}

-- Which look goes with a style of shapes.
local LOOK = { field = "field", sci_fi = "sci_fi", toy = "toy", low_poly = "field", pixel = "pixel", storybook = "storybook" }

--- The look that goes with shapes of `style`.
function screens.look_for(style: string): string
	return LOOK[style] or "field"
end

--- The letters a screen made with `options` is set in, got before anything
--- else is drawn, as a screen can't do without them. Goes in `screens.add`.
function screens.letters(options)
	options = table.clone(options)
	local edits = {}
	return { says = lettering.ready(options, edits), font = options.font, edits = edits }
end

--- Writes the screen of `kit` with `options` (as `bench_screen.make` takes
--- them) into the game with the letters it is set in, and its block into the
--- HUD. `more` are edits made with it, and `letters` what `screens.letters`
--- gave for the same options, when it was asked before. Gives what else to say
--- and whether anything in the game changed.
function screens.add(kit, options, more, letters): ({ string }, boolean)
	local book, wrong = common.book(kit)
	if not book then
		error(`{wrong.what} {wrong.fix}`, 0)
	end
	options = table.clone(options)
	options.flat = common.flat()
	for _, part in kit.parts do
		options.scope = options.scope or (part.look ~= nil and part.look.overlay == true)
	end
	letters = letters or screens.letters(options)
	options.font = letters.font
	local edits = common.join(common.join({}, more or {}), letters.edits)
	if not options.flat then
		options.measure = sizes.after(edits)
	end
	local ok, made = pcall(bench_screen.make, book, options)
	if not ok then
		error(tostring(made) .. "", 0)
	end
	if made.html ~= game.text(`screens/{bench_screen.ID}.html`) then
		table.insert(edits, { edit = "replace_screen", screen = bench_screen.ID, source = made.html })
	end
	if made.script ~= game.text(`screens/{bench_screen.ID}.js`) then
		table.insert(edits, { edit = "replace_screen_script", screen = bench_screen.ID, source = made.script })
	end
	local before = game.hud()
	local hud = bench_screen.with_block(before, bench_screen.hud(options))
	if hud ~= before then
		table.insert(edits, { edit = "replace_screen", screen = "hud", source = hud })
	end
	if #edits > 0 then
		common.apply(edits, "Add the weapon workshop's screen")
	end
	if letters.says then
		table.insert(made.says, 1, letters.says)
	end
	return made.says, #edits > 0
end

--- The HUD without the workshop's block and the bench's screen gone, as edits.
function screens.remove()
	local edits = {}
	if bench_screen.find(game) then
		-- A screen can't go while its script is still there.
		if #game.paths(`screens/{bench_screen.ID}.js`) > 0 then
			table.insert(edits, { edit = "remove_screen_script", screen = bench_screen.ID })
		end
		table.insert(edits, { edit = "remove_screen", screen = bench_screen.ID })
	end
	local hud = game.hud()
	if hud then
		local bare = bench_screen.without_block(hud)
		if bare ~= hud then
			table.insert(edits, { edit = "replace_screen", screen = "hud", source = bare })
		end
	end
	return edits
end

return screens
