-- Stands one weapon near the player's start with its parts and finish on:
-- the page's picture of what is being made, and a showpiece when it is kept.
-- What a person moves or turns on it becomes where that slot's part goes.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local standing = require("../standing")
local util = require("../util")

-- The build to show: the page's own, with its fields as they are now.
local function wanted(kit, arguments)
	local shows = arguments.shows or "weapon"
	local book, wrong
	if shows == "finish" and util.given(arguments, "f_main") then
		-- The colours in the fields, before they are saved.
		local id = forms.chosen(arguments.f_id) or "shown_finish"
		local finish, at = common.find(kit, "finishes", id)
		finish = forms.read_finish(finish or { id = id, number = common.next_number(kit, "finishes"), name = "This finish" }, arguments)
		kit = util.copy(kit)
		if at then
			kit.finishes[at] = finish
		else
			table.insert(kit.finishes, finish)
		end
		book, wrong = common.book(kit)
		if book then
			local weapon = book.weapon[forms.chosen(arguments.f_on) or ""] or book.weapons[1]
			local build = Rules.start(book, weapon.id)
			build.finish = id
			return book, build
		end
	end
	if not book then
		book, wrong = common.book(kit)
	end
	if not book then
		error(`{wrong.what} {wrong.fix} Nothing changed.`, 0)
	end
	if shows == "build" then
		return book, (forms.read_build(book, arguments))
	end
	if shows == "part" then
		local part = book.part[forms.chosen(arguments.p_id) or ""]
		if part then
			local weapon = book.weapon[forms.chosen(arguments.p_try) or ""]
			if not weapon or not Rules.made_for(weapon, part) then
				weapon = nil
				for _, one in book.weapons do
					if not weapon and Rules.made_for(one, part) and util.has(Rules.every_slot(book, one), part.slot) then
						weapon = one
					end
				end
			end
			if not weapon then
				error(`{part.name} goes on no weapon yet. Nothing changed.`, 0)
			end
			local start = Rules.start(book, weapon.id)
			local with = Rules.fit(book, start, part.id)
			return book, with or start
		end
	end
	local weapon = book.weapon[forms.chosen(arguments.w_id) or forms.chosen(arguments.b_weapon) or ""] or book.weapons[1]
	return book, Rules.start(book, weapon.id)
end

function run(input)
	local arguments = input.arguments or {}
	if common.flat() then
		error("This is a flat game, so its weapons are drawn by its own pictures and there is nothing to stand up. Nothing changed.", 0)
	end
	local kit = common.need()
	if #kit.weapons == 0 then
		error("The kit has no weapon to show yet. Nothing changed.", 0)
	end
	local book, build = wanted(kit, arguments)
	local pointer = arguments.pointer
	local more, moved = {}, {}
	if type(pointer) == "table" and type(pointer.moved) == "table" and #pointer.moved > 0 then
		local after = util.copy(kit)
		moved = standing.moved(after, book, build, pointer.moved)
		if #moved > 0 then
			-- Drawn from the kit with the new places in it, on the same build.
			local opened = common.book(after)
			if opened then
				local finish = book.finish[build.finish or ""]
				if finish and not opened.finish[finish.id] then
					opened.finish[finish.id] = finish
				end
				kit, book = after, opened
			end
		end
	end
	local edits, why, says = standing.show(book, build)
	if not edits then
		error(`{why}. Nothing changed.`, 0)
	end
	common.join(more, says or {})
	local name = book.weapon[build.weapon].name
	if #moved > 0 then
		common.join(more, common.save(kit, { edits = edits, reason = `Move {name}'s {string.lower(util.join(moved))}` }))
		return common.tell(arguments, "fitting", common.say(`What goes in {name}'s {string.lower(util.join(moved))} slot sits there now, and {name} is on a stand near where the player starts.`, more))
	end
	common.apply(edits, `Stand up {name}`)
	return common.tell(arguments, "fitting", common.say(`{name} is on a stand near where the player starts.`, more))
end
