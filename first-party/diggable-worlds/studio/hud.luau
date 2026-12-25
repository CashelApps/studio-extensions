-- Digging on screen: the money, the bag filling up, the tools, how deep
-- the player is, what stops them, what their detector hears and the
-- stall's prices, as one marked block of the game's HUD. Every colour,
-- corner and font is a CSS variable at the top of the block, so the game's
-- own look goes on there; writing the block again leaves the rest of the
-- HUD as it is.
local Core = require("game/core")

local Hud = {}

local START = "<!-- diggable-worlds:hud"
local STOP = "<!-- /diggable-worlds:hud -->"

-- What the block can show, in the order it is written.
Hud.PARTS = { "money", "bag", "tools", "depth", "aim", "detector", "shop" }

-- Each look: the panels' colour, the words on them, what stands out, the
-- colour of a warning, the panels' edge, their corners, the font, how wide
-- the edge is, the shadow, and a strip along the top of a panel.
local LOOKS = {
	plain = {
		bg = "#14161ce0",
		ink = "#f4f4f4",
		accent = "#ffd166",
		warn = "#ff7b6b",
		edge = "#ffffff2e",
		radius = "0.6em",
		font = "sans-serif",
		line = "1px",
		shadow = "0 4px 14px #0007",
		strip = "none",
	},
	pixel = {
		bg = "#1b1b2f",
		ink = "#f4f4e8",
		accent = "#ffd166",
		warn = "#ff6b6b",
		edge = "#f4f4e8",
		radius = "0px",
		font = "monospace",
		line = "3px",
		shadow = "4px 4px 0 #000000",
		strip = "none",
	},
	storybook = {
		bg = "#f6ecd6f2",
		ink = "#3b2a1a",
		accent = "#a5481f",
		warn = "#b3261e",
		edge = "#8a6a3f",
		radius = "0.8em",
		font = "serif",
		line = "2px",
		shadow = "0 5px 14px #3b2a1a55",
		strip = "none",
	},
	sci_fi = {
		bg = "#06141fd9",
		ink = "#d7f9ff",
		accent = "#38f2ff",
		warn = "#ff8f5e",
		edge = "#38f2ff80",
		radius = "2px",
		font = "sans-serif",
		line = "1px",
		shadow = "0 0 12px #38f2ff40",
		strip = "linear-gradient(90deg, #38f2ff, #38f2ff00)",
	},
	cartoon = {
		bg = "#fffdf5",
		ink = "#1d1d1d",
		accent = "#e0386f",
		warn = "#c4320a",
		edge = "#1d1d1d",
		radius = "1.1em",
		font = "sans-serif",
		line = "3px",
		shadow = "0 5px 0 #1d1d1d",
		strip = "none",
	},
	industrial = {
		bg = "#23262bf0",
		ink = "#f1efe6",
		accent = "#ffb81c",
		warn = "#ff6f4d",
		edge = "#0c0d0f",
		radius = "0.2em",
		font = "sans-serif",
		line = "2px",
		shadow = "0 4px 10px #0009",
		strip = "repeating-linear-gradient(135deg, #ffb81c 0 10px, #17181b 10px 20px)",
	},
}
-- The free font each look is drawn for. A game that has fonts keeps to its
-- own: a look only names one for a game that has none.
local FONTS = {
	plain = "Inter",
	pixel = "Pixelify Sans",
	storybook = "Lora",
	sci_fi = "Orbitron",
	cartoon = "Fredoka",
	industrial = "Barlow Condensed",
}
-- The parts of a look a game can change in its own HUD, which stay as they
-- are when the block is written again.
local OWN = { "bg", "ink", "accent", "warn", "edge", "radius", "font", "line", "shadow", "strip" }
Hud.LOOKS = { "plain", "pixel", "storybook", "sci_fi", "cartoon", "industrial" }

--- The look `word` names, or nil.
function Hud.look(word: string?): string?
	local want = string.gsub(Core.plain(word or ""), "[%s_%-]", "")
	for _, name in Hud.LOOKS do
		if (string.gsub(name, "_", "")) == want then
			return name
		end
	end
	return nil
end

--- What to say of a screen in the look `word` in a game with no font, which
--- draws no words at all.
function Hud.wordless(word: string?): string
	return `The game has no font yet, so its screens show no words. Add {FONTS[word or "plain"] or FONTS.plain}, which suits this look, in Screens or with add_game_font.`
end

