-- The add-bars tool: health and stamina, the rival's health and a combo
-- counter, added to the game's HUD as one marked block in a look to start
-- from. Its colours, corners and font are CSS variables on the block, so
-- the game's theme or the assistant restyles it. Pressing again replaces
-- the block and leaves the rest of the HUD as it is.
local Common = require("./common")

local START = "<!-- melee-combat:bars -->"
local STOP = "<!-- /melee-combat:bars -->"

local ORDER = { "plain", "pixel", "storybook", "sci_fi", "cartoon" }
-- Each look: a bar's empty colour, its edge, the words, health and what it
-- just lost, stamina, the rival, the counter's accent, the corner, the
-- edge's width, how far a bar leans, the shadow and the font.
local LOOKS = {
	plain = {
		bg = "#0d0f14b3", edge = "#ffffff2e", ink = "#f5f6f8", health = "#e5484d", lost = "#ffd8a8", stamina = "#5bd38a",
		rival = "#f0833a", accent = "#ffcf5c", radius = "1vh", line = "0.15vh", lean = "0deg", shadow = "0 0.4vh 1.4vh #0007", font = "sans-serif",
	},
	pixel = {
		bg = "#1b1b2fff", edge = "#f4f4e8", ink = "#f4f4e8", health = "#ef476f", lost = "#f4f4e8", stamina = "#06d6a0",
		rival = "#ff9f1c", accent = "#ffd166", radius = "0", line = "0.4vh", lean = "0deg", shadow = "0.5vh 0.5vh 0 #000000", font = "monospace",
	},
	storybook = {
		bg = "#3b2a1acc", edge = "#d9b77a", ink = "#f6ecd6", health = "#b3382c", lost = "#f6ecd6", stamina = "#6f8f3f",
		rival = "#8c4a7d", accent = "#f0c66a", radius = "0.6vh", line = "0.3vh", lean = "0deg", shadow = "0 0.5vh 1.4vh #3b2a1a88", font = "serif",
	},
	sci_fi = {
		bg = "#06141fd9", edge = "#38f2ff99", ink = "#d7f9ff", health = "#38f2ff", lost = "#ffffff", stamina = "#8dff7a",
		rival = "#ff4fa3", accent = "#38f2ff", radius = "0", line = "0.15vh", lean = "-24deg", shadow = "0 0 1.8vh #38f2ff55", font = "sans-serif",
	},
	cartoon = {
		bg = "#fffdf5ff", edge = "#1d1d1d", ink = "#1d1d1d", health = "#ff4d6d", lost = "#ffd23f", stamina = "#3ddc84",
		rival = "#ff8c1a", accent = "#ff5d8f", radius = "2vh", line = "0.45vh", lean = "0deg", shadow = "0 0.6vh 0 #1d1d1d", font = "sans-serif",
	},
}

