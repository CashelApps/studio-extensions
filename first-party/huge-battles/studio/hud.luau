-- The battle's screens as HTML: the armies' strength, the clock, the map,
-- a card for each of the player's regiments, their orders and formations,
-- the news and the end. `Hud.block` writes them as one block for a game's
-- HUD. Its colours, corners and fonts are the --hb- variables at its top.
local Hud = {}

Hud.START = "<!-- huge-battles:battle -->"
Hud.STOP = "<!-- /huge-battles:battle -->"

-- Each look to start from.
Hud.LOOKS = {
	plain = {
		bg = "#0f141bd9", panel = "#1b232ee6", ink = "#eef2f6", dim = "#9fb0c0", accent = "#ffd479",
		edge = "#ffffff24", radius = "0.5em", line = "1px", font = "sans-serif", head = "sans-serif",
		shadow = "0 0.4em 1.4em #0007", land = "#46603d", caps = "uppercase",
	},
	pixel = {
		bg = "#1b1b2fff", panel = "#2a2a48ff", ink = "#f4f4e8", dim = "#b7b7d6", accent = "#ffd166",
		edge = "#f4f4e8", radius = "0", line = "3px", font = "monospace", head = "monospace",
		shadow = "0.3em 0.3em 0 #000", land = "#3a6b3a", caps = "uppercase",
	},
	storybook = {
		bg = "#f3e6c8f2", panel = "#fbf3dff5", ink = "#3a2817", dim = "#7d6446", accent = "#a5341f",
		edge = "#8a6a3f", radius = "0.35em", line = "2px", font = "serif", head = "serif",
		shadow = "0 0.4em 1.1em #2a1a0a66", land = "#d8c698", caps = "none",
	},
	sci_fi = {
		bg = "#06141fd9", panel = "#0b2232e0", ink = "#d7f9ff", dim = "#7fb6c4", accent = "#38f2ff",
		edge = "#38f2ff66", radius = "0.12em", line = "1px", font = "sans-serif", head = "sans-serif",
		shadow = "0 0 1.2em #38f2ff33", land = "#0a2a38", caps = "uppercase",
	},
	cartoon = {
		bg = "#fffdf5ff", panel = "#ffffffff", ink = "#1d1d1d", dim = "#6a6a6a", accent = "#ff5d8f",
		edge = "#1d1d1d", radius = "1em", line = "3px", font = "sans-serif", head = "sans-serif",
		shadow = "0 0.35em 0 #1d1d1d", land = "#a5d684", caps = "none",
	},
}
Hud.LOOK_ORDER = { "plain", "pixel", "storybook", "sci_fi", "cartoon" }

-- The armies' colours, 1 to 4.
Hud.ARMIES = { "#4a90e2", "#d9483b", "#e0a526", "#4fa65a" }
Hud.ARMY_NAMES = { "Blue army", "Red army", "Gold army", "Green army" }

