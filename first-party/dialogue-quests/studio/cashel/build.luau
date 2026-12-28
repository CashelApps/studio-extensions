-- Building a quest into the open game: from a loosely written quest to
-- the one change that puts it there, with its mission, what everyone in
-- it says, the player's progress and the object that hands it out.

local book = require("./book")
local mission = require("./mission")
local place = require("./place")
local progress = require("./progress")
local quest = require("../core/quest")
local stories = require("./stories")
local talk = require("../talk")
local util = require("../util")

local build = {}

--- The kit's own game parts, as the game's objects carry them.
build.QUEST = "cashel.dialogue_quests.quest"
build.QUEST_TALK = "cashel.dialogue_quests.quest_talk"

-- The most text the Quest part's conditions hold.
local MOST_NEEDS = 600

--- Every quest of the game: its quests in order, by id, and the ids of
--- those the kit's first version made.
function build.quests(game)
	return book.load(game)
end

local function whole(from: number, to: number)
	return function(label: string)
		return { label = label, kind = { kind = "int", min = from, max = to }, default = { int = 0 } }
	end
end

-- Edits that make the declared component `id` hold `fields` ({[key] =
-- declaration}) beside what it has, and none when it does already.
local function component_edits(game, id: string, label: string, fields, drop: string?)
	local before = game.state()[id]
	local out = {}
	local changed = false
	if before then
		for key, field in before.fields do
			if key == drop then
				changed = true
			else
				out[key] = field
			end
		end
		label = before.label or label
	end
	for key, field in fields do
		if out[key] == nil then
			out[key] = field
			changed = true
		end
	end
	if next(out) == nil and before then
		-- Its last field stays, as a component needs one.
		return {}, before.fields
	elseif not changed then
		return {}, out
	end
	return {
		{
			edit = if before then "alter_state" else "declare_state",
			component = id,
			declaration = { label = label, fields = out },
		},
	},
		out
end

--- The edits that give the player what `entries` keep on them: their
--- progress, and the standing and facts `wants` names. `gone` is a quest
--- the game loses.
local function progress_edits(game, entries, wants, gone: string?)
	local edits = {}
	local carried = {}
	local function add(id: string, label: string, fields, drop: string?)
		local some, now = component_edits(game, id, label, fields, drop)
		for _, edit in some do
			table.insert(edits, edit)
		end
		if next(now) ~= nil then
			table.insert(carried, id)
		end
		return now
	end
	local stage = {}
	local log = {}
	local talks = false
	for _, entry in entries do
		local label = util.cut(entry.quest.title, 60)
		stage[entry.id] = whole(0, progress.MOST_STAGE)(label)
		if entry.layout.bits > 0 then
			log[entry.id] = whole(0, 2 ^ progress.MOST_BITS)(label)
		end
		talks = talks or entry.layout.talks
	end
	if next(stage) ~= nil or gone then
		add(progress.STAGE, "Quests", stage, gone)
	end
	if next(log) ~= nil or gone and game.declares(progress.LOG) then
		add(progress.LOG, "Quest log", log, gone)
	end
	if talks then
		add(progress.TALK, "Quest talk", { [progress.TOLD] = whole(0, 99999)("Said last") })
	end
	for _, group in { "standing", "facts" } do
		local own = progress.OWN[group]
		local fields = {}
		for name in wants[group] do
			local label = string.gsub(name, "_", " ")
			fields[name] = own.field(string.upper(string.sub(label, 1, 1)) .. string.sub(label, 2))
		end
		if next(fields) ~= nil then
			add(group, own.label, fields)
		end
	end
	for _, player in game.players() do
		for _, id in carried do
			if not player.state[id] then
				table.insert(edits, { edit = "attach_state", object = player.id, component = id })
			end
		end
	end
	return edits
end

-- The scene a quest's object goes in: where whoever gives it is, or the
-- first thing in it, or the player.
local function scene_of(game, q): string?
	local function at(id: string?): string?
		local object = id and game.object(id)
		return object and object.scene
	end
	local found = at(q.start.who)
	for _, step in q.steps do
		found = found or at(step.who)
		for _, task in step.tasks or {} do
			found = found or at(task.object)
		end
		for _, route in step.routes or {} do
			found = found or (route.task and at(route.task.object))
		end
	end
	local player = game.players()[1]
	return found or (player and player.scene)
