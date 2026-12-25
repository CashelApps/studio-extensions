-- The kit's screens: the talk box, the objective tracker with its markers
-- and banners on the HUD, and the journal, a screen of its own.
--
-- What is the same in every game and what is this game's own are apart:
-- - the look is one block of `--dq-` variables in the style sheet every
--   screen shares, so the kit's screens and the game's are restyled in
--   one place;
-- - the HUD's block holds the talk box and the tracker, and is written
--   only when someone asks for it, so its styling can be made the game's;
-- - who has a quest to give, and the journal's pages, are the quests'
--   own, and are written again each time a quest is built.

local progress = require("./cashel/progress")
local quest = require("./core/quest")
local util = require("./util")

local screens = {}

screens.HUD = "hud"
screens.THEME = "theme"

-- The most text a screen holds, a little under what the game allows.
local MOST_BYTES = 125000

-- Marks round each part the kit writes, so it finds them again.
local function html_marks(name: string)
	return { "<!-- dialogue-quests:" .. name .. " -->", "<!-- /dialogue-quests:" .. name .. " -->" }
end
local MARKS = {
	talk = html_marks("talk"),
	givers = html_marks("givers"),
	pages = html_marks("pages"),
	look = { "/* dialogue-quests:look */", "/* /dialogue-quests:look */" },
}

--- Each look: the boxes' colour, the ink on them, the accent and the ink
--- on that, what is good and bad, a soft fill, the edge with its width and
--- corner, the fonts for words and for titles, and the shadow. The fonts
--- are families of the open font library: until a game has one, its own
--- font stands in. `extra` is what else makes the look its own.
screens.LOOKS = {
	plain = {
		bg = "#14161ce6",
		ink = "#f2f2f2",
		accent = "#8ecbff",
		on = "#0b1420",
		good = "#86e5a8",
		bad = "#ff9c93",
		soft = "#ffffff17",
		edge = "#ffffff33",
		line = "1px",
		radius = "10px",
		font = '"Figtree", sans-serif',
		title = '"Figtree", sans-serif',
		shadow = "0 6px 24px #0008",
	},
	minimal = {
		bg = "#0b0c0fb8",
		ink = "#ffffff",
		accent = "#ffffff",
		on = "#0b0c0f",
		good = "#a8f0c0",
		bad = "#ffb0a8",
		soft = "#ffffff1f",
		edge = "#ffffff00",
		line = "0px",
		radius = "4px",
		font = '"Outfit", sans-serif',
		title = '"Outfit", sans-serif',
		shadow = "0 0 0 #0000",
		extra = {
			'.dq-ui .dq-quest, .dq-ui.dq-talk { border-left: 3px solid var(--dq-accent); }',
		},
	},
	fantasy = {
		bg = "#1d1610f2",
		ink = "#f4e8d0",
		accent = "#eabf67",
		on = "#1d1610",
		good = "#b9d98a",
		bad = "#f09a7e",
		soft = "#eabf671f",
		edge = "#a67c3a",
		line = "2px",
		radius = "4px",
		font = '"Alegreya", serif',
		title = '"Cinzel", serif',
		shadow = "0 8px 26px #000a",
		extra = {
			'.dq-panel, .dq-journal { outline: 1px solid var(--dq-edge); outline-offset: -8px; }',
			'.dq-more, .dq-open, .dq-giver { outline: none; }',
		},
	},
	storybook = {
		bg = "#f6ecd6f7",
		ink = "#3b2a1a",
		accent = "#94381f",
		on = "#fff8ea",
		good = "#3f6b2a",
		bad = "#a32a1c",
		soft = "#8a6a3f26",
		edge = "#8a6a3f",
		line = "3px",
		radius = "14px",
		font = '"Alegreya", serif',
		title = '"Almendra", serif',
		shadow = "0 8px 22px #3b2a1a55",
		extra = {
			'.dq-talk, .dq-banner, .dq-journal { outline: 1px solid var(--dq-edge); outline-offset: -9px; }',
		},
	},
	pixel = {
		bg = "#1b1b2f",
		ink = "#f4f4e8",
		accent = "#ffd166",
		on = "#1b1b2f",
		good = "#8ce99a",
		bad = "#ff9a8b",
		soft = "#2f2f4f",
		edge = "#f4f4e8",
		line = "4px",
		radius = "0px",
		font = '"Jersey 15", monospace',
		title = '"Jersey 15", monospace',
		-- A pixel font has one weight and small letters: a drawn-on bold
		-- would smear it.
		bold = "normal",
		size = "clamp(22px, 2.6vh, 56px)",
		shadow = "6px 6px 0 #000000",
		extra = {
			'.dq-ui.dq-panel, .dq-ui .dq-panel, .dq-ui.dq-journal { box-shadow: inset 0 -6px 0 #0006, inset 0 4px 0 #ffffff26, var(--dq-shadow); }',
		},
	},
	sci_fi = {
		bg = "#06141fe0",
		ink = "#d7f9ff",
		accent = "#38f2ff",
		on = "#04121b",
		good = "#7dffb2",
		bad = "#ff8fa3",
		soft = "#38f2ff1c",
		edge = "#38f2ff99",
		line = "1px",
		radius = "2px",
		font = '"Oxanium", sans-serif',
		title = '"Orbitron", sans-serif',
		shadow = "0 0 18px #38f2ff44",
		extra = {
			'.dq-ui.dq-panel, .dq-ui .dq-panel, .dq-ui.dq-journal { background: linear-gradient(135deg, #38f2ff2e, #38f2ff00 38%), var(--dq-bg); border-left: 4px solid var(--dq-accent); }',
		},
	},
	cartoon = {
		bg = "#fffdf5",
		ink = "#1d1d1d",
		accent = "#c2185b",
		on = "#ffffff",
		good = "#1f7a3d",
		bad = "#c62828",
		soft = "#1d1d1d14",
		edge = "#1d1d1d",
		line = "4px",
		radius = "22px",
		font = '"Fredoka", sans-serif',
		title = '"Fredoka", sans-serif',
		shadow = "0 6px 0 #1d1d1d",
		extra = {
			'.dq-banner-title, .dq-who { transform: rotate(-2deg); }',
		},
	},
}

--- The names of the looks, in the order they are offered.
screens.NAMES = { "plain", "minimal", "fantasy", "storybook", "pixel", "sci_fi", "cartoon" }

-- Which look goes with the way a game says it is drawn.
local SHAPES = {
	pixel = "pixel",
	voxel = "pixel",
	toon = "cartoon",
	hand_drawn = "storybook",
	low_poly = "plain",
	realistic = "minimal",
}
local WORDS = {
	{ "sci", "sci_fi" },
	{ "cyber", "sci_fi" },
	{ "neon", "sci_fi" },
	{ "space", "sci_fi" },
	{ "fantasy", "fantasy" },
	{ "medieval", "fantasy" },
	{ "gothic", "fantasy" },
	{ "pixel", "pixel" },
	{ "retro", "pixel" },
	{ "storybook", "storybook" },
	{ "watercolour", "storybook" },
	{ "cosy", "storybook" },
	{ "cartoon", "cartoon" },
}

