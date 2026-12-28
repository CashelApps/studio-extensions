-- Prints what the Dockyard's pages take from the plugin's own rules, as
-- JSON: every kind of boat, the words its drop-downs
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

local kinds, courses = {}, {}
for _, name in Hulls.KIND_NAMES do
	local kind = Hulls.KINDS[name]
	table.insert(kinds, { name = name, label = kind.label, about = kind.about, rig = kind.rig, motor = kind.motor, title = Dock.title(Hulls.make(name, {})) })
end
for _, name in Course.NAMES do
	local one = Course.COURSES[name]
	table.insert(courses, { name = name, label = one.name, about = one.about })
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
