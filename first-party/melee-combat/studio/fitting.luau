-- Fits a weapon somebody brought in to a hand: has the recipe in
-- `fit_recipe.luau` measure its model or its picture, and works out the
-- fields of the Weapon that shows it.
local Common = require("./common")
local recipe = require("./fit_recipe")
local Core = Common.Core

local floor, max, min = math.floor, math.max, math.min

local Fitting = {}

-- How long a weapon of each style is from end to end, in metres, beside a
-- person of 1.8. One drawn in other units, or as big as a house, is drawn
-- this long.
local USUAL = {
	own = 1, fists = 0.25, kickboxer = 0.25, sword = 1.1, greatsword = 1.65, daggers = 0.45, spear = 2.2,
	sword_and_shield = 1, hammer = 1.2, axe = 0.85, claws = 0.35, staff = 1.8,
}

-- The style a name speaks of, looked for in this order.
local SPOKEN = {
	{ "greatsword", { "greatsword", "claymore", "zweihander", "buster" } },
	{ "hammer", { "hammer", "maul", "mace", "club", "morning", "flail", "wrench", "bat" } },
	{ "axe", { "axe", "hatchet", "cleaver", "scythe", "pickaxe" } },
	{ "spear", { "spear", "lance", "halberd", "pike", "trident", "glaive", "javelin", "naginata" } },
	{ "daggers", { "dagger", "knife", "kunai", "dirk", "shiv", "sai", "fang" } },
	{ "claws", { "claw", "talon", "katar" } },
	{ "staff", { "staff", "stave", "pole", "wand", "rod", "stick" } },
	{ "fists", { "gauntlet", "knuckle", "glove" } },
}

--- The style a weapon called `name` is most likely fought with.
function Fitting.style_of(name: string): string
	local plain = string.lower(name)
	for _, one in SPOKEN do
		for _, word in one[2] do
			if string.find(plain, word, 1, true) then
				return one[1]
			end
		end
	end
	return "sword"
end

--- The game's own assets, by id, each `{ kind, name }`: its models and its
--- pictures, which a Weapon may be shown with.
function Fitting.shown(): { [string]: any }
	local out = {}
	local held = Common.head().assets
	for id, record in if type(held) == "table" then held else {} do
		if type(record) == "table" then
			out[id] = { id = id, name = record.name or id, model = record.kind == "model", picture = record.kind == "image" }
		end
	end
	return out
end

--- What a Weapon shown as `asset` is given: where its hand, its tip and its
--- sharp edge are, and how big it is drawn, for one fought with in `style`.
--- `deep` says it is a model and not a picture. `other_end` takes the end
--- that would be the handle for the tip. Answers the fields, how long it is
--- in metres, and whether which end is which could be told.
function Fitting.fit(asset: string, style: string, deep: boolean, other_end: boolean?)
	local ask = `\{"asset":"{asset}","style":"{style}","other_end":{tostring(other_end == true)}\}`
	local answer
	if deep then
		answer = studio.make_game_model({ asset = "weapon-measure", name = "Measuring a weapon", recipe = recipe.model(ask), uses = { { asset = asset } } })
	else
		answer = studio.draw_game_picture({ asset = "weapon-measure", name = "Measuring a weapon", recipe = recipe.picture(ask), uses = { asset } })
	end
	local found = string.match(answer.text or "", "fitted: (%b{})")
	if not found then
		error(`{asset} couldn't be measured: {answer.problem or "nothing came back"}. Set its Grip, Points along and Edge by hand.`, 0)
	end
	local fit = studio.decode_json({ text = found })
	local usual = USUAL[style] or 1
	local size = 1
	if not deep then
		size = usual / fit.long
	elseif fit.long < usual * 0.45 or fit.long > usual * 2.2 then
		size = usual / fit.long
	end
	local across, tall = string.match(answer.text, "picture: (%d+) (%d+)")
	-- Three figures are plenty, and read well in the form.
	local place = 10 ^ (2 - floor(math.log10(size)))
	size = max(0.01, min(100, floor(size * place + 0.5) / place))
	return {
		grip = fit.grip, forward = fit.forward, edge_from = fit.edge_from, edge_to = fit.edge_to, size = size,
		wide = if across then max(0.05, min(20, floor(tonumber(across) / tonumber(tall) * 1000 + 0.5) / 1000)) else nil,
	}, fit.long * size, fit.sure
end

Fitting.STYLES = Core.STYLES

return Fitting
