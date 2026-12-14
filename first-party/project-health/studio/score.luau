-- Project Health's scores: what each finding costs an area, how the areas
-- make the game's score, and the popup's values. Kept apart from the
-- checks so the scoring reads in one place.

local score = {}

-- What one finding takes off its area's 100. A note costs nothing: it
-- says what the check couldn't decide, or what is the engine's to fix,
-- never something wrong with the game.
local COST = { error = 25, warning = 10, tip = 3, note = 0 }
-- The words each level shows in the popup, worst first.
local LEVEL_WORDS = { error = "Fix first", warning = "Worth fixing", tip = "Tip", note = "Note" }
local LEVEL_ORDER = { error = 1, warning = 2, tip = 3, note = 4 }
-- A game with something to fix first never reads better than this.
local CAP_WITH_ERRORS = 74
-- The most characters of a table cell.
local MOST_CELL = 390

score.LEVEL_WORDS = LEVEL_WORDS

-- 1234567 as "1,234,567".
function score.thousands(n)
    local whole = tostring(math.floor(n))
    local out = whole:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

-- `words` cut to at most `most` bytes with "..." on the end, always on a
-- character's boundary: a cut through a letter's bytes is text the
-- Studio can't send.
function score.cut(words, most)
    local said = tostring(words or "")
    if #said <= most then
        return said
    end
    local keep = most - 3
    -- The byte after the last whole character that fits.
    local stop = keep + 1
    while stop > 1 do
        local byte = string.byte(said, stop)
        -- A byte that doesn't continue a character (not 10xxxxxx) starts one.
        if byte == nil or byte < 0x80 or byte >= 0xC0 then
            break
        end
        stop -= 1
    end
    return said:sub(1, stop - 1) .. "..."
end

local function cell(words)
    return score.cut(words, MOST_CELL)
end

-- A grade and its colour for a score from 0 to 100.
function score.grade(n, checked)
    if not checked then
        return "Not checked", "neutral"
    elseif n >= 90 then
        return "Healthy", "success"
    elseif n >= 75 then
        return "Good", "info"
    elseif n >= 50 then
        return "Needs work", "warning"
    end
    return "Unwell", "error"
end

-- The progress bar's colour for a grade's.
local BAR = { success = "success", info = "accent", warning = "warning", error = "error", neutral = "neutral" }

local Report = {}
Report.__index = Report

function score.new(areas)
    local by_id = {}
    for _, area in areas do
        by_id[area.id] = { id = area.id, label = area.label, found = {}, skipped = nil }
    end
    return setmetatable({ areas = areas, by_id = by_id, findings = {} }, Report)
end

function Report:add(id, level, what, fix)
    local area = self.by_id[id]
    local finding = { area = id, level = level, what = tostring(what), fix = tostring(fix or "") }
    table.insert(area.found, finding)
    table.insert(self.findings, finding)
end

-- `couldnt` marks an area the check wanted but this Studio couldn't run,
-- such as play refused: the score leaves it out and says so.
function Report:skip(id, why, couldnt)
    self.by_id[id].skipped = tostring(why or "Skipped.")
    self.by_id[id].missed = couldnt == true
end

-- An area's score: 100 less what its findings cost, at least 0.
local function area_score(area)
    local n = 100
    for _, finding in area.found do
        n -= COST[finding.level] or 0
    end
    return math.max(n, 0)
end

-- Counts of each level in `found`.
local function tally(found)
    local counts = { error = 0, warning = 0, tip = 0, note = 0 }
    for _, finding in found do
        counts[finding.level] += 1
    end
    return counts
end

-- "2 to fix, 1 worth fixing, 3 tips, 1 note", or `none`.
local function counted(counts, none)
    local parts = {}
    if counts.error > 0 then
        table.insert(parts, string.format("%d to fix", counts.error))
    end
    if counts.warning > 0 then
        table.insert(parts, string.format("%d worth fixing", counts.warning))
    end
    if counts.tip > 0 then
        table.insert(parts, string.format("%d %s", counts.tip, counts.tip == 1 and "tip" or "tips"))
    end
    if (counts.note or 0) > 0 then
        table.insert(parts, string.format("%d %s", counts.note, counts.note == 1 and "note" or "notes"))
    end
    if #parts == 0 then
        return none
    end
    return table.concat(parts, ", ")
end
score.counted = counted

