-- Between the kit and the fields of the workshop's pages: what each field
-- shows for a weapon, a part, a finish or a build, and what the fields a
-- person filled in make of it. A page's fields are flat, so each has a name
-- of its own: `w_` for a weapon's, `p_` a part's, `f_` a finish's and `b_1` to
-- `b_8` the parts on the weapon, one for each of its slots.

local Rules = require("game/rules")
local common = require("./common")
local game = require("./game")
local shapes = require("./shapes")
local util = require("./util")

local forms = {
	--- How many changes a part's page has rows for.
	CHANGES = 8,
	--- How many slots a weapon's page has rows for: as many as one can have.
	SLOTS = Rules.MOST_SLOTS,
	--- What a choice left empty is written as, since a list needs a value.
	NONE = "none",
}

local NONE = forms.NONE

local function text(value): string
	return if type(value) == "string" then value else ""
end

local function chosen(value): string?
	value = util.picked(value)
	local word = if type(value) == "string" then util.trim(value) else ""
	return if word == "" or word == NONE then nil else word
end
forms.chosen = chosen

local function words(list): string
	return table.concat(list or {}, ", ")
end

--- What a page keeps for the entry `id` of the kit's `list` once it is picked
--- from one of its lists: the id and the words the person sees. `empty` is
--- what no pick reads as.
function forms.pick(kit, list: string, id: string?, empty: string?)
	if not id then
		return { value = NONE, label = empty or "None" }
	end
	local entry = common.find(kit, list, id)
	return { value = id, label = entry and entry.name or id }
end

--- The same for one of the game's objects.
function forms.pick_object(id: string?)
	if not id then
		return { value = NONE, label = "Nothing to see" }
	end
	local object = game.object(id)
	return { value = id, label = if object then object.name else id }
end

-- `rows` of `{ value, label, detail }` that take each value once.
local function once()
	local out, seen = {}, {}
	return out, function(value, label, detail)
		if value and not seen[value] then
			seen[value] = true
			table.insert(out, { value = value, label = label, detail = detail })
		end
	end
end

local function add_parts(kit, add)
	for _, part in kit.parts do
		add(part.id, part.name or part.id, "This part")
	end
	for _, part in kit.parts do
		for _, tag in part.tags or {} do
			add(tag, util.capital(tag), "Any part with this tag")
		end
	end
end

--- What a part can need with it: another part, any part with a tag, or a
--- weapon.
function forms.needs(kit)
	local out, add = once()
	add_parts(kit, add)
	for _, row in forms.fits(kit) do
		add(row.value, row.label, row.detail)
	end
	return out
end

--- What a part can keep off: another part, every part with a tag, or whatever
--- is in a slot.
function forms.blocks(kit)
	local out, add = once()
	add_parts(kit, add)
	for _, slot in kit.slots do
		add(slot.id, slot.name or slot.id, "Anything in this slot")
	end
	return out
end

--- The words a part can be made for: each weapon, then the classes and tags
--- they have, as `{ value, label, detail }`.
function forms.fits(kit)
	local out, add = once()
	for _, weapon in kit.weapons do
		add(weapon.id, weapon.name or weapon.id, "This weapon")
	end
	for _, weapon in kit.weapons do
		add(weapon.class, util.capital(weapon.class or ""), "Every weapon of this class")
		for _, tag in weapon.tags or {} do
			add(tag, util.capital(tag), "Every weapon with this tag")
		end
	end
	return out
end

-- Each of `ids` as a page keeps it, named by `label`.
local function picks(ids, label)
	local out = {}
	for _, id in ids or {} do
		table.insert(out, { value = id, label = label(id) or id })
	end
	return out
end

-- What a shape was drawn from, as its sliders. A look the workshop didn't
-- draw reads as `first`, since the page's choice always has one.
local function shape_fields(out, head: string, look, first: string, sliders: { string })
	local shape = look and look.shape
	out[head .. "kind"] = if shape then shape.kind else first
	out[head .. "style"] = if shape then shape.style else shapes.STYLES[1].id
	out[head .. "seed"] = if shape then shape.seed or 1 else 1
	for _, name in sliders do
		local value = shape and shape[name]
		out[head .. name] = if value then value elseif name == "size" then 1 else shapes.SLIDERS[name].value
	end
end

