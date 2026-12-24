-- Writes the bench's screen for one kit: the HTML a Cashel game draws, its
-- small script, and the block its HUD gets. Everything a player reads that
-- never changes in play (names, chips, swatches, where parts sit) is
-- written into the screen, so in play the bench sends only a few short
-- texts, which `game/bench.luau` describes under `Bench.pack`.

local Rules = require("game/rules")
local Bench = require("game/bench")(Rules)
local Mounts = require("game/mounts")
local json = require("./json")
local shapes = require("./shapes")

local screen = {
	--- The screen's id, and its files' name.
	ID = "weapon-workshop",
	START = "<!-- weapon-workshop -->",
	STOP = "<!-- /weapon-workshop -->",
	--- The `font` option that leaves the screen in the game's own letters.
	GAME_FONT = "inherit",
	--- The most bytes a screen may be written with.
	MOST = 240 * 1024,
}

--------------------------------------------------------------------------------
-- Looks: a place to start from, never the end
--------------------------------------------------------------------------------

-- What a look's words are set in: `family`, a free font of the library, and
-- `font`, the plain kind that stands in for it. Each colour a look has: `ink` and `soft` are read on `panel` over `back`,
-- `on` is read on `accent`, and `good` and `bad` on `panel`. `pool` is the light
-- behind a flat game's pictures, so a dark weapon shows on a dark look, and
-- `floor` the pad a weapon turns over, its `edge` when it names none.
local LOOKS = {
	field = {
		name = "Field", family = "Barlow Condensed", font = "sans-serif", round = "0.35em", line = "1px", caps = true,
		back = "#0d1012", glow = "#2b353b", pool = "#5d6b73", panel = "#171c20f2", raise = "#232a2f", edge = "#ffffff24",
		ink = "#f1f4f5", soft = "#aab5bb", accent = "#ffb454", on = "#1b1204", good = "#86e08f", bad = "#ff9a8a",
	},
	sci_fi = {
		name = "Sci-fi", family = "Chakra Petch", font = "sans-serif", round = "0.15em", line = "1px", caps = true,
		back = "#040b14", glow = "#0f3350", pool = "#2a6288", panel = "#08182af2", raise = "#0e2740", edge = "#45e3ff4d",
		ink = "#e3fbff", soft = "#93bfd0", accent = "#45e3ff", on = "#00222b", good = "#7dffb2", bad = "#ff8fa3",
	},
	toy = {
		name = "Toy", family = "Fredoka", font = "sans-serif", round = "1.1em", line = "3px", caps = false,
		back = "#ffd98a", glow = "#fff3cf", pool = "#fffaf0", panel = "#fffdf6fa", raise = "#fff0c9", edge = "#3a234026",
		ink = "#3a2340", soft = "#6d5474", accent = "#d63a1e", on = "#ffffff", good = "#1d7a3c", bad = "#b3261e",
	},
	pixel = {
		name = "Pixel", family = "Jersey 15", font = "monospace", round = "0", line = "4px", caps = true, hard = true,
		back = "#14142b", glow = "#25254d", pool = "#5b5b96", panel = "#1e1e3cff", raise = "#2e2e58", edge = "#f4f4e8", floor = "#8a8ac8a0",
		ink = "#f4f4e8", soft = "#b9b9d6", accent = "#ffd166", on = "#14142b", good = "#7bdc7b", bad = "#ff8c8c",
	},
	storybook = {
		name = "Storybook", family = "Alegreya", font = "serif", round = "0.6em", line = "2px", caps = false,
		back = "#cdb68d", glow = "#efe0bd", pool = "#fdf6e6", panel = "#f8efdbfa", raise = "#ecddb9", edge = "#8a6a3f80",
		ink = "#3b2a1a", soft = "#6a523a", accent = "#8e3b1f", on = "#fff6e6", good = "#2f6b34", bad = "#a3281c",
	},
}
screen.LOOKS = LOOKS

--- The looks' ids, in the order they are offered.
screen.LOOK_IDS = { "field", "sci_fi", "toy", "pixel", "storybook" }

--------------------------------------------------------------------------------
-- Writing HTML
--------------------------------------------------------------------------------

-- Words of the kit as HTML shows them. Braces would start a joining word.
local function safe(text)
	text = string.gsub(tostring(text or ""), "[{}]", { ["{"] = "(", ["}"] = ")" })
	return (string.gsub(text, '[&<>"]', { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }))
end
screen.safe = safe

local function number(value)
	local text = string.format("%.4f", value)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return if text == "-0" then "0" else text
end

local function three(list)
	return `{number(list[1])} {number(list[2])} {number(list[3])}`
end

-- A press the game's script reads as `workshop` with these words.
local function press(word, value)
	return if value == nil then `workshop('{word}')` else `workshop('{word}', {value})`
end

-- What an element does when a player rests on it, by pointer or by pad.
local function rests(word, value)
	local look = press(word, value)
	return `@pointerenter="{look}" @focus="{look}" @pointerleave="{press("rest")}" @blur="{press("rest")}"`
end

-- One letter of a text of the player's, counted from 0.
local function letter(field, at)
	return `me.workshop.{field}[{at}]`
end

-- Two of its digits as a number.
local function two(field, at)
	return `({letter(field, at)} + {letter(field, at + 1)}) * 1`
end

-- Several of its letters, side by side.
local function run_of(field, at, count)
	local out = {}
	for k = at, at + count - 1 do
		table.insert(out, letter(field, k))
	end
	return table.concat(out, " + ")
end

-- `{ 'letter': 'value' }` for a kit's finishes, or nil when none has one.
local function by_finish(book, read)
	local out = {}
	for at, finish in book.finishes do
		local value = read(finish)
		if value then
			table.insert(out, `'{Bench.letter(at)}': '{value}'`)
		end
	end
	return if #out > 0 then `\{ {table.concat(out, ", ")} }[{letter("view", 0)}]` else nil
end

--------------------------------------------------------------------------------
-- The style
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
	"-kind", "-have", "-press", "-slot-name", "-slot-part", "-word", "-tab", "-called", "-chips", "-mark", "-bar span", "-bar b",
	"-sum span", "-sum b", "-share span", "-share b", "-share input",
}

-- The line of style a look's family asks for after the screen's own, if any.
local function larger(look, font: string?): string?
	local family = FAMILIES[font or look.family]
	if not family or not family.size then
		return nil
	end
	local named = {}
	for _, word in WORDS do
		table.insert(named, ".ww .ww" .. word)
	end
	return `  {table.concat(named, ", ")} \{ font-size: {family.size}em; line-height: 1; }\n  .ww .ww-name \{ font-size: {2 * family.size}em; }`
end

