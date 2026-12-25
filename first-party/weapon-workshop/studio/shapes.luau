-- The shapes the workshop can draw: kinds of weapon and kinds of part, each
-- worked out from a few sliders into the numbers its recipe draws from, and
-- the places its parts go. Nothing here is a ready-made model: a kind is a set
-- of proportions, and the style, the sliders and the seed make each its own.
--
-- The recipe works in a model's own space (x to its left, y up, z ahead). The
-- kit's places are in an object's (x to its right, front along -z), so they
-- are turned half round on the way out.

local shapes = {}

--- The styles a shape is drawn in, and the colours each starts with.
shapes.STYLES = {
	{ id = "field", name = "Realistic", main = "#6d7063", second = "#33353a", glow = "#7dffa8" },
	{ id = "sci_fi", name = "Sci-fi", main = "#e3e8ee", second = "#39414e", glow = "#2fd4ff" },
	{ id = "toy", name = "Toy", main = "#ff8b26", second = "#2f6be8", glow = "#ff5470" },
	{ id = "low_poly", name = "Low-poly", main = "#8a9a63", second = "#3c4654", glow = "#8dffb0" },
	{ id = "pixel", name = "Pixel", main = "#7b8bb0", second = "#353a5c", glow = "#ffe45e" },
	{ id = "storybook", name = "Storybook", main = "#b9803f", second = "#7a4a28", glow = "#ffd27a" },
}

--- The kinds of weapon, with the stats each starts from.
shapes.WEAPONS = {
	{ id = "pistol", name = "Pistol", about = "A sidearm for one or two hands", class = "sidearm",
		stats = { damage = 26, fire_rate = 360, magazine = 15, spare = 60, range = 120, full_damage_to = 15, fades_by = 60, least_damage = 50, spread_hip = 1.6, spread_aim = 0.3, kick_up = 1, kick_side = 0.8, kick_run = 3, kick_settle = 4, aim_time = 0.18, zoom = 1.2, reload_time = 1.3, loudness = 160 } },
	{ id = "compact", name = "Compact", about = "Small, quick and loud", class = "compact",
		stats = { damage = 17, fire_rate = 860, automatic = true, magazine = 30, spare = 150, range = 140, full_damage_to = 14, fades_by = 55, least_damage = 45, spread_hip = 1.8, spread_aim = 0.55, kick_up = 0.55, kick_side = 0.48, kick_run = 5, kick_settle = 4.5, aim_time = 0.2, zoom = 1.25, reload_time = 1.6, loudness = 180 } },
	{ id = "rifle", name = "Rifle", about = "Steady at most distances", class = "long",
		stats = { damage = 24, fire_rate = 690, automatic = true, magazine = 30, spare = 120, range = 320, full_damage_to = 40, fades_by = 150, least_damage = 60, spread_hip = 2.2, spread_aim = 0.22, kick_up = 0.65, kick_side = 0.48, kick_settle = 4, aim_time = 0.26, zoom = 1.4, reload_time = 2, loudness = 250 } },
	{ id = "marksman", name = "Marksman", about = "One careful shot at a time", class = "long",
		stats = { damage = 84, fire_rate = 48, magazine = 5, spare = 30, range = 900, full_damage_to = 250, fades_by = 600, least_damage = 80, spread_hip = 5, spread_aim = 0.03, kick_up = 3.4, kick_side = 0.4, aim_time = 0.42, zoom = 2, sway = 0.5, move_speed = 92, reload_time = 2.8, loudness = 400 } },
	{ id = "shotgun", name = "Shotgun", about = "Many pellets, close up", class = "long",
		stats = { damage = 12, pellets = 9, fire_rate = 75, magazine = 6, spare = 30, range = 60, full_damage_to = 8, fades_by = 30, least_damage = 20, spread_hip = 5, spread_aim = 3.4, kick_up = 3.8, kick_side = 0.6, aim_time = 0.28, zoom = 1.15, reload_time = 3, loudness = 300 } },
	{ id = "launcher", name = "Launcher", about = "Slow shots that burst", class = "heavy",
		stats = { damage = 90, blast = 5, fire_rate = 40, magazine = 1, spare = 8, range = 400, shot_speed = 45, spread_hip = 1.5, spread_aim = 0.3, kick_up = 4, aim_time = 0.45, zoom = 1.3, move_speed = 85, reload_time = 3.2, loudness = 350 } },
	{ id = "ray", name = "Ray blaster", about = "Rings, glass and a glowing heart", class = "energy",
		stats = { damage = 20, fire_rate = 420, magazine = 40, spare = 160, range = 220, shot_speed = 140, spread_hip = 1, spread_aim = 0.2, kick_up = 0.2, kick_side = 0.1, aim_time = 0.2, zoom = 1.3, reload_time = 1.5, loudness = 120 } },
	{ id = "foam", name = "Foam blaster", about = "Chunky, bright and harmless", class = "toy",
		stats = { damage = 10, fire_rate = 240, magazine = 12, spare = 72, range = 45, shot_speed = 28, spread_hip = 2, spread_aim = 0.8, kick_up = 0.5, kick_side = 0.42, kick_run = 2, kick_settle = 1.2, aim_time = 0.18, zoom = 1.15, reload_time = 1.4, loudness = 25 } },
	{ id = "crossbow", name = "Crossbow", about = "Quiet, with a bolt that drops", class = "bow",
		stats = { damage = 75, fire_rate = 45, magazine = 1, spare = 24, range = 160, shot_speed = 70, spread_hip = 1.8, spread_aim = 0.1, kick_up = 0.8, aim_time = 0.32, zoom = 1.4, reload_time = 1.9, loudness = 15 } },
}