-- Pictures of what a player digs with, drawn as lines 24 across.
local PICTURES = {
	pick = "M3.5 9.5C8 3.5 16 3.5 20.5 9.5M12 5V21",
	shovel = "M12 3V13M9 3H15M8 13H16V16.5C16 19.5 13.5 21 12 21.5C10.5 21 8 19.5 8 16.5Z",
	drill = "M3 6H13V13H3ZM13 7.5H16L21 9.5L16 11.5H13M6 13V20H10V13",
	laser = "M3 9H14V14H3ZM6 14V20H9.5V14M17 11.5H22M16.5 8L19 6M16.5 15L19 17",
	hammer = "M6 4H18V10H6ZM12 10V21",
	axe = "M8 21L15 4M14 6C17 4 20 6 21 11C18 10.5 15 11.5 12.5 11",
	charge = "M5 14A6 6 0 1 0 17 14A6 6 0 1 0 5 14ZM15 9.5L17.5 7C18.5 6 20 6.5 20.5 4",
}
local WORDS = {
	{ "shovel", "shovel" },
	{ "spade", "shovel" },
	{ "scoop", "shovel" },
	{ "spoon", "shovel" },
	{ "trowel", "shovel" },
	{ "drill", "drill" },
	{ "bore", "drill" },
	{ "laser", "laser" },
	{ "beam", "laser" },
	{ "ray", "laser" },
	{ "plasma", "laser" },
	{ "hammer", "hammer" },
	{ "axe", "axe" },
}

local function picture(name: string): string
	local word = string.lower(name)
	local shape = "pick"
	if not string.find(word, "pick", 1, true) then
		for _, pair in WORDS do
			if string.find(word, pair[1], 1, true) then
				shape = pair[2]
				break
			end
		end
	end
	return PICTURES[shape]
end

local function drawn(path: string): string
	return `<svg class="dw-icon" viewBox="0 0 24 24"><path d="{path}" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>`
end

-- `word` as a screen shows it, with nothing in it a screen would read as
-- its own.
local MARKS = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["{"] = "&#123;", ["}"] = "&#125;" }
local function safe(word: string): string
	return (string.gsub(word, '[&<>"{}]', MARKS))
end

-- A number inside the screen's own sums.
local function n(value: number): string
	return Core.short(value)
end

-- An action's name between quotes, or its usual one when it has marks a
-- screen would trip over.
local function action(word: any, usual: string): string
	return if type(word) == "string" and string.match(word, "^[%w_%-%.]+$") then word else usual
end

