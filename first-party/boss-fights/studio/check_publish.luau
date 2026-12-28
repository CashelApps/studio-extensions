-- Before a game is published: everything but the tips.
local Findings = require("./findings")

function run()
	return { findings = Findings.brief({ unfair = true, warn = true }) }
end
