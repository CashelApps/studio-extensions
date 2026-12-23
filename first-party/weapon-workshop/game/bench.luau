-- A session at the bench: what each press does to a build, and everything
-- the bench's screen shows.
--
-- Like the rules it stands on, this file knows no engine. Hand it the rules
-- and it gives back the bench. A session is a plain table, so a game can
-- keep it between ticks, save it or send it. The game asks `Bench.act` what
-- a press does and `Bench.view` what to show, and draws it its own way.

return function(Rules)
	local Bench = {
		--- How many steps back Undo goes.
		MOST_UNDO = 12,
		--- How many shots of its spray a view gives.
		SPRAY = 10,
		--- What each of a view's facts is called, in order.
		FACTS = { "Hit", "Rounds a minute", "Magazine", "Reload", "Aim", "Time to beat" },
	}

	-- What a card says about its part, a finish or a ready-made build:
	-- `on` it now, `free` to go on, `swaps` others off, `needs` something
	-- first, locked by `level`, `price` or `find`, or `never` for a part
	-- not made for this weapon.

	local function copy(build)
		local out = { weapon = build.weapon, parts = {}, finish = build.finish }
		for slot, part in build.parts or {} do
			out.parts[slot] = part
		end
		return out
	end

	local function same(one, other)
		if one.weapon ~= other.weapon or one.finish ~= other.finish then
			return false
		end
		for slot, part in one.parts do
			if other.parts[slot] ~= part then
				return false
			end
		end
		for slot, part in other.parts do
			if one.parts[slot] ~= part then
				return false
			end
		end
		return true
	end

	local function names(list, book)
		local out = {}
		for _, entry in list do
			local part = book.part[entry.part]
			table.insert(out, part and part.name or entry.part)
		end
		return table.concat(out, ", ")
	end

	-- Whether a weapon comes with a thing, which is then never locked.
	local function its_own(weapon, kind, thing)
		if kind == "finish" then
			return weapon ~= nil and weapon.finish == thing.id
		end
		return weapon ~= nil and weapon.starts ~= nil and weapon.starts[thing.slot] == thing.id
	end

	local function lock_on(weapon, kind, thing, holder)
		if its_own(weapon, kind, thing) then
			return nil
		end
		return Rules.lock(thing, holder)
	end

	-- The first thing on a build its player has no right to, and its lock.
	local function first_lock(book, build, holder)
		local weapon = book.weapon[build.weapon]
		for _, on in Rules.fitted(book, build) do
			local lock = lock_on(weapon, "part", on.part, holder)
			if lock then
				return on.part, lock
			end
		end
		local finish = build.finish and book.finish[build.finish]
		if finish then
			local lock = lock_on(weapon, "finish", finish, holder)
			if lock then
				return finish, lock
			end
		end
		return nil, nil
	end

	-- A ready-made build as it goes on this weapon.
	local function ready_made(book, entry)
		local parts = {}
		for slot, part in entry.parts or {} do
			parts[slot] = part
		end
		local weapon = book.weapon[entry.weapon]
		return (Rules.settle(book, { weapon = entry.weapon, parts = parts, finish = entry.finish or (weapon and weapon.finish) }))
	end

	--- A new session for a build. `slot` is the place in the kit's slots the
	--- screen starts on: the weapon's first.
	function Bench.open(book, build)
		local first = Rules.open_slots(book, build)[1]
		local session = { slot = 0, look = "", at = 0, undo = {}, says = "" }
		for index, slot in book.slots do
			if first and slot.id == first.id then
				session.slot = index
			end
		end
		return session
	end

	-- The build a look (a pointer resting on a card) would give, or nil when
	-- it would change nothing or can't be.
	local function looked_at(book, build, session)
		local thing
		if session.look == "part" then
			thing = book.part_numbered[session.at]
			if thing then
				local made, off = Rules.fit(book, build, thing.id)
				if off then
					return made, off
				end
			end
		elseif session.look == "off" then
			thing = book.slots[session.at]
			if thing then
				return Rules.clear(book, build, thing.id)
			end
		elseif session.look == "finish" then
			thing = book.finish_numbered[session.at]
			if thing then
				local made = copy(build)
				made.finish = thing.id
				return made, {}
			end
		elseif session.look == "build" then
			thing = book.builds[session.at]
			if thing and thing.weapon == build.weapon then
				return ready_made(book, thing), {}
			end
		end
		return nil, nil
	end

	--- What one press does. `act` is a list: a word, then a number or text.
	---
	--- | Press | Does |
	--- |---|---|
	--- | `slot`, n | shows the kit's n-th slot |
	--- | `look`, n / `look_off`, n / `look_finish`, n / `look_build`, n | tries a part, an empty slot, a finish or a ready-made build without putting it on |
	--- | `rest` | stops trying |
	--- | `fit`, n | puts on the part numbered n, or takes it off when it is on |
	--- | `clear`, n | empties the kit's n-th slot |
	--- | `finish`, n | puts on a finish; 0 is the weapon's own |
	--- | `build`, n | puts on the kit's n-th ready-made build |
	--- | `code`, text | puts on a shared code's build |
	--- | `undo`, `reset` | the build before; the weapon as it came |
	--- | `buy`, n / `buy_finish`, n | asks to buy |
	---
	--- Gives the build, the session, and `{ changed, buy }`: `buy` is
	--- `{ kind, id, number, name, price }` for the game to take the money
	--- for, which then calls `Bench.bought`. It never trusts a press: one
	--- that asks for what isn't there or isn't theirs changes nothing.
	function Bench.act(book, build, session, holder, act)
		local word, value = act[1], act[2]
		local out = {
			slot = session.slot, look = session.look, at = session.at,
			undo = session.undo, says = session.says,
		}
		local weapon = book.weapon[build.weapon]
		local number = if type(value) == "number" and value == value and value % 1 == 0 then value else nil

		local function look(kind)
			out.look, out.at = kind, number or 0
			return build, out, { changed = false }
		end
		local function stay(says)
			out.says = says
			return build, out, { changed = false }
		end
		local function become(made, says)
			if same(build, made) then
				return stay(says)
			end
			local undo = {}
			for _, code in session.undo do
				table.insert(undo, code)
			end
			table.insert(undo, Rules.code(book, build))
			while #undo > Bench.MOST_UNDO do
				table.remove(undo, 1)
			end
			out.undo, out.says = undo, says
			out.look, out.at = "", 0
			return made, out, { changed = true }
		end

		if not weapon then
			return stay("Hold a weapon from the kit.")
		elseif word == "slot" then
			if number and book.slots[number] then
				out.slot = number
				out.look, out.at = "", 0
			end
			return build, out, { changed = false }
		elseif word == "look" then
			return look("part")
		elseif word == "look_off" then
			return look("off")
		elseif word == "look_finish" then
			return look("finish")
		elseif word == "look_build" then
			return look("build")
		elseif word == "rest" then
			return look("")
		elseif word == "fit" then
			local part = number and book.part_numbered[number]
			if not part then
				return stay("That part isn't in the kit.")
			end
			if build.parts[part.slot] == part.id then
				local made, off = Rules.clear(book, build, part.slot)
				return become(made, if #off > 0 then `{part.name} off, and {names(off, book)} with it.` else `{part.name} off.`)
			end
			local lock = lock_on(weapon, "part", part, holder)
			if lock then
				return stay(`{part.name}: {lock.text}.`)
			end
			local made, off, why = Rules.fit(book, build, part.id)
			if not off then
				return stay(`{part.name}: {why}.`)
			end
			return become(made, if #off > 0 then `{part.name} on. {names(off, book)} came off.` else `{part.name} on.`)
		elseif word == "clear" then
			local slot = number and book.slots[number]
			if not slot or not build.parts[slot.id] then
				return stay("Nothing is on there.")
			end
			local made, off = Rules.clear(book, build, slot.id)
			return become(made, if #off > 0 then `{slot.name} empty. {names(off, book)} came off too.` else `{slot.name} empty.`)
		elseif word == "finish" then
			local made = copy(build)
			if number == 0 then
				made.finish = weapon.finish
				return become(made, "Its own finish.")
			end
			local finish = number and book.finish_numbered[number]
			if not finish then
				return stay("That finish isn't in the kit.")
			end
			local lock = lock_on(weapon, "finish", finish, holder)
			if lock then
				return stay(`{finish.name}: {lock.text}.`)
			end
			made.finish = finish.id
			return become(made, `{finish.name} on.`)
		elseif word == "build" then
			local entry = number and book.builds[number]
			if not entry or entry.weapon ~= build.weapon then
				return stay("That build isn't for this weapon.")
			end
			local made = ready_made(book, entry)
			local thing, lock = first_lock(book, made, holder)
			if thing then
				return stay(`{entry.name} needs {thing.name}: {lock.text}.`)
			end
			return become(made, `{entry.name} on.`)
		elseif word == "code" then
			if type(value) ~= "string" or #value > 64 then
				return stay("That isn't a code.")
			end
			local made, why, off = Rules.read_code(book, value)
			if not made then
				return stay(why)
			elseif made.weapon ~= build.weapon then
				return stay(`That code is for the {book.weapon[made.weapon].name}.`)
			end
			local kept, taken = Rules.only_owned(book, made, holder)
			for _, entry in off or {} do
				table.insert(taken, entry)
			end
			return become(kept, if #taken > 0 then `Code on, without {names(taken, book)}.` else "Code on.")
		elseif word == "undo" then
			local undo = {}
			for _, code in session.undo do
				table.insert(undo, code)
			end
			local made
			while #undo > 0 and not made do
				made = Rules.read_code(book, table.remove(undo))
				if made and made.weapon ~= build.weapon then
					made = nil
				end
			end
			out.undo = undo
			out.look, out.at = "", 0
			if not made then
				return stay("Nothing to undo.")
			end
			out.says = "Back one step."
			return made, out, { changed = true }
		elseif word == "reset" then
			return become(Rules.start(book, build.weapon), `{weapon.name} as it came.`)
		elseif word == "buy" or word == "buy_finish" then
			local kind = if word == "buy" then "part" else "finish"
			local thing = number and (if kind == "part" then book.part_numbered[number] else book.finish_numbered[number])
			local lock = thing and lock_on(weapon, kind, thing, holder)
			if not thing then
				return stay("That isn't in the kit.")
			elseif not lock then
				return stay(`{thing.name} is yours already.`)
			elseif lock.why ~= "price" then
				return stay(`{thing.name}: {lock.text}.`)
			elseif (holder.money or 0) < lock.price then
				return stay(`{thing.name} costs {Rules.plain(lock.price)}: {Rules.plain(lock.price - (holder.money or 0))} short.`)
			end
			return build, out, {
				changed = false,
				buy = { kind = kind, id = thing.id, number = thing.number, name = thing.name, price = lock.price },
			}
		end
		return build, out, { changed = false }
	end

	--- What a bench session says once the game has taken the money.
	function Bench.bought(session, buy)
		local out = {}
		for key, value in session do
			out[key] = value
		end
		out.says = `{buy.name} is yours.`
		return out
	end

	-- What a lock is called on a card.
	local function state_of(lock)
		return if lock then lock.why else "free"
	end

	--- Everything a bench's screen shows for a build:
	---
	--- - `weapon`, `slot` (its place in the kit's slots), `slots`: each open
	---   slot `{ id, name, at, part, from }`.
	--- - `shown`: the build to draw, with what the pointer rests on put on it.
	--- - `cards`: for each of the kit's parts in the slot shown, in the
	---   kit's order, `{ part, state, why }`; `finishes` and `builds` too,
	---   for all of the kit's.
	--- - `now` and `next`: the ratings of the build and of what is shown.
	--- - `facts`: a few numbers people compare, `{ id, name, now, next, text,
	---   next_text, helps }`.
	--- - `spray`: where the shown build's aim goes, `{ x, y }` in degrees.
	--- - `code`, `says` (what the last press did) and `note` (what the thing
	---   the pointer rests on would do, or why it can't).
	function Bench.view(book, build, session, holder)
		local weapon = book.weapon[build.weapon]
		local out = {
			weapon = weapon, slot = session.slot, slots = {}, cards = {}, finishes = {}, builds = {},
			shown = build, now = {}, next = {}, facts = {}, spray = {}, code = "",
			says = session.says or "", note = "",
		}
		if not weapon then
			return out
		end

		local at_of = {}
		for index, slot in book.slots do
			at_of[slot.id] = index
		end
		for _, open in Rules.open_slots(book, build) do
			table.insert(out.slots, {
				id = open.id, name = open.slot and open.slot.name or open.id, at = at_of[open.id],
				part = book.part[build.parts[open.id]], from = open.from,
			})
		end

		local shown, off = looked_at(book, build, session)
		out.shown = shown or build
		if session.look == "part" then
			local part = book.part_numbered[session.at]
			if part then
				local lock = lock_on(weapon, "part", part, holder)
				if not shown then
					local _, why = Rules.can_fit(book, build, part.id)
					out.note = why or "it can't go on now"
				elseif lock then
					out.note = lock.text
				elseif #off > 0 then
					out.note = `takes off {names(off, book)}`
				end
			end
		elseif session.look == "off" and off and #off > 0 then
			out.note = `takes off {names(off, book)} too`
		elseif session.look == "finish" then
			local finish = book.finish_numbered[session.at]
			local lock = finish and lock_on(weapon, "finish", finish, holder)
			out.note = lock and lock.text or ""
		elseif session.look == "build" and shown then
			local thing, lock = first_lock(book, shown, holder)
			out.note = if thing then `{thing.name}: {lock.text}` else ""
		end

		local showing = book.slots[session.slot]
		for _, part in book.parts do
			if showing and part.slot == showing.id then
				local card = { part = part, state = "free", why = nil }
				if not Rules.made_for(weapon, part) then
					card.state = "never"
				elseif build.parts[part.slot] == part.id then
					card.state = "on"
				else
					local lock = lock_on(weapon, "part", part, holder)
					if lock then
						card.state, card.why = lock.why, lock.text
					else
						local _, comes_off, why = Rules.fit(book, build, part.id)
						if not comes_off then
							card.state, card.why = "needs", why
						elseif #comes_off > 0 then
							card.state, card.why = "swaps", `takes off {names(comes_off, book)}`
						end
					end
				end
				table.insert(out.cards, card)
			end
		end
		for _, finish in book.finishes do
			local lock = lock_on(weapon, "finish", finish, holder)
			table.insert(out.finishes, {
				finish = finish,
				state = if build.finish == finish.id then "on" else state_of(lock),
				why = lock and lock.text,
			})
		end
		for _, entry in book.builds do
			local card = { build = entry, state = "never" }
			if entry.weapon == weapon.id then
				local made = ready_made(book, entry)
				local thing, lock = first_lock(book, made, holder)
				card.state = if same(made, build) then "on" else state_of(lock)
				card.why = thing and `{thing.name}: {lock.text}`
			end
			table.insert(out.builds, card)
		end

		local now = Rules.stats(book, build)
		local next_stats = if shown then Rules.stats(book, shown) else now
		out.stats, out.next_stats = now, next_stats
		out.now = Rules.ratings(book, now)
		out.next = if shown then Rules.ratings(book, next_stats) else out.now

		local function fact(id, from, to, better, say)
			local helps = 0
			if from ~= to and from and to then
				helps = if (to > from) == (better > 0) then 1 else -1
			end
			table.insert(out.facts, {
				id = id, name = Bench.FACTS[#out.facts + 1], now = from, next = to, helps = helps,
				text = if from then say(from) else "-", next_text = if to then say(to) else "-",
			})
		end
		local function tenths(value)
			return `{Rules.plain(math.floor(value * 10 + 0.5) / 10)} s`
		end
		local before, after = Rules.figures(now, book.health), Rules.figures(next_stats, book.health)
		fact("hit", before.hit, after.hit, 1, Rules.plain)
		fact("fire_rate", now.fire_rate, next_stats.fire_rate, 1, Rules.plain)
		fact("magazine", now.magazine, next_stats.magazine, 1, function(value)
			return if value == 0 then "none" else Rules.plain(value)
		end)
		fact("reload_time", now.reload_time, next_stats.reload_time, -1, tenths)
		fact("aim_time", now.aim_time, next_stats.aim_time, -1, function(value)
			return Rules.say("aim_time", value)
		end)
		fact("kill_time", before.kill_time, after.kill_time, -1, tenths)

		out.spray = Rules.spray(next_stats, Bench.SPRAY)
		out.code = Rules.code(book, build)
		return out
	end

	----------------------------------------------------------------------
	-- A view in a few short texts
	----------------------------------------------------------------------

	-- One letter for a count from 0 to 61.
	local LETTERS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
	Bench.LETTERS = LETTERS

	local STATE = {
		on = "o", free = "f", swaps = "s", needs = "n", never = "z",
		level = "l", price = "p", find = "k",
	}

	--- One letter for a place in a list, `0` for none.
	function Bench.letter(place)
		if not place or place < 1 or place >= #LETTERS then
			return "0"
		end
		return string.sub(LETTERS, place + 1, place + 1)
	end

	local function two(value)
		return string.format("%02d", math.max(0, math.min(99, math.floor(value + 0.5))))
	end

	local function wide(text, letters)
		text = string.sub(text, 1, letters)
		return text .. string.rep(" ", letters - #text)
	end

	-- A build as letters: its finish's place in the kit, then for each of
	-- the kit's slots the place of its part among that slot's parts, or
	-- `-` for a slot the build hasn't got.
	local function lettered(book, build)
		local places, finish = {}, 0
		local count, open = {}, {}
		for _, slot in Rules.open_slots(book, build) do
			open[slot.id] = true
		end
		for _, part in book.parts do
			count[part.slot] = (count[part.slot] or 0) + 1
			if build.parts[part.slot] == part.id then
				places[part.slot] = count[part.slot]
			end
		end
		for at, entry in book.finishes do
			if entry.id == build.finish then
				finish = at
			end
		end
		local out = Bench.letter(finish)
		for _, slot in book.slots do
			out ..= if open[slot.id] then Bench.letter(places[slot.id]) else "-"
		end
		return out
	end

	--- A view as short texts of plain letters and digits, for a game that
	--- keeps little about each player or sends it over a network:
	---
	--- - `fit` and `view`: the build and what is shown. The first letter is
	---   the finish's place in the kit and the rest, one for each of the
	---   kit's slots, the part's place among that slot's parts. Places count
	---   from 1 through `Bench.LETTERS`; `0` is none, and `-` a slot this
	---   build hasn't got.
	--- - `cards`: a letter for each part of the slot shown, and `marks` one
	---   for each finish, then each ready-made build: `o` on, `f` free, `s`
	---   swaps others off, `n` needs something first, `l` a level, `p` a
	---   price, `k` to be found, `z` not for this weapon.
	--- - `bars`: two digits for each rating now, then two for each as shown.
	--- - `facts`: eleven letters for each fact: `+` better, `-` worse or
	---   `=`, then five for its number now and five for the one shown.
	--- - `spray`: two digits for how many degrees across the drawing is,
	---   then for each shot two for across and two for up, from 0 to 99.
	function Bench.pack(book, build, view)
		local out = { fit = lettered(book, build), view = lettered(book, view.shown), cards = "", marks = "", bars = "", facts = "", spray = "" }
		local letters = {}
		for _, card in view.cards do
			table.insert(letters, STATE[card.state])
		end
		out.cards = table.concat(letters)
		letters = {}
		for _, card in view.finishes do
			table.insert(letters, STATE[card.state])
		end
		for _, card in view.builds do
			table.insert(letters, STATE[card.state])
		end
		out.marks = table.concat(letters)
		letters = {}
		for _, rating in view.now do
			table.insert(letters, two(rating.value))
		end
		for _, rating in view.next do
			table.insert(letters, two(rating.value))
		end
		out.bars = table.concat(letters)
		letters = {}
		for _, fact in view.facts do
			local function short(value)
				if not value then
					return "-"
				elseif value >= 1000 then
					return string.format("%d", math.floor(value + 0.5))
				end
				return Rules.plain(value)
			end
			table.insert(letters, if fact.helps > 0 then "+" elseif fact.helps < 0 then "-" else "=")
			table.insert(letters, wide(short(fact.now), 5))
			table.insert(letters, wide(short(fact.next), 5))
		end
		out.facts = table.concat(letters)
		local span = 1
		for _, point in view.spray do
			span = math.max(span, math.ceil(math.abs(point.x) * 2), math.ceil(point.y))
		end
		letters = { two(span) }
		for _, point in view.spray do
			table.insert(letters, two((point.x / span + 0.5) * 99))
			table.insert(letters, two(point.y / span * 99))
		end
		out.spray = table.concat(letters)
		return out
	end

	----------------------------------------------------------------------
	-- Chance: a weapon found in a chest or on a beaten boss
	----------------------------------------------------------------------

	--- A build made by chance: each open slot is filled `share` of the time
	--- (0 to 1, 0.6 unless given) with one of the parts that go on there,
	--- and it wears one of the finishes that go on it `share` of the time.
	--- `roll()` gives a number from 0 up to 1. What locks a part for a
	--- player doesn't lock it here: finding one is how players get it.
	function Bench.roll(book, weapon_id, roll, share)
		share = share or 0.6
		local build = Rules.start(book, weapon_id)
		local done = {}
		-- A part can bring slots of its own, so look again after each.
		for _ = 1, Rules.MOST_SLOTS do
			local slot
			for _, open in Rules.open_slots(book, build) do
				if not done[open.id] then
					slot = open.id
					break
				end
			end
			if not slot then
				break
			end
			done[slot] = true
			if roll() < share then
				local choices = {}
				for _, part in Rules.parts_for(book, book.weapon[weapon_id], slot) do
					local made, off = Rules.fit(book, build, part.id)
					if off and #off == 0 then
						table.insert(choices, made)
					end
				end
				if #choices > 0 then
					build = choices[math.min(#choices, math.floor(roll() * #choices) + 1)]
				end
			end
		end
		if #book.finishes > 0 and roll() < share then
			build = copy(build)
			build.finish = book.finishes[math.min(#book.finishes, math.floor(roll() * #book.finishes) + 1)].id
		end
		return build
	end

	return Bench
end
