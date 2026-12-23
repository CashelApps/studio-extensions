-- Puts the boat's gauges and the race's readout on the game's HUD as one
-- marked block, in a look to start from. Its colours, corners and font are
-- CSS variables at the top of the block, so the game's theme or the
-- assistant restyles it; pressing again replaces the block and leaves the
-- rest of the HUD as it is.

local kit = require("./shared")
local yard = require("./yard")
local harbour = require("./harbour")

local START = "<!-- boats-and-sea:gauges -->"
local STOP = "<!-- /boats-and-sea:gauges -->"

-- Each look: the panels' colour and edge, the dial's face, its ink, the
-- bright parts, what warns, the corners, the font that suits it (the
-- game's own shows when it hasn't that one) and the shadow.
local LOOKS = {
	brass = {
		bg = "#101a26e0", face = "#0c1520", ink = "#f3e9d2", accent = "#e0b050", edge = "#b98a3a", warn = "#ff7a4a",
		radius = "12px", line = "2px", font = "Cinzel", kind = "serif", shadow = "0 6px 20px #0007",
	},
	glass = {
		bg = "#0b1720b8", face = "#0b1720d0", ink = "#eaf6ff", accent = "#5fd0ff", edge = "#ffffff2e", warn = "#ff6b5e",
		radius = "16px", line = "1px", font = "Barlow", kind = "sans-serif", shadow = "0 6px 20px #0006",
	},
	chart = {
		bg = "#f4ead2f0", face = "#fbf4e2", ink = "#2d3a45", accent = "#a5402d", edge = "#8c7650", warn = "#b3261e",
		radius = "6px", line = "2px", font = "Alegreya", kind = "serif", shadow = "0 5px 14px #3b2a1a55",
	},
	pixel = {
		bg = "#16213e", face = "#0f1730", ink = "#f4f4e8", accent = "#ffd166", edge = "#f4f4e8", warn = "#ff5d5d",
		radius = "0px", line = "4px", font = "Pixelify Sans", kind = "monospace", shadow = "4px 4px 0 #000000",
	},
	cartoon = {
		bg = "#fffdf5", face = "#d9f4ff", ink = "#1d2a38", accent = "#d9480f", edge = "#1d2a38", warn = "#e5304b",
		radius = "20px", line = "4px", font = "Fredoka", kind = "sans-serif", shadow = "0 5px 0 #1d2a38",
	},
}

-- The ring of the compass: a tick every 15 degrees, long ones at 45.
local function ticks(): string
	local out = {}
	for i = 0, 23 do
		local a = math.rad(i * 15)
		local from = if i % 3 == 0 then 80 else 85
		table.insert(out, string.format("M%.1f %.1fL%.1f %.1f", 100 + math.sin(a) * from, 100 - math.cos(a) * from, 100 + math.sin(a) * 90, 100 - math.cos(a) * 90))
	end
	return table.concat(out)
end

-- A slice of the dial, `half` degrees each side of straight up.
local function slice(half: number, r: number): string
	local a = math.rad(half)
	return string.format("M100 100L%.1f %.1fA%d %d 0 0 1 %.1f %.1fZ", 100 - math.sin(a) * r, 100 - math.cos(a) * r, r, r, 100 + math.sin(a) * r, 100 - math.cos(a) * r)
end

-- Every size below is in "u", the gauges' own unit: a hundredth of the
-- screen's height, and never so small that the words can't be read in a
-- little window. Changing --bs-unit makes all the gauges bigger or smaller.
-- The smallest words are 2.42 of them, which reads on a TV across a room.
local function sized(line: string): string
	return (string.gsub(line, "(%d*%.?%d+)u(%f[%W])", "calc(%1 * var(--bs-unit))%2"))
end

