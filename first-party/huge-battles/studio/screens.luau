-- Puts the battle's screens in the game's HUD, as one marked block that a
-- later press replaces and that leaves the rest of the HUD alone. The block
-- holds the armies' names, the kinds and how big the field is, so a tool
-- that changes those writes it again (`Screens.refresh`).
local Army = require("./army")
local Book = require("game/book")
local Hud = require("./hud")
local Scene = require("./scene")

local Screens = {}

Screens.LOOKS = Hud.LOOK_ORDER

-- More of the player's regiments than this get small cards, and more in
-- the battle than this get no signs over them: a screen holds 32.
local SMALL, SIGNS = 10, 30

-- The parts that can be left out.
local PARTS = { "map", "signs", "pace", "begin" }

-- Where the marked block is in a HUD, or nil when it has none, and whether
-- its marks are in pieces.
local function marks(hud: string): (number?, number?, boolean)
	local first = string.find(hud, Hud.START, 1, true)
	local last, stop = string.find(hud, Hud.STOP, 1, true)
	if not first and not last then
		return nil, nil, false
	end
	local broken = not first or not last or last < first or string.find(hud, Hud.START, first + 1, true) ~= nil or string.find(hud, Hud.STOP, last + 1, true) ~= nil
	return first, stop, broken
end

local function found(hud: string): (number?, number?)
	local first, stop, broken = marks(hud)
	if broken then
		error("The HUD has only part of the battle's screens, or has them twice. Leave one pair of its huge-battles:battle marks, then try again. Nothing changed.", 0)
	end
	return first, stop
end

-- A number that any change to the text changes.
local function sum(text: string): string
	local out = #text
	for i = 1, #text, 6 do
		local a, b, c, d, e, f = string.byte(text, i, i + 5)
		out = (out * 33 + a + (b or 0) * 0x100 + (c or 0) * 0x10000 + (d or 0) * 0x1000000 + (e or 0) * 0x100000000 + (f or 0) * 0x10000000000) % 4294967291
	end
	return string.format("%x", out)
end

-- The block with a line under its first mark that says how it was made, so
-- it can be made again: its look, the parts left out, and its own sum.
local function noted(block: string, look: string, parts): string
	local out = {}
	for _, part in PARTS do
		if parts[part] == false then
			table.insert(out, part)
		end
	end
	local without = if #out > 0 then ` without {table.concat(out, ", ")}` else ""
	return `{Hud.START}\n<!-- {look}{without}; {sum(block)} -->{string.sub(block, #Hud.START + 1)}`
end

