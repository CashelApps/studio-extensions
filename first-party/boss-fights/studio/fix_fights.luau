-- Puts right what the checks found: one finding, one fighter's, or everything
-- that has a fix.
local Findings = require("./findings")
local Game = require("./game")
local Window = require("./window")

function run(input)
	local args = input.arguments or {}
	local look = Game.look()
	local raw, book, kept = Window.drafted(input)
	local found = { raw = raw, book = book, problems = Game.book().problems }
	local which, fighter, attack, tips = Game.given(args.which), Game.given(args.fighter), Game.given(args.attack), args.tips == true
	local edits, done, fixed, left, bar = {}, {}, {}, 0, nil
	for _, one in ipairs(Findings.list(look, found)) do
		local wanted = which and one.id == which or not which and (not fighter or one.fighter == fighter) and (not attack or one.attack == attack) and (tips or one.level ~= "tip")
		if wanted and one.mend then
			if #edits == 0 and #fixed == 0 then
				Game.take_parts(look)
			end
			bar = Findings.mend(edits, look, raw, book, one, done) or bar
			fixed[#fixed + 1] = one
		elseif wanted then
			left += 1
		end
	end
	if #fixed == 0 then
		if which then
			error("That is put right already, or it needs you to choose. Look at the Check page again.", 0)
		end
		return { says = left > 0 and `Nothing here has a fix of its own: {left} {left == 1 and "thing needs" or "things need"} you to choose.` or "Nothing needs fixing.", fixed = 0 }
	end
	Window.apply({ raw = raw, edits = edits, fresh = #kept > 0, reason = "Boss Fights: " .. (#fixed == 1 and "fix " .. fixed[1].title or "fix " .. #fixed .. " things"), bar_look = bar })
	local lines = {}
	for i = 1, math.min(#fixed, 4) do
		lines[i] = fixed[i].title .. ": " .. string.gsub(string.lower(string.sub(fixed[i].fix, 1, 1)) .. string.sub(fixed[i].fix, 2), "%.$", "")
	end
	return {
		says = (#kept > 0 and "Saved " .. Game.list(kept) .. ". " or "") .. (#fixed == 1 and "Fixed " or `Fixed {#fixed} things. `) .. table.concat(lines, "; ") .. (#fixed > 4 and "; and more" or "") .. "."
			.. (left > 0 and ` {left} {left == 1 and "thing needs" or "things need"} you to choose.` or ""),
		fixed = #fixed,
	}
end
