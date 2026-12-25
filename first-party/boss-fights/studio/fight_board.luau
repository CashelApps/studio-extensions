-- What the Boss Fights window shows of the encounter book and the scene: the
-- fights, the fighters, the attacks and phases of the one picked, and what
-- was changed in its fields and isn't saved.
local Bar = require("./bar")
local Game = require("./game")
local Rules = require("../game/rules")
local View = require("./view")
local Window = require("./window")

local tidy = Rules.tidy

-- How a role reads: its word, its icon and the colour of its badge.
local ROLES = {
	boss = { word = "Boss", icon = "flame", tone = "red" },
	elite = { word = "Elite", icon = "star", tone = "purple" },
	soldier = { word = "Soldier", icon = "shield", tone = "blue" },
	shooter = { word = "Shooter", icon = "focus", tone = "teal" },
	helper = { word = "Helper", icon = "paw", tone = "neutral" },
}
-- The icon beside an attack in the list, by the shape it marks out.
local SHAPES = { circle = "sphere", ring = "aperture", cone = "waves", line = "minus", cross = "plus", shot = "focus" }
local STARTS = {
	enter = "It starts as a player walks in.", at_once = "It starts as the game begins.", asked = "It waits until a script or another plugin starts it.",
}

local function many(n, one, more)
	return n .. " " .. (n == 1 and one or more or one .. "s")
end

