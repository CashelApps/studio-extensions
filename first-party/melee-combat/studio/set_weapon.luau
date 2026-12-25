-- The set-weapon tool: gives a Weapon the numbers a person reads off the
-- fight. They say how much a blow should take, how many blows a second, how
-- far it should reach or how far it should throw, and the tool works out the
-- power, pace, reach and knock back that come to it. The table on the Compare
-- weapons page sends it each cell that is changed.
local Common = require("./common")
local Armoury = require("./armoury")

local plain = Common.Core.plain
local given = Common.given

-- What a cell or an argument may set, as the table names it.
local SETS = { "damage", "swings", "per_second", "reach", "throws" }

function run(input)
	local args = input.arguments or {}
	local row = if type(args.row) == "table" then args.row else {}
	local weapon = Armoury.need(given(row.id) or Armoury.meant(input))
	local asked = { name = given(args.name) }
	for _, field in SETS do
		asked[field] = tonumber(args[field])
	end
	if given(args.field) then
		if args.field ~= "name" and not table.find(SETS, args.field) then
			error(`A Weapon's {args.field} isn't set here. Say {Common.list_of(SETS, "or")}.`, 0)
		end
		asked[args.field] = if args.field == "name" then given(args.value) else tonumber(args.value)
	end
	if next(asked) == nil then
		error("Say what to set: a name, damage, swings, per_second, reach or throws.", 0)
	end

	local values, short = Armoury.come_to(weapon, asked)
	local name = asked.name or weapon.name
	studio.edit_data_assets({ edits = { { asset = weapon.id, name = name, values = values } } })
	local all = table.clone(weapon.values)
	for key, value in values do
		all[key] = value
	end
	local now = Armoury.row({ id = weapon.id, name = name, values = all })
	return {
		weapon = weapon.id,
		row = now,
		says = `{name}: {Armoury.words(now)}, throws {plain(now.throws)} m.{if short[1] then ` That is as near as it goes for its {Common.list_of(short)}.` else ""}`,
	}
end
