-- How busy a place is through the day: a list of { hour, share } points,
-- the share of its people who are about, running evenly from each point to
-- the next and on round midnight. An empty list is everyone, always.

local days = {}

days.LIST = {
	{ id = "always", label = "All day and night", hours = {} },
	{ id = "town", label = "Town: busy by day, a few at night", hours = { { 5, 0.05 }, { 8, 0.6 }, { 12.5, 1 }, { 17.5, 1 }, { 20, 0.6 }, { 23, 0.1 } } },
	{ id = "shops", label = "Shops: nine to six", hours = { { 8.5, 0 }, { 9.5, 0.6 }, { 12.5, 1 }, { 16, 0.8 }, { 18, 0.4 }, { 18.5, 0 } } },
	{ id = "market", label = "Market: thickest before noon", hours = { { 6.5, 0 }, { 8, 0.5 }, { 11, 1 }, { 14, 0.8 }, { 17, 0.2 }, { 18, 0 } } },
	{ id = "commute", label = "Commute: two rush hours", hours = { { 4.5, 0 }, { 7, 0.5 }, { 8.5, 1 }, { 10, 0.35 }, { 15.5, 0.4 }, { 17.5, 1 }, { 19.5, 0.3 }, { 23.5, 0 } } },
	{ id = "daylight", label = "Daylight only", hours = { { 7, 0 }, { 10, 0.6 }, { 14, 1 }, { 18, 0.5 }, { 20, 0 } } },
	{ id = "evening", label = "Evening out", hours = { { 2, 0 }, { 17, 0 }, { 19.5, 0.7 }, { 21, 1 }, { 23.5, 0.9 } } },
	{ id = "night", label = "Only after dark", hours = { { 4, 1 }, { 6, 0 }, { 19.5, 0 }, { 22, 1 } } },
	{ id = "event", label = "An event with a start and an end" },
}

local by_id = {}
for _, day in ipairs(days.LIST) do
	by_id[day.id] = day
end

-- An event's hours: people come over the hour and a half before it starts
-- and have left three quarters of an hour after it ends.
local function event(from, to)
	from, to = from or 15, to or 17
	local points = {
		{ (from - 1.5) % 24, 0 },
		{ (from - 0.25) % 24, 1 },
		{ to % 24, 1 },
		{ (to + 0.75) % 24, 0 },
	}
	table.sort(points, function(a, b)
		return a[1] < b[1]
	end)
	return points
end

-- The hours `id` names, `from` and `to` an event's.
function days.of(id, from, to)
	if id == "event" then
		return event(from, to)
	end
	return by_id[id] and by_id[id].hours
end

function days.names()
	local names = {}
	for _, day in ipairs(days.LIST) do
		table.insert(names, day.id)
	end
	return names
end

-- The share about at `hour`.
function days.at(hours, hour)
	if #hours == 0 then
		return 1
	end
	hour = hour % 24
	local before, after = hours[#hours], hours[1]
	local from, to = before[1] - 24, after[1]
	for i, point in ipairs(hours) do
		if point[1] <= hour then
			before, after = point, hours[i + 1] or hours[1]
			from, to = point[1], if hours[i + 1] then after[1] else after[1] + 24
		end
	end
	if to <= from then
		return before[2]
	end
	return before[2] + (after[2] - before[2]) * (hour - from) / (to - from)
end

-- The hour most people are about, or nil where it is the same all day.
function days.peak(hours)
	local at, most, least = nil, -1, 1
	for _, point in ipairs(hours) do
		if point[2] > most then
			at, most = point[1], point[2]
		end
		least = math.min(least, point[2])
	end
	return if most > least then at else nil
end

-- Writes a number with no more digits than it needs.
local function short(n, digits)
	local words = string.format("%." .. digits .. "f", n)
	if string.find(words, ".", 1, true) then
		words = string.gsub(string.gsub(words, "0+$", ""), "%.$", "")
	end
	return if words == "-0" then "0" else words
end
days.short = short

-- The hours as "6 0, 9 0.8", and back.
function days.text(hours)
	local parts = {}
	for _, point in ipairs(hours) do
		table.insert(parts, short(point[1], 2) .. " " .. short(point[2], 2))
	end
	return table.concat(parts, ", ")
end

function days.read(text)
	local hours = {}
	for entry in string.gmatch(text or "", "[^,]+") do
		local hour, share = string.match(entry, "^%s*([%d%.]+)%s+([%d%.]+)%s*$")
		hour, share = tonumber(hour), tonumber(share)
		if hour and share then
			table.insert(hours, { hour, share })
		end
	end
	table.sort(hours, function(a, b)
		return a[1] < b[1]
	end)
	return hours
end

-- The points of a curve drawn over the hours, 0 to 24 across and 0 to 100
-- per cent up, as hours and shares.
function days.from_curve(points)
	local hours = {}
	for i, point in ipairs(points) do
		-- Two points at one hour are a step: the second a moment later.
		local hour = math.clamp(point.x, 0, 24)
		if i > 1 and hour <= hours[#hours][1] then
			hour = hours[#hours][1] + 0.01
		end
		if hour <= 24 and #hours < 48 then
			table.insert(hours, { hour, math.clamp(point.y, 0, 100) / 100 })
		end
	end
	return hours
end

-- An hour as a clock shows it.
function days.clock(hour)
	local minutes = math.floor((hour % 24) * 60 + 0.5) % 1440
	return string.format("%02d:%02d", math.floor(minutes / 60), minutes % 60)
end

-- The hours in words: "Busiest at 11:00. Nobody from 18:00 to 06:30."
function days.say(hours)
	if #hours == 0 then
		return "Everyone is there, day and night."
	end
	local most, least = 0, 1
	for _, point in ipairs(hours) do
		most, least = math.max(most, point[2]), math.min(least, point[2])
	end
	if most == least then
		return string.format("%g in 100 are there, day and night.", math.floor(most * 100 + 0.5))
	end
	-- The longest stretch of the day that stays at `share`.
	local function stretch(share)
		local from, long
		for i, point in ipairs(hours) do
			if point[2] == share then
				local on = 0
				while on < #hours - 1 and hours[(i + on) % #hours + 1][2] == share do
					on += 1
				end
				local last = hours[(i + on - 1) % #hours + 1]
				local lasts = (last[1] - point[1]) % 24
				if long == nil or lasts > long then
					from, long = point[1], lasts
				end
			end
		end
		if long < 0.05 then
			return "at " .. days.clock(from)
		end
		return string.format("from %s to %s", days.clock(from), days.clock(from + long))
	end
	return string.format("Busiest %s. %s %s.", stretch(most), if least == 0 then "Nobody" else "Quietest", stretch(least))
end

return days