-- Who fights in a fight: one record for each kind in each wave, or for each
-- kind that stands there from the start.
local function comes(book, id, fight, placed)
	local out = {}
	for w, wave in ipairs(fight.waves) do
		for i, call in ipairs(wave) do
			out[#out + 1] = { wave = w, first = i == 1, fighter = call.fighter, count = call.count }
		end
	end
	if #out == 0 then
		local at = {}
		for _, one in ipairs(placed) do
			local sheet = one.settings.sheet or ""
			if not one.template and one.settings.fight == id and book.fighters[sheet] then
				if not at[sheet] then
					out[#out + 1] = { wave = 0, first = #out == 0, fighter = sheet, count = 0 }
					at[sheet] = out[#out]
				end
				at[sheet].count += 1
			end
		end
	end
	return out
end

-- The most fighters of a kind that a player meets at one time.
local function most_at_once(book, list, wanted)
	local by, most = {}, 0
	for _, one in ipairs(list) do
		local sheet = book.fighters[one.fighter]
		if sheet and (sheet.role == "shooter") == wanted then
			by[one.wave] = (by[one.wave] or 0) + one.count
			most = math.max(most, by[one.wave])
		end
	end
	return most
end

local function fight_line(book, list, fight)
	local total, lead = 0, nil
	for _, one in ipairs(list) do
		total += one.count
		local sheet = book.fighters[one.fighter]
		lead = lead or (sheet and (sheet.role == "boss" or sheet.role == "elite") and sheet)
	end
	if total == 0 then
		return "Nobody fights here yet"
	elseif #fight.waves > 0 then
		return many(#fight.waves, "wave") .. ", " .. many(total, "fighter")
	elseif total == 1 and lead then
		return many(#lead.attacks, "attack") .. (#lead.phases > 1 and ", " .. many(#lead.phases, "phase") or "")
	end
	return many(total, "fighter")
end

-- Whether a boss leads a fight.
local function led_by_boss(book, list)
	for _, one in ipairs(list) do
		local sheet = book.fighters[one.fighter]
		if sheet and sheet.role == "boss" then
			return true
		end
	end
	return false
end

local function phase_line(book, phase, first)
	local says = {}
	local function times(value, more, less)
		if math.abs(value - 1) > 0.005 then
			says[#says + 1] = value > 1 and "×" .. tidy(value) .. " " .. more or "×" .. tidy(value) .. " " .. (less or more)
		end
	end
	times(phase.speed, "walking")
	times(phase.damage, "damage")
	times(phase.pace, "pace")
	if phase.roar > 0 and not first then
		says[#says + 1] = tidy(phase.roar) .. " s roar"
	end
	local called = book.fighters[phase.call]
	if called and phase.count > 0 then
		says[#says + 1] = "calls " .. phase.count .. " × " .. called.name
	end
	return #says > 0 and table.concat(says, ", ") or first and "How it starts" or "No faster or stronger than before"
end

function run()
	local look = Game.look()
	local found, state = Game.book(), Game.window()
	local book = found.book
	local unsaved, at = Window.unsaved(book, state)
	local placed = Game.placed(Game.FIGHTER)
	local fight, fighter = book.fights[at.fight], book.fighters[at.fighter]
	local bar, bar_at = Bar.of(Game.hud())

	local fights, picked_list = {}, {}
	for _, id in ipairs(book.fight_ids) do
		local one = book.fights[id]
		local list = comes(book, id, one, placed)
		if id == at.fight then
			picked_list = list
		end
		local row = {
			id = id, name = one.name, line = fight_line(book, list, one), icon = led_by_boss(book, list) and "flame" or "users", arena = Game.arena(id) ~= nil,
			variant = id == at.fight and "blue" or "default",
		}
		fights[#fights + 1] = row
	end

	local arena = at.fight ~= "" and Game.arena(at.fight) or nil
	local shown = {
		there = fight ~= nil, name = fight and fight.name or "", line = "", standing = false, waves = 0, full = false,
		arena = arena ~= nil, no_arena = fight ~= nil and arena == nil, arena_line = "", turns_line = "", alone = false,
	}
	local come = {}
	if fight then
		local n = #fight.waves
		local near, far = most_at_once(book, picked_list, false), most_at_once(book, picked_list, true)
		shown.line = fight_line(book, picked_list, fight)
		shown.standing, shown.waves, shown.full = n == 0, n, n >= Rules.MOST_WAVES
		shown.next = n + 1
		shown.alone = near + far <= 1
		shown.arena_line = arena and STARTS[arena.settings.starts or "enter"] or ""
		for _, one in ipairs(picked_list) do
			local sheet = book.fighters[one.fighter]
			local role = ROLES[sheet and sheet.role or "soldier"]
			come[#come + 1] = {
				id = one.wave .. "/" .. one.fighter, wave = one.wave, head = one.first and (one.wave > 0 and "Wave " .. one.wave or "Stands in the arena") or "",
				first = one.first, fighter = one.fighter, name = sheet and sheet.name or one.fighter, count = one.count, times = "× " .. one.count,
				icon = role.icon, role = role.word, tone = role.tone, comes = one.wave > 0,
			}
		end
		-- The fields count as they stand, so the drawing follows them.
		local said = unsaved.fits and Window.draft("g", state) or {}
		local draft = { turns = said.turns or fight.turns, far_turns = said.far_turns or fight.far_turns }
		shown.turns = View.turns(draft, near, far)
		if near + far == 0 then
			shown.turns_line = "Bring somebody in to see who attacks when."
		elseif near + far == 1 then
			shown.turns_line = "One fighter alone never waits."
		else
			local turns = math.min(draft.turns, near)
			shown.turns_line = near == 0 and "" or turns >= near and "All " .. near .. " attack at once." or turns .. " of " .. near .. " attack at once. The rest circle and wait for their turn."
			if far > 0 then
				local shoot = math.min(draft.far_turns, far)
				shown.turns_line ..= (near > 0 and " " or "") .. (shoot == 0 and "Shooters wait for a turn like the others." or shoot .. " more may shoot from far off.")
			end
		end
	else
		shown.turns = View.turns(Rules.plain_fight(), 0, 0)
	end

	local stands = {}
	for _, one in ipairs(placed) do
		if not one.template then
			local sheet = one.settings.sheet or ""
			stands[sheet] = (stands[sheet] or 0) + 1
		end
	end
	local fighters = {}
	for _, id in ipairs(book.fighter_ids) do
		local one = book.fighters[id]
		local role = ROLES[one.role]
		fighters[#fighters + 1] = {
			id = id, name = one.name, role = role.word, icon = role.icon, tone = role.tone, tint = role.tone == "neutral" and "muted" or role.tone,
			line = role.word .. ", " .. one.health .. " health, " .. many(#one.attacks, "attack"),
			variant = id == at.fighter and "blue" or "default",
		}
	end

	local who = {
		there = fighter ~= nil, name = "", role = "", tone = "neutral", icon = "user", line = "", health = 0, placed_line = "", placed = false,
		attacks = 0, rows = "few", full = false, phases = 0, phases_full = false, none = fighter ~= nil and #fighter.attacks == 0,
	}
	local attacks, phases, uses = {}, {}, {}
	local plain = fighter or Rules.fighter({}, "fighter")
	if fighter then
		local role = ROLES[fighter.role]
		who.rows = #fighter.attacks <= 4 and "few" or #fighter.attacks <= 8 and "some" or "many"
		local n = stands[at.fighter] or 0
		who.name, who.role, who.tone, who.icon = fighter.name, role.word, role.tone, role.icon
		who.line = fighter.health .. " health, " .. many(#fighter.attacks, "attack") .. (#fighter.phases > 1 and ", " .. many(#fighter.phases, "phase") or "")
		who.placed = n > 0
		who.placed_line = n > 0 and (n == 1 and "One stands in the scene." or n .. " stand in the scene.")
			or fighter.object ~= "" and "It comes in with a wave or a call." or "It isn't in the scene yet."
		who.health, who.attacks, who.phases = fighter.health, #fighter.attacks, #fighter.phases
		who.full, who.phases_full = #fighter.attacks >= Rules.MOST_ATTACKS, #fighter.phases >= Rules.MOST_PHASES
		for i, one in ipairs(fighter.attacks) do
			attacks[i] = {
				id = one.id, name = one.name, icon = SHAPES[one.shape] or "bolt", line = tidy(one.warn) .. " s warning, " .. one.damage .. " damage",
				when = "From " .. tidy(one.near) .. " to " .. tidy(one.far) .. " m" .. (one.weight <= 0 and ", only in a combo" or ""),
				variant = one.id == at.attack and "blue" or "default",
			}
			local used = Rules.used_in(one, at.phase_at)
			uses[i] = { id = one.id, name = one.name, used = used and "Used" or "Not used", tone = used and "success" or "neutral", line = attacks[i].line }
		end
		for i, one in ipairs(fighter.phases) do
			local n_used = 0
			for _, attack in ipairs(fighter.attacks) do
				n_used += Rules.used_in(attack, i) and 1 or 0
			end
			phases[i] = {
				id = tostring(i), name = one.name ~= "" and one.name or "Phase " .. i, line = phase_line(book, one, i == 1),
				from = i == 1 and "From full health" or "From " .. math.floor(one.at * 100 + 0.5) .. "% health", attacks = many(n_used, "attack"),
				variant = i == at.phase_at and "blue" or "default",
			}
		end
	end
	-- What always follows an attack, and whom a phase calls, by their names.
	local attack = fighter and fighter.attacks[at.attack_at]
	local follows = attack and fighter.attacks[Window.index(fighter, state.a_next) or 0]
	local called = book.fighters[state.p_call or ""]

	local warning = Game.object(Game.WARNING, {})
	local _, dressed = Game.carries(warning and Game.node(warning), Game.MARK)
	return {
		says = "", ready = Game.ready(look), not_ready = not Game.ready(look), some = #fights > 0, none = #fights == 0, nobody = #fighters == 0,
		fights = fights, fight = shown, comes = come, fighters = fighters, fighter = who, attacks = attacks, phases = phases, uses = uses,
		reach = View.reaches(plain, at.attack), health = View.health(plain, at.phase_at),
		next_name = follows and follows.name or "Nothing", next_there = follows ~= nil,
		phase_name = phases[at.phase_at] and phases[at.phase_at].name or "",
		call_name = called and called.name or "Nobody", call_there = called ~= nil,
		first_phase = at.phase_at <= 1, later_phase = at.phase_at > 1,
		bar = { there = bar ~= nil, none = bar == nil, look = bar or "", place = bar_at or "", line = bar and "On the HUD, at the " .. (bar_at or "top") or "Not on the HUD yet" },
		warnings = { look = dressed and dressed.look or "clean" },
		unsaved = { any = unsaved.any, a = unsaved.a, f = unsaved.f, g = unsaved.g, p = unsaved.p, stale = not unsaved.fits and (#fights > 0 or #fighters > 0) },
	}
end
