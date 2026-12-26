-- What a page is trying out, with its fields as they are now, saved or not:
-- the numbers of the weapon it makes, and the numbers to hold them up to. The
-- pages' ratings and the target beside the weapon both read it, so the bars
-- and the marks on the board always tell of the same weapon.

local Rules = require("game/rules")
local common = require("./common")
local forms = require("./forms")

local trying = {}

--- The weapon on the Weapons page with the parts it has on there: `{ saved,
--- weapon, book, build, off, rows, stats, before }`, with `before` as it is
--- saved, `off` what can't go on it and `rows` the slot each of the page's rows
--- is for. One that isn't in the kit has only its own numbers.
--- Nil and why when its fields can't be read.
function trying.weapon(kit, arguments)
	local saved, at = common.find(kit, "weapons", forms.chosen(arguments.w_id))
	local ok, weapon = pcall(forms.read_weapon, kit, saved or {}, arguments)
	if not ok then
		return nil, tostring(weapon)
	end
	if not saved then
		return { weapon = weapon, stats = Rules.base(weapon), off = {} }
	end
	-- The kit as it would be with the page's fields saved.
	local was, after = Rules.open(kit), table.clone(kit)
	after.weapons = table.clone(kit.weapons)
	after.weapons[at] = weapon
	local book = Rules.open(after)
	local build, off = forms.worn(book, weapon, arguments)
	return {
		saved = saved,
		weapon = weapon,
		book = book,
		build = build,
		off = off or {},
		rows = forms.rows(was, book, saved.id),
		stats = Rules.stats(book, build),
		before = Rules.stats(was, Rules.start(was, saved.id)),
	}
end

--- The part on the Parts page, on the weapon it is tried on with nothing else:
--- `{ saved, part, weapon, stats, before }`, with `before` that weapon without
--- it. Nil and why when there is nothing to try.
function trying.part(kit, book, arguments)
	local saved = common.find(kit, "parts", forms.chosen(arguments.p_id)) or {}
	local ok, part = pcall(forms.read_part, kit, saved, arguments)
	if not ok then
		return nil, tostring(part)
	end
	if not part.slot then
		return nil, "Open a part, or pick the slot a new one goes in, to see what it does."
	end
	for id, change in part.changes or {} do
		local read, why = Rules.read_change(id, change)
		if not read then
			return nil, `{Rules.STAT[id] and Rules.STAT[id].name or id}: {why}.`
		end
	end
	-- On the weapon the person picked, or the first it is made for.
	local weapon = book.weapon[forms.chosen(arguments.p_try) or ""]
	if not weapon or not Rules.made_for(weapon, part) then
		weapon = nil
		for _, one in book.weapons do
			if not weapon and Rules.made_for(one, part) then
				weapon = one
			end
		end
	end
	if not weapon then
		return nil, "It is made for no weapon in the kit."
	end
	-- That weapon with nothing but this part on it.
	local bare, alone = table.clone(weapon), table.clone(part)
	bare.slots, bare.id, alone.id = { part.slot }, "it", "it"
	alone.fits, alone.needs, alone.blocks, alone.adds = nil, nil, nil, nil
	local pair = Rules.open({ weapons = { bare }, parts = { alone }, slots = { { id = part.slot, name = "Slot" } } })
	return {
		saved = saved,
		part = part,
		weapon = weapon,
		stats = Rules.stats(pair, { weapon = "it", parts = { [part.slot] = "it" } }),
		before = Rules.base(weapon),
	}
end

--- The build the assistant asks about: `{ build, weapon, off, stats, before }`, with
--- `before` the weapon as it starts and `off` what came off it.
function trying.build(book, arguments)
	local build, off = forms.read_build(book, arguments)
	return {
		build = build,
		weapon = book.weapon[build.weapon],
		off = off or {},
		stats = Rules.stats(book, build),
		before = Rules.stats(book, Rules.start(book, build.weapon)),
	}
end

return trying