-- What a stylesheet needs for `parts`, over the look's variables.
local function styles(look, parts, how): string
	local out = {}
	local function c(line: string)
		table.insert(out, "  " .. line)
	end
	c(".dw-ui {")
	c(`  --dw-bg: {look.bg}; --dw-ink: {look.ink}; --dw-accent: {look.accent}; --dw-warn: {look.warn};`)
	c(`  --dw-edge: {look.edge}; --dw-radius: {look.radius}; --dw-font: {look.font}; --dw-line: {look.line};`)
	c(`  --dw-shadow: {look.shadow}; --dw-strip: {look.strip};`)
	c("  position: absolute; box-sizing: border-box; color: var(--dw-ink); font-family: var(--dw-font);")
	c("  font-size: clamp(12px, 2vh, 26px); line-height: 1.3; font-variant-numeric: tabular-nums;")
	c("}")
	c(".dw-panel { padding: 0.6em 0.8em; background: var(--dw-bg); border: var(--dw-line) solid var(--dw-edge);")
	c("  border-radius: var(--dw-radius); box-shadow: var(--dw-shadow); }")
	if look.strip ~= "none" then
		c(".dw-bag::before, .dw-shop::before { content: ''; display: block; height: 4px; margin: -0.25em 0 0.45em; background: var(--dw-strip); }")
	end
	c(".dw-row { display: flex; justify-content: space-between; align-items: baseline; gap: 1em; }")
	c(".dw-icon { width: 1.7em; height: 1.7em; flex: none; }")
	c(".dw-key { padding: 0.05em 0.45em; border: 1px solid currentColor; border-radius: min(var(--dw-radius), 0.3em); font-style: normal; font-size: 0.8em; opacity: 0.8; }")
	if parts.money then
		c(".dw-money { top: 3vh; right: 3vh; font-size: clamp(16px, 3.2vh, 40px); font-weight: bold; color: var(--dw-accent); padding: 0.2em 0.6em; }")
	end
	if parts.bag then
		c(".dw-bag { right: 3vh; bottom: 3vh; width: 16em; }")
		c(".dw-bar { display: flex; height: 0.8em; margin: 0.35em 0; overflow: hidden; border-radius: min(var(--dw-radius), 0.3em); background: #80808055; }")
		c(".dw-bar i { height: 100%; }")
		c(".dw-items { display: flex; flex-wrap: wrap; gap: 0.15em 0.8em; font-size: 0.9em; }")
		c(".dw-item { display: flex; align-items: center; gap: 0.35em; }")
		c(".dw-item i { width: 0.75em; height: 0.75em; border-radius: min(var(--dw-radius), 0.2em); border: 1px solid #8080808c; }")
		c(".dw-full { color: var(--dw-warn); }")
	end
	if parts.tools then
		c(".dw-tools { left: 50%; bottom: 3vh; transform: translateX(-50%); display: flex; align-items: flex-end; gap: 0.45em; }")
		c(".dw-slot { position: relative; min-width: 3.6em; padding: 0.4em 0.4em 0.25em; display: flex; flex-direction: column; align-items: center;")
		c("  background: var(--dw-bg); border: var(--dw-line) solid var(--dw-edge); border-radius: var(--dw-radius); opacity: 0.72;")
		c("  transition: transform 0.12s ease-out, opacity 0.12s; }")
		c(".dw-slot span { font-size: 0.75em; white-space: nowrap; }")
		c(".dw-slot.dw-on { opacity: 1; color: var(--dw-accent); border-color: var(--dw-accent); transform: translateY(-0.35em); }")
		c(".dw-count { position: absolute; top: 0.1em; right: 0.4em; font-weight: bold; }")
		c(".dw-tools .dw-key { background: var(--dw-bg); opacity: 1; }")
	end
	if parts.depth then
		c(".dw-depth { left: 3vh; top: 50%; transform: translateY(-50%); }")
		c(`.dw-strip \{ position: relative; width: 0.9em; height: {n(how.tall)}em; border: var(--dw-line) solid var(--dw-edge); border-radius: min(var(--dw-radius), 0.5em); box-shadow: var(--dw-shadow); }`)
		c(".dw-strip i { position: absolute; left: 0; right: 0; }")
		c(".dw-strip i:first-child { border-top-left-radius: min(var(--dw-radius), 0.4em); border-top-right-radius: min(var(--dw-radius), 0.4em); }")
		c(".dw-strip i.dw-last { border-bottom-left-radius: min(var(--dw-radius), 0.4em); border-bottom-right-radius: min(var(--dw-radius), 0.4em); }")
		c(".dw-mark { position: absolute; left: 0; top: 0; transition: transform 0.2s ease-out; }")
		c(".dw-strip .dw-mark i { left: -0.35em; right: auto; top: -2px; width: 1.6em; height: 4px; background: var(--dw-accent); border-radius: min(var(--dw-radius), 2px); }")
		c(".dw-mark div { position: absolute; left: 1.7em; top: 0; transform: translateY(-50%); display: flex; flex-direction: column; padding: 0.2em 0.6em;")
		c("  background: var(--dw-bg); border: var(--dw-line) solid var(--dw-edge); border-radius: var(--dw-radius); box-shadow: var(--dw-shadow); white-space: nowrap; }")
		c(".dw-mark b { color: var(--dw-accent); font-size: 1.15em; line-height: 1.15; } .dw-mark small { font-size: 0.78em; opacity: 0.85; }")
	end
	if parts.aim then
		c(".dw-ring { stroke: var(--dw-accent); }")
		if how.centre then
			c(".dw-aim { left: 50%; top: 50%; width: 0; height: 0; }")
			c(".dw-aim svg { position: absolute; left: -1.4em; top: -1.4em; width: 2.8em; height: 2.8em; }")
			c(".dw-hint { position: absolute; top: 2em; left: 0; transform: translateX(-50%); }")
		else
			c(".dw-aim { left: 50%; bottom: calc(3vh + 5.2em); transform: translateX(-50%); display: flex; align-items: center; gap: 0.5em; }")
			c(".dw-aim svg { width: 1.8em; height: 1.8em; flex: none; }")
		end
		c(".dw-hint { padding: 0.15em 0.7em; background: var(--dw-bg); border: var(--dw-line) solid var(--dw-edge); border-radius: var(--dw-radius); white-space: nowrap; }")
		c(".dw-hint.dw-warn { color: var(--dw-warn); }")
	end
	if parts.detector then
		c(".dw-ping { left: 50%; top: 3vh; transform: translateX(-50%); display: flex; align-items: center; gap: 0.7em; }")
		c(".dw-bars { display: flex; align-items: flex-end; gap: 0.2em; height: 1.3em; }")
		c(".dw-bars i { width: 0.35em; background: currentColor; opacity: 0.25; }")
		c(".dw-bars i.dw-lit { opacity: 1; background: var(--dw-accent); }")
	end
	if parts.shop then
		c(".dw-shop { right: 3vh; top: 50%; transform: translateY(-50%); width: 19em; display: flex; flex-direction: column; gap: 0.45em; }")
		c(".dw-shop h3 { margin: 0; font-size: 1.05em; color: var(--dw-accent); }")
		c(".dw-buy { box-sizing: border-box; display: flex; align-items: center; gap: 0.6em; width: 100%; padding: 0.45em 0.6em; text-align: left; color: var(--dw-ink);")
		c("  font-family: var(--dw-font); font-size: 1em; background: transparent; border: var(--dw-line) solid var(--dw-edge); border-radius: var(--dw-radius); }")
		c(".dw-buy:hover, .dw-buy:focus { border-color: var(--dw-accent); color: var(--dw-accent); }")
		c(".dw-buy > span { flex: 1; display: flex; flex-direction: column; }")
		c(".dw-buy small { font-size: 0.78em; opacity: 0.8; }")
		c(".dw-buy.dw-dear { opacity: 0.5; }")
		c(".dw-done { font-size: 0.85em; opacity: 0.75; }")
	end
	if parts.tools and parts.bag then
		-- On a phone held upright the row of tools would reach the bag, so the
		-- bag goes under the money and the tools take the whole width, on two
		-- rows when they need them.
		c("@media (orientation: portrait) {")
		c(`  .dw-bag \{ top: {if parts.money then 10 else 3}vh; bottom: auto; }`)
		c("  .dw-tools { left: 3vw; right: 3vw; transform: none; justify-content: center; flex-wrap: wrap; }")
		if parts.aim and not how.centre then
			c("  .dw-aim { bottom: calc(3vh + 10em); }")
		end
		if parts.detector then
			c("  .dw-ping { left: 3vh; transform: none; }")
		end
		c("}")
	end
	return "<style>\n" .. table.concat(out, "\n") .. "\n</style>"