-- Text as it goes in a screen: nothing in it is read as markup, or as a
-- value to show.
local function html(text: string): string
	text = string.gsub(text, "&", "&amp;")
	text = string.gsub(text, "<", "&lt;")
	text = string.gsub(text, ">", "&gt;")
	text = string.gsub(text, '"', "&quot;")
	-- Twice, as "{{{" parted once still holds a pair.
	text = string.gsub(text, "{{", "{ {")
	return (string.gsub(text, "{{", "{ {"))
end

--- The part of `source` between the marks `marks`: where it starts and
--- ends with them, or nil. A mark that is missing or there twice stops.
local function part_of(source: string, marks, where: string): (number?, number?)
	local first, first_end = string.find(source, marks[1], 1, true)
	local last, last_end = string.find(source, marks[2], 1, true)
	if not first and not last then
		return nil, nil
	end
	if
		not first
		or not last
		or last < first
		or string.find(source, marks[1], first_end + 1, true)
		or string.find(source, marks[2], last_end + 1, true)
	then
		error(
			where
				.. " has incomplete or repeated dialogue-quests markers. Restore one opening and closing pair before replacing the block.",
			0
		)
	end
	return first, last_end
end

-- `source` with `ours` in place of the part between `marks`, or after
-- everything else when it has none; and whether it had one.
local function put_part(source: string, marks, ours: string, where: string): (string, boolean)
	local first, last = part_of(source, marks, where)
	ours = marks[1] .. "\n" .. ours .. "\n" .. marks[2]
	if first then
		return string.sub(source, 1, first - 1) .. ours .. string.sub(source, last + 1), true
	elseif util.trim(source) == "" then
		return ours .. "\n", false
	end
	return source .. (if string.sub(source, -1) == "\n" then "\n" else "\n\n") .. ours .. "\n", false
end

local function source_of(game, name: string): string?
	local path = if name == screens.THEME then "screens/theme.css" else "screens/" .. name .. ".html"
	return game.text(path)
end

-- The look -----------------------------------------------------------------

--- The look `name` as a person reads it.
function screens.called(name: string): string
	return string.upper(string.sub(name, 1, 1)) .. (string.gsub(string.sub(name, 2), "_", "-"))
end

--- The look the kit's screens have in `game`, or nil when it has none.
function screens.look_of(game): string?
	local theme = source_of(game, screens.THEME)
	local name = theme and string.match(theme, "/%* dialogue%-quests:look %*/%s*/%* The ([%w_]+) look")
	return if name and screens.LOOKS[name] then name else nil
end

--- Whether `game`'s theme gives a look's own values again below the kit's
--- block, so that its colours and lettering lie over every look.
function screens.restyled(game): boolean
	local theme = source_of(game, screens.THEME)
	local _, last = string.find(theme or "", MARKS.look[2], 1, true)
	return last ~= nil and string.find(theme :: string, "%-%-dq%-%a+%s*:", last + 1) ~= nil
end

--- The look that goes with how `game` says it is drawn.
function screens.look_for(game): string
	local art = game.main().art
	if type(art) ~= "table" then
		return "plain"
	end
	if type(art.style_words) == "table" then
		local said = ""
		for _, word in art.style_words do
			said ..= " " .. string.lower(tostring(word))
		end
		for _, pair in WORDS do
			if string.find(said, pair[1], 1, true) then
				return pair[2]
			end
		end
	end
	return SHAPES[art.shape] or "plain"
end

--- The look `wanted` names, or for `game`'s own (`own`, or no name) the
--- one its screens have, or the one that goes with how it is drawn.
function screens.pick(game, wanted: string?): string
	local name = if wanted and wanted ~= "own" then wanted else screens.look_of(game) or screens.look_for(game)
	if not screens.LOOKS[name] then
		error("Pick a look: " .. table.concat(screens.NAMES, ", ") .. ".", 0)
	end
	return name
end

