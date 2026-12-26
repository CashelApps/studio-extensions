-- What the Attacks page says of the attack its fields hold now, saved or not:
-- how long each part of it lasts, whether a player can get out, and what the
-- rules say is wrong with it. The page's live view plays it.
local Book = require("./book")
local Game = require("./game")
local Rules = require("../game/rules")
local View = require("./view")
local Window = require("./window")

local LEVELS = {
	unfair = { tone = "error", word = "Unfair" }, warn = { tone = "warning", word = "Look at this" }, tip = { tone = "info", word = "Tip" },
}

local function hundredth(v)
	return math.floor(v * 100 + 0.5) / 100
end

function run()
	local found = Game.book()
	local state = Game.window()
	local at = Window.picked(found.book, state)
	local fighter = found.book.fighters[at.fighter]
	-- With no attack yet the window shows nothing of this, but every name it
	-- could show is still answered.
	local there = fighter ~= nil and at.attack_at > 0
	fighter = fighter or Rules.fighter({}, "fighter")
	-- The fields count as they stand. Where the book moved on behind them,
	-- they say what was, so the book's own attack is shown.
	local attack = fighter.attacks[at.attack_at] or Rules.attack({})
	local fits = Window.fits(found.book, state)
	if there and fits then
		local draft = Window.draft("a", state)
		draft.id = attack.id
		attack = Rules.attack(draft)
	end
	local player = Window.player(Game.look(), state)
	local usual = View.usual(attack)
	local far = type(state.v_far) == "number" and state.v_far or usual
	local dodges = state.v_player ~= "stands"
	local played = View.play(attack, player, far, dodges)
	local given, need = Rules.dodge(attack, player)
	local ends = played.strikes + attack.strike
	local timing = {
		{ part = "Warning", seconds = hundredth(attack.warn) },
		{ part = attack.count > 1 and "Strikes" or "Strike", seconds = hundredth(ends - attack.warn) },
		{ part = "Open to hits", seconds = hundredth(attack.rest) },
	}
	local spare = given - need
	local verdict, tone
	if attack.damage <= 0 then
		verdict, tone = "It does no damage.", "neutral"
	elseif spare < -1e-6 then
		verdict, tone = `Nobody gets out: it takes {Rules.tidy(need)} s and there are {Rules.tidy(given)} s.`, "error"
	elseif need <= 0 then
		verdict, tone = "Standing still in the middle is safe.", "success"
	elseif spare < 0.15 then
		verdict, tone = `Only just: {Rules.tidy(spare)} s to spare.`, "warning"
	else
		verdict, tone = `A player gets out with {Rules.tidy(math.floor(spare * 100 + 0.5) / 100)} s to spare.`, "success"
	end

	-- What the rules say of this attack as it is shown.
	local sheet = Book.copy(fighter)
	sheet.attacks[at.attack_at] = there and attack or nil
	local worst
	for _, one in ipairs(there and Rules.check(sheet, player) or {}) do
		if one.attack == at.attack_at then
			worst = one
			break
		end
	end
	local level = worst and LEVELS[worst.level]
	-- Which of its numbers this shape uses, for the fields to show.
	local shape, place, several = attack.shape, attack.at, attack.count > 1
	local reaching = shape == "cone" or shape == "line" or shape == "shot"
	local has = {
		radius = shape ~= "line" and shape ~= "cross", inner = shape == "ring", angle = shape == "cone",
		length = shape == "line" or shape == "cross" or shape == "shot", width = shape == "line" or shape == "cross", speed = shape == "shot",
		lock = place ~= "self" or shape == "shot", several = several, spread = several and not reaching and place ~= "target",
		fan = reaching and place ~= "self" and (several or place == "around"),
	}
	return {
		says = "", has = has, there = there, none = not there, name = there and attack.name or "", fighter = fighter.name, describe = Rules.describe(attack),
		timing = timing, usual = usual,
		verdict = verdict, tone = tone,
		outcome = played.hit and (dodges and "Hit, even walking out" or "Hit") or (dodges and "Got out" or "Missed"),
		outcome_tone = played.hit and (dodges and "error" or "warning") or "success",
		fault = worst ~= nil, fault_what = worst and worst.what or "", fault_fix = worst and worst.fix or "",
		fault_tone = level and level.tone or "info", fixable = worst ~= nil and #worst.set > 0,
		fits = fits, unsaved = there and fits and Window.changed("a", Window.draft("a", state), fighter.attacks[at.attack_at]),
	}
end