end

--- The edits that make the game's people talk as `people` says, with
--- `own` the stories they have themselves, and words about them.
local function people_edits(game, people, own, was)
	local edits = {}
	local notes = {}
	local controls = {}
	local function put(list, pressed: string?)
		for _, edit in list do
			-- A control is added once, however many talk with it.
			if edit.edit ~= "set_input" or not controls[edit.action] then
				if edit.edit == "set_input" then
					controls[edit.action] = true
					table.insert(notes, "the game now has a Talk control: " .. tostring(pressed))
				end
				table.insert(edits, edit)
			end
		end
	end
	local needed = {}
	for _, one in people do
		needed[one.who] = true
		local object = game.object(one.who)
		local begins = stories.begins(one.who)
		local id, existing = game.behaviour_of(object, "dialogue")
		if
			not existing
			or existing.settings.story ~= begins
			or one.gives and not string.find(" " .. tostring(existing.settings.commands) .. " ", " quest_start ", 1, true)
		then
			local given = talk.give(game, object, begins, { commands = if one.gives then { "quest_start" } else {} })
			put(given.edits, given.pressed)
		else
			put(util.control_edits(game, if type(existing.settings.talk) == "string" and existing.settings.talk ~= "" then existing.settings.talk else "talk"))
		end
		if one.gives and not game.behaviour_of(object, build.QUEST_TALK) then
			table.insert(edits, {
				edit = "attach_behaviour",
				object = one.who,
				behaviour = talk.free_behaviour_id(object, "quest_talk"),
				kind = build.QUEST_TALK,
			})
		end
	end
	-- Anyone no quest needs any more goes back to what they had to say.
	for who, node in was do
		local object = not needed[who] and game.object(who)
		if object then
			local id, existing = game.behaviour_of(object, "dialogue")
			if existing and existing.settings.story == stories.begins(who) then
				if own[who] then
					table.insert(edits, {
						edit = "configure_behaviour",
						object = who,
						behaviour = id,
						settings = { story = own[who] },
					})
				else
					table.insert(edits, { edit = "detach_behaviour", object = who, behaviour = id })
				end
			end
		end
	end
	return edits, notes
end

--- The stories of their own that people in quests have: what the kit
--- wrote down, and what they start at now when it is not a quest's.
--- `gone` is a dialogue the game loses, whose stories nobody has then.
local function own_stories(game, gone: string?)
	local was = {}
	for _, dialogue in game.dialogues() do
		if dialogue.id == stories.PEOPLE then
			was = stories.own(dialogue.text)
		end
	end
	local titles = talk.titles(game)
	for title, dialogue in titles do
		if dialogue == gone then
			titles[title] = nil
		end
	end
	local own = {}
	for who, node in was do
		if node ~= "-" and titles[node] then
			own[who] = node
		end
	end
	for _, object in game.objects() do
		local _, b = game.behaviour_of(object, "dialogue")
		local story = b and b.settings.story
		if type(story) == "string" and titles[util.trim(story)] and util.trim(story) ~= stories.begins(object.id) then
			own[object.id] = util.trim(story)
		end
	end
	return own, was
end

-- Puts every edit of `list` after `edits`.
local function put_all(edits, list)
	for _, edit in list do
		table.insert(edits, edit)
	end
end

--- The edits for the shared `quest-people` story and everyone it is for,
--- once the game has lost the dialogue `gone`.
local function talk_edits(game, entries, ctx, problems, gone: string?)
	local own, was = own_stories(game, gone)
	local text, people, why = stories.people(entries, own, ctx)
	for _, one in why do
		table.insert(problems, one)
	end
	local edits = {}
	local before = nil
	for _, dialogue in game.dialogues() do
		if dialogue.id == stories.PEOPLE then
			before = dialogue.text
		end
	end
	if text and text ~= before then
		table.insert(edits, { edit = "set_dialogue", dialogue = stories.PEOPLE, text = text })
	end
	local some, notes = people_edits(game, people, own, was)
	put_all(edits, some)
	if not text and before then
		-- After everyone has let go of it.
		table.insert(edits, { edit = "remove_dialogue", dialogue = stories.PEOPLE })
	end
	return edits, notes, people