end

-- The first tool that digs ground of `tier`, or nil when none does.
local function digs_it(tools, tier: number)
	for i, tool in tools do
		if tool.tier >= tier then
			return tool, i
		end
	end
	return nil
end

-- What tool `i` is better at than the one before it, in a few words.
local function better(figures, i: number): string
	local tool, last = figures.tools[i], figures.tools[i - 1]
	local new = {}
	for _, row in figures.rules.rows do
		if row.tier > last.tier and row.tier <= tool.tier and #new < 2 then
			table.insert(new, safe(string.lower(figures.label(row.name))))
		end
	end
	if #new > 0 then
		return `Digs {table.concat(new, " and ")}`
	elseif tool.power > last.power then
		return `{n(math.floor(tool.power / last.power * 10 + 0.5) / 10)} times faster`
	elseif tool.bite > last.bite then
		return "Takes bigger bites"
	elseif tool.reach > last.reach then
		return "Reaches further"
	end
	return "A better tool"
end

--- The block for `figures` (`Figures.of`'s answer). `how` is {look, parts
--- (a set), centre: whether the player aims with the middle of the
--- screen, reach: how far the detector hears, depot: the stall's
--- settings, shop_name: what the stall is called, digger: the player's
--- settings, detects: whether there's a detector, wordless: whether the
--- game has no font, own: the look's colours, corners and font as the game
--- has changed them}.
function Hud.block(figures, how): string
	local look = table.clone(LOOKS[how.look or "plain"])
	if how.wordless then
		look.font = `"{FONTS[how.look or "plain"]}", {look.font}`
	end
	for key, value in how.own or {} do
		look[key] = value
	end
	local parts = how.parts
	local depot, digger = how.depot or {}, how.digger or {}
	local money = "me." .. action(depot.money, "dig_bag.money")
	local times = depot.price_times or 1
	local html = {}
	local function h(line: string)
		table.insert(html, line)
	end
	local function key(word: any, usual: string): string
		return "{{ settings.control_labels." .. action(word, usual) .. " }}"
	end
	local worths = {}
	for i, item in figures.items do
		if item.worth > 0 and times > 0 then
			table.insert(worths, `me.dig_bag.c{i} * {n(item.worth * times)}`)
		end
	end
	-- Shops pay in whole coins and leave the rest in the bag. A little over,
	-- as sums of hundredths fall just short of what they are.
	local worth = if #worths > 0 then `floor({table.concat(worths, " + ")} + 0.0001)` else "0"

	if parts.money then
		h('<div class="dw-ui dw-panel dw-money" v-if="me.dig_bag">{{ money(' .. money .. ") }}</div>")
	end
	if parts.bag then
		h('<div class="dw-ui dw-panel dw-bag" v-if="me.dig_bag">')
		h(
			'  <div class="dw-row" :class="{ \'dw-full\': me.dig_bag.used >= me.dig_bag.room - 0.05 }"><b>Bag</b><span>{{ number(round(me.dig_bag.used)) }} / {{ number(me.dig_bag.room) }}</span></div>'
		)
		h('  <div class="dw-bar">')
		for i, item in figures.items do
			local colour = item.colour or figures.colours[item.from] or "#999999"
			h(
				`    <i style="background: {colour}" :style="\{ width: me.dig_bag.c{i} / max(me.dig_bag.room, 1) * 100 + '%' }"></i>`
			)
		end
		h("  </div>")
		h('  <div class="dw-items">')
		for i, item in figures.items do
			local colour = item.colour or figures.colours[item.from] or "#999999"
			h(
				`    <span class="dw-item" v-if="me.dig_bag.c{i} >= 0.5"><i style="background: {colour}"></i>{safe(item.name)} <b>`
					.. "{{ number(round(me.dig_bag.c"
					.. i
					.. ")) }}</b></span>"
			)
		end
		h("  </div>")
		if worth ~= "0" then
			h('  <div class="dw-row" v-if="me.dig_bag.used >= 0.5"><span>Worth</span><b>{{ money(' .. worth .. ") }}</b></div>")
		end
		h("</div>")
	end
	if parts.tools then
		h('<div class="dw-ui dw-tools" v-if="me.digger">')
		for i, tool in figures.tools do
			h(
				`  <div class="dw-slot" v-if="me.digger.owned >= {i}" :class="\{ 'dw-on': me.digger.tool == {i} }">{drawn(picture(tool.name))}<span>{safe(tool.name)}</span></div>`
			)
		end
		if how.charges then
			h(
				`  <div class="dw-slot" v-if="me.digger.charges > 0">{drawn(PICTURES.charge)}<b class="dw-count">`
					.. "{{ me.digger.charges }}</b><span>"
					.. key(digger.charge_action, "throw_charge")
					.. "</span></div>"
			)
		end
		if #figures.tools > 1 then
			h(`  <div class="dw-key" v-if="me.digger.owned > 1">{key(digger.next_action, "next_tool")}</div>`)
		end
		h("</div>")
	end
	if parts.depth then
		-- The square root of the depth, so the thin layers at the top show
		-- beside the thick ones below.
		local deepest = math.max(figures.deepest or 40, 1)
		local function down(depth: number): number
			return math.sqrt(math.clamp(depth / deepest, 0, 1))
		end
		h('<div class="dw-ui dw-depth" v-if="me.digger">')
		h('  <div class="dw-strip">')
		local bands = {}
		for _, band in figures.bands do
			if band.from < deepest then
				table.insert(bands, band)
			end
		end
		for i, band in bands do
			local from, to = down(band.from), if i < #bands then down(band.to or deepest) else 1
			h(
				`    <i{if i == #bands then ' class="dw-last"' else ""} style="top: {n(from * 100)}%; height: {n((to - from) * 100)}%; background: {figures.colours[band.ground] or "#777777"}"></i>`
			)
		end
		h(
			`    <div class="dw-mark" :style="\{ transform: 'translateY(' + sqrt(clamp(me.digger.depth / {n(deepest)}, 0, 1)) * {n(how.tall or 15)} + 'em)' }"><i></i><div><b>`
				.. "{{ fixed(max(me.digger.depth, 0), 1) }} m</b>"
		)
		-- The layer the player is down in, by name, under how deep they are.
		for i, band in bands do
			local rules = {}
			if i > 1 then
				table.insert(rules, `me.digger.depth >= {n(band.from)}`)
			end
			if i < #bands then
				table.insert(rules, `me.digger.depth < {n(band.to or deepest)}`)
			end
			h(
				`      <small{if #rules > 0 then ` v-if="{table.concat(rules, " && ")}"` else ""}>{safe(figures.label(band.ground))}</small>`
			)
		end
		h("    </div></div>")
		h("  </div>")
		h("</div>")
	end
	if parts.aim then
		h('<div class="dw-ui dw-aim" v-if="me.digger">')
		h(
			'  <svg viewBox="0 0 48 48" v-if="me.digger.digging && me.digger.aim == ' .. Core.AIMS.ok .. '"><circle cx="24" cy="24" r="20" fill="none" stroke="#00000080" stroke-width="5"/><circle class="dw-ring" cx="24" cy="24" r="20" fill="none" stroke-width="4" transform="rotate(-90 24 24)" :stroke-dasharray="me.digger.progress * 125.7 + \' 126\'"/></svg>'
		)
		local other = `me.digger.aim == {Core.AIMS.hard}`
		for _, row in figures.rules.rows do
			if row.tier > 0 and not row.never then
				local tool = digs_it(figures.tools, row.tier)
				other ..= ` && me.digger.on != {Core.number_of(row.name)}`
				local says = if tool
					then `{safe(figures.label(row.name))} needs a {safe(string.lower(tool.name))}`
					else `Nothing you can buy digs {safe(string.lower(figures.label(row.name)))}`
				h(
					`  <div class="dw-hint dw-warn" v-if="me.digger.aim == {Core.AIMS.hard} && me.digger.on == {Core.number_of(row.name)}">{says}</div>`
				)
			end
		end
		if figures.rules.rest.tier > 0 then
			local tool = digs_it(figures.tools, figures.rules.rest.tier)
			local says = if tool then `This needs a {safe(string.lower(tool.name))}` else "Nothing you can buy digs this"
			h(`  <div class="dw-hint dw-warn" v-if="{other}">{says}</div>`)
		end
		h(`  <div class="dw-hint dw-warn" v-if="me.digger.digging && me.digger.aim == {Core.AIMS.never}">Nothing digs this</div>`)
		h(
			`  <div class="dw-hint dw-warn" v-if="me.digger.aim == {Core.AIMS.full}">Bag full{if how.shops then ": sell what you carry" else ""}</div>`
		)
		h(`  <div class="dw-hint" v-if="me.digger.digging && me.digger.aim == {Core.AIMS.far}">Too far away</div>`)
		h("</div>")
	end
	if parts.detector and how.detects then
		local reach = how.reach or 24
		h('<div class="dw-ui dw-panel dw-ping" v-if="me.digger && me.digger.ping != 0">')
		h('  <div class="dw-bars">')
		for i, share in { 1, 0.75, 0.5, 0.3, 0.12 } do
			h(
				`    <i style="height: {20 * i}%" :class="\{ 'dw-lit': me.digger.ping_far <= {n(reach * share)} }"></i>`
			)
		end
		h("  </div>")
		for _, ground in Core.ores(figures.rules, digger.detects) do
			h(`  <span v-if="me.digger.ping == {Core.number_of(ground)}">{safe(figures.label(ground))}</span>`)
		end
		h("  <b>{{ fixed(me.digger.ping_far, 0) }} m</b>")
		h("</div>")
	end
	if parts.shop and how.shops then
		h('<div class="dw-ui dw-panel dw-shop" v-if="me.digger && me.digger.shop">')
		h(`  <h3>{safe(how.shop_name or "Stall")}</h3>`)
		if worth ~= "0" and not depot.sells_itself then
			local sell = action(depot.sell_action, "sell")
			h(
				`  <button class="dw-buy" v-if="{worth} >= 1" @click="press('{sell}')"><span>Sell everything<small>`
					.. "{{ number(round(me.dig_bag.used)) }} in the bag</small></span><b>{{ money("
					.. worth
					.. ") }}</b><i class=\"dw-key\">"
					.. key(sell, sell)
					.. "</i></button>"
			)
			h(`  <div class="dw-done" v-if="{worth} < 1">Nothing in your bag is worth a coin yet.</div>`)
		end
		local buy = action(depot.tool_action, "buy_tool")
		-- Someone with a tool or a bag of their own buys none of the game's.
		local tools = if (digger.own_tool or "") == "" then figures.tools else {}
		local bags = if ((how.bag or {}).room or 0) <= 0 then figures.bags else {}
		for i, tool in tools do
			if i > 1 then
				h(
					`  <button class="dw-buy" v-if="me.digger.owned == {i - 1}" :class="\{ 'dw-dear': {money} < {n(tool.price)} }" @click="press('{buy}')">{drawn(picture(tool.name))}<span>{safe(tool.name)}<small>{better(figures, i)}</small></span><b>`
						.. "{{ money("
						.. n(tool.price)
						.. ") }}</b><i class=\"dw-key\">"
						.. key(buy, buy)
						.. "</i></button>"
				)
			end
		end
		if #tools > 1 then
			h(`  <div class="dw-done" v-if="me.digger.owned >= {#figures.tools}">You have every tool.</div>`)
		end
		local pack = action(depot.bag_action, "buy_bag")
		for i, bag in bags do
			if i > 1 then
				h(
					`  <button class="dw-buy" v-if="me.dig_bag.level == {i - 1}" :class="\{ 'dw-dear': {money} < {n(bag.price)} }" @click="press('{pack}')"><span>{safe(bag.name)}<small>Holds {n(bag.room)}</small></span><b>`
						.. "{{ money("
						.. n(bag.price)
						.. ") }}</b><i class=\"dw-key\">"
						.. key(pack, pack)
						.. "</i></button>"
				)
			end
		end
		if how.charges and (depot.charge_price or 0) > 0 then
			local refill = action(depot.refill_action, "buy_charge")
			h(
				`  <button class="dw-buy" :class="\{ 'dw-dear': {money} < {n(depot.charge_price)} }" @click="press('{refill}')">{drawn(PICTURES.charge)}<span>A charge<small>`
					.. "You have {{ me.digger.charges }}</small></span><b>{{ money("
					.. n(depot.charge_price)
					.. ") }}</b><i class=\"dw-key\">"
					.. key(refill, refill)
					.. "</i></button>"
			)
		end
		h("</div>")
	end
	local shown = {}
	for _, part in Hud.PARTS do
		if parts[part] then
			table.insert(shown, part)
		end
	end
	return `{START} look={how.look or "plain"} shows={table.concat(shown, ",")} -->\n{styles(look, parts, {
		tall = how.tall or 15,
		centre = how.centre,
	})}\n{table.concat(html, "\n")}\n{STOP}`
