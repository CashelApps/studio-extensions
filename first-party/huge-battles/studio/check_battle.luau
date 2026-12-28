-- Says what would stop or spoil the battle before a playtest or a publish.
-- A game with no battle is left alone.
local Army = require("./army")
local Scene = require("./scene")
local Window = require("./window")

function run(_input)
	local findings = {}
	local first = Army.read()
	for _, model in Army.others(first, function()
		return true
	end) do
		if not model.battle and #model.regiments == 0 then
			continue
		end
		local where = if #model.levels > 1 then `{Scene.name(model.scene)}: ` else ""
		for i, problem in Window.problems(model) do
			if i > 8 or #findings >= 16 then
				break
			end
			table.insert(findings, { rule = problem.rule, cause = `{where}{problem.title}.`, suggestion = problem.text })
		end
	end
	return { findings = findings }
end
