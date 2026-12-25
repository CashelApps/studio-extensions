-- Change a crowd: how full it is, its day, who is in it, how it behaves
-- and what it does about a loud noise. Only what is given changes.

local game = require("./cashel/game")
local days = require("./core/days")
local kinds = require("./core/kinds")
local paths = require("./core/paths")

-- The kind whose way of filling is nearest an existing crowd's.
local LIKE = { streets = "street", area = "square", route = "stroll", stand = "stadium" }

local function many_for(crowd, full)
	local kind = table.clone(kinds.of(LIKE[crowd.place]))
	kind.seat, kind.row = crowd.seat, crowd.row
	return kinds.people(kind, full, crowd.size, paths.length(crowd.points, crowd.round), crowd.width, crowd.deep)
end

local function hours_of(args)
	if args.curve and args.curve.points then
		return days.from_curve(args.curve.points), "the hours drawn"
	elseif args.hours then
		local hours = days.read(args.hours)
		if #hours == 0 and args.hours ~= "" then
			error('`hours` is each hour with a share from 0 to 1, such as "6 0, 9 0.8, 23 0.1".', 0)
		end
		return hours, "its own hours"
	elseif args.keeps then
		local hours = days.of(args.keeps, args.opens, args.closes)
		if hours == nil then
			error("`keeps` is one of " .. table.concat(days.names(), ", ") .. ".", 0)
		end
		return hours, args.keeps .. " hours"
	end
	return nil
end

function run(input)
	local args = input.arguments or {}
	local chosen = {}
	if args.crowd == "all" then
		chosen = game.crowds()
		if #chosen == 0 then
			error("This game has no crowds yet. Add one first.", 0)
		end
	else
		chosen = { (game.crowd(input, args.crowd)) }
	end
	local hours, called = hours_of(args)
	if args.watches and args.watches ~= "" and game.object(args.watches) == nil then
		error("There is no object `" .. args.watches .. "` for them to watch.", 0)
	end
	local asked = table.clone(args.use_looks or {})
	table.insert(asked, args.add_look)
	for _, id in ipairs(asked) do
		if game.object(id) == nil then
			error("There is no object `" .. tostring(id) .. "` for them to look like.", 0)
		end
	end

	local change = game.changes()
	local did, fuller = {}, {}
	local function note(words)
		if not table.find(did, words) then
			table.insert(did, words)
		end
	end
	for _, crowd in ipairs(chosen) do
		local people = args.people
		if people == nil and args.how_full then
			people = many_for(crowd, args.how_full)
		end
		if people then
			change:field(crowd.id, "people", people)
			note(string.format("has %d people", people))
			if people > crowd.people and game.SEEN_WHOLE[crowd.place] then
				fuller[crowd.id] = people
			end
		end
		if hours then
			change:hours(crowd.id, hours)
			note("keeps " .. called)
		end
		local looks = table.clone(crowd.looks)
		local other = false
		if args.use_looks then
			looks, other = {}, true
			for _, id in ipairs(args.use_looks) do
				table.insert(looks, { id = id, share = 1 })
			end
		end
		if args.add_look then
			local has
			for _, look in ipairs(looks) do
				if look.id == args.add_look then
					has = look
				end
			end
			if has then
				has = table.clone(has)
				has.share += 1
				for i, look in ipairs(looks) do
					if look.id == has.id then
						looks[i] = has
					end
				end
			else
				table.insert(looks, { id = args.add_look, share = 1 })
			end
			other = true
		end
		if args.drop_look then
			for i = #looks, 1, -1 do
				if looks[i].id == args.drop_look then
					table.remove(looks, i)
					other = true
				end
			end
			if #looks == 0 then
				error("“" .. crowd.name .. "” needs at least one kind of person. Add another before taking this one out.", 0)
			end
		end
		if other then
			if #looks > 32 then
				error("A crowd is made of up to 32 kinds of person.", 0)
			end
			change:looks(crowd.id, looks)
			note(string.format("is made of %d kinds of person", #looks))
		end
		if args.tints then
			change:tints(crowd.id, args.tints)
			note(if #args.tints == 0 then "wears its own colours" else string.format("wears %d colours", #args.tints))
		end
		for _, field in ipairs({ "pace", "together", "standing", "act", "gives_way" }) do
			if args[field] ~= nil then
				change:field(crowd.id, field, args[field])
				note("behaves as asked")
			end
		end
		if args.on_noise then
			change:field(crowd.id, "noise", args.on_noise)
			local does = { none = "takes no notice of loud noises", look = "turns to look at loud noises", gather = "gathers round loud noises", flee = "runs from loud noises" }
			note(does[args.on_noise] or "hears loud noises")
		end
		if args.watches and args.watches ~= "" then
			change:field(crowd.id, "watches", args.watches)
			note("watches " .. args.watches)
		end
		if args.rename and args.rename ~= "" then
			change:rename(crowd.id, args.rename)
			note("is called " .. args.rename)
		end
	end
	if #change.list == 0 then
		error("Nothing to change: give `people`, `how_full`, `keeps`, `hours`, `add_look`, `tints` or another setting.", 0)
	end
	local whole = ""
	if next(fuller) then
		local crowds = game.crowds()
		for _, crowd in ipairs(crowds) do
			crowd.people = fuller[crowd.id] or crowd.people
		end
		whole = change:show_whole(crowds)
	end
	change:apply("Living Crowds changes " .. (if #chosen == 1 then chosen[1].name else "every crowd"))
	local who = if #chosen == 1 then "“" .. chosen[1].name .. "”" else "Every crowd"
	return { says = who .. " " .. table.concat(did, " and ") .. "." .. whole, crowd = chosen[1].id }
end
