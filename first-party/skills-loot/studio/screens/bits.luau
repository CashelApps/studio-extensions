-- Pieces of markup every generated screen is made of. Each answers text to
-- put in a screen's file.
local util = require("../util")
local Icons = require("./icons")
local Rules = require("../../game/rules")

local Bits = {}

-- What joins a run of generated elements: each stands on its own line, so
-- no line of a screen is too long for a tool to read back.
Bits.NEXT = "\n"

-- The longest expression a screen reads, with room to spare.
local LONGEST = 1900

-- Puts values into markup: `$(name)` becomes `values.name`.
function Bits.fill(text: string, values): string
	return (string.gsub(text, "%$%(([%w_]+)%)", function(name)
		local value = values[name]
		if value == nil then
			error(`the screens' markup asks for {name}, which nothing gives`)
		end
		return tostring(value)
	end))
end

-- Words as markup shows them, whatever is in them.
function Bits.words(text: string): string
	text = string.gsub(text, "[&<>\"]", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" })
	-- Two braces would start a value.
	return (string.gsub(text, "{{", "{ {"))
end

-- A value as an expression writes it: a number, or an id in quotes.
local function literal(value): string
	return if type(value) == "number" then tostring(value) else `'{value}'`
end

-- `what == 1 || what == 4`, in as many expressions as it takes.
local function either(what: string, values): { string }
	local out, line = {}, ""
	for _, value in values do
		local one = `{what} == {literal(value)}`
		if #line + #one + 4 > LONGEST then
			table.insert(out, line)
			line = ""
		end
		line = if line == "" then one else line .. " || " .. one
	end
	if line ~= "" then
		table.insert(out, line)
	end
	return out
end

-- Elements of which the first that fits is shown: `rows` are
-- `{ values, tag, inside, more }`. `first` is a condition and element that
-- come before them all, and `last` an element shown when none fits.
function Bits.choose(what: string, rows, last: string?, before: { string }?): string
	local out = {}
	local word = "v-if"
	for _, made in before or {} do
		table.insert(out, (string.gsub(made, "v%-if=", word .. "=", 1)))
		word = "v-else-if"
	end
	for _, row in rows do
		for _, said in either(what, row.values) do
			table.insert(out, row.draw(`{word}="{said}"`))
			word = "v-else-if"
		end
	end
	if last then
		table.insert(out, if word == "v-if" then last else (string.gsub(last, "^<(%a+)", "<%1 v-else", 1)))
	end
	return table.concat(out, Bits.NEXT)
end

-- One entry of the book drawn: its own picture, else the drawing called
-- `drawn`, in the colour of `class`.
function Bits.icon(entry, drawn: string, class: string?, more: string?): string
	if util.given(entry.picture) then
		return `<img class="rpg-pic" src="{entry.picture}" alt=""{if more then " " .. more else ""}>`
	end
	return Icons.svg(drawn, class, more)
end

-- The drawing of the entry whose `key` is what an expression says, or its
-- picture. Entries with the same drawing share one. `picture` is an
-- expression for a picture to show instead when there is one.
function Bits.icons(what: string, entries, key: string, icon_of, last: string?, picture: string?): string
	local order, by = {}, {}
	for _, entry in entries do
		local name = icon_of(entry)
		local as = if util.given(entry.picture) then "=" .. entry.picture else name
		if not by[as] then
			by[as] = { entry = entry, name = name, values = {} }
			table.insert(order, as)
		end
		table.insert(by[as].values, entry[key])
	end
	local rows = {}
	for _, as in order do
		local one = by[as]
		table.insert(rows, {
			values = one.values,
			draw = function(when)
				return Bits.icon(one.entry, one.name, nil, when)
			end,
		})
	end
	local before = nil
	if picture then
		before = { `<img class="rpg-pic" v-if="{picture}" :src="{picture}" alt="">` }
	end
	return Bits.choose(what, rows, last and Icons.svg(last), before)
end

-- The words of the entry whose `key` is what an expression says, such as
-- its name.
function Bits.said(what: string, entries, key: string, say): string
	local rows = {}
	for _, entry in entries do
		table.insert(rows, {
			values = { entry[key] },
			draw = function(when)
				return `<template {when}>{Bits.words(say(entry))}</template>`
			end,
		})
	end
	return Bits.choose(what, rows)
end

-- A list an expression reads by number from 0, with `or_` where the book
-- has no entry of that number.
function Bits.by_number(entries, or_, say): string
	local most = 0
	for _, entry in entries do
		most = math.max(most, entry.n)
	end
	local out = table.create(most + 1, or_)
	for _, entry in entries do
		out[entry.n + 1] = say(entry)
	end
	for i, value in out do
		out[i] = tostring(value)
	end
	return `[{table.concat(out, ",")}]`
end

-- `#rrggbb` made darker or lighter: 0 is black, 1 as it is, 2 white.
function Bits.shade(hex: string, by: number): string
	local out = "#"
	for at = 2, 6, 2 do
		local c = tonumber(string.sub(hex, at, at + 1), 16) or 0
		c = if by <= 1 then c * by else c + (255 - c) * (by - 1)
		out ..= string.format("%02x", math.clamp(math.floor(c + 0.5), 0, 255))
	end
	return out
end

-- The deep end of a bar's or a globe's colour. A yellow made darker alone
-- turns to olive, so it leans to amber as it darkens, as gold does.
function Bits.deep(hex: string): string
	local function part(at: number): number
		return tonumber(string.sub(hex, at, at + 1), 16) or 0
	end
	local r, g, b = part(2), part(4), part(6)
	local gold = if r >= g then math.max(0, g - b) / 255 * math.min(1, g / math.max(1, r) + 0.2) else 0
	local by = 0.42 + 0.3 * gold
	return string.format("#%02x%02x%02x", math.floor(r * by + 0.5), math.floor(g * by * (1 - 0.4 * gold) + 0.5), math.floor(b * by + 0.5))
end

-- `#rrggbb` as `rgba(...)`.
function Bits.clear(hex: string, alpha: number): string
	return `rgba({tonumber(string.sub(hex, 2, 3), 16)}, {tonumber(string.sub(hex, 4, 5), 16)}, {tonumber(string.sub(hex, 6, 7), 16)}, {alpha})`
end

-- The ability that gives a lasting effect, whose colour and drawing it
-- wears, or nil for one an item gives.
function Bits.gives_effect(B, id: string)
	for _, ability in B.abilities do
		if ability.effect == id then
			return ability
		end
	end
	return nil
end

-- The part of the style sheet the book makes: a class for each rarity's,
-- item's, ability's, effect's, class's, stat's and tree's colour.
function Bits.colours(B, look): string
	local out = {}
	local function add(line)
		table.insert(out, line)
	end
	for _, rarity in B.rarities do
		add(`.rpg .r{rarity.n} \{ --r: {rarity.colour}; --r-a: {Bits.clear(rarity.colour, 0.42)}; }`)
	end
	for _, item in B.items do
		add(`.rpg .i-{item.id} \{ --c: {item.colour}; }`)
	end
	for _, ability in B.abilities do
		add(`.rpg .a{ability.n} \{ --c: {ability.colour}; }`)
	end
	for _, effect in Rules.effects(B) do
		local from = Bits.gives_effect(B, effect.id)
		add(`.rpg .e{effect.n} \{ --c: {if from then from.colour else "#d8c08a"}; }`)
	end
	for _, class in B.classes do
		add(`.rpg .k{class.n} \{ --c: {class.colour}; }`)
	end
	for _, stat in B.stats do
		add(`.rpg .s-{stat.id} \{ --c: {stat.colour}; --c-deep: {Bits.deep(stat.colour)}; }`)
	end
	for _, tree in B.trees do
		add(`.rpg .t-{tree.id} \{ --c: {tree.colour}; }`)
	end
	return table.concat(out, "\n")
end

-- The most a screen shows health or a bar out of: what every stat that
-- drives it adds up to, `share` percent of it, from 1 to `cap` as the game
-- keeps it. Nil when no stat does.
function Bits.driven(B, drive: string, bar: string?, cap: number, share: number?): string?
	local parts = {}
	for _, stat in B.stats do
		if stat.drives == drive and (bar == nil or stat.bar == bar) then
			table.insert(parts, `me.stats.{stat.id}`)
		end
	end
	if #parts == 0 then
		return nil
	end
	local sum = table.concat(parts, " + ")
	if share and share ~= 100 then
		sum = `({sum}) * {share / 100}`
	end
	return `clamp(round({sum}), 1, {cap})`
end

-- The stat whose colour a bar wears.
function Bits.stat_of(B, drive: string, bar: string?)
	for _, stat in B.stats do
		if stat.drives == drive and (bar == nil or stat.bar == bar) then
			return stat
		end
	end
	return nil
end

-- The close button's cross.
Bits.CROSS = `<svg viewBox="0 0 20 20"><path d="M3 3 17 17M17 3 3 17"/></svg>`

-- The seconds between two ticks of the game, as an expression.
Bits.TICK = "game.seconds / max(1, game.tick)"

Bits.keys = util.keys

return Bits
