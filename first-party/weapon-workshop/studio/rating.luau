-- How a build does, as the workshop's pages show it: its bars beside another
-- build's, its figures in words, where its shots land and its damage at each
-- distance. The pages read these while a person changes a field, so
-- each answer is ready to show and holds no more than a page draws.

local Rules = require("game/rules")
local Balance = require("./balance")
local target = require("./target")

local rating = {}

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

--- What a page shows for `stats` beside `before`, which may be the same, with
--- the target `far_away` metres off.
function rating.of(book, stats, before, far_away)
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
	out.ready, out.why = true, ""
	out.score = math.floor(Balance.overall(now) + 0.5)
	out.bars = bars
	out.changes = changes
	out.changed = #changes > 0
	-- What the target beside the weapon shows, in words.
	local far_off = target.far(far_away)
	out.shots = target.words(stats, far_off, target.marks(stats, far_off))
	local then_ = target.words(before, far_off, target.marks(before, far_off))
	out.shots.patch_was = then_.patch
	out.shots.moved = then_.patch ~= out.shots.patch
	out.damage = rows
	out.kill_was = seconds(old.kill_time)
	return out
end

--- The same answer with nothing in it, and `why`, for a page that has nothing
--- to try yet: every figure it shows is there, and empty.
function rating.none(why: string)
	return {
		ready = false, why = why, score = 0,
		kill = "", kill_was = "", hits = "", a_second = "", kept_up = "", reach = "", aim = "", reload = "", rounds = "",
		bars = {}, changes = {}, changed = false, damage = {},
		shots = { says = "", patch = "", patch_was = "", moved = false },
	}
end

return rating
