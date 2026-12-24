-- Keeps the design on the page to use again, or forgets a kept one.

local kit = require("./shared")
local Dock = require("./dock")
local saved = require("./saved")
local Hulls = require("game/hulls")

function run(input)
	local args = input.arguments
	local forget = args.forget or (args.row and args.row.name)
	if forget then
		if not saved.forget(forget) then
			error(`There is no saved design called {forget}.`, 0)
		end
		return { says = `{forget} is forgotten. Boats already built to it stay.` }
	end
	local d = kit.design(args, Dock)
	local name = string.match(args.name or "", "^%s*(.-)%s*$")
	if name == "" then
		name = Hulls.KINDS[d.kind].label
	end
	name = string.sub(name, 1, 40)
	local again = saved.keep(name, Hulls.write(d))
	return { says = if again then `{name} is saved in place of the one before.` else `{name} is saved, on the Boats page.`, design = Hulls.write(d) }
end
