-- Writes the workshop's screen into the game, or changes the one it has: its
-- look, its letters, its one bright colour, and where the game keeps levels and money.
-- What isn't given stays as it is.

local bench_screen = require("../bench_screen")
local common = require("../common")
local forms = require("../forms")
local game = require("../game")
local lettering = require("../lettering")
local screens = require("../screens")
local shaping = require("../shaping")
local util = require("../util")

-- How bright a colour reads, from 0 to 1, as WCAG works it out.
local function brightness(hex: string): number
	local function channel(at)
		local value = (tonumber(string.sub(hex, at, at + 1), 16) or 0) / 255
		return if value <= 0.03928 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(2) + 0.7152 * channel(4) + 0.0722 * channel(6)
end

local function contrast(a: string, b: string): number
	local x, y = brightness(a), brightness(b)
	return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
end

-- The ink that reads best on `accent`: the look's own two, then plain ones.
local function ink_on(accent: string, look): string
	local best, most = "#ffffff", 0
	for _, ink in { look.on, look.back, "#ffffff", "#101010" } do
		local now = contrast(accent, string.sub(ink, 1, 7))
		if now >= 4.5 then
			return ink
		elseif now > most then
			best, most = ink, now
		end
	end
	return best
end

-- Where a level or money is kept: nil when it wasn't given, false for none.
local function kept(arguments, name: string, what: string)
	local value = util.given(arguments, name)
	if not value then
		return nil
	end
	if string.lower(value) == "none" then
		return false
	end
	local component = string.match(value, "^([%w_]+)%.[%w_]+$")
	if not component then
		error(`Say where the game keeps {what} as its shared state and the field in it, such as hero.level.`, 0)
	end
	if not game.declares(component) then
		error(`The game has no shared state called {component} to keep {what} in.`, 0)
	end
	return value
end

function run(input)
	local arguments = input.arguments or {}
	local kit = common.need()
	local found = bench_screen.find(game)
	local options = if found
		then util.copy(found.options)
		else { look = screens.look_for(shaping.style(kit, nil)), font = if #lettering.held() > 0 then lettering.GAME else nil }

	local look = util.given(arguments, "o_look")
	if look and look ~= options.look then
		if not bench_screen.LOOKS[look] then
			error(`There is no look called {look}. Looks: {table.concat(bench_screen.LOOK_IDS, ", ")}.`, 0)
		end
		options.look, options.colours = look, nil
	end
	local font = util.given(arguments, "o_font")
	if font == "look" then
		options.font = nil
	elseif font == "game" then
		if #lettering.held() == 0 then
			error("The game has no font of its own yet. Give a free family's name, or look for the look's own.", 0)
		end
		options.font = lettering.GAME
	elseif font then
		options.font = lettering.named(font)
	end
	local accent = util.given(arguments, "o_accent")
	if accent then
		if not string.match(accent, "^#%x%x%x%x%x%x$") then
			error("Give the bright colour as #RRGGBB.", 0)
		end
		accent = string.lower(accent)
		options.colours = options.colours or {}
		options.colours.accent = accent
		options.colours.on = ink_on(accent, bench_screen.LOOKS[options.look])
	end

	local settings = {}
	local level, money = kept(arguments, "o_level", "levels"), kept(arguments, "o_money", "money")
	if level ~= nil then
		options.level = level or nil
		settings.level_from = level or ""
	end
	if money ~= nil then
		options.money = money or nil
		settings.money_from = money or ""
	end
	local money_name = util.given(arguments, "o_money_name")
	if money_name then
		options.money_name = money_name
	end
	for from, to in { o_opens = "opens", o_keeps = "keeps" } do
		local value = forms.chosen(arguments[from])
		if value then
			settings[to] = value
		end
	end
	for from, to in { o_aims = "aims", o_walking = "walking", o_remembers = "remembers" } do
		if type(arguments[from]) == "boolean" then
			settings[to] = arguments[from]
		end
	end

	common.take(arguments, common.CORE)
	local edits, players = {}, 0
	for _, object in game.objects() do
		if game.behaviour_of(object, common.KINDS.player) then
			players += 1
			common.join(edits, common.behave(object, common.KINDS.player, "workshop", settings))
		end
	end
	local more, changed = screens.add(kit, options, edits)
	if players == 0 then
		table.insert(more, "No player can open it yet, so press Finish setting up on the Weapons page")
	end
	local name = bench_screen.LOOKS[options.look].name
	local did = `The workshop's screen is in the game, in the {name} look.`
	if not changed then
		did = `The workshop's screen is as it was, in the {name} look.`
	elseif found then
		did = `The workshop's screen is made again in the {name} look.`
	end
	return common.tell(
		arguments,
		common.say(did, more),
		{ x_level = "", x_money = "", x_money_name = "", x_font = "" }
	)
end