local function variables(look, font: string?)
	local family = FAMILIES[font or look.family] or {}
	local set = if font == screen.GAME_FONT then nil else `    font-family: '{font or look.family}', {look.font};`
	return table.concat({
		`--ww-back: {look.back}; --ww-glow: {look.glow}; --ww-panel: {look.panel}; --ww-raise: {look.raise};`,
		`    --ww-edge: {look.edge}; --ww-floor: {look.floor or look.edge}; --ww-pool: {look.pool}; --ww-ink: {look.ink}; --ww-soft: {look.soft}; --ww-accent: {look.accent};`,
		`    --ww-on: {look.on}; --ww-good: {look.good}; --ww-bad: {look.bad}; --ww-round: {look.round};`,
		`    --ww-line: {look.line}; --ww-bold: {family.bold or 700}; --ww-caps: {if look.caps then "uppercase" else "none"};`,
		`    --ww-space: {if look.caps then "0.06em" else "0"};`,
		set,
	}, "\n")
end

-- One em is the smallest text on the screen, which reads from a sofa.
local STYLE = [[
  .ww * { box-sizing: border-box; margin: 0; }
  .ww {
    position: absolute; inset: 0; padding: 5vh 5vw; display: flex; flex-direction: column; gap: 0.8em;
    font-size: min(2.45vh, 1.85vw); line-height: 1.2; color: var(--ww-ink);
    background: radial-gradient(ellipse 60% 70% at 46% 38%, var(--ww-glow), var(--ww-back));
    animation: ww-in 0.22s ease-out;
  }
  @keyframes ww-in { from { opacity: 0; } to { opacity: 1; } }
  .ww button, .ww input { font: inherit; color: inherit; }
  .ww b { font-weight: var(--ww-bold); }
  .ww-top { display: flex; align-items: flex-end; gap: 1em; }
  .ww-title { flex: 1; min-width: 0; }
  .ww-kind { color: var(--ww-accent); font-weight: var(--ww-bold); text-transform: var(--ww-caps); letter-spacing: var(--ww-space); }
  .ww-name { font-size: 2em; font-weight: var(--ww-bold); line-height: 1.1; }
  .ww-have { display: flex; align-items: center; gap: 0.45em; padding: 0.4em 0.8em; font-weight: var(--ww-bold);
    background: var(--ww-panel); border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); }
  .ww-have b { color: var(--ww-accent); }
  .ww-press { padding: 0.4em 0.9em; font-weight: var(--ww-bold); text-align: center; background: var(--ww-raise);
    border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); transition: background-color 0.12s, color 0.12s; }
  .ww-press:hover, .ww-press:focus { background: var(--ww-accent); color: var(--ww-on); outline: none; }
  .ww-main { flex: 1; min-height: 0; display: flex; gap: 1em; }
  .ww-panel { background: var(--ww-panel); border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); }

  .ww-slots { width: 14.5em; display: flex; flex-direction: column; gap: 0.4em; overflow-y: auto; }
  .ww-slot { position: relative; padding: 0.35em 0.8em 0.4em 1.1em; text-align: left; background: var(--ww-panel);
    border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); transition: background-color 0.12s, transform 0.12s; }
  .ww-slot-name { display: block; color: var(--ww-soft); text-transform: var(--ww-caps); letter-spacing: var(--ww-space); }
  .ww-slot-part { display: block; font-size: 1.08em; font-weight: var(--ww-bold); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .ww-slot-part .ww-none { color: var(--ww-soft); font-weight: 400; }
  .ww-slot:hover, .ww-slot:focus { background: var(--ww-raise); transform: translateX(0.25em); outline: none; }
  .ww-slot:focus { border-color: var(--ww-accent); }
  .ww-slot.ww-now { background: var(--ww-accent); border-color: var(--ww-accent); }
  .ww-slot.ww-now, .ww-slot.ww-now .ww-slot-name, .ww-slot.ww-now .ww-none { color: var(--ww-on); }

  .ww-middle { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 0.6em; }
  .ww-stage { flex: 1; min-height: 0; position: relative; }
  .ww-scene { position: absolute; inset: 0; margin: auto; width: 100%; max-height: 100%; aspect-ratio: 2.2;
    background: radial-gradient(closest-side, var(--ww-pool), transparent); }
  .ww-flat { position: absolute; inset: 1.6em 0 0 0; background: radial-gradient(closest-side, var(--ww-pool), transparent); }
  .ww-own, .ww-piece { position: absolute; transform: translate(-50%, -50%); }
  .ww-piece { overflow: hidden; }
  .ww-piece i { position: absolute; inset: 0; }
  .ww-piece img { position: absolute; }
  .ww-dots img { image-rendering: pixelated; }
  .ww-turn { position: absolute; inset: 0; width: 100%; height: 100%; opacity: 1; border: none;
    background: radial-gradient(closest-side, var(--ww-floor), transparent) 50% 100% / 52% 1.9em no-repeat; }
  .ww-turn:focus { outline: none; background: radial-gradient(closest-side, var(--ww-accent), transparent) 50% 100% / 52% 1.9em no-repeat; }
  .ww-steps { position: absolute; left: 0; top: 0; display: flex; gap: 0.4em; white-space: nowrap; }
  .ww-word { min-height: 1.3em; text-align: center; font-weight: var(--ww-bold); }
  .ww-note { color: var(--ww-accent); }

  .ww-tray { height: 14.6em; display: flex; flex-direction: column; padding: 0.6em; gap: 0.5em; }
  .ww-tabs { display: flex; gap: 0.35em; }
  .ww .ww-tab { padding: 0.25em 0.9em 0.4em; font-weight: var(--ww-bold); color: var(--ww-soft); background: transparent; border: none; }
  .ww .ww-tab:hover, .ww .ww-tab:focus { color: var(--ww-ink); outline: none; background: var(--ww-raise); }
  .ww .ww-tab[selected] { color: var(--ww-ink); background: linear-gradient(var(--ww-accent), var(--ww-accent)) 0 100% / 100% 0.2em no-repeat; }
  .ww-shelf { flex: 1; min-height: 0; overflow-y: auto; }
  .ww-cards { display: flex; flex-wrap: wrap; gap: 0.5em; align-content: flex-start; }
  .ww-card { flex: 1 1 13em; min-width: 0; display: flex; flex-direction: column; background: var(--ww-raise);
    border: var(--ww-line) solid transparent; border-radius: var(--ww-round); transition: border-color 0.12s; }
  .ww-go { flex: 1; display: flex; align-items: center; gap: 0.6em; padding: 0.45em 0.6em; text-align: left; background: transparent;
    border: none; border-radius: var(--ww-round); }
  .ww-go:focus { outline: 0.14em solid var(--ww-accent); }
  .ww-card:hover { border-color: var(--ww-soft); }
  .ww-thumb { position: relative; width: 5.2em; height: 4.2em; flex: none; object-fit: contain; }
  .ww-lit { background: radial-gradient(closest-side, var(--ww-pool), transparent); }
  .ww-of { flex: 1; min-width: 0; }
  .ww-called { font-size: 1.04em; font-weight: var(--ww-bold); }
  .ww-chips { display: flex; flex-wrap: wrap; column-gap: 0.7em; color: var(--ww-soft); }
  .ww-up { color: var(--ww-good); }
  .ww-down { color: var(--ww-bad); }
  .ww-mark { font-weight: var(--ww-bold); color: var(--ww-soft); }
  .ww-card[data-s="o"] { border-color: var(--ww-accent); }
  .ww-card[data-s="o"] .ww-mark { color: var(--ww-accent); }
  .ww-buy { position: relative; margin: 0 0.6em 0.5em; overflow: hidden; }
  .ww-buy::after { content: ""; position: absolute; left: 0; bottom: 0; height: 0.2em; width: calc(var(--c-hold, 0) * 100%); background: var(--ww-ink); }

  .ww-swatches { display: flex; flex-wrap: wrap; gap: 0.5em; }
  .ww-swatch { flex: 0 1 calc((100% - 1em) / 3); }
  .ww-swatch .ww-go { flex-direction: column; align-items: stretch; gap: 0.3em; }
  .ww-swatch .ww-of { display: flex; flex-wrap: wrap; justify-content: space-between; column-gap: 0.5em; }
  .ww-swatch .ww-called { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .ww-dye { height: 1.6em; flex: none; border-radius: var(--ww-round); border: var(--ww-line) solid var(--ww-edge); }

  .ww-facts { width: 17em; display: flex; flex-direction: column; gap: 0.5em; padding: 0.7em 0.8em; overflow-y: auto; }
  .ww-bar { display: flex; align-items: center; gap: 0.6em; height: 1.38em; }
  .ww-bar span { width: 5.6em; color: var(--ww-soft); white-space: nowrap; }
  .ww-bar i { flex: 1; position: relative; height: 0.5em; background: var(--ww-raise); border-radius: var(--ww-round); overflow: hidden; }
  .ww-bar i u { position: absolute; top: 0; bottom: 0; left: 0; background: var(--ww-ink); transition: width 0.18s ease-out, left 0.18s ease-out; }
  .ww-bar i u.ww-more { background: var(--ww-good); }
  .ww-bar i u.ww-less { background: var(--ww-bad); }
  .ww-bar b { width: 1.7em; text-align: right; }
  .ww-sums { display: flex; flex-wrap: wrap; gap: 0.4em; }
  .ww-sum { flex: 1 1 7em; padding: 0.25em 0.55em; background: var(--ww-raise); border-radius: var(--ww-round); }
  .ww-sum span { display: block; color: var(--ww-soft); }
  .ww-sum b { font-size: 1.08em; }
  .ww-sum b i { font-style: normal; font-weight: 400; color: var(--ww-soft); }
  .ww-kick { flex: 1; min-height: 6em; display: flex; gap: 0.7em; }
  .ww-kick svg { height: 100%; width: 7em; flex: none; background: var(--ww-raise); border-radius: var(--ww-round); }
  .ww-share { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 0.3em; }
  .ww-share span { color: var(--ww-soft); }
  .ww-share input { width: 100%; height: 2.1em; flex: none; padding: 0.3em 0.5em; background: var(--ww-raise); border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); }
  .ww-share input:focus { border-color: var(--ww-accent); outline: none; }

  @media (orientation: portrait) {
    .ww { font-size: min(2.9vw, 1.42vh); }
    .ww-main { flex-direction: column; }
    .ww-slots { width: 100%; flex-direction: row; flex-wrap: wrap; overflow: visible; }
    .ww-slot { flex: 0 0 calc(25% - 0.35em); min-width: 0; padding: 0.35em 0.6em 0.4em; overflow: hidden; }
    .ww-slot:hover, .ww-slot:focus { transform: none; }
    .ww-tray { height: 13em; }
    .ww-facts { width: 100%; }
    .ww-bars { display: flex; flex-wrap: wrap; column-gap: 1.6em; }
    .ww-bar { flex: 0 0 calc(50% - 0.85em); }
    .ww-kick { flex: none; height: 6.4em; }
  }
]]

