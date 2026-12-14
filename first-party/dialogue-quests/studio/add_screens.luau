-- Add screens: the talk box, its choices and a quest tracker, added to the
-- game's HUD as one marked block in a look to start from. Its colours,
-- corners and font are CSS variables on the block, so the game's theme
-- or the assistant restyles it for the game; pressing again replaces the
-- block and leaves the rest of the HUD as it is.

local game = require("./game")
local util = require("./util")

local START = "<!-- dialogue-quests:talk -->"
local STOP = "<!-- /dialogue-quests:talk -->"

-- Each look: the box's colour, ink, accent, edge, corner, font, the
-- edge's width and the shadow.
local LOOKS = {
	plain = {
		bg = "#14161ce6",
		ink = "#f2f2f2",
		accent = "#8ecbff",
		edge = "#ffffff33",
		radius = "10px",
		font = "sans-serif",
		line = "1px",
		shadow = "0 6px 24px #0008",
	},
	pixel = {
		bg = "#1b1b2fff",
		ink = "#f4f4e8",
		accent = "#ffd166",
		edge = "#f4f4e8",
		radius = "0px",
		font = "monospace",
		line = "4px",
		shadow = "6px 6px 0 #000000",
	},
	storybook = {
		bg = "#f6ecd6f2",
		ink = "#3b2a1a",
		accent = "#9c3d26",
		edge = "#8a6a3f",
		radius = "14px",
		font = "serif",
		line = "3px",
		shadow = "0 8px 22px #3b2a1a55",
	},
	sci_fi = {
		bg = "#06141fd9",
		ink = "#d7f9ff",
		accent = "#38f2ff",
		edge = "#38f2ff99",
		radius = "2px",
		font = "sans-serif",
		line = "1px",
		shadow = "0 0 18px #38f2ff55",
	},
	cartoon = {
		bg = "#fffdf5ff",
		ink = "#1d1d1d",
		accent = "#ff5d8f",
		edge = "#1d1d1d",
		radius = "22px",
		font = "sans-serif",
		line = "4px",
		shadow = "0 6px 0 #1d1d1d",
	},
}

local function block(look, with_talk: boolean, with_tracker: boolean): string
	local css = {}
	local html = {}
	local function c(line: string)
		table.insert(css, line)
	end
	local function h(line: string)
		table.insert(html, line)
	end
	c("<style>")
	c("  .dq-ui {")
	c("    --dq-bg: " .. look.bg .. "; --dq-ink: " .. look.ink .. "; --dq-accent: " .. look.accent .. ";")
	c("    --dq-edge: " .. look.edge .. "; --dq-radius: " .. look.radius .. "; --dq-font: " .. look.font .. ";")
	c("    --dq-line: " .. look.line .. "; --dq-shadow: " .. look.shadow .. ";")
	c("    color: var(--dq-ink); font-family: var(--dq-font);")
	c("  }")
	if with_talk then
		c("  .dq-talk { position: absolute; left: 8vw; right: 8vw; bottom: 5vh; padding: 18px 26px 28px;")
		c("    background: var(--dq-bg); border: var(--dq-line) solid var(--dq-edge); border-radius: var(--dq-radius);")
		c("    box-shadow: var(--dq-shadow); font-size: 26px; line-height: 1.35; }")
		c("  .dq-who { color: var(--dq-accent); font-weight: bold; font-size: 22px; margin-bottom: 6px; }")
		c("  .dq-next { position: absolute; right: 16px; bottom: 8px; font-size: 15px; opacity: 0.65; }")
		c("  .dq-choices { display: flex; flex-direction: column; gap: 8px; margin-top: 4px; }")
		c("  .dq-choice { display: flex; gap: 12px; text-align: left; padding: 10px 16px; font-size: 22px; font-family: var(--dq-font);")
		c("    color: var(--dq-ink); background: transparent; border: var(--dq-line) solid var(--dq-edge);")
		c("    border-radius: var(--dq-radius); }")
		c("  .dq-choice:hover, .dq-choice:focus { color: var(--dq-bg); background: var(--dq-accent); }")
		c("  .dq-choice.dq-off { opacity: 0.4; }")
		c("  .dq-number { color: var(--dq-accent); }")
	end
	if with_tracker then
		c("  .dq-quests { position: absolute; right: 2vw; top: 3vh; width: 24vw; display: flex;")
		c("    flex-direction: column; gap: 8px; }")
		c("  .dq-quest { padding: 10px 14px; background: var(--dq-bg); border: var(--dq-line) solid var(--dq-edge);")
		c("    border-radius: var(--dq-radius); box-shadow: var(--dq-shadow); }")
		c("  .dq-quest-title { color: var(--dq-accent); font-weight: bold; font-size: 18px; }")
		c("  .dq-quest-step { font-size: 16px; margin-top: 2px; }")
		c("  .dq-quest-time { font-size: 14px; opacity: 0.7; margin-top: 2px; }")
	end
	c("</style>")
	if with_talk then
		h('<div class="dq-ui dq-talk" v-if="story.talking">')
		h('  <div class="dq-who" v-if="story.speaker">{{ story.speaker }}</div>')
		h('  <div class="dq-line" v-if="!story.choosing">{{ story.text }}</div>')
		h('  <div class="dq-choices" v-if="story.choosing">')
		h(
			'    <button class="dq-choice" v-for="option in story.options" :class="{ \'dq-off\': !option.available }" @click="talk(option.number)"><span class="dq-number">{{ option.number }}</span><span>{{ option.text }}</span></button>'
		)
		h("  </div>")
		h('  <div class="dq-next" v-if="!story.choosing">Talk to go on</div>')
		h("</div>")
	end
	if with_tracker then
		h('<div class="dq-ui dq-quests" v-if="missions.length > 0">')
		h('  <div class="dq-quest" v-for="m in missions">')
		h('    <div class="dq-quest-title">{{ m.title }}</div>')
		h('    <div class="dq-quest-step">{{ m.says }}</div>')
		h('    <div class="dq-quest-time" v-if="m.time">{{ m.time }}</div>')
		h("  </div>")
		h("</div>")
	end
	return START .. "\n" .. table.concat(css, "\n") .. "\n" .. table.concat(html, "\n") .. "\n" .. STOP