-- How the block in the HUD was made: its look, which parts are on, and
-- whether it is still as it was written. Nil when it doesn't say.
local function made(block: string): (string?, { [string]: boolean }?, boolean)
	local _, stop, look, without, was = string.find(block, "^\n<!%-%- ([%w_]+)([^;\n]*); (%x+) %-%->", #Hud.START + 1)
	if not stop or not Hud.LOOKS[look] then
		return nil, nil, false
	end
	local parts = {}
	for _, part in PARTS do
		parts[part] = string.find(without, part, 1, true) == nil
	end
	return look, parts, sum(Hud.START .. string.sub(block, stop + 1)) == was
end

function Screens.has(): boolean
	local hud = Scene.hud()
	return hud ~= nil and string.find(hud, Hud.START, 1, true) ~= nil
end

-- What to say when the game has no font, or nil when it has one. A screen
-- draws no words at all in a game with none.
function Screens.wordless(): string?
	local fonts = studio.query_game({ ask = "text", text = '"kind": "font"', limit = 1 })
	return if (fonts.matches or 0) == 0 then "This game has no font yet, and without one its screens draw no words. Add any font to the game." else nil
end

-- Takes the battle's screens out of the HUD and leaves the rest. Answers
-- whether there were any.
function Screens.take(edits): boolean
	local hud = Scene.hud()
	if not hud then
		return false
	end
	local first, stop = found(hud)
	if not first then
		return false
	end
	local before = string.gsub(string.sub(hud, 1, first - 1), "%s+$", "")
	local after = string.gsub(string.sub(hud, stop :: number + 1), "^%s+", "")
	table.insert(edits, {
		edit = "replace_screen", screen = "hud", source = before .. (if before ~= "" and after ~= "" then "\n\n" else "") .. after .. "\n",
	})
	return true
end

-- The armies in the battle, in order, as the screens name them.
local function armies(model)
	local out, had = {}, {}
	local s = model.battle.s
	for _, r in model.regiments do
		had[r.s.army] = true
	end
	for army = 1, Army.MOST do
		if had[army] then
			table.insert(out, { army = army, side = s[`side_{army}`], name = Army.name(model, army) })
		end
	end
	return out
end

-- What one level's part of the screens is made from.
local function said_of(model, on: { [string]: boolean })
	local commander = model.commanders[1]
	local kinds, shoots, forms = {}, {}, {}
	local field_x, field_z, half = 0, 0, 0
	local x1, x2, z1, z2 = 1e9, -1e9, 1e9, -1e9
	local mine, high = 0, 0
	for _, r in model.regiments do
		x1, x2 = math.min(x1, r.x), math.max(x2, r.x)
		z1, z2 = math.min(z1, r.z), math.max(z2, r.z)
		if commander and r.s.army == commander.s.army then
			mine += 1
		end
		if model.three_d then
			high = math.max(high, if Army.sort_of(model, r.s.kind) == "soldier" then 4.6 else 5.4)
		end
	end
	if x1 <= x2 then
		field_x, field_z = (x1 + x2) / 2, (z1 + z2) / 2
		-- Room round the outermost regiments for them to move in.
		half = math.max(x2 - x1, z2 - z1) / 2 * 1.25 + 20
	end
	-- The book's order is the battle's own: a card's picture is found by it.
	for i, name in model.kind_order do
		kinds[i] = name
		shoots[i] = model.kinds[name].range > 0
	end
	for i, name in model.form_order do
		forms[i] = name
	end
	return {
		scene = model.scene,
		title = Scene.name(model.scene),
		stages = #Scene.all() > 1,
		battle = model.battle.object,
		commander = commander and commander.object,
		army = commander and commander.s.army or 0,
		armies = armies(model),
		kinds = kinds,
		shoots = shoots,
		formations = forms,
		pins = on.signs and #model.regiments <= SIGNS,
		pin_height = high,
		map = if on.map then { x = field_x, z = field_z, half = half } else nil,
		pace = on.pace and model.battle.s.players_pace,
		begin = on.begin and model.battle.s.starts == "on_begin",
		small = mine > SMALL,
	}
end

-- Adds the edit that puts the screens in, for `model`'s battle and those of
-- every other level. `parts` turns some off: `map`, `signs`, `pace` and
-- `begin`. What isn't said stays as the HUD has it, and new screens are plain
-- with every part on. Answers whether the HUD changes, whether it had them
-- before, and their look.
function Screens.put(model, look: string?, parts, edits): (boolean, boolean, string)
	local hud = Scene.hud()
	local first, stop
	if hud then
		first, stop = found(hud)
	end
	local had_look, had_parts
	if hud and first then
		had_look, had_parts = made(string.sub(hud, first, stop :: number))
	end
	local style = look or had_look or "plain"
	local on = {}
	for _, part in PARTS do
		on[part] = if parts[part] ~= nil then parts[part] else had_parts == nil or had_parts[part]
	end
	local levels = Army.others(model, function(other)
		Army.need_read(other)
		return other.battle ~= nil and #other.regiments > 0
	end)
	table.sort(levels, function(a, b)
		return (a.level or 0) < (b.level or 0)
	end)
	for i, level in levels do
		levels[i] = said_of(level, on)
	end
	local block = Hud.block(Hud.LOOKS[style], levels)
	block = noted(block, style, on)
	local source
	if not hud or not string.find(hud, "%S") then
		source = block .. "\n"
	elseif first then
		source = string.sub(hud, 1, first - 1) .. block .. string.sub(hud, stop :: number + 1)
	else
		source = hud .. "\n\n" .. block .. "\n"
	end
	if source == hud then
		return false, true, style
	end
	table.insert(edits, { edit = "replace_screen", screen = "hud", source = source })
	return true, first ~= nil, style
end

-- Brings the screens up to date with a battle that `edits` changes, in the
-- look and with the parts they have. Screens somebody changed by hand stay
-- as they are, and it answers with words that say so.
function Screens.refresh(model, edits): string?
	local hud = Scene.hud()
	if #edits == 0 or not hud or not model.battle or #model.regiments == 0 then
		return nil
	end
	local first, stop, broken = marks(hud)
	if not first and not stop then
		return nil
	end
	local as_written = false
	if not broken then
		local _, _, same = made(string.sub(hud, first :: number, stop :: number))
		as_written = same
	end
	if not as_written then
		return "The battle's screens were changed by hand, so they stay as they are. Put them in again if they show something old."
	end
	Screens.put(model, nil, {}, edits)
	return nil
end

return Screens
