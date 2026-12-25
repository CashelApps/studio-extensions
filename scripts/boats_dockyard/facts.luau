-- Prints what the Dockyard's pages take from the plugin's own rules, as
-- JSON: every kind of boat with its outline, the words its drop-downs
-- offer, the ready-made weathers, the courses and the sloop the page
-- starts on. make.py reads it as facts.json.
--
-- Run it with a Luau that finds modules from the plugin's folder, such as
-- `luau first-party/boats-and-sea scripts/boats_dockyard/facts.luau`.

local Hulls = require("game/hulls")
local Sails = require("game/sails")
local Course = require("game/course")
local Dock = require("studio/dock")
local Forecast = require("studio/forecast")

local function json(v)
	if type(v) == "table" then
		local parts = {}
		if #v > 0 or next(v) == nil then
			for _, one in v do
				table.insert(parts, json(one))
			end
			return "[" .. table.concat(parts, ", ") .. "]"
		end
		local keys = {}
		for key in v do
			table.insert(keys, key)
		end
		table.sort(keys)
		for _, key in keys do
			table.insert(parts, json(key) .. ": " .. json(v[key]))
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	elseif type(v) == "string" then
		return '"' .. string.gsub(string.gsub(v, "\\", "\\\\"), '"', '\\"') .. '"'
	end
	return tostring(v)
end

local function labels(names, of)
	local out = {}
	for _, name in names do
		table.insert(out, { value = name, label = of[name].label, about = of[name].about })
	end
	return out
end

-- The lines of a drawing as whole points, `count` of them.
local function ring(side, name, count)
	local out = {}
	for i = 1, count do
		local p = { math.floor(side[name .. "x" .. i] + 0.5), math.floor(side[name .. "y" .. i] + 0.5) }
		local last = out[#out]
		if not last or last[1] ~= p[1] or last[2] ~= p[2] then
			table.insert(out, p)
		end
	end
	return out
end

local function outline(name)
	local d = Hulls.make(name, {})
	local side = Dock.side(Dock.know(d))
	local out = { water = math.floor(side.water + 0.5), person = side.person, hull = ring(side, "h", Dock.SIDE.hull), sails = {}, masts = {}, title = Dock.title(d) }
	if side.top == 1 then
		out.top = ring(side, "c", 4)
	end
	if side.fin == 1 then
		out.fin = ring(side, "k", 4)
	end
	for i = 1, Dock.SIDE.masts do
		if side["m" .. i] == 1 then
			table.insert(out.masts, ring(side, "m" .. i, 2))
		end
	end
	for i = 1, Dock.SIDE.sails do
		if side["s" .. i] == 1 then
			table.insert(out.sails, ring(side, "s" .. i, 4))
		end
	end
	return out
end

local kinds, courses = {}, {}
for _, name in Hulls.KIND_NAMES do
	local kind = Hulls.KINDS[name]
	table.insert(kinds, { name = name, label = kind.label, about = kind.about, rig = kind.rig, motor = kind.motor, drawing = outline(name) })
end
for _, name in Course.NAMES do
	local one = Course.COURSES[name]
	local laid = Course.lay(name, 0, 0, 100, 0, 8)
	local marks = {}
	for _, mark in laid.marks do
		table.insert(marks, { math.floor(mark.x + 0.5), math.floor(mark.z + 0.5) })
	end
	table.insert(courses, { name = name, label = one.name, about = one.about, marks = marks, line = { math.floor(laid.line.x + 0.5), math.floor(laid.line.z + 0.5) } })
end

local sloop = Dock.values(Hulls.make("sloop", {}))
local limits = {}
for _, field in Hulls.FIELDS do
	limits[field.key] = { least = field.least, most = field.most, step = field.step, unit = field.unit }
end

print(json({
	kinds = kinds, courses = courses, start = sloop, limits = limits,
	shapes = labels(Hulls.SHAPE_NAMES, Hulls.SHAPES), tops = labels(Hulls.TOP_NAMES, Hulls.TOPS), motors = labels(Hulls.MOTOR_NAMES, Hulls.MOTORS),
	rigs = labels(Hulls.CHOICES.rig.names, Sails.RIGS),
	forces = Forecast.FORCES, ways = Forecast.WAYS, brings = Forecast.BRINGS, ready = Forecast.READY,
}))
