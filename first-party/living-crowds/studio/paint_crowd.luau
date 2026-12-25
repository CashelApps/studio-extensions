-- Paint a crowd: makes parts of a street or a square busier, quieter or
-- empty, from strokes drawn on the stage or given as points.

local game = require("./cashel/game")
local days = require("./core/days")
local paint = require("./core/paint")
local view = require("./core/view")

-- The stage's brushes, by name.
local BRUSHES = { more = "more", fewer = "fewer", wipe = "wipe" }

-- A share of as busy as can be, in words.
local function how_full(share)
	local percent = days.short(share * 100, 0)
	return if percent == "0" then "empty" elseif percent == "100" then "full" else percent .. "% full"
end

function run(input)
	local args = input.arguments or {}
	local crowd = game.crowd(input, args.crowd)
	if crowd.place ~= "streets" and crowd.place ~= "area" then
		error("Only the people of streets and open places can be painted. “" .. crowd.name .. "” is a " .. crowd.place .. ": change how many people it has instead.", 0)
	end
	local strokes = {}
	local function add(does, points, reach, strength)
		local own = {}
		for _, at in ipairs(points) do
			local on = if game.flat() then game.at(at) else at
			local right, back = paint.to_crowd(on[1], on[#on], crowd.at, crowd.turn)
			table.insert(own, { right, back })
		end
		if #own > 0 then
			table.insert(strokes, { does = does, points = own, reach = reach or 6, strength = strength })
		end
	end
	for _, stroke in ipairs(args.pointer and args.pointer.strokes or {}) do
		add(BRUSHES[stroke.tool] or "more", stroke.points, stroke.radius, stroke.strength)
	end
	for _, stroke in ipairs(args.strokes or {}) do
		add(stroke.does or "more", stroke.points, stroke.reach, stroke.strength)
	end
	-- A stage looks down on the crowd's own ground, outlined.
	local seen = if game.trying(input) then game.staged(view.over(game.pictured(crowd), game.roads(), game.flat() ~= nil)) else {}
	if #strokes == 0 and not args.clear then
		return {
			says = "Drag over the ground where “" .. crowd.name .. "” should be busier, quieter or empty.",
			crowd = crowd.id,
			look = seen.look,
			drawings = seen.drawings,
		}
	end

	local dabs = if args.clear then {} else game.dabs(crowd.id)
	local had = #dabs
	local painted, left_out = paint.stroke(dabs, strokes)
	local change = game.changes()
	change:paint(crowd.id, painted)
	-- People already thick everywhere have nowhere to get thicker.
	local busy = crowd.busy
	if had == 0 and #strokes > 0 and busy > 0.5 then
		busy = 0.5
		change:field(crowd.id, "busy", busy)
	end
	change:apply("Living Crowds paints " .. crowd.name)

	local says
	if #painted == 0 then
		says = "“" .. crowd.name .. "” is as busy everywhere again."
	else
		local last = strokes[#strokes]
		local at = if last then last.points[math.ceil(#last.points / 2)] else { 0, 0 }
		says = string.format(
			"“%s” is now %s where you last painted, and %s where nothing is painted.",
			crowd.name,
			how_full(paint.at(painted, busy, at[1], at[2])),
			how_full(busy)
		)
	end
	if left_out > 0 then
		says ..= string.format(" A crowd keeps %d marks, so the %d faintest were left out. Bigger strokes use fewer.", paint.MOST, left_out)
	end
	return { says = says, crowd = crowd.id, marks = #painted, look = seen.look, drawings = seen.drawings }
end
