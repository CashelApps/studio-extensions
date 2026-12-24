-- Shows another part of the encounter book in the window. What was changed
-- there and not saved is saved first, so nothing is lost by looking around;
-- `fresh` drops it instead. It also picks the ready-made fight or trap that
-- the pages which make one start from.
local Book = require("./book")
local Game = require("./game")
local Traps = require("./traps")
local Window = require("./window")

function run(input)
	local args = input.arguments or {}
	-- Picks for the pages that make something: nothing of the book changes.
	local show = {}
	if Game.given(args.recipe) then
		show.n_recipe, show.n_made = args.recipe, ""
	end
	if Traps.KINDS[Game.given(args.trap) or ""] then
		show = Traps.window(Traps.read(Traps.KINDS[args.trap]), { id = "", name = "", from = args.trap, facing = Traps.faces(Game.look(), Traps.KINDS[args.trap].shape or "circle") })
	elseif Game.given(args.object) then
		for _, one in ipairs(Traps.placed()) do
			if one.id == args.object then
				show = Traps.window(Traps.read(one.settings), { id = one.id, name = one.name, from = "", facing = Traps.facing(Game.look(), one) })
			end
		end
	end
	if next(show) then
		Game.show(show)
		return { says = "", page = Game.given(args.page) }
	end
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
