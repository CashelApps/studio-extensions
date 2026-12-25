-- Meet a person: who one of the town's people is, by number or by chance:
-- their name, home, job and day, and what they would say of their life.

local game = require("./cashel/game")
local say = require("./core/say")
local town = require("./core/town")

function run(input)
	game.needs_3d()
	local args = input.arguments or {}
	local now = game.town()
	if now == nil then
		error("Nobody lives in this town yet. Bring it to life first.", 0)
	end
	local number = args.number
	if number == nil then
		number = studio.random(now.people)
		if number == args.after then
			number = number % now.people + 1
		end
	end
	local person = game.townsperson(number)
	if person == nil then
		error(string.format("The town has no person %d: they are numbered from 1 to %d.", number, now.people), 0)
	end
	local named = {}
	local function place(id)
		if id == nil then
			return nil
		end
		if named[id] == nil then
			local object = game.object(id)
			named[id] = object and object.name or id
		end
		return named[id]
	end
	local with = table.concat(person.with, ", ")
	if person.more > 0 then
		with = if with == "" then say.some(person.more, "other") else string.format("%s and %d more", with, person.more)
	end
	local day = {}
	for _, block in ipairs(person.day) do
		table.insert(day, { from = town.clock(block.from), doing = block.doing, at = place(block.at) or "" })
	end
	local name = person.name or string.format("Person %d", number)
	return {
		says = if #person.says > 0 then table.concat(person.says, " ") else name .. " lives here.",
		number = number,
		name = name,
		home = place(person.places.home) or "Nowhere",
		work = place(person.places.work) or "Nowhere",
		with = if with == "" then "Nobody" else with,
		day = day,
	}
end
