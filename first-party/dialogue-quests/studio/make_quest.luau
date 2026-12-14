-- Make quest: a quest a character hands out in conversation. It writes
-- the quest as one of the game's missions, the giver's lines for each
-- stage as a Yarn story, a talk target's lines, and the player's quest
-- progress as a shared-state component every player carries, so stories,
-- screens and scripts can all read how far the player is.
--
-- The quest `q` has:
-- - the mission `q`, held by the giver, whose first step marks the quest
--   taken on the player and whose rewards mark it done;
-- - the component `quest_q` on every player: `status` (0 not taken,
--   1 taken, 2 done, 3 failed) and a `talked_n` for each talk step, which
--   stories read as `$quest_q_status` and `$quest_q_talked_n`;
-- - the dialogue `quest_q`, with the giver's node `q_offer` (offer, while
--   on it, thanks, try again) and a node `q_talk_n` for each talk step;
-- - on the giver: the mission behaviour, the dialogue behaviour starting at
--   `q_offer` and listing `quest_start`, and the kit's Quest talk
--   behaviour, which hands the quest to the player whose talk runs
--   <<quest_start>>.

local game = require("./game")
local util = require("./util")
local talk = require("./talk")

local QUEST_TALK = "cashel.dialogue_quests.quest_talk"
local MOST_STEPS = 8
local MOST_REWARDS = 6

local KINDS = {
	talk = true,
	reach = true,
	collect = true,
	deliver = true,
	defeat = true,
	defend = true,
	survive = true,
}

--- `text` safe as one line of a Yarn story: no line ends, and none of the
--- marks Yarn reads as markup, expressions, tags or commands.
local function line_text(text: string): string
	text = string.gsub(text, "[\r\n]+", " ")
	text = string.gsub(text, "[{}%[%]<>#\\]", "")
	text = string.gsub(text, "/+", "/")
	return util.trim(text)
end

--- A speaker's name for a Yarn line: no colon, no markup.
local function speaker(name: string): string
	local out = string.gsub(line_text(name), ":", "")
	if out == "" then
		return "Someone"
	end
	return out
end

local function number_of(word: string?): number?
	if not word then
		return nil
	end
	return tonumber(word)
end

--- One step line read: {do, object, item, count, within, seconds, says},
--- or nil and why.
local function read_step_line(line: string)
	local body, says = string.match(line, "^(.-)%s*:%s*(.*)$")
	if not body then
		body = line
	end
	local words = {}
	for word in string.gmatch(body, "[^%s]+") do
		table.insert(words, word)
	end
	local kind = string.lower(words[1] or "")
	if kind == "talk" and string.lower(words[2] or "") == "to" then
		table.remove(words, 2)
	elseif kind == "go" or kind == "find" then
		kind = "reach"
		if string.lower(words[2] or "") == "to" then
			table.remove(words, 2)
		end
	elseif kind == "bring" then
		kind = "deliver"
	elseif kind == "kill" or kind == "beat" then
		kind = "defeat"
	end
	if not KINDS[kind] then
		return nil,
			"each step starts with talk, reach, collect, deliver, defeat, defend or survive, not \"" .. (words[1] or "") .. "\""
	end
	local step = { ["do"] = kind, says = if says and util.trim(says) ~= "" then util.trim(says) else nil }
	local last = 2
	if kind == "survive" then
		step.seconds = number_of(words[2])
		if not step.seconds then
			return nil, "survive takes the seconds, such as survive 60"
		end
	elseif kind == "defend" then
		last = 3
		step.object = words[2]
		step.seconds = number_of(words[3])
		if not step.object or not step.seconds then
			return nil, "defend takes what and the seconds, such as defend gate 90"
		end
	elseif kind == "collect" then
		last = 3
		step.item = words[2]
		step.count = if words[3] then number_of(words[3]) else 1
		if not step.count then
			return nil, "the count must be a whole number from 1 to 999"
		end
		if not step.item then
			return nil, "collect takes the item, such as collect lamp 3"
		end
	elseif kind == "deliver" then
		step.item = words[2]
		local at = 3
		if number_of(words[3]) then
			step.count = number_of(words[3])
			at = 4
		else
			step.count = 1
		end
		if string.lower(words[at] or "") == "to" then
			at += 1
		end
		step.object = words[at]
		last = at
		if not step.item or not step.object then
			return nil, "deliver takes the item and who to, such as deliver lamp 3 to mara"
		end
	else
		step.object = words[2]
		if not step.object then
			return nil, kind .. " takes who or where, such as " .. kind .. " mara"
		end
		if kind == "reach" and string.lower(words[3] or "") == "within" then
			last = 4
			step.within = number_of(words[4])
			if not step.within then
				return nil, "within needs a distance from 0.5 to 100"
			end
		end
	end
	if words[last + 1] then
		return nil, "unexpected text after the step. Use object ids and put player instructions after a colon"
	end
	return step, nil
