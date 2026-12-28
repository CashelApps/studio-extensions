-- Standing up what a page has open: the weapon, part, finish or build it names
-- on the stand near the player's start, and the target it is shot at beside it
-- when the page tries how it shoots.

local Rules = require("game/rules")
local common = require("./common")
local forms = require("./forms")
local standing = require("./standing")
local target = require("./target")
local trying = require("./trying")
local util = require("./util")

local showing = {}

-- The build to show: the page's own, with its fields as they are now.
local function wanted(kit, arguments)
	local shows = arguments.shows or "weapon"
	local book, wrong
	if shows == "finish" and (util.given(arguments, "f_main") or forms.chosen(arguments.f_id)) then
		local id = forms.chosen(arguments.f_id) or "shown_finish"
		local finish, at = common.find(kit, "finishes", id)
		if util.given(arguments, "f_main") then
			-- The colours in the fields, before they are saved.
			finish = forms.read_finish(finish or { id = id, number = common.next_number(kit, "finishes"), name = "This finish" }, arguments)
			kit = util.copy(kit)
			if at then
				kit.finishes[at] = finish
			else
				table.insert(kit.finishes, finish)
			end
		else
			finish = common.need_entry(kit, "finishes", id)
		end
		book, wrong = common.book(kit)
		if book then
			local weapon = book.weapon[forms.chosen(arguments.f_on) or ""] or book.weapons[1]
			local build = Rules.start(book, weapon.id)
			build.finish = finish.id
			return book, build
		end
	end
	if not book then
		book, wrong = common.book(kit)
	end
	if not book then
		error(`{wrong.what} {wrong.fix}`, 0)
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
				error(`{part.name} goes on no weapon yet.`, 0)
			end
			local start = Rules.start(book, weapon.id)
			local with = Rules.fit(book, start, part.id)
			return book, with or start
		end
	end
	local weapon = book.weapon[forms.chosen(arguments.w_id) or forms.chosen(arguments.b_weapon) or ""] or book.weapons[1]
	-- With the parts and the finish the page has on it, saved or not.
	local fields = table.clone(arguments)
	fields.w_id = weapon.id
	local now = trying.weapon(kit, fields)
	if now then
		return now.book, now.build
	end
	return book, Rules.start(book, weapon.id)
end

-- How what the page has open shoots now, for the target: its numbers with the
-- fields as they are, and those they are held up to when they shoot apart.
local function shooting(kit, book, arguments)
	local shows = arguments.shows or "weapon"
	local now, why, far
	if shows == "build" then
		now, far = trying.build(book, arguments), arguments.b_far
	elseif shows == "part" then
		now, why = trying.part(kit, book, arguments)
		far = arguments.p_far
	else
		now, why = trying.weapon(kit, if forms.chosen(arguments.w_id) then arguments else { w_id = book.weapons[1].id })
		far = arguments.w_far
	end
	if not now then
		return nil, why
	end
	local apart = now.before ~= nil and not util.same(now.before, now.stats)
	return { stats = now.stats, before = if apart then now.before else nil, far = target.far(far) }
end

--- Stands up what `arguments` asks for, saving where a person moved a part on
--- it, and says so. With `fires` the target it is shot at stands beside it.
--- In a `trial` it is only on a page, and the game is as it was.
function showing.run(arguments, fires: boolean?, trial: boolean?)
	local kit = common.need()
	if #kit.weapons == 0 then
		error("The kit has no weapon to show yet.", 0)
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
	local shot, unread
	if fires then
		shot, unread = shooting(kit, book, arguments)
	end
	local edits, why, says, landed, look = standing.show(book, build, shot)
	if not edits then
		error(`{why}.`, 0)
	end
	-- A page says where they landed itself, under its picture.
	if landed and arguments.take_parts ~= false then
		table.insert(more, landed)
	elseif unread then
		table.insert(more, `It has no target yet. {unread}`)
	end
	common.join(more, says or {})
	local name = book.weapon[build.weapon].name
	local answer
	if #moved > 0 then
		common.join(more, common.save(kit, { edits = edits, reason = `Move {name}'s {string.lower(util.join(moved))}` }))
		answer = common.tell(arguments, common.say(`What goes in {name}'s {string.lower(util.join(moved))} slot sits there now, and {name} is on a stand near where the player starts.`, more))
	else
		common.apply(edits, `Stand up {name}`)
		-- Tried out on a page, nothing has gone in the game yet.
		local first = `{name} is on a stand near where the player starts.`
		if trial then
			first = if fires then `Press Play to fire {name} at the target.` else `{name} in these colours.`
		end
		answer = common.tell(arguments, common.say(first, more))
	end
	-- A page's live view looks from here, in a Studio that can be told.
	answer.look = look
	return answer
end

return showing
