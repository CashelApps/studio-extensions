-- How a build does, as the workshop's pages show it: its bars beside another
-- build's, its figures in words, where its shots climb to and its damage at
-- each distance. The pages read these while a person changes a field, so
-- each answer is ready to show and holds no more than a page draws.

local Rules = require("game/rules")
local Balance = require("./balance")

local rating = {
	--- How many shots of a spray are drawn.
	SHOTS = 10,
}

local function short(value: number): string
	return Rules.plain(math.floor(value * 100 + 0.5) / 100)
end

-- A number as a person says it: whole once it is past ten.
local function about(value: number): string
	return if value >= 10 then Rules.plain(math.floor(value + 0.5)) else Rules.plain(math.floor(value * 10 + 0.5) / 10)
end

local function seconds(value: number?): string
	return if value then short(value) .. " s" else "Never"
end

-- The spray's shots inside a drawing 100 units wide and high, all of them in
-- sight whatever the weapon: `most` is the degrees that reach its edge.
local function drawn(shots, most: number)
	local out = {}
	for at, shot in shots do
		out["x" .. at] = math.clamp(math.floor((50 + shot.x / most * 44) * 10 + 0.5) / 10, 4, 96)
		out["y" .. at] = math.clamp(math.floor((92 - shot.y / most * 84) * 10 + 0.5) / 10, 4, 96)
	end
	return out
end

local function widest(shots): number
	local most = 0
	for _, shot in shots do
		most = math.max(most, math.abs(shot.x), math.abs(shot.y))
	end
	return most
end

--- The figures a weapon is told by, in words, from its `figures` and `stats`.
function rating.words(figures, stats)
	return {
		kill = seconds(figures.kill_time),
		hits = if figures.kill_shots then `{figures.kill_shots} {if figures.kill_shots == 1 then "hit" else "hits"}` else "Never",
		a_second = about(figures.damage_a_second),
		kept_up = about(figures.kept_up),
		reach = about(figures.reach) .. " m",
		aim = seconds(stats.aim_time),
		reload = seconds(stats.reload_time),
		rounds = if stats.magazine == 0 then "Never reloads" else short(stats.magazine),
	}
end

--- What a page shows for `stats` beside `before`, which may be the same.
function rating.of(book, stats, before)
	before = before or stats
	local now, was = Rules.ratings(book, stats), Rules.ratings(book, before)
	local bars = {}
	for at, bar in now do
		local change = bar.value - was[at].value
		table.insert(bars, {
			name = bar.name,
			value = bar.value,
			change = if change == 0 then "" else `{if change > 0 then "+" else ""}{change}`,
			color = if change > 0 then "success" elseif change < 0 then "error" else "accent",
			better = change > 0,
			worse = change < 0,
			same = change == 0,
		})
	end
	local figures = Rules.figures(stats, book.health)
	local old = Rules.figures(before, book.health)

	local spray, spray_was = Rules.spray(stats, rating.SHOTS), Rules.spray(before, rating.SHOTS)
	-- A gentle weapon's shots still read as gentle: the drawing never closes
	-- in past two degrees.
	local most = math.max(2, widest(spray), widest(spray_was))

	-- To where the longer of the two stops doing anything new.
	local far = 0
	for _, side in { stats, before } do
		local ends = if side.least_damage >= 100 or side.fades_by <= side.full_damage_to then side.range else math.min(side.range, side.fades_by)
		far = math.max(far, ends)
	end
	far = math.max(10, math.min(1000, far * 1.15))
	local rows = Balance.damage_rows({ { id = "now", stats = stats }, { id = "was", stats = before } }, far, 12)

	local changes = {}
	for _, change in Rules.compare(before, stats) do
		table.insert(changes, {
			name = change.name,
			text = change.text,
			tone = if change.helps > 0 then "Better" elseif change.helps < 0 then "Worse" else "Different",
		})
	end

	local out = rating.words(figures, stats)
	out.ready = true
	out.score = math.floor(Balance.overall(now) + 0.5)
	out.bars = bars
	out.changes = changes
	out.changed = #changes > 0
	out.spray = drawn(spray, most)
	out.spray_was = drawn(spray_was, most)
	out.spray_words = `{about(widest(spray))}° over {rating.SHOTS} shots`
	out.damage = rows
	out.kill_was = seconds(old.kill_time)
	return out
end

return rating
