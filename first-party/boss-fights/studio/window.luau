-- What the Boss Fights window works on: the fight, fighter, attack and phase
-- picked, and the draft of each, which its fields hold until it is saved. A
-- draft's keys are its letter and the book's own word, such as `a_radius`.
local Rules = require("../game/rules")
local Bar = require("./bar")
local Book = require("./book")
local Game = require("./game")
local Json = require("./json")
local Places = require("./places")
local View = require("./view")

local Window = {}

local FIELDS = { a = Rules.ATTACK, f = Rules.FIGHTER, g = Rules.FIGHT, p = Rules.PHASE, y = Rules.PLAYER }
Window.FIELDS = FIELDS

-- The warning's colour while an attack hasn't one of its own.
Window.COLOUR = "#FF5A36"

local function round(v, step)
	return math.floor(v / step + 0.5) * step
end

local function near(a, b)
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) < 1e-6
	end
	return a == b
end

---------------------------------------------------------------------------
-- Drafts
---------------------------------------------------------------------------

-- Puts a part of the book, read by the rules, into the window's keys.
function Window.fill(out, letter, record)
	for _, field in ipairs(FIELDS[letter]) do
		-- An attack's id is the window's `attack`.
		if field.key ~= "id" then
			out[letter .. "_" .. field.key] = record[field.key]
		end
	end
	if letter == "p" then
		-- A share of health reads better as a percentage.
		out.p_at = round(record.at * 100, 1)
	elseif letter == "a" then
		out.a_own_colour = record.colour ~= ""
		out.a_colour = record.colour ~= "" and string.upper(string.sub(record.colour, 1, 7)) or Window.COLOUR
		out.a_phases = {}
		for i, n in ipairs(record.phases) do
			out.a_phases[i] = tostring(n)
		end
	end
	return out
end