end

local function yes(value: any, default: boolean): boolean
	if type(value) == "boolean" then
		return value
	end
	return default
end

function run(input)
	local arguments = input.arguments or {}
	local name = util.given(arguments, "screens_look") or "plain"
	local look = LOOKS[name]
	if not look then
		error("Pick a look: plain, pixel, storybook, sci_fi or cartoon.", 0)
	end
	local with_talk = yes(arguments.screens_talk, true)
	local with_tracker = yes(arguments.screens_tracker, true)
	if not with_talk and not with_tracker then
		error("Pick the talk box, the quest tracker or both.", 0)
	end
	local ours = block(look, with_talk, with_tracker)

	local hud = game.hud()
	local source
	local replaced = false
	if not hud or util.trim(hud) == "" then
		source = ours .. "\n"
	else
		local first = string.find(hud, START, 1, true)
		local last_start, last_stop = string.find(hud, STOP, 1, true)
		if first or last_start then
			if not first or not last_start or last_start < first
				or string.find(hud, START, first + #START, true)
				or string.find(hud, STOP, last_stop + 1, true) then
				error("The HUD has incomplete or repeated dialogue-quests markers. Restore one opening and closing pair before replacing the block.", 0)
			end
			source = string.sub(hud, 1, first - 1) .. ours .. string.sub(hud, last_stop + 1)
			replaced = true
		else
			source = hud .. "\n\n" .. ours .. "\n"
		end
	end

	local look_words = (string.gsub(name, "_", "-"))
	if source == hud then
		-- Pressed again with the same look and parts: nothing to change.
		local says = "The HUD already has these screens in the " .. look_words .. " look."
		util.show({ screens_said = says })
		return { says = says }
	end

	local edits = { { edit = "replace_screen", screen = "hud", source = source } }
	local reason = "Add the talk and quest screens"
	studio.apply_game_edits({ edits = edits, reason = reason })

	local parts = {}
	if with_talk then
		table.insert(parts, "the talk box and its choices")
	end
	if with_tracker then
		table.insert(parts, "the quest tracker")
	end
	local says = string.format(
		"%s %s to the HUD in the %s look. Their colours, corners and font are the --dq- variables at the top of the block, so the game's theme can restyle them.",
		if replaced then "Replaced" else "Added",
		util.join(parts),
		look_words
	)
	util.show({ screens_said = says })
	return { says = says }
end