-- What each kind of soldier's card shows, drawn in a 24 by 24 box.
local SWORD = "M22.4 1.6 22 5.6 12.2 15.4 14.4 17.6 12.8 19.2 9.8 16.2 6.4 19.6 6.8 21 4.4 23.4 .6 19.6 3 17.2 4.4 17.6 7.8 14.2 4.8 11.2 6.4 9.6 8.6 11.8 18.4 2Z"
local ICONS = {
	militia = "M6 2H7.8V8H11.1V2H12.9V8H16.2V2H18V9.8H13V22H11V9.8H6Z",
	swordsmen = SWORD,
	spearmen = "M22.6 1.4 21 9.8 18.9 7.7 4 22.6 1.4 20 16.3 5.1 14.2 3Z",
	pikemen = "M4.8 .8 7.2 7.6H5.9V23.2H3.7V7.6H2.4ZM12 .8 14.4 7.6H13.1V23.2H10.9V7.6H9.6ZM19.2 .8 21.6 7.6H20.3V23.2H18.1V7.6H16.8Z",
	heavy_infantry = "M12 1.6 20.5 4.6V11C20.5 16.6 17 20.6 12 22.6 7 20.6 3.5 16.6 3.5 11V4.6ZM11 5.2V9.6H7V11.6H11V19H13V11.6H17V9.6H13V5.2Z",
	archers = "M5.2 .8C12.4 3.4 16.9 6.8 17.9 10.8H18.8V8.4L23.6 12 18.8 15.6V13.2H17.9C16.9 17.2 12.4 20.6 5.2 23.2L4.4 21.6 6 20.4V13.2H.6V10.8H6V3.6L4.4 2.4ZM7.8 4.4V10.8H15.4C14.4 8.4 11.8 6.2 7.8 4.4ZM7.8 13.2V19.6C11.8 17.8 14.4 15.6 15.4 13.2Z",
	crossbowmen = "M12 1.4 14.6 5.4H13V7.2C16.8 7.4 20 9 22 11.6L20.6 12.9C18.7 10.6 16 9.3 13 9.1V22.6H11V9.1C8 9.3 5.3 10.6 3.4 12.9L2 11.6C4 9 7.2 7.4 11 7.2V5.4H9.4Z",
	skirmishers = "M21.6 1.8 20.8 7 19.3 5.6 13.2 11.7 19.8 18.3 18.4 19.7 11.8 13.1 4 21 2.6 19.6 10.4 11.7 4.4 5.7 3 7.1 2.2 1.8 7.5 2.6 5.9 4.2 11.8 10.3 17.9 4.2 16.4 2.6Z",
	light_cavalry = "M10.2 1.6 12 4.4C17.6 5.2 20.6 10 20.6 22H8.4C8.4 18.4 10.6 16.6 10.8 13.8 9 15 7 15 5.8 16.2L3 14.4 3.2 11.4 8 5.8Z",
	heavy_cavalry = "M10.2 1.6 12 4.4C17.6 5.2 20.6 10 20.6 22H8.4C8.4 18.4 10.6 16.6 10.8 13.8 9 15 7 15 5.8 16.2L3 14.4 3.2 11.4 8 5.8ZM12.4 6.4 11.4 8.6C14.6 10 15.8 13.6 15.4 20H17.6C18 13 16.4 8 12.4 6.4Z",
	gunners = "M22.4 3.6 23.2 5 10.6 13.2 10.2 15.4 7.4 16.6 3.6 21.6 .8 19.4 5 13.2 8 12.6 9.6 10.6 11 11.2ZM13.6 5.4 15.4 4.2 16.4 5.8 14.6 7Z",
	riflemen = "M11 1H13V4.1A8 8 0 0 1 19.9 11H23V13H19.9A8 8 0 0 1 13 19.9V23H11V19.9A8 8 0 0 1 4.1 13H1V11H4.1A8 8 0 0 1 11 4.1ZM11 6.1A6 6 0 0 0 6.1 11H9V13H6.1A6 6 0 0 0 11 17.9V15H13V17.9A6 6 0 0 0 17.9 13H15V11H17.9A6 6 0 0 0 13 6.1V9H11Z",
	artillery = "M21.4 4.4 23 8.8 14.7 12A5.4 5.4 0 1 1 5.6 12.6L2.6 13.8 1 9.4ZM10 12.4A3.4 3.4 0 1 0 10 19.2 3.4 3.4 0 1 0 10 12.4Z",
	beasts = "M4 2C8.4 7 9 14 5.4 22 5.6 14.6 5 8 4 2ZM10.4 2C15 7 15.6 14 12 22 12.2 14.6 11.6 8 10.4 2ZM17 2C21.4 7 22 14 18.4 22 18.6 14.6 18 8 17 2Z",
	giants = "M15 1.6C19 .8 23 4.6 22.4 8.6 21.8 12.6 17.4 14.4 13.8 13L5.2 22.2 1.8 18.8 11 10.2C9.6 6.6 11 2.4 15 1.6Z",
	horde = "M12 1.6C6.2 1.6 2.6 5.6 2.6 10.6 2.6 13.8 4.2 16 7 17.2V21.6H9.4V19.4H10.8V21.6H13.2V19.4H14.6V21.6H17V17.2C19.8 16 21.4 13.8 21.4 10.6 21.4 5.6 17.8 1.6 12 1.6ZM8 8.4A2.4 2.4 0 1 1 8 13.2 2.4 2.4 0 1 1 8 8.4ZM16 8.4A2.4 2.4 0 1 1 16 13.2 2.4 2.4 0 1 1 16 8.4ZM12 13.2 13.2 16H10.8Z",
}
-- One of the game's own kinds.
local OWN_ICON = "M12 1.8 15 8.4 22.2 9.2 16.8 14 18.4 21.2 12 17.4 5.6 21.2 7.2 14 1.8 9.2 9 8.4Z"

