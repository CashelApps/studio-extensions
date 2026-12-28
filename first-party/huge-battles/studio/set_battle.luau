-- Changes the battle itself: how fast it kills, how long regiments hold
-- their nerve, who leads each army, who is on whose side and which army the
-- player commands. A `feel` sets all the rules at once.
local Army = require("./army")
local Say = require("./say")
local Screens = require("./screens")
local Window = require("./window")

local FEELS = {
	classic = {
		name = "Classic", says = "Even weight on numbers, ground and nerve.",
		rules = { pace = 1, nerve = 1, flank = 1, tire = 1, height = 1, rallies = 2, breaks = 20, luck = 0.35 },
	},
	quick = {
		name = "Quick", says = "Over in two or three minutes: regiments break early and don't come back.",
		rules = { pace = 1.9, nerve = 1.5, flank = 1.2, tire = 0.6, height = 1, rallies = 1, breaks = 30, luck = 0.4 },
	},
	grim = {
		name = "Grim", says = "A long grind: tired soldiers, few routs and heavy losses.",
		rules = { pace = 0.75, nerve = 0.6, flank = 1, tire = 1.5, height = 1.2, rallies = 3, breaks = 10, luck = 0.25 },
	},
	heroic = {
		name = "Heroic", says = "Charges and flank attacks decide it, and anything may happen.",
		rules = { pace = 1.3, nerve = 1.2, flank = 1.7, tire = 0.5, height = 1.4, rallies = 4, breaks = 15, luck = 0.7 },
	},
}
local FEEL_ORDER = { "classic", "quick", "grim", "heroic" }

local NUMBERS = { "pace", "nerve", "flank", "tire", "height", "luck", "speed" }
local WHOLES = { "rallies", "breaks", "seed" }

function run(input)
	local a = input.arguments or {}
	local model = Army.read(a.level)
	Army.need_read(model)
	if not model.battle then
		Army.take_parts(model)
	end
	local settings, words = {}, {}
	local feel = Window.one_of(a.feel, FEEL_ORDER, "a feel for the battle")
	if feel then
		for key, value in FEELS[feel].rules do
			settings[key] = value
		end
		table.insert(words, `The battle is {string.lower(FEELS[feel].name)} now. {FEELS[feel].says}`)
	end
	for _, key in NUMBERS do
		settings[key] = Say.number(a[key]) or settings[key]
	end
	for _, key in WHOLES do
		settings[key] = Say.whole(a[key]) or settings[key]
	end
	for _, key in { "routes", "players_pace" } do
		if type(a[key]) == "boolean" then
			settings[key] = a[key]
		end
	end
	settings.starts = Window.one_of(a.starts, { "at_once", "on_begin" }, "a way to start")
	for army = 1, Army.MOST do
		local name = Say.given(a[`name_{army}`])
		if name and (utf8.len(name) or #name) > 40 then
			error("An army's name holds up to 40 letters.", 0)
		end
		settings[`name_{army}`] = name
		local side = Say.whole(a[`side_{army}`])
		if side and (side < 1 or side > Army.MOST) then
			error("An army's side is a number from 1 to 4. Armies with the same number fight together.", 0)
		end
		settings[`side_{army}`] = side
		settings[`plan_{army}`] = Window.one_of(a[`plan_{army}`], Window.PLAN_ORDER, "a battle plan")
	end
	local lead = Say.whole(a.lead)
	local edits = {}
	if lead then
		if lead < 1 or lead > Army.MOST then
			error("The player leads army 1, 2, 3 or 4.", 0)
		elseif #model.commanders == 0 then
			error("Nobody in this game commands an army yet. Set the battle up with a player to lead it, or put the Commander behaviour on the player's object.", 0)
		end
		local was = model.commanders[1].s.army
		if was ~= lead then
			for _, commander in model.commanders do
				table.insert(edits, Army.configure(commander.object, commander.behaviour, { army = lead }))
				commander.s.army = lead
			end
			-- The army they leave needs a general, and the new one doesn't.
			settings[`plan_{lead}`] = settings[`plan_{lead}`] or "none"
			if not settings[`plan_{was}`] and model.battle and model.battle.s[`plan_{was}`] == "none" then
				settings[`plan_{was}`] = "advance"
			end
			table.insert(words, `The player leads {Army.name(model, lead)} now.`)
		end
	end
	local changed = Army.set_battle(model, settings, edits)
	-- An army's own object is called what the army is.
	for army = 1, Army.MOST do
		local name = settings[`name_{army}`]
		local group = name and Army.look_up(model.groups[army])
		if group and group.name ~= name then
			table.insert(edits, { edit = "rename_object", object = group.id, name = name })
		end
	end
	if #edits == 0 then
		return { says = "The battle is already like that." }
	end
	if #words == 0 then
		table.insert(words, if changed then "Changed the battle's rules." else "The regiments have a battle to fight now.")
	end
	local by_hand = Screens.refresh(model, edits)
	if by_hand then
		table.insert(words, by_hand)
	end
	local said = table.concat(words, " ")
	Army.apply(edits, if feel then `Make the battle {string.lower(FEELS[feel].name)}` else "Change the battle's rules")
	Window.show(model, "success", said, "Forecast it again to see what that does.", { battle = (model.battle :: any).object })
	return { says = said }
end
