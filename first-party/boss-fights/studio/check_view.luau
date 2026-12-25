-- What the Check page shows: everything wrong with the game's fights, worst
-- first, and the player they are checked for.
local Findings = require("./findings")
local Game = require("./game")
local Rules = require("../game/rules")
local Window = require("./window")

local TONES = { unfair = "error", warn = "warning", tip = "info" }
local MOST = 24

-- Where a finding is put right, by what it is about.
local function page(one)
	if one.phase ~= "" then
		return "phases"
	elseif one.attack ~= "" then
		return "attacks"
	elseif one.rule == "no_bar" then
		return "bar"
	elseif one.rule == "no_arena" or one.rule == "lost_arena" or one.rule == "lost_gate" then
		return "arena"
	elseif one.fighter ~= "" then
		return "fighters"
	elseif one.fight ~= "" then
		return "fights"
	end
	return ""
end

function run()
	local look, state = Game.look(), Game.window()
	local book, raw = Window.now(state)
	local found = Findings.list(look, { raw = raw, book = book, problems = Game.book().problems }, state)
	local count = Findings.count(found)
	local list, fixes = {}, 0
	for i, one in ipairs(found) do
		if one.fixable and one.level ~= "tip" then
			fixes += 1
		end
		if i <= MOST then
			local at = page(one)
			list[i] = {
				id = one.id, tone = TONES[one.level], word = one.word, title = one.title, what = one.what, fix = one.fix, fixable = one.fixable,
				page = at, shows = at ~= "", fight = one.fight, fighter = one.fighter, attack = one.attack, phase = one.phase,
			}
		end
	end
	local player, theirs = Window.player(look, state)
	local some = #book.fighter_ids > 0
	local headline, line, tone
	if not some then
		headline, line, tone = "Nothing to check yet", "Make a fight first.", "info"
	elseif count.unfair > 0 then
		headline = count.unfair == 1 and "One thing is unfair or broken" or count.unfair .. " things are unfair or broken"
		line, tone = "A player would lose to these through no fault of their own, or the fight wouldn't work.", "error"
	elseif count.warn > 0 then
		headline = count.warn == 1 and "One thing is worth a look" or count.warn .. " things are worth a look"
		line, tone = "Nothing is unfair. These may still not be what you meant.", "warning"
	else
		headline, line, tone = "Every attack can be dodged", "Each warning leaves this player time to get out, and the scene has all a fight needs.", "success"
	end
	local own = state.y_own == true
	return {
		says = "", some = some, list = list, none = #found == 0, headline = headline, line = line, tone = tone,
		unfair = count.unfair, warn = count.warn, tip = count.tip, any_fix = fixes > 0, fixes = fixes == 1 and "Fix it" or `Fix all {fixes}`,
		left_out = #found > MOST, more = `{#found - MOST} more show once these are put right.`,
		speed = Rules.tidy(math.floor(player.speed * 10 + 0.5) / 10) .. " m/s", health = tostring(math.floor(player.health + 0.5)),
		react = Rules.tidy(player.react) .. " s",
		from = own and "The numbers you gave" or theirs.speed and "Read from this game's player" or #look.players == 0 and "The game has no player yet"
			or "Your player's speed couldn't be read, so 5 m/s is taken",
		sure = own or theirs.speed ~= nil, unsure = not own and theirs.speed == nil,
	}
end
