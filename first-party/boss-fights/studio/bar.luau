-- The boss bar: one marked block in the game's HUD, drawn from the values
-- the Boss bar behaviour keeps for each player. The names in it come from
-- the encounter book, so it is written again whenever the book changes one.
-- Everything about its look is a CSS variable on the block, which the game's
-- theme or the person can change after.
local Game = require("./game")
local Rules = require("../game/rules")

local Bar = {}

local START = "<!-- boss-fights:bar -->"
local STOP = "<!-- /boss-fights:bar -->"

-- Each look's colours, corner, edge and letters. `cut` is how the bar's ends
-- are shaped.
local LOOKS = {
	plain = {
		ink = "#ffffff", dim = "#ffffffb0", back = "#0b0d12b8", fill = "#e5484d", fill2 = "#b3202c", trail = "#ffd9a0",
		stance = "#ffc53d", edge = "#ffffff2e", line = "1px", radius = "6px", font = "sans-serif", space = "0.02em",
		shadow = "0 2px 10px #000a", case = "none", tall = "14px",
	},
	carved = {
		ink = "#f3e6cf", dim = "#d8c4a0c0", back = "#120d0bd9", fill = "#9e2a22", fill2 = "#5d1210", trail = "#d9a441",
		stance = "#c9a35a", edge = "#8c6b3f", line = "2px", radius = "1px", font = "serif", space = "0.14em",
		shadow = "0 2px 6px #000e", case = "uppercase", tall = "12px",
	},
	pixel = {
		ink = "#fff7e0", dim = "#fff7e0", back = "#1a1426", fill = "#ff4d5e", fill2 = "#ff4d5e", trail = "#fff7e0",
		stance = "#ffd23f", edge = "#fff7e0", line = "4px", radius = "0px", font = "monospace", space = "0.04em",
		shadow = "4px 4px 0 #000000", case = "uppercase", tall = "16px",
	},
	sci_fi = {
		ink = "#dffbff", dim = "#7fe9ffb8", back = "#04121ccc", fill = "#26e0ff", fill2 = "#0a7dbb", trail = "#ff4f7b",
		stance = "#ffe66d", edge = "#26e0ff80", line = "1px", radius = "2px", font = "sans-serif", space = "0.18em",
		shadow = "0 0 14px #26e0ff66", case = "uppercase", tall = "10px",
	},
	cartoon = {
		ink = "#ffffff", dim = "#fff3c4", back = "#2b1b3d", fill = "#ff5d5d", fill2 = "#ff9a3d", trail = "#ffffff",
		stance = "#ffe14d", edge = "#2b1b3d", line = "4px", radius = "14px", font = "sans-serif", space = "0.01em",
		shadow = "0 5px 0 #2b1b3d", case = "none", tall = "20px",
	},
}
Bar.LOOKS = LOOKS
Bar.LOOK_ORDER = { "plain", "carved", "pixel", "sci_fi", "cartoon" }

local function safe(text)
	text = string.gsub(text, "[%c]", " ")
	text = string.gsub(text, "&", "&amp;")
	text = string.gsub(text, "<", "&lt;")
	text = string.gsub(text, ">", "&gt;")
	-- Two braces would be read as something to work out.
	return (string.gsub(string.gsub(text, "{", "&#123;"), "}", "&#125;"))
end

