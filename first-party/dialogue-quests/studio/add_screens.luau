-- Add screens: the talk box, the quest tracker with its markers and
-- banners, and the journal, in a look to start from. The look is one
-- block of `--dq-` variables in the game's own style sheet, so the game's
-- theme or the assistant restyles them all there; pressing again changes
-- the look or the parts and leaves the rest of the game's screens as they
-- are.

local build = require("./cashel/build")
local game = require("./game")
local place = require("./cashel/place")
local screens = require("./screens")
local util = require("./util")

local function yes(value: any): boolean
	return if type(value) == "boolean" then value else true
end

function run(input)
	local arguments = input.arguments or {}
	local name = util.given(arguments, "screens_look") or screens.look_of(game) or screens.look_for(game)
	if not screens.LOOKS[name] then
		error("Pick a look: " .. table.concat(screens.NAMES, ", ") .. ".", 0)
	end
	local parts = {
		talk = yes(arguments.screens_talk),
		tracker = yes(arguments.screens_tracker),
		markers = yes(arguments.screens_markers),
		journal = yes(arguments.screens_journal),
	}
	local words = {}
	for _, part in {
		{ "talk", "the talk box and its choices" },
		{ "tracker", "the quest tracker" },
		{ "markers", "the markers over people and places" },
		{ "journal", "the journal" },
	} do
		if parts[part[1]] then
			table.insert(words, part[2])
		end
	end
	if #words == 0 then
		error("Pick at least one: the talk box, the quest tracker, the markers or the journal.", 0)
	end

	local list, by, old = build.quests(game)
	local edits, replaced, opens = screens.edits(game, name, parts, list, place.new(game, by, old), old)
	local look = string.gsub(name, "_", "-")
	local says
	if #edits == 0 then
		-- Pressed again with the same look and parts: nothing to change.
		says = "The game already has these screens in the " .. look .. " look."
	else
		studio.apply_game_edits({ edits = edits, reason = "Add the talk and quest screens" })
		says = string.format(
			"%s %s, in the %s look.%s Their colours, corners and fonts are the --dq- variables in the game's theme, which restyle them all at once.",
			if replaced then "Changed" else "Added",
			util.join(words),
			look,
			if opens then " " .. opens else ""
		)
	end
	local wanted, any = screens.fonts_wanted(game, name)
	if #wanted > 0 then
		-- A Studio can bring a look's fonts itself into a game that has none,
		-- and says so in its own answer: this has to be right either way.
		says ..= " This look is drawn for "
			.. util.join(wanted)
			.. (if any
				then ", which the game hasn't got yet: add "
				else ". If the words don't show, or show in a plain font, add ")
			.. (if #wanted == 1 then "it" else "them")
			.. " from the font library, in the Screens tab or with add_game_font."
	end
	util.show({ screens_said = says })
	return { says = says, look = name }
end