--- The kinds of part, the slot each goes in and what it does to start with.
shapes.PARTS = {
	{ id = "dot", name = "Dot sight", slot = "sight", about = "A clear window with a bright dot", eye = 0.0294,
		changes = { aim_time = "-8%", spread_aim = "-15%", zoom = "=1.5" } },
	{ id = "ring", name = "Ring sight", slot = "sight", about = "A ring to look through", eye = 0.03,
		changes = { aim_time = "-14%", spread_aim = "-8%", zoom = "=1.35" } },
	{ id = "scope", name = "Scope", slot = "sight", about = "Brings far things close", eye = 0.036,
		changes = { zoom = "=4", aim_time = "+30%", spread_aim = "-35%", sway = "+0.3" } },
	{ id = "quiet", name = "Quiet barrel", slot = "barrel", about = "Fewer hear the shot",
		changes = { loudness = "-75%", range = "-12%", damage = "-4%", kick_up = "-8%" } },
	{ id = "brake", name = "Brake", slot = "barrel", about = "Pushes back against the kick",
		changes = { kick_up = "-28%", kick_side = "-10%", loudness = "+25%" } },
	{ id = "flare", name = "Flared barrel", slot = "barrel", about = "Spreads wide up close",
		changes = { spread_hip = "+25%", spread_aim = "+25%", damage = "+12%", range = "-20%" } },
	{ id = "long_barrel", name = "Long barrel", slot = "barrel", about = "Reaches further",
		changes = { range = "+20%", full_damage_to = "+25%", fades_by = "+20%", aim_time = "+10%", move_speed = "-2%" } },
	{ id = "foregrip", name = "Upright grip", slot = "under", about = "Holds the kick down",
		changes = { kick_up = "-18%", spread_hip = "-10%", aim_time = "+6%" } },
	{ id = "angled", name = "Angled grip", slot = "under", about = "Comes up faster",
		changes = { aim_time = "-16%", kick_side = "-15%", spread_hip = "+8%" } },
	{ id = "legs", name = "Folding legs", slot = "under", about = "Steady when you stand still",
		changes = { sway = "-60%", kick_up = "-25%", spread_move = "+30%", move_speed = "-4%", aim_time = "+12%" } },
	{ id = "light", name = "Light", slot = "side", about = "Lights what you point at",
		changes = { spread_hip = "-6%", loudness = "+5%" } },
	{ id = "box_mag", name = "Long magazine", slot = "magazine", about = "More before you reload",
		changes = { magazine = "+50%", reload_time = "+15%", aim_time = "+4%" } },
	{ id = "drum", name = "Drum", slot = "magazine", about = "A great deal more, and heavy",
		changes = { magazine = "x2.5", reload_time = "+60%", move_speed = "-6%", aim_time = "+14%" } },
	{ id = "cell", name = "Power cell", slot = "magazine", about = "Charges the next shots faster",
		changes = { magazine = "+30%", reload_time = "-12%", damage = "+5%", fire_rate = "-8%" } },
	{ id = "stock", name = "Full stock", slot = "stock", about = "Sits firm in the shoulder",
		changes = { kick_up = "-15%", kick_side = "-20%", sway = "-20%", aim_time = "+6%" } },
	{ id = "frame_stock", name = "Frame stock", slot = "stock", about = "Light and quick to turn",
		changes = { move_speed = "+3%", aim_time = "-10%", kick_up = "+6%", sway = "+10%" } },
	{ id = "charm", name = "Charm", slot = "charm", about = "A lucky star on a chain", for_looks = true, changes = {} },
}