local function styles(look, side: string, dial: boolean, race: boolean): { string }
	local css = {
		"<style>",
		"  .bs-ui {",
		`    --bs-bg: {look.bg}; --bs-face: {look.face}; --bs-ink: {look.ink}; --bs-accent: {look.accent};`,
		`    --bs-edge: {look.edge}; --bs-warn: {look.warn}; --bs-radius: {look.radius}; --bs-line: {look.line};`,
		`    --bs-font: '{look.font}', {look.kind}; --bs-shadow: {look.shadow};`,
		"    --bs-unit: max(1vh, 5px);",
		"    position: absolute; color: var(--bs-ink); font-family: var(--bs-font);",
		"  }",
		"  .bs-panel { background: var(--bs-bg); border: var(--bs-line) solid var(--bs-edge);",
		"    border-radius: var(--bs-radius); box-shadow: var(--bs-shadow); }",
	}
	local function c(line: string)
		table.insert(css, sized(line))
	end
	if dial then
		c(`  .bs-helm \{ {side}: 5vw; bottom: 5u; display: flex; flex-direction: {if side == "left" then "row-reverse" else "row"};`)
		c("    align-items: flex-end; gap: 1.4u; }")
		c("  .bs-dial { position: relative; width: 27u; height: 27u; box-sizing: border-box; background: var(--bs-face);")
		c("    border: 0.6u solid var(--bs-edge); border-radius: 50%; box-shadow: var(--bs-shadow); }")
		c("  .bs-dial svg { width: 100%; height: 100%; }")
		c("  .bs-card, .bs-point { position: absolute; left: 0; top: 0; width: 100%; height: 100%; }")
		c("  .bs-point { padding-top: 3.6u; text-align: center; font-size: 2.42u; line-height: 1; font-weight: bold; box-sizing: border-box; }")
		c("  .bs-read { display: flex; flex-direction: column; gap: 0.9u; width: 23u; padding: 1.5u 1.8u; }")
		c("  .bs-speed { display: flex; align-items: baseline; gap: 0.8u; font-size: 5.2u; line-height: 1; font-weight: bold; }")
		c("  .bs-speed small { font-size: 2.42u; font-weight: normal; opacity: 0.8; }")
		c("  .bs-row { display: flex; align-items: center; justify-content: space-between; gap: 1u; font-size: 2.42u; line-height: 1.15; }")
		c("  .bs-row b { font-size: 2.6u; }")
		c("  .bs-bar { width: 10u; height: 1.3u; background: var(--bs-face); border-radius: min(1u, var(--bs-radius)); overflow: hidden; }")
		c("  .bs-fill { height: 100%; background: var(--bs-accent); }")
		c("  .bs-low .bs-fill, .bs-wet .bs-fill { background: var(--bs-warn); }")
		c("  .bs-say { left: 0; right: 0; bottom: 36u; display: flex; justify-content: center; }")
		c("  .bs-alert { padding: 1.1u 2.2u; font-size: 2.6u; border-color: var(--bs-warn); }")
		c("  .bs-alert b { color: var(--bs-warn); }")
	end
	if race then
		c("  .bs-race { left: 0; right: 0; top: 4u; display: flex; justify-content: center; }")
		c("  .bs-board { display: flex; align-items: center; gap: 2.4u; padding: 1u 2.4u; }")
		c("  .bs-place { font-size: 4.4u; line-height: 1; font-weight: bold; color: var(--bs-accent); }")
		c("  .bs-place small { font-size: 2.42u; color: var(--bs-ink); font-weight: normal; }")
		c("  .bs-next { display: flex; flex-direction: column; align-items: center; font-size: 2.42u; width: 10u; }")
		c("  .bs-next svg { width: 4.4u; height: 4.4u; }")
		c("  .bs-laps { display: flex; flex-direction: column; font-size: 2.42u; width: 16u; }")
		c("  .bs-laps b { font-size: 3u; line-height: 1.15; }")
		c("  .bs-start { left: 0; right: 0; top: 17u; display: flex; justify-content: center; }")
		c("  .bs-count { padding: 1.2u 3u; font-size: 2.6u; }")
		c("  .bs-count b { font-size: 5u; color: var(--bs-accent); }")
	end
	c("</style>")
	return css
end

local AFLOAT = "me.boats_crew.boat > 0"