--------------------------------------------------------------------------------
-- The parts of the screen
--------------------------------------------------------------------------------

-- The places a slot's parts can sit on a weapon: on the weapon itself, or on
-- each part that brings the slot. Each is `{ build, when }`: a build with
-- just what holds the slot, and the letters that say it is so.
local function hosts(book, weapon, slot, index_of, place_of, depth)
	local out = {}
	for _, id in weapon.slots or {} do
		if id == slot then
			return { { build = { weapon = weapon.id, parts = {} }, when = {} } }
		end
	end
	if depth > 3 then
		return out
	end
	for _, part in book.parts do
		if part.adds and table.find(part.adds, slot) and Rules.made_for(weapon, part) then
			for _, under in hosts(book, weapon, part.slot, index_of, place_of, depth + 1) do
				local build = { weapon = weapon.id, parts = table.clone(under.build.parts) }
				build.parts[part.slot] = part.id
				local when = table.clone(under.when)
				table.insert(when, `{letter("view", index_of[part.slot])} == '{place_of[part.id]}'`)
				table.insert(out, { build = build, when = when })
			end
		end
	end
	return out
end

-- What a weapon and its parts are drawn with: one entry for each thing in
-- each place it can be, `{ thing, when, place, paint, slot }`.
local function pieces(book, weapon, index_of, place_of)
	local out = {}
	local look = weapon.look
	if look then
		table.insert(out, { thing = look, when = {}, paint = weapon.paint or look.paint or "main", weapon = true })
	end
	for _, slot in Rules.every_slot(book, weapon) do
		for _, host in hosts(book, weapon, slot, index_of, place_of, 0) do
			for _, part in Rules.parts_for(book, weapon, slot) do
				if part.look then
					local build = { weapon = weapon.id, parts = table.clone(host.build.parts) }
					build.parts[slot] = part.id
					local place = Mounts.part(book, build, slot)
					local when = table.clone(host.when)
					table.insert(when, 1, `{letter("view", index_of[slot])} == '{place_of[part.id]}'`)
					table.insert(out, { thing = part.look, when = when, place = place, paint = part.look.paint, slot = slot })
				end
			end
		end
	end
	return out
end

-- Where to look from `low` to `high`, with `room` in view: the middle of
-- them, moved only as far as things from `least` to `greatest` need.
local function middle(low: number, high: number, least: number, greatest: number, room: number): number
	local half = room / 2
	return math.max(greatest - half, math.min((low + high) / 2, least + half))
end

-- How far round a weapon the bench looks at it from, in degrees, until a
-- player turns it: its left, a little to the front. That is the side a light
-- and a charm go on, and the one a player sees with it in their hands.
local FACING = 248

-- What a stage's camera sees at a metre: half as wide in the shape the scene
-- keeps (`.ww-scene`), a little inside its edges, and half as high, below the
-- buttons over its top corner.
local SEES = { math.tan(math.rad(12)) * 2.2 * 0.97, math.tan(math.rad(12)) * 0.78 }

