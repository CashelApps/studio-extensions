-- How the bench's screen looks: the five looks it starts from, the letters
-- each is set in, its style, and the small line drawings on its slots.

local bench_style = {
	--- The `font` option that leaves the screen in the game's own letters.
	GAME_FONT = "inherit",
}

--------------------------------------------------------------------------------
-- Looks: a place to start from, never the end
--------------------------------------------------------------------------------

-- What a look's words are set in: `family`, a free font of the library, and
-- `font`, the plain kind that stands in for it. Each colour a look has: `ink`
-- and `soft` are read on `panel` and `raise` over `back`, `on` is read on
-- `accent`, and `good` and `bad` on `panel`. `pool` is the light behind the
-- weapon, so a dark one shows on a dark look, `floor` the pad it turns over,
-- `grid` the faint lines over the whole screen, and `lift` the shadow that
-- raises a card or a button from what it lies on. `bright` is how bright the
-- weapon and the parts' pictures are drawn, and `rim` the light along a
-- weapon's far edge: more of both where the screen is dark, so black metal
-- still shows its shape.
local LOOKS = {
	field = {
		name = "Field", family = "Barlow Condensed", font = "sans-serif", round = "0.25em", line = "1px", caps = true,
		back = "#0b0e10", glow = "#20282d", pool = "#64757e", panel = "#14191ceb", raise = "#1f262b", edge = "#ffffff1f",
		ink = "#f3f5f6", soft = "#a5b0b6", accent = "#ffb454", on = "#1b1204", good = "#86e08f", bad = "#ff9a8a",
		floor = "#ffffff1c", grid = "#ffffff09", lift = "0 0 0 #0000",
		bright = 1.9, rim = 1.6,
	},
	sci_fi = {
		name = "Sci-fi", family = "Chakra Petch", font = "sans-serif", round = "0.12em", line = "1px", caps = true,
		back = "#030912", glow = "#0a2740", pool = "#2a6288", panel = "#071524e6", raise = "#0c2238", edge = "#45e3ff3d",
		ink = "#e3fbff", soft = "#8fbccd", accent = "#45e3ff", on = "#00222b", good = "#7dffb2", bad = "#ff8fa3",
		floor = "#45e3ff52", grid = "#45e3ff12", lift = "0 0 0 #0000",
		bright = 1.8, rim = 1.6,
	},
	toy = {
		name = "Toy", family = "Fredoka", font = "sans-serif", round = "0.9em", line = "0", caps = false,
		back = "#ffd183", glow = "#fff0c8", pool = "#fffaf0", panel = "#fffcf5", raise = "#ffefc9", edge = "#3a234033",
		ink = "#3a2340", soft = "#6d5474", accent = "#d63a1e", on = "#ffffff", good = "#1d7a3c", bad = "#b3261e",
		floor = "#3a234033", grid = "#0000", lift = "0 0.18em 0 #3a234026",
		bright = 1.35, rim = 0.6,
	},
	pixel = {
		name = "Pixel", family = "Jersey 15", font = "monospace", round = "0", line = "3px", caps = true, hard = true,
		back = "#12122a", glow = "#25254d", pool = "#5b5b96", panel = "#1c1c3a", raise = "#2b2b55", edge = "#5a5a94",
		ink = "#f4f4e8", soft = "#b9b9d6", accent = "#ffd166", on = "#14142b", good = "#7bdc7b", bad = "#ff8c8c",
		floor = "#8a8ac8a0", grid = "#0000", lift = "0.16em 0.16em 0 #0a0a1c",
		bright = 1.3, rim = 1,
	},
	storybook = {
		name = "Storybook", family = "Alegreya", font = "serif", round = "0.35em", line = "1.5px", caps = false,
		back = "#cbb286", glow = "#f1e4c4", pool = "#fdf6e6", panel = "#f9f1df", raise = "#eee0be", edge = "#8a6a3f75",
		ink = "#3b2a1a", soft = "#664e36", accent = "#8e3b1f", on = "#fff6e6", good = "#2c6531", bad = "#a3281c",
		floor = "#5a40204d", grid = "#0000", lift = "0 0.1em 0.3em #5a402024",
		bright = 1.15, rim = 0.45,
	},
}
bench_style.LOOKS = LOOKS

--- The looks' ids, in the order they are offered.
bench_style.LOOK_IDS = { "field", "sci_fi", "toy", "pixel", "storybook" }

