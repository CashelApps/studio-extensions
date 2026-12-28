-- Add a reaction: makes a crowd cheer, run, gather, look or do any move of
-- its own when something happens in the game, with no script to write.

local game = require("./cashel/game")
local cues = require("./core/cues")

function run(input)
	local args = input.arguments or {}
	local crowds, by_id = game.crowds()
	if #crowds == 0 then
		error("This game has no crowds yet. Add one first.", 0)
	end
	local cue, why = cues.make(args)
	if cue == nil then
		error(why, 0)
	end
	local only = args.only_crowd
	local crowd = only and only ~= "" and by_id[only] or nil
	if only and only ~= "" and crowd == nil then
		error("`" .. tostring(only) .. "` isn't a crowd.", 0)
	end

	-- What they react to: how near and how far are measured from there.
	local on = if args.at_object and args.at_object ~= "" then args.at_object else game.handed(input)
	local thing = on and (by_id[on] or game.object(on, {}))
	if on and thing == nil then
		error("There is no object `" .. tostring(on) .. "` for them to react to.", 0)
	end
	if thing and by_id[thing.id] then
		crowd = crowd or thing
	elseif thing == nil then
		if crowd == nil and #crowds > 1 and cue.when == "near" then
			error("Say what they react to, or which crowd it is.", 0)
		end
		thing = crowd or crowds[1]
	end
	if cue.who and game.object(cue.who, {}) == nil then
		error("There is no object `" .. tostring(cue.who) .. "` to come near.", 0)
	end

	-- The reaction is an object of its own inside what it is about, so it
	-- can be found, changed and taken away like anything else in the game.
	local who = if crowd then "“" .. crowd.name .. "”" else "Every crowd"
	local moment = cues.moment(cue, thing.name, game.unit())
	local change = game.changes()
	if cue.move then
		for _, one in ipairs(if crowd then { crowd } else crowds) do
			if not change:teach(one, cue.does, cue.move) then
				error("“" .. one.name .. "” knows as many moves as a crowd can. Use one of theirs: " .. one.clips .. ".", 0)
			end
		end
	end
	local id = change:id("crowd " .. (args.reaction or "cheer"))
	change:create(id, string.gsub(cues.words(cue.does), "^%l", string.upper) .. " " .. moment, { object = thing.id })
	change:unseen(id)
	change:behave(id, "cue", {
		when = { "text", cue.when },
		event = { "text", cue.event },
		near = { "number", cue.near },
		who = { "text", cue.who or "" },
		every = { "number", cue.every },
		hour = { "number", cue.hour },
		does = { "text", cue.does },
		crowd = { "text", crowd and crowd.id or "" },
		reach = { "number", cue.reach },
		seconds = { "number", cue.seconds },
		spreads = { "number", cue.spreads },
		rest = { "number", cue.rest },
	})
	change:apply("Living Crowds adds a reaction")
	return { says = who .. " " .. cues.words(cue.does) .. " " .. moment .. ".", object = id }
end
