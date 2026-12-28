-- What does it cost? Draws the game as it starts with and without the
-- panel's look, changing nothing, and says what the look costs a frame.
local looks = require("studio/looks")

-- The most characters of the measurement shown under the panel.
local MOST_SAID = 600
-- The most edits one measure tries (the Studio's own cap).
local MOST_MEASURED = 256

function run(input)
	local values = looks.settle(input.arguments or {})
	local read = looks.read_game()
	if read.space ~= "3d" then
		error("Toon Looks styles 3D games, and this one is 2D.", 0)
	end
	local edits = looks.put_on(read, values)
	if #edits == 0 then
		local said = "The game already wears this look, so it costs nothing more."
		looks.show(values, said)
		return said
	end
	if #edits > MOST_MEASURED then
		local said = string.format(
			"This look changes %d things in the game, more than the %d one measure can try. Put it on and measure the game as it is instead.",
			#edits,
			MOST_MEASURED
		)
		looks.show(values, said)
		return said
	end
	-- On a game that already wears a look, the measure compares the new
	-- look with the one it wears now, not with the plain game.
	local against = if looks.wears(read)
		then "Against the toon look the game wears now, as the game starts: "
		else "With and without this look, as the game starts: "
	local measured = studio.measure_game_frames({
		measure_only_edits = edits,
		with_and_without = true,
	})
	local words = measured.text or ""
	local cut = utf8.offset(words, MOST_SAID + 1)
	if cut and cut <= #words then
		words = string.sub(words, 1, cut - 1) .. "…"
	end
	local said = against .. words
	looks.show(values, said)
	return said
end
