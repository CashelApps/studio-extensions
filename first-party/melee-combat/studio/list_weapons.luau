-- The list-weapons tool: every Weapon the game has, with what each comes to
-- in a fight and who starts the game holding it. The popup reads it live.
local Common = require("./common")
local Armoury = require("./armoury")

-- More than anyone fits on one page.
local MOST = 100
-- Few enough fighters to look through in the time a live page has.
local FIGHTERS = 24

function run(input)
	local args = input.arguments or {}
	local all = Armoury.all()
	local holders = {}
	for at, one in Common.fighters() do
		local ok, f = pcall(Common.fighter, one.id)
		local id = ok and f.settings.weapon
		if type(id) == "string" then
			holders[id] = holders[id] or {}
			table.insert(holders[id], f.name)
		end
		if at == FIGHTERS then
			break
		end
	end
	local rows, now = {}, nil
	for at, one in all do
		if at > MOST then
			break
		end
		local row = Armoury.row(one)
		row.held_by = if holders[one.id] then `Held by {Common.list_of(holders[one.id])}` else nil
		row.chosen = one.id == args.weapon or one.name == args.weapon
		row.other = not row.chosen
		row.numbers = Armoury.words(row)
		table.insert(rows, row)
		if row.chosen then
			now = row
		end
	end
	local lines = {}
	for at, row in rows do
		if at <= 20 then
			table.insert(lines, `{row.name} ({row.id}): {row.style}, {row.numbers}{if row.held_by then `. {row.held_by}` else ""}`)
		end
	end
	return {
		weapons = rows,
		total = #all,
		none = #all == 0,
		some = #all > 0,
		now = now,
		on_stage = if now then now.name else "",
		picked = now ~= nil,
		unpicked = now == nil,
		says = if #all == 0
			then "The game has no Weapon yet. make_weapon makes one, and starter_weapons four."
			else `{#all} {if #all == 1 then "Weapon" else "Weapons"}. {table.concat(lines, "; ")}.`,
	}
end
