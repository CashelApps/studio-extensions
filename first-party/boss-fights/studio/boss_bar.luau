-- Puts the boss bar on the HUD, gives it another look or place, or takes it
-- off.
local Bar = require("./bar")
local Book = require("./book")
local Game = require("./game")
local Window = require("./window")

function run(input)
	local args = input.arguments or {}
	local look = Game.look()
	local source = Game.hud()
	local has, was = Bar.of(source)
	if args.remove == true then
		local without = Bar.out(source)
		if not without then
			error("The HUD has no boss bar.", 0)
		end
		studio.apply_game_edits({ edits = { { edit = "replace_screen", screen = "hud", source = without } }, reason = "Boss Fights: take the boss bar off" })
		return { says = "Took the boss bar off the HUD." }
	end
	Game.take_parts(look)
	local found = Game.book()
	local style, place = Game.given(args.look) or has or "plain", Game.given(args.place) or was or "top"
	local edits = {}
	Game.players_ready(edits, look, true)
	local changed = Window.apply({
		raw = Book.copy(found.raw), edits = edits, reason = "Boss Fights: " .. (has and "restyle" or "add") .. " the boss bar",
		bar_look = style, bar_place = place,
	})
	local leads = false
	for _, id in ipairs(found.book.fighter_ids) do
		local role = found.book.fighters[id].role
		leads = leads or role == "boss" or role == "elite"
	end
	return {
		says = (changed and (has and "The boss bar is " or "Added a boss bar, ") or "The boss bar is already ") .. `{string.gsub(style, "_", "-")}, at the {place}.`
			.. (leads and "" or " It shows bosses and elites, and the book has none yet.")
			.. (Game.lettered() and "" or " " .. Game.NO_FONT),
		look = style, place = place,
	}
end