-- `unlock` as its three fields, and back.
local function unlock_fields(out, head: string, unlock)
	unlock = unlock or {}
	out[head .. "level"] = unlock.level or 0
	out[head .. "price"] = unlock.price or 0
	out[head .. "find"] = unlock.find == true
end

local function unlock_from(arguments, head: string, unlock)
	local out = if unlock then table.clone(unlock) else {}
	local function number(name)
		local value = tonumber(arguments[head .. name])
		if value ~= nil then
			out[name] = if value > 0 then math.floor(value + 0.5) else nil
		end
	end
	number("level")
	number("price")
	if type(arguments[head .. "find"]) == "boolean" then
		out.find = if arguments[head .. "find"] then true else nil
	end
	return if next(out) == nil then nil else out
end

--------------------------------------------------------------------------------
-- A weapon
--------------------------------------------------------------------------------

--- The parts of `build` in the page's slots, in the order its weapon has them.
function forms.slots(kit, book, build)
	local out = {}
	local slots = if build then Rules.every_slot(book, book.weapon[build.weapon]) else {}
	for row = 1, forms.SLOTS do
		out["b_" .. row] = forms.pick(kit, "parts", slots[row] and build.parts[slots[row]], "Empty")
	end
	return out
end

--- The slot each of the page's rows is for: those the weapon `id` had in `was`,
--- the kit as it is saved, stay in the row they opened in, and any the page's
--- fields add in `now` take the next, so no part ever changes rows under the
--- person's hand.
function forms.rows(was, now, id: string): { string }
	local rows = table.clone(Rules.every_slot(was, was.weapon[id]))
	local after = Rules.every_slot(now, now.weapon[id])
	for _, slot in after do
		if util.has(rows, slot) then
			continue
		elseif #rows < forms.SLOTS then
			table.insert(rows, slot)
			continue
		end
		for row, gone in rows do
			if not util.has(after, gone) then
				rows[row] = slot
				break
			end
		end
	end
	return rows
end

--- The fields of the weapon `id` with the parts it starts with, or of a new
--- one when it is nil.
function forms.weapon(kit, id: string?)
	local weapon = if id then common.need_entry(kit, "weapons", id) else {}
	local out = {
		w_id = weapon.id or "",
		w_name = text(weapon.name),
		w_class = text(weapon.class),
		w_tags = words(weapon.tags),
		w_about = text(weapon.about),
		w_slots = picks(weapon.slots, function(slot)
			return forms.pick(kit, "slots", slot).label
		end),
		w_finish = forms.pick(kit, "finishes", weapon.finish, "As it is made"),
	}
	shape_fields(out, "w_", weapon.look, "rifle", { "length", "bulk", "barrel", "rake", "wear" })
	out.w_wood = weapon.look ~= nil and weapon.look.shape ~= nil and weapon.look.shape.wood == true
	for _, stat in Rules.STATS do
		local value = weapon.stats and weapon.stats[stat.id]
		out["w_" .. stat.id] = if value == nil then stat.default else value
	end
	local book = Rules.open(kit)
	-- A kit with a mistake in it still opens: its slots show empty.
	local ok, start = pcall(Rules.start, book, weapon.id)
	for key, value in forms.slots(kit, book, if weapon.id and ok then start else nil) do
		out[key] = value
	end
	return out
end

--- `weapon` with the fields in `arguments` over it. A field that wasn't given
--- keeps what the weapon has.
function forms.read_weapon(kit, weapon, arguments)
	local out = util.copy(weapon)
	local name = util.given(arguments, "w_name")
	out.name = name or out.name
	for _, field in { "class", "about" } do
		local value = arguments["w_" .. field]
		if type(value) == "string" then
			out[field] = util.given(arguments, "w_" .. field)
		end
	end
	if arguments.w_tags ~= nil then
		out.tags = util.words(arguments.w_tags)
	end
	if type(arguments.w_slots) == "table" then
		-- Those it has stay in the order it has them, and new ones follow in the
		-- kit's.
		local wanted, had = util.words(arguments.w_slots), weapon.slots or {}
		out.slots = {}
		for _, slot in had do
			if util.has(wanted, slot) then
				table.insert(out.slots, slot)
			end
		end
		for _, slot in kit.slots do
			if util.has(wanted, slot.id) and not util.has(had, slot.id) then
				table.insert(out.slots, slot.id)
			end
		end
	end
	if arguments.w_finish ~= nil then
		out.finish = chosen(arguments.w_finish)
	end
	local stats = out.stats or {}
	for _, stat in Rules.STATS do
		local value = arguments["w_" .. stat.id]
		if value ~= nil then
			if stat.kind == "number" then
				value = math.clamp(tonumber(value) or stat.default, stat.min, stat.max)
			end
			-- A stat the kit already names stays in it, so a weapon object's own
			-- setting never comes back by surprise.
			if value ~= stat.default or stats[stat.id] ~= nil then
				stats[stat.id] = value
			end
		end
	end
	out.stats = stats
	return out