--- The font families the look `name` is drawn for that `game` hasn't got,
--- and whether it has any font at all: without one no text is drawn.
function screens.fonts_wanted(game, name: string): ({ string }, boolean)
	local have = {}
	for _, asset in game.main().assets or {} do
		if type(asset) == "table" and asset.kind == "font" then
			table.insert(have, string.lower(tostring(asset.name)))
		end
	end
	local wanted = {}
	for _, key in { "title", "font" } do
		local family = string.match(screens.LOOKS[name][key], '^"([^"]+)"')
		local found = family == nil or table.find(wanted, family) ~= nil
		for _, one in have do
			-- A family's bold or italic is a font of its own: "Cinzel Bold".
			found = found or string.sub(one, 1, #family) == string.lower(family)
		end
		if not found then
			table.insert(wanted, family)
		end
	end
	return wanted, #have > 0
end

local function look_block(name: string): string
	local look = screens.LOOKS[name]
	local out = {
		"/* The " .. name .. " look of the Dialogue and Quest Kit's screens. Change these to restyle them all. */",
		":root {",
	}
	for _, key in { "bg", "ink", "accent", "on", "good", "bad", "soft", "edge", "line", "radius", "font", "title", "shadow" } do
		table.insert(out, "  --dq-" .. key .. ": " .. look[key] .. ";")
	end
	table.insert(out, "  --dq-bold: " .. (look.bold or "bold") .. ";")
	-- Everything is sized from this, so one number makes it all bigger.
	table.insert(out, "  --dq-size: " .. (look.size or "clamp(18px, 2.45vh, 54px)") .. ";")
	table.insert(out, "}")
	for _, line in look.extra or {} do
		table.insert(out, line)
	end
	return table.concat(out, "\n")
end

--- The style sheet of `game` with the look `name`, or nil when it has it.
function screens.theme_edit(game, name: string)
	local before = source_of(game, screens.THEME) or ""
	local after = put_part(before, MARKS.look, look_block(name), "screens/theme.css")
	if after == before then
		return nil
	end
	return { edit = "replace_screen", screen = screens.THEME, source = after }
end

-- What a step asks for -----------------------------------------------------

-- How the tracker and the journal both show what a step asks for.
local GOAL_CSS = {
	".dq-says { margin-top: 0.3em; line-height: 1.3; }",
	".dq-goal { display: flex; align-items: flex-start; gap: 0.55em; margin-top: 0.4em; line-height: 1.3; }",
	".dq-box { flex: none; width: 0.62em; height: 0.62em; margin-top: 0.3em; border: 2px solid var(--dq-accent); transform: rotate(45deg); }",
	".dq-goal.dq-met .dq-box { background: var(--dq-good); border-color: var(--dq-good); }",
	".dq-goal.dq-met .dq-goal-says { color: var(--dq-good); text-decoration: line-through; }",
	".dq-goal-says { flex: 1; min-width: 0; }",
	".dq-count { flex: none; font-weight: var(--dq-bold); color: var(--dq-accent); font-variant-numeric: tabular-nums; }",
	".dq-bar { height: 0.28em; margin: 0.35em 0 0 1.2em; background: var(--dq-soft); border-radius: var(--dq-radius); overflow: hidden; }",
	".dq-bar div { height: 100%; background: var(--dq-accent); transition: width 0.3s ease-out; }",
}

-- The key a button answers to, shown on it.
local KEY_CSS =
	".dq-key { min-width: 1.3em; padding: 0 0.3em; text-align: center; font-weight: var(--dq-bold); color: var(--dq-on); background: var(--dq-accent); border-radius: calc(var(--dq-radius) * 0.5); }"

-- Whether a mission's words are only its goals' said together.
local function joined(m: string): string
	local out = "false"
	for count = 4, 1, -1 do
		local all = {}
		for n = 0, count - 1 do
			table.insert(all, m .. ".goals[" .. n .. "].says")
		end
		out = m .. ".goals.length == " .. count .. " ? " .. m .. ".says == " .. table.concat(all, " + ', ' + ") .. " : " .. out
	end
	return "(" .. out .. ")"
end

-- What the mission `m` asks now: its step's words when they say more than
-- its goals do, and each goal with how far it has got.
local function goal_lines(m: string, indent: string): { string }
	local out = {
		'<div class="dq-says" v-if="!' .. joined(m) .. '">{{ ' .. m .. ".says }}</div>",
		'<div class="dq-task" v-for="g in ' .. m .. '.goals" v-if="g.says">',
		'  <div class="dq-goal" :class="{ \'dq-met\': g.done }">',
		'    <span class="dq-box"></span>',
		'    <span class="dq-goal-says">{{ g.says }}</span>',
		'    <span class="dq-count" v-if="g.need > 1">{{ g.have }} / {{ g.need }}</span>',
		'    <span class="dq-count" v-if="g.left > 1 && g.need == 1">{{ g.left }} left</span>',
		"  </div>",
		'  <div class="dq-bar" v-if="g.need > 1 && !g.done"><div :style="{ width: (100 * g.have / g.need) + \'%\' }"></div></div>',
		"</div>",
	}
	for n, line in out do
		out[n] = indent .. line
	end
	return out
end

-- The HUD ------------------------------------------------------------------

-- The journal's button for a gamepad, and the key of the journal's `keys`
-- as a player reads it.
local PAD = "pad:select"
local function key_word(keys: string): string
	return string.upper(string.sub(keys, 1, 1))
end

--- The control that talks to the character `who`, or to the first one who
--- talks at all.
local function talk_control(game, who: string?): string
	local function of(object): string?
		local _, dialogue = game.behaviour_of(object, "dialogue")
		local control = dialogue and dialogue.settings.talk
		return if type(control) == "string" and control ~= "" then control else nil
	end
	local object = who and game.object(who)
	local found = object and of(object)
	if not found then
		for _, one in game.objects() do
			found = found or of(one)
		end
	end
	return found or "talk"
end

-- What the banner of a new quest is for each of, and the same for none.
local NEW_QUESTS = "v-for=\"m in missions\" :key=\"'new-' + m.id\""
local NO_QUESTS = "v-for=\"m in []\" :key=\"'new-' + m.id\""

--- The kit's block for the HUD. `parts` are its `talk` box with the
--- control an answer presses, its `tracker` with the banners (none when
--- `quiet`), its
--- `markers` over what a quest asks for, and the `journal` screen it
--- opens with `key`. Gives its styles and what they are for.
local function hud_parts(parts, three_d: boolean): (string, string)
	local css = { "<style>" }
	local body = {}
	local function c(line: string)
		table.insert(css, "  " .. line)
	end
	local function h(line: string)
		table.insert(body, line)
	end
	c(".dq-ui { font-family: var(--dq-font); font-size: var(--dq-size); color: var(--dq-ink); }")
	c(".dq-ui, .dq-ui * { box-sizing: border-box; }")
	c(".dq-panel { background: var(--dq-bg); border: var(--dq-line) solid var(--dq-edge); border-radius: var(--dq-radius); box-shadow: var(--dq-shadow); }")
	c("@keyframes dq-rise { from { opacity: 0; transform: translateY(0.8em); } to { opacity: 1; transform: translateY(0); } }")
	if parts.talk then
		c(".dq-talk { position: absolute; left: 50%; bottom: 6vh; width: min(88vw, 56em); margin-left: calc(min(88vw, 56em) / -2);")
		c("  padding: 1.1em 1.4em 1.2em; animation: dq-rise 0.22s ease-out; }")
		c(".dq-who { position: absolute; left: 1.2em; top: -1.05em; padding: 0.25em 0.9em; font-family: var(--dq-title); font-weight: var(--dq-bold);")
		c("  color: var(--dq-on); background: var(--dq-accent); border: var(--dq-line) solid var(--dq-edge); border-radius: var(--dq-radius); }")
		c(".dq-line { font-size: 1.25em; line-height: 1.4; padding-right: 2em; animation: dq-rise 0.18s ease-out; }")
		c(".dq-line.dq-told { font-style: italic; color: var(--dq-accent); }")
		c(".dq-next { position: absolute; right: 1em; bottom: 0.8em; width: 0.6em; height: 0.6em; border-right: 3px solid var(--dq-accent);")
		c("  border-bottom: 3px solid var(--dq-accent); transform: rotate(45deg); }")
		c(".dq-asked { margin-bottom: 0.7em; font-size: 1.15em; line-height: 1.35; }")
		c(".dq-choices { display: flex; flex-direction: column; gap: 0.45em; }")
		c(".dq-choice { display: flex; align-items: flex-start; gap: 0.8em; width: 100%; padding: 0.55em 0.8em; text-align: left; font-family: var(--dq-font);")
		c("  font-size: 1.1em; line-height: 1.3; color: var(--dq-ink); background: var(--dq-soft); border: 2px solid transparent; border-radius: var(--dq-radius); }")
		c(".dq-choice:hover, .dq-choice:focus { color: var(--dq-on); background: var(--dq-accent); }")
		c(".dq-choice:hover .dq-number, .dq-choice:focus .dq-number { color: var(--dq-on); }")
		c(".dq-choice.dq-off { opacity: 0.68; border-color: transparent; background: transparent; }")
		c(".dq-choice.dq-off .dq-number { color: var(--dq-ink); }")
		c(".dq-number { flex: none; min-width: 1.1em; font-weight: var(--dq-bold); color: var(--dq-accent); }")
		-- A talk that hasn't said anything yet has nothing to show, and one
		-- that waits keeps the line said last.
		h('<div class="dq-ui dq-panel dq-talk" v-if="story.talking && (story.choosing || story.last_text)">')
		h('  <div class="dq-who" v-if="story.last_speaker">{{ story.last_speaker }}</div>')
		-- What the player is answering stays above the answers.
		h('  <div class="dq-asked" v-if="story.choosing && story.last_text">{{ story.last_text }}</div>')
		h(
			'  <div class="dq-line" v-if="!story.choosing" :key="story.last_text" :class="{ \'dq-told\': !story.last_speaker }">{{ story.last_text }}</div>'
		)
		-- An answer is picked with the pointer, its number's key, or the
		-- arrow keys or a gamepad, whose first press only lights the first
		-- answer: a press meant for the line before never picks one.
		h('  <div class="dq-choices" v-if="story.choosing" c-focus-group c-trap c-wrap="y">')
		h(
			'    <button class="dq-choice" v-for="option in story.options" :class="{ \'dq-off\': !option.available }" :disabled="!option.available" :accesskey="option.number" @click="'
				.. parts.talk
				.. '(option.number)"><span class="dq-number">{{ option.number }}</span><span>{{ option.text }}</span></button>'
		)
		h("  </div>")
		h('  <div class="dq-next" v-if="!story.choosing && !story.waiting"></div>')
		h("</div>")
	end
	if parts.tracker or parts.journal then
		c(".dq-quests { position: absolute; right: 5vw; top: 5vh; width: min(26vw, 19em); display: flex; flex-direction: column; gap: 0.6em; }")
		-- A small window has no room for the choices and this at once.
		c("@media (max-height: 760px) { .dq-quests.dq-quiet { display: none; } }")
		h('<div class="dq-ui dq-quests" :class="{ \'dq-quiet\': story.choosing }">')
	end
	if parts.tracker then
		for _, line in GOAL_CSS do
			c(line)
		end
		c("@keyframes dq-slide { from { opacity: 0; transform: translateX(3em); } to { opacity: 1; transform: translateX(0); } }")
		c("@keyframes dq-step { from { opacity: 0; } to { opacity: 1; } }")
		c("@keyframes dq-banner { 0% { opacity: 0; transform: translateY(-1.2em); } 8% { opacity: 1; transform: translateY(0); }")
		c("  85% { opacity: 1; transform: translateY(0); } 100% { opacity: 0; transform: translateY(-0.6em); } }")
		c(".dq-quest { padding: 0.7em 0.9em 0.8em; animation: dq-slide 0.35s ease-out; }")
		c(".dq-quest-head { display: flex; align-items: baseline; gap: 0.6em; }")
		c(".dq-quest-title { flex: 1; min-width: 0; font-family: var(--dq-title); font-weight: var(--dq-bold); font-size: 1.05em; color: var(--dq-accent); }")
		c(".dq-time { flex: none; font-weight: var(--dq-bold); font-variant-numeric: tabular-nums; }")
		c(".dq-time.dq-hurry { color: var(--dq-bad); }")
		c(".dq-step { animation: dq-step 0.5s ease-out; }")
		c(".dq-more { padding: 0.35em 0.9em; align-self: flex-end; }")
		c(".dq-banner { position: absolute; left: 50%; top: 12vh; width: min(36vw, 28em); margin-left: calc(min(36vw, 28em) / -2); padding: 0.8em 1.2em 1em;")
		c("  text-align: center; opacity: 0; animation: dq-banner 5s ease-out both; }")
		c(".dq-banner-kind { font-weight: var(--dq-bold); letter-spacing: 0.12em; color: var(--dq-accent); }")
		c(".dq-banner-title { margin-top: 0.1em; font-family: var(--dq-title); font-weight: var(--dq-bold); font-size: 1.7em; line-height: 1.2; }")
		c(".dq-banner-says { margin-top: 0.25em; line-height: 1.3; }")
		c(".dq-passed .dq-banner-kind { color: var(--dq-good); }")
		c(".dq-failed .dq-banner-kind { color: var(--dq-bad); }")

		h('  <div class="dq-panel dq-quest" v-for="(m, i) in missions" v-if="i < 3" :key="m.id">')
		h('    <div class="dq-quest-head">')
		h('      <span class="dq-quest-title">{{ m.title }}</span>')
		h('      <span class="dq-time" v-if="m.time" :class="{ \'dq-hurry\': m.seconds_left <= 10 }">{{ m.time }}</span>')
		h("    </div>")
		h('    <div class="dq-step" :key="m.step_id">')
		for _, line in goal_lines("m", "      ") do
			h(line)
		end
		h("    </div>")
		h("  </div>")
		h('  <div class="dq-panel dq-more" v-if="missions.length > 3">{{ missions.length - 3 }} more</div>')
	end
	if parts.journal then
		c(".dq-open { display: flex; align-items: center; gap: 0.5em; align-self: flex-end; padding: 0.35em 0.8em; font-family: var(--dq-font);")
		c("  font-size: 1em; color: var(--dq-ink); }")
		c(KEY_CSS)
		h(
			'  <button class="dq-panel dq-open" accesskey="'
				.. parts.key
				.. (if parts.journal == "" then '"' else "\" @click=\"open('" .. parts.journal .. "')\"")
				.. '><span>Journal</span><span class="dq-key">'
				.. key_word(parts.key)
				.. "</span></button>"
		)
	end
	if parts.tracker or parts.journal then
		h("</div>")
	end
	if parts.tracker and not parts.quiet then
		-- Each list beside another keeps keys of its own, so none takes
		-- another's movement for its own.
		h('<div class="dq-ui dq-panel dq-banner" ' .. NEW_QUESTS .. ">")
		h('  <div class="dq-banner-kind">NEW QUEST</div>')
		h('  <div class="dq-banner-title">{{ m.title }}</div>')
		h('  <div class="dq-banner-says" v-if="m.about">{{ m.about }}</div>')
		h("</div>")
		h(
			'<div class="dq-ui dq-panel dq-banner" v-for="r in mission_results" :key="\'end-\' + r.id" :class="{ \'dq-passed\': r.passed, \'dq-failed\': !r.passed }">'
		)
		h("  <div class=\"dq-banner-kind\">{{ r.passed ? 'QUEST COMPLETE' : 'QUEST FAILED' }}</div>")
		h('  <div class="dq-banner-title">{{ r.title }}</div>')
		h('  <div class="dq-banner-says" v-if="r.says && r.says != r.title">{{ r.says }}</div>')
		h("</div>")
	end
	if parts.markers then
		local height = if three_d then "2.3" else "1.2"
		-- A corner to measure from, with no size of its own to press. What
		-- stands over the world goes under everything else on the HUD.
		c(".dq-pins { position: absolute; left: 0; top: 0; z-index: -1; }")
		c(".dq-pin { position: absolute; left: var(--c-at-x); top: var(--c-at-y); width: 1.1em; height: 1.1em; margin: -1.1em 0 0 -0.55em;")
		c("  background: var(--dq-accent); border: 3px solid var(--dq-bg); transform: rotate(45deg); }")
		c(".dq-pin[unseen], .dq-giver[unseen] { display: none; }")
		c(".dq-giver { position: absolute; left: var(--c-at-x); top: var(--c-at-y); width: 2.4em; margin: -4.4em 0 0 -1.2em; padding: 0.1em 0.3em 0.35em; z-index: -1;")
		c("  text-align: center; font-family: var(--dq-title); font-weight: var(--dq-bold); font-size: 1.1em; color: var(--dq-accent); }")
		c(".dq-call { font-size: 1.7em; line-height: 1.1; }")
		c(".dq-giver .dq-key { font-family: var(--dq-font); }")
		if not parts.journal then
			c(KEY_CSS)
		end
		h("<div class=\"dq-ui dq-pins\" v-for=\"m in missions\" :key=\"'pin-' + m.id\">")
		h('  <div class="dq-pin" v-if="m.marker" :key="m.marker" :c-at="m.marker" c-at-height="' .. height .. '"></div>')
		h(
			'  <div class="dq-pin" v-for="g in m.goals" v-if="g.object && !g.done && g.object != m.marker" :key="g.object" :c-at="g.object" c-at-height="'
				.. height
				.. '"></div>'
		)
		h("</div>")
	end
	c("")
	css[#css] = "</style>"
	return table.concat(css, "\n"), table.concat(body, "\n")
end

--- The same as one block of the HUD's source.
local function hud_block(parts, three_d: boolean): string
	local css, body = hud_parts(parts, three_d)
	return css .. "\n" .. body
end

-- What of the player's a screen reads --------------------------------------

local function at(id: string): string
	return "me." .. progress.STAGE .. "." .. id
end

-- A test of the player's own as a screen's condition, or nil when a
-- screen can't know it.
local function condition(test, ctx): string?
	if test.of or test.group == "pack" then
		return nil
	end
	-- `plain` is what the Quest part reads: "standing.mara >= 10", or two
	-- of them with "; " between.
	local plain = progress.plain(test, ctx)
	if not plain then
		return nil
	end
	local out = {}
	for _, one in string.split(plain, ";") do
		local path, op, value = string.match(one, "^%s*(%S+)%s+([<>=]+)%s+(%S+)%s*$")
		if not path then
			return nil
		end
		if type(test.value) == "boolean" and not test.quest then
			table.insert(out, (if test.value then "" else "!") .. "me." .. path)
		else
			table.insert(out, "me." .. path .. " " .. (if op == "=" then "==" else op) .. " " .. value)
		end
	end
	return table.concat(out, " && ")
end

-- The marks over everyone who has a quest to give.
local function givers_block(game, entries, ctx, three_d: boolean): string
	local by = {}
	local order = {}
	for _, entry in entries do
		local q = entry.quest
		local who = q.start.by == "talk" and q.start.who
		if who then
			local all: any = {}
			-- Taken again, it is theirs to give once more.
			table.insert(
				all,
				if q.again == "always"
					then "(" .. at(q.id) .. " == 0 || " .. at(q.id) .. " >= " .. progress.DONE .. ")"
					elseif q.again == "never" then at(q.id) .. " == 0"
					else "(" .. at(q.id) .. " == 0 || " .. at(q.id) .. " >= " .. progress.FAILED .. ")"
			)
			for _, test in q.start.needs do
				local one = condition(test, ctx)
				if not one then
					all = nil
					break
				end
				table.insert(all, one)
			end
			if all then
				if not by[who] then
					by[who] = {}
					table.insert(order, who)
				end
				table.insert(by[who], table.concat(all, " && "))
			end
		end
	end
	local out = {}
	for _, who in order do
		local when = table.concat(by[who], " || ")
		if #when <= 2000 and #out < 24 then
			table.insert(
				out,
				'<div class="dq-ui dq-panel dq-giver" v-if="'
					.. html(when)
					.. '" c-at="'
					.. who
					.. '" c-at-height="'
					.. (if three_d then "2.3" else "1.2")
					.. '"><div class="dq-call">!</div><div class="dq-key">{{ settings.control_labels.'
					.. talk_control(game, who)
					.. " }}</div></div>"
			)
		end
	end
	return table.concat(out, "\n")
end

-- The journal --------------------------------------------------------------

local JOURNAL_CSS = {
	".dq-ui { font-family: var(--dq-font); font-size: var(--dq-size); color: var(--dq-ink); }",
	".dq-ui, .dq-ui * { box-sizing: border-box; }",
	".dq-shade { position: absolute; inset: 0; background: #0009; }",
	".dq-journal { position: absolute; left: 8vw; right: 8vw; top: 8vh; bottom: 8vh; display: flex; flex-direction: column;",
	"  background: var(--dq-bg); border: var(--dq-line) solid var(--dq-edge); border-radius: var(--dq-radius); box-shadow: var(--dq-shadow); overflow: hidden; }",
	".dq-top { flex: none; display: flex; align-items: center; gap: 0.6em; padding: 0.8em 1.2em; border-bottom: var(--dq-line) solid var(--dq-edge); }",
	".dq-name { margin-right: 0.6em; font-family: var(--dq-title); font-weight: var(--dq-bold); font-size: 1.6em; }",
	-- Over the pages rather than in them, as they are written again and it isn't.
	".dq-close { position: absolute; right: 1.2em; top: 0.95em; display: flex; align-items: center; gap: 0.6em; padding: 0.35em 0.8em;",
	"  font-family: var(--dq-font); font-size: 1em; color: var(--dq-ink); background: var(--dq-soft); border: 2px solid transparent; border-radius: var(--dq-radius); }",
	".dq-close:hover, .dq-close:focus { border-color: var(--dq-accent); }",
	KEY_CSS,
	".dq-top button { padding: 0.35em 1em; font-family: var(--dq-font); font-size: 1em; color: var(--dq-ink); background: var(--dq-soft);",
	"  border: 2px solid transparent; border-radius: var(--dq-radius); }",
	".dq-top button[selected] { color: var(--dq-on); background: var(--dq-accent); }",
	".dq-top button:hover, .dq-top button:focus { border-color: var(--dq-accent); }",
	".dq-body { flex: 1; min-height: 0; display: flex; flex-direction: column; }",
	".dq-open-page { flex: 1; min-height: 0; display: flex; }",
	".dq-list { flex: none; width: 34%; padding: 0.9em; overflow-y: auto; border-right: var(--dq-line) solid var(--dq-edge); }",
	".dq-row { display: flex; align-items: center; gap: 0.7em; width: 100%; margin-bottom: 0.35em; padding: 0.55em 0.8em; text-align: left;",
	"  font-family: var(--dq-font); font-size: 1em; line-height: 1.25; color: var(--dq-ink); background: transparent; border: 2px solid transparent; border-radius: var(--dq-radius); }",
	".dq-row:hover, .dq-row:focus { border-color: var(--dq-accent); }",
	".dq-row[selected] { background: var(--dq-soft); border-color: var(--dq-edge); }",
	".dq-dot { flex: none; width: 0.6em; height: 0.6em; transform: rotate(45deg); border: 2px solid var(--dq-accent); background: var(--dq-accent); }",
	".dq-dot.dq-is-done { border-color: var(--dq-good); background: var(--dq-good); }",
	".dq-dot.dq-is-failed { border-color: var(--dq-bad); background: transparent; }",
	".dq-row-name { flex: 1; min-width: 0; }",
	".dq-group { margin: 0.2em 0 0.4em 0.2em; font-weight: var(--dq-bold); color: var(--dq-accent); }",
	".dq-row + .dq-group { margin-top: 1em; }",
	".dq-page { flex: 1; min-width: 0; padding: 1.2em 1.6em; overflow-y: auto; line-height: 1.45; }",
	".dq-title { font-family: var(--dq-title); font-weight: var(--dq-bold); font-size: 1.7em; line-height: 1.2; }",
	".dq-stands { margin-top: 0.3em; font-weight: var(--dq-bold); color: var(--dq-accent); }",
	".dq-stands.dq-is-done { color: var(--dq-good); }",
	".dq-stands.dq-is-failed { color: var(--dq-bad); }",
	".dq-from { margin-left: 1em; font-weight: normal; color: var(--dq-ink); }",
	".dq-about { margin-top: 0.6em; }",
	".dq-head { margin-top: 1.1em; padding-bottom: 0.2em; font-weight: var(--dq-bold); color: var(--dq-accent); border-bottom: 1px solid var(--dq-edge); }",
	".dq-note { margin-top: 0.6em; }",
	".dq-said { margin-top: 0.6em; padding: 0.45em 0.9em; background: var(--dq-soft); border-left: 4px solid var(--dq-accent); font-style: italic; }",
	".dq-none { margin: auto; padding: 2em; text-align: center; max-width: 26em; line-height: 1.5; }",
	".dq-people { flex: 1; min-height: 0; padding: 1.2em 1.6em; overflow-y: auto; }",
	".dq-person { display: flex; align-items: center; gap: 1em; margin-bottom: 0.7em; padding: 0.6em 0.9em; background: var(--dq-soft); border-radius: var(--dq-radius); }",
	".dq-person-name { width: 26%; font-weight: var(--dq-bold); }",
	".dq-feels { width: 20%; text-align: right; }",
	".dq-scale { position: relative; flex: 1; height: 0.6em; background: var(--dq-bg); border: 1px solid var(--dq-edge); border-radius: var(--dq-radius); overflow: hidden; }",
	".dq-scale div { position: absolute; top: 0; bottom: 0; }",
	".dq-liked { left: 50%; background: var(--dq-good); }",
	".dq-disliked { right: 50%; background: var(--dq-bad); }",
}

-- Whether the player has the note or answer `bit` of the quest `id`.
local function noted(id: string, bit: number): string
	return "floor(me." .. progress.LOG .. "." .. id .. " / " .. string.format("%.0f", 2 ^ bit) .. ") % 2 == 1"
end

-- The journal's pages: every quest's, by what the player's progress says.
local function pages_block(game, entries, ctx, old, most: number): string
	local rows = {}
	-- When each row is there.
	local whens = {}
	local pages = {}
	local begun = {}
	local out = {}
	local function cut(text: string): string
		return html(util.cut(text, most))
	end
	-- One quest: its row in the list and its page. `on`, `done` and
	-- `failed` are conditions.
	local function add(id: string, title: string, about: string?, from: string?, on: string, done: string, failed: string, taken: string, more)
		table.insert(begun, taken)
		local class = ':class="{ \'dq-is-done\': ' .. done .. ", 'dq-is-failed': " .. failed .. ' }"'
		for _, when in { on, done, failed } do
			table.insert(whens, when)
			table.insert(
				rows,
				'      <button class="dq-row" c-tab="'
					.. id
					.. '" v-if="'
					.. when
					.. '"><span class="dq-dot'
					.. (if when == done then " dq-is-done" elseif when == failed then " dq-is-failed" else "")
					.. '"></span><span class="dq-row-name">'
					.. html(title)
					.. "</span></button>"
			)
		end
		table.insert(pages, '      <div c-tab-panel="' .. id .. '" v-if="' .. taken .. '">')
		table.insert(pages, '        <div class="dq-title">' .. html(title) .. "</div>")
		table.insert(
			pages,
			'        <div class="dq-stands" ' .. class .. ">{{ " .. done .. " ? 'Finished' : " .. failed .. " ? 'Failed' : 'In hand' }}"
				.. (if from then '<span class="dq-from">' .. html(from) .. "</span>" else "")
				.. "</div>"
		)
		if about then
			table.insert(pages, '        <div class="dq-about">' .. cut(about) .. "</div>")
		end
		table.insert(pages, '        <div v-for="m in missions" v-if="m.id == \'' .. id .. "'\" :key=\"m.id\">")
		table.insert(pages, '          <div class="dq-head">Now</div>')
		for _, line in goal_lines("m", "          ") do
			table.insert(pages, line)
		end
		table.insert(pages, "        </div>")
		for _, line in more or {} do
			table.insert(pages, "        " .. line)
		end
		table.insert(pages, "      </div>")
	end

	for _, entry in entries do
		local q = entry.quest
		local lay = entry.layout
		local stage = at(q.id)
		local more = {}
		local story = {}
		for _, step in lay.steps do
			local note = lay.notes[step.id]
			if note then
				table.insert(story, '<div class="dq-note" v-if="' .. noted(q.id, note) .. '">' .. cut(step.note) .. "</div>")
			end
			local first = lay.answers[step.id]
			if first and step.kind == "choice" then
				for k, option in step.options do
					table.insert(
						story,
						'<div class="dq-said" v-if="'
							.. noted(q.id, first + k - 1)
							.. '">You to '
							.. html(ctx.called(step.who or ""))
							.. ": "
							.. cut(option.words)
							.. "</div>"
					)
				end
			end
		end
		if #story > 0 then
			table.insert(more, '<div class="dq-head" v-if="me.' .. progress.LOG .. "." .. q.id .. ' > 0">What happened</div>')
			for _, line in story do
				table.insert(more, line)
			end
		end
		for _, step in lay.steps do
			if step.kind == "ending" and step.title and step.title ~= q.title then
				table.insert(
					more,
					'<div v-if="'
						.. stage
						.. " == "
						.. progress.at_ending(lay, step)
						.. '"><div class="dq-head">How it ended</div><div class="dq-note">'
						.. cut(step.title)
						.. "</div></div>"
				)
			end
		end
		add(
			q.id,
			q.title,
			q.about,
			if q.start.by == "talk" and q.start.who then "From " .. ctx.called(q.start.who) else nil,
			stage .. " > 0 && " .. stage .. " < " .. progress.DONE,
			stage .. " >= " .. progress.DONE .. " && " .. stage .. " < " .. progress.FAILED,
			stage .. " >= " .. progress.FAILED,
			stage .. " > 0",
			more
		)
	end
	local first = {}
	for id in old do
		table.insert(first, id)
	end
	table.sort(first)
	for _, id in first do
		local mission = nil
		for _, one in game.missions() do
			if one.id == id and type(one.mission) == "table" then
				mission = one.mission
			end
		end
		if mission then
			local status = "me.quest_" .. id .. ".status"
			add(
				id,
				tostring(mission.title or id),
				if type(mission.says) == "string" then mission.says else nil,
				nil,
				status .. " == 1",
				status .. " == 2",
				status .. " == 3",
				status .. " > 0",
				nil
			)
		end
	end

	-- Everyone whose standing the quests change.
	local people = {}
	for _, entry in entries do
		for name in quest.standings(entry.quest) do
			people[name] = true
		end
	end
	local names = {}
	for name in people do
		table.insert(names, name)
	end
	table.sort(names)

	local function put(line: string)
		table.insert(out, line)
	end
	put('  <div class="dq-body" c-tabs="dq-book">')
	if #names > 0 then
		put('    <div class="dq-top"><span class="dq-name">Journal</span><button c-tab="quests">Quests</button><button c-tab="people">People</button></div>')
	else
		put('    <div class="dq-top"><span class="dq-name">Journal</span></div>')
	end
	put('    <div class="dq-open-page" ' .. (if #names > 0 then 'c-tab-panel="quests" ' else "") .. 'c-tabs="dq-quests">')
	local none = "!(" .. (if #begun > 0 then table.concat(begun, " || ") else "false") .. ")"
	if #none <= 2000 then
		put('      <div class="dq-none" v-if="' .. none .. '">No quests yet. Talk to the people you meet: someone will need a hand.</div>')
	end
	if #rows > 0 then
		local some = if #none <= 2000 then ' v-if="!' .. none .. '"' else ""
		put('    <div class="dq-list" c-list' .. some .. ">")
		-- What is in hand comes first, then what is done, then what failed,
		-- each under its name.
		for third, name in { "In hand", "Finished", "Failed" } do
			local any = {}
			for n = third, #whens, 3 do
				table.insert(any, whens[n])
			end
			local when = table.concat(any, " || ")
			if #when <= 2000 then
				put('      <div class="dq-group" v-if="' .. when .. '">' .. name .. "</div>")
			end
			for n = third, #rows, 3 do
				put(rows[n])
			end
		end
		put("    </div>")
		put('    <div class="dq-page" c-list' .. some .. ">")
		for _, line in pages do
			put(line)
		end
		put("    </div>")
	end
	put("    </div>")
	if #names > 0 then
		put('    <div class="dq-people" c-tab-panel="people" c-list>')
		for _, name in names do
			local value = "me.standing." .. name
			put('      <div class="dq-person">')
			put('        <span class="dq-person-name">' .. html(ctx.person(name)) .. "</span>")
			put('        <span class="dq-scale"><div class="dq-liked" :style="{ width: (max(' .. value .. ", 0) / 2) + '%' }\"></div>")
			put('          <div class="dq-disliked" :style="{ width: (max(0 - ' .. value .. ", 0) / 2) + '%' }\"></div></span>")
			put(
				'        <span class="dq-feels">{{ '
					.. value
					.. " >= 60 ? 'Devoted' : "
					.. value
					.. " >= 20 ? 'Friendly' : "
					.. value
					.. " > -20 ? 'Undecided' : "
					.. value
					.. " > -60 ? 'Wary' : 'Hostile' }}</span>"
			)
			put("      </div>")
		end
		put("    </div>")
	end
	put("  </div>")
	return table.concat(out, "\n")
end

local JOURNAL_STYLE = "<style>\n  "
	.. table.concat(JOURNAL_CSS, "\n  ")
	.. "\n  "
	.. table.concat(GOAL_CSS, "\n  ")
	.. "\n</style>"

-- The journal around its pages. `closes` is what its button does.
local function journal_body(pages: string, key: string, closes: string): string
	return table.concat({
		'<div class="dq-ui dq-shade"></div>',
		'<div class="dq-ui dq-journal">',
		MARKS.pages[1],
		pages,
		MARKS.pages[2],
		'  <button class="dq-close" accesskey="' .. key .. '"' .. closes .. '><span>Close</span><span class="dq-key">' .. key_word(key) .. "</span></button>",
		"</div>",
	}, "\n")
end

local function journal_source(before: string?, pages: string, key: string): string
	if before and part_of(before, MARKS.pages, "The journal") then
		return (put_part(before, MARKS.pages, pages, "The journal"))
	end
	return JOURNAL_STYLE .. "\n" .. journal_body(pages, key, ' @click="close()"') .. "\n"
end

-- Putting them in a game ---------------------------------------------------

--- The kit's journal screen in `game`: its id, and its source when the
--- game has it. A journal of the game's own is left alone.
function screens.journal_of(game): (string, string?)
	for _, id in { "journal", "quest_journal" } do
		local source = source_of(game, id)
		if not source or string.find(source, MARKS.pages[1], 1, true) then
			return id, source
		end
	end
	error("The game has screens called journal and quest_journal of its own: rename one of them first.", 0)
end

-- What opens and closes the journal in a game that uses neither for a
-- control of its own: a key, and a gamepad's button when it is free.
local function free_keys(game): string
	local used = util.used_controls(game)
	local pad = if used[PAD] then "" else " " .. PAD
	local key = util.first_free({ "key:j", "key:l", "key:n", "key:k", "key:u", "key:o", "key:h" }, used) or "key:j"
	return string.sub(key, 5) .. pad
end

-- What opens and closes the journal `journal`, or would once it is there.
local function journal_key(game, journal: string?): string
	return (journal and string.match(journal, 'class="dq%-close" accesskey="(%w[^"]*)"')) or free_keys(game)
end

local function three_d(game): boolean
	return game.main().space ~= "2d"
end

--- Whether the HUD of `game` shows quests, the kit's way or its own.
function screens.shows_quests(game): boolean
	local hud = game.hud()
	return hud ~= nil and (string.find(hud, "missions", 1, true) ~= nil or string.find(hud, "{{ mission", 1, true) ~= nil)
end

--- Whether the HUD `hud` shows what people say, the kit's way or its own.
function screens.shows_talk(hud: string?): boolean
	return hud ~= nil and string.find(hud, "story.", 1, true) ~= nil
end

--- Which of the kit's parts the HUD `hud` has.
function screens.parts_of(hud: string)
	local function has(class: string): boolean
		return string.find(hud, class, 1, true) ~= nil
	end
	return {
		talk = has('dq-panel dq-talk"'),
		tracker = has('dq-panel dq-quest"'),
		markers = has("dq-pin"),
		journal = has('dq-panel dq-open"'),
	}
end

--- The HUD `hud` without the banner that says a quest is new, for a copy
--- of the game where one is part of the way through.
function screens.unannounced(hud: string): string
	local from, to = string.find(hud, NEW_QUESTS, 1, true)
	return if from then string.sub(hud, 1, from - 1) .. NO_QUESTS .. string.sub(hud, to + 1) else hud
end

--- The edits that put the kit's screens in `game` in the look `look`:
--- `parts` says which (`talk`, `tracker`, `markers`, `journal`), and
--- `entries`, `ctx` and `old` are its quests. Also whether the HUD had the
--- kit's block before, and what opens the journal in words.
function screens.edits(game, look: string, parts, entries, ctx, old)
	local edits = {}
	local function put(edit)
		if edit then
			table.insert(edits, edit)
		end
	end
	put(screens.theme_edit(game, look))
	local shown = { talk = parts.talk and talk_control(game), tracker = parts.tracker, markers = parts.markers }
	local id, journal
	if parts.journal then
		id, journal = screens.journal_of(game)
		shown.journal = id
		shown.key = journal_key(game, journal)
		put(screens.journal_edit(game, id, journal, shown.key, entries, ctx, old))
	end
	local before = game.hud() or ""
	local source, replaced = put_part(before, MARKS.talk, hud_block(shown, three_d(game)), "The HUD")
	if parts.markers or string.find(source, MARKS.givers[1], 1, true) then
		source = put_part(source, MARKS.givers, if parts.markers then givers_block(game, entries, ctx, three_d(game)) else "", "The HUD")
	end
	if source ~= before then
		put({ edit = "replace_screen", screen = screens.HUD, source = source })
	end
	local opens = nil
	if shown.key then
		opens = key_word(shown.key)
			.. (if string.find(shown.key, PAD, 1, true) then " or a gamepad's View button" else "")
			.. " opens the journal."
	end
	return edits, replaced, opens
end

-- `value` as a screen writes it, for a screen to show something the game
-- doesn't hold.
local function literal(value: any): string
	if type(value) == "string" then
		value = string.gsub(value, "[\\']", "\\%0")
		return "'" .. string.gsub(value, "%c+", " ") .. "'"
	elseif type(value) == "number" then
		return string.format("%.14g", value)
	elseif type(value) ~= "table" then
		return tostring(value)
	end
	local out = {}
	if #value > 0 or next(value) == nil then
		for _, one in value do
			table.insert(out, literal(one))
		end
		return "[ " .. table.concat(out, ", ") .. " ]"
	end
	for name, one in value do
		table.insert(out, name .. ": " .. literal(one))
	end
	table.sort(out)
	return "{ " .. table.concat(out, ", ") .. " }"
end

-- `body` with the names in `values` standing for those instead of for what
-- the game holds. It adds no box of its own: a box would put the kit's
-- parts under a health bar or a map the game's HUD places itself, and in
-- the game they stand over them.
local function standing_in(body: string, values: { [string]: any }): string
	local names = {}
	for name in values do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		body = '<template v-for="' .. name .. " in [ " .. html(literal(values[name])) .. ' ]">' .. body .. "</template>"
	end
	return body
end

--- The edits that show the kit's screens on a copy of `game` in the look
--- `look`, with `seen` on them in place of what the game holds: `story`
--- and `missions` as the HUD reads them, for the `parts` it has, or
--- `journal`, `{entries, old, me}`, the quests on its pages and what the
--- player carries. The rest of the game's HUD stays as it is.
function screens.sampled(game, look: string, parts, seen, ctx)
	local edits = {}
	local theme = screens.theme_edit(game, look)
	if theme then
		table.insert(edits, theme)
	end
	local id, journal = screens.journal_of(game)
	local key = journal_key(game, journal)
	local css, body
	if seen.journal then
		-- It is on the HUD here, so there is nothing to close.
		css = JOURNAL_STYLE
		body = journal_body(pages_block(game, seen.journal.entries, ctx, seen.journal.old, 200), key, "")
		body = standing_in(body, { me = seen.journal.me, missions = seen.missions })
	else
		css, body = hud_parts({
			talk = parts.talk and talk_control(game),
			tracker = parts.tracker,
			markers = parts.markers,
			-- One the game hasn't got yet opens nothing.
			journal = parts.journal and (if journal then id else ""),
			key = key,
			-- Nobody is given a quest while they are asked something.
			quiet = seen.story.talking,
		}, three_d(game))
		body = standing_in(body, { story = seen.story, missions = seen.missions, mission_results = {} })
	end
	local source = put_part(game.hud() or "", MARKS.talk, css .. "\n" .. body, "The HUD")
	if part_of(source, MARKS.givers, "The HUD") then
		-- Who has a quest to give goes by the game, which this isn't.
		source = put_part(source, MARKS.givers, "", "The HUD")
	end
	table.insert(edits, { edit = "replace_screen", screen = screens.HUD, source = source })
	return edits
end

--- The edit that writes the journal's pages for `entries`, or nil when
--- they are as they should be.
function screens.journal_edit(game, id: string, before: string?, key: string, entries, ctx, old)
	local source
	for _, most in { 2000, 300, 80 } do
		source = journal_source(before, pages_block(game, entries, ctx, old, most), key)
		if #source <= MOST_BYTES then
			break
		end
	end
	if #source > MOST_BYTES then
		error("The journal is too long for one screen: shorten the quests' notes.", 0)
	elseif source == before then
		return nil
	end
	return { edit = "replace_screen", screen = id, source = source }
end

--- The edits that keep the kit's screens in step with the game's quests
--- `entries`, and words about them. The first quest of a game whose HUD
--- shows none brings the screens with it; after that only what is about
--- the quests themselves is written again.
function screens.follow(game, entries, ctx, old)
	local hud = game.hud() or ""
	if not screens.shows_quests(game) then
		if #entries == 0 then
			return {}, nil
		end
		local look = screens.look_of(game) or screens.look_for(game)
		local parts = { talk = not screens.shows_talk(hud), tracker = true, markers = true, journal = true }
		local edits = screens.edits(game, look, parts, entries, ctx, old)
		return edits,
			"the game's screens now have a quest tracker, markers and a journal, in the "
				.. string.gsub(look, "_", "-")
				.. " look, which Screens changes"
	end
	local edits = {}
	if part_of(hud, MARKS.givers, "The HUD") and string.find(hud, "dq-pin", 1, true) then
		local source = put_part(hud, MARKS.givers, givers_block(game, entries, ctx, three_d(game)), "The HUD")
		if source ~= hud then
			table.insert(edits, { edit = "replace_screen", screen = screens.HUD, source = source })
		end
	end
	local id, journal = screens.journal_of(game)
	if journal then
		local edit = screens.journal_edit(game, id, journal, "", entries, ctx, old)
		if edit then
			table.insert(edits, edit)
		end
	end
	return edits, nil
end

return screens