-- Where a weapon's camera looks and from how far, `target, metres`: near
-- enough that the weapon takes most of the stage, and far enough that it
-- still fits with its longest parts on, whichever way it is turned. Nil when
-- the game doesn't say how big the weapon is.
local function stood_back(weapon, list, measure)
	local own = measure(weapon.look.object)
	if not own then
		return nil
	end
	-- Along the barrel and up, from where the weapon is held. A model's own
	-- front is where its barrel ends.
	local barrel = weapon.mounts and weapon.mounts.barrel
	local long = own.high[3] - own.low[3]
	local front = if barrel and barrel.at then math.min(barrel.at[3], own.high[3]) else own.low[3]
	local back = front + long
	local bare = { front, back, own.low[2], own.high[2] }
	local most = table.clone(bare)
	-- How far it reaches to a side, which a crossbow's bow does as far as it
	-- is long.
	local across = math.max(-own.low[1], own.high[1])
	for _, piece in list do
		local box = not piece.weapon and piece.thing.object and piece.place and measure(piece.thing.object)
		if box then
			local at, size = piece.place.at, piece.place.size
			local reach = (box.high[3] - box.low[3]) * size
			-- A part at an end of the weapon goes on from it; any other sits
			-- about its place.
			local first, last = at[3] - reach / 2, at[3] + reach / 2
			if at[3] < front + 0.15 * long then
				first, last = at[3] - reach, at[3]
			elseif at[3] > back - 0.15 * long then
				first, last = at[3], at[3] + reach
			end
			most = {
				math.min(most[1], first), math.max(most[2], last),
				math.min(most[3], at[2] + box.low[2] * size), math.max(most[4], at[2] + box.high[2] * size),
			}
			across = math.max(across, math.abs(at[1]) + math.max(-box.low[1], box.high[1]) * size)
		end
	end
	-- What reaches `half` from where the camera looks fits at this many metres,
	-- whichever way it is turned: its near end looks bigger than its middle.
	local function fits(half: number, sees: number): number
		return half * math.sqrt(1 + 1 / (sees * sees))
	end
	local metres = math.max(
		fits((bare[2] - bare[1]) / 2, SEES[1]) / 0.86, fits((bare[4] - bare[3]) / 2, SEES[2]) / 0.73,
		fits(math.sqrt(((most[2] - most[1]) / 2) ^ 2 + across * across), SEES[1]), fits((most[4] - most[3]) / 2, SEES[2]), 0.05
	)
	local round = metres / math.sqrt(1 + 1 / (SEES[1] * SEES[1]))
	return {
		0,
		middle(bare[3], bare[4], most[3], most[4], 2 * metres * SEES[2]),
		middle(bare[1], bare[2], most[1], most[2], 2 * math.sqrt(math.max(round * round - across * across, 0))),
	},
		metres
end

-- The colour the finish being worn gives what takes its `which` colour, `main`
-- or `second`.
local function tint_of(book, which)
	return (which == "main" or which == "second") and by_finish(book, function(finish)
		local colours = finish.colours or {}
		return colours[which] or colours.main
	end)
end

-- A weapon in 3D, turned by hand, wearing what the player is trying.
local function scene(book, weapon, at, index_of, place_of, look, limits, options)
	local out = {}
	local groups = { main = {}, second = {}, own = {} }
	local list = pieces(book, weapon, index_of, place_of)
	-- Where its camera stands is worked out where its models can be measured,
	-- and is otherwise where it stood when they last were.
	local stands
	if options.measure and weapon.look and weapon.look.object then
		local target, metres = stood_back(weapon, list, options.measure)
		stands = target and `{number(metres)}m {three(target)}`
	elseif not options.measure then
		stands = options.stood[weapon.id]
	end
	options.stands[weapon.id] = stands
	local metres, target = string.match(tostring(stands), "^([%d%.]+m) ([%d%.%- ]+)$")
	for _, piece in list do
		if piece.thing.object then
			local words = { `object="{safe(piece.thing.object)}"` }
			if piece.weapon then
				-- With nothing to say where to stand, the weapon alone does, so
				-- the view stays still while parts come and go.
				if not target then
					table.insert(words, "frame")
				end
				if piece.thing.second then
					-- The object inside it that takes the second colour is drawn
					-- on its own, in that colour.
					table.insert(words, 'children="none"')
					table.insert(groups.second, `<c-mesh object="{safe(piece.thing.second)}"{if target then "" else " frame"}></c-mesh>`)
				end
			end
			if #piece.when > 0 then
				table.insert(words, `v-if="{table.concat(piece.when, " && ")}"`)
			end
			local place = piece.place
			if place then
				table.insert(words, `position="{three(place.at)}"`)
				local turn = Mounts.degrees(place.turn)
				if math.abs(turn[1]) + math.abs(turn[2]) + math.abs(turn[3]) > 0.001 then
					table.insert(words, `rotation="{three(turn)}"`)
				end
				if math.abs(place.size - 1) > 0.0001 then
					table.insert(words, `scale="{number(place.size)}"`)
				end
			end
			table.insert(groups[piece.paint or "own"] or groups.own, `<c-mesh {table.concat(words, " ")}></c-mesh>`)
			limits.pieces += 1
		end
	end
	-- A light where the slot being worked on is, while it is empty.
	for _, slot in Rules.every_slot(book, weapon) do
		local mount = weapon.mounts and weapon.mounts[slot]
		if mount and mount.at then
			local index = index_of[slot]
			table.insert(groups.own,
				`<c-mesh geometry="sphere" silhouette="{look.accent}" scale="0.014" position="{three(mount.at)}" v-if="me.workshop.slot == {index} && {letter("view", index)} == '0'"></c-mesh>`)
		end
	end
	table.insert(out, `      <c-scene class="ww-scene" v-if="me.workshop.weapon == {at}" :camera-orbit="(local.turn ?? {FACING}) + 'deg 77deg {metres or "72%"}'"{if target then ` camera-target="{target}"` else ""} field-of-view="24deg"{if look.hard then ' style="image-rendering: pixelated"' else ""}>`)
	table.insert(out, `        <c-hemisphere-light sky-colour="#e8f0f7" ground-colour="#4a443c" intensity="0.6"></c-hemisphere-light>`)
	table.insert(out, `        <c-directional-light position="-3 4 2" intensity="1"></c-directional-light>`)
	table.insert(out, `        <c-directional-light position="3 1.5 -3" colour="{look.accent}" intensity="0.45"></c-directional-light>`)
	for _, which in { "main", "second", "own" } do
		if #groups[which] > 0 then
			local tint = tint_of(book, which)
			table.insert(out, if tint then `        <c-group :tint="{tint}">` else "        <c-group>")
			for _, line in groups[which] do
				table.insert(out, "          " .. line)
			end
			table.insert(out, "        </c-group>")
		end
	end
	table.insert(out, "      </c-scene>")
	return table.concat(out, "\n")
end

-- The room a flat game's stage has for a weapon with every part on, in ems.
local STAGE = { 31, 13 }