end

--- A step given as a table, checked as a step line is: a known `do` and
--- the who, what or seconds it needs, so a wrong one stops with words.
local function checked_step(given, n: number)
	if type(given) == "string" then
		local step, why = read_step_line(given)
		if not step then
			error("Step " .. n .. " (" .. given .. "): " .. why .. ".", 0)
		end
		given = step
	end
	if type(given) ~= "table" then
		error("Step " .. n .. " is not a step: give each one as a line, such as talk mara.", 0)
	end
	local kind = string.lower(tostring(given["do"] or ""))
	if not KINDS[kind] then
		error(
			"Step "
				.. n
				.. ": each step's do is talk, reach, collect, deliver, defeat, defend or survive, not \""
				.. tostring(given["do"] or "")
				.. "\".",
			0
		)
	end
	local function text(value): string?
		if type(value) == "string" and util.trim(value) ~= "" then
			return util.trim(value)
		end
		return nil
	end
	local function count(value): number?
		if type(value) == "number" then
			return value
		end
		if type(value) == "string" then
			return tonumber(value)
		end
		return nil
	end
	local step = {
		["do"] = kind,
		object = text(given.object),
		item = text(given.item),
		count = count(given.count),
		within = count(given.within),
		seconds = count(given.seconds),
		says = text(given.says),
		line = text(given.line),
	}
	local needs = nil
	if (kind == "survive" or kind == "defend") and not step.seconds then
		needs = "the seconds"
	elseif (kind == "collect" or kind == "deliver") and not step.item then
		needs = "the item"
	elseif kind ~= "survive" and kind ~= "collect" and not step.object then
		needs = "who or where (object)"
	end
	if needs then
		error("Step " .. n .. " (" .. kind .. ") needs " .. needs .. ".", 0)
	end
	if (kind == "collect" or kind == "deliver") and given.count == nil then
		step.count = 1
	end
	if given.count ~= nil and not (step.count and step.count >= 1 and step.count <= 999 and step.count % 1 == 0) then
		error("Step " .. n .. " (" .. kind .. "): the count must be a whole number from 1 to 999.", 0)
	end
	if given.within ~= nil and not (step.within and step.within >= 0.5 and step.within <= 100) then
		error("Step " .. n .. " (" .. kind .. "): within needs a distance from 0.5 to 100.", 0)
	end
	if given.seconds ~= nil and not (step.seconds and step.seconds >= 1 and step.seconds <= 3600) then
		error("Step " .. n .. " (" .. kind .. "): use 1 to 3600 seconds.", 0)
	end
	return step
end

--- The quest's steps, from `steps` or the `quest_steps` lines.
local function read_steps(arguments)
	local steps = {}
	if type(arguments.steps) == "table" and #arguments.steps > 0 then
		for n, given in arguments.steps do
			table.insert(steps, checked_step(given, n))
		end
	else
		local text = util.given(arguments, "quest_steps")
		if not text then
			error(
				"Give the quest at least one step, one a line, such as: talk mara, collect lamp 3, deliver lamp to mara.",
				0
			)
		end
		for n, line in util.lines(text) do
			line = util.trim(line)
			if line ~= "" and string.sub(line, 1, 1) ~= "#" then
				table.insert(steps, checked_step(line, n))
			end
		end
	end
	if #steps == 0 then
		error("Give the quest at least one step.", 0)
	end
	if #steps > MOST_STEPS then
		error("A quest made here has at most " .. MOST_STEPS .. " steps: split it into two quests joined by Then.", 0)
	end
	return steps
end

