-- Writes the plugin's screens into a game: a block on its HUD, the hero,
-- skills, chest and class screens, and the style sheet they share. What
-- the plugin wrote stands between two marks with a sum of it, so writing
-- again replaces it, keeps whatever stands outside the marks, and leaves
-- alone a screen somebody changed by hand or wrote themselves.
local json = require("../json")
local util = require("../util")
local game = require("../game")
local Things = require("../things")
local Rules = require("../../game/rules")
local Bits = require("./bits")
local Icons = require("./icons")
local Looks = require("./looks")
local Hud = require("./hud")
local Hero = require("./hero")
local Skills = require("./skills")
local Chest = require("./chest")
local Class = require("./class")

local Write = {}

-- How each kind of file says a comment.
local COMMENTS = {
	css = { "/* ", " */" },
	html = { "<!-- ", " -->" },
	js = { "// ", "" },
}

-- The longest a screen's own file may be, and its script.
local MOST = { css = 256 * 1024, html = 256 * 1024, js = 64 * 1024 }

-- A short number for a text, to tell whether somebody changed it since.
local function sum_of(text: string): string
	local a, b = 1, 0
	for at = 1, #text, 4096 do
		for _, byte in { string.byte(text, at, math.min(#text, at + 4095)) } do
			a = (a + byte) % 65521
			b = (b + a) % 65521
		end
	end
	return string.format("%04x%04x", b, a)
end

local function marks(kind: string, more: string?): (string, string)
	local open, shut = COMMENTS[kind][1], COMMENTS[kind][2]
	return `{open}skills-loot{if more then " " .. more else ""}`, `{open}/skills-loot{shut}`
end

-- The marked block in a file: what comes before it, the words of its first
-- mark, what it holds and what comes after. Nil when there is none.
local function split(text: string, kind: string)
	local open, stop = marks(kind)
	local first = string.find(text, open .. " ", 1, true)
	if not first then
		return nil
	end
	local ends = string.find(text, "\n", first, true)
	local last, after = string.find(text, stop, ends or first, true)
	if not ends or not last then
		return nil
	end
	local words = string.sub(text, first + #open + 1, ends - 1)
	local shut = COMMENTS[kind][2]
	if shut ~= "" then
		words = string.sub(words, 1, #words - #shut)
	end
	return {
		before = string.sub(text, 1, first - 1),
		words = words,
		holds = string.sub(text, ends + 1, last - 2),
		after = string.sub(text, after + 1),
	}
end

-- A file with its marked block as `holds`, or nil when somebody changed the
-- block by hand, or wrote the file without one, and `redo` isn't set.
-- `joins` is for a file the game may have of its own, such as its HUD: the
-- block goes at its end.
local function marked(old: string?, kind: string, holds: string, about: string?, redo: boolean, joins: string?): string?
	local there = if old then split(old, kind) else nil
	local own = old ~= nil and string.match(old, "%S") ~= nil and not there
	if there and not redo then
		local was = string.match(there.words, "^sum=(%x+)")
		if was and was ~= sum_of(there.holds) then
			return nil
		end
	elseif own and not redo and joins ~= "now" then
		return nil
	end
	local open, stop = marks(kind, `sum={sum_of(holds)}{if about then " " .. about else ""}`)
	local block = `{open}{COMMENTS[kind][2]}\n{holds}\n{stop}`
	if there then
		return there.before .. block .. there.after
	elseif old and own and joins then
		return (string.gsub(old, "%s+$", "")) .. "\n\n" .. block .. "\n"
	end
	return block .. "\n"
end

-- What the screens were last written with, kept in the style sheet's first
-- mark: the look, the parts of the HUD left out and the game's own values.
function Write.last()
	local theme = if game.has_file("screens/theme.css") then game.read_whole("screens/theme.css") else nil
	local there = if theme then split(theme, "css") else nil
	if not there then
		return nil
	end
	local kept = string.match(there.words, "^sum=%x+ (.+)$")
	local ok, how = pcall(json.decode, kept or "")
	return if ok and type(how) == "table" then how else nil
end

-- A key nothing in the game uses, as an `accesskey` says it.
local function free_key(wants: { string }): string?
	local inputs = game.main().inputs
	local taken = {}
	for _, input in if type(inputs) == "table" then inputs else {} do
		for _, binding in (type(input) == "table" and input.bindings) or {} do
			taken[string.gsub(binding, "^key:", "")] = true
		end
	end
	for _, key in wants do
		if not taken[key] then
			return key
		end
	end
	return nil
end

-- What the screens need to know of the game: its hero, their pack, bars and
-- slots.
function Write.facts(B, hero, look, how)
	local function settings(kind: string)
		local _, one = game.behaviour_of(hero, kind)
		return if one then one.settings else {}
	end
	local pack, abilities, levels, health = settings("pack"), settings(Things.ABILITIES), settings(Things.LEVELS), settings("health")
	local parts = {}
	for _, part in Hud.PARTS do
		parts[part[1]] = not util.holds(how.leave, part[1])
	end
	local bars, casts = {}, false
	for _, bar in Rules.bars(B) do
		local stat = Bits.stat_of(B, "max_bar", bar) or Bits.stat_of(B, "bar_regen", bar)
		bars[bar] = {
			most = Bits.driven(B, "max_bar", bar, 1000000) or "100",
			class = `s-{stat.id}`,
			name = Bits.words(stat.name),
		}
	end
	for _, ability in B.abilities do
		casts = casts or ability.cast > 0
	end
	local effects = {}
	for _, effect in Rules.effects(B) do
		local from = Bits.gives_effect(B, effect.id)
		table.insert(effects, { n = effect.n, icon = if from then Icons.of_ability(from) else "star", picture = if from then from.picture else nil })
	end
	local worn = {}
	for word in string.gmatch(pack.worn or table.concat(Things.worn(B), ","), "[%w_]+") do
		table.insert(worn, word)
	end
	local stat = Bits.stat_of(B, "max_health")
	local coin = nil
	for _, item in B.items do
		if not coin and item.kind == "coin" then
			coin = item
		end
	end
	local hero_key, skills_key = free_key({ "i", "b", "tab", "u", "f2" }), free_key({ "k", "n", "l", "o", "f3" })
	local hero_pad, skills_pad = free_key({ "pad:select", "pad:down", "pad:left" }), free_key({ "pad:right", "pad:left", "pad:right_stick" })
	local function both(key: string?, pad: string?): string
		return table.concat({ key or "", pad or "" }, if key and pad then " " else "")
	end
	return {
		B = B,
		flat = game.flat(),
		look = look,
		parts = parts,
		corner = how.corner or Hud.CORNERS[1],
		lift = how.lift or 0,
		over = "2.2",
		hero = hero.id,
		worn = worn,
		uses = { "food", "drink", "medicine" },
		slots = if game.behaviour_of(hero, Things.ABILITIES) then abilities.slots or 4 else 0,
		keys = abilities.keys or "skill_",
		abilities = B.abilities,
		casts = casts,
		effects = effects,
		resets = levels.resets ~= false,
		picks = not util.given(levels.class),
		-- A game nobody gets hurt in has no health to show.
		health = if not Rules.peaceful(B) or game.behaviour_of(hero, "health")
			then {
				most = (if stat then Bits.driven(B, "max_health", nil, 999, levels.tough) else nil) or tostring(health.most or 100),
				class = if stat then `s-{stat.id}` else "rpg-hp",
			}
			else nil,
		bars = bars,
		coin = coin,
		controls = {
			hero_key = hero_key,
			skills_key = skills_key,
			hero = both(hero_key, hero_pad),
			skills = both(skills_key, skills_pad),
			hero_here = both(hero_key, hero_pad),
			skills_here = both(skills_key, skills_pad),
			eat = pack.eat or "eat",
			wear = pack.wear or "wear",
			drop = pack.drop or "drop",
		},
	}
end

--- The font families the look names that the game has no font for. Without
--- a font no words draw at all, so a tool that writes the screens says so.
function Write.fonts(how): ({ string }, string?)
	local missing = Looks.missing(Looks.made(how.look or Looks.IDS[1], how.own), game.main().assets)
	if #missing == 0 then
		return missing, nil
	end
	return missing, `The screens' words are in {util.listed(missing)}, and the game has no font for {if #missing == 1 then "it" else "them"} yet: add {if #missing == 1 then "it" else "each"} with add_game_font.`
end

--- Adds the edits that write every screen. `how` holds `look`, `own` (the
--- look's own values), `leave` (HUD parts left out), `corner` (where the
--- buttons sit), `lift` (how far up the gauges do) and `redo` (whether a
--- screen changed by hand is written again). Answers the screens written
--- and those left as somebody made them.
function Write.edits(edits, B, hero, how): ({ string }, { string })
	local look = Looks.made(how.look or Looks.IDS[1], how.own)
	Icons.use(look.pixels)
	local S = Write.facts(B, hero, look, how)
	local wrote, left = {}, {}
	-- The HUD and the style sheet may be there before the plugin's screens
	-- are. Once they have been written, one without the plugin's block is
	-- one somebody took it out of.
	local joins = if Write.last() then "again" else "now"
	local function put(screen: string, kind: string, holds: string, about: string?)
		local path = `screens/{screen}.{kind}`
		if #holds > MOST[kind] - 1024 then
			error(`The book is too big for the {screen} screen: it comes to {#holds // 1024} KB and a screen holds {MOST[kind] // 1024}. Take some items or skills out of the book, or split it.`, 0)
		end
		local old = if game.has_file(path) then game.read_whole(path) else nil
		local text = marked(old, kind, holds, about, how.redo == true, if screen == "hud" or screen == "theme" then joins else nil)
		if not text then
			if not table.find(left, screen) then
				table.insert(left, screen)
			end
		elseif text ~= old then
			if kind == "js" then
				table.insert(edits, { edit = "replace_screen_script", screen = screen, source = text })
			else
				table.insert(edits, { edit = "replace_screen", screen = screen, source = text })
			end
			if not table.find(wrote, screen) then
				table.insert(wrote, screen)
			end
		end
	end
	local kept = { look = look.id }
	if how.own and next(how.own) ~= nil then
		kept.own = how.own
	end
	if how.leave and #how.leave > 0 then
		kept.leave = json.list(how.leave)
	end
	if how.corner and how.corner ~= Hud.CORNERS[1] then
		kept.corner = how.corner
	end
	if how.lift and how.lift > 0 then
		kept.lift = how.lift
	end
	put("theme", "css", Looks.sheet(look) .. "\n" .. Bits.colours(B, look), json.encode(kept))
	put("hud", "html", Hud.markup(S))
	local function screen(id: string, markup: string?, script: string?)
		if markup then
			put(id, "html", markup)
			if script then
				put(id, "js", script)
			end
		end
	end
	screen("rpg_hero", Hero.markup(S))
	if #B.skills > 0 then
		screen("rpg_skills", Skills.markup(S))
	end
	screen("rpg_chest", Chest.markup(S))
	if S.picks then
		screen("rpg_class", Class.markup(S))
	end
	return wrote, left
end

return Write
