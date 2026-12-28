-- What the Practice page shows: how the last practice of the picked fight
-- went, and whether the fight has changed since.
local Game = require("./game")
local Practice = require("./practice")
local Window = require("./window")

local TONES = { gentle = "success", fair = "info", hard = "warning" }

-- How a share of wins reads as a badge.
local function tone(won)
	return won >= 80 and "success" or won >= 45 and "info" or won >= 20 and "warning" or "error"
end

function run()
	local look, state = Game.look(), Game.window()
	local book = Window.now(state)
	local id = Window.picked(book, state).fight
	local fight = book.fights[id]
	local held, valid
	local cast, none
	if fight then
		held, valid = Practice.last(book, id, (Window.player(look, state)))
		cast, none = Practice.cast(book, id)
	end
	local out = {
		says = "", there = held ~= nil, ready = fight ~= nil and cast ~= nil and held == nil, nobody = fight ~= nil and cast == nil, no_fight = fight == nil,
		can = cast ~= nil, why = none or "", name = fight and fight.name or "", stale = held ~= nil and not valid, fresh = held ~= nil and valid,
		runs = held and held.runs .. " fights on paper for each player" or "", line = held and held.line or {}, attacks = {},
	}
	for i, one in ipairs(Practice.SKILLS) do
		local row = held and held.rows[i] or {}
		local won = row.won or 0
		out[one.id] = {
			label = one.label, about = one.about, won = won, word = row.word or "", tone = tone(won), bar = tone(won) == "info" and "accent" or tone(won),
			seconds = "Lasts about " .. (row.seconds or 0) .. " s", hits = "Struck " .. (row.hits or 0) .. " times",
		}
	end
	for i, one in ipairs(held and held.attacks or {}) do
		if i <= 16 then
			out.attacks[i] = {
				id = one.id, name = one.name, fighter = one.fighter, used = one.used, damage = one.damage,
				landed = one.landed / 100, share = one.landed .. "%",
			}
		end
	end
	local best, gap = "fair", 999
	for aim, want in pairs(Practice.AIMS) do
		local off = math.abs(want * 100 - out.knows.won)
		if off < gap then
			best, gap = aim, off
		end
	end
	out.hardness = held and (best == "gentle" and "Gentle" or best == "fair" and "Fair" or "Hard") or ""
	out.hardness_tone = TONES[best]
	return out
end