--- The slots the shapes know places for.
shapes.SLOTS = {
	{ id = "sight", name = "Sight" },
	{ id = "barrel", name = "Barrel" },
	{ id = "under", name = "Grip" },
	{ id = "magazine", name = "Magazine" },
	{ id = "stock", name = "Stock" },
	{ id = "side", name = "Side" },
	{ id = "charm", name = "Charm" },
}

--- Slots whose parts go into a weapon rather than onto it, so that its own
--- picture is laid over theirs in a flat game.
shapes.INSIDE = { magazine = true, stock = true }

--- The sliders a shape takes: what each starts at and how far it goes.
shapes.SLIDERS = {
	length = { value = 1, min = 0.6, max = 1.6 },
	bulk = { value = 1, min = 0.75, max = 1.4 },
	barrel = { value = 1, min = 0.7, max = 1.8 },
	rake = { value = 17, min = 4, max = 32 },
	wear = { value = 0.25, min = 0, max = 1 },
}

local function by_id(list, id)
	for _, entry in list do
		if entry.id == id then
			return entry
		end
	end
	return nil
end

function shapes.weapon_kind(id)
	return by_id(shapes.WEAPONS, id)
end

function shapes.part_kind(id)
	return by_id(shapes.PARTS, id)
end

function shapes.style(id)
	return by_id(shapes.STYLES, id) or shapes.STYLES[1]
end

--- A slider's value from what was asked for, inside its reach.
function shapes.slider(name, value)
	local slider = shapes.SLIDERS[name]
	return math.clamp(tonumber(value) or slider.value, slider.min, slider.max)
end

-- A whole number from 0 to `most` - 1 the seed picks for `what`.
local function pick(seed: number, what: number, most: number): number
	local x = (seed * 7919 + what * 104729 + 12289) % 233280
	x = (x * 9301 + 49297) % 233280
	x = (x * 9301 + 49297) % 233280
	return math.floor(x / 233280 * most)
end

local function round(value: number): number
	return math.floor(value * 10000 + 0.5) / 10000
end

-- Each weapon's proportions: `l` long, `k` thick and `t` the barrel's
-- thickness, each 1 as drawn. `b` is the height of the bore, `r0` and `r1`
-- the body's back and front, `rt` its top, `h1` where the front ends and `m`
-- the muzzle. `slots` are places in the model's own space.
local DRAW = {}

function DRAW.rifle(l, k, t)
	local d = { b = 0.078, r0 = -0.07, r1 = 0.165, rt = 0.108, w = 0.046 * k, hr = 0.027 * k, br = 0.0092 * t, mz = 0.108, ml = 0.062, my = 0.012, sy = 0.07 }
	d.h1 = d.r1 + 0.27 * l
	d.m = d.h1 + 0.13 * l
	d.slots = {
		sight = { 0, d.rt + 0.0055, 0.035 },
		barrel = { 0, d.b, d.m - 0.002 },
		under = { 0, d.b - d.hr - 0.0062, d.r1 + 0.6 * (d.h1 - d.r1) },
		magazine = { 0, d.my, d.mz },
		stock = { 0, d.sy, d.r0 - 0.012 },
		side = { 0.46 * d.w, d.b, d.h1 - 0.07 },
		charm = { 0.4 * d.w, 0.04, d.r0 + 0.02 },
	}
	d.front = { 0, d.b - d.hr - 0.004, d.r1 + 0.5 * (d.h1 - d.r1) }
	d.irons = 0.029
	return d
end

function DRAW.compact(l, k, t)
	local d = { b = 0.074, r0 = -0.075, r1 = 0.1, rt = 0.104, w = 0.044 * k, hr = 0.027 * k, br = 0.0088 * t, mz = 0.106, ml = 0.046, my = -0.002, sy = 0.066 }
	d.h1 = 0.135 + 0.11 * l
	d.m = d.h1 + 0.03 * l
	d.slots = {
		sight = { 0, d.rt + 0.0055, 0.02 },
		barrel = { 0, d.b, d.m - 0.002 },
		under = { 0, d.b - d.hr - 0.0062, (d.mz + d.ml / 2 + d.h1) / 2 + 0.006 },
		magazine = { 0, d.my, d.mz },
		stock = { 0, d.sy, d.r0 - 0.012 },
		side = { 0.5 * d.w + 0.002, d.b - 0.004, d.h1 - 0.045 },
		charm = { 0.45 * d.w, 0.045, d.r0 + 0.02 },
	}
	d.front = { 0, d.b - d.hr - 0.002, d.h1 - 0.04 }
	d.irons = 0.023
	return d