-- Who can have a bar: everybody who leads, or everyone when nobody does.
local function leaders(book)
	local list = {}
	for _, id in ipairs(book.fighter_ids) do
		local one = book.fighters[id]
		if one.role == "boss" or one.role == "elite" then
			list[#list + 1] = { number = one.number, fighter = one }
		end
	end
	return list
end

-- One boss's name, bar and stance. `b` is "" for the first and "_b" for a
-- second fought at the same time.
local function rows(h, list, b)
	local at = "me.boss_bar."
	h(`  <div class="bf-one" v-if="{at}who{b} > 0">`)
	h('    <div class="bf-names">')
	for _, one in ipairs(list) do
		local fighter = one.fighter
		h(`      <div class="bf-name" v-if="{at}who{b} == {one.number}">{safe(fighter.name)}</div>`)
		if fighter.title ~= "" and b == "" then
			h(`      <div class="bf-title" v-if="{at}who == {one.number}">{safe(fighter.title)}</div>`)
		end
	end
	h("    </div>")
	h('    <div class="bf-bar">')
	h(`      <div class="bf-trail" :style="\{ transform: 'scaleX(' + {at}health{b} / 100 + ')' }"></div>`)
	h(`      <div class="bf-fill" :style="\{ transform: 'scaleX(' + {at}health{b} / 100 + ')' }"></div>`)
	if b == "" then
		-- A notch where each phase begins.
		for _, one in ipairs(list) do
			for p, phase in ipairs(one.fighter.phases) do
				if p > 1 and phase.at > 0 and phase.at < 1 then
					h(`      <i class="bf-notch" v-if="{at}who == {one.number}" style="left: {math.floor(phase.at * 1000 + 0.5) / 10}%"></i>`)
				end
			end
		end
	end
	h("    </div>")
	local breaks = {}
	for _, one in ipairs(list) do
		if one.fighter.stance > 0 then
			breaks[#breaks + 1] = `{at}who{b} == {one.number}`
		end
	end
	if #breaks > 0 then
		h(`    <div class="bf-stance" v-if="{table.concat(breaks, " || ")}"><div class="bf-poise" :style="\{ transform: 'scaleX(' + {at}stance{b} / 100 + ')' }"></div></div>`)
	end
	h("  </div>")
end

-- The block for a book, in a look, at the top or the bottom of the screen.
function Bar.block(book, look, place)
	local l = LOOKS[look] or LOOKS.plain
	local out = {}
	local function h(line)
		out[#out + 1] = line
	end
	local list = leaders(book)
	h(START .. ` <!-- look: {LOOKS[look] and look or "plain"}, at the {place == "bottom" and "bottom" or "top"} -->`)
	h("<style>")
	h("  .bf-bars, .bf-won {")
	h(`    --bf-ink: {l.ink}; --bf-dim: {l.dim}; --bf-back: {l.back}; --bf-fill: {l.fill}; --bf-fill2: {l.fill2};`)
	h(`    --bf-trail: {l.trail}; --bf-stance: {l.stance}; --bf-edge: {l.edge}; --bf-line: {l.line}; --bf-radius: {l.radius};`)
	h(`    --bf-font: {l.font}; --bf-shadow: {l.shadow}; --bf-tall: {l.tall};`)
	h("  }")
	h("  .bf-bars {")
	h(`    position: absolute; left: 22vw; width: 56vw; {place == "bottom" and "bottom: 7vh" or "top: 4vh"}; display: flex; flex-direction: column; gap: 14px;`)
	h("    color: var(--bf-ink); font-family: var(--bf-font); pointer-events: none; animation: bf-in 0.45s ease-out;")
	h("  }")
	h("  @keyframes bf-in { from { opacity: 0; transform: translateY(-12px); } to { opacity: 1; transform: translateY(0px); } }")
	h("  .bf-names { display: flex; align-items: baseline; gap: 14px; margin-bottom: 6px; }")
	h(`  .bf-name \{ font-size: 24px; font-weight: bold; letter-spacing: {l.space}; text-transform: {l.case}; text-shadow: 0 2px 4px #000c; }`)
	h("  .bf-title { font-size: 15px; color: var(--bf-dim); text-shadow: 0 1px 3px #000c; }")
	h("  .bf-bar { position: relative; height: var(--bf-tall); background: var(--bf-back); border: var(--bf-line) solid var(--bf-edge);")
	h("    border-radius: var(--bf-radius); box-shadow: var(--bf-shadow); overflow: hidden; }")
	h("  .bf-fill, .bf-trail { position: absolute; left: 0; top: 0; width: 100%; height: 100%; transform-origin: left center; }")
	h("  .bf-fill { background: linear-gradient(180deg, var(--bf-fill), var(--bf-fill2)); transition: transform 0.12s linear; }")
	h("  .bf-trail { background: var(--bf-trail); transition: transform 0.7s ease-in 0.25s; }")
	h("  .bf-notch { position: absolute; top: 0; width: 2px; height: 100%; margin-left: -1px; background: var(--bf-ink); opacity: 0.55; }")
	h("  .bf-stance { height: 5px; margin-top: 5px; width: 60%; background: var(--bf-back); border-radius: var(--bf-radius); overflow: hidden; }")
	h("  .bf-poise { width: 100%; height: 100%; background: var(--bf-stance); transform-origin: left center; transition: transform 0.2s linear; }")
	h("  .bf-wave { font-size: 20px; font-weight: bold; text-align: center; text-shadow: 0 2px 4px #000c; }")
	h("  .bf-won { position: absolute; left: 0; right: 0; top: 34vh; text-align: center; color: var(--bf-ink); font-family: var(--bf-font);")
	h("    pointer-events: none; animation: bf-won 3.4s ease-out both; }")
	h("  @keyframes bf-won { 0% { opacity: 0; transform: scale(1.25); } 12% { opacity: 1; transform: scale(1); } 80% { opacity: 1; transform: scale(1); } 100% { opacity: 0; transform: scale(1.02); } }")
	h(`  .bf-won-big \{ font-size: 54px; font-weight: bold; letter-spacing: {l.space}; text-transform: {l.case}; text-shadow: 0 4px 18px #000d; }`)
	h(`  .bf-won-small \{ font-size: 32px; font-weight: bold; letter-spacing: {l.space}; color: var(--bf-ink); text-shadow: 0 2px 8px #000d; }`)
	h("</style>")
	h('<div class="bf-bars" v-if="me.boss_bar.state == 1">')
	if #list > 0 then
		rows(h, list, "")
		rows(h, list, "_b")
	end
	h('  <div class="bf-wave" v-if="me.boss_bar.waves > 1">Wave {{ me.boss_bar.wave }} of {{ me.boss_bar.waves }}</div>')
	h("</div>")
	h('<div class="bf-won" v-if="me.boss_bar.state == 2">')
	for _, id in ipairs(book.fight_ids) do
		local fight = book.fights[id]
		h(`  <div class="bf-won-big" v-if="me.boss_bar.fight == {fight.number}">{safe(fight.name)}</div>`)
	end
	h('  <div class="bf-won-small">Beaten</div>')
	h("</div>")
	h(STOP)
	return table.concat(out, "\n")
end

-- The look and place a HUD's block was made with, or nil when it has none.
function Bar.of(source)
	local from = source and string.find(source, START, 1, true)
	if not from then
		return nil
	end
	local look, place = string.match(source, "^ <!%-%- look: ([%w_]+), at the (%w+)", from + #START)
	return look or "plain", place or "top"
end

-- A HUD with the block in it, put where the old one was, or at its end.
function Bar.put(source, block)
	source = source or ""
	local from, last = string.find(source, START, 1, true)
	local stop, end_ = string.find(source, STOP, 1, true)
	if not from and not stop then
		local gap = source == "" and "" or string.sub(source, -1) == "\n" and "\n" or "\n\n"
		return source .. gap .. block .. "\n"
	end
	if not from or not stop or stop < from or string.find(source, START, last + 1, true) or string.find(source, STOP, end_ + 1, true) then
		error("The HUD holds part of a boss bar: its first or last marked line is missing or there twice. Take what is left of it out of the HUD, then add it again.", 0)
	end
	return string.sub(source, 1, from - 1) .. block .. string.sub(source, end_ + 1)
end

-- A HUD without the block, or nil when it has none.
function Bar.out(source)
	if not Bar.of(source) then
		return nil
	end
	local text = Bar.put(source, "")
	return (string.gsub(string.gsub(text, "\n\n\n+", "\n\n"), "^%s+$", ""))
end

-- The edit that puts the bar in the HUD or brings it up to date with a book,
-- or nil when it says the same already. With no look it only updates a bar
-- the game already has.
function Bar.edit(raw, look, place)
	local source = Game.hud()
	local has, was = Bar.of(source)
	if not has and not look then
		return nil
	end
	local text = Bar.put(source, Bar.block((Rules.read(raw)), look or has, place or was))
	if text == source then
		return nil
	end
	return { edit = "replace_screen", screen = "hud", source = text }
end

return Bar