-- The part of the book a draft stands for. Keys the window doesn't hold, or
-- holds as something else, are left out.
function Window.draft(letter, state)
	local out = {}
	for _, field in ipairs(FIELDS[letter]) do
		local value = state[letter .. "_" .. field.key]
		local words = field.kind == "text" or field.kind == "choice"
		if type(value) == (words and "string" or "number") then
			out[field.key] = value
		end
	end
	if letter == "p" and out.at then
		out.at = round(out.at / 100, 0.01)
	elseif letter == "a" then
		if state.a_own_colour ~= true then
			out.colour = ""
		end
		out.phases = {}
		for _, n in ipairs(type(state.a_phases) == "table" and state.a_phases or {}) do
			out.phases[#out.phases + 1] = tonumber(n)
		end
		table.sort(out.phases)
	end
	return out
end

-- A part of the book with nothing written that it would start with anyway,
-- so the book stays short enough to read.
function Window.lean(letter, record)
	local out = {}
	for key, value in pairs(record) do
		out[key] = value
	end
	for _, field in ipairs(FIELDS[letter]) do
		local start = field.default
		if letter == "f" and field.key == "wait" then
			start = (record.keep or 1.8) + 2.7
		end
		local always = field.key == "id" or field.key == "name" or field.key == "shape" or field.key == "role"
		if out[field.key] ~= nil and not always and near(out[field.key], start) then
			out[field.key] = nil
		end
	end
	if letter == "a" and out.phases and #out.phases == 0 then
		out.phases = nil
	end
	return out
end

-- A whole fighter as short as it goes.
function Window.sheet(raw)
	local out = Window.lean("f", raw)
	local attacks = {}
	for i, one in ipairs(raw.attacks or {}) do
		attacks[i] = Window.lean("a", one)
	end
	out.attacks = attacks
	if raw.phases then
		out.phases = {}
		for i, one in ipairs(raw.phases) do
			out.phases[i] = Window.lean("p", one)
		end
	end
	return out
end

-- Whether a draft says something else than the book.
function Window.changed(letter, draft, record)
	for _, field in ipairs(FIELDS[letter]) do
		local value = draft[field.key]
		if value ~= nil and field.key ~= "id" then
			local held = record[field.key]
			if field.key == "colour" then
				value, held = string.lower(string.sub(value, 1, 7)), string.lower(string.sub(held, 1, 7))
			elseif letter == "p" and field.key == "at" then
				held = round(held, 0.01)
			end
			if not near(value, held) then
				return true
			end
		end
	end
	if letter == "a" then
		return table.concat(draft.phases or {}, ",") ~= table.concat(record.phases, ",")
	end
	return false
end

---------------------------------------------------------------------------
-- What is picked
---------------------------------------------------------------------------

-- The place of an attack in a fighter's list, by its id.
function Window.index(fighter, id)
	for i, attack in ipairs(fighter and fighter.attacks or {}) do
		if attack.id == id then
			return i
		end
	end
	return nil
end

-- Who leads a book when nobody is picked: its first boss, or its first.
local function leader(book)
	for _, id in ipairs(book.fighter_ids) do
		if book.fighters[id].role == "boss" then
			return id
		end
	end
	return book.fighter_ids[1]
end

-- The fight, fighter, attack and phase `sel` names, or the nearest there is:
-- their ids, the place of the attack and the phase.
function Window.picked(book, sel)
	local out = {}
	out.fight = book.fights[sel.fight or ""] and sel.fight or book.fight_ids[1] or ""
	out.fighter = book.fighters[sel.fighter or ""] and sel.fighter or leader(book) or ""
	local fighter = book.fighters[out.fighter]
	out.attack_at = Window.index(fighter, sel.attack) or (fighter and fighter.attacks[1] and 1) or 0
	out.attack = out.attack_at > 0 and fighter.attacks[out.attack_at].id or ""
	out.phase_at = fighter and math.max(1, math.min(#fighter.phases, tonumber(sel.phase) or 1)) or 0
	out.phase = out.phase_at > 0 and tostring(out.phase_at) or ""
	return out
end

-- Everything the window shows for what `sel` names: the picks and a fresh
-- draft of each.
function Window.values(book, sel)
	local at = Window.picked(book, sel)
	local out = { fight = at.fight, fighter = at.fighter, attack = at.attack, phase = at.phase }
	local fighter = book.fighters[at.fighter] or Rules.fighter({}, "fighter")
	Window.fill(out, "g", book.fights[at.fight] or Rules.plain_fight())
	Window.fill(out, "f", fighter)
	Window.fill(out, "a", fighter.attacks[at.attack_at] or Rules.attack({}))
	Window.fill(out, "p", fighter.phases[math.max(1, at.phase_at)])
	-- The drawing of an attack starts with the player where it is used from.
	out.v_far = View.usual(fighter.attacks[at.attack_at] or Rules.attack({}))
	return out
end

-- What the window was last filled from, in a few letters: the picks and
-- what the book said of them. It tells a change made in the window from one
-- made to the book behind it, by an undo or by hand.
function Window.print(book, at)
	local fighter = book.fighters[at.fighter]
	local text = Json.write({
		at.fight, at.fighter, at.attack, at.phase, book.fights[at.fight] or 0, fighter or 0,
	})
	local sum = 5381
	for i = 1, #text do
		sum = (sum * 33 + string.byte(text, i)) % 4294967296
	end
	return string.format("%08x", sum)
end

-- Whether the window's fields still stand for what the book says of the
-- parts picked, apart from what the person changed in them.
function Window.fits(book, state)
	local at = Window.picked(book, state)
	if at.fight ~= (state.fight or "") or at.fighter ~= (state.fighter or "") or at.attack ~= (state.attack or "") or at.phase ~= (state.phase or "") then
		return false, at
	end
	return studio.read_store({ key = "filled" }) == Window.print(book, at), at
end

-- Which of the drafts say something the book doesn't, by their letters.
function Window.unsaved(book, state)
	local fits, at = Window.fits(book, state)
	local out = { any = false, a = false, f = false, g = false, p = false, fits = fits }
	if not fits then
		return out, at
	end
	local fighter = book.fighters[at.fighter]
	local records = { g = book.fights[at.fight], f = fighter, a = fighter and fighter.attacks[at.attack_at], p = fighter and fighter.phases[at.phase_at] }
	for letter, record in pairs(records) do
		out[letter] = Window.changed(letter, Window.draft(letter, state), record)
		out.any = out.any or out[letter]
	end
	return out, at
end

-- Writes the drafts that differ from the book into `raw`, so moving on to
-- another part never loses what the person changed. It answers their names.
function Window.keep(raw, book, state)
	local fits, at = Window.fits(book, state)
	local kept = {}
	if not fits then
		-- The book was changed behind the window: its fields say what was.
		return kept
	end
	local function put(letter, record, onto, name)
		local draft = Window.draft(letter, state)
		if Window.changed(letter, draft, record) then
			draft.id = nil
			for key, value in pairs(draft) do
				onto[key] = value
			end
			kept[#kept + 1] = name
			return Window.lean(letter, onto)
		end
		return onto
	end
	if at.fight ~= "" and at.fight == state.fight then
		raw.fights[at.fight] = put("g", book.fights[at.fight], raw.fights[at.fight], book.fights[at.fight].name)
	end
	if at.fighter ~= "" and at.fighter == state.fighter then
		local sheet, there = book.fighters[at.fighter], raw.fighters[at.fighter]
		if at.attack ~= "" and at.attack == state.attack then
			local a = sheet.attacks[at.attack_at]
			there.attacks[at.attack_at] = put("a", a, there.attacks[at.attack_at], a.name)
		end
		if at.phase == state.phase and type(there.phases) == "table" and there.phases[at.phase_at] then
			local p = sheet.phases[at.phase_at]
			there.phases[at.phase_at] = put("p", p, there.phases[at.phase_at], p.name ~= "" and p.name or "phase " .. at.phase)
		end
		raw.fighters[at.fighter] = put("f", sheet, there, sheet.name)
	end
	return kept
end

-- The game's book with what the person changed in the window and hasn't
-- saved, for a tool pressed there: the book as written, as the rules read
-- it, and the names of what was kept.
function Window.drafted(input)
	local found = Game.book()
	local raw = Book.copy(found.raw)
	local kept = input.caller == "person" and Window.keep(raw, found.book, Game.window()) or {}
	return raw, #kept > 0 and Game.sound(raw) or found.book, kept
end

-- The book as it would be with everything in the window saved, for a page
-- that looks at it: as the rules read it, and as written.
function Window.now(state)
	local found = Game.book()
	local raw = Book.copy(found.raw)
	local kept = Window.keep(raw, found.book, state)
	return #kept > 0 and (Rules.read(raw)) or found.book, raw
end

-- What a tool says first when it saved something on its way.
function Window.saved(kept)
	return #kept > 0 and "Saved " .. Game.list(kept) .. ". " or ""
end

-- The words given to a tool that a page of the window makes something with.
-- Pressed there, or tried in its preview, it takes what the page's fields
-- hold for everything that isn't given: `keys` are the tool's words, which
-- the window keeps with `prefix` before them.
function Window.tried(args, prefix, keys)
	if args.drafted ~= true and args.trial ~= true then
		return args
	end
	local state, out = Game.window(), {}
	for _, key in ipairs(keys) do
		out[key] = state[prefix .. key]
	end
	for key, value in pairs(args) do
		out[key] = value
	end
	return out
end

-- What the Arena page's fields hold of a fight's arena.
function Window.arena(values, fight, known)
	for key, value in pairs(known or Places.read(Game.look(), fight)) do
		values["r_" .. key] = value
	end
end

---------------------------------------------------------------------------
-- The player
---------------------------------------------------------------------------

-- The player the checks and the practice fights think of: the numbers the
-- person gave in the window, else what the game says of its first player.
function Window.player(look, state)
	state = state or Game.window()
	local found = Game.player(look)
	local raw = Window.draft("y", state)
	if state.y_own ~= true then
		raw.speed = found.speed or raw.speed
		raw.health = found.health or raw.health
	end
	return Rules.player(raw), found
end

---------------------------------------------------------------------------
-- Making a change
---------------------------------------------------------------------------

-- What is placed of a fighter whose health the book changed follows it,
-- where it stood at the old number.
local function follow_health(edits, raw, before)
	local after = Game.sound(raw)
	local changed = {}
	for _, id in ipairs(after.fighter_ids) do
		local was = before.fighters[id]
		if was and was.health ~= after.fighters[id].health then
			changed[id] = was.health
		end
	end
	if next(changed) == nil then
		return
	end
	for _, one in ipairs(Game.placed(Game.FIGHTER)) do
		local was = changed[one.settings.sheet or ""]
		local id, settings = Game.carries(one.node, "health")
		if was and id and (tonumber(settings.most) or 100) == was then
			edits[#edits + 1] = {
				edit = "configure_behaviour", object = one.id, behaviour = id,
				settings = { most = { int = after.fighters[one.settings.sheet].health } },
			}
		end
	end
end

local function alike(a, b)
	if type(a) == "table" and type(b) == "table" then
		return table.concat(a, ",") == table.concat(b, ",")
	end
	return near(a, b)
end

-- What the person has changed in the window and not saved yet stays there,
-- field by field, where this change left that field alone.
local function hold(values, state, before, after)
	for letter in pairs(FIELDS) do
		local was, now
		if letter == "g" and state.fight == values.fight then
			was, now = before.fights[values.fight], after.fights[values.fight]
		elseif letter ~= "g" and letter ~= "y" and state.fighter == values.fighter then
			was, now = before.fighters[values.fighter], after.fighters[values.fighter]
			if was and now and letter == "a" then
				local same = state.attack == values.attack and values.attack
				was, now = same and was.attacks[Window.index(was, same) or 0], same and now.attacks[Window.index(now, same) or 0]
			elseif was and now and letter == "p" then
				local same = state.phase == values.phase and tonumber(values.phase) or 0
				was, now = was.phases[same], now.phases[same]
			end
		end
		if was and now then
			local old, new = Window.fill({}, letter, was), Window.fill({}, letter, now)
			for key, value in pairs(old) do
				local own = state[key]
				if type(own) == type(value) and not alike(own, value) and alike(new[key], value) then
					values[key] = own
				end
			end
		end
	end
end

-- Makes one change of the changed book `raw` and the scene `edits`, keeps
-- the boss bar in step with it and shows it in the window. `reason` names
-- the change, `sel` picks what the window shows next, `show` holds other
-- values for it, and `bar_look` and `bar_place` style the bar. `fresh` drops
-- every draft. It answers whether anything changed, and the book as the
-- rules read it.
function Window.apply(change)
	local raw, edits = change.raw, change.edits or {}
	local book, before = Game.sound(raw), Game.book().book
	follow_health(edits, raw, before)
	local write = Game.book_edit(raw, book)
	if write then
		table.insert(edits, 1, write)
	end
	local bar = Bar.edit(raw, change.bar_look, change.bar_place)
	if bar then
		edits[#edits + 1] = bar
	end
	if #edits > 0 then
		studio.apply_game_edits({ edits = edits, reason = string.sub(change.reason, 1, 200) })
	end
	local state, sel = Game.window(), change.sel or {}
	local values = Window.values(book, {
		fight = sel.fight or state.fight, fighter = sel.fighter or state.fighter,
		attack = sel.attack or state.attack, phase = sel.phase or state.phase,
	})
	-- The Arena page's fields follow the fight: the arena it has, or a new one.
	if change.fresh or values.fight ~= (state.fight or "") or state.r_wide == nil then
		Window.arena(values, values.fight)
	end
	if not change.fresh and Window.fits(before, state) then
		hold(values, state, before, book)
	end
	for key, value in pairs(change.show or {}) do
		values[key] = value
	end
	Game.show(values)
	studio.write_store({ key = "filled", value = Window.print(book, Window.picked(book, values)) })
	return #edits > 0, book
end

-- The fighter a tool works on: the one named, or the one picked in the
-- window.
function Window.fighter(book, named, state)
	local id = Game.given(named)
	if id and not book.fighters[id] then
		error("The book has no fighter called " .. id .. ". It has " .. (Game.list(book.fighter_ids) ~= "" and Game.list(book.fighter_ids) or "none yet") .. ".", 0)
	end
	id = id or Window.picked(book, state or Game.window()).fighter
	if id == "" then
		error("There is no fighter yet. Make a fight first, or make a fighter with set_fighter.", 0)
	end
	return id
end

function Window.fight(book, named, state)
	local id = Game.given(named)
	if id and not book.fights[id] then
		error("The book has no fight called " .. id .. ". It has " .. (Game.list(book.fight_ids) ~= "" and Game.list(book.fight_ids) or "none yet") .. ".", 0)
	end
	id = id or Window.picked(book, state or Game.window()).fight
	if id == "" then
		error("There is no fight yet. Make one with make_fight or set_fight.", 0)
	end
	return id
end

-- Puts the fields a tool was given onto a part of the book, and leaves out
-- what it would start with anyway.
function Window.merge(letter, args, record)
	for _, field in ipairs(FIELDS[letter]) do
		if args[field.key] ~= nil and field.key ~= "id" then
			record[field.key] = args[field.key]
		end
	end
	return Window.lean(letter, record)
end

return Window
