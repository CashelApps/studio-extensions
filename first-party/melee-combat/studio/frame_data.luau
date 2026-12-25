-- The frame-data tool: how long each move takes, who can act first once it
-- lands or is blocked, which follow-ups nobody gets out of, the best string
-- and what is worth fixing. The popup reads it live and charts each move's
-- wind-up, hitting and recovery.
local Common = require("./common")
local Frames = require("./frames")
local Moves = require("./moves")
local Core = Common.Core

local TONES = { punch = "yellow", kick = "blue", weapon = "red", body = "purple" }

local function signed(n)
	return (if n > 0 then "+" else if n < 0 then "−" else "") .. math.abs(n)
end

local function tone(n)
	return if n > 0 then "success" elseif n < -8 then "error" elseif n < 0 then "warning" else "neutral"
end

function run(input)
	local args = input.arguments or {}
	local ok, f = pcall(Common.meant, args, input.handed)
	if not ok then
		return { title = "Nobody yet", moves = {}, count = 0, chart = {}, best = "", best_presses = "", notes = {}, none = true, says = tostring(f) }
	end
	local rows = Frames.rows(f.set, f.rules)
	local moves, chart = {}, {}
	for i, row in ipairs(rows) do
		local sure, all = {}, {}
		for _, link in ipairs(row.follow) do
			all[#all + 1] = link.words .. " " .. link.to
			if link.sure then
				sure[#sure + 1] = link.to
			end
		end
		moves[i] = {
			move = row.move,
			shape = row.shape,
			tone = TONES[Moves.FAMILY[row.shape]] or "neutral",
			wind = row.wind, hit = row.hit, rest = row.rest, total = row.total,
			frames = row.wind .. " / " .. row.hit .. " / " .. row.rest,
			damage = Core.plain(row.damage),
			on_hit = row.on_hit, on_hit_words = signed(row.on_hit), on_hit_tone = tone(row.on_hit),
			on_block = row.on_block, on_block_words = signed(row.on_block), on_block_tone = tone(row.on_block),
			reach = Core.plain(row.reach) .. " m",
			stamina = Core.plain(row.stamina),
			comes_from = table.concat(row.from, "; "),
			leads_to = table.concat(all, ", "),
			sure = table.concat(sure, ", "),
		}
		chart[i] = { move = row.move, wind = row.wind, hit = row.hit, rest = row.rest }
	end
	local best = Frames.best(f.set, f.rules)
	local notes = Frames.look_over(f.set)
	local _, problems = Core.read(f.text)
	local wrong = {}
	for _, problem in ipairs(problems) do
		wrong[#wrong + 1] = { move = problem.move, words = problem.words, tone = problem.tone }
	end
	for _, note in ipairs(notes) do
		wrong[#wrong + 1] = note
	end
	local presses = table.concat(best.presses, ", ")
	local best_words = if #best.moves == 0
		then "Nothing starts a fight yet."
		else Core.plain(best.damage) .. " damage in " .. best.hits .. (if best.hits == 1 then " hit" else " hits") .. ": " .. table.concat(best.moves, ", ")
	return {
		title = f.name,
		fighter = f.id,
		moves = moves,
		count = #moves,
		chart = chart,
		best = best_words,
		best_presses = presses,
		best_damage = best.damage,
		notes = wrong,
		unsure = #wrong > 0,
		says = f.name .. ": " .. #moves .. " moves. The best string is " .. best_words
			.. (if presses ~= "" then " (press " .. presses .. ")" else "") .. ". "
			.. (if #wrong == 0 then "Nothing needs fixing." else #wrong .. (if #wrong == 1 then " thing is" else " things are") .. " worth fixing."),
	}
end
