-- Puts digging on the game's screen, and keeps it in step with the rules:
-- the block names the tools, prices and ores as they are, so it is written
-- again whenever those change.
local Hud = require("./hud")
local Kit = require("./kit")
local World = require("./world")

local Dress = {}

-- The settings of the kit's part `kind` the screen goes by: a player's
-- before anyone else's, with `over`, what this run gives it, on top.
local function part(kind: string, over: { [string]: any }?)
	local found
	for _, one in World.parts(kind) do
		if not one.template and (found == nil or one.player and not found.player) then
			found = one
		end
	end
	local settings = if found then table.clone(found.settings) else {}
	for key, value in over or {} do
		settings[key] = value
	end
	return found or (if over then {} else nil), settings
end

--- What the screen shows and how, for the open game with `over` on top:
--- {digger, depot (settings this run gives them), shop_name, detects}.
function Dress.how(look: string?, parts: { [string]: boolean }?, over)
	over = over or {}
	local depot, sells = part("depot", over.depot)
	local _, digs = part("digger", over.digger)
	local _, bag = part("bag")
	local shown = {}
	for _, name in Hud.PARTS do
		shown[name] = parts == nil or parts[name] == true
	end
	return {
		look = look or "plain",
		wordless = World.wordless(),
		parts = shown,
		centre = not World.flat() and (digs.aim == nil or digs.aim == "camera"),
		reach = digs.detect_reach,
		depot = sells,
		shop_name = over.shop_name or (depot and depot.name),
		digger = digs,
		bag = bag,
		detects = over.detects == true or digs.always_detects == true or World.controls()[digs.detect_action or "detect"] ~= nil,
		charges = digs.charge ~= nil,
		shops = depot ~= nil,
	}
end

--- What to add to an answer about the screen in `look` when none of its
--- words show yet, or nil.
function Dress.wordless(look: string?): string?
	return if World.wordless() then Hud.wordless(look) else nil
end

-- The HUD with the block for `figures` in it.
local function written(figures, how): string
	local source, why = Hud.put(World.hud(), Hud.block(figures, how))
	if source == nil then
		Kit.stop(why :: string)
	end
	return source :: string
end

--- Adds the edit that puts digging on the game's screen.
function Dress.put(edits: { any }, figures, look: string?, parts, over)
	table.insert(edits, {
		edit = "replace_screen",
		screen = "hud",
		source = written(figures, Dress.how(look, parts, over)),
	})
end

--- Adds the edit that brings the game's screen in step with `figures`,
--- in the look and with the parts it has. Whether there was one to make.
function Dress.again(edits: { any }, figures, over): boolean
	local source = World.hud()
	local kept = Hud.kept(source)
	if kept == nil then
		return false
	end
	local how = Dress.how(kept.look, kept.parts, over)
	how.own = kept.own
	local new = written(figures, how)
	if new == source then
		return false
	end
	table.insert(edits, { edit = "replace_screen", screen = "hud", source = new })
	return true
end

--- Whether the game's screen names tools, prices or ores that have
--- changed since it was written.
function Dress.stale(figures): boolean
	local ok, changed = pcall(Dress.again, {}, figures)
	return ok and changed
end

return Dress