local function block(look, versus, stamina, rival, combo)
	local css, html = {}, {}
	local function c(line)
		css[#css + 1] = line
	end
	local function h(line)
		html[#html + 1] = line
	end
	c("<style>")
	c("  .mc-ui {")
	c("    --mc-bg: " .. look.bg .. "; --mc-edge: " .. look.edge .. "; --mc-ink: " .. look.ink .. ";")
	c("    --mc-health: " .. look.health .. "; --mc-lost: " .. look.lost .. "; --mc-stamina: " .. look.stamina .. ";")
	c("    --mc-rival: " .. look.rival .. "; --mc-accent: " .. look.accent .. "; --mc-radius: " .. look.radius .. ";")
	c("    --mc-line: " .. look.line .. "; --mc-lean: " .. look.lean .. "; --mc-shadow: " .. look.shadow .. ";")
	c("    --mc-font: " .. look.font .. "; position: absolute; color: var(--mc-ink); font-family: var(--mc-font);")
	c("  }")
	if versus then
		c("  .mc-me { left: 4vw; top: 5vh; width: 40vw; }")
		c("  .mc-rival { right: 4vw; top: 5vh; width: 40vw; }")
	else
		c("  .mc-me { left: 4vw; bottom: 6vh; width: 26vw; }")
		c("  .mc-rival { left: 32vw; top: 5vh; width: 36vw; }")
	end
	c("  .mc-bar { position: relative; height: 2.6vh; overflow: hidden; background: var(--mc-bg);")
	c("    border: var(--mc-line) solid var(--mc-edge); border-radius: var(--mc-radius);")
	c("    box-shadow: var(--mc-shadow); transform: skewX(var(--mc-lean)); }")
	c("  .mc-bar.mc-thin { height: 1.4vh; width: 72%; margin-top: 0.9vh; }")
	c("  .mc-fill, .mc-lost { position: absolute; left: 0; top: 0; bottom: 0; }")
	-- What was just lost stays a moment, then runs down after the rest.
	c("  .mc-lost { background: var(--mc-lost); transition: width 0.45s ease-out 0.35s; }")
	c("  .mc-fill { background: var(--mc-health); transition: width 0.08s linear; }")
	c("  .mc-thin .mc-fill { background: var(--mc-stamina); }")
	c("  .mc-rival .mc-fill { background: var(--mc-rival); }")
	if versus then
		c("  .mc-rival .mc-fill, .mc-rival .mc-lost { left: auto; right: 0; }")
	end
	c("  .mc-low .mc-fill { animation: mc-beat 0.6s ease-in-out infinite alternate; }")
	c("  @keyframes mc-beat { from { opacity: 1; } to { opacity: 0.55; } }")
	if combo then
		c("  .mc-combo { right: 6vw; top: 34vh; text-align: right; transform: skewX(-8deg); }")
		c("  .mc-count { font-size: 10vh; line-height: 1; font-weight: bold; color: var(--mc-accent);")
		c("    text-shadow: 0 0.4vh 1vh #000a; animation: mc-pop 0.16s ease-out; }")
		c("  .mc-hits { font-size: 3vh; font-weight: bold; text-shadow: 0 0.2vh 0.6vh #000a; color: #ffffff; }")
		c("  @keyframes mc-pop { from { transform: scale(1.7); opacity: 0.4; } to { transform: scale(1); opacity: 1; } }")
	end
	c("</style>")
	local function bar(share, class)
		local wide = ":style=\"{ width: (" .. share .. " * 100) + '%' }\""
		return '<div class="mc-bar' .. class .. '"><div class="mc-lost" ' .. wide .. '></div><div class="mc-fill" ' .. wide .. "></div></div>"
	end
	h('<div class="mc-ui mc-me" v-if="me.melee_fx && me.melee_fx.health >= 0" :class="{ \'mc-low\': me.melee_fx.health <= 0.25 }">')
	h("  " .. bar("me.melee_fx.health", ""))
	if stamina then
		h('  <div v-if="me.melee_fx.stamina >= 0">' .. bar("me.melee_fx.stamina", " mc-thin") .. "</div>")
	end
	h("</div>")
	if rival then
		h('<div class="mc-ui mc-rival" v-if="me.melee_fx && me.melee_fx.rival >= 0">')
		h("  " .. bar("me.melee_fx.rival", ""))
		h("</div>")
	end
	if combo then
		h('<div class="mc-ui mc-combo" v-if="me.melee && me.melee.combo > 1">')
		h('  <div class="mc-count" v-for="hits in [me.melee.combo]" :key="hits">{{ hits }}</div>')
		h('  <div class="mc-hits">hits</div>')
		h("</div>")
	end
	return START .. "\n" .. table.concat(css, "\n") .. "\n" .. table.concat(html, "\n") .. "\n" .. STOP
end

-- The game's HUD, whole, or nil when it has none.
local function hud()
	for _, file in ipairs(studio.list_game_files({}).files or {}) do
		if file.path == "screens/hud.html" then
			local parts, offset = {}, 1
			for _ = 1, 100 do
				local page = studio.read_game_file({ path = file.path, offset = offset, limit = 2000 })
				parts[#parts + 1] = page.content or ""
				if page.next_offset == nil then
					break
				end
				offset = page.next_offset
			end
			return table.concat(parts, "\n")
		end
	end
	return nil
end

-- The HUD with our block in it, in place of the one it had.
local function placed(source, ours)
	if source == nil or not string.find(source, "%S") then
		return ours .. "\n", false
	end
	local first = string.find(source, START, 1, true)
	local from, last = string.find(source, STOP, 1, true)
	if first == nil and from == nil then
		return source .. "\n\n" .. ours .. "\n", false
	end
	if first == nil or from == nil or from < first
		or string.find(source, START, first + 1, true) or string.find(source, STOP, last + 1, true) then
		error("The HUD has a part of the fight bars, or has them twice. Keep one " .. START .. " and one " .. STOP .. " with the bars between them, then press again.", 0)
	end
	return string.sub(source, 1, first - 1) .. ours .. string.sub(source, last + 1), true
end

function run(input)
	local args = input.arguments or {}
	local name = Common.given(args.bars_look) or "plain"
	local look = LOOKS[name]
	if look == nil then
		error("There is no look called " .. name .. ". Pick " .. Common.list_of(ORDER, "or") .. ".", 0)
	end
	local stamina, rival, combo = args.bars_stamina ~= false, args.bars_rival ~= false, args.bars_combo ~= false
	local before = hud()
	local source, replaced = placed(before, block(look, args.bars_place == "versus", stamina, rival, combo))
	local parts = { "health" }
	for _, part in ipairs({ { stamina, "stamina" }, { rival, "the rival's health" }, { combo, "the combo" } }) do
		if part[1] then
			parts[#parts + 1] = part[2]
		end
	end
	local title, status = "The HUD already has these bars.", "info"
	if source ~= before then
		studio.apply_game_edits({ edits = { { edit = "replace_screen", screen = "hud", source = source } }, reason = "Add the fight bars" })
		title, status = (if replaced then "Changed" else "Added") .. " the fight bars.", "success"
	end
	local more = "They show " .. Common.list_of(parts) .. " of whoever plays a fighter. "
		.. "Their colours, corners and font are the --mc- variables at the top of the block in the HUD."
	Common.show(Common.PANEL, Common.said({}, "bars", status, title, more))
	return { says = title .. " " .. more }
end