-- The game's score, grade and words, with each area's.
function Report:finish()
    local areas = {}
    local total, checked, missed = 0, 0, 0
    for _, info in self.areas do
        local area = self.by_id[info.id]
        if area.skipped then
            if area.missed then
                missed += 1
            end
            table.insert(areas, {
                id = info.id,
                label = info.label,
                checked = false,
                skipped = area.skipped,
                missed = area.missed or nil,
            })
        else
            local n = area_score(area)
            local counts = tally(area.found)
            total += n
            checked += 1
            table.insert(areas, {
                id = info.id,
                label = info.label,
                checked = true,
                score = n,
                errors = counts.error,
                warnings = counts.warning,
                tips = counts.tip,
                notes = counts.note,
            })
        end
    end
    local counts = tally(self.findings)
    local n = 0
    if checked > 0 then
        n = math.floor(total / checked + 0.5)
    end
    if counts.error > 0 then
        n = math.min(n, CAP_WITH_ERRORS)
    end
    local grade = score.grade(n, checked > 0)
    -- Worst first, then in the areas' order, then as found.
    local order = {}
    for i, info in self.areas do
        order[info.id] = i
    end
    local findings = {}
    for i, finding in self.findings do
        findings[i] = finding
        finding.seen = i
    end
    table.sort(findings, function(a, b)
        if a.level ~= b.level then
            return LEVEL_ORDER[a.level] < LEVEL_ORDER[b.level]
        end
        if a.area ~= b.area then
            return order[a.area] < order[b.area]
        end
        return a.seen < b.seen
    end)
    local plain = {}
    for i, finding in findings do
        plain[i] = { area = finding.area, level = finding.level, what = finding.what, fix = finding.fix }
    end
    local summary
    if checked == 0 then
        summary = "Nothing was checked: every area is off or couldn't run here, so there is no score."
    else
        summary = string.format(
            "%s, %d out of 100. Checked %d %s: %s.",
            grade,
            n,
            checked,
            checked == 1 and "area" or "areas",
            counted(counts, "nothing to fix")
        )
        if missed > 0 then
            summary ..= string.format(
                " %d %s couldn't run here, so the score leaves %s out.",
                missed,
                missed == 1 and "area" or "areas",
                missed == 1 and "it" or "them"
            )
        end
    end
    return {
        score = n,
        grade = grade,
        checked = checked,
        missed = missed,
        errors = counts.error,
        warnings = counts.warning,
        tips = counts.tip,
        notes = counts.note,
        areas = areas,
        findings = plain,
        summary = summary,
    }
end

-- The table tone of each grade's colour, for a Badge cell.
local TONE = { success = "success", info = "info", warning = "warning", error = "error", neutral = "neutral" }

-- A damaged or old history entry must not prevent a new check. Copy
-- only the small summary fields and derive the badge from the score.
function score.history(kept, limit)
    local rows = {}
    if type(kept) ~= "table" then
        return rows
    end
    for i = math.max(1, #kept - limit + 1), #kept do
        local row = kept[i]
        if type(row) ~= "table" or (row.depth ~= "quick" and row.depth ~= "full") then
            continue
        end
        local n, run, found = tonumber(row.score), tonumber(row.run), tonumber(row.found)
        if not (n and n >= 0 and n <= 100 and n % 1 == 0 and row.grade ~= "Not checked"
            and run and run >= 1 and run < 1e9 and run % 1 == 0) then
            continue
        end
        table.insert(rows, {
            run = run,
            depth = row.depth,
            score = n,
            grade = score.grade(n, true),
            found = found and found >= 0 and found < 1e9 and math.floor(found) or 0,
            version = type(row.version) == "string" and cell(row.version) or "",
            coverage = type(row.coverage) == "string" and cell(row.coverage) or "",
        })
    end
    return rows
end

-- The popup's values for a finished check: `health.json` binds each.
-- `detail` is the line under the score: what was checked and how the
-- score moved, leaving out the grade and counts the card already shows.
function score.panel_state(result, history, detail, most_rows)
    local grade, variant = score.grade(result.score, result.checked > 0)
    local state = {
        detail_words = cell(detail),
        score = result.score,
        score_words = result.checked > 0 and tostring(result.score) or "—",
        score_variant = BAR[variant],
        grade = grade,
        grade_variant = variant,
        found_words = result.checked == 0 and "No score" or counted(
            { error = result.errors, warning = result.warnings, tip = result.tips, note = result.notes },
            "Nothing to fix"
        ),
        -- What the sidebar's What to fix counts: notes are not things to fix.
        found_count = math.min(result.errors + result.warnings + result.tips, 9999),
    }
    if #result.findings > most_rows then
        state.found_words ..= string.format(" (showing the first %d)", most_rows)
    end
    local labels = {}
    local areas = {}
    for _, area in result.areas do
        labels[area.id] = area.label
        if area.checked then
            local area_grade, area_variant = score.grade(area.score, true)
            if area.errors > 0 then
                area_grade, area_variant = LEVEL_WORDS.error, "error"
            end
            table.insert(areas, {
                area = area.label,
                part = area.score / 100,
                grade = area_grade,
                tone = TONE[area_variant],
                words = cell(counted({
                    error = area.errors,
                    warning = area.warnings,
                    tip = area.tips,
                    note = area.notes,
                }, "No problems found.")),
            })
        else
            -- An area that couldn't run is a gap in the score, not a choice.
            table.insert(areas, {
                area = area.label,
                grade = area.missed and "Couldn't run" or "Skipped",
                tone = area.missed and "warning" or "neutral",
                words = cell(area.skipped),
            })
        end
    end
    state.area_rows = areas
    local rows = {}
    for i, finding in result.findings do
        if i > most_rows then
            break
        end
        table.insert(rows, {
            level = LEVEL_WORDS[finding.level],
            area = labels[finding.area] or finding.area,
            what = cell(finding.what),
            fix = cell(finding.fix),
        })
    end
    state.findings = rows
    local past = {}
    for i = #history, 1, -1 do
        local run = history[i]
        local n = math.clamp(tonumber(run.score) or 0, 0, 100)
        local _, run_variant = score.grade(n, true)
        table.insert(past, {
            run = tonumber(run.run) or i,
            depth = run.depth == "full" and "Full" or "Quick",
            score = n,
            part = n / 100,
            grade = tostring(run.grade or ""),
            tone = TONE[run_variant],
            found = tonumber(run.found) or 0,
        })
    end
    state.history = past
    return state
end

return score
