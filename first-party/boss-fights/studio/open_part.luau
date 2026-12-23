-- Shows another part of the encounter book in the window. What was changed
-- there and not saved is saved first, so nothing is lost by looking around;
-- `fresh` drops it instead.
local Book = require("./book")
local Game = require("./game")
local Window = require("./window")

function run(input)
	local args = input.arguments or {}
	local found = Game.book()
	local raw, state = Book.copy(found.raw), Game.window()
	local kept = {}
	if args.fresh ~= true then
		kept = Window.keep(raw, found.book, state)
	end
	local sel = {}
	for _, key in ipairs({ "fight", "fighter", "attack", "phase" }) do
		sel[key] = Game.given(type(args[key]) == "number" and tostring(args[key]) or args[key])
	end
	if sel.fighter and sel.fighter ~= state.fighter then
		sel.attack, sel.phase = sel.attack or "", sel.phase or "1"
	end
	Window.apply({
		raw = raw, reason = "Boss Fights: save " .. Game.list(kept), sel = sel, fresh = true,
	})
	return {
		says = args.fresh == true and "Put back what the book says." or #kept > 0 and "Saved " .. Game.list(kept) .. "." or "",
		page = Game.given(args.page),
	}
end