end

--- Whether the HUD `source` has the block.
function Hud.has(source: string?): boolean
	return source ~= nil and string.find(source, START, 1, true) ~= nil and string.find(source, STOP, 1, true) ~= nil
end

--- The look, the parts (a set) and the look's own values of the block
--- `source` has, or nil.
function Hud.kept(source: string?)
	if not Hud.has(source) then
		return nil
	end
	local look, shows = string.match(source :: string, "<!%-%- diggable%-worlds:hud look=([%w_]+) shows=([%w,]*) %-%->")
	local parts = {}
	for part in string.gmatch(shows or table.concat(Hud.PARTS, ","), "[^,]+") do
		parts[part] = true
	end
	local own = {}
	local from = string.find(source :: string, START, 1, true) :: number
	local block = string.sub(source :: string, from, (string.find(source :: string, STOP, from, true)))
	for _, key in OWN do
		own[key] = string.match(block, `%-%-dw%-{key}:%s*([^;\n]+);`)
	end
	return { look = Hud.look(look) or "plain", parts = parts, own = own }
end

--- `source` with `block` in place of the one it has, or after everything
--- else, or nil and why when its marks are broken.
function Hud.put(source: string?, block: string): (string?, string?)
	if source == nil or Core.trim(source) == "" then
		return block .. "\n"
	end
	local first = string.find(source, START, 1, true)
	local from, to = string.find(source, STOP, 1, true)
	if not first and not from then
		return (string.gsub(source, "%s+$", "")) .. "\n\n" .. block .. "\n"
	end
	if
		not first
		or not from
		or from < first
		or string.find(source, START, first + #START, true)
		or string.find(source, STOP, to + 1, true)
	then
		return nil,
			"The HUD's diggable-worlds marks are broken or there twice. Leave one opening and one closing mark round the block, then try again."
	end
	return string.sub(source, 1, first - 1) .. block .. string.sub(source, to + 1)
end

return Hud
