-- What is wrong with a game's fights, worst first, and the change that puts
-- each right: what a player would call unfair, and what the scene lacks for a
-- fight to work at all.
local Bar = require("./bar")
local Book = require("./book")
local Figures = require("./figures")
local Game = require("./game")
local Places = require("./places")
local Rules = require("../game/rules")
local Window = require("./window")

local Findings = {}

local ORDER = { unfair = 1, warn = 2, tip = 3 }
-- What each level is called where a person reads it.
Findings.WORDS = { unfair = "Fix this", warn = "Look at this", tip = "Tip" }

local function sorted(map)
	local ids = {}
	for id in pairs(map) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	return ids
end

-- What is left of a placed fighter that wasn't there with it: things it holds
-- that would stay behind once it is beaten, and the plain body the tools gave
-- it under a model or a picture of its own.
local function left_over(say, one)
	local held = Figures.holds(one.id)
	local bind = type(one.node) == "table" and type(one.node.bind) == "table" and one.node.bind or {}
	local at = { title = one.name, object = one.id, fighter = one.settings.sheet or "" }
	local plain, rest = {}, {}
	for _, id in ipairs(held) do
		local list = string.find(string.sub(id, #one.id + 1), "^%-part%-%d+$") and plain or rest
		list[#list + 1] = id
	end
	local body = one.settings.body or "none"
	if bind.sprite and body ~= "none" or bind.model and #plain > 0 then
		say("warn", "plain_body", at, one.name .. " has " .. (bind.model and "a model" or "a picture") .. " of its own, and its plain body shows with it.",
			bind.model and "Take the plain body away and stand it on its feet." or "Take the plain body away.", {
				kind = "plain", object = one.id, behaviour = one.behaviour, drop = bind.model and plain or {},
				parts = one.template and "" or Figures.parts_text(one.id, bind.model and rest or held),
			})
		return
	end
	local _, health = Game.carries(one.node, "health")
	if one.template or #held == 0 or health and health.when_out == "stay" then
		return
	end
	local listed = Figures.parts_listed(one.id, one.settings.parts)
	local missed = 0
	for _, id in ipairs(held) do
		missed += listed[id] and 0 or 1
	end
	-- The list has room for some two hundred, so what it already says is as good
	-- as it gets.
	local parts = Figures.parts_text(one.id, held)
	if missed > 0 and parts ~= one.settings.parts then
		say("warn", "left_behind", at,
			one.name .. " holds " .. (missed == 1 and "a thing that would hang" or missed .. " things that would hang") .. " in the air once it is beaten.",
			"Let " .. (missed == 1 and "it" or "them") .. " leave with it.",
			{ kind = "parts", object = one.id, behaviour = one.behaviour, parts = parts })
	end
end

-- Every finding of the open game. `state` is what the window holds, for the
-- player's own numbers; {} reads them from the game. `levels` are those
-- asked for, or nil for all, so a check that runs after every edit looks no
-- further than it has to.
function Findings.list(look, found, state, levels)
	local book = found.book
	local out = {}
	local function say(level, rule, at, what, fix, mend)
		local one = {
			level = level, word = Findings.WORDS[level], rule = rule, what = what, fix = fix or "", mend = mend,
			fixable = mend ~= nil, fight = at.fight or "", fighter = at.fighter or "", attack = at.attack or "",
			phase = at.phase or "", object = at.object or "", title = at.title or "", place = #out + 1,
		}
		-- The same finding keeps its id while anything else changes.
		one.id = table.concat({ rule, one.fight, one.fighter, one.attack, one.phase, one.object }, "/")
		out[#out + 1] = one
	end

	for i, one in ipairs(found.problems) do
		if i <= 6 then
			say("unfair", "book", { title = "The encounter book" }, one.where .. " " .. one.what .. ".", "Put it right in modules/encounters.")
		end
	end
	if #book.fight_ids == 0 and #book.fighter_ids == 0 then
		return out
	end

	-- The players.
	local player, theirs = Window.player(look, state)
	if #look.players == 0 then
		say("unfair", "no_player", { title = "The player" }, "The game has no player, so a fight has nobody to fight.", "Give the game a player first.")
	elseif theirs.has_health == false then
		say("unfair", "no_health", { title = "The player" }, "The player has no health, so no strike means anything.",
			"Give every player 100 health.", { kind = "health" })
	end

	-- The scene.
	local placed, stands, standing = Game.placed(Game.FIGHTER), {}, {}
	for _, one in ipairs(placed) do
		local sheet, fight = one.settings.sheet or "", one.settings.fight or ""
		if not book.fighters[sheet] then
			say("unfair", "no_sheet", { title = one.name, object = one.id },
				one.name .. " fights as " .. (sheet ~= "" and sheet or "nobody") .. ", which the book doesn't have.",
				"Pick its fighter again with Place a fighter, or take the object out.")
		elseif not one.template then
			stands[sheet] = true
			standing[#standing + 1] = { fighter = sheet, fight = book.fights[fight] and fight or "" }
			if fight ~= "" and not book.fights[fight] then
				say("warn", "no_fight", { title = one.name, object = one.id, fighter = sheet },
					one.name .. " waits for a fight the book doesn't have, so it never wakes.",
					"Let it fight whoever it sees.", { kind = "loose", object = one.id, behaviour = one.behaviour })
			elseif fight ~= "" then
				stands["fight:" .. fight] = true
			end
		end
	end
	if not levels or levels.warn then
		for i, one in ipairs(placed) do
			if i <= 24 and one.node and one.behaviour then
				left_over(say, one)
			end
		end
	end
	local leads = false
	for _, id in ipairs(book.fight_ids) do
		local fight = book.fights[id]
		local arena = Game.arena(id)
		local at = { title = fight.name, fight = id }
		if #fight.waves == 0 and not stands["fight:" .. id] then
			say("unfair", "nobody", at, "Nobody fights in " .. fight.name .. ".", "Give it a wave, or place a fighter for it.")
		elseif not arena then
			say(#fight.waves > 0 and "unfair" or "warn", "no_arena", at,
				fight.name .. " has no arena, so " .. (#fight.waves > 0 and "its waves never come." or "nothing starts it."),
				"Make it one.", { kind = "arena" })
		end
	end
	local copied = Book.copied(book, standing)
	for _, id in ipairs(sorted(copied)) do
		local sheet = book.fighters[id]
		if sheet.object == "" or not Game.exists(sheet.object) then
			say("unfair", "no_copy", { title = sheet.name, fight = copied[id], fighter = id },
				"There is no " .. sheet.name .. " in the scene to copy, so none come in.", "Make one, kept out of play.",
				{ kind = "copies", who = copied })
		end
	end
	for _, one in ipairs(Game.placed(Game.ARENA)) do
		local fight = one.settings.fight or ""
		if not book.fights[fight] then
			say("warn", "lost_arena", { title = one.name, object = one.id },
				one.name .. " is for a fight the book doesn't have.", "Take it out, or give it a fight in its settings.",
				{ kind = "drop_arena", object = one.id })
		end
		local lost = {}
		for gate in string.gmatch(one.settings.gates or "", "[^%s,]+") do
			if #lost < 3 and not Game.exists(gate) then
				lost[#lost + 1] = gate
			end
		end
		if #lost > 0 then
			say("warn", "lost_gate", { title = one.name, object = one.id, fight = fight },
				"The gate " .. Game.list(lost) .. " of " .. one.name .. " is gone, so the arena doesn't shut there.",
				"Make the arena anew.", book.fights[fight] and { kind = "arena" } or nil)
		end
	end

	-- What each fighter does to a player.
	for _, id in ipairs(book.fighter_ids) do
		local sheet = book.fighters[id]
		leads = leads or sheet.role == "boss" or sheet.role == "elite"
		for _, one in ipairs(Rules.check(sheet, player)) do
			local attack = sheet.attacks[one.attack]
			say(one.level, one.rule, {
				title = attack and sheet.name .. ": " .. attack.name or sheet.name, fighter = id, attack = attack and attack.id or "",
				phase = one.phase > 0 and tostring(one.phase) or "",
			}, one.what, one.fix, attack and #one.set > 0 and { kind = "attack", set = one.set } or nil)
		end
		for i, phase in ipairs(sheet.phases) do
			if phase.loops then
				local whom = phase.call == id and "more of itself" or book.fighters[phase.call].name .. ", who can call it back"
				say("tip", "call_round", { title = sheet.name, fighter = id, phase = tostring(i) }, sheet.name .. " calls in " .. whom .. ".",
					"Nothing to do: those called in don't call again, so the fight still ends.")
			end
		end
	end
	if leads and not Bar.of(Game.hud()) then
		say("tip", "no_bar", { title = "The boss bar" }, "There is a boss but no boss bar on the screen.", "Add one.", { kind = "bar" })
	elseif leads and not Game.lettered() then
		say("warn", "no_font", { title = "The boss bar" }, "The game has no font yet, so the bar can't show the boss's name.",
			"Add a font in Screens, or ask the assistant for one that suits the bar.")
	end

	table.sort(out, function(a, b)
		if ORDER[a.level] ~= ORDER[b.level] then
			return ORDER[a.level] < ORDER[b.level]
		end
		return a.place < b.place
	end)
	return out
end

-- The findings of some levels as the Studio's own checks tell them.
function Findings.brief(levels)
	local ok, found = pcall(Game.book)
	if not ok then
		return { { rule = "book", cause = "The encounter book can't be read.", suggestion = "Put modules/encounters right, or undo the last change to it." } }
	end
	local out = {}
	if not found.there then
		return out
	end
	for _, one in ipairs(Findings.list(Game.look(), found, {}, levels)) do
		if levels[one.level] and #out < 8 then
			out[#out + 1] = { rule = one.rule, cause = string.sub(one.title .. ": " .. one.what, 1, 300), suggestion = string.sub(one.fix ~= "" and one.fix or "Open Boss Fights and look at its Check page.", 1, 300) }
		end
	end
	return out
end

-- How many there are of each level.
function Findings.count(list)
	local n = { unfair = 0, warn = 0, tip = 0 }
	for _, one in ipairs(list) do
		n[one.level] += 1
	end
	return n
end

-- Puts one finding right in `raw` and `edits`. `done` holds what this change
-- has made already. It answers the look a missing boss bar gets.
function Findings.mend(edits, look, raw, book, one, done)
	local mend = one.mend
	if mend.kind == "attack" then
		local sheet = raw.fighters[one.fighter]
		local at = Window.index(book.fighters[one.fighter], one.attack)
		for _, set in ipairs(mend.set) do
			sheet.attacks[at][set.key] = set.value
		end
		sheet.attacks[at] = Window.lean("a", sheet.attacks[at])
	elseif mend.kind == "health" then
		Game.players_ready(edits, look, false)
	elseif mend.kind == "loose" then
		edits[#edits + 1] = { edit = "configure_behaviour", object = mend.object, behaviour = mend.behaviour, settings = { fight = { text = "" } } }
	elseif mend.kind == "parts" then
		edits[#edits + 1] = { edit = "configure_behaviour", object = mend.object, behaviour = mend.behaviour, settings = { parts = { text = mend.parts } } }
	elseif mend.kind == "plain" then
		if #mend.drop > 0 then
			edits[#edits + 1] = { edit = "delete_objects", objects = mend.drop }
		end
		edits[#edits + 1] = {
			edit = "configure_behaviour", object = mend.object, behaviour = mend.behaviour,
			settings = { body = { text = "none" }, parts = { text = mend.parts } },
		}
		Figures.on_its_feet(edits, look, mend.object)
	elseif mend.kind == "arena" and not done[one.fight] then
		done[one.fight] = true
		Places.remake(edits, look, book.fights[one.fight], one.fight, {}, {})
	elseif mend.kind == "copies" and not done.copies then
		done.copies = true
		Figures.needed(edits, look, raw, mend.who, one.fight)
	elseif mend.kind == "drop_arena" and not done[mend.object] then
		done[mend.object] = true
		edits[#edits + 1] = { edit = "delete_objects", objects = Game.pieces({ id = mend.object }) }
	elseif mend.kind == "bar" then
		Game.players_ready(edits, look, true)
		return "plain"
	end
	return nil
end

return Findings
