-- Project Health: checks any game, of any kind, and fills the plugin's
-- popup with what to fix first. It only reads the game and plays copies
-- of it, so it never changes what the person made.
--
-- Each area asks the Studio's own checks and turns what
-- they say into findings: a level, what is wrong and how to fix it, in
-- words the person and the assistant can act on. An area that can't run
-- here, or that the person left off, is skipped and isn't scored.

local score = require("./score")

-- The areas, in the order the popup shows them. `full` areas run only in
-- a full check: they play the game or draw it, which takes seconds. The
-- same ids are the tool's `areas` enum (check_health.json), and each is
-- one row of the popup's Areas table (health.json); the Studio test
-- checks they agree.
local AREAS = {
    { id = "game", label = "Game file", icon = "file", full = false },
    { id = "content", label = "Content", icon = "cube", full = false },
    { id = "screens", label = "Screens", icon = "screens", full = false },
    { id = "world", label = "World", icon = "map", full = false },
    { id = "tests", label = "Tests", icon = "proven", full = false },
    { id = "play", label = "Play", icon = "play", full = true },
    { id = "speed", label = "Speed", icon = "gauge", full = true },
    { id = "looks", label = "Looks", icon = "eye", full = true },
}

-- Generous lines a small, quick game stays well inside. Past them the
-- finding says what to do, never that the game is wrong to be big.
local MANY_TRIANGLES_DRAWN = 3000000
local HEAVY_MODEL = 1000000
local LONG_FILE_LINES = 1500
-- Unused assets named in one finding.
local UNUSED_NAMED = 4
-- Terrains checked, so a game with many planes stays quick.
local MOST_TERRAINS = 4
-- Runs kept in the history.
local HISTORY = 8
-- Rows the findings table shows.
local MOST_ROWS = 60
-- How long the play area plays, in game seconds.
local PLAY_SECONDS = 4
-- The order the areas run in, which isn't the order they show. A run has
-- half a minute in all: the frame measure and the picture check need only
-- 3 seconds left to start and then take what they take, while a play and
-- the saved tests are given only what is left, less 2 seconds. So the
-- quick reads go first, then the two that draw, then the play, and the
-- tests last, with whatever time remains.
local RUN_ORDER = { "game", "content", "screens", "world", "looks", "speed", "play", "tests" }
-- The popup's values the person sets, kept through a check: write_panel
-- replaces the whole state, so a check that left them out would put the
-- switches back on after every press.
local PERSON_KEYS = { "include_world", "include_tests", "include_play", "include_speed", "include_looks" }

local function text_of(value)
    if type(value) == "string" then
        return value
    end
    return tostring(value)
end

-- Calls the Studio, giving nil and the reason when it refuses.
local function ask(call, args)
    local ok, answer = pcall(call, args)
    if ok and type(answer) == "table" then
        return answer, nil
    end
    if ok then
        return nil, "The Studio returned no report."
    end
    return nil, text_of(answer)
end

-- Refusals the Studio words for a plugin's maker, said for the person.
local PLAIN_REFUSALS = {
    {
        "of the run's whole time",
        "There wasn't enough of the check's half a minute left for it. Check this area on its own.",
    },
    {
        "at most %d+ times",
        "The check had already played the game as often as one check may. Check this area on its own.",
    },
    { "can't draw on this device", "This computer can't draw the game, so this area can't run here." },
    { "can't draw pictures", "This Studio can't draw the game, so this area can't run here." },
}

-- The first sentence of a refusal, short enough for a table cell.
local function short_reason(why)
    local said = tostring(why or "")
    said = said:gsub("^[^:]*:%d+: ", "")
    for _, plain in PLAIN_REFUSALS do
        if string.find(said, plain[1]) then
            return plain[2]
        end
    end
    said = score.cut(said, 160)
    said = said:gsub("^%l", string.upper)
    if not string.find(said, "[%.!?]$") then
        said ..= "."
    end
    return said
end

local function list_of(value)
    if type(value) == "table" then
        return value
    end
    return {}
end