-- One thing in a flat game's stage, with its middle `x` ems right of the
-- stage's and `y` above it. A picture the workshop drew holds a row of views
-- (`side_on.luau`): the light and shade of the thing, laid here over where
-- each colour of a finish goes. Those are white shapes out of sight to the
-- left, of which only the shadow they cast, in the finish's colour, falls in
-- view, so every finish shows from the one picture.
local function laid(piece, x: number, y: number, scale: number)
	local thing = piece.thing
	local when = if #piece.when > 0 then ` v-if="{table.concat(piece.when, " && ")}"` else ""
	local source = safe(thing.picture)
	local wide, tall = (thing.wide or 0.3) * scale, (thing.tall or 0) * scale
	local at = `left: calc(50% + {number(x)}em); top: calc(50% - {number(y)}em); width: {number(wide)}em`
	if not thing.views then
		return `        <img class="ww-own" src="{source}"{when} style="{at}" alt="">`
	end
	local out = { `        <div class="ww-piece"{when} style="{at}; height: {number(tall)}em">` }
	local function view(place: number, left: number)
		return `<img src="{source}" style="left: {number(left)}em; top: {number(-place * tall)}em; width: {number(wide)}em; height: {number(thing.views * tall)}em" alt="">`
	end
	for place, colour in if piece.weapon then { "main", "second" } else { thing.paint or "second" } do
		table.insert(out, `          <i style="filter: drop-shadow({number(wide)}em 0 0 var(--ww-{colour}))">{view(place + 1, -wide)}</i>`)
	end
	table.insert(out, "          " .. view(1, 0))
	table.insert(out, "        </div>")
	return table.concat(out, "\n")
end

-- A flat game's weapon: its picture with its parts' pictures laid on it.
local function flat(book, weapon, at, index_of, place_of, look)
	local own = weapon.look or {}
	local shown = {}
	-- How far it reaches left, right, down and up from where it is held, bare
	-- and with the longest of its parts on.
	local bare, most = nil, { 0, 0, 0, 0 }
	for _, piece in pieces(book, weapon, index_of, place_of) do
		local thing, place = piece.thing, piece.place
		if thing.picture then
			local size = if place then place.size else 1
			local mid = thing.mid or { 0, 0 }
			local x = (if place then -place.at[3] else 0) + mid[1] * size
			local y = (if place then place.at[2] else 0) + mid[2] * size
			local wide, tall = (thing.wide or 0.3) * size / 2, (thing.tall or 0.3) * size / 2
			table.insert(shown, { piece = piece, x = x, y = y, size = size })
			if piece.weapon then
				bare = { x - wide, x + wide, y - tall, y + tall }
			end
			most = { math.min(most[1], x - wide), math.max(most[2], x + wide), math.min(most[3], y - tall), math.max(most[4], y + tall) }
		end
	end
	bare = bare or most
	-- Ems for a metre: the weapon takes most of the stage, and its longest
	-- parts still fit in it.
	local scale = math.min(
		20 / math.max(0.01, bare[2] - bare[1]), 9 / math.max(0.01, bare[4] - bare[3]),
		STAGE[1] / math.max(0.01, most[2] - most[1]), STAGE[2] / math.max(0.01, most[4] - most[3])
	)
	local cx = middle(bare[1], bare[2], most[1], most[2], STAGE[1] / scale)
	local cy = middle(bare[3], bare[4], most[3], most[4], STAGE[2] / scale)
	local style = shapes.style(own.shape and own.shape.style)
	local colours = {}
	for _, which in { "main", "second" } do
		local worn = by_finish(book, function(finish)
			local has = finish.colours or {}
			return has[which] or has.main
		end)
		table.insert(colours, `'--ww-{which}': {if worn then worn .. " || " else ""}'{style[which]}'`)
	end
	local out = {
		`      <div class="ww-flat{if look.hard or style.id == "pixel" then " ww-dots" else ""}" v-if="me.workshop.weapon == {at}" :style="\{ {table.concat(colours, ", ")} }">`,
	}
	local behind, front = {}, {}
	for _, one in shown do
		table.insert(
			if one.piece.slot and shapes.INSIDE[one.piece.slot] then behind else front,
			laid(one.piece, (one.x - cx) * scale, (one.y - cy) * scale, scale * one.size)
		)
	end
	for _, list in { behind, front } do
		for _, line in list do
			table.insert(out, line)
		end
	end
	table.insert(out, "      </div>")
	return table.concat(out, "\n")
end

-- The words under a card's name for each thing its letter can say.
local function marks(field, at, unlock, words)
	local mark = letter(field, at)
	local out = { `<span class="ww-mark" v-if="{mark} == 'o'">{words.on}</span>` }
	if words.swaps then
		table.insert(out, `<span class="ww-mark" v-if="{mark} == 's'">Takes another part off</span>`)
	end
	if words.needs then
		table.insert(out, `<span class="ww-mark" v-if="{mark} == 'n'">{words.needs}</span>`)
	end
	if unlock and unlock.level then
		table.insert(out, `<span class="ww-mark" v-if="{mark} == 'l'">Level {safe(Rules.plain(unlock.level))}</span>`)
	end
	if unlock and unlock.find then
		table.insert(out, `<span class="ww-mark" v-if="{mark} == 'k'">{safe(if type(unlock.find) == "string" then unlock.find else "Find it in the world")}</span>`)
	end
	return table.concat(out)
end

local function buy(field, at, word, thing, money)
	local price = thing.unlock and thing.unlock.price
	if not price or price <= 0 then
		return ""
	end
	return `<button class="ww-press ww-buy" v-if="{letter(field, at)} == 'p'" c-hold="0.5s" @confirm="{press(word, thing.number)}">Hold to buy: {safe(Rules.plain(price))}{if money ~= "" then " " .. safe(money) else ""}</button>`
end

local function needs_words(book, part)
	local first = part.needs and part.needs[1]
	local named = first and (book.part[first] or book.slot[first])
	return if named then `Needs {safe(named.name)}` else "Needs another part"
end

-- A flat game's picture on a card: the first of its views, the whole thing in
-- its own colours, or all of a picture of the game's own.
local function small(look)
	local source = safe(look.picture)
	if not look.views then
		return `<img class="ww-thumb ww-lit" src="{source}" alt="">`
	end
	local scale = math.min(4.9 / look.wide, 3.9 / look.tall)
	local wide, tall = number(look.wide * scale), look.tall * scale
	local dots = if look.shape and look.shape.style == "pixel" then " ww-dots" else ""
	return `<span class="ww-thumb ww-lit{dots}"><span class="ww-piece" style="left: 50%; top: 50%; width: {wide}em; height: {number(tall)}em">`
		.. `<img src="{source}" style="left: 0; top: 0; width: {wide}em; height: {number(tall * look.views)}em" alt=""></span></span>`
end

