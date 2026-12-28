-- What makes a crowd react, and what it does about it, as plain data.

local cues = {}

-- The reactions offered by name, each with what it usually takes.
cues.LIST = {
	{ id = "cheer", label = "Cheer", does = "cheer", seconds = 6 },
	{ id = "wave", label = "A wave round the stand", does = "wave", seconds = 1.6, spreads = 14 },
	{ id = "run", label = "Run away", does = "flee", seconds = 14, reach = 40, spreads = 30 },
	{ id = "gather", label = "Gather round", does = "gather", seconds = 30, reach = 25 },
	{ id = "look", label = "Turn and look", does = "look", seconds = 5, reach = 30 },
	{ id = "clap", label = "Clap", does = "clap", seconds = 8 },
	{ id = "duck", label = "Duck", does = "duck", seconds = 4, reach = 30 },
	{ id = "calm", label = "Calm down", does = "calm", seconds = 1 },
}

local by_id = {}
for _, cue in ipairs(cues.LIST) do
	by_id[cue.id] = cue
end

-- What any crowd's people know how to do without being taught.
local KNOWN = { flee = true, gather = true, calm = true, look = true, cheer = true, clap = true, wave = true, dance = true, jump = true, duck = true, point = true, talk = true, sit = true }

local WHEN = { event = true, near = true, every = true, hour = true }

-- A cue from what was asked, the usual numbers where none were given, or
-- nil and why not.
function cues.make(ask)
	local usual = by_id[if ask.reaction == nil or ask.reaction == "" then "cheer" else ask.reaction]
	local move
	if usual == nil then
		-- Any other word is an animation of the people's own.
		local word = string.gsub(string.match(ask.reaction, "^%s*(.-)%s*$"), "%s+", "_")
		if word == "" or #word > 32 or string.find(word, "[,/]") then
			return nil, "`reaction` is one of cheer, wave, run, gather, look, clap, duck and calm, or the name of one of their animations, up to 32 letters with no comma or slash."
		end
		usual = { does = word, seconds = 6 }
		move = if KNOWN[word] then nil else string.match(ask.reaction, "^%s*(.-)%s*$")
	end
	local when = ask.when or "event"
	if not WHEN[when] then
		return nil, "`when` is event, near, every or hour."
	end
	local event = ask.event
	if event == nil or event == "" then
		event = "crowd_cheer"
	end
	if not string.match(event, "^[%w_%-]+$") then
		return nil, "An event's name is letters, numbers and underscores, such as goal."
	end
	return {
		when = when,
		event = event,
		near = ask.near or 8,
		who = if ask.who ~= "" then ask.who else nil,
		every = ask.every or 30,
		hour = ask.hour or 12,
		does = usual.does,
		-- The animation a crowd must first be told goes with the word.
		move = move,
		reach = ask.reach or usual.reach or 0,
		seconds = ask.lasts or usual.seconds,
		spreads = ask.spreads or usual.spreads or 0,
		rest = ask.rest or 4,
	}
end

function cues.words(does)
	local words = { flee = "runs away", gather = "gathers round", calm = "calms down", look = "turns and looks", cheer = "cheers", wave = "waves", clap = "claps", duck = "ducks" }
	return words[does] or "plays its " .. does .. " animation"
end

-- When a cue happens, in words, with how near counted in `unit`.
function cues.moment(cue, name, unit)
	if cue.when == "near" then
		return string.format("when %s comes within %g %s of “%s”", if cue.who then "“" .. cue.who .. "”" else "a player", cue.near, unit, name)
	elseif cue.when == "every" then
		return string.format("every %g seconds", cue.every)
	elseif cue.when == "hour" then
		return string.format("each day at %g o'clock", cue.hour)
	end
	return "when the game raises “" .. cue.event .. "”"
end

return cues