--- What a look says of itself that is not one of its `--ww-` values.
bench_style.WORDS = { name = true, family = true, font = true, caps = true, hard = true, bright = true, rim = true }

--------------------------------------------------------------------------------
-- Letters
--------------------------------------------------------------------------------

-- Families of one weight, which a bold would smear, and how much larger the
-- small ones are set, so their words read as well as the others'.
local FAMILIES = {
	["Jersey 10"] = { bold = 400, size = 1.35 },
	["Jersey 15"] = { bold = 400, size = 1.2 },
	["Jersey 20"] = { bold = 400, size = 1.2 },
	["Jersey 25"] = { bold = 400, size = 1.2 },
	["VT323"] = { bold = 400, size = 1.25 },
	["DotGothic16"] = { bold = 400 },
	["Press Start 2P"] = { bold = 400 },
	["Silkscreen"] = { bold = 400 },
}

-- What a screen's own words are, which a larger family makes larger without
-- moving what is around them.
local WORDS = {
	"-about", "-have", "-press", "-slot-name", "-slot-part", "-word", "-head", "-tab", "-called", "-chips", "-mark",
	"-bar span", "-bar b", "-bar em", "-sum span", "-code span", "-code b", "-code input",
}

--- How much larger a look's letters are set than the others'.
function bench_style.size(look, font: string?): number
	local family = FAMILIES[font or look.family] or {}
	return family.size or 1
end

--- The line of style a look's family asks for after the screen's own, if any.
function bench_style.larger(look, font: string?): string?
	local size = bench_style.size(look, font)
	if size == 1 then
		return nil
	end
	local named = {}
	for _, word in WORDS do
		table.insert(named, ".ww .ww" .. word)
	end
	return `  {table.concat(named, ", ")} \{ font-size: {size}em; line-height: 1; }\n  .ww .ww-name \{ font-size: {2.3 * size}em; }\n  .ww .ww-sum b \{ font-size: {1.25 * size}em; line-height: 1; }`
end

--- What every rule of the screen's style is worked out from.
function bench_style.variables(look, font: string?): string
	-- A game's own family is taken to be of the look's kind, so a pixel game's
	-- letters are never smeared.
	local family = FAMILIES[if font and font ~= bench_style.GAME_FONT then font else look.family] or {}
	local set = if font == bench_style.GAME_FONT then nil else `    font-family: '{font or look.family}', {look.font};`
	return table.concat({
		`--ww-back: {look.back}; --ww-glow: {look.glow}; --ww-panel: {look.panel}; --ww-raise: {look.raise};`,
		`    --ww-edge: {look.edge}; --ww-floor: {look.floor}; --ww-pool: {look.pool}; --ww-grid: {look.grid};`,
		`    --ww-ink: {look.ink}; --ww-soft: {look.soft}; --ww-accent: {look.accent}; --ww-on: {look.on};`,
		`    --ww-good: {look.good}; --ww-bad: {look.bad}; --ww-round: {look.round}; --ww-line: {look.line}; --ww-lift: {look.lift};`,
		-- Keeps the words over the weapon readable whatever turns behind them.
		`    --ww-halo: 0 0 0.3em {look.back}, 0 0 0.3em {look.back};`,
		`    --ww-bold: {family.bold or 700}; --ww-caps: {if look.caps then "uppercase" else "none"}; --ww-space: {if look.caps then "0.06em" else "0"};`,
		set,
	}, "\n")
end

--------------------------------------------------------------------------------
-- The style
--------------------------------------------------------------------------------

