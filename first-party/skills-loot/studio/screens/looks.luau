-- The five looks the plugin's screens come in. Each is a table of the
-- `--rpg-` values `css.luau` draws with, some rules of its own, and what it
-- puts round a window and an orb. A game changes any value in its own style
-- sheet, or gives `add_screens` its own colours, corners and fonts, so a
-- look is a start and never the only ones there are.
local util = require("../util")
local SHARED = require("./css")

local Looks = {}

-- The values a look sets, in the order they are written.
local ORDER = {
	"font", "title_font", "title_space", "title_case", "title_weight", "bold",
	"ink", "dim", "title", "head", "accent", "accent_ink", "good", "bad", "hot", "hot_ink",
	"scrim", "panel", "edge", "edge_wide", "shadow", "round", "round_small", "round_slot", "round_node", "round_crest", "round_bar",
	"card", "card_edge", "key", "key_edge", "key_shadow", "focus", "focus_soft",
	"slot", "slot_edge", "slot_over", "slot_shadow", "tag", "track", "wire",
	"hud_ink", "hud_slot", "hud_edge", "hud_shadow", "toast", "xp", "rose", "rose_glow",
}

Looks.LIST = {
	{
		id = "dark_fantasy",
		name = "Dark fantasy",
		about = "Black iron and old gold, serif titles, and two glass orbs for health and mana.",
		gauges = "orbs",
		font = '"Spectral", serif',
		title_font = '"Cinzel", serif',
		title_space = "0.08em",
		title_case = "uppercase",
		title_weight = "700",
		bold = "700",
		ink = "#eadfca",
		dim = "#b3a183",
		title = "#f2d698",
		head = "#d6a656",
		accent = "#d6a656",
		accent_ink = "#1b1209",
		good = "#94d67e",
		bad = "#f5917f",
		hot = "#a92c22",
		hot_ink = "#ffffff",
		scrim = "radial-gradient(ellipse at 50% 45%, rgba(10, 7, 5, 0.62), rgba(4, 3, 2, 0.9))",
		panel = "radial-gradient(ellipse 90% 60% at 50% 0, rgba(120, 82, 40, 0.24), transparent), linear-gradient(#1c1612, #100c0a)",
		edge = "#7d6038",
		edge_wide = "0.09em",
		shadow = "0 0 0 0.09em #0a0705, 0 1em 3em rgba(0, 0, 0, 0.75), inset 0 0 0 0.3em #0d0a08, inset 0 0 0 0.38em rgba(190, 146, 80, 0.45)",
		round = "0.25em",
		round_small = "0.2em",
		round_slot = "0.2em",
		round_node = "50%",
		round_crest = "50%",
		round_bar = "0.2em",
		card = "linear-gradient(rgba(0, 0, 0, 0.36), rgba(0, 0, 0, 0.22))",
		card_edge = "rgba(190, 146, 80, 0.26)",
		key = "linear-gradient(#3a2d20, #231b14)",
		key_edge = "#7d6038",
		key_shadow = "inset 0 0.09em 0 rgba(255, 226, 170, 0.18), 0 0.12em 0.2em rgba(0, 0, 0, 0.5)",
		focus = "#ffdf9a",
		focus_soft = "rgba(255, 205, 110, 0.55)",
		slot = "radial-gradient(circle at 50% 30%, #2a221b, #120e0b)",
		slot_edge = "#4d3d28",
		slot_over = "rgba(214, 166, 86, 0.2)",
		slot_shadow = "inset 0 0.12em 0.35em rgba(0, 0, 0, 0.8)",
		tag = "rgba(16, 12, 9, 0.9)",
		track = "#0c0907",
		wire = "#4d3d28",
		hud_ink = "#f4ead6",
		hud_slot = "linear-gradient(rgba(38, 30, 23, 0.94), rgba(16, 12, 9, 0.94))",
		hud_edge = "#8b6b3d",
		hud_shadow = "0 0 0 0.09em rgba(8, 5, 3, 0.9), 0 0.2em 0.6em rgba(0, 0, 0, 0.6)",
		toast = "linear-gradient(90deg, rgba(18, 13, 10, 0.95), rgba(18, 13, 10, 0.82))",
		xp = "linear-gradient(90deg, #8a5a1c, #f0c56a)",
		rose = "#ffdf9a",
		rose_glow = "rgba(255, 160, 40, 0.7)",
		css = [==[
.rpg-title { background: linear-gradient(#fff0c8, #d6a656 62%, #9a6f33); background-clip: text; color: transparent; }
.rpg-corner { position: absolute; width: 3.4em; height: 3.4em; color: #c9994f; }
.rpg-corner path { fill: none; stroke: currentColor; stroke-width: 2.4; }
.rpg-corner .full { fill: currentColor; stroke: none; }
.rpg-corner.c1 { left: -0.3em; top: -0.3em; }
.rpg-corner.c2 { right: -0.3em; top: -0.3em; transform: scale(-1, 1); }
.rpg-corner.c3 { right: -0.3em; bottom: -0.3em; transform: scale(-1, -1); }
.rpg-corner.c4 { left: -0.3em; bottom: -0.3em; transform: scale(1, -1); }
.rpg-line { background: linear-gradient(90deg, transparent, #a27c43 18%, #a27c43 82%, transparent); }
]==],
		frame = [==[<svg class="rpg-corner c1" viewBox="0 0 64 64"><path d="M4 60V16L16 4H60M12 48V22L22 12H48"/><path d="M12 22C20 22 22 20 22 12M22 22C30 22 34 26 34 34 27 34 22 30 22 22z"/><path class="full" d="M4 4 11 7 14 14 7 11z"/></svg><svg class="rpg-corner c2" viewBox="0 0 64 64"><path d="M4 60V16L16 4H60M12 48V22L22 12H48"/><path d="M12 22C20 22 22 20 22 12M22 22C30 22 34 26 34 34 27 34 22 30 22 22z"/><path class="full" d="M4 4 11 7 14 14 7 11z"/></svg><svg class="rpg-corner c3" viewBox="0 0 64 64"><path d="M4 60V16L16 4H60M12 48V22L22 12H48"/><path d="M12 22C20 22 22 20 22 12M22 22C30 22 34 26 34 34 27 34 22 30 22 22z"/><path class="full" d="M4 4 11 7 14 14 7 11z"/></svg><svg class="rpg-corner c4" viewBox="0 0 64 64"><path d="M4 60V16L16 4H60M12 48V22L22 12H48"/><path d="M12 22C20 22 22 20 22 12M22 22C30 22 34 26 34 34 27 34 22 30 22 22z"/><path class="full" d="M4 4 11 7 14 14 7 11z"/></svg>]==],
		rim = [==[<svg class="rpg-rim" viewBox="0 0 100 100"><defs><linearGradient id="rpg-gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f3d596"/><stop offset="0.5" stop-color="#a87a3c"/><stop offset="1" stop-color="#5d4322"/></linearGradient></defs><circle cx="50" cy="50" r="44.5" fill="none" stroke="#120c07" stroke-width="10"/><circle cx="50" cy="50" r="45" fill="none" stroke="url(#rpg-gold)" stroke-width="6"/><circle cx="50" cy="50" r="40.5" fill="none" stroke="#2a1c0e" stroke-width="1.6"/><path d="M50 0 56 6 50 13 44 6zM50 87 56 94 50 100 44 94zM0 50 6 44 13 50 6 56zM87 50 94 44 100 50 94 56z" fill="url(#rpg-gold)" stroke="#120c07" stroke-width="1.5"/></svg>]==],
	},
	{
		id = "sci_fi",
		name = "Sci-fi",
		about = "Dark glass with cyan light, bracketed corners, scan lines and segmented bars.",
		gauges = "bars",
		font = '"Exo 2", sans-serif',
		title_font = '"Chakra Petch", sans-serif',
		title_space = "0.14em",
		title_case = "uppercase",
		title_weight = "700",
		bold = "700",
		ink = "#d9f1fb",
		dim = "#8fb4c6",
		title = "#e9fbff",
		head = "#3fd2f5",
		accent = "#3fd2f5",
		accent_ink = "#04141c",
		good = "#5ff0a8",
		bad = "#ff8a8f",
		hot = "#ffb020",
		hot_ink = "#1c1000",
		scrim = "linear-gradient(rgba(2, 10, 17, 0.7), rgba(1, 6, 11, 0.88))",
		panel = "repeating-linear-gradient(0deg, rgba(90, 210, 245, 0.035) 0, rgba(90, 210, 245, 0.035) 0.08em, transparent 0.08em, transparent 0.24em), linear-gradient(160deg, rgba(9, 33, 47, 0.96), rgba(5, 16, 25, 0.97) 60%)",
		edge = "rgba(63, 210, 245, 0.42)",
		edge_wide = "0.08em",
		shadow = "0 0 2.4em rgba(20, 150, 190, 0.28), inset 0 0 3em rgba(40, 170, 210, 0.08)",
		round = "0",
		round_small = "0",
		round_slot = "0",
		round_node = "0.3em",
		round_crest = "0",
		round_bar = "0",
		card = "rgba(63, 210, 245, 0.055)",
		card_edge = "rgba(63, 210, 245, 0.2)",
		key = "rgba(63, 210, 245, 0.12)",
		key_edge = "rgba(63, 210, 245, 0.5)",
		key_shadow = "none",
		focus = "#c8f6ff",
		focus_soft = "rgba(63, 210, 245, 0.6)",
		slot = "linear-gradient(135deg, rgba(63, 210, 245, 0.13), rgba(4, 18, 27, 0.75) 55%)",
		slot_edge = "rgba(63, 210, 245, 0.32)",
		slot_over = "rgba(63, 210, 245, 0.24)",
		slot_shadow = "none",
		tag = "rgba(4, 17, 26, 0.9)",
		track = "rgba(3, 14, 22, 0.88)",
		wire = "rgba(63, 210, 245, 0.28)",
		hud_ink = "#e4f8ff",
		hud_slot = "linear-gradient(135deg, rgba(14, 56, 74, 0.88), rgba(4, 17, 26, 0.88) 60%)",
		hud_edge = "rgba(100, 220, 250, 0.7)",
		hud_shadow = "0 0 0.8em rgba(20, 160, 205, 0.35)",
		toast = "linear-gradient(90deg, rgba(5, 22, 33, 0.94), rgba(5, 22, 33, 0.8))",
		xp = "linear-gradient(90deg, #1b86b8, #6be6ff)",
		rose = "#c8f6ff",
		rose_glow = "rgba(40, 190, 240, 0.85)",
		css = [==[
.rpg-corner { position: absolute; width: 1.7em; height: 1.7em; border: 0 solid var(--rpg-accent); }
.rpg-corner.c1 { left: -0.16em; top: -0.16em; border-left-width: 0.2em; border-top-width: 0.2em; }
.rpg-corner.c2 { right: -0.16em; top: -0.16em; border-right-width: 0.2em; border-top-width: 0.2em; }
.rpg-corner.c3 { right: -0.16em; bottom: -0.16em; border-right-width: 0.2em; border-bottom-width: 0.2em; }
.rpg-corner.c4 { left: -0.16em; bottom: -0.16em; border-left-width: 0.2em; border-bottom-width: 0.2em; }
.rpg-slot::before, .rpg-spot::before { content: ""; position: absolute; right: -0.08em; top: -0.08em; width: 0.6em; height: 0.6em; background: linear-gradient(45deg, transparent 50%, var(--rpg-accent) 50%); }
.rpg-bar-fill::after { content: ""; position: absolute; inset: 0; background: repeating-linear-gradient(90deg, transparent 0, transparent 0.72em, rgba(2, 12, 19, 0.75) 0.72em, rgba(2, 12, 19, 0.75) 0.86em); }
.rpg-head::before { content: ""; flex: 0 0 auto; width: 0.5em; height: 0.9em; background: var(--rpg-accent); }
.rpg-head { justify-content: flex-start; }
.rpg-head span:first-of-type { flex: 1 1 0; }
.rpg-tip-line::before { transform: none; width: 0.6em; height: 0.12em; margin-top: 0.59em; }
]==],
		frame = [==[<div class="rpg-corner c1"></div><div class="rpg-corner c2"></div><div class="rpg-corner c3"></div><div class="rpg-corner c4"></div>]==],
		rim = [==[<svg class="rpg-rim" viewBox="0 0 100 100"><circle cx="50" cy="50" r="45" fill="none" stroke="#04111a" stroke-width="9"/><circle cx="50" cy="50" r="46" fill="none" stroke="#3fd2f5" stroke-width="3" stroke-dasharray="58 14.3"/><circle cx="50" cy="50" r="41" fill="none" stroke="#8fe9ff" stroke-width="1"/></svg>]==],
	},
	{
		id = "storybook",
		name = "Storybook",
		about = "Cream paper, thick ink outlines, round corners and big friendly buttons.",
		gauges = "bars",
		font = '"Nunito", sans-serif',
		title_font = '"Baloo 2", sans-serif',
		title_space = "0",
		title_case = "none",
		title_weight = "800",
		bold = "700",
		ink = "#4a2f20",
		dim = "#7a5a42",
		title = "#5a3320",
		head = "#b3521a",
		accent = "#ffb52e",
		accent_ink = "#4a2a10",
		good = "#2f7a2c",
		bad = "#b8322a",
		hot = "#e0453a",
		hot_ink = "#ffffff",
		scrim = "rgba(46, 26, 60, 0.55)",
		panel = "radial-gradient(circle at 12% 8%, #fffaf0, transparent 45%), linear-gradient(#fdf1d8, #f4dfb6)",
		edge = "#5a3520",
		edge_wide = "0.16em",
		shadow = "0 0.5em 0 #3b2114, 0 1.2em 2em rgba(30, 14, 40, 0.45)",
		round = "1.5em",
		round_small = "0.8em",
		round_slot = "0.8em",
		round_node = "50%",
		round_crest = "50%",
		round_bar = "1em",
		card = "rgba(255, 255, 255, 0.5)",
		card_edge = "rgba(122, 80, 46, 0.35)",
		key = "#fff6e2",
		key_edge = "#5a3520",
		key_shadow = "0 0.18em 0 #5a3520",
		focus = "#e8622c",
		focus_soft = "rgba(255, 150, 40, 0.75)",
		slot = "linear-gradient(#ecd3a4, #f7e4bf)",
		slot_edge = "#b18a5c",
		slot_over = "#fff3cf",
		slot_shadow = "inset 0 0.14em 0 rgba(120, 76, 36, 0.28)",
		tag = "#fff6e2",
		track = "#6b4630",
		wire = "#c9a676",
		hud_ink = "#4a2f20",
		hud_slot = "linear-gradient(#fff8e8, #f6e0b4)",
		hud_edge = "#5a3520",
		hud_shadow = "0 0.2em 0 #3b2114",
		toast = "#fff6e2",
		xp = "linear-gradient(#ffd45e, #f59a1c)",
		rose = "#fff3c4",
		rose_glow = "rgba(240, 90, 30, 0.95)",
		css = [==[
.rpg-title { font-size: 1.65em; }
.rpg-thing { background: radial-gradient(circle at 50% 110%, var(--r-a), transparent 90%); }
.rpg-tip-name { color: var(--rpg-title); }
.rpg-news b, .rpg-drop { color: var(--rpg-title); }
.rpg-bar-fill::after { content: ""; position: absolute; left: 0.5em; right: 0.5em; top: 0.18em; height: 0.24em; border-radius: 1em; background: rgba(255, 255, 255, 0.5); }
.rpg-xp { height: 0.75em; }
.rpg-node.can .rpg-ic { filter: grayscale(0.2); }
.rpg-win { animation: rpg-bounce 0.34s cubic-bezier(0.3, 1.6, 0.5, 1); }
@keyframes rpg-bounce { from { opacity: 0; transform: scale(0.9); } to { opacity: 1; transform: scale(1); } }
]==],
		frame = "",
		rim = [==[<svg class="rpg-rim" viewBox="0 0 100 100"><circle cx="50" cy="50" r="44" fill="none" stroke="#5a3520" stroke-width="11"/><circle cx="50" cy="50" r="44.5" fill="none" stroke="#fff6e2" stroke-width="5"/></svg>]==],
	},
	{
		id = "pixel",
		name = "Pixel",
		about = "Square corners, hard steps, flat colours and blocky drawings, for retro games.",
		pixels = true,
		gauges = "bars",
		font = '"Jersey 25", monospace',
		title_font = '"Press Start 2P", monospace',
		title_space = "0",
		title_case = "uppercase",
		title_weight = "700",
		bold = "400",
		ink = "#f4f1e4",
		dim = "#b9bbd6",
		title = "#ffe066",
		head = "#ffcf3f",
		accent = "#ffcf3f",
		accent_ink = "#20183a",
		good = "#7ee787",
		bad = "#ff9a8f",
		hot = "#d8333f",
		hot_ink = "#ffffff",
		scrim = "rgba(14, 10, 32, 0.72)",
		panel = "#2a2350",
		edge = "#f4f1e4",
		edge_wide = "0.15em",
		shadow = "0 0 0 0.15em #120d28, inset 0 0 0 0.15em #120d28",
		round = "0",
		round_small = "0",
		round_slot = "0",
		round_node = "0",
		round_crest = "0",
		round_bar = "0",
		card = "#211b42",
		card_edge = "#5b4f96",
		key = "#4a3f86",
		key_edge = "#120d28",
		key_shadow = "inset 0.15em 0.15em 0 #7a6cc4, inset -0.15em -0.15em 0 #2f2760",
		focus = "#ffffff",
		focus_soft = "#ffcf3f",
		slot = "#17122f",
		slot_edge = "#5b4f96",
		slot_over = "#3a3170",
		slot_shadow = "inset 0.15em 0.15em 0 #0c0820",
		tag = "#17122f",
		track = "#120d28",
		wire = "#5b4f96",
		hud_ink = "#f4f1e4",
		hud_slot = "#17122f",
		hud_edge = "#f4f1e4",
		hud_shadow = "0 0 0 0.15em #120d28",
		toast = "#2a2350",
		xp = "#ffcf3f",
		rose = "#ffe066",
		rose_glow = "transparent",
		css = [==[
.rpg-rose-word { text-shadow: 0.08em 0.08em 0 #120d28; }
.rpg-menu, .rpg-win { animation: none; }
.rpg-thing { background: var(--r-a); }
.rpg-pic { image-rendering: pixelated; }
.rpg-badge, .rpg-hint, .rpg-stat, .rpg-rank, .rpg-cap, .rpg-buff, .rpg-foe b, .rpg-drop, .rpg-opens { border-radius: 0; }
.rpg-thing .rpg-ic, .rpg-spot .rpg-ic, .rpg-node.has .rpg-ic, .rpg-figure .rpg-ic, .rpg-news .rpg-thing .rpg-ic { filter: none; }
.rpg-bar-fill { background: linear-gradient(var(--c) 50%, var(--c-deep) 50%); transition-timing-function: steps(4); }
.rpg-hit b { animation-timing-function: steps(6); }
.rpg-node.can { animation: rpg-blink 1s steps(2) 4; }
.rpg-call.new { animation: rpg-blink 1s steps(2) 4; }
.rpg-news { animation: none; }
.rpg-tip-line::before { transform: none; }
@keyframes rpg-blink { from { border-color: #ffcf3f; } to { border-color: #5b4f96; } }
]==],
		frame = "",
		rim = [==[<svg class="rpg-rim" viewBox="0 0 100 100"><circle cx="50" cy="50" r="44" fill="none" stroke="#120d28" stroke-width="11"/><circle cx="50" cy="50" r="44" fill="none" stroke="#f4f1e4" stroke-width="5"/></svg>]==],
	},
	{
		id = "clean",
		name = "Clean",
		about = "Flat dark glass with one bright colour and nothing extra, for modern games.",
		gauges = "bars",
		font = '"Manrope", sans-serif',
		title_font = '"Manrope", sans-serif',
		title_space = "0",
		title_case = "none",
		title_weight = "700",
		bold = "700",
		ink = "#eef1f6",
		dim = "#a3acbd",
		title = "#ffffff",
		head = "#6ea8ff",
		accent = "#6ea8ff",
		accent_ink = "#08152c",
		good = "#6fe0a0",
		bad = "#ff9b9b",
		hot = "#ff6b57",
		hot_ink = "#250600",
		scrim = "rgba(8, 11, 18, 0.6)",
		panel = "rgba(21, 26, 37, 0.97)",
		edge = "rgba(255, 255, 255, 0.1)",
		edge_wide = "0.07em",
		shadow = "0 1.2em 3.4em rgba(0, 0, 0, 0.5)",
		round = "0.9em",
		round_small = "0.55em",
		round_slot = "0.55em",
		round_node = "0.9em",
		round_crest = "0.7em",
		round_bar = "1em",
		card = "rgba(255, 255, 255, 0.04)",
		card_edge = "rgba(255, 255, 255, 0.06)",
		key = "rgba(255, 255, 255, 0.08)",
		key_edge = "rgba(255, 255, 255, 0.12)",
		key_shadow = "none",
		focus = "#a9ccff",
		focus_soft = "rgba(110, 168, 255, 0.6)",
		slot = "rgba(255, 255, 255, 0.055)",
		slot_edge = "rgba(255, 255, 255, 0.12)",
		slot_over = "rgba(110, 168, 255, 0.2)",
		slot_shadow = "none",
		tag = "rgba(15, 19, 28, 0.9)",
		track = "rgba(10, 13, 20, 0.85)",
		wire = "rgba(255, 255, 255, 0.18)",
		hud_ink = "#ffffff",
		hud_slot = "rgba(17, 21, 31, 0.86)",
		hud_edge = "rgba(255, 255, 255, 0.22)",
		hud_shadow = "0 0.25em 0.8em rgba(0, 0, 0, 0.35)",
		toast = "rgba(17, 21, 31, 0.92)",
		xp = "#6ea8ff",
		rose = "#ffffff",
		rose_glow = "rgba(70, 140, 255, 0.8)",
		css = "",
		frame = "",
		rim = [==[<svg class="rpg-rim" viewBox="0 0 100 100"><circle cx="50" cy="50" r="45" fill="none" stroke="#11151f" stroke-width="9"/><circle cx="50" cy="50" r="44" fill="none" stroke="#c9d3e6" stroke-width="2"/></svg>]==],
	},
}

Looks.IDS = {}
Looks.by = {}
for _, look in Looks.LIST do
	table.insert(Looks.IDS, look.id)
	Looks.by[look.id] = look
end

-- What a game may give of its own, and the values each one sets.
Looks.OWN = {
	accent = { "accent", "head", "xp" },
	accent_ink = { "accent_ink" },
	ink = { "ink", "hud_ink" },
	dim = { "dim" },
	title = { "title", "rose" },
	panel = { "panel", "toast" },
	card = { "card" },
	slot = { "slot", "hud_slot" },
	edge = { "edge", "hud_edge", "key_edge" },
	round = { "round", "round_small", "round_slot" },
	font = { "font" },
	title_font = { "title_font" },
}

-- The look that suits each starting book.
local SUITS = { fantasy = "dark_fantasy", sci_fi = "sci_fi", cosy = "storybook", empty = "clean" }

--- The look to draw: the one picked, the one the game's screens have
--- already, or the one that suits its starting book.
function Looks.suits(picked: string?, last: string?, book: string?): string
	return (if picked ~= "suits" then util.given(picked) else nil) or last or SUITS[book or "fantasy"]
end

-- A look with a game's own colours, corners and fonts put over it.
function Looks.made(id: string, own)
	local look = Looks.by[id]
	if not look then
		error(`There is no look called "{id}". The looks are {util.listed(Looks.IDS)}.`, 0)
	end
	local made = table.clone(look)
	for _, name in util.keys(own or {}) do
		local sets = Looks.OWN[name]
		if not sets then
			error(`"{name}" can't be set on a look. These can: {util.listed(util.keys(Looks.OWN))}.`, 0)
		end
		local value = own[name]
		if type(value) ~= "string" or value == "" or #value > 200 or string.find(value, "[{};<>]") then
			error(`"{name}" must be a CSS value, such as "#d6a656" or "0.4em".`, 0)
		end
		for _, key in sets do
			made[key] = value
		end
	end
	return made
end

-- The font families a look names, titles first, without the plain ones at
-- the end of each list that any game can draw.
function Looks.families(look): { string }
	local out = {}
	for _, key in { "title_font", "font" } do
		for name in string.gmatch(look[key], '"([^"]+)"') do
			if not table.find(out, name) then
				table.insert(out, name)
			end
		end
	end
	return out
end

-- The families of a look that no font among the game's `assets` is.
function Looks.missing(look, assets): { string }
	local held = {}
	for _, asset in assets or {} do
		if type(asset) == "table" and asset.kind == "font" then
			table.insert(held, (string.gsub(string.lower(asset.name or ""), "[^%w]", "")))
		end
	end
	local out = {}
	for _, family in Looks.families(look) do
		local plain = string.gsub(string.lower(family), "[^%w]", "")
		local has = false
		for _, name in held do
			has = has or string.sub(name, 1, #plain) == plain
		end
		if not has then
			table.insert(out, family)
		end
	end
	return out
end

-- The whole style sheet of a look: its values, the shared rules, its own.
function Looks.sheet(look): string
	local out = { ".rpg {" }
	for _, key in ORDER do
		table.insert(out, `  --rpg-{(string.gsub(key, "_", "-"))}: {look[key]};`)
	end
	table.insert(out, "}")
	return table.concat(out, "\n") .. "\n" .. SHARED .. look.css
end

return Looks
