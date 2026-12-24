-- After each change of the game: only what stops a fight from working or
-- can't be dodged.
local Findings = require("./findings")

function run()
	return { findings = Findings.brief({ unfair = true }) }
end