end

-- Whether what the game has already says all of `wanted`. The engine may
-- write more beside it, such as a setting left as it comes.
local function holds(has, wanted): boolean
	if type(wanted) ~= "table" then
		return has == wanted
	elseif next(wanted) == nil then
		-- An empty list may be left out.
		return has == nil or type(has) == "table" and next(has) == nil
	elseif type(has) ~= "table" then
		-- A number setting is written `{ number = 3 }`, and may be read as 3.
		return wanted.number ~= nil and has == wanted.number
	elseif #has ~= #wanted then
		return false
	end
	for key, value in wanted do
		if not holds(has[key], value) then
			return false
		end
	end
	return true
end

--- The object that hands out the quest `id`: `{id, object?, quest,
--- quest_has?, mission, mission_has?}`, with the ids its Quest part and its
--- mission have, or will have once they are put on it.
function build.holder(game, id: string)
	local out: any = { id = book.object(id), quest = "quest", mission = "mission" }
	local object = game.object(out.id)
	if object then
		out.object = object
		out.quest, out.quest_has = game.behaviour_of(object, build.QUEST)
		out.quest = out.quest or talk.free_behaviour_id(object, "quest")
		out.mission, out.mission_has = game.behaviour_of(object, "mission")
		out.mission = out.mission or talk.free_behaviour_id(object, "mission")
	end
	return out
end

--- The edits that put `entry`'s own files and object in the game: only
--- those that change something, as an unchanged quest needs none.
local function entry_edits(game, entry, ctx, problems)
	local q = entry.quest
	local edits = {}
	local definition, why = mission.of(entry, ctx)
	for _, one in why do
		table.insert(problems, one)
	end
	local text, more = stories.of(entry, ctx, book.header(entry))
	for _, one in more do
		table.insert(problems, one)
	end
	local said, does = false, false
	for _, dialogue in game.dialogues() do
		said = said or dialogue.id == book.dialogue(q.id) and dialogue.text == text
	end
	for _, one in game.missions() do
		does = does or one.id == q.id and holds(one.mission, definition)
	end
	-- The story's first lines hold the whole quest, so a mission that lost
	-- something is seen there.
	if not said or not does then
		table.insert(edits, { edit = "set_mission", mission = q.id, definition = definition })
		table.insert(edits, { edit = "set_dialogue", dialogue = book.dialogue(q.id), text = text })
	end

	local needs = {}
	for _, test in q.start.needs do
		local plain, what = progress.plain(test, ctx)
		if plain then
			table.insert(needs, plain)
		else
			table.insert(problems, { words = what, stops = true })
		end
	end
	local needs_text = table.concat(needs, "; ")
	if #needs_text > MOST_NEEDS then
		table.insert(problems, { words = "Its conditions to start are too long: give it fewer", stops = true })
	end
	local holder = build.holder(game, q.id)
	local id = holder.id
	if not holder.object then
		local scene = scene_of(game, q)
		if not scene then
			table.insert(problems, { words = "The game has no player yet: add one first", stops = true })
			return edits
		end
		table.insert(edits, {
			edit = "create_object",
			object = id,
			name = util.cut("Quest: " .. q.title, 60),
			parent = { scene = scene },
		})
	end
	local function wear(behaviour: string, kind: string, has, settings)
		if not has then
			table.insert(edits, { edit = "attach_behaviour", object = id, behaviour = behaviour, kind = kind })
		end
		if not has or not holds(has.settings, settings) then
			table.insert(edits, { edit = "configure_behaviour", object = id, behaviour = behaviour, settings = settings })
		end
	end
	wear(holder.mission, "mission", holder.mission_has, { mission = q.id, starts = "when_asked" })
	wear(holder.quest, build.QUEST, holder.quest_has, {
		quest = q.id,
		starts = if q.start.by == "near" then "near" elseif q.start.by == "by_itself" then "by_itself" else "asked",
		near = if q.start.by == "near" then q.start.who or "" else "",
		reach = { number = q.start.reach or quest.NEAR },
		needs = needs_text,
		again = q.again,
		together = q.together,
	})
	return edits
end

