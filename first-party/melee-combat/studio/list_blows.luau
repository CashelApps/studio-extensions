-- The list-blows tool: every word a move set can use, with what each blow
-- starts from and which styles use it. The rules the game plays by write
-- it, so it never says anything a move set can't do.
local Common = require("./common")
local Moves = require("./moves")
local Core = Common.Core

function run(input)
	local picked = Common.given((input.arguments or {}).blow) or Core.SHAPE_ORDER[1]
	local now
	local families = {}
	for _, family in ipairs(Moves.FAMILIES) do
		families[family.id] = family.label
	end
	local blows = {}
	for i, name in ipairs(Core.SHAPE_ORDER) do
		local base = Core.SHAPES[name]
		local marks = {}
		for _, row in ipairs(Core.FLAGS) do
			if base[row[1]] then
				marks[#marks + 1] = string.lower(row[2])
			end
		end
		if base.lift > 0 then
			marks[#marks + 1] = "lifts"
		end
		if base.hits > 1 then
			marks[#marks + 1] = base.hits .. " hits"
		end
		local function frames(seconds)
			return math.max(1, math.floor(seconds * 60 + 0.5))
		end
		local used = {}
		for n, style in ipairs(Moves.used_by(name)) do
			used[n] = Core.STYLES[style].label
		end
		blows[i] = {
			blow = name,
			kind = families[Moves.FAMILY[name]],
			about = base.about,
			damage = base.damage,
			reach = base.reach,
			frames = frames(base.wind) .. " / " .. frames(base.hit) .. " / " .. frames(base.rest),
			marks = table.concat(marks, ", "),
			used_by = table.concat(used, ", "),
		}
		now = if name == picked then blows[i] else now
	end
	local numbers, flags, whens, steps = {}, {}, {}, {}
	for i, row in ipairs(Core.NUMBERS) do
		numbers[i] = { word = row[1], label = row[2], least = row[3], most = row[4], about = row[5] }
	end
	for i, row in ipairs(Core.FLAGS) do
		flags[i] = { word = row[1], label = row[2], about = row[3] }
	end
	for i, word in ipairs(Core.WHEN_ORDER) do
		whens[i] = { word = word, about = "Only when " .. Core.WHEN[word] .. "." }
	end
	for i, word in ipairs(Core.STEP_ORDER) do
		steps[i] = { word = word, about = Core.STEPS[word] }
	end
	return {
		blows = blows,
		now = now or blows[1],
		numbers = numbers,
		marks = flags,
		whens = whens,
		steps = steps,
		says = #blows .. " kinds of blow. A move set is \"start: <follow-ups>\" and then each move, split by \";\". A move is \"name: blow number value mark > follow-ups\", and a follow-up is \"button move\" with light, heavy or special and any whens before it, such as \"parry+light riposte\".",
	}
end