local function dials(html: { string }, work: string, enter: string)
	local function h(line: string)
		table.insert(html, line)
	end
	h(`<div class="bs-ui bs-helm" v-if="{AFLOAT}">`)
	h('  <div class="bs-panel bs-read">')
	h('    <div class="bs-speed">{{ fixed(me.boats_crew.knots, 1) }}<small>knots</small></div>')
	h('    <div class="bs-row"><span>Heading</span><b>{{ pad(round(me.boats_crew.heading) % 360, 3) }}°</b></div>')
	h('    <div class="bs-row"><span>Wind</span><b>{{ round(me.boats_crew.wind) }} kn</b></div>')
	h('    <div class="bs-row"><span>Lean</span><b>{{ round(abs(me.boats_crew.heel)) }}°</b></div>')
	h('    <div class="bs-row" v-if="me.boats_crew.sail >= 0"><span>Sail</span><div class="bs-bar"><div class="bs-fill" :style="{ width: me.boats_crew.sail * 100 + \'%\' }"></div></div></div>')
	h('    <div class="bs-row" v-if="me.boats_crew.sail > 0" :class="{ \'bs-low\': me.boats_crew.trim < 0.6 }"><span>Trim</span><div class="bs-bar"><div class="bs-fill" :style="{ width: me.boats_crew.trim * 100 + \'%\' }"></div></div></div>')
	h('    <div class="bs-row bs-wet" v-if="me.boats_crew.water > 0.01"><span>Water</span><div class="bs-bar"><div class="bs-fill" :style="{ width: me.boats_crew.water * 100 + \'%\' }"></div></div></div>')
	h("  </div>")
	h('  <div class="bs-dial"><svg viewBox="0 0 200 200">')
	h(`    <g v-if="me.boats_crew.sail >= 0" :transform="'rotate(' + me.boats_crew.angle + ' 100 100)'"><path d="{slice(30, 78)}" fill="var(--bs-warn)" fill-opacity="0.22"></path></g>`)
	h("    <g :transform=\"'rotate(' + (0 - me.boats_crew.heading) + ' 100 100)'\">")
	h(`      <path d="{ticks()}" stroke="var(--bs-ink)" stroke-width="2" stroke-opacity="0.7" fill="none"></path>`)
	h("    </g>")
	h('    <path d="M100 50C115 69 118 97 113 142L87 142C82 97 85 69 100 50Z" fill="var(--bs-ink)" fill-opacity="0.16" stroke="var(--bs-ink)" stroke-width="2.5"></path>')
	h("    <g v-if=\"me.boats_crew.sail > 0\" :transform=\"'rotate(' + (0 - me.boats_crew.boom) + ' 100 84)'\"><path d=\"M100 84L100 136\" stroke=\"var(--bs-accent)\" stroke-width=\"5\" stroke-linecap=\"round\" fill=\"none\"></path></g>")
	h("    <g :transform=\"'rotate(' + me.boats_crew.angle + ' 100 100)'\"><path d=\"M100 26L89 1L100 7L111 1Z\" fill=\"var(--bs-accent)\" stroke=\"var(--bs-face)\" stroke-width=\"2\"></path></g>")
	h("  </svg>")
	-- The compass's letters, turning with its ring. They're boxes of their own
	-- because a game's screen draws no words inside an <svg>.
	h("    <div class=\"bs-card\" :style=\"{ transform: 'rotate(' + (0 - me.boats_crew.heading) + 'deg)' }\">")
	for i, letter in { "N", "E", "S", "W" } do
		h(`      <div class="bs-point" style="transform: rotate({(i - 1) * 90}deg){if i == 1 then "; color: var(--bs-accent)" else ""}">{letter}</div>`)
	end
	h("    </div>")
	h("  </div>")
	h("</div>")
	-- What she needs doing, the worst first.
	h(`<div class="bs-ui bs-say" v-if="{AFLOAT} && (me.boats_crew.hull > 0 || (me.boats_crew.sail > 0.3 && me.boats_crew.knots < 2 && abs(me.boats_crew.angle) < 25))">`)
	h('  <div class="bs-panel bs-alert" v-if="me.boats_crew.hull == 5"><b>She has gone over!</b> Swim clear</div>')
	h('  <div class="bs-panel bs-alert" v-else-if="me.boats_crew.hull == 4"><b>She is going down!</b> Swim clear</div>')
	h(`  <div class="bs-panel bs-alert" v-else-if="me.boats_crew.hull > 0"><b>\{\{ me.boats_crew.hull == 1 ? 'Holed!' : me.boats_crew.hull == 2 ? 'Flooding!' : 'Sinking!' }}</b> <span v-if="me.boats_crew.sinks >= 0">\{\{ time(me.boats_crew.sinks) }} left. </span>\{\{ me.boats_crew.working ? 'Mending and bailing...' : me.boats_crew.helm ? 'Leave the helm ({enter}), then hold {work} to mend her' : 'Hold {work} to mend and bail' }}</div>`)
	h('  <div class="bs-panel bs-alert" v-else><b>Head to wind.</b> Steer away from the red to fill the sails</div>')
	h("</div>")
end

