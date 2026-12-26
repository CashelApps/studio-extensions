-- The list-fighters tool: every melee fighter in the game, with what a
-- person wants to know of it at a glance. The popup reads it live.
local Common = require("./common")
local Core = Common.Core

-- More than anyone fits on one page, and few enough to read in the time a
-- live page has.
local MOST = 24

-- The ready-made feel its settings match, or nothing.
local function feel_of(settings)
	for _, key in ipairs(Common.FEEL_ORDER) do
		local same = true
		for name, value in pairs(Common.FEELS[key]) do
			if Core.RULES[name] ~= nil then
				local own = settings[name]
				own = if own == nil then Core.RULES[name] else own
				same = same and (own == value or type(value) == "number" and math.abs(own - value) < 0.001)
			end
		end
		if same then
			return Common.FEELS[key].label
		end
	end
	return "Its own"
end

local function drill_of(text)
	for _, key in ipairs(Common.DRILL_ORDER) do
		if Common.DRILLS[key].plays == text then
			return Common.DRILLS[key].label
		end
	end
	return "Plays its own routine"
end

-- Whether `id`, the one thing a fighter was told to fight, can't be hurt.
local function cannot_fight(id)
	if Common.given(id) == nil or not Common.exists(id) then
		return false
	end
	return Common.behaviour(Common.object(id), "health") == nil
end

function run(input)
	local found = Common.fighters()
	local fighters = {}
	for i, row in ipairs(found) do
		if i > MOST then
			break
		end
		local ok, f = pcall(Common.fighter, row.id)
		if ok then
			local _, health = Common.behaviour(f.node, "health")
			local played = row.player > 0
			local _, problems = Core.read(f.text)
			local wrong = 0
			for _, problem in ipairs(problems) do
				wrong += if problem.tone == "yellow" then 0 else 1
			end
			fighters[#fighters + 1] = {
				id = row.id,
				name = f.name,
				who = if played
					then "Player " .. row.player
					elseif Common.given(f.settings.plays) then drill_of(f.settings.plays)
					else "Waits for orders",
				played = played,
				style = if f.holds then f.holds.name else Core.STYLES[f.style] and Core.STYLES[f.style].label or f.style,
				moves = if f.own then #f.set.order .. " moves of its own" else Core.STYLES[f.style].label .. ", " .. #f.set.order .. " moves",
				feel = feel_of(f.settings),
				health = if health then Core.plain(tonumber(health.most) or 3) .. " health" else "No health",
				power = "Hits × " .. Core.plain(f.rules.power),
				drawn = Common.behaviour(f.node, Common.LOOKS) ~= nil,
				problem = if wrong > 0
					then "Its moves have " .. wrong .. (if wrong == 1 then " mistake" else " mistakes") .. ". Open them in the combo editor."
					elseif not health then "It has no health, so nothing can hurt it."
					elseif cannot_fight(f.settings.only) then "The one it fights has no health, so its blows do nothing."
					else nil,
			}
		end
	end
	-- Each by name with what they fight with, for whoever only reads the words.
	local named = {}
	for i = 1, math.min(#fighters, 8) do
		named[i] = `{fighters[i].name} ({fighters[i].style})`
	end
	local says = if #found == 1 then "1 fighter" else `{#found} fighters`
	if named[1] then
		says ..= `: {table.concat(named, ", ")}`
		if #found > #named then
			says ..= ` and {#found - #named} more`
		end
	end
	local none = #found == 0
	-- Whether the fighter is in the game yet, which the practice needs.
	local ready = not none or Common.taken()
	return {
		fighters = fighters,
		total = #found,
		none = none,
		ready = ready,
		not_ready = not ready,
		says = if none
			then "The game has no melee fighter yet. make_fighter makes one."
			else `{says}.`,
	}
end
