-- A session at the bench: what each press does to a build, and everything
-- the bench's screen shows.
--
-- Like the rules it stands on, this file knows no engine. Hand it the rules
-- and it gives back the bench. A session is a plain table, so a game can
-- keep it between ticks, save it or send it. The game asks `Bench.act` what
-- a press does and `Bench.view` what to show, and draws it its own way.

return function(Rules)
	local Bench = {
		--- How long the line of codes that Undo goes back through may be: at
		--- least a dozen steps, more for a weapon with few slots.
		UNDO_ROOM = 320,
		--- How many marks on its target a screen has room for, and how far off
		--- in metres that stands.
		SPRAY = 10,
		FAR = 10,
		--- What each of a view's facts is called, in order.
		FACTS = { "Hit", "Fire rate", "Magazine", "Reload", "Aim", "Time to beat" },
		--- What each fact is counted in, as it follows the number.
		COUNTED = { "", "/min", "", " s", " s", " s" },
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
			local thing = if entry.finish then book.finish[entry.finish] else book.part[entry.part]
			table.insert(out, thing and thing.name or entry.finish or entry.part)
		end
		local last = table.remove(out)
		return if #out > 0 then `{table.concat(out, ", ")} and {last}` else last or ""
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
	-- `on_it` is its fitted parts.
	local function first_lock(book, build, holder, on_it)
		local weapon = book.weapon[build.weapon]
		for _, on in on_it do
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

	--- A new session for a build. `slot` is the place in the kit's slots the
	--- screen starts on: the weapon's first. A game that has the build's code
	--- to hand may put it in the session as `code`, which saves `Bench.act`
	--- and `Bench.view` writing it out again. `undo` is the codes of the builds
	--- before this one, each after a space, the latest last.
	function Bench.open(book, build)
		local first = Rules.open_slots(book, build)[1]
		local session = { slot = 0, look = "", at = 0, undo = "", says = "" }
		for index, slot in book.slots do
			if first and slot.id == first.id then
				session.slot = index
			end
		end
		return session
	end

	--- Moves a session to the first slot its build has when the one it is on
	--- has gone, such as after another weapon was taken in hand. Says whether
	--- it did.
	function Bench.follow(book, build, session)
		local showing = book.slots[session.slot]
		local first
		for _, open in Rules.open_slots(book, build) do
			if showing and open.id == showing.id then
				return false
			end
			first = first or open.slot
		end
		local slot = first and table.find(book.slots, first) or 0
		if slot == session.slot then
			return false
		end
		session.slot, session.look, session.at = slot, "", 0
		return true
	end

	--- A session as a line of text, and back, for a game that keeps text.
	--- What a player last asked for never holds a new line.
	function Bench.write(session)
		return table.concat({
			session.slot, session.look, session.at, session.undo, (string.gsub(session.says, "\n", " ")),
		}, "\n")
	end

	function Bench.read(text)
		local parts = string.split(text or "", "\n")
		if #parts ~= 5 then
			return nil
		end
		return {
			slot = tonumber(parts[1]) or 0, look = parts[2], at = tonumber(parts[3]) or 0,
			undo = parts[4], says = parts[5],
		}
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
				return Rules.ready(book, thing), {}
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
			local undo = `{session.undo} {session.code or Rules.code(book, build)}`
			while #undo > Bench.UNDO_ROOM do
				undo = string.sub(undo, (string.find(undo, " ", 2, true)))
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
			local made = Rules.ready(book, entry)
			local thing, lock = first_lock(book, made, holder, book.ready[entry].fitted)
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
				return stay(`{string.upper(string.sub(why, 1, 1))}{string.sub(why, 2)}.`)
			elseif made.weapon ~= build.weapon then
				return stay(`That code is for the {book.weapon[made.weapon].name}.`)
			end
			local kept, taken = Rules.only_owned(book, made, holder)
			for _, entry in off or {} do
				table.insert(taken, entry)
			end
			return become(kept, if #taken > 0 then `Code on, without {names(taken, book)}.` else "Code on.")
		elseif word == "undo" then
			local undo = session.undo
			local made
			while undo ~= "" and not made do
				local back = string.find(string.reverse(undo), " ", 1, true) or #undo
				local code = string.sub(undo, 1 - back)
				undo = string.sub(undo, 1, -back - 1)
				made = Rules.read_kept(book, code)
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

	-- How many cards are worked out at a time when only the cards are asked
	-- for. One that has to be tried on counts for them all. And how many
	-- ratings are.
	local AT_A_TIME, RATINGS_AT_A_TIME = 20, 5

	-- The cards of the slot shown, from the one at `from` to the last, or to
	-- as many as go at a time: `more` is then where to go on from.
	local function cards_of(out, book, build, holder, from)
		local weapon, showing = out.weapon, book.slots[out.slot]
		local open = false
		for _, slot in Rules.open_slots(book, build) do
			open = open or (showing ~= nil and slot.id == showing.id)
		end
		-- On most builds nothing is tied to anything else, and a part that
		-- isn't either just goes on.
		local plainly = open and not Rules.tied_up(book, build)
		local parts = showing and book.parts_in[showing.id] or {}
		local done = 0
		for at = from or 1, #parts do
			local part = parts[at]
			if from and done >= AT_A_TIME then
				out.more = at
				break
			end
			done += 1
			local card = { part = part, state = "free", why = nil }
			if not Rules.made_for(weapon, part) then
				card.state = "never"
			elseif build.parts[part.slot] == part.id then
				card.state = "on"
			else
				local lock = lock_on(weapon, "part", part, holder)
				if lock then
					card.state, card.why = lock.why, lock.text
				elseif not plainly or Rules.tied(part) then
					done += AT_A_TIME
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

	-- How each finish and each ready-made build stands.
	local function marks_of(out, book, build, holder)
		local weapon = out.weapon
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
			local ready = book.ready[entry]
			if ready and entry.weapon == weapon.id then
				local thing, lock = first_lock(book, ready.build, holder, ready.fitted)
				card.state = if same(ready.build, build) then "on" else state_of(lock)
				card.why = thing and `{thing.name}: {lock.text}`
			end
			table.insert(out.builds, card)
		end
	end

	-- The slots open on a build.
	local function slots_of(out, book, build)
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
	end

	-- What the thing the pointer rests on would do, or why it can't.
	local function note_of(book, build, session, holder, shown, off)
		local weapon = book.weapon[build.weapon]
		if session.look == "part" then
			local part = book.part_numbered[session.at]
			if part then
				local lock = lock_on(weapon, "part", part, holder)
				if not shown then
					local _, why = Rules.can_fit(book, build, part.id)
					return why or "it can't go on now"
				elseif lock then
					return lock.text
				elseif #off > 0 then
					return `takes off {names(off, book)}`
				end
			end
		elseif session.look == "off" and off and #off > 0 then
			return `takes off {names(off, book)} too`
		elseif session.look == "finish" then
			local finish = book.finish_numbered[session.at]
			local lock = finish and lock_on(weapon, "finish", finish, holder)
			return lock and lock.text or ""
		elseif session.look == "build" and shown then
			local thing, lock = first_lock(book, shown, holder, Rules.fitted(book, shown))
			return if thing then `{thing.name}: {lock.text}` else ""
		end
		return ""
	end

	local function tenths(value)
		return `{Rules.plain(math.floor(value * 10 + 0.5) / 10)} s`
	end

	-- What each of `Bench.FACTS` is: its id, which way is better, and how it
	-- is said.
	local FACT = {
		{ id = "hit", better = 1, say = Rules.plain },
		{ id = "fire_rate", better = 1, say = Rules.plain },
		{ id = "magazine", better = 1, say = function(value)
			return if value == 0 then "none" else Rules.plain(value)
		end },
		{ id = "reload_time", better = -1, say = tenths },
		{ id = "aim_time", better = -1, say = function(value)
			return Rules.say("aim_time", value)
		end },
		{ id = "kill_time", better = -1, say = tenths },
	}

	-- The few numbers people compare, for these stats: false for a weapon
	-- that never beats anyone.
	local function numbers_of(book, stats)
		return {
			stats.damage * stats.pellets, stats.fire_rate, stats.magazine, stats.reload_time,
			stats.aim_time, Rules.kill_time(stats, book.health, 0) or false,
		}
	end

	-- Those numbers now and as shown, in words too when `worded`.
	local function spray_of(stats)
		local shots = Bench.SPRAY // stats.pellets
		if stats.magazine > 0 then
			shots = math.min(shots, stats.magazine)
		end
		return Rules.marks(stats, Bench.FAR, math.max(1, shots))
	end

	local function facts_of(out, now, after, worded)
		for index, fact in FACT do
			local from, to, helps = now[index] or nil, after[index] or nil, 0
			if from ~= to and from and to then
				helps = if (to > from) == (fact.better > 0) then 1 else -1
			end
			local row = { id = fact.id, name = Bench.FACTS[index], now = from, next = to, helps = helps }
			if worded then
				row.text = if from then fact.say(from) else "-"
				row.next_text = if to then fact.say(to) else "-"
			end
			table.insert(out.facts, row)
		end
	end

	--- What a view is made of, in an order that suits a game that asks for
	--- one each tick.
	Bench.PANES = { "build", "slots", "cards", "marks", "ratings", "facts", "spray" }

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
	--- - `spray`: where the shown build's shots land on a target `Bench.FAR`
	---   metres away, as `Rules.marks` gives them: `Bench.SPRAY` shots, or
	---   fewer when it holds fewer or each is a handful of pellets.
	--- - `code`, `says` (what the last press did) and `note` (what the thing
	---   the pointer rests on would do, or why it can't).
	---
	--- A game that has only a little time each tick asks for a pane at a
	--- time, `only` one of `Bench.PANES`: `build` (what is shown, the code
	--- and the words), `slots`, `cards`, `marks` (the finishes and ready-made
	--- builds), `ratings`, `facts` or `spray`. The cards of a slot with many
	--- parts come some at a time, and so do the ratings, those of the build
	--- before those of what is shown: `more` is then the place to ask for
	--- next, as `from`. With nothing looked at the two are the same, so only
	--- the build's are worked out and `alike` is true. The facts of a build
	--- that is only being looked at take two times: `more` is then a text of
	--- what the first worked out, which is handed back as `from`.
	function Bench.view(book, build, session, holder, only, from)
		local weapon = book.weapon[build.weapon]
		local out = {
			weapon = weapon, slot = session.slot, slots = {}, cards = {}, finishes = {}, builds = {},
			shown = build, now = {}, next = {}, facts = {}, spray = {}, code = "",
			says = session.says or "", note = "",
		}
		if not weapon then
			return out
		end

		if only == "cards" then
			cards_of(out, book, build, holder, from or 1)
			return out
		elseif only == "marks" then
			marks_of(out, book, build, holder)
			return out
		elseif only == "slots" then
			slots_of(out, book, build)
			return out
		elseif only == "ratings" and (from or 1) <= #book.ratings then
			local first = from or 1
			out.now = Rules.ratings(book, Rules.stats(book, build), first, first + RATINGS_AT_A_TIME - 1)
			local last = first + #out.now - 1
			out.alike = session.look == "" or session.look == "finish"
			if last < #book.ratings or not out.alike then
				out.more = last + 1
			end
			return out
		elseif only == "facts" and type(from) ~= "string" then
			local now = numbers_of(book, Rules.stats(book, build))
			if session.look == "" or session.look == "finish" then
				facts_of(out, now, now, false)
			else
				for index, value in now do
					now[index] = tostring(value)
				end
				out.more = table.concat(now, " ")
			end
			return out
		end

		local shown, off = looked_at(book, build, session)
		out.shown = shown or build
		if only == nil then
			slots_of(out, book, build)
			cards_of(out, book, build, holder)
			marks_of(out, book, build, holder)
		end
		if only == nil or only == "build" then
			out.note = note_of(book, build, session, holder, shown, off)
			out.code = session.code or Rules.code(book, build)
		end
		if only == "build" then
			return out
		end

		out.next_stats = Rules.stats(book, out.shown)
		if only == "ratings" then
			local first = from - #book.ratings
			out.next = Rules.ratings(book, out.next_stats, first, first + RATINGS_AT_A_TIME - 1)
			if first + #out.next <= #book.ratings then
				out.more = from + #out.next
			end
			return out
		elseif only == "facts" then
			local now = {}
			for value in string.gmatch(from, "%S+") do
				table.insert(now, tonumber(value) or false)
			end
			facts_of(out, now, numbers_of(book, out.next_stats), false)
			return out
		end
		if only == nil then
			out.stats = if out.shown == build then out.next_stats else Rules.stats(book, build)
			local after = numbers_of(book, out.next_stats)
			facts_of(out, if out.shown == build then after else numbers_of(book, out.stats), after, true)
			out.now = Rules.ratings(book, out.stats)
			out.next = if out.shown == build then out.now else Rules.ratings(book, out.next_stats)
		end
		out.spray = spray_of(out.next_stats)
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

	-- Two digits for a number, looked up rather than written out each time,
	-- which is most of what packing a view would cost.
	local TWO = table.create(100)
	for number = 0, 99 do
		TWO[number + 1] = string.format("%02d", number)
	end
	local function two(value)
		return TWO[math.max(0, math.min(99, math.floor(value + 0.5))) + 1]
	end

	local SPACES = { "    ", "   ", "  ", " " }
	local function wide(text)
		local long = #text
		return if long == 5 then text elseif long > 5 then string.sub(text, 1, 5)
			elseif long == 0 then "     " else text .. SPACES[long]
	end

	-- A fact's number in five letters or fewer.
	local function short(value)
		if not value then
			return "-"
		elseif value >= 1000 then
			return string.format("%d", math.floor(value + 0.5))
		end
		return Rules.plain(value)
	end

	-- How each card stands, a letter each.
	local function states(cards)
		local letters = {}
		for _, card in cards do
			table.insert(letters, STATE[card.state])
		end
		return table.concat(letters)
	end

	-- A build as letters: its finish's place in the kit, then for each of
	-- the kit's slots the place of its part among that slot's parts, or
	-- `-` for a slot the build hasn't got.
	local function lettered(book, build)
		local letters = {}
		for _, slot in Rules.open_slots(book, build) do
			local part = book.part[build.parts[slot.id]]
			letters[slot.id] = Bench.letter(part and table.find(book.parts_in[slot.id] or {}, part))
		end
		local finish = book.finish[build.finish]
		local out = { Bench.letter(finish and table.find(book.finishes, finish)) }
		for _, slot in book.slots do
			table.insert(out, letters[slot.id] or "-")
		end
		return table.concat(out)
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
	--- - `spray`: how the shown build does on its target: three digits for how
	---   high its marks reach from the lowest to the highest and three for how
	---   wide, in centimetres, two for how many are on the board and two for
	---   how many there are, then for each two for across the board and two for
	---   up it, from 0 to 98, or 99 for one that isn't on it.
	---
	--- Of a view of one pane, `only` that pane is packed.
	function Bench.pack(book, build, view, only)
		local out = {}
		if only == nil or only == "build" then
			out.fit = lettered(book, build)
			out.view = if view.shown == build then out.fit else lettered(book, view.shown)
		end
		if only == nil or only == "cards" then
			out.cards = states(view.cards)
		end
		if only == nil or only == "marks" then
			out.marks = states(view.finishes) .. states(view.builds)
		end
		if only == nil or only == "ratings" then
			local digits = {}
			for _, list in { view.now, view.next } do
				for _, rating in list do
					table.insert(digits, two(rating.value))
				end
			end
			out.bars = table.concat(digits)
		end
		if only == nil or only == "facts" then
			local letters = {}
			for _, fact in view.facts do
				table.insert(letters, if fact.helps > 0 then "+" elseif fact.helps < 0 then "-" else "=")
				local now = wide(short(fact.now))
				table.insert(letters, now)
				table.insert(letters, if fact.next == fact.now then now else wide(short(fact.next)))
			end
			out.facts = table.concat(letters)
		end
		if only == nil or only == "spray" then
			local board = Rules.BOARD
			local left, right, low, high, on = math.huge, -math.huge, math.huge, -math.huge, 0
			local places = {}
			for at, mark in view.spray do
				left, right = math.min(left, mark.x), math.max(right, mark.x)
				low, high = math.min(low, mark.y), math.max(high, mark.y)
				on += if mark.on then 1 else 0
				if at <= Bench.SPRAY then
					table.insert(places, if mark.on
						then two(math.min(98, (mark.x / board.wide + 0.5) * 98)) .. two(math.min(98, (mark.y + board.aim) / board.tall * 98))
						else "9999")
				end
			end
			for _ = #places + 1, Bench.SPRAY do
				table.insert(places, "9999")
			end
			local digits = {
				string.format("%03d", math.min(999, math.floor((high - low) * 100 + 0.5))),
				string.format("%03d", math.min(999, math.floor((right - left) * 100 + 0.5))),
				two(on), two(#view.spray), table.concat(places),
			}
			out.spray = table.concat(digits)
		end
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