--- Whether `q` looks at an ending of the quest `id`.
local function asks_ending(q, id: string): boolean
	for _, test in quest.tests(q) do
		if test.quest == id and test.is == "ended" then
			return true
		end
	end
	return false
end

--- Whether `q` looks at how the quest `id` stands.
local function needs_quest(q, id: string): boolean
	for _, test in quest.tests(q) do
		if test.quest == id then
			return true
		end
	end
	return false
end

--- Whether something in the game that isn't the kit's has the names the
--- quest `id` would take: what it is, or nil.
local function in_the_way(game, id: string, ours: boolean, old): string?
	if ours then
		return nil
	end
	if old[id] then
		return "a quest the kit's first version made, " .. id .. ", which Remove quest can take out,"
	end
	for _, file in game.files() do
		if file.path == "missions/" .. id .. ".json" then
			return "the mission " .. id
		elseif file.path == "dialogue/" .. book.dialogue(id) .. ".yarn" then
			return "the dialogue " .. book.dialogue(id)
		end
	end
	if game.object(book.object(id)) then
		return "the object " .. book.object(id)
	end
	return nil
end

--- Builds the loosely written quests of `givens`, each `{quest, graph}`
--- with `graph` the drawing it goes with. Gives `{all, edits?, notes,
--- people, ctx, old}`: in `all`, each quest's `{quest, problems, before?,
--- entry?}`, its `problems` being `{step?, words, stops}` each, and `edits`
--- for the lot, only when nothing stops any of them working.
function build.make(game, givens)
	local list, by, old = book.load(game)
	local made = { all = {}, notes = {}, people = {}, old = old }
	local function fine(): boolean
		for _, one in made.all do
			for _, problem in one.problems do
				if problem.stops then
					return false
				end
			end
		end
		return true
	end
	local function add(one, some)
		for _, problem in some do
			table.insert(one.problems, problem)
		end
	end
	local function stop(one, what: string)
		table.insert(one.problems, { words = what, stops = true })
	end

	local new = {}
	local count = #list
	for _, given in givens do
		local q, problems, unread = quest.read(given.quest)
		local before = by[q.id]
		local one = { quest = q, problems = problems, unread = unread, before = before, graph = given.graph }
		table.insert(made.all, one)
		if #game.players() == 0 then
			stop(one, "The game has no player yet, and a quest is the player's: add one first")
		end
		if #q.steps > 0 then
			add(one, quest.check(q))
		end
		local blocked = in_the_way(game, q.id, before ~= nil, old)
		if blocked then
			stop(one, "The game already has " .. blocked .. ": give this quest another title or id")
		elseif new[q.id] then
			stop(one, "Two of these quests are called " .. q.id .. ": give each its own id")
		elseif before and before.graph and given.graph and before.graph ~= given.graph then
			stop(one, "Another quest is called " .. before.quest.title .. " already: give this one its own title")
		end
		new[q.id] = true
		if not before then
			count += 1
			if count > progress.MOST_QUESTS then
				stop(one, "The game would have " .. count .. " quests, and it may have at most " .. progress.MOST_QUESTS)
			end
		end
	end
	if not fine() then
		return made
	end

	local ctx = place.new(game, by, old)
	made.ctx = ctx
	for _, one in made.all do
		add(one, place.settle(one.quest, ctx))
	end
	if not fine() then
		return made
	end
	local entries = table.clone(list)
	for _, one in made.all do
		local q = one.quest
		local number = if one.before then one.before.number else book.free_number(entries)
		local entry = {
			id = q.id,
			number = number,
			graph = one.graph or (one.before and one.before.graph),
			quest = q,
			layout = progress.layout(q, number),
		}
		one.entry = entry
		by[q.id] = entry
		local at = table.find(entries, one.before)
		entries[at or #entries + 1] = entry
	end
	table.sort(entries, function(a, b)
		return a.number < b.number
	end)

	local files = {}
	for _, one in made.all do
		put_all(files, entry_edits(game, one.entry, ctx, one.problems))
	end
	-- A quest that looks at an ending of one of these knows it by a number
	-- that may have changed.
	for _, other in entries do
		if not new[other.id] then
			for _, one in made.all do
				if one.before and asks_ending(other.quest, one.quest.id) then
					local wrong = {}
					put_all(files, entry_edits(game, other, ctx, wrong))
					for _, why in wrong do
						stop(one, "It would break " .. other.quest.title .. ": " .. why.words)
					end
					break
				end
			end
		end
	end
	local wrong = {}
	local people, notes, talkers = talk_edits(game, entries, ctx, wrong)
	for _, problem in wrong do
		local about = made.all[1]
		for _, one in made.all do
			if one.quest.id == problem.quest then
				about = one
			end
		end
		table.insert(about.problems, problem)
	end
	if not fine() then
		return made
	end
	-- What everyone carries comes first, as the rest looks at it.
	local edits = progress_edits(game, entries, ctx.wants)
	put_all(edits, files)
	put_all(edits, people)
	made.edits = edits
	made.notes = notes
	made.people = talkers
	made.entries = entries
	return made
end

-- The edits that take out a quest the kit's first version made: its
-- mission, its story, its progress, and what its people did for it. Who
-- hands out another quest too, as `people` says, goes on doing that.
local function remove_old(game, id: string, people)
	local gives = {}
	for _, one in people do
		gives[one.who] = one.gives
	end
	local edits = {}
	local component = "quest_" .. id
	for _, object in game.objects() do
		local gave = false
		local quest_talk = nil
		for behaviour, b in object.behaviours do
			local story = b.kind == "dialogue" and tostring(b.settings.story)
			if
				b.kind == "mission" and b.settings.mission == id
				or story and (story == id .. "_offer" or string.match(story, "^" .. id .. "_talk_%d+$"))
			then
				gave = gave or b.kind == "mission"
				table.insert(edits, { edit = "detach_behaviour", object = object.id, behaviour = behaviour })
			elseif b.kind == build.QUEST_TALK then
				quest_talk = behaviour
			end
		end
		if gave and quest_talk and not gives[object.id] then
			table.insert(edits, { edit = "detach_behaviour", object = object.id, behaviour = quest_talk })
		end
		if object.state[component] then
			table.insert(edits, { edit = "detach_state", object = object.id, component = component })
		end
	end
	for _, dialogue in game.dialogues() do
		if dialogue.id == component then
			table.insert(edits, { edit = "remove_dialogue", dialogue = component })
		end
	end
	for _, one in game.missions() do
		if one.id == id then
			table.insert(edits, { edit = "remove_mission", mission = id })
		end
	end
	table.insert(edits, { edit = "remove_state", component = component })
	return edits
end

--- Takes the quest `id` out of the game: gives `{edits, entries, ctx, old,
--- entry?}`, with every quest it then has in `entries`, or nil and why it
--- can't go.
function build.remove(game, id: string)
	local list, by, old = book.load(game)
	local entry = by[id]
	local ctx = place.new(game, by, old)
	if not entry then
		if not old[id] then
			return nil, "The game has no quest called " .. id
		end
		for _, one in list do
			if needs_quest(one.quest, id) then
				return nil, one.quest.title .. " needs it: change that quest first"
			end
		end
		-- What the kit has everyone say goes on to the stories of their own,
		-- which this quest's were, so it is written again without them.
		local problems = {}
		local edits, _, people = talk_edits(game, list, ctx, problems, "quest_" .. id)
		if #problems > 0 then
			return nil, problems[1].words
		end
		put_all(edits, remove_old(game, id, people))
		old[id] = nil
		return { edits = edits, entries = list, ctx = ctx, old = old }, nil
	end
	local entries = {}
	for _, one in list do
		if one ~= entry then
			if needs_quest(one.quest, id) then
				return nil, one.quest.title .. " needs it: change that quest first"
			end
			table.insert(entries, one)
		end
	end
	by[id] = nil
	local problems = {}
	local edits = talk_edits(game, entries, ctx, problems)
	if #problems > 0 then
		return nil, problems[1].words
	end
	if game.object(book.object(id)) then
		table.insert(edits, { edit = "delete_objects", objects = { book.object(id) } })
	end
	table.insert(edits, { edit = "remove_dialogue", dialogue = book.dialogue(id) })
	table.insert(edits, { edit = "remove_mission", mission = id })
	put_all(edits, progress_edits(game, entries, { standing = {}, facts = {} }, id))
	return { edits = edits, entries = entries, ctx = ctx, old = old, entry = entry }, nil
end

return build