--- The bench's own rules. One em is the smallest text on the screen, which
--- reads from a sofa.
bench_style.STYLE = [[
  .ww * { box-sizing: border-box; margin: 0; }
  .ww {
    position: absolute; inset: 0; padding: 5vh 5vw; display: grid; gap: 0.7em 0.8em;
    grid-template-columns: minmax(0, 1fr) auto; grid-template-rows: auto minmax(0, 1fr) auto auto;
    font-size: min(2.45vh, 1.85vw); line-height: 1.2; color: var(--ww-ink);
    background: repeating-linear-gradient(0deg, var(--ww-grid) 0 1px, #0000 1px 2em), repeating-linear-gradient(90deg, var(--ww-grid) 0 1px, #0000 1px 2em),
      radial-gradient(ellipse 62% 66% at 38% 34%, var(--ww-glow), var(--ww-back));
    animation: ww-in 0.22s ease-out;
  }
  @keyframes ww-in { from { opacity: 0; } to { opacity: 1; } }
  .ww button, .ww input { font: inherit; color: inherit; }
  .ww b { font-weight: var(--ww-bold); }
  .ww-panel { background: var(--ww-panel); border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); box-shadow: var(--ww-lift); }
  .ww-head { font-size: 1em; font-weight: var(--ww-bold); text-transform: var(--ww-caps); letter-spacing: var(--ww-space); }

  .ww-top { grid-area: 1 / 1 / 2 / 3; position: relative; z-index: 1; height: 3.7em; display: flex; align-items: flex-start; justify-content: space-between; gap: 1em; pointer-events: none; }
  .ww-title { min-width: 0; padding-left: 1em; text-shadow: var(--ww-halo); background: linear-gradient(var(--ww-accent), var(--ww-accent)) 0 0 / 0.2em 100% no-repeat; }
  .ww-name { font-size: 2.3em; font-weight: var(--ww-bold); line-height: 1; }
  .ww-about { max-width: 17em; margin-top: 0.2em; color: var(--ww-soft); }
  .ww-own { display: flex; align-items: center; justify-content: flex-end; gap: 1.1em; pointer-events: auto; }
  .ww-have { color: var(--ww-soft); white-space: nowrap; }
  .ww-have b { color: var(--ww-ink); }
  .ww-press { padding: 0.35em 1em 0.4em; font-weight: var(--ww-bold); text-align: center; white-space: nowrap; background: var(--ww-raise);
    border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); box-shadow: var(--ww-lift); transition: background-color 0.12s, color 0.12s; }
  .ww-press:hover, .ww-press:focus { background: var(--ww-accent); color: var(--ww-on); outline: none; }

  .ww-hero { grid-area: 1 / 1 / 3 / 2; min-height: 0; display: flex; flex-direction: column; }
  .ww-stage { flex: 1; min-height: 0; position: relative; }
  .ww-scene { position: absolute; inset: 0; margin: auto; width: 100%; max-height: 100%; aspect-ratio: 2.8;
    background: radial-gradient(ellipse 42% 50% at 50% 50%, var(--ww-pool), #0000); }
  .ww-flat { position: absolute; inset: 0; font-size: min(3.2vh, 1.85vw); background: radial-gradient(ellipse 42% 50% at 50% 50%, var(--ww-pool), #0000); }
  .ww-whole, .ww-piece { position: absolute; transform: translate(-50%, -50%); }
  .ww-piece { overflow: hidden; }
  .ww-piece i { position: absolute; inset: 0; }
  .ww-piece img { position: absolute; }
  .ww-dots img { image-rendering: pixelated; }
  .ww-turn { position: absolute; inset: 0; width: 100%; height: 100%; opacity: 1; border: none;
    background: radial-gradient(closest-side, var(--ww-floor), #0000) 50% 100% / 46% 1.7em no-repeat; }
  .ww-turn:focus { outline: none; background: radial-gradient(closest-side, var(--ww-accent), #0000) 50% 100% / 46% 1.7em no-repeat; }
  .ww-word { position: absolute; left: 0; right: 0; bottom: 0.25em; text-align: center; font-weight: var(--ww-bold); text-shadow: var(--ww-halo); pointer-events: none; }
  .ww-note { color: var(--ww-accent); }
  .ww-sums { display: grid; grid-template-columns: repeat(auto-fit, minmax(16vh, 1fr)); row-gap: 0.35em; padding-top: 0.45em; background: linear-gradient(var(--ww-edge), var(--ww-edge)) 0 0 / 100% 1px no-repeat; }
  .ww-sum { min-width: 0; padding: 0 0 0 0.7em; background: linear-gradient(var(--ww-edge), var(--ww-edge)) 0 0 / 1px 100% no-repeat; white-space: nowrap; }
  .ww-sum:first-child { background: none; }
  .ww-sum span { display: block; color: var(--ww-soft); }
  .ww-sum b { font-size: 1.25em; line-height: 1.1; }
  .ww-sum i { font-style: normal; color: var(--ww-soft); }
  .ww-sum .ww-was { display: inline; font-weight: 400; }
  .ww-was svg { display: inline-block; width: 0.7em; height: 0.6em; margin: 0 0.3em 0 0.1em; }

  .ww-slots { grid-area: 3 / 1 / 4 / 3; display: flex; flex-wrap: wrap; gap: 0.4em; }
  .ww-slot { flex: 1 1 6.5em; min-width: 0; padding: 0.35em 0.6em 0.45em; text-align: left; background: var(--ww-panel);
    border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); box-shadow: var(--ww-lift); transition: background-color 0.12s; }
  .ww-slot-top { display: flex; align-items: center; justify-content: space-between; color: var(--ww-soft); }
  .ww-slot-top svg { height: 1.5em; flex: 0 40 1.5em; min-width: 0; }
  .ww-slot-name { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; text-transform: var(--ww-caps); letter-spacing: var(--ww-space); }
  .ww-slot-part { display: block; font-weight: var(--ww-bold); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .ww-none { color: var(--ww-soft); font-weight: 400; }
  .ww-slot:hover, .ww-slot:focus { background: var(--ww-raise); outline: none; }
  .ww-slot:focus { box-shadow: inset 0 0 0 0.12em var(--ww-soft); }
  .ww-slot.ww-now { background: var(--ww-raise); box-shadow: inset 0 0 0 0.12em var(--ww-accent); }
  .ww-slot.ww-now .ww-slot-top { color: var(--ww-accent); }

  .ww-tray { grid-area: 4 / 1 / 5 / 2; min-width: 0; height: 11.8em; display: flex; flex-direction: column; gap: 0.55em; }
  .ww-bar-top { display: flex; align-items: center; gap: 0.3em; background: linear-gradient(var(--ww-edge), var(--ww-edge)) 0 100% / 100% 1px no-repeat; }
  .ww .ww-tab { padding: 0.15em 0.9em 0.4em; font-weight: var(--ww-bold); color: var(--ww-soft); background: transparent; border: none; border-radius: 0; }
  .ww .ww-tab:hover, .ww .ww-tab:focus { color: var(--ww-ink); outline: none; background: linear-gradient(var(--ww-soft), var(--ww-soft)) 0 100% / 100% 0.14em no-repeat; }
  .ww .ww-tab[selected] { color: var(--ww-ink); background: linear-gradient(var(--ww-accent), var(--ww-accent)) 0 100% / 100% 0.18em no-repeat; }
  .ww-gap { flex: 1; }
  .ww .ww-do { white-space: nowrap; padding: 0.15em 0.7em 0.35em; color: var(--ww-soft); background: transparent; border: none; border-radius: var(--ww-round); transition: color 0.12s; }
  .ww .ww-do:hover, .ww .ww-do:focus { color: var(--ww-on); background: var(--ww-accent); outline: none; }
  .ww-shelf { flex: 1; min-height: 0; overflow-y: auto; }
  .ww-cards { display: flex; flex-wrap: wrap; gap: 0.45em; align-content: flex-start; }
  .ww-card { flex: 1 1 14.5em; max-width: 15.8em; min-width: 0; display: flex; flex-direction: column; background: var(--ww-panel);
    border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); box-shadow: var(--ww-lift); transition: background-color 0.12s; }
  .ww-go { flex: 1; display: flex; align-items: center; gap: 0.8em; min-height: 4.2em; padding: 0 0.8em 0 0; text-align: left; background: transparent;
    border: none; border-radius: var(--ww-round); }
  .ww-card:hover { background: var(--ww-raise); }
  .ww-go:focus { outline: none; box-shadow: inset 0 0 0 0.12em var(--ww-soft); }
  .ww-card[data-s="o"] .ww-go { box-shadow: inset 0 0 0 0.12em var(--ww-accent); }
  .ww-thumb { position: relative; align-self: stretch; width: 5.2em; min-height: 3.96em; margin: 0.12em 0 0.12em 0.12em; flex: none; object-fit: contain; border-radius: var(--ww-round) 0 0 var(--ww-round);
    background: radial-gradient(ellipse 75% 85% at 50% 50%, var(--ww-pool), var(--ww-raise)); }
  .ww-thumb.ww-wide { width: 7em; height: 3.96em; }
  .ww-plain { padding-left: 0.8em; }
  .ww-of { flex: 1; min-width: 0; }
  .ww-line { display: flex; align-items: center; justify-content: space-between; gap: 0.5em; }
  .ww-called { min-width: 0; font-weight: var(--ww-bold); }
  .ww-chips { display: flex; flex-wrap: wrap; column-gap: 0.7em; color: var(--ww-soft); }
  .ww-up { color: var(--ww-good); }
  .ww-down { color: var(--ww-bad); }
  .ww-mark { color: var(--ww-soft); }
  .ww-worn { flex: none; color: var(--ww-accent); font-weight: var(--ww-bold); }
  .ww-block { align-self: stretch; width: 7em; margin: 0.12em 0 0.12em 0.12em; flex: none; border-radius: var(--ww-round) 0 0 var(--ww-round); }
  .ww-buy { position: relative; margin: 0 0.5em 0.5em; overflow: hidden; }
  .ww-buy::after { content: ""; position: absolute; left: 0; bottom: 0; height: 0.2em; width: calc(var(--c-hold, 0) * 100%); background: var(--ww-ink); }
  .ww-code { flex-direction: row; align-items: center; gap: 0.8em; flex: 1 0 100%; max-width: none; padding: 0.6em 0.8em; }
  .ww-code span { color: var(--ww-soft); }
  .ww-code b { flex: 1; letter-spacing: 0.04em; }
  .ww-code input { width: 13em; padding: 0 0.7em; line-height: 1.9em; background: var(--ww-raise); border: 1px solid var(--ww-edge); border-radius: var(--ww-round); }
  .ww-code input:focus { border-color: var(--ww-accent); outline: none; }

  .ww-facts { grid-area: 2 / 2 / 3 / 3; width: 17em; margin-top: -1.2em; padding: 0.6em 0.9em; overflow-y: auto; }
  .ww-facts .ww-head { margin-bottom: 0.35em; }
  .ww-bar { display: flex; align-items: center; gap: 0.5em; height: 1.42em; }
  .ww-bar span { width: 5.2em; color: var(--ww-soft); white-space: nowrap; }
  .ww-bar i { flex: 1; position: relative; height: 0.32em; background: var(--ww-edge); border-radius: var(--ww-round); overflow: hidden; }
  .ww-bar i u { position: absolute; top: 0; bottom: 0; left: 0; background: var(--ww-ink); transition: width 0.18s ease-out, left 0.18s ease-out; }
  .ww-bar i u.ww-more { background: var(--ww-good); }
  .ww-bar i u.ww-less { background: var(--ww-bad); }
  .ww-bar b { width: 1.4em; text-align: right; }
  .ww-bar em { width: 1.8em; font-style: normal; font-weight: var(--ww-bold); text-align: right; }
  .ww-bar em span { width: auto; }
  .ww-bar .ww-up { color: var(--ww-good); }
  .ww-bar .ww-down { color: var(--ww-bad); }

  .ww-kick { grid-area: 4 / 2 / 5 / 3; width: 17em; min-height: 0; display: flex; flex-direction: column; gap: 0.4em; padding: 0.6em 0.9em 0.7em; }
  .ww-kick .ww-mark { font-weight: 400; }
  .ww-range { flex: 1; min-height: 0; position: relative; }
  .ww-range svg { position: absolute; left: 0; top: 0; width: 8em; height: 100%; }
  .ww-range div { position: absolute; left: 8.6em; right: 0; top: 0; bottom: 0; display: flex; flex-direction: column; justify-content: space-between; }
  .ww-range .ww-sum { background: none; padding: 0; }

  @media (orientation: portrait) {
    .ww { font-size: min(2.9vw, 1.42vh); grid-template-columns: minmax(0, 1fr); grid-template-rows: auto minmax(0, 1fr) auto auto auto auto; }
    .ww-top { grid-area: 1 / 1 / 2 / 2; }
    .ww-slots { grid-area: 3 / 1 / 4 / 2; }
    .ww-facts { grid-area: 5 / 1 / 6 / 2; width: auto; margin-top: 0; }
    .ww-kick { grid-area: 6 / 1 / 7 / 2; width: auto; height: 9em; }
    .ww-range div { left: 6.6em; flex-direction: row; align-items: center; justify-content: space-around; }
    .ww-flat { font-size: 1em; }
    .ww-bars { display: flex; flex-wrap: wrap; column-gap: 1.6em; }
    .ww-bar { flex: 0 0 calc(50% - 0.85em); }
    .ww-slot { flex-basis: 7.6em; }
  }
]]

--------------------------------------------------------------------------------
-- Slots' drawings
--------------------------------------------------------------------------------

-- A line drawing for each kind of slot, in a square of 24, and the words that
-- say a slot is of that kind. A kit names its slots as it likes, so the first
-- kind with a word in the slot's id or name is the one drawn.
local DRAWINGS = {
	{ words = { "sight", "scope", "optic", "lens", "aim" }, draw = '<circle cx="12" cy="12" r="6.6"></circle><path d="M12 2.6v6M12 15.4v6M2.6 12h6M15.4 12h6"></path>' },
	{ words = { "mag", "ammo", "clip", "drum", "round", "shell", "hopper", "tank" }, draw = '<path d="M7.6 3h8.2l-.5 5.4 2 11.1-7.9 1.5L7.1 9z"></path><path d="M7.4 7.2h8M8 11.2l7.7-1.2M8.7 15.2l7.7-1.3"></path>' },
	{ words = { "cell", "power", "core", "battery", "charge", "energy" }, draw = '<path d="M5 7h13v10H5zM18 10h2.4v4H18"></path><path d="M12.4 8.8L9.6 12.4h4L10.8 15.6"></path>' },
	{ words = { "quiver", "arrow", "bolt", "dart" }, draw = '<path d="M4 20L18.6 5.4M13.8 4.6l5.6 0 0 5.6M4 20v-4.4l4.6-4.6M4 20h4.4l4.6-4.6"></path>' },
	{ words = { "stock", "butt", "brace" }, draw = '<path d="M3 8.4h6.4L20.6 7v11.4l-3.2.4-3.6-6.2-4.4.4H3z"></path><path d="M18 7.6v10.6"></path>' },
	{ words = { "under", "grip", "handle", "hand", "fore" }, draw = '<path d="M4 4.6h16v3.6H4zM8.6 8.2h6.6l-1.5 11.2H9.9z"></path><path d="M9.6 12h4.8M9.9 15.4h4"></path>' },
	{ words = { "side", "light", "lamp", "laser", "torch" }, draw = '<path d="M2.8 9.4h8l3.6-2.6v10.4l-3.6-2.6h-8z"></path><path d="M17.6 12h3.8M17.2 7.8l3-1.8M17.2 16.2l3 1.8"></path>' },
	{ words = { "charm", "trinket", "tag", "sticker", "badge", "ribbon" }, draw = '<circle cx="12" cy="4.6" r="2"></circle><path d="M12 6.6v2.6M12 9.2l1.8 3.7 4 .6-2.9 2.8.7 4-3.6-1.9-3.6 1.9.7-4-2.9-2.8 4-.6z"></path>' },
	{ words = { "trigger", "action", "receiver" }, draw = '<path d="M3 6h18v3.4H3zM6 9.4c0 7.4 12 7.4 12 0"></path><path d="M12.6 9.4c.2 2-.4 3.2-1.8 4.2"></path>' },
	{ words = { "string", "limb", "bow", "arms" }, draw = '<path d="M6 3c9 2.4 13 5.4 13 9s-4 6.6-13 9"></path><path d="M6 3v18M3 12h16"></path>' },
	{ words = { "blade", "bayonet", "edge", "tip" }, draw = '<path d="M4 20l4-4M6.4 13.6l4 4M8.2 15.8L18.8 3.2l2 4.8-10 10"></path>' },
	{ words = { "barrel", "muzzle", "nozzle", "front", "emitter" }, draw = '<path d="M2.6 9.2h13v5.6h-13zM15.6 7.4h5.8v9.2h-5.8z"></path><path d="M6 12h.01M9.2 12h.01M12.4 12h.01"></path>' },
}
local PLAIN = '<path d="M12 3l7.8 4.5v9L12 21l-7.8-4.5v-9z"></path><circle cx="12" cy="12" r="3.2"></circle>'

--- The drawing a slot's tile shows.
function bench_style.drawing(slot): string
	local draw = nil
	for _, told in { string.lower(slot.id), string.lower(slot.name or "") } do
		for _, kind in DRAWINGS do
			for _, word in kind.words do
				if not draw and string.find(told, word, 1, true) then
					draw = kind.draw
				end
			end
		end
	end
	return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">{draw or PLAIN}</svg>`
end

return bench_style