end

function DRAW.marksman(l, k, t)
	local d = { b = 0.08, r0 = -0.1, r1 = 0.15, rt = 0.116, w = 0.046 * k, hr = 0.036 * k, br = 0.0105 * t, mz = 0.1, ml = 0.07, my = 0.012, sy = 0.066 }
	d.h1 = 0.2 + 0.19 * l
	d.m = d.h1 + 0.3 * l
	d.slots = {
		sight = { 0, d.rt + 0.0055, 0.03 },
		barrel = { 0, d.b, d.m - 0.004 },
		under = { 0, d.b - d.hr * 0.86, d.h1 - 0.05 },
		magazine = { 0, d.my, d.mz },
		stock = { 0, d.sy, d.r0 - 0.012 },
		side = { 0.48 * d.w, d.b - 0.012, d.h1 - 0.05 },
		charm = { 0.45 * d.w, 0.045, d.r0 + 0.02 },
	}
	d.front = { 0, d.b - d.hr, 0.2 }
	d.irons = 0.017
	return d
end

function DRAW.shotgun(l, k, t)
	local d = { b = 0.084, r0 = -0.08, r1 = 0.14, rt = 0.107, w = 0.044 * k, hr = 0.03, br = 0.0115 * t, mz = 0.09, ml = 0.06, my = 0.03, sy = 0.062 }
	d.h1 = 0.17 + 0.31 * l
	d.m = d.h1 + 0.05 * l
	d.p0 = 0.185
	d.p1 = d.p0 + 0.125 * l
	local low = d.b - d.br * 2.35
	d.slots = {
		sight = { 0, d.rt + 0.0055, 0.035 },
		barrel = { 0, d.b, d.m - 0.002 },
		under = { 0, low - 0.002 - d.br * 1.75, (d.p0 + d.p1) / 2 },
		stock = { 0, d.sy, d.r0 - 0.012 },
		side = { d.br * 1.15, low + 0.012, d.h1 - 0.027 },
		charm = { 0.45 * d.w, 0.045, d.r0 + 0.03 },
	}
	d.front = { 0, low - 0.002 - d.br * 1.75, (d.p0 + d.p1) / 2 }
	d.irons = 0
	d.eye_y = d.b + d.br + 0.014
	return d
end

function DRAW.launcher(l, k, t)
	local d = { b = 0.125, r0 = -0.14, r1 = 0.12, w = 0.04 * k, hr = 0.04, br = 0.041 * k * (0.75 + 0.25 * t), mz = 0, ml = 0, my = 0, sy = 0.11, p0 = 0.2 }
	d.rt = d.b + d.br + 0.022
	d.h1 = 0.13 + 0.24 * l
	d.m = d.h1 + 0.1 * l
	d.slots = {
		sight = { 0, d.rt + 0.0055, -0.01 },
		side = { d.br * 0.98, d.b, d.r1 + 0.03 },
		charm = { 0.45 * d.w, 0.05, -0.03 },
	}
	d.front = { 0, d.b - d.br - 0.045, d.p0 }
	d.irons = 0.031
	return d
end

function DRAW.pistol(l, k, t, rake)
	local d = { b = 0.062, r0 = -0.032, r1 = 0, rt = 0.0745, w = 0.028 * k, hr = 0.02, br = 0.0062 * t, mz = 0, ml = 0, my = -0.0615, sy = 0.05 }
	d.h1 = 0.04 + 0.092 * l
	d.m = d.h1 + 0.004
	local lean = math.tan(math.rad(rake))
	d.slots = {
		sight = { 0, d.rt - 0.001, d.r0 + 0.022 },
		barrel = { 0, d.b, d.m - 0.001 },
		under = { 0, 0.032, (0.074 + d.h1) / 2 },
		magazine = { 0, d.my + 0.006, 0.003 - 0.076 * lean },
		charm = { 0.4 * d.w, -0.03, -0.02 - 0.05 * lean },
	}
	d.turns = { magazine = { rake, 0, 0 } }
	d.sizes = { sight = 0.8, barrel = 0.78, under = 0.62, magazine = 0.72, charm = 0.8 }
	d.front = { 0, 0.0, 0.03 }
	d.irons = 0.0055
	return d