local function board(html: { string })
	local function h(line: string)
		table.insert(html, line)
	end
	h('<div class="bs-ui bs-race" v-if="me.boats_race.racing">')
	h('  <div class="bs-panel bs-board">')
	h("    <div class=\"bs-place\">{{ me.boats_race.place }}{{ me.boats_race.place == 1 ? 'st' : me.boats_race.place == 2 ? 'nd' : me.boats_race.place == 3 ? 'rd' : 'th' }}<small> of {{ me.boats_race.boats }}</small></div>")
	h('    <div class="bs-next" v-if="!me.boats_race.finished">')
	h("      <svg viewBox=\"0 0 40 40\"><g :transform=\"'rotate(' + me.boats_race.bearing + ' 20 20)'\"><path d=\"M20 3L33 35L20 27L7 35Z\" fill=\"var(--bs-accent)\"></path></g></svg>")
	h("      <span>{{ distance(me.boats_race.metres) }}</span>")
	h("    </div>")
	h("    <div class=\"bs-laps\"><span>{{ me.boats_race.finished ? 'Finished' : me.boats_race.laps > 0 ? 'Lap ' + me.boats_race.lap + ' of ' + me.boats_race.laps : 'Lap ' + me.boats_race.lap }}</span><b>{{ time(me.boats_race.clock) }}</b></div>")
	h("  </div>")
	h("</div>")
	h('<div class="bs-ui bs-start" v-if="me.boats_race.waits || me.boats_race.starts_in > 0">')
	h('  <div class="bs-panel bs-count" v-if="me.boats_race.waits">The race starts when you take a helm</div>')
	h('  <div class="bs-panel bs-count" v-else>Race starts in <b>{{ ceil(me.boats_race.starts_in) }}</b></div>')
	h("</div>")
end

-- What to add when the game has no font at all: a screen draws no words
-- until it has one, and only the person or the assistant adds one.
local function fonts(look): (string, boolean)
	local ok, read = pcall(studio.read_game, { screens = "hud" })
	if ok and string.find(read.text or "", "no fonts yet", 1, true) then
		return ` The game has no font yet, so their words don't show: ask the assistant to add one. {look.font} suits this look.`, true
	end
	return "", false
end

local function yes(value: any): boolean
	return value == nil or value == true
end

function run(input)
	local args = input.arguments
	local name = args.gauges_look or "brass"
	local look = LOOKS[name]
	if not look then
		error("The gauges' looks are brass, glass, chart, pixel and cartoon.", 0)
	end
	local dial, race = yes(args.gauges_helm), yes(args.gauges_race)
	local away = args.take_away == true
	if not away and not dial and not race then
		error("Pick the helm's gauges, the race board or both.", 0)
	end

	local path = "screens/hud.html"
	local hud = if kit.exists(path) then kit.file(path) else nil
	local before, after, ours = hud or "", "", nil
	local first, first_end = string.find(before, START, 1, true)
	local last, last_end = string.find(before, STOP, 1, true)
	if first or last then
		if not first or not last or last < first or string.find(before, START, first_end + 1, true) or string.find(before, STOP, last_end + 1, true) then
			error("The HUD's boats-and-sea markers are broken or there are two pairs. Leave one opening and one closing marker, then press again.", 0)
		end
		before, after, ours = string.sub(before, 1, first - 1), string.sub(before, last_end + 1), true
	end
	if away then
		if not ours then
			return { says = "The HUD has none of the Dockyard's gauges to take away." }
		end
		local rest = string.gsub(before .. after, "%s+$", "") .. "\n"
		studio.apply_game_edits({ edits = { { edit = "replace_screen", screen = "hud", source = rest } }, reason = "Take the boat gauges away" })
		return { says = "The gauges are off the HUD." }
	end

	harbour.parts(false)
	local w = yard.writer()
	local keys = harbour.controls(w, false)
	harbour.crew(w, race)
	local html = styles(look, if args.gauges_side == "left" then "left" else "right", dial, race)
	if dial then
		dials(html, keys.boat_work, keys.enter)
	end
	if race then
		board(html)
	end
	local block = START .. "\n" .. table.concat(html, "\n") .. "\n" .. STOP
	local source = if ours then before .. block .. after elseif string.match(before, "%S") then string.gsub(before, "%s+$", "") .. "\n\n" .. block .. "\n" else block .. "\n"
	if source == hud and #w.edits == 0 then
		local missing, none = fonts(look)
		return { says = "The HUD already shows these gauges in this look." .. missing, no_font = none }
	end
	if source ~= hud then
		table.insert(w.edits, { edit = "replace_screen", screen = "hud", source = source })
	end
	studio.apply_game_edits({ edits = w.edits, reason = "Add the boat gauges" })
	local what = if dial and race then "the helm's gauges and the race board" elseif dial then "the helm's gauges" else "the race board"
	local missing, none = fonts(look)
	return {
		says = `The HUD has {what} in the {name} look. They show aboard a boat{if race then " and in a race" else ""}, and the --bs- variables at the top of the block restyle them.{missing}`,
		no_font = none,
	}
end
