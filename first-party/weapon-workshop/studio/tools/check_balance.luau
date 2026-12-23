-- Tries out every build of every weapon, or an even spread of them, and says
-- what nobody would pick, what everybody would, and how far a weapon's best
-- build is from its worst. It changes nothing in the game.

local Rules = require("game/rules")
local Balance = require("../balance")
local checking = require("../checking")
local common = require("../common")
local forms = require("../forms")
local util = require("../util")

-- Builds tried in one press, over all the weapons.
local MOST = 4000

local function seconds(value): string
	return `{Rules.plain(math.floor(value * 100 + 0.5) / 100)} s`
end

local function worn(book, build): string
	local names = {}
	for _, slot in Rules.open_slots(book, build) do
		local part = book.part[build.parts[slot.id] or ""]
		if part and not part.for_looks then
			table.insert(names, part.name)
		end
	end
	return if #names > 0 then util.join(names) else "Nothing"
end

function run(input)
	local arguments = input.arguments or {}
	local kit = common.need()
	local book, wrong = common.book(kit)
	if not book then
		error(`{wrong.what} {wrong.fix}`, 0)
	end
	if #book.weapons == 0 then
		error("Add a weapon first.", 0)
	end
	local only = forms.chosen(arguments.weapon)
	if only then
		only = common.need_entry(kit, "weapons", only).id
	end
	local each = math.clamp(MOST // (if only then 1 else #book.weapons), 40, 1000)
	local reports, rows, bars, builds, sampled = {}, {}, {}, 0, false
	for _, weapon in book.weapons do
		if not only or weapon.id == only then
			local report = Balance.weapon(book, weapon, each)
			reports[weapon.id] = report
			builds += report.count
			sampled = sampled or not report.all
			local start = Rules.fight_time(Rules.stats(book, Rules.start(book, weapon.id)), book.health, report.metres)
			local row = { id = weapon.id, name = weapon.name, builds = report.count, metres = `{report.metres} m`, start = "Never", best = "Never", worst = "Never", wears = "" }
			if start then
				row.start = seconds(start)
			end
			if report.fastest then
				row.best, row.wears = seconds(report.fastest.time), worn(book, report.fastest.build)
			end
			if report.slowest then
				row.worst = seconds(report.slowest.time)
			end
			table.insert(rows, row)
			if report.fastest and #bars < 24 then
				local function short(value)
					return math.floor((value or 0) * 100 + 0.5) / 100
				end
				table.insert(bars, { name = weapon.name, best = short(report.fastest.time), start = short(start), worst = short(report.slowest.time) })
			end
		end
	end
	local findings = {}
	for _, entry in Balance.findings(book, reports) do
		if #findings < 40 and (not only or entry.weapon == only or entry.weapon == "") then
			local mark = if entry.rule == "outdone" or entry.rule == "only_costs" then "Never picked"
				elseif entry.rule == "always_picked" or entry.rule == "no_cost" then "Always picked"
				else "Wide gap"
			table.insert(findings, { mark = mark, what = entry.what, fix = entry.fix })
		end
	end
	local mistakes = 0
	for _, entry in checking.all(kit, 40) do
		mistakes += if entry.level == "stops" then 1 else 0
	end

	local first = `Tried {util.count(builds, "build")} of {util.count(#rows, "weapon")}{if sampled then ", an even spread of all there are" else ""}. `
		.. (if #findings == 0 then "Nothing stands out: every part is worth picking for something."
			else `{util.count(#findings, "thing")} to look at.`)
	local more = {}
	if mistakes > 0 then
		table.insert(more, `The kit also has {util.count(mistakes, "mistake")}, on the Overview`)
	end
	local answer = common.tell(arguments, "balance", common.say(first, more), {
		balance_rows = rows,
		balance_bars = bars,
		balance_found = findings,
		balance_fair = if #findings == 0 then "Every part is worth picking for something" else "",
	})
	-- The assistant has no page to look at, so it is told in full.
	answer.weapons, answer.findings = rows, findings
	return answer
end
