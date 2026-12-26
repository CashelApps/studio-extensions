-- The list-styles tool: the ready-made fighting styles side by side, each
-- weighed for speed, reach and power against the others, and the one that
-- is picked up close. The popup reads it live and draws it as cards.
local Common = require("./common")
local Frames = require("./frames")
local Core = Common.Core

function run(input)
	local args = input.arguments or {}
	local picked = Common.given(args.style) or Core.STYLE_ORDER[1]
	local feel = Common.given(args.feel) or "balanced"
	if Core.STYLES[picked] == nil then
		picked = Core.STYLE_ORDER[1]
	end
	local rules = Core.rules(Common.felt({}, feel))
	local styles, raw, most = {}, {}, { speed = 0, reach = 0, power = 0 }
	for i, key in ipairs(Core.STYLE_ORDER) do
		raw[i] = Frames.weigh(Core.set_for(key, ""), rules)
		for what in pairs(most) do
			most[what] = math.max(most[what], raw[i][what])
		end
	end
	local now
	for i, key in ipairs(Core.STYLE_ORDER) do
		local style = Core.STYLES[key]
		local best = raw[i].best
		styles[i] = {
			id = key,
			name = style.label,
			about = style.about,
			moves = #Core.set_for(key, "").order,
			-- Out of 100, against the most of any style.
			speed = math.floor(raw[i].speed / most.speed * 100 + 0.5),
			reach = math.floor(raw[i].reach / most.reach * 100 + 0.5),
			power = math.floor(raw[i].power / most.power * 100 + 0.5),
			best = table.concat(best.moves, ", "),
			presses = table.concat(best.presses, ", "),
			damage = Core.plain(best.damage),
			chosen = key == picked,
			other = key ~= picked,
		}
		now = if key == picked then styles[i] else now
	end
	return {
		styles = styles,
		now = now,
		says = "Eleven styles. " .. now.name .. ": " .. now.moves .. " moves. Its best string is " .. now.presses .. ", for " .. now.damage .. " damage.",
	}
end