end

--------------------------------------------------------------------------------
-- A part
--------------------------------------------------------------------------------

local function change_text(change): string
	if change == true then
		return "on"
	elseif change == false then
		return "off"
	end
	return tostring(change)
end

-- What somebody typed for a stat's change, as the kit writes it: "5" is
-- added, and "on" and "off" are for a stat that is one or the other.
local function read_change(id: string, typed: string): any
	local stat = Rules.STAT[id]
	local plain = string.lower(util.trim(typed))
	if stat and stat.kind == "bool" then
		if plain == "on" or plain == "yes" or plain == "true" then
			return true
		elseif plain == "off" or plain == "no" or plain == "false" then
			return false
		end
	elseif stat and stat.kind == "choice" then
		return (string.gsub(plain, "^=%s*", ""))
	end
	plain = string.gsub(plain, "%s+", "")
	plain = string.gsub(plain, "^×", "x")
	plain = string.gsub(plain, "^−", "-")
	if string.match(plain, "^%d") then
		plain = "+" .. plain
	end
	return plain
end
forms.read_change = read_change

--- The stats a part changes, in the order the stats are listed.
function forms.changed(part): { string }
	local out = {}
	for _, stat in Rules.STATS do
		if part.changes and part.changes[stat.id] ~= nil then
			table.insert(out, stat.id)
		end
	end
	return out
end

--- The fields of the part `id`, or of a new one for `slot` when it is nil.
function forms.part(kit, id: string?, slot: string?)
	local part = if id then common.need_entry(kit, "parts", id) else { slot = slot }
	local look = part.look or {}
	local function named(list)
		local labels = {}
		for _, row in list do
			labels[row.value] = row.label
		end
		return function(word)
			return labels[word]
		end
	end
	local out = {
		p_id = part.id or "",
		p_name = text(part.name),
		p_slot = forms.pick(kit, "slots", part.slot or (kit.slots[1] and kit.slots[1].id), "None"),
		p_about = text(part.about),
		p_tags = words(part.tags),
		p_fits = picks(part.fits, named(forms.fits(kit))),
		p_needs = picks(part.needs, named(forms.needs(kit))),
		p_blocks = picks(part.blocks, named(forms.blocks(kit))),
		p_adds = picks(part.adds, function(slot)
			return forms.pick(kit, "slots", slot).label
		end),
		p_object = forms.pick_object(look.object),
		p_paint = look.paint or NONE,
		p_overlay = look.overlay == true,
		p_for_looks = part.for_looks == true,
	}
	shape_fields(out, "p_", look, "dot", { "length", "size", "wear" })
	unlock_fields(out, "p_", part.unlock)
	local changed = forms.changed(part)
	for row = 1, forms.CHANGES do
		local stat = changed[row]
		out["p_stat" .. row] = stat or NONE
		out["p_change" .. row] = if stat then change_text(part.changes[stat]) else ""
	end
	return out
end

