-- Adds, changes or removes a phase of a fighter, and keeps the attacks that
-- belong to phases with them.
local Figures = require("./figures")
local Game = require("./game")
local Rules = require("../game/rules")
local Window = require("./window")

function run(input)
	local args = input.arguments or {}
	-- What the person changed in the window and hadn't saved goes with it.
	local raw, was, kept = Window.drafted(input)
	local id = Window.fighter(was, args.fighter)
	local sheet, theirs = was.fighters[id], raw.fighters[id]
	theirs.phases = type(theirs.phases) == "table" and theirs.phases or {}
	if #theirs.phases == 0 then
		theirs.phases[1] = { name = "First" }
	end
	local phases = theirs.phases
	if type(args.at_percent) == "number" then
		args.at = args.at_percent / 100
	end
	if type(args.row) == "table" then
		-- A row of the window's list of who can be called in.
		args.call = args.row.id
	end
	local at, what
	if args.new == true then
		if #phases >= Rules.MOST_PHASES then
			error(sheet.name .. " has " .. Rules.MOST_PHASES .. " phases, the most a fighter holds.", 0)
		end
		local last = sheet.phases[#sheet.phases].at
		local phase = Window.merge("p", args, { name = "Phase " .. #phases + 1, at = math.floor(last * 50 + 0.5) / 100, roar = 1.2 })
		phase.name = Game.given(args.name) or phase.name
		-- In order of health, from the most.
		at = #phases + 1
		while at > 2 and (phases[at - 1].at or 1) < (phase.at or 1) do
			at -= 1
		end
		table.insert(phases, at, phase)
		for _, attack in ipairs(theirs.attacks or {}) do
			for i, n in ipairs(attack.phases or {}) do
				if n >= at then
					attack.phases[i] = n + 1
				end
			end
		end
		what = `{sheet.name} changes at {math.floor((phase.at or 1) * 100 + 0.5)}% health now.`
	else
		at = math.floor(tonumber(args.phase) or tonumber(Window.picked(was, Game.window()).phase) or 1)
		if not phases[at] then
			error(sheet.name .. " has " .. #phases .. (#phases == 1 and " phase." or " phases."), 0)
		end
		local name = phases[at].name and phases[at].name ~= "" and phases[at].name or "phase " .. at
		if args.remove == true then
			if #phases == 1 then
				error("A fighter always has a first phase.", 0)
			end
			table.remove(phases, at)
			-- An attack only this phase used goes with it.
			local kept, gone = {}, 0
			for _, attack in ipairs(theirs.attacks or {}) do
				local list = {}
				for _, n in ipairs(attack.phases or {}) do
					if n ~= at then
						list[#list + 1] = n > at and n - 1 or n
					end
				end
				if attack.phases and #attack.phases > 0 and #list == 0 then
					gone += 1
				else
					attack.phases = #list > 0 and #list < #phases and list or nil
					kept[#kept + 1] = attack
				end
			end
			theirs.attacks = kept
			for _, attack in ipairs(kept) do
				local there = false
				for _, other in ipairs(kept) do
					there = there or other.id == attack.next
				end
				attack.next = there and attack.next or nil
			end
			phases[1].at = nil
			what = `Took {name} from {sheet.name}` .. (gone > 0 and ` with the {gone == 1 and "attack" or gone .. " attacks"} only it used.` or ".")
			at = math.max(1, at - 1)
		else
			phases[at] = Window.merge("p", args, phases[at])
			if at == 1 then
				phases[1].at = nil
			else
				-- Between its neighbours, so the order never turns round.
				local high = sheet.phases[at - 1].at
				local low = sheet.phases[at + 1] and sheet.phases[at + 1].at or 0.01
				phases[at].at = math.max(low, math.min(high, phases[at].at or 1))
			end
			what = `Saved {phases[at].name and phases[at].name ~= "" and phases[at].name or name}.`
		end
	end
	-- Who it calls in needs an object to copy.
	local edits = {}
	if phases[at].call then
		if not raw.fighters[phases[at].call] then
			error("The book has no fighter called " .. phases[at].call .. " to call in.", 0)
		end
		if (phases[at].count or 0) == 0 then
			phases[at].count = 2
		end
		local look = Game.look()
		Game.take_parts(look)
		Figures.needed(edits, look, raw, { [phases[at].call] = true })
	else
		phases[at].count = nil
	end
	if args.call ~= nil and args.new ~= true and args.remove ~= true then
		local caller = phases[at].name and phases[at].name ~= "" and phases[at].name or "Phase " .. at
		what = phases[at].call and `{caller} calls in {was.fighters[phases[at].call].name} now, {phases[at].count} at once.` or `{caller} calls nobody in now.`
	end
	local changed, book = Window.apply({
		raw = raw, edits = edits, reason = "Boss Fights: phases of " .. sheet.name, sel = { fighter = id, phase = tostring(at) },
	})
	what = changed and what or `{sheet.name} does that already.`
	return { says = Window.saved(kept) .. what, fighter = id, phase = at, phases = #book.fighters[id].phases, page = "phases" }
end
