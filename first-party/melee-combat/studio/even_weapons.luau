-- The even-weapons tool: makes several Weapons as strong as each other. It
-- changes only how hard each one hits, so a dagger stays quick and a maul
-- stays slow, and they come to the same in a fight.
local Common = require("./common")
local Armoury = require("./armoury")

local plain = Common.Core.plain

-- What they may be made even by, and how it is said.
local BY = {
	per_second = "damage a second",
	damage = "damage a blow",
	string = "damage in a best string",
}

function run(input)
	local args = input.arguments or {}
	local by = Common.given(args.by) or "per_second"
	local what = BY[by]
	if not what then
		error("Weapons are made even by per_second, damage or string.", 0)
	end
	local picked, left = {}, {}
	local named = if type(args.weapons) == "table" then args.weapons else {}
	local from = {}
	if named[1] == nil then
		from = Armoury.all()
	else
		for _, one in named do
			table.insert(from, Armoury.need(one))
		end
	end
	for _, weapon in from do
		-- One fought in its holder's own style has no numbers of its own.
		if Armoury.own_style(weapon) then
			table.insert(left, weapon.name)
		else
			table.insert(picked, { weapon = weapon, row = Armoury.row(weapon) })
		end
	end
	local target = tonumber(args.to)
	if #picked < (if target then 1 else 2) then
		error(
			if left[1]
				then `{Common.list_of(left)} {if left[2] then "fight" else "fights"} in the holder's own style, so there is nothing to make even. Pick two Weapons with a style of their own.`
				else "Pick two or more Weapons to make even.",
			0
		)
	end
	if not target then
		-- The middle one, or halfway between the middle two.
		table.sort(picked, function(a, b)
			return if a.row[by] == b.row[by] then a.weapon.id < b.weapon.id else a.row[by] < b.row[by]
		end)
		local half = #picked // 2
		target = if #picked % 2 == 1 then picked[half + 1].row[by] else (picked[half].row[by] + picked[half + 1].row[by]) / 2
	end

	local edits, names, short = {}, {}, {}
	for _, one in picked do
		local values, missed = Armoury.come_to(one.weapon, { [by] = target })
		table.insert(edits, { asset = one.weapon.id, name = one.weapon.name, values = values })
		table.insert(if missed[1] then short else names, one.weapon.name)
	end
	studio.edit_data_assets({ edits = edits })

	local about = `about {plain(math.floor(target * 10 + 0.5) / 10)} {what}`
	local more = {}
	if names[1] and short[1] then
		table.insert(more, `{Common.list_of(short)} can't go that far, so {if short[2] then "they are" else "it is"} as near as it gets.`)
	end
	table.insert(more, "Only how hard they hit changed.")
	if left[1] then
		table.insert(more, `{Common.list_of(left)} {if left[2] then "fight" else "fights"} in the holder's own style and stayed as before.`)
	end
	local first = if names[1]
		then `{Common.list_of(names)} now {if names[2] then "each come" else "comes"} to {about}.`
		else `{Common.list_of(short)} can't go as far as {about}, so {if short[2] then "they are" else "it is"} as near as it gets.`
	local after = table.concat(more, " ")
	Common.show(Common.PANEL, Common.said({}, "even", if short[1] then "warning" else "success", first, after))
	return { target = target, says = `{first} {after}` }
end