--- `part` with the fields in `arguments` over it.
function forms.read_part(kit, part, arguments)
	local out = util.copy(part)
	out.name = util.given(arguments, "p_name") or out.name
	if type(arguments.p_about) == "string" then
		out.about = util.given(arguments, "p_about")
	end
	out.slot = chosen(arguments.p_slot) or out.slot
	for _, field in { "tags", "fits", "needs", "blocks", "adds" } do
		local value = arguments["p_" .. field]
		if value ~= nil then
			out[field] = util.words(value)
		end
	end
	out.unlock = unlock_from(arguments, "p_", out.unlock)
	if type(arguments.p_for_looks) == "boolean" then
		out.for_looks = if arguments.p_for_looks then true else nil
	end
	local look = out.look or {}
	if arguments.p_object ~= nil then
		look.object = chosen(arguments.p_object)
	end
	if arguments.p_paint ~= nil then
		look.paint = chosen(arguments.p_paint)
	end
	if type(arguments.p_overlay) == "boolean" then
		look.overlay = if arguments.p_overlay then true else nil
	end
	out.look = if next(look) == nil then nil else look

	-- The page shows the first few changes, so any past them stay.
	local shown = false
	for row = 1, forms.CHANGES do
		shown = shown or arguments["p_stat" .. row] ~= nil
	end
	if shown then
		local changes = {}
		for at, id in forms.changed(part) do
			if at > forms.CHANGES then
				changes[id] = part.changes[id]
			end
		end
		for row = 1, forms.CHANGES do
			local id = chosen(arguments["p_stat" .. row])
			local typed = arguments["p_change" .. row]
			if id and type(typed) == "string" and util.trim(typed) ~= "" then
				if changes[id] ~= nil then
					error(`{Rules.STAT[id] and Rules.STAT[id].name or id} is listed twice. Keep one of its rows.`, 0)
				end
				changes[id] = read_change(id, typed)
			end
		end
		out.changes = changes
	end
	return out
end

--------------------------------------------------------------------------------
-- A finish
--------------------------------------------------------------------------------

--- The fields of the finish `id`, or of a new one when it is nil.
function forms.finish(kit, id: string?)
	local finish = if id then common.need_entry(kit, "finishes", id) else {}
	local colours = finish.colours or {}
	local out = {
		f_id = finish.id or "",
		f_name = text(finish.name),
		f_main = string.upper(string.sub(colours.main or "#C9B183", 1, 7)),
		f_second = string.upper(string.sub(colours.second or colours.main or "#3A3F45", 1, 7)),
		f_lights = colours.glow ~= nil,
		f_glow = string.upper(string.sub(colours.glow or "#7DFFA8", 1, 7)),
		f_material = { value = finish.material or NONE, label = finish.material or "Its own" },
	}
	unlock_fields(out, "f_", finish.unlock)
	return out
end

--- `finish` with the fields in `arguments` over it.
function forms.read_finish(finish, arguments)
	local out = util.copy(finish)
	out.name = util.given(arguments, "f_name") or out.name
	local colours = out.colours or {}
	for _, name in { "main", "second", "glow" } do
		local hex = util.given(arguments, "f_" .. name)
		if hex then
			colours[name] = string.lower(hex)
		end
	end
	if arguments.f_lights == false then
		colours.glow = nil
	end
	out.colours = colours
	if arguments.f_material ~= nil then
		out.material = chosen(arguments.f_material)
	end
	out.unlock = unlock_from(arguments, "f_", out.unlock)
	return out
end

--------------------------------------------------------------------------------
-- A build
--------------------------------------------------------------------------------

--- The build the fields in `arguments` stand for: `{ weapon, parts, finish }`
--- as the rules settle it, and what they took off with why. A part goes in its
--- own slot whichever field it was given in, and an id written out has to be
--- the kit's. With no part fields at all, it is the weapon as it starts.
function forms.read_build(book, arguments)
	local function entry(list, key)
		local id = chosen(arguments[key])
		if id and type(arguments[key]) == "string" then
			return common.need_entry(book.kit, list, id)
		end
		local by = if list == "weapons" then book.weapon elseif list == "parts" then book.part else book.finish
		return if id then by[id] else nil
	end
	local weapon = entry("weapons", "b_weapon") or book.weapons[1]
	if not weapon then
		return nil, {}
	end
	local parts, any = {}, false
	for row = 1, forms.SLOTS do
		any = any or arguments["b_" .. row] ~= nil
		local part = entry("parts", "b_" .. row)
		if part then
			parts[part.slot] = part.id
		end
	end
	if not any then
		parts = weapon.starts or {}
	end
	local finish = if arguments.b_finish == nil then weapon.finish else (entry("finishes", "b_finish") or {}).id
	return Rules.settle(book, { weapon = weapon.id, parts = parts, finish = finish })
end

--- The build the Weapons page has on: `weapon`, which is one of `book`'s, with
--- the parts in the page's slots, or those it starts with when the page gave
--- none. Answers as `read_build` does.
function forms.worn(book, weapon, arguments)
	local fields = { b_weapon = weapon.id }
	for row = 1, forms.SLOTS do
		fields["b_" .. row] = arguments["b_" .. row]
	end
	return forms.read_build(book, fields)
end

return forms