local function part_card(book, part, at, options, limits)
	local out = {}
	local mark = letter("cards", at)
	table.insert(out, `          <div class="ww-card" v-if="{mark} != 'z'" :data-s="{mark}">`)
	table.insert(out, `            <button class="ww-go" id="ww-part-{safe(part.id)}" @click="{press("fit", part.number)}" {rests("look", part.number)}>`)
	if part.look and part.look.object and not options.flat and limits.thumbs then
		local tint = tint_of(book, part.look.paint)
		table.insert(out, `              <c-model class="ww-thumb ww-lit" object="{safe(part.look.object)}" camera-orbit="235deg 68deg 96%"{if tint then ` :tint="{tint}"` else ""}></c-model>`)
	elseif part.look and part.look.picture and options.flat then
		table.insert(out, "              " .. small(part.look))
	end
	local chips = {}
	for k, chip in Rules.chips(part) do
		if k <= 4 then
			table.insert(chips, `<span{if chip.helps > 0 then ' class="ww-up"' elseif chip.helps < 0 then ' class="ww-down"' else ""}>{safe(chip.text)}</span>`)
		end
	end
	table.insert(out, `              <span class="ww-of"><span class="ww-called">{safe(part.name)}</span>`)
	if #chips > 0 then
		table.insert(out, `                <span class="ww-chips">{table.concat(chips)}</span>`)
	elseif part.about then
		table.insert(out, `                <span class="ww-chips">{safe(part.about)}</span>`)
	end
	table.insert(out, "                " .. marks("cards", at, part.unlock, {
		on = "On", swaps = part.blocks ~= nil or options.swaps[part.id], needs = part.needs and needs_words(book, part) or "Can't go on now",
	}))
	table.insert(out, "              </span></button>")
	local sold = buy("cards", at, "buy", part, options.money_name)
	if sold ~= "" then
		table.insert(out, "            " .. sold)
	end
	table.insert(out, "          </div>")
	return table.concat(out, "\n")
end

-- The parts something else in the kit can't sit with.
local function swapped(book)
	local out = {}
	for _, part in book.parts do
		for _, word in part.blocks or {} do
			for _, other in book.parts do
				if other.id == word or other.slot == word or (other.tags and table.find(other.tags, word)) then
					out[other.id] = true
				end
			end
		end
	end
	return out
end

local function empties(book, slot)
	-- A slot every weapon fills from the start is never left empty here.
	local uses, fills = 0, 0
	for _, weapon in book.weapons do
		if table.find(Rules.every_slot(book, weapon), slot.id) then
			uses += 1
			if weapon.starts and weapon.starts[slot.id] then
				fills += 1
			end
		end
	end
	return fills < uses
end

-- The options a screen was made with, kept in its first line so the screen
-- can be made again when the kit changes.
local KEPT = { "look", "colours", "font", "level", "money", "money_name", "flat", "stands" }
local OPTIONS = "<!-- weapon-workshop made with "

local function options_line(options)
	local kept = {}
	for _, name in KEPT do
		local value = options[name]
		if value ~= nil and value ~= "" and value ~= false and not (type(value) == "table" and next(value) == nil) then
			kept[name] = value
		end
	end
	-- One line, and without two dashes in a row, which a comment can't hold and
	-- no name or colour needs.
	local words = string.gsub(json.encode(kept), "\n%s*", " ")
	words = string.gsub(words, "%-%-+", "-")
	return OPTIONS .. words .. " -->"
end

--- `html` without the line that says what it was made with.
function screen.body(html: string): string
	local first, last = string.find(html, OPTIONS, 1, true)
	if not first then
		return html
	end
	local ends = string.find(html, "\n", last, true) or #html
	return string.sub(html, 1, first - 1) .. string.sub(html, ends + 1)
end

--- The game's bench screen, `{ html, options }`, or nil when it has none.
--- `game` is `studio/game.luau`. Colours somebody changed in the screen's own
--- `--ww-` list are among the options, so making it again keeps them.
function screen.find(game)
	local html = game.text(`screens/{screen.ID}.html`)
	if not html then
		return nil
	end
	local options = {}
	local _, starts = string.find(html, OPTIONS, 1, true)
	if starts then
		local ends = string.find(html, " -->", starts, true)
		local ok, read = pcall(json.decode, string.sub(html, starts + 1, (ends or 0) - 1))
		if ok and type(read) == "table" then
			options = read
		end
	end
	if not LOOKS[options.look] then
		options.look = "field"
	end
	local colours = if type(options.colours) == "table" then options.colours else {}
	local look = LOOKS[options.look]
	for name in look do
		if name ~= "name" and name ~= "family" and name ~= "font" and name ~= "caps" and name ~= "hard" then
			local value = string.match(html, `%-%-ww%-{name}: ([^;\n]+);`)
			if value and value ~= (colours[name] or look[name]) then
				colours[name] = value
			end
		end
	end
	options.colours = colours
	return { html = html, options = options }
end

