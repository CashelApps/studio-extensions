-- Says what would stop or spoil the battle before a playtest or a publish.
-- A game with no battle is left alone.
local Army = require("./army")
local Window = require("./window")

function run(_input)
	local findings = {}
	local model = Army.read()
	if not model.battle and #model.regiments == 0 then
		return { findings = findings }
	end
	for i, problem in Window.problems(model) do
		if i > 8 then
			break
		end
		table.insert(findings, { rule = problem.rule, cause = `{problem.title}.`, suggestion = problem.text })
	end
	return { findings = findings }
end
