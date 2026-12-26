-- The starter-weapons tool: four Weapons that fight nothing like each other,
-- drawn by the forge in the look asked for, for a game to begin with. Each is
-- an ordinary Weapon, to reshape, rename or delete.
local Common = require("./common")
local Forge = require("./forge")
local Armoury = require("./armoury")

local given = Common.given

local STARTERS = {
	{ name = "Iron Sword", kind = "sword", wear = 0.35 },
	{ name = "Hunter's Spear", kind = "spear", cloth = "#3f6b4a", trim = "#8c8f94" },
	{ name = "Twin Fangs", kind = "dagger", curve = 0.3, single = true, made_of = "bone", trim = "#5b6066", leather = "#6b2f2a", pommel = "ring" },
	{ name = "Stone Maul", kind = "hammer", made_of = "stone", width = 0.21, thick = 0.2, wood = "#5a3d26", trim = "#6d6a63", wear = 0.6 },
}

function run(input)
	local args = input.arguments or {}
	local look = given(args.look) or "realistic"
	local had = {}
	for _, one in Armoury.all() do
		had[string.lower(one.name)] = one
	end
	local holder = if args.arm_the_player then Armoury.holder(nil) else nil
	local deep = Common.outline().deep
	local taken, edits, new, shaped = {}, {}, {}, {}
	for _, starter in STARTERS do
		if not had[string.lower(starter.name)] then
			local asked = table.clone(starter)
			asked.name, asked.look = nil, look
			local chosen = Forge.choose(asked)
			studio.show_progress({ done = #new / #STARTERS, words = `Drawing {starter.name}` })
			local ids = {
				model = if deep then Armoury.free_id(starter.name, taken) else nil,
				picture = Armoury.free_id(starter.name .. (if deep then "-picture" else ""), taken),
			}
			local more, values = Armoury.forge(chosen, starter.name, deep, ids)
			table.move(more, 1, #more, #edits + 1, edits)
			for key, value in Forge.fights(chosen) do
				values[key] = value
			end
			values.style = Forge.kind(chosen.kind).style
			table.insert(new, { kind = Armoury.KIND, name = starter.name, values = values })
			table.insert(shaped, chosen)
		end
	end
	if #new == 0 then
		error("The game has all four starter Weapons already.", 0)
	end
	studio.apply_game_edits({ edits = edits, reason = "Make the starter Weapons" })
	local made = studio.edit_data_assets({ edits = new }).assets
	local names, weapons = {}, {}
	for at, id in made do
		table.insert(names, new[at].name)
		table.insert(weapons, { id = id, name = new[at].name })
		Armoury.show_shape(id, shaped[at])
	end
	local says = `Made {Common.list_of(names)}.`
	if holder then
		-- One in its hands and the rest a button away.
		studio.apply_game_edits({ edits = Armoury.hand_over(holder, weapons[1].id), reason = `Give {holder.name} {weapons[1].name}` })
		says ..= ` {holder.name} holds {weapons[1].name}.`
		if #weapons > 1 then
			local rest = table.move(weapons, 2, #weapons, 1, {})
			local more, pressed = Armoury.carry(holder, rest)
			studio.apply_game_edits({ edits = more, reason = `Have {holder.name} carry the rest` })
			says = `{string.sub(says, 1, -2)} and carries the rest: change between them with {pressed}.`
		end
	end
	Common.show(Common.PANEL, Common.said({ weapon = weapons[1].id }, "forged", "success", says))
	return { weapons = weapons, says = says }
end