--- The screen and its script for a kit. `options`: `look` (one of
--- `screen.LOOKS`), `colours` (any of a look's colours to put over it),
--- `font` (a family to set it in, `screen.GAME_FONT` for the game's own, or
--- none for the look's), `level` and `money` (what the player's object keeps them in, as
--- `component.field`), `money_name`, `flat` for a 2D game, and `measure`,
--- which gives the box an object is drawn in (`studio/sizes.luau`). Without
--- it each weapon's camera stands where `stands` says it stood before. Gives
--- `{ html, script, says }`.
function screen.make(book, options)
	local look = table.clone(LOOKS[options.look or "field"] or LOOKS.field)
	for name, value in options.colours or {} do
		look[name] = value
	end
	options = table.clone(options)
	options.swaps = swapped(book)

	local index_of, place_of, count = {}, {}, {}
	for index, slot in book.slots do
		index_of[slot.id] = index
	end
	for _, part in book.parts do
		count[part.slot] = (count[part.slot] or 0) + 1
		place_of[part.id] = Bench.letter(count[part.slot])
	end

	local limits = { pieces = 0, thumbs = true }
	local shown = 0
	for _, slot in book.slots do
		shown = math.max(shown, count[slot.id] or 0)
	end
	-- A screen draws 32 pictures of 3D things at once, and small ones are
	-- drawn for each part on the shelf.
	limits.thumbs = shown <= 24

	local out = {}
	local function add(line)
		table.insert(out, line)
	end
	options.stood, options.stands = if type(options.stands) == "table" then options.stands else {}, {}
	add("")
	options.money_name = options.money_name or ""
	add("<!-- Written by the Weapon workshop. Making it again writes over it: restyle it with the")
	add("     --ww- colours here, or change it freely and leave the plugin's button alone. -->")
	add("<style>")
	add("  .ww {")
	add("    " .. variables(look, options.font))
	add("  }")
	add(STYLE)
	local more = larger(look, options.font)
	if more then
		add(more)
	end
	add("</style>")
	add('<section class="ww" c-open-when="me.workshop.bench == 2" aria-label="Weapon workshop">')
	add('  <i c-every="1" @every="workshop_here()" v-if="!game.paused"></i>')
	add('  <i c-every="0.1" @every="close()" v-if="me.workshop.bench != 2"></i>')

	-- The top: what it is, and what the player has.
	add('  <header class="ww-top">')
	add('    <div class="ww-title">')
	for at, weapon in book.weapons do
		add(`      <div v-if="me.workshop.weapon == {at}"><p class="ww-kind">{safe(weapon.about or weapon.class or "Weapon")}</p><h1 class="ww-name">{safe(weapon.name)}</h1></div>`)
	end
	add("    </div>")
	if options.level then
		add(`    <p class="ww-have">Level <b>\{\{ number(me.{options.level}) }}</b></p>`)
	end
	if options.money then
		add(`    <p class="ww-have"><b>\{\{ number(me.{options.money}) }}</b>{if options.money_name ~= "" then " " .. safe(options.money_name) else ""}</p>`)
	end
	add(`    <button class="ww-press" @click="{press("close")}">Done</button>`)
	add("  </header>")

	add('  <div class="ww-main">')
	-- Left: the slots and what is on each.
	add('    <nav class="ww-slots" c-focus-group aria-label="Slots">')
	for index, slot in book.slots do
		local fit = letter("fit", index)
		add(`      <button class="ww-slot" id="ww-slot-{safe(slot.id)}" v-if="{fit} != '-'" :class="\{ 'ww-now': me.workshop.slot == {index} }" @click="{press("slot", index)}">`)
		add(`        <span class="ww-slot-name">{safe(slot.name)}</span>`)
		add('        <span class="ww-slot-part">')
		add(`          <span class="ww-none" v-if="{fit} == '0'">Empty</span>`)
		for _, part in book.parts do
			if part.slot == slot.id then
				add(`          <span v-if="{fit} == '{place_of[part.id]}'">{safe(part.name)}</span>`)
			end
		end
		add("        </span>")
		add("      </button>")
	end
	add("    </nav>")

	-- The middle: the weapon, and the shelf under it.
	add('    <div class="ww-middle">')
	add('      <div class="ww-stage">')
	for at, weapon in book.weapons do
		add(if options.flat then flat(book, weapon, at, index_of, place_of, look) else scene(book, weapon, at, index_of, place_of, look, limits, options))
	end
	if not options.flat then
		add(`        <input class="ww-turn" type="range" min="{FACING - 180}" max="{FACING + 180}" step="6" :value="local.turn ?? {FACING}" @change="turn()" aria-label="Turn the weapon">`)
	end
	add('        <div class="ww-steps">')
	add(`          <button class="ww-press" @click="{press("undo")}">Undo</button>`)
	add(`          <button class="ww-press" @click="{press("reset")}">As it came</button>`)
	add("        </div>")
	add("      </div>")
	add('      <p class="ww-word"><span class="ww-note" v-if="me.workshop.note">{{ me.workshop.note }}</span><span v-if="!me.workshop.note">{{ me.workshop.says }}</span></p>')
	add('      <div class="ww-tray ww-panel" c-tabs="shelf">')
	add('        <div class="ww-tabs">')
	add('          <button class="ww-tab" c-tab="parts">Parts</button>')
	if #book.finishes > 0 then
		add('          <button class="ww-tab" c-tab="finishes">Finishes</button>')
	end
	if #book.builds > 0 then
		add('          <button class="ww-tab" c-tab="builds">Ready-made</button>')
	end
	add("        </div>")
	add('        <div class="ww-shelf" c-tab-panel="parts" c-focus-group>')
	for index, slot in book.slots do
		add(`          <div class="ww-cards" v-if="me.workshop.slot == {index}">`)
		if empties(book, slot) then
			add(`          <div class="ww-card" v-if="{letter("fit", index)} != '0'"><button class="ww-go" id="ww-empty-{safe(slot.id)}" @click="{press("clear", index)}" {rests("look_off", index)}><span class="ww-of"><span class="ww-called">Leave empty</span><span class="ww-chips">Nothing on the {safe(string.lower(slot.name))}</span></span></button></div>`)
		end
		local at = 0
		for _, part in book.parts do
			if part.slot == slot.id then
				add(part_card(book, part, at, options, limits))
				at += 1
			end
		end
		add("          </div>")
	end
	add("        </div>")
	if #book.finishes > 0 then
		add('        <div class="ww-shelf" c-tab-panel="finishes" c-focus-group>')
		add('          <div class="ww-cards">')
		for at, finish in book.finishes do
			local mark = letter("marks", at - 1)
			local main = finish.colours and finish.colours.main or "#888888"
			local second = finish.colours and finish.colours.second or main
			add(`          <div class="ww-card ww-swatch" :data-s="{mark}"><button class="ww-go" id="ww-finish-{safe(finish.id)}" @click="{press("finish", finish.number)}" {rests("look_finish", finish.number)}>`)
			add(`            <span class="ww-dye" style="background: linear-gradient(135deg, {main} 58%, {second} 58%) no-repeat"></span>`)
			add(`            <span class="ww-of"><span class="ww-called">{safe(finish.name)}</span> {marks("marks", at - 1, finish.unlock, { on = "On" })}</span></button>`)
			local sold = buy("marks", at - 1, "buy_finish", finish, options.money_name)
			if sold ~= "" then
				add("            " .. sold)
			end
			add("          </div>")
		end
		add("          </div>")
		add("        </div>")
	end
	if #book.builds > 0 then
		add('        <div class="ww-shelf" c-tab-panel="builds" c-focus-group>')
		add('          <div class="ww-cards">')
		for at, build in book.builds do
			local mark = letter("marks", #book.finishes + at - 1)
			local names = {}
			for _, slot in book.slots do
				local part = build.parts and book.part[build.parts[slot.id]]
				if part then
					table.insert(names, part.name)
				end
			end
			add(`          <div class="ww-card" v-if="{mark} != 'z'" :data-s="{mark}"><button class="ww-go" id="ww-build-{safe(build.id)}" @click="{press("build", at)}" {rests("look_build", at)}>`)
			add(`            <span class="ww-of"><span class="ww-called">{safe(build.name)}</span><span class="ww-chips">{safe(build.about or table.concat(names, ", "))}</span>`)
			add(`            <span class="ww-mark" v-if="{mark} == 'o'">On</span><span class="ww-mark" v-if="{mark} == 'l' || {mark} == 'p' || {mark} == 'k'">Has a part you don't own yet</span></span></button></div>`)
		end
		add("          </div>")
		add("        </div>")
	end
	add("      </div>")
	add("    </div>")

	-- Right: how it shoots, now and with what the player is looking at.
	add('    <aside class="ww-facts ww-panel" aria-label="How it handles">')
	add('      <div class="ww-bars">')
	local rated = #book.ratings
	for k, rating in book.ratings do
		local now, next_one = two("bars", (k - 1) * 2), two("bars", (rated + k - 1) * 2)
		add(`      <div class="ww-bar"><span>{safe(rating.name)}</span><i><u :style="\{ width: min({now}, {next_one}) + '%' }"></u><u :class="\{ 'ww-more': {next_one} > {now}, 'ww-less': {next_one} < {now} }" :style="\{ left: min({now}, {next_one}) + '%', width: abs(({next_one}) - ({now})) + '%' }"></u></i><b>\{\{ {next_one} }}</b></div>`)
	end
	add("      </div>")
	add('      <div class="ww-sums">')
	for k, name in Bench.FACTS do
		local at = (k - 1) * 11
		local sign = letter("facts", at)
		add(`        <p class="ww-sum"><span>{safe(name)}</span><b :class="\{ 'ww-up': {sign} == '+', 'ww-down': {sign} == '-' }">\{\{ {run_of("facts", at + 6, 5)} }}{if Bench.COUNTED[k] == "" then "" else `<i>{Bench.COUNTED[k]}</i>`}</b></p>`)
	end
	add("      </div>")
	add('      <div class="ww-kick">')
	local points, dots = {}, {}
	for shot = 1, Bench.SPRAY do
		local at = 2 + (shot - 1) * 4
		local x, y = `6 + ({two("spray", at)}) * 0.88`, `94 - ({two("spray", at + 2)}) * 0.88`
		table.insert(points, `({x}) + ',' + ({y})`)
		table.insert(dots, `<circle :cx="{x}" :cy="{y}" r="{if shot == 1 then "4.4" else "3"}" fill="{if shot == 1 then "var(--ww-accent)" else "var(--ww-ink)"}"></circle>`)
	end
	add('        <svg viewBox="0 0 100 100" aria-label="Where ten shots climb to">')
	add(`          <polyline :points="{table.concat(points, " + ' ' + ")}" fill="none" stroke="var(--ww-soft)" stroke-width="1.6"></polyline>`)
	for _, dot in dots do
		add("          " .. dot)
	end
	add("        </svg>")
	add('        <div class="ww-share"><span>Its code</span><b>{{ me.workshop.code }}</b>')
	add(`          <input c-text="workshopcode" maxlength="40" placeholder="Try a code" @submit="workshop('code', local.text.workshopcode)" aria-label="Try a code"></div>`)
	add("      </div>")
	add("    </aside>")
	add("  </div>")
	add("</section>")

	out[1] = options_line(options)
	local html = table.concat(out, "\n") .. "\n"
	local says = {}
	if #html > screen.MOST then
		error(`This kit makes a screen of {math.ceil(#html / 1024)} KB and a game's screen holds {screen.MOST // 1024}. Take out weapons, parts or ready-made builds, or split it into two kits.`, 0)
	end
	if limits.pieces > 250 * #book.weapons then
		table.insert(says, "A weapon has more parts than one picture draws, so the last ones aren't shown on it.")
	end
	if not limits.thumbs then
		table.insert(says, "A slot has over 24 parts, so their cards have no small pictures.")
	end
	local script = table.concat({
		"// Written by the Weapon workshop: turns the weapon under the player's hand.",
		"export function turn(local, value) {",
		"  local.turn = value;",
		"}",
		"",
	}, "\n")
	return { html = html, script = script, says = says, look = look }
end

--------------------------------------------------------------------------------
-- The HUD's block
--------------------------------------------------------------------------------

--- What the HUD shows while the bench is shut: the prompt at a bench, a
--- line when something is found or bought, a scope, and a flat weapon's
--- rounds.
function screen.hud(options)
	local look = table.clone(LOOKS[options.look or "field"] or LOOKS.field)
	for name, value in options.colours or {} do
		look[name] = value
	end
	local family = FAMILIES[options.font or look.family] or {}
	local out = {
		screen.START,
		"<style>",
		"  .ww-hud {",
		"    " .. variables(look, options.font),
		`    position: absolute; inset: 0; font-size: {number(2.45 * (family.size or 1))}vh; line-height: 1.2; color: var(--ww-ink);`,
		"  }",
		"  .ww-tip { position: absolute; left: 50%; bottom: 22vh; transform: translateX(-50%); display: flex; gap: 0.6em; align-items: center;",
		"    padding: 0.5em 0.9em; font-weight: var(--ww-bold); background: var(--ww-panel); border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); }",
		"  .ww-hud b { font-weight: var(--ww-bold); }",
		"  .ww-key { padding: 0.1em 0.55em; background: var(--ww-accent); color: var(--ww-on); border-radius: var(--ww-round); }",
		"  .ww-says { bottom: 30vh; }",
	}
	if options.scope then
		table.insert(out, "  .ww-scope { position: absolute; inset: 0; background: radial-gradient(circle at 50% 50%, #0000 40vh, #000 41.5vh); }")
		table.insert(out, "  .ww-scope svg { position: absolute; left: 50%; top: 50%; width: 84vh; height: 84vh; transform: translate(-50%, -50%); }")
	end
	if options.flat then
		table.insert(out, "  .ww-rounds { position: absolute; right: 5vw; bottom: 5vh; padding: 0.4em 0.9em; font-weight: var(--ww-bold); background: var(--ww-panel);")
		table.insert(out, "    border: var(--ww-line) solid var(--ww-edge); border-radius: var(--ww-round); }")
		table.insert(out, "  .ww-rounds b { font-size: 1.7em; }")
	end
	table.insert(out, "</style>")
	table.insert(out, '<div class="ww-hud">')
	table.insert(out, `  <p class="ww-tip" v-if="me.workshop.bench == 1 && me.workshop.aim == 0"><span class="ww-key">\{\{ settings.control_labels.workshop }}</span>Work on your weapon</p>`)
	table.insert(out, `  <p class="ww-tip ww-says" v-if="me.workshop.bench != 2 && me.workshop.says">\{\{ me.workshop.says }}</p>`)
	if options.scope then
		table.insert(out, '  <div class="ww-scope" v-if="me.workshop.scope"><svg viewBox="0 0 200 200"><circle cx="100" cy="100" r="98" fill="none" stroke="#000" stroke-width="4"></circle><path d="M100 4V92M100 108V196M4 100H92M108 100H196" stroke="#000" stroke-width="1.1" fill="none"></path><path d="M100 120h8M100 135h6M100 150h4" stroke="#000" stroke-width="0.9"></path><circle cx="100" cy="100" r="1.2" fill="#e8352b"></circle></svg></div>')
	end
	if options.flat then
		table.insert(out, `  <p class="ww-rounds" v-if="me.workshop_blaster.holds > 0"><b>\{\{ me.workshop_blaster.loaded }}</b> / \{\{ me.workshop_blaster.holds }}</p>`)
	end
	table.insert(out, "</div>")
	table.insert(out, screen.STOP)
	return table.concat(out, "\n")
end

--- `hud` with the block put in, or in place of the one it has.
function screen.with_block(hud, block)
	if not hud or string.match(hud, "^%s*$") then
		return block .. "\n"
	end
	local first, first_ends = string.find(hud, screen.START, 1, true)
	local last, last_ends = string.find(hud, screen.STOP, 1, true)
	if not first and not last then
		return string.gsub(hud, "%s*$", "") .. "\n\n" .. block .. "\n"
	end
	if not first or not last or last < first or string.find(hud, screen.START, first_ends + 1, true) or string.find(hud, screen.STOP, last_ends + 1, true) then
		error("The HUD has half of the workshop's block, or two of them. Leave one whole block, from its first marker to its last, and try again.", 0)
	end
	return string.sub(hud, 1, first - 1) .. block .. string.sub(hud, last_ends + 1)
end

--- `hud` without the block.
function screen.without_block(hud)
	local first = string.find(hud or "", screen.START, 1, true)
	local last, ends = string.find(hud or "", screen.STOP, 1, true)
	if first and last and first < last then
		return (string.gsub(string.sub(hud, 1, first - 1), "%s*$", "\n")) .. string.sub(hud, ends + 1)
	end
	return hud
end

return screen