--- The rewards, from the `quest_rewards` lines: effects on the player.
local function read_rewards(arguments)
	local out = {}
	local text = util.given(arguments, "quest_rewards")
	if not text then
		return out
	end
	for _, line in util.lines(text) do
		line = util.trim(line)
		if line ~= "" then
			local component, field, sign, amount =
				string.match(line, "^([%a][%w_]*)%.([%a][%w_]*)%s*([=+%-]?)%s*(%-?[%d%.]+)$")
			if not component then
				error(
					"Reward \""
						.. line
						.. "\": write <component>.<field> +<n> to add or = <n> to set, such as coins.count +10.",
					0
				)
			end
			local value = tonumber(amount)
			if not value or math.abs(value) == math.huge then
				error("Reward \"" .. line .. "\": " .. amount .. " is not a number, such as coins.count +10.", 0)
			end
			if (sign == "-" or sign == "+") and string.sub(amount, 1, 1) == "-" then
				error("Use one sign for each reward, such as coins.count -10.", 0)
			end
			local effect = {
				object = "crew",
				component = string.lower(component),
				field = string.lower(field),
			}
			if sign == "=" then
				effect.set = value
			elseif sign == "-" then
				effect.add = -value
			else
				effect.add = value
			end
			if not game.declares(effect.component) then
				error(
					"Reward \""
						.. line
						.. "\": the game has no shared state called "
						.. effect.component
						.. ". Give the player that state first, or reward something it has.",
					0
				)
			end
			table.insert(out, effect)
		end
	end
	if #out > MOST_REWARDS then
		error("Give at most " .. MOST_REWARDS .. " rewards.", 0)
	end
	return out
end

--- Finds the object a step names, by id or name, or stops.
local function must_find(wanted: string, what: string)
	local object, near = talk.find(game, wanted)
	if not object then
		error(what .. ": " .. talk.missing(wanted, near), 0)
	end
	return object
end

--- The goal a step makes, and what the player is told.
local function goal_of(step, n: number, component: string)
	local kind = step["do"]
	if kind == "talk" then
		local who = must_find(step.object, "Step " .. n)
		return {
			goal = "state",
			object = "crew",
			component = component,
			field = "talked_" .. n,
			equals = 1,
		},
			"Talk to " .. who.name,
			who
	elseif kind == "reach" then
		local where = must_find(step.object, "Step " .. n)
		return { goal = "reach", object = where.id, within = step.within or 3 }, "Go to " .. where.name, where
	elseif kind == "collect" then
		local item = must_find(step.item, "Step " .. n)
		local count = step.count
		return { goal = "collect", item = item.id, count = count },
			if count == 1 then "Collect the " .. item.name else "Collect " .. count .. " of " .. item.name,
			item
	elseif kind == "deliver" then
		local item = must_find(step.item, "Step " .. n)
		local who = must_find(step.object, "Step " .. n)
		local count = step.count
		return { goal = "deliver", item = item.id, count = count, object = who.id, within = 3 },
			if count == 1
				then "Bring the " .. item.name .. " to " .. who.name
				else "Bring " .. count .. " of " .. item.name .. " to " .. who.name,
			who
	elseif kind == "defeat" then
		local foe = must_find(step.object, "Step " .. n)
		return { goal = "removed", object = foe.id, or_down = true }, "Defeat " .. foe.name, foe
	elseif kind == "defend" then
		local what = must_find(step.object, "Step " .. n)
		return { goal = "defend", object = what.id, seconds = step.seconds },
			"Keep " .. what.name .. " safe for " .. step.seconds .. " seconds",
			what
	else
		return { goal = "survive", seconds = step.seconds }, "Survive for " .. step.seconds .. " seconds", nil
	end
end