end

function DRAW.ray(l, k, t)
	local d = { b = 0.078, r0 = -0.06, r1 = 0.05, w = 0.04 * k, hr = 0.03, br = 0.0062 * t, mz = 0, ml = 0, my = 0, sy = 0.07 }
	d.rt = d.b + 0.034 * k
	d.c0 = 0.055
	d.c1 = d.c0 + 0.075 * l
	d.h1 = d.c1 + 0.05
	d.m = d.h1 + 0.075 * l
	d.s0 = -0.034
	d.s1 = 0.036
	d.slots = {
		sight = { 0, d.rt + 0.0095, 0 },
		barrel = { 0, d.b, d.m + 0.002 },
		magazine = { 0, d.b - 0.026 * k, 0.088 },
		side = { 0.031 * k, d.b, 0.01 },
		charm = { 0.4 * d.w, 0.045, -0.03 },
	}
	d.sizes = { magazine = 0.8, barrel = 0.85, side = 0.9 }
	d.front = { 0, d.b - 0.028 * k, d.c1 }
	d.irons = 0.01
	return d
end

function DRAW.foam(l, k, t)
	local d = { b = 0.08, r0 = -0.08, r1 = 0.1, rt = 0.126, w = 0.052 * k, hr = 0.034 * k, br = 0.0115 * t, mz = 0.128, ml = 0.056, my = 0.0, sy = 0.072 }
	d.h1 = 0.2 + 0.11 * l
	d.m = d.h1 + 0.06
	d.slots = {
		sight = { 0, d.rt + 0.0078, (0.14 + d.h1 - 0.05) / 2 },
		barrel = { 0, d.b, d.m - 0.004 },
		under = { 0, d.b - d.hr - 0.007, d.h1 - 0.075 },
		magazine = { 0, d.my, d.mz },
		stock = { 0, d.sy, d.r0 - 0.012 },
		side = { 0.5 * d.w + 0.002, d.b + 0.02, d.h1 - 0.06 },
		charm = { 0.45 * d.w, 0.05, d.r0 + 0.02 },
	}
	d.sizes = { barrel = 1.2, under = 1.1 }
	d.front = { 0, d.b - d.hr - 0.004, d.h1 - 0.05 }
	d.irons = 0.026
	return d
end

function DRAW.crossbow(l, k, t)
	local d = { b = 0.07, r0 = -0.12, r1 = 0.1, rt = 0.1, w = 0.036 * k, hr = 0.026, br = 0.006 * t, mz = 0, ml = 0, my = 0, sy = 0.058 }
	d.h1 = 0.21 + 0.13 * l
	d.m = d.h1 + 0.03
	d.reach = 0.2 + 0.09 * l
	d.bend = 0.075
	d.slots = {
		sight = { 0, d.rt + 0.0055, -0.035 },
		under = { 0, d.b - 0.026, 0.19 },
		stock = { 0, d.sy, d.r0 - 0.012 },
		side = { 0.5 * d.w, d.b - 0.014, d.h1 - 0.1 },
		charm = { 0.45 * d.w, 0.045, d.r0 + 0.03 },
	}
	d.sizes = { under = 0.8, side = 0.85 }
	d.front = { 0, d.b - 0.026, 0.2 }
	d.irons = 0.019
	return d
end

local VENTS = { "long", "holes", "slant", "none", "long", "slant" }
local NOSES = { "cut", "step", "flat" }
local LOOKS = { "split", "plain", "split" }

-- A place in the model's own space as the kit writes one.
local function in_kit(at, turn, size)
	local out = { at = { round(-at[1]) + 0, round(at[2]), round(-at[3]) } }
	if out.at[1] == 0 then
		out.at[1] = 0
	end
	if turn then
		out.turn = { -turn[1], turn[2], -turn[3] }
		for i = 1, 3 do
			if out.turn[i] == 0 then
				out.turn[i] = 0
			end
		end
	end
	if size and size ~= 1 then
		out.size = size
	end
	return out
end

local function common(options)
	local seed = math.floor(tonumber(options.seed) or 1) % 100000
	local style = shapes.style(options.style)
	return {
		kind = options.kind,
		name = options.name or options.kind,
		style = style.id,
		seed = seed,
		rake = shapes.slider("rake", options.rake),
		wear = shapes.slider("wear", options.wear),
		glow = options.glow or style.glow,
		wood = options.wood == true,
	},
		seed,
		style