-- A formation as its soldiers seen from above, the front at the top.
local function dots(places): string
	local out = {}
	for _, p in places do
		out[#out + 1] = string.format("M%.4g %.4gh2v2h-2Z", p[1] - 1, p[2] - 1)
	end
	return table.concat(out)
end

local function block_of(files: number, ranks: number, gap: number, down: number?)
	local places = {}
	local rows = down or gap
	for rank = 0, ranks - 1 do
		for file = 0, files - 1 do
			places[#places + 1] = { 12 + (file - (files - 1) / 2) * gap, 12 + (rank - (ranks - 1) / 2) * rows }
		end
	end
	return places
end

local function hollow()
	local places = {}
	for _, p in block_of(5, 5, 3.6) do
		if math.abs(p[1] - 12) > 7 or math.abs(p[2] - 12) > 7 then
			places[#places + 1] = p
		end
	end
	return places
end

local function wedge()
	local places = {}
	for rank = 0, 3 do
		for file = 0, rank * 2 do
			places[#places + 1] = { 12 + (file - rank) * 3, 6 + rank * 4 }
		end
	end
	return places
end

local function ring()
	local places = {}
	for i = 0, 9 do
		local turn = i / 10 * math.pi * 2
		places[#places + 1] = { 12 + math.sin(turn) * 8, 12 - math.cos(turn) * 8 }
	end
	places[#places + 1] = { 12, 12 }
	return places
end

local FORMS = {
	line = dots(block_of(7, 2, 3.2, 4)),
	deep = dots(block_of(4, 5, 3.6)),
	column = dots(block_of(2, 6, 3.8, 3.6)),
	square = dots(hollow()),
	wedge = dots(wedge()),
	loose = dots({ { 4, 7 }, { 9.5, 5 }, { 15, 7.5 }, { 20, 5.5 }, { 6, 13 }, { 12.5, 12 }, { 18.5, 13.5 }, { 3.5, 19 }, { 9.5, 18 }, { 15.5, 19 }, { 21, 18.5 } }),
	shield_wall = "M2 6H22V8.4H2Z" .. dots(block_of(8, 2, 2.6, 4.4)) ,
	ring = dots(ring()),
}
local OWN_FORM = "M12 3 21 12 12 21 3 12ZM12 7 7 12 12 17 17 12Z"

-- A name as its players read it: "heavy_infantry" is "Heavy infantry".
function Hud.words(name: string): string
	local words = (string.gsub(name, "_", " "))
	return string.upper(string.sub(words, 1, 1)) .. string.sub(words, 2)
end

local function text(words: string): string
	words = string.gsub(words, "&", "&amp;")
	words = string.gsub(words, "<", "&lt;")
	words = string.gsub(words, ">", "&gt;")
	return (string.gsub(words, "[{}]", ""))
end

-- A list of words inside a joining word's quotes, where only what would end
-- the quote or the joining word has to go.
local LOOKALIKE = { ["'"] = "’", ['"'] = "”", ["<"] = "‹", [">"] = "›" }

local function list(words: { string }): string
	local out = {}
	for i, word in words do
		out[i] = "'" .. string.gsub(string.gsub(word, "['\"<>]", LOOKALIKE), "[\\{}%c]", "") .. "'"
	end
	return "[" .. table.concat(out, ",") .. "]"
end

local function svg(path: string, class: string?): string
	return `<svg class="{class or "hb-i"}" viewBox="0 0 24 24"><path fill-rule="evenodd" d="{path}"/></svg>`
end

local HOLD = "M12 1.6 20.5 4.6V11C20.5 16.6 17 20.6 12 22.6 7 20.6 3.5 16.6 3.5 11V4.6Z"
local WITHDRAW = "M5 2H7V4C11 2 14 6 20 4V13C14 15 11 11 7 13V22H5Z"
local PAUSE = "M6 4H10V20H6ZM14 4H18V20H14Z"

local CSS = [==[
.hb-ui { --hb-bg: @bg@; --hb-panel: @panel@; --hb-ink: @ink@; --hb-dim: @dim@; --hb-accent: @accent@; --hb-edge: @edge@;
  --hb-radius: @radius@; --hb-line: @line@; --hb-font: @font@; --hb-head: @head@; --hb-shadow: @shadow@; --hb-caps: @caps@; --hb-land: @land@;
  --hb-1: @army1@; --hb-2: @army2@; --hb-3: @army3@; --hb-4: @army4@; --hb-good: #59c36a; --hb-warn: #f0b429; --hb-bad: #e5484d;
  position: absolute; color: var(--hb-ink); font-family: var(--hb-font); font-size: clamp(11px, 1.5vh, 24px); line-height: 1.2; }
.hb-box { background: var(--hb-bg); border: var(--hb-line) solid var(--hb-edge); border-radius: var(--hb-radius); box-shadow: var(--hb-shadow); }
.hb-ui button { font-family: var(--hb-font); color: var(--hb-ink); font-size: 1em; line-height: 1.15; }
.hb-i { width: 1.5em; height: 1.5em; fill: currentColor; display: block; }
.hb-a1 { --hb-army: var(--hb-1); } .hb-a2 { --hb-army: var(--hb-2); } .hb-a3 { --hb-army: var(--hb-3); } .hb-a4 { --hb-army: var(--hb-4); }

.hb-top { left: 50%; top: 2.5vh; width: 46em; margin-left: -23em; display: flex; flex-direction: column; align-items: center; }
.hb-head { width: 100%; display: flex; align-items: stretch; }
.hb-army { flex: 1; min-width: 0; display: flex; align-items: center; gap: 0.8em; padding: 0.5em 1em; }
.hb-army.hb-far { flex-direction: row-reverse; text-align: right; }
.hb-flag { width: 1.5em; height: 2.3em; flex: none; background: var(--hb-army); clip-path: polygon(0 0, 100% 0, 100% 100%, 50% 74%, 0 100%); }
.hb-who { font-size: 0.86em; color: var(--hb-dim); text-transform: var(--hb-caps); letter-spacing: 0.06em; white-space: nowrap; }
.hb-left { font-family: var(--hb-head); font-size: 1.75em; font-weight: bold; }
.hb-lost { font-size: 0.86em; color: var(--hb-dim); margin-left: auto; }
.hb-far .hb-lost { margin-left: 0; margin-right: auto; }
.hb-clock { flex: none; width: 8em; display: flex; flex-direction: column; align-items: center; justify-content: center; background: var(--hb-panel); }
.hb-time { font-family: var(--hb-head); font-size: 1.6em; font-weight: bold; }
.hb-phase { font-size: 0.78em; color: var(--hb-accent); text-transform: var(--hb-caps); letter-spacing: 0.08em; }
.hb-balance { width: 100%; height: 0.55em; display: flex; gap: 0.18em; overflow: hidden; }
.hb-balance i { flex: 1 1 0; background: var(--hb-army); transition: flex-grow 0.6s; }
.hb-pace { margin-top: 0.5em; display: flex; overflow: hidden; }
.hb-pace button { min-width: 2.9em; height: 2.1em; padding: 0 0.6em; display: flex; align-items: center; justify-content: center; background: transparent; border: 0; border-radius: 0; font-weight: bold; }
.hb-pace button:hover { background: var(--hb-panel); }
.hb-pace .hb-on { background: var(--hb-accent); color: var(--hb-bg); }
.hb-pace .hb-i { width: 1em; height: 1em; }

.hb-level { margin-top: 0.5em; padding: 0.35em 1em; font-size: 0.86em; color: var(--hb-dim); white-space: nowrap; }
.hb-level b { margin-left: 0.7em; color: var(--hb-ink); }

.hb-news { margin-top: 0.6em; width: 40em; display: flex; flex-direction: column; align-items: center; gap: 0.35em; }
.hb-news div { padding: 0.4em 1.1em; border-left: 0.35em solid var(--hb-army); animation: hb-in 0.35s ease-out; font-weight: bold; }
.hb-news .hb-old { opacity: 0.6; font-size: 0.88em; font-weight: normal; }
@keyframes hb-in { from { opacity: 0; transform: translateY(-0.8em); } to { opacity: 1; transform: none; } }

.hb-map { left: 1.6vw; bottom: 2.6vh; width: 15.5em; height: 15.5em; overflow: hidden; }
.hb-field { position: absolute; left: 0.5em; top: 0.5em; right: 0.5em; bottom: 0.5em; border-radius: calc(var(--hb-radius) * 0.6);
  background: linear-gradient(#ffffff10 1px, transparent 1px) 0 0 / 100% 25%, linear-gradient(90deg, #ffffff10 1px, transparent 1px) 0 0 / 25% 100%, var(--hb-land); }
.hb-dot { position: absolute; width: 1.15em; height: 0.8em; margin: -0.4em 0 0 -0.575em; padding: 0; border: 0; border-radius: 0; background: var(--hb-army);
  clip-path: polygon(0 30%, 50% 0, 100% 30%, 100% 100%, 0 100%); }
.hb-dot.hb-picked { background: linear-gradient(var(--hb-army), var(--hb-army)) 50% 70% / 62% 50% no-repeat, #ffffff; }
.hb-dot.hb-run { opacity: 0.45; }

.hb-cards { left: 50%; bottom: 2.6vh; width: calc(96vw - 34em); margin-left: calc(17em - 48vw); display: flex; flex-wrap: wrap-reverse; justify-content: center; gap: 0.45em; }
.hb-card { position: relative; width: 7.6em; height: 7.5em; padding: 0.45em 0.55em; display: flex; flex-direction: column; text-align: left;
  background: var(--hb-bg); border: var(--hb-line) solid var(--hb-edge); border-top: 0.32em solid var(--hb-army); border-radius: var(--hb-radius); box-shadow: var(--hb-shadow); transition: transform 0.15s; }
.hb-card:hover { background: var(--hb-panel); }
.hb-card.hb-picked { transform: translateY(-0.6em); border-color: var(--hb-accent); background: var(--hb-panel); }
.hb-row { display: flex; align-items: center; justify-content: space-between; }
.hb-card .hb-i { width: 2.3em; height: 2.3em; fill: var(--hb-army); }
.hb-count { font-family: var(--hb-head); font-size: 1.65em; font-weight: bold; }
.hb-kind { font-size: 0.84em; margin-top: 0.25em; white-space: nowrap; overflow: hidden; }
.hb-bar { height: 0.38em; margin-top: 0.32em; background: #8888; border-radius: 0.2em; overflow: hidden; }
.hb-bar i { display: block; height: 100%; background: var(--hb-army); transition: width 0.3s; }
.hb-bar .hb-fine { background: var(--hb-good); } .hb-bar .hb-low { background: var(--hb-warn); } .hb-bar .hb-dire { background: var(--hb-bad); }
.hb-does { margin-top: auto; font-size: 0.8em; color: var(--hb-dim); }
.hb-card .hb-does .hb-i { width: 1.7em; height: 1.7em; fill: var(--hb-dim); }
.hb-card.hb-shaky { animation: hb-shaky 0.9s infinite alternate; }
.hb-card.hb-shaky .hb-does { color: var(--hb-bad); font-weight: bold; }
@keyframes hb-shaky { from { border-color: var(--hb-edge); } to { border-color: var(--hb-bad); } }
.hb-card.hb-run { opacity: 0.72; border-top-color: #ffffff; }
.hb-card.hb-gone { opacity: 0.38; }
.hb-star { position: absolute; right: 0.35em; top: -1.15em; color: var(--hb-accent); }
.hb-card .hb-star .hb-i { width: 1.5em; height: 1.5em; fill: var(--hb-accent); }

.hb-orders { right: 1.6vw; bottom: 2.6vh; width: 15.5em; padding: 0.6em; }
.hb-said { display: flex; justify-content: space-between; font-size: 0.86em; color: var(--hb-dim); text-transform: var(--hb-caps); letter-spacing: 0.05em; padding: 0 0.15em 0.5em; }
.hb-grid { display: grid; grid-template-columns: repeat(12, 1fr); gap: 0.35em; }
.hb-grid button { padding: 0.4em 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 0.25em;
  background: var(--hb-panel); border: var(--hb-line) solid var(--hb-edge); border-radius: calc(var(--hb-radius) * 0.7); font-size: 0.86em; }
.hb-grid button:hover, .hb-grid button:focus { border-color: var(--hb-accent); color: var(--hb-accent); }
.hb-order { grid-column: span 4; height: 4.1em; font-weight: bold; }
.hb-form { grid-column: span 3; height: 3.3em; }
.hb-form .hb-i { width: 2em; height: 2em; }
.hb-pick { grid-column: span 4; height: 2.2em; color: var(--hb-dim); }
.hb-none .hb-order, .hb-none .hb-form { opacity: 0.38; }

.hb-pin { left: var(--c-at-x); top: var(--c-at-y); width: 3em; margin: -3.7em 0 0 -1.5em; padding: 0.3em 0.3em 0.75em; border: 0; border-radius: 0;
  background: var(--hb-army); display: flex; flex-direction: column; align-items: center; clip-path: polygon(0 0, 100% 0, 100% 84%, 50% 100%, 0 84%); }
.hb-pin[unseen] { display: none; }
.hb-pin .hb-i { width: 2em; height: 2em; fill: #ffffff; }
.hb-pin .hb-bar { width: 100%; background: #0008; margin-top: 0.2em; border-radius: 0; }
.hb-pin .hb-bar i { background: #ffffff; }
.hb-pin.hb-picked { width: 3.5em; margin: -4em 0 0 -1.75em; }
.hb-pin.hb-run { background: #f2f2f2; } .hb-pin.hb-run .hb-i { fill: var(--hb-army); }

.hb-begin { left: 50%; bottom: 17em; width: 26em; margin-left: -13em; display: flex; flex-direction: column; align-items: center; gap: 0.7em; text-align: center; }
.hb-begin button { white-space: nowrap; padding: 0.65em 2em; font-family: var(--hb-head); font-size: 1.6em; font-weight: bold; background: var(--hb-accent); color: var(--hb-bg);
  border: var(--hb-line) solid var(--hb-edge); border-radius: var(--hb-radius); box-shadow: var(--hb-shadow); }
.hb-begin button:hover { transform: scale(1.04); }
.hb-begin div { padding: 0.45em 1em; }

.hb-end { left: 50%; top: 50%; width: 34em; margin: -13em 0 0 -17em; padding: 1.6em 2em; text-align: center; animation: hb-in 0.6s ease-out; }
.hb-result { font-family: var(--hb-head); font-size: 3.4em; font-weight: bold; color: var(--hb-accent); letter-spacing: 0.03em; }
.hb-toll { width: 100%; margin-top: 1em; display: grid; grid-template-columns: 2fr 1fr 1fr 1fr; gap: 0.5em 1em; text-align: right; align-items: center; }
.hb-toll div:nth-child(4n + 1) { text-align: left; display: flex; align-items: center; gap: 0.6em; }
.hb-toll .hb-th { font-size: 0.82em; color: var(--hb-dim); text-transform: var(--hb-caps); }
.hb-toll .hb-flag { width: 0.9em; height: 1.4em; }
.hb-end button { margin-top: 1.3em; padding: 0.7em 1.8em; font-weight: bold; background: var(--hb-panel); border: var(--hb-line) solid var(--hb-edge); border-radius: var(--hb-radius); }
.hb-end button:hover { border-color: var(--hb-accent); color: var(--hb-accent); }
.hb-end .hb-next, .hb-end .hb-next:hover { background: var(--hb-accent); color: var(--hb-bg); }

.hb-small .hb-card { width: 5.6em; height: 4.2em; padding: 0.3em 0.4em; }
.hb-small .hb-card .hb-i { width: 1.8em; height: 1.8em; } .hb-small .hb-count { font-size: 1.3em; }
.hb-small .hb-kind, .hb-small .hb-does { display: none; } .hb-small .hb-bar { margin-top: 0.25em; }
@media (max-height: 520px) {
  .hb-ui { font-size: 9.5px; }
  .hb-map { width: 12em; height: 12em; } .hb-cards { width: calc(94vw - 30em); margin-left: calc(15em - 47vw); }
  .hb-card { width: 5.6em; height: 4.2em; padding: 0.3em 0.4em; } .hb-card .hb-i { width: 1.8em; height: 1.8em; } .hb-count { font-size: 1.3em; }
  .hb-kind, .hb-does { display: none; } .hb-bar { margin-top: 0.25em; } .hb-old { display: none; }
}
]==]

-- Words to look for in the templates below, each a joining word's sum over
-- one regiment `o`.
local READS = {
	MODE = "o.regiment.doing[0]",
	HEART = "o.regiment.heart[0]",
	KIND = "(o.regiment.block[1] % 128 - 1)",
	ARMY = "(floor(o.regiment.block[1] / 128) % 8)",
	GENERAL = "floor(o.regiment.block[1] / 8192) % 2",
	VOLLEYS = "(o.regiment.block[0] % 1024)",
	FORM = "(floor(o.regiment.block[0] / 1073741824) % 64 - 1)",
	-- Picked by whoever is looking at the screen, not by another player.
	PICKED = "o.regiment.score[1] > 0 && o.regiment.score[1] == me.seat",
	-- How far it faces to the right of up the map, -1 to 1: a turn within
	-- four degrees, with no arc tangent to ask for.
	LEAN = "(o.regiment.heading[0] / max(0.01, abs(o.regiment.heading[0]) + abs(o.regiment.heading[1])))",
}

local function fill(source: string, with: { [string]: string }): string
	return (string.gsub(source, "@(%w+)@", function(word)
		return with[word] or READS[word] or ("@" .. word .. "@")
	end))
end

-- A joining word holds 2,048 bytes, so the pictures of the kinds or the
-- formations go in parts of six and all of the game's own share one.
local PART = 6
local function pictures(names: { string }, drawn: { [string]: string }, own: string, at: string): string
	local out = { '<svg class="hb-i" viewBox="0 0 24 24">' }
	local ready = 0
	for i, name in names do
		if drawn[name] and i == ready + 1 then
			ready = i
		end
	end
	for first = 1, ready, PART do
		local last = math.min(ready, first + PART - 1)
		local paths = {}
		for i = first, last do
			paths[#paths + 1] = drawn[names[i]]
		end
		out[#out + 1] = `<path fill-rule="evenodd" v-if="{at} >= {first - 1} && {at} < {last}" :d="{list(paths)}[{at} - {first - 1}]"/>`
	end
	out[#out + 1] = `<path fill-rule="evenodd" v-if="{at} >= {ready}" d="{own}"/></svg>`
	return fill(table.concat(out), {})
end

-- The names of the kinds, as many as a joining word holds.
local function names_of(names: { string }): string
	local kept, size = {}, 0
	for i, name in names do
		size += #name + 3
		if size > 1500 then
			break
		end
		kept[i] = name
	end
	return list(kept)
end

export type Army = { army: number, side: number, name: string }

-- What a level's part of the block reads from its own row of a list.
local function row_of(said, names: { string }, won: { string }): string
	local out = {
		`scene:'{said.scene}'`, `battle:'{said.battle}'`, `commander:'{said.commander or ""}'`, `title:{string.sub(list({ said.title or "" }), 2, -2)}`,
		`names:{list(names)}`,
	}
	if not said.commander then
		out[#out + 1] = `won:{list(won)}`
	end
	if said.map then
		out[#out + 1] = string.format("x:%.6g,z:%.6g,wide:%.6g", said.map.x, said.map.z, math.max(1, said.map.half * 2))
	end
	return "{" .. table.concat(out, ",") .. "}"
end

-- One battle's part of the block. `rows` is whether it stands for several
-- levels, each a row called `level`. Answers it, and its own row.
local function part_of(said, rows: boolean): (string, string)
	local out = {}
	local function add(source: string, with: { [string]: string }?)
		out[#out + 1] = fill(source, with or {})
	end
	local names, shoots = {}, {}
	for i, name in said.kinds do
		names[i] = Hud.words(name)
		shoots[i] = if said.shoots[i] then "1" else "0"
	end
	local form_names, form_icons = {}, {}
	for i, name in said.formations do
		form_names[i] = Hud.words(name)
		form_icons[i] = FORMS[name] or OWN_FORM
	end
	local army_names, mine = { "", "", "", "" }, said.armies[1]
	for _, army in said.armies do
		army_names[army.army] = army.name
		if army.army == said.army then
			mine = army
		end
	end
	-- Who won, when nobody leads: every army of a side.
	local won = { "", "", "", "" }
	for _, army in said.armies do
		won[army.side] = if won[army.side] == "" then army.name else `{won[army.side]}, {army.name}`
	end
	local function called(army: Army): string
		return if rows then `\{\{ level.names[{army.army - 1}] }}` else text(army.name)
	end
	local with = {
		B = if rows then "objects[level.battle].battle" else `objects['{said.battle}'].battle`,
		C = if not said.commander then "" elseif rows then "objects[level.commander].commander" else `objects['{said.commander}'].commander`,
		MINE = tostring(said.army),
		NAMES = names_of(names),
		ICONS = pictures(said.kinds, ICONS, OWN_ICON, "@KIND@"),
		SHOOTS = "[" .. table.concat(shoots, ",") .. "]",
		FORMICONS = pictures(said.formations, FORMS, OWN_FORM, "@FORM@"),
		ARMYNAMES = if rows then "level.names" else list(army_names),
		SIDE = tostring(mine and mine.side or said.army),
	}

	if said.pins then
		add([==[
<button class="hb-ui hb-pin" v-for="(o, id) in objects" v-if="o.regiment && @KIND@ >= 0 && @MODE@ < 8" :key="id" :c-at="id" c-at-height="@TALL@" :class="['hb-a' + @ARMY@, { 'hb-picked': @PICKED@, 'hb-run': @MODE@ == 6 }]" @click="action('battle', 'pick', id)">
  @ICONS@
  <span class="hb-bar"><i :style="{ width: percent(o.regiment.men[0] / o.regiment.men[1]) }"></i></span>
</button>]==], { TALL = tostring(said.pin_height), ICONS = with.ICONS })
	end

	-- The armies, the clock and the pace.
	add('<div class="hb-ui hb-top">\n  <div class="hb-box hb-head">')
	local function army_part(army: Army, far: boolean)
		add([==[
    <div class="hb-army @CLASS@"><span class="hb-flag"></span><div><div class="hb-who">@NAME@</div><div class="hb-left">{{ number(@B@.army_@N@[0]) }}</div></div><div class="hb-lost">{{ number(@B@.toll_@N@[0]) }} lost</div></div>]==], {
			CLASS = "hb-a" .. army.army .. (if far then " hb-far" else ""),
			NAME = called(army),
			N = tostring(army.army),
			B = with.B,
		})
	end
	local half = math.ceil(#said.armies / 2)
	for i = 1, half do
		army_part(said.armies[i], false)
	end
	add([==[
    <div class="hb-clock"><div class="hb-phase">{{ @B@.phase == 0 ? 'Forming up' : @B@.phase == 2 ? 'Over' : @B@.pace == 0 ? 'Paused' : 'Battle' }}</div><div class="hb-time">{{ time(@B@.time) }}</div></div>]==], with)
	for i = half + 1, #said.armies do
		army_part(said.armies[i], true)
	end
	add('  </div>\n  <div class="hb-balance">')
	for _, army in said.armies do
		add(`    <i class="hb-a{army.army}" :style="\{ 'flex-grow': {with.B}.army_{army.army}[0] + 1 }"></i>`)
	end
	add("  </div>")
	if said.stages and said.commander then
		add([==[
  <div class="hb-box hb-level" v-if="@C@.level[1] > 1">Level {{ @C@.level[0] }} of {{ @C@.level[1] }}@TITLE@</div>]==], {
			C = with.C,
			TITLE = if rows then "<b>{{ level.title }}</b>" elseif said.title then `<b>{text(said.title)}</b>` else "",
		})
	end
	if said.pace then
		add([==[
  <div class="hb-box hb-pace" v-if="@B@.phase == 1">
    <button :class="{ 'hb-on': @B@.pace == 0 }" @click="action('battle', 'pause')">@PAUSE@</button>
    <button :class="{ 'hb-on': @B@.pace == 100 }" @click="action('battle', 'pace', 100)">1x</button>
    <button :class="{ 'hb-on': @B@.pace == 200 }" @click="action('battle', 'pace', 200)">2x</button>
    <button :class="{ 'hb-on': @B@.pace == 400 }" @click="action('battle', 'pace', 400)">4x</button>
  </div>]==], { B = with.B, PAUSE = svg(PAUSE) })
	end

	-- The news, a line for six seconds after it happens.
	add([==[
  <div class="hb-news" v-if="@B@.phase == 1">
    <div class="hb-box" v-for="(n, i) in [@B@.news, @B@.news_before]" v-if="n[0] > 0 && @B@.time - n[1] < 6" :key="n[0] + ':' + n[1]" :class="['hb-a' + floor(n[0] / 2048), i > 0 ? 'hb-old' : '']">{{ @ARMYNAMES@[floor(n[0] / 2048) - 1] }}: {{ n[0] % 16 == 5 ? 'the general' : lower(@NAMES@[floor(n[0] / 16) % 128 - 1] || 'soldiers') }} {{ ['have rallied', 'have arrived', 'are destroyed', 'have broken', 'has fallen'][n[0] % 16 - 1] }}</div>
  </div>
</div>]==], with)

	if said.map then
		add([==[
<div class="hb-ui hb-box hb-map"><div class="hb-field">
  <button class="hb-dot" v-for="(o, id) in objects" v-if="o.regiment && @KIND@ >= 0 && @MODE@ < 8" :key="id" :class="['hb-a' + @ARMY@, { 'hb-picked': @PICKED@, 'hb-run': @MODE@ == 6 }]" :style="{ left: percent(clamp((o.regiment.place[0] - @X@) / @WIDE@ + 0.5, 0, 1), 2), top: percent(clamp((o.regiment.place[1] - @Z@) / @WIDE@ + 0.5, 0, 1), 2), transform: 'rotate(' + round(90 * (o.regiment.heading[1] <= 0 ? @LEAN@ : 2 - @LEAN@)) + 'deg)' }" @click="action('battle', 'go', id)"></button>
</div></div>]==], {
			X = if rows then "level.x" else string.format("(%.6g)", said.map.x),
			Z = if rows then "level.z" else string.format("(%.6g)", said.map.z),
			WIDE = if rows then "level.wide" else string.format("%.6g", math.max(1, said.map.half * 2)),
		})
	end

	if said.commander then
		-- A card for each of the player's regiments.
		add([==[
<div class="hb-ui hb-cards hb-a@MINE@@SMALL@">
  <button class="hb-card" v-for="(o, id) in objects" v-if="o.regiment && @ARMY@ == @MINE@" :key="id" :class="{ 'hb-picked': @PICKED@, 'hb-shaky': @HEART@ < 25 && @MODE@ < 6, 'hb-run': @MODE@ == 6, 'hb-gone': @MODE@ == 8 }" @click="action('battle', 'pick', id)">
    <span class="hb-star" v-if="@GENERAL@ == 1">@STAR@</span>
    <span class="hb-row">@ICONS@<span class="hb-count">{{ @MODE@ == 8 ? 0 : ceil(o.regiment.men[0]) }}</span></span>
    <span class="hb-kind">{{ @NAMES@[@KIND@] || 'Soldiers' }}</span>
    <span class="hb-bar"><i :style="{ width: percent(o.regiment.men[0] / o.regiment.men[1]) }"></i></span>
    <span class="hb-bar"><i :class="@HEART@ < 25 ? 'hb-dire' : @HEART@ < 45 ? 'hb-low' : 'hb-fine'" :style="{ width: @HEART@ + '%' }"></i></span>
    <span class="hb-row hb-does"><span>{{ @HEART@ < 25 && @MODE@ < 6 ? 'Wavering' : @SHOOTS@[@KIND@] && @MODE@ == 5 ? @VOLLEYS@ + ' volleys' : ['Ready', 'Marching', 'Charging', 'Fighting', 'Shooting', 'Running', 'Rallying', 'Lost'][@MODE@ - 1] }}</span>@FORMICONS@</span>
  </button>
</div>]==], {
			MINE = with.MINE,
			SMALL = if said.small then " hb-small" else "",
			ICONS = with.ICONS,
			NAMES = with.NAMES,
			SHOOTS = with.SHOOTS,
			FORMICONS = with.FORMICONS,
			STAR = svg(OWN_ICON),
		})

		-- Orders and formations for the ones picked.
		add([==[
<div class="hb-ui hb-box hb-orders" :class="{ 'hb-none': @C@.picked == 0 }">
  <div class="hb-said"><span>{{ @C@.picked == 0 ? 'Pick a regiment' : @C@.picked == 1 ? '1 regiment' : @C@.picked + ' regiments' }}</span></div>
  <div class="hb-grid">
    <button class="hb-order" @click="action('battle', 'order', 'hold')">@HOLD@Hold</button>
    <button class="hb-order" @click="action('battle', 'order', 'charge')">@CHARGE@Charge</button>
    <button class="hb-order" @click="action('battle', 'order', 'withdraw')">@WITHDRAW@Withdraw</button>]==], {
			C = with.C,
			HOLD = svg(HOLD),
			CHARGE = svg(SWORD),
			WITHDRAW = svg(WITHDRAW),
		})
		for i, name in said.formations do
			add(`    <button class="hb-form" title="{form_names[i]}" aria-label="{form_names[i]}" @click="action('battle', 'form', '{name}')">{svg(form_icons[i])}</button>`)
		end
		add([==[
    <button class="hb-pick" @click="action('battle', 'all')">All</button>
    <button class="hb-pick" @click="action('battle', 'like')">Same kind</button>
    <button class="hb-pick" @click="action('battle', 'none')">None</button>
  </div>
</div>]==])
	end

	if said.begin then
		add([==[
<div class="hb-ui hb-begin" v-if="@B@.phase == 0">
  <button @click="action('battle', 'begin')">Begin battle</button>
</div>]==], with)
	end

	-- The end: who won and what it cost. With nobody to lead there is no
	-- victory or defeat, only a winner.
	with.RESULT = if said.commander
		then `{with.B}.winner == 0 ? 'Stalemate' : {with.B}.winner == {with.SIDE} ? 'Victory' : 'Defeat'`
		else `{with.B}.winner == 0 ? 'Stalemate' : {if rows then "level.won" else list(won)}[{with.B}.winner - 1] + ' won'`
	add([==[
<div class="hb-ui hb-box hb-end" v-if="@B@.phase == 2">
  <div class="hb-result">{{ @RESULT@ }}</div>
  <div class="hb-phase">after {{ time(@B@.time) }}</div>
  <div class="hb-toll"><div class="hb-th">Army</div><div class="hb-th">Fielded</div><div class="hb-th">Lost</div><div class="hb-th">Felled</div>]==], { B = with.B, RESULT = with.RESULT })
	for _, army in said.armies do
		add([==[
    <div class="hb-a@N@"><span class="hb-flag"></span>@NAME@</div><div>{{ number(@B@.army_@N@[1]) }}</div><div>{{ number(@B@.toll_@N@[0]) }}</div><div>{{ number(@B@.toll_@N@[1]) }}</div>]==], { N = tostring(army.army), NAME = called(army), B = with.B })
	end
	add("  </div>")
	if said.stages and said.commander then
		-- A game of levels goes on to the next once this one is won, and tries
		-- it again until then.
		add([==[
  <div class="hb-phase" v-if="@C@.level[1] > 1 && @B@.winner == @SIDE@ && @C@.level[0] == @C@.level[1]">You have won every level</div>
  <button class="hb-next" v-if="@C@.level[0] < @C@.level[1] && @B@.winner == @SIDE@" @click="action('battle', 'next')">Next level</button>
  <button class="hb-next" v-if="@C@.level[1] > 1 && @B@.winner != @SIDE@" @click="action('battle', 'again')">Try again</button>
  <button v-if="@C@.level[0] == @C@.level[1] && (@C@.level[1] == 0 || @B@.winner == @SIDE@)" @click="restart()">{{ @C@.level[1] > 1 ? 'Play from the start' : 'Fight again' }}</button>
</div>]==], with)
	else
		add('  <button @click="restart()">Fight again</button>\n</div>')
	end
	return table.concat(out, "\n"), row_of(said, army_names, won)
end

-- The most of a joining word the list of levels takes; one holds 2,048.
local ROWS = 1900

-- The block of HTML. `look` is one of LOOKS, and `levels` the game's battles,
-- one to a scene. Each holds the ids of its scene, its battle's and its
-- commander's objects, what it is called, the player's army, every army with
-- its name and side, the book's kinds and formations in order with which
-- kinds shoot, the map's middle and half-width, which parts to show,
-- whether the cards are small ones and `stages`, whether the game has other
-- scenes to go on to. Levels that look alike share one part, which shows the
-- one in play.
function Hud.block(look, levels): string
	local out = { Hud.START, "<style>" }
	local colours = table.clone(look)
	for i, colour in Hud.ARMIES do
		colours["army" .. i] = colour
	end
	out[#out + 1] = fill(CSS, colours)
	out[#out + 1] = "</style>"
	if #levels == 1 then
		out[#out + 1] = part_of(levels[1], false)
	else
		local groups, by = {}, {}
		for _, said in levels do
			local part, row = part_of(said, true)
			local group = by[part]
			if not group or group.size + #row > ROWS then
				group = { part = part, rows = {}, size = 0 }
				by[part] = group
				groups[#groups + 1] = group
			end
			group.size += #row + 1
			group.rows[#group.rows + 1] = row
		end
		for _, group in groups do
			out[#out + 1] = `<template v-for="level in [{table.concat(group.rows, ",")}]" v-if="level.scene == game.scene" :key="level.scene">`
			out[#out + 1] = group.part
			out[#out + 1] = "</template>"
		end
	end
	out[#out + 1] = Hud.STOP
	return table.concat(out, "\n")
end

return Hud