-- The number at the start of `line` after `label`, such as the 120 in
-- "tree: 120 triangles, on 4 objects".
local function number_after(line, pattern)
    local found = string.match(line, pattern)
    if found then
        return tonumber(found)
    end
    return nil
end

-- Area checks. Each takes the run's `found` list for its area (`add`) and
-- what it needs, and says nothing back: a refusal it can't work round
-- calls `skip`.

local function check_game(add, skip, outline)
    if outline == nil then
        skip("The game couldn't be read.", true)
        return
    end
    for _, problem in list_of(outline.problems) do
        add("error", text_of(problem), "Ask the assistant to fix it: it names the object or file.")
    end
    for _, waiting in list_of(outline.waiting) do
        add(
            "note",
            "Still waiting: " .. text_of(waiting),
            "Nothing to do: it finishes on its own. Check again once it has."
        )
    end
    if outline.cut then
        add(
            "note",
            "The game is too long to read at once, so some of it was only outlined.",
            "Nothing to do. Big games read in parts."
        )
    end
end

local function check_content(add, skip, overview, unused)
    if overview == nil then
        skip("The game's overview couldn't be read.", true)
        return
    end
    local counts = overview.counts or {}
    local objects = tonumber(counts.objects) or 0
    local scenes = tonumber(counts.scenes) or 0
    -- A game made of screens (a quiz, a card game, a story told in menus)
    -- plays on them and needs no objects, scene or controls of its own.
    local screens = tonumber(counts.screens) or 0
    if screens > 0 and objects == 0 then
        -- Nothing to say: its screens are the game.
    elseif scenes == 0 then
        add("error", "The game has no scenes.", "Ask the assistant to make the first scene.")
    elseif objects == 0 then
        add(
            "error",
            "The game has no objects yet, so there is nothing to play.",
            "Describe the game to the assistant and it builds the first scene."
        )
    end
    for _, line in list_of(overview.scenes) do
        local id, name = string.match(text_of(line), "^(%S+) %((.-)%): 0 objects")
        if id and scenes > 1 and screens == 0 then
            add(
                "warning",
                string.format("Scene %s (%s) is empty.", id, name),
                "Fill it, or remove it if the game no longer goes there."
            )
        end
    end
    local controls = tonumber(counts.controls) or 0
    if objects > 0 and controls == 0 and screens == 0 then
        add(
            "tip",
            "The game names no controls, so a player can only click.",
            "If the player should move or act, ask the assistant to add controls."
        )
    end
    for _, line in list_of(overview.models_by_triangles_drawn) do
        local said = text_of(line)
        local id = string.match(said, "^(.-):")
        local triangles = number_after(said, ": (%d+) triangles") or 0
        local on = number_after(said, "on (%d+) objects") or 0
        local drawn = triangles * math.max(on, 1)
        if on > 0 and drawn > MANY_TRIANGLES_DRAWN then
            add(
                "warning",
                string.format(
                    "Model %s draws %s triangles across %d objects.",
                    id or "?",
                    score.thousands(drawn),
                    on
                ),
                "Use a lighter version of it, or a simpler one far away (level of detail)."
            )
        elseif triangles > HEAVY_MODEL then
            add(
                "tip",
                string.format("Model %s has %s triangles.", id or "?", score.thousands(triangles)),
                "A lighter version loads faster and draws faster."
            )
        end
    end
    for _, line in list_of(overview.longest_files) do
        local said = text_of(line)
        local path = string.match(said, "^(.-):")
        local lines = number_after(said, ": (%d+) lines") or 0
        if path and lines > LONG_FILE_LINES and string.match(path, "%.luau$") then
            add(
                "tip",
                string.format("%s is %s lines long.", path, score.thousands(lines)),
                "Split it into modules, so each part is easy to read and change."
            )
        end
    end
    if unused ~= nil then
        -- `unused` rows are assets nothing refers to; `maybe_used` ones a
        -- script may name at run time, which are kept and not counted.
        local rows = list_of(unused.unused)
        local matched = tonumber(unused.unused_count) or #rows
        if matched > 0 then
            local shown = {}
            for i = 1, math.min(#rows, UNUSED_NAMED) do
                local row = rows[i]
                local id = type(row) == "table" and row.id or row
                table.insert(shown, text_of(id))
            end
            local named = ""
            if #shown > 0 then
                named = " (" .. table.concat(shown, ", ") .. (matched > #shown and ", ..." or "") .. ")"
            end
            add(
                "tip",
                string.format(
                    "%d %s the game doesn't use%s.",
                    matched,
                    matched == 1 and "asset" or "assets",
                    named
                ),
                "Remove what you won't use: the game downloads and opens faster."
            )
        end
    end
end

local function check_screens(add, skip, screens)
    if screens == nil then
        skip("The screens couldn't be checked.", true)
        return
    end
    for _, problem in list_of(screens.problems) do
        add("error", text_of(problem), "Ask the assistant to fix the screen it names.")
    end
    for _, finding in list_of(screens.findings) do
        local said = type(finding) == "table" and (finding.message or finding.text or finding.finding)
            or finding
        add("warning", text_of(said), "Ask the assistant to fix the screen it names.")
    end
end

local function check_world(add, skip, roads, terrains, more_terrains, refused)
    local any = false
    if roads ~= nil then
        for _, scene in list_of(roads.scenes) do
            if (tonumber(scene.roads) or 0) > 0 or (tonumber(scene.lanes) or 0) > 0 then
                any = true
            end
            local findings = list_of(scene.findings)
            local kinds = {}
            local order = {}
            for _, finding in findings do
                local kind = text_of(finding.kind or "road problem")
                if kinds[kind] == nil then
                    kinds[kind] = 0
                    table.insert(order, kind)
                end
                kinds[kind] += 1
            end
            local more = tonumber(scene.more) or 0
            for _, kind in order do
                local n = kinds[kind]
                add(
                    "warning",
                    string.format(
                        "Roads in %s: %s%s.",
                        text_of(scene.scene),
                        kind:gsub("_", " "),
                        n > 1 and string.format(" (%d places)", n) or ""
                    ),
                    "Ask the assistant to check the roads: each finding names its fix."
                )
            end
            if more > 0 then
                add(
                    "tip",
                    string.format("%d more road findings in %s.", more, text_of(scene.scene)),
                    "Ask the assistant to check the roads for the full list."
                )
            end
        end
    end
    if more_terrains then
        add(
            "note",
            string.format(
                "The game has more than %d flat or sculpted grounds; the first %d were checked.",
                MOST_TERRAINS,
                MOST_TERRAINS
            ),
            "Ask the assistant to check the terrain of the others."
        )
    end
    for _, terrain in terrains do
        any = true
        for _, finding in list_of(terrain.answer.findings) do
            add(
                "warning",
                string.format("Ground %s: %s", terrain.id, text_of(finding.message)),
                "Ask the assistant to check the terrain: it names the stroke or setting to change."
            )
        end
    end
    if not any then
        if refused then
            skip(refused, true)
        else
            skip("The game has no roads or sculpted ground to check.")
        end
    end
end

-- What one test's result says: "passed", "failed", "incomplete" (it
-- stopped before it finished, such as when the run's time ran out) or nil
-- when there is none.
local function outcome_of(result)
    if type(result) ~= "table" then
        return nil
    end
    local status = text_of(result.status or "")
    if status == "incomplete" then
        return "incomplete"
    elseif status == "failed" or status == "fail" or status == "error" then
        return "failed"
    elseif status == "passed" or result.passed == true then
        return "passed"
    elseif result.passed == false then
        return "failed"
    end
    return nil
end

-- A test the person parked as a known failure, with why when it says.
local function parked_words(parked)
    if parked == nil or parked == false then
        return nil
    end
    if type(parked) == "table" then
        local why = parked.why or parked.issue
        return why and text_of(why) or ""
    end
    return text_of(parked)
end

local function parked_finding(add, name, parked)
    add(
        "note",
        string.format(
            "Test %s is parked as a known failure%s",
            name,
            parked ~= "" and (": " .. score.cut(parked, 160)) or "."
        ),
        "Nothing new: unpark it once it is fixed, so it counts again."
    )
end

local function check_tests(add, skip, listed, ran, ran_refused, full)
    if listed == nil or type(listed.tests) ~= "table" then
        skip("The game's tests couldn't be listed.", true)
        return
    end
    local tests = list_of(listed.tests)
    if #tests == 0 then
        add(
            "tip",
            "The game has no saved tests, so nothing proves it still plays after a change.",
            "Ask the assistant to save a test for the game's main goal."
        )
        return
    end
    -- Cached results belong to a quick check. A refused full run must
    -- never turn into a reassuring score based on older results.
    if full and ran == nil then
        skip(short_reason(ran_refused or "The saved tests couldn't run here."), true)
        return
    end
    local parked_of = {}
    for _, test in tests do
        if type(test) == "table" and test.id ~= nil then
            parked_of[text_of(test.id)] = parked_words(test.parked)
        end
    end
    if ran ~= nil then
        local unfinished, complete = 0, 0
        for _, result in list_of(ran.results) do
            if type(result) ~= "table" then
                unfinished += 1
                continue
            end
            local name = text_of(result.name or result.id or "?")
            local parked = parked_words(result.parked) or parked_of[text_of(result.id or "")]
            local outcome = outcome_of(result)
            if parked ~= nil and outcome ~= "passed" then
                parked_finding(add, name, parked)
            elseif outcome == "failed" then
                complete += 1
                local why = list_of(result.problems)[1]
                add(
                    "error",
                    string.format("Test %s fails%s", name, why and (": " .. text_of(why)) or "."),
                    "Ask the assistant to read the test's result and fix what broke."
                )
            elseif outcome == "passed" then
                complete += 1
            else
                unfinished += 1
            end
        end
        if unfinished > 0 or ran.status == "incomplete" or #list_of(ran.results) < #tests then
            if complete == 0 then
                skip("No saved test finished with a usable result. Try the Tests area on its own.", true)
            else
                add("note", "Some saved tests have no final result.", "Run the Tests area on its own to check them.")
            end
        end
        return
    end
    local stale = 0
    for _, test in tests do
        if type(test) ~= "table" then
            add("note", "A saved test couldn't be read.", "Inspect the saved tests before relying on this score.")
            continue
        end
        local name = text_of(test.name or test.id or "?")
        local parked = parked_words(test.parked)
        local outcome = outcome_of(test.last_result)
        if parked ~= nil and outcome ~= "passed" then
            parked_finding(add, name, parked)
        elseif outcome == "failed" and test.current ~= false then
            add(
                "error",
                string.format("Test %s failed when it last ran.", name),
                "Run a full check, or ask the assistant to run and fix it."
            )
        elseif outcome == "failed" then
            -- It failed on an older version of the game: the change since
            -- may have fixed it, so it isn't counted as broken.
            add(
                "tip",
                string.format("Test %s failed before the game's latest changes.", name),
                "A full check runs it again on the game as it is."
            )
        elseif test.current == false then
            stale += 1
        end
    end
    if stale > 0 then
        add(
            "tip",
            string.format(
                "%d %s last ran before the game's latest changes.",
                stale,
                stale == 1 and "test" or "tests"
            ),
            "A full check runs them again."
        )
    end
end

local function check_play(add, skip, played, refused)
    if played == nil then
        skip(refused and short_reason(refused) or "The game couldn't be played here.", true)
        return
    end
    local problems = {}
    for _, problem in list_of(played.problems) do
        local said = text_of(problem)
        table.insert(problems, said)
        add("error", "While playing: " .. said, "Ask the assistant to fix it: it says where.")
    end
    -- A failed check that only repeats a problem above (the playtest's own
    -- "no script fault" check quotes the fault) is left out.
    local function repeats(detail)
        for _, said in problems do
            if said ~= "" and string.find(detail, said, 1, true) then
                return true
            end
        end
        return false
    end
    for _, check in list_of(played.checks) do
        if check.passed == false and not repeats(text_of(check.detail or "")) then
            add(
                "warning",
                string.format("%s: %s", text_of(check.check), text_of(check.detail or "didn't hold")),
                "Ask the assistant to playtest and fix it."
            )
        end
    end
end

-- Advice from measure_game_frames: each a `rule`, a `cause` and a
-- `suggestion` naming the game's own keys.
local ADVICE_ERRORS = { missing_model = true }
local ADVICE_WARNINGS = { slow_frame = true, objects_over_limit = true, many_triangles = true, many_calls = true }
-- The frame report's rules about how a game looks rather than what it
-- costs (the engine's `Advice::LOOK_RULES`): the Looks area says them,
-- from the picture check, so Speed doesn't score a style choice.
local LOOK_RULES = {
    stylised_tone_curve = true,
    flat_light_over_bounced = true,
    exposure_without_curve = true,
    bloom_everywhere = true,
    faint_depth_of_field = true,
    pixel_camera_perspective = true,
    sky_picture_soft = true,
}

local function check_speed(add, skip, frames, refused)
    if frames == nil then
        skip(refused and short_reason(refused) or "The game's frames couldn't be measured here.", true)
        return
    end
    for _, advice in list_of(frames.advice) do
        if type(advice) == "table" and LOOK_RULES[text_of(advice.rule or "")] then
            -- Said by Looks.
        elseif type(advice) == "table" then
            local rule = text_of(advice.rule or "")
            local level = (ADVICE_ERRORS[rule] and "error") or (ADVICE_WARNINGS[rule] and "warning") or "tip"
            add(
                level,
                text_of(advice.cause or rule),
                advice.suggestion and text_of(advice.suggestion) or "Ask the assistant to tune the game's speed."
            )
        elseif advice ~= nil then
            add("tip", text_of(advice), "Ask the assistant to tune the game's speed.")
        end
    end
end

-- Glitches from check_game_picture: each a `glitch`, `what` shows it,
-- its `detail` and, when known, the renderer's `cause`.
local function check_looks(add, skip, picture, refused)
    if picture == nil then
        skip(refused and short_reason(refused) or "The game couldn't be drawn here.", true)
        return
    end
    local findings = list_of(picture.findings)
    for _, finding in findings do
        if type(finding) == "table" then
            local glitch = text_of(finding.glitch or "glitch"):gsub("_", " ")
            local what = string.format("%s on %s", glitch:gsub("^%l", string.upper), text_of(finding.what or "the picture"))
            if finding.detail then
                what ..= ": " .. text_of(finding.detail)
            end
            if finding.fault == "engine" then
                -- The engine's to fix: the game can't, so it isn't scored.
                local fix = "Keep the game unchanged. If you choose to report this, share only a minimal example without private details."
                if finding.cause then
                    fix = "Likely from " .. text_of(finding.cause) .. ". " .. fix
                end
                add("note", what, fix)
            else
                local fix = "Ask the assistant to check the picture and fix the glitch."
                if finding.cause then
                    fix = "Likely from " .. text_of(finding.cause) .. ". " .. fix
                end
                add("warning", what, fix)
            end
        else
            add("warning", text_of(finding), "Ask the assistant to check the picture and fix the glitch.")
        end
    end
    for _, advice in list_of(picture.look_advice) do
        if type(advice) == "table" then
            add(
                "tip",
                text_of(advice.cause or advice.rule or "The look could be better."),
                advice.suggestion and text_of(advice.suggestion) or "Ask the assistant to check the game's look."
            )
        end
    end
    if picture.steady == false and #findings == 0 then
        add(
            "note",
            "The picture was still changing when it was checked.",
            "Nothing wrong yet: check again once the game has settled."
        )
    end
end

-- Finds the game's sculpted terrains: 3D objects whose shape is a plane.
local function terrains_of(space3d)
    if not space3d then
        return {}
    end
    local found, _ = ask(studio.query_game, {
        ask = "objects",
        settings = { "shape = plane" },
        group = false,
        limit = MOST_TERRAINS + 1,
    })
    local ids = {}
    if found == nil then
        return ids, false
    end
    for _, line in list_of(found.objects) do
        local id = string.match(text_of(line), "^(%S+)")
        if id then
            table.insert(ids, (id:gsub(":$", "")))
        end
    end
    local more = #ids > MOST_TERRAINS or found.next ~= nil
    while #ids > MOST_TERRAINS do
        table.remove(ids)
    end
    return ids, more
end

-- What the person or the assistant chose, with the defaults.
local function options_of(arguments)
    local args = arguments or {}
    local depth = args.depth == "full" and "full" or "quick"
    local only = nil
    if type(args.areas) == "table" and #args.areas > 0 then
        only = {}
        for _, id in args.areas do
            only[text_of(id)] = true
        end
    end
    local function on(key)
        return args[key] ~= false
    end
    return {
        depth = depth,
        only = only,
        play = on("include_play"),
        tests = on("include_tests"),
        speed = on("include_speed"),
        looks = on("include_looks"),
        world = on("include_world"),
    }
end

function run(input)
    local options = options_of(input.arguments)
    local full = options.depth == "full"
    local wanted = {}
    for _, area in AREAS do
        local chosen = options.only == nil or options.only[area.id] == true
        local switched = (area.id ~= "play" or options.play)
            and (area.id ~= "tests" or options.tests)
            and (area.id ~= "speed" or options.speed)
            and (area.id ~= "looks" or options.looks)
            and (area.id ~= "world" or options.world)
        wanted[area.id] = chosen and switched and (full or not area.full)
    end

    local report = score.new(AREAS)
    local function area(id)
        return function(level, what, fix)
            report:add(id, level, what, fix)
        end, function(why, couldnt)
            report:skip(id, why, couldnt)
        end
    end
    local step, steps = 0, 0
    for _, area_ in AREAS do
        if wanted[area_.id] then
            steps += 1
        end
    end
    local function progress(words)
        step += 1
        pcall(studio.show_progress, { done = math.min(step / math.max(steps, 1), 1), words = words })
    end

    -- One read of the outline serves the game area and the world area.
    local outline, outline_refused
    if wanted.game or wanted.world then
        outline, outline_refused = ask(studio.read_game, {})
    end
    local overview, _ = ask(studio.query_game, { ask = "overview" })
    local version = overview and overview.as_of or nil
    local counts = list_of(overview and overview.counts)
    local space3d = outline ~= nil and string.find(text_of(outline.text), "space 3d", 1, true) ~= nil

    local by_id = {}
    for _, it in AREAS do
        by_id[it.id] = it
    end
    for _, id in RUN_ORDER do
        local it = by_id[id]
        local add, skip = area(id)
        if not wanted[id] then
            if it.full and not full then
                skip("Runs in a full check.")
            else
                skip("Left off in the settings.")
            end
        elseif id == "game" then
            progress("Reading the game")
            if outline == nil then
                skip(short_reason(outline_refused), true)
            else
                check_game(add, skip, outline)
            end
        elseif id == "content" then
            progress("Weighing the content")
            local unused, _ = ask(studio.query_game, { ask = "unused", limit = UNUSED_NAMED })
            check_content(add, skip, overview, unused)
        elseif id == "screens" then
            progress("Checking the screens")
            if tonumber(counts.screens) == 0 then
                skip("The game has no screens of its own.")
            else
                local screens, refused = ask(studio.read_game, { screens = "check" })
                if screens == nil then
                    skip(short_reason(refused), true)
                else
                    check_screens(add, skip, screens)
                end
            end
        elseif id == "world" then
            progress("Checking roads and ground")
            local roads, refused = ask(studio.check_roads, {})
            local terrains = {}
            local planes, more_terrains = terrains_of(space3d)
            for _, terrain in planes do
                local answer, _ = ask(studio.check_terrain, { terrain = terrain })
                if answer ~= nil and not string.find(text_of(answer.text), "hasn't been sculpted", 1, true) then
                    table.insert(terrains, { id = terrain, answer = answer })
                end
            end
            check_world(add, skip, roads, terrains, more_terrains, roads == nil and short_reason(refused) or nil)
        elseif id == "tests" then
            progress("Looking at the tests")
            local listed, _ = ask(studio.list_game_tests, {})
            local ran, ran_refused = nil, nil
            if full and listed ~= nil and #list_of(listed.tests) > 0 then
                ran, ran_refused = ask(studio.run_game_tests, {})
            end
            check_tests(add, skip, listed, ran, ran_refused, full)
        elseif id == "play" then
            progress("Playing the game")
            local played, refused = ask(studio.playtest_game, {
                seconds = PLAY_SECONDS,
                look_only = true,
                budget_seconds = 8,
            })
            check_play(add, skip, played, refused)
        elseif id == "speed" then
            progress("Measuring the frame rate")
            local frames, refused = ask(studio.measure_game_frames, {})
            check_speed(add, skip, frames, refused)
        elseif id == "looks" then
            progress("Watching the picture")
            local picture, refused = ask(studio.check_game_picture, {})
            check_looks(add, skip, picture, refused)
        end
    end

    local result = report:finish()
    local kept, _ = ask(studio.read_store, { key = "history" })
    local history = score.history(kept, HISTORY)
    local before = history[#history]
    -- Compare only runs that actually covered the same areas. Turning
    -- off Play or losing access to a graphics device can change a score.
    local checked_ids = {}
    for _, row in result.areas do
        if row.checked then
            table.insert(checked_ids, row.id)
        end
    end
    local coverage = table.concat(checked_ids, ",")
    local same = nil
    for i = #history, 1, -1 do
        if history[i].depth == options.depth and history[i].coverage == coverage then
            same = history[i]
            break
        end
    end
    local run_number = (before and tonumber(before.run) or 0) + 1
    local trend = ""
    if result.checked == 0 then
        -- Nothing was checked, so there is no score to keep or compare.
        run_number -= 1
    else
        if same ~= nil and tonumber(same.score) then
            local moved = result.score - tonumber(same.score)
            local unchanged = version ~= nil and same.version == text_of(version)
            if moved > 0 then
                trend = string.format(" Up %d since the last %s check of these areas.", moved, options.depth)
            elseif moved < 0 then
                trend = string.format(" Down %d since the last %s check of these areas.", -moved, options.depth)
            elseif unchanged then
                trend = " The same as the last matching check on this game version."
            else
                trend = " The same as the last matching check."
            end
        end
        table.insert(history, {
            run = run_number,
            depth = options.depth,
            coverage = coverage,
            score = result.score,
            grade = result.grade,
            found = result.errors + result.warnings + result.tips,
            version = version and text_of(version) or "",
        })
        while #history > HISTORY do
            table.remove(history, 1)
        end
        local stored, why = pcall(studio.write_store, { key = "history", value = history })
        if not stored then
            pcall(studio.log, "Project Health couldn't keep its history: " .. text_of(why))
        end
    end

    local says = result.summary .. trend
    if #result.findings > MOST_ROWS then
        says ..= string.format(" The popup shows the first %d findings.", MOST_ROWS)
    end
    local detail
    if result.checked == 0 then
        detail = result.summary
    else
        local skipped = #result.areas - result.checked - result.missed
        detail = string.format(
            "%s check, run %d. Checked %d %s%s%s.%s",
            full and "Full" or "Quick",
            run_number,
            result.checked,
            result.checked == 1 and "area" or "areas",
            skipped > 0 and string.format(", skipped %d", skipped) or "",
            result.missed > 0 and string.format(", %d couldn't run here", result.missed) or "",
            trend
        )
    end

    local state = score.panel_state(result, history, detail, MOST_ROWS)
    -- What the person set in the popup stays as they set it.
    local now, _ = ask(studio.read_panel, { part = "health" })
    if type(now) == "table" then
        for _, key in PERSON_KEYS do
            if now[key] ~= nil then
                state[key] = now[key]
            end
        end
    end
    local shown, unshown = pcall(studio.write_panel, { part = "health", state = state })
    if not shown then
        pcall(studio.log, "Project Health couldn't fill its popup: " .. text_of(unshown))
    end

    return {
        says = says,
        checked = result.checked,
        missed = result.missed,
        score = result.score,
        grade = result.grade,
        depth = options.depth,
        areas = result.areas,
        findings = result.findings,
    }
end