end

--- A weapon of `options` ({ kind, style, seed, length, bulk, barrel, rake,
--- wear, glow, sighted, wood }): the numbers its recipe draws from, and
--- `places` for the kit: `mounts`, the `eye` it is aimed by, where the
--- `front` hand goes and the `muzzle`, all in an object's own space.
function shapes.weapon(options)
	local draw = DRAW[options.kind]
	if not draw then
		return nil
	end
	local layout, seed = common(options)
	local l, k, t =
		shapes.slider("length", options.length), shapes.slider("bulk", options.bulk), shapes.slider("barrel", options.barrel)
	local d = draw(l, k, t, layout.rake)
	for name, value in d do
		if type(value) == "number" and name ~= "irons" and name ~= "eye_y" then
			layout[name] = round(value)
		end
	end
	layout.vents = VENTS[pick(seed, 1, #VENTS) + 1]
	layout.nose = NOSES[pick(seed, 2, #NOSES) + 1]
	layout.look2 = LOOKS[pick(seed, 3, #LOOKS) + 1]
	layout.sighted = options.sighted == true
	local muzzle = { 0, d.b, d.m }
	local eye = { 0, d.eye_y or d.rt + d.irons, 0 }
	layout.points = {
		{ "muzzle", muzzle },
		{ "offHand", d.front },
		{ "sight", eye },
		-- On its right side and faced the way it fires: the engine throws a case
		-- out to the right of that.
		{ "eject", { -d.w / 2, d.b + 0.01, 0.06 } },
		-- Where its other piece and its parts hang.
		{ "workshop", { 0, 0, 0 } },
	}
	local mounts = {}
	for slot, at in d.slots do
		local turn = d.turns and d.turns[slot]
		if slot == "side" then
			-- Its foot against the side: a part that hangs under is laid over.
			turn = { 0, 0, 90 }
		end
		mounts[slot] = in_kit(at, turn, d.sizes and d.sizes[slot])
		table.insert(layout.points, { "mount_" .. slot, at })
	end
	table.sort(layout.points, function(a, b)
		return a[1] < b[1]
	end)
	return layout, {
		mounts = mounts,
		eye = in_kit(eye).at,
		front = in_kit(d.front).at,
		muzzle = in_kit(muzzle).at,
	}
end

--- A part of `options` ({ kind, style, seed, length, size, wear, glow }):
--- the numbers its recipe draws from, and the `eye` of a sight.
function shapes.part(options)
	local kind = shapes.part_kind(options.kind)
	if not kind then
		return nil
	end
	local layout, seed = common(options)
	layout.length = shapes.slider("length", options.length)
	layout.size = shapes.slider("bulk", options.size)
	layout.look2 = LOOKS[pick(seed, 3, #LOOKS) + 1]
	if layout.kind == "light" then
		layout.up = -1
	elseif layout.kind == "box_mag" then
		layout.bend = ({ 0.03, 0.012, 0.045, 0 })[pick(seed, 4, 4) + 1]
	end
	return layout, {
		eye = if kind.eye then { 0, round(kind.eye * layout.size), 0 } else nil,
	}
end

--- A workbench in a style of `options` ({ style, seed, wear, glow }): the
--- numbers its recipe draws from.
function shapes.bench(options)
	options = table.clone(options)
	options.kind = "bench"
	options.wear = options.wear or if options.style == "toy" then 0.05 else nil
	local layout, _, style = common(options)
	-- It is one model that nothing tints, so its paint is in it.
	layout.main = options.main or style.main
	return layout
end

--- What a shot throws out at the muzzle in `style`: fire, or light when it
--- shoots `energy`. Gives the numbers its recipe draws from.
function shapes.flash(style, energy: boolean?)
	local light = energy or style.id == "sci_fi"
	local layout = common({ kind = "flash", name = "flash", style = style.id, seed = 7, glow = if light then nil else "#ff8a24" })
	layout.hot = if light then "#ffffff" else "#fff0c4"
	layout.energy = energy
	return layout
end

--- The slots a kind of weapon has places for, in the order they are shown.
function shapes.slots(kind)
	local d = DRAW[kind](1, 1, 1, 17)
	local out = {}
	for _, slot in shapes.SLOTS do
		if d.slots[slot.id] then
			table.insert(out, slot.id)
		end
	end
	return out
end

return shapes