--- The quest's Yarn story: the giver's node and each talk step's node.
local function story_of(q: string, giver, quest)
	local var = "$quest_" .. q .. "_status"
	local who = speaker(giver.name)
	local out = {}
	local function add(line: string)
		table.insert(out, line)
	end
	add("title: " .. q .. "_offer")
	add("tags: quest")
	add("---")
	add("<<if " .. var .. " == 0 or " .. var .. " == 3>>")
	add("    <<if " .. var .. " == 3>>")
	add("    " .. who .. ": " .. quest.again_line)
	add("    <<else>>")
	add("    " .. who .. ": " .. quest.offer)
	add("    <<endif>>")
	add("    -> " .. quest.yes)
	add("        <<quest_start>>")
	add("        " .. who .. ": " .. quest.accepted)
	add("    -> " .. quest.no)
	add("        " .. who .. ": " .. quest.later)
	add("<<elseif " .. var .. " == 1>>")
	-- Talking to the giver does their talk step only while it is the
	-- quest's step, so steps are done in order.
	local at = "$quest_" .. q .. "_step"
	local self_talks = false
	for n, step in quest.steps do
		if step.target and step.target.id == giver.id and step["do"] == "talk" then
			add("    <<" .. (if self_talks then "elseif " else "if ") .. at .. " == " .. n .. ">>")
			add("    <<set $quest_" .. q .. "_talked_" .. n .. " to true>>")
			add("    " .. who .. ": " .. quest.giver_talk)
			self_talks = true
		end
	end
	if self_talks then
		add("    <<else>>")
		add("    " .. who .. ": " .. quest.waiting)
		add("    <<endif>>")
	else
		add("    " .. who .. ": " .. quest.waiting)
	end
	add("<<else>>")
	add("    " .. who .. ": " .. quest.thanks)
	if quest.then_node then
		add("    <<jump " .. quest.then_node .. ">>")
	end
	add("<<endif>>")
	add("===")
	for n, step in quest.steps do
		if step["do"] == "talk" and step.target and step.target.id ~= giver.id then
			local talked = "$quest_" .. q .. "_talked_" .. n
			local them = speaker(step.target.name)
			add("")
			add("title: " .. q .. "_talk_" .. n)
			add("tags: quest")
			add("---")
			add("<<if " .. var .. " == 1 and $quest_" .. q .. "_step == " .. n .. " and " .. talked .. " == false>>")
			add("    " .. them .. ": " .. (if step.line then line_text(step.line) else ("So " .. who .. " sent you. Thank you for coming.")))
			add("    <<set " .. talked .. " to true>>")
			add("<<else>>")
			add("    " .. them .. ": Hello there.")
			add("<<endif>>")
			add("===")
		end
	end
	return table.concat(out, "\n") .. "\n"
end

function run(input)
	local arguments = input.arguments or {}
	local title = util.given(arguments, "quest_title")
	if not title then
		error("Give the quest a title, such as Mara's Lamp.", 0)
	end
	title = string.gsub(title, "[\r\n]+", " ")
	local requested_id = util.given(arguments, "quest_id")
	local q = util.snake(requested_id or title, 40)
	local giver_name = util.given(arguments, "quest_giver")
	if not giver_name then
		error("Say who hands the quest out: a character's object id or name.", 0)
	end
	local giver = must_find(giver_name, "The giver")
	local players = game.players()
	if #players == 0 then
		error("The game has no player yet: a quest is the player's, so add one first.", 0)
	end

	local steps = read_steps(arguments)
	local rewards = read_rewards(arguments)
	local component = "quest_" .. q
	-- Different titles can produce the same id. Never replace a custom
	-- mission, dialogue or player state just because its name matches.
	local mission_path = "missions/" .. q .. ".json"
	local story_path = "dialogue/" .. component .. ".yarn"
	local collision = game.declares(component)
	for _, file in game.files() do
		if file.path == mission_path or file.path == story_path then
			collision = true
		end
	end
	if collision then
		local fields = game.declares(component) and game.main().state[component]
		fields = type(fields) == "table" and fields.fields
		local own_state = type(fields) == "table" and fields.status and fields.step
		local own_story = talk.titles(game)[q .. "_offer"] == component
		local own_mission = false
		for _, entry in game.missions() do
			if entry.id == q and type(entry.mission) == "table" then
				local previous = entry.mission.steps
				local first = type(previous) == "table" and previous[1]
				local effects = type(first) == "table" and first.on_start
				if type(effects) == "table" then
					for _, effect in effects do
						if type(effect) == "table" and effect.component == component and effect.field == "status" then
							own_mission = true
						end
					end
				end
			end
		end
		if not (own_state and own_story and own_mission) then
			error("The quest id " .. q .. " would replace an unrelated mission, story or shared state. Choose a different quest id.", 0)
		end
		if requested_id ~= q then
			error("The quest id " .. q .. " already exists. Choose a new id, or enter "
				.. q .. " exactly to replace this quest.", 0)
		end
	end

	-- The quest that follows this one must be there already, so this
	-- one's thanks can lead to its offer.
	local after = util.given(arguments, "quest_then")
	local then_node = nil
	if after then
		after = util.snake(after, 40)
		local found = false
		for _, mission in game.missions() do
			if mission.id == after then
				found = true
			end
		end
		if not found then
			error(
				"The game has no quest called "
					.. after
					.. " to follow this one. Make the last quest of a chain first, then each one before it with Then.",
				0
			)
		end
		if after == q then
			error("A quest can't follow itself.", 0)
		end
		if talk.titles(game)[after .. "_offer"] then
			then_node = after .. "_offer"
		end
	end

	-- The giver holds one mission at a time: this quest, or the quest it
	-- leads to, which it then offers after this one.
	local mission_bid, mission_b = game.behaviour_of(giver, "mission")
	local held = mission_b and mission_b.settings.mission
	if type(held) == "string" and held ~= "" and held ~= q and held ~= after then
		error(
			giver.name
				.. " already hands out the quest "
				.. held
				.. ". Give this quest to someone else, or make it lead to "
				.. held
				.. " with Then.",
			0
		)
	end

	-- What the player is told at each step, and the goals.
	local mission_steps = {}
	for n, step in steps do
		local goal, told, target = goal_of(step, n, component)
		step.target = target
		if step["do"] == "talk" then
			for m = 1, n - 1 do
				if steps[m]["do"] == "talk" and steps[m].target == target then
					error("Steps " .. m .. " and " .. n .. " both talk to " .. target.name .. ": talk to each character once a quest.", 0)
				end
			end
		end
		local says = line_text(step.says or told)
		local entry = { id = "step_" .. n, says = says, goals = { goal } }
		-- Each step says it is the quest's step now, and a talk step
		-- starts not done, so a retry after a failure talks again.
		entry.on_start = { { object = "crew", component = component, field = "step", set = n } }
		if n == 1 then
			table.insert(entry.on_start, 1, { object = "crew", component = component, field = "status", set = 1 })
		end
		if step["do"] == "talk" then
			table.insert(entry.on_start, { object = "crew", component = component, field = "talked_" .. n, set = false })
		end
		table.insert(mission_steps, entry)
	end
	local all_rewards = { { object = "crew", component = component, field = "status", set = 2 } }
	for _, reward in rewards do
		table.insert(all_rewards, reward)
	end
	local about = util.given(arguments, "quest_says")
	local definition = {
		title = util.cut(title, 80),
		steps = mission_steps,
		rewards = all_rewards,
		on_fail = { { object = "crew", component = component, field = "status", set = 3 } },
		again = "after_fail",
	}
	if about then
		definition.says = util.cut(string.gsub(about, "[\r\n]+", " "), 200)
	end
	if after then
		definition["then"] = after
	end

	-- The player's progress.
	local fields = {
		status = {
			label = "Status",
			kind = { kind = "int", min = 0, max = 3 },
			default = { int = 0 },
		},
		step = {
			label = "Step",
			kind = { kind = "int", min = 0, max = MOST_STEPS },
			default = { int = 0 },
		},
	}
	for n, step in steps do
		if step["do"] == "talk" then
			fields["talked_" .. n] = {
				label = "Talked " .. n,
				kind = { kind = "bool" },
				default = { bool = false },
			}
		end
	end
	local declaration = { label = util.cut("Quest: " .. title, 60), fields = fields }

	local first_says = mission_steps[1].says
	local quest = {
		steps = steps,
		offer = line_text(util.given(arguments, "quest_offer") or (if about
			then about .. " Will you help?"
			else "Will you help me? " .. first_says .. ".")),
		again_line = "Will you try again? " .. first_says .. ".",
		yes = "I'll do it.",
		no = "Not now.",
		accepted = "Thank you! " .. first_says .. ".",
		later = "Come back if you change your mind.",
		waiting = "How is it going? " .. (if about then line_text(about) else first_says .. "."),
		giver_talk = "You came back to me. Good.",
		thanks = line_text(util.given(arguments, "quest_thanks") or "You did it. Thank you!"),
		then_node = then_node,
	}
	local story = story_of(q, giver, quest)

	-- The edits: progress, the mission, the story, then the people.
	local edits = {}
	table.insert(edits, {
		edit = if game.declares(component) then "alter_state" else "declare_state",
		component = component,
		declaration = declaration,
	})
	for _, player in players do
		if not player.state[component] then
			table.insert(edits, { edit = "attach_state", object = player.id, component = component })
		end
	end
	table.insert(edits, { edit = "set_mission", mission = q, definition = definition })
	table.insert(edits, { edit = "set_dialogue", dialogue = "quest_" .. q, text = story })

	local notes = {}
	-- The giver: the mission, the conversation and the Quest talk.
	if not mission_bid then
		mission_bid = talk.free_behaviour_id(giver, "quest")
		table.insert(edits, { edit = "attach_behaviour", object = giver.id, behaviour = mission_bid, kind = "mission" })
	end
	table.insert(edits, {
		edit = "configure_behaviour",
		object = giver.id,
		behaviour = mission_bid,
		settings = { mission = q, starts = "on_press", reach = 0.1 },
	})
	-- A giver who starts at the offer of the quest this one leads to now
	-- starts at this one's, whose thanks jump on to that offer; any other
	-- story of theirs is kept.
	local _, giver_talk = game.behaviour_of(giver, "dialogue")
	local starts_at = giver_talk and giver_talk.settings.story
	local moves_on = after ~= nil and starts_at == after .. "_offer"
	local offer_given =
		talk.give(game, giver, q .. "_offer", { commands = { "quest_start" }, keep_story = not moves_on })
	for _, edit in offer_given.edits do
		table.insert(edits, edit)
	end
	for _, words in offer_given.words do
		table.insert(notes, words)
	end
	local quest_talk_attach = nil
	if not game.behaviour_of(giver, QUEST_TALK) then
		quest_talk_attach = {
			edit = "attach_behaviour",
			object = giver.id,
			behaviour = talk.free_behaviour_id(giver, "quest_talk"),
			kind = QUEST_TALK,
		}
	end
	-- Each talk step's character.
	for n, step in steps do
		if step["do"] == "talk" and step.target and step.target.id ~= giver.id then
			local given = talk.give(game, step.target, q .. "_talk_" .. n, { keep_story = true })
			for _, edit in given.edits do
				table.insert(edits, edit)
			end
			for _, words in given.words do
				if not util.has(notes, words) then
					table.insert(notes, words)
				end
			end
		end
	end
	-- Each distinct control is added once. A character can already use
	-- a different action from the giver.
	local seen_input = {}
	local deduped = {}
	for _, edit in edits do
		if edit.edit == "set_input" then
			if not seen_input[edit.action] then
				table.insert(deduped, edit)
			end
			seen_input[edit.action] = true
		else
			table.insert(deduped, edit)
		end
	end
	edits = deduped
	local unique_notes = {}
	for _, words in notes do
		if not util.has(unique_notes, words) then
			table.insert(unique_notes, words)
		end
	end

	local reason = "Make the quest " .. title
	-- The kit's Quest talk goes in first in the run's one change, so the
	-- giver can wear it; the Studio checks every edit as the run ends and
	-- applies none if one is refused.
	studio.take_own_parts({ parts = { "quest_talk" } })
	if quest_talk_attach then
		table.insert(edits, quest_talk_attach)
	end
	studio.apply_game_edits({ edits = edits, reason = reason })

	local step_words = {}
	for _, entry in mission_steps do
		table.insert(step_words, entry.says)
	end
	local says = string.format(
		"Made the quest %s (%s): %s hands it out in conversation. %d step%s: %s.",
		title,
		q,
		giver.name,
		#mission_steps,
		if #mission_steps == 1 then "" else "s",
		table.concat(step_words, "; ")
	)
	if #rewards > 0 then
		says ..= " It rewards " .. #rewards .. " thing" .. (if #rewards == 1 then "" else "s") .. "."
	end
	if after then
		says ..= " Once it is done, " .. giver.name .. " offers " .. after .. "."
	end
	if #unique_notes > 0 then
		says ..= " Also: " .. table.concat(unique_notes, "; ") .. "."
	end
	says ..= " Stories read the player's progress as $" .. component .. "_status (0 not taken, 1 taken, 2 done, 3 failed)."
	util.show({ quest_said = says })
	return { says = says, quest = q, mission = q, dialogue = "quest_" .. q, component = component }
end
