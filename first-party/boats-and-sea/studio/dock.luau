-- What the Dockyard's pages show, worked out from a design: the sliders
-- turned into a boat and back, the lines of its drawings, its figures and
-- charts, and what is good or bad about it in plain words.
--
-- Plain rules and numbers, touching no game: the read tools beside it
-- answer with these, and any other engine's Dockyard could too.

local Hulls = require("game/hulls")
local Sails = require("game/sails")
local Damage = require("game/damage")
local Shapes = require("game/shapes")
local Sea = require("game/sea")

local Dock = {}

local GRAVITY = 9.81
local wind_of = Sea.wind_of

local function clamp(x, low, high)
	return math.max(low, math.min(high, x))
end

local function round(x, places)
	local by = 10 ^ (places or 0)
	return math.floor(x * by + 0.5) / by
end

-- Sliders -----------------------------------------------------------------
--
-- Most sliders say how a boat differs from what its kind has at its size,
-- in hundredths: 100 is a sloop's usual sail for that length of sloop. So
-- one slider suits a dinghy and a ship, and a longer boat grows whole.

-- The sliders in the order a design is worked out: each one's usual number
-- follows from those before it.
local SHARES = { "beam", "depth", "keel", "weight", "sail", "mast", "power", "rudder", "pump", "planing" }
local PLAIN = { "ballast", "crew", "walls", "cabin_at" }
local PICKED = { "shape", "top", "rig", "motor", "paint", "stripe", "deck", "cloth" }
local LEAST, MOST = 25, 400

-- What a kind has of `key` at its size, or for a boat whose kind has none,
-- a sensible size to scale from.
local function usual(kind, said, key)
	local d = Hulls.make(kind, said)
	local n = d[key]
	if key == "pump" and n <= 0 then
		n = math.max(d.weight * 0.0004, 0.1)
	elseif key == "keel" and n <= 0 then
		n = d.depth * 0.5
	end
	return n
end

-- The boat the panel's values describe. `kept`: numbers it has as they are,
-- past where the sliders end.
function Dock.design(v, kept)
	kept = kept or {}
	local kind = if Hulls.KINDS[v.kind or ""] then v.kind else "sloop"
	local base = Hulls.KINDS[kind]
	local said = {}
	for _, key in PICKED do
		said[key] = v[key]
	end
	for _, key in PLAIN do
		said[key] = v[key]
	end
	said.masts = v.masts and tonumber(v.masts)
	said.holds = v.holds and tonumber(v.holds)
	if kept.length then
		said.length = kept.length
	elseif v.size and v.size ~= 100 then
		said.length = round(base.length * v.size / 100, 2)
	end
	for _, key in SHARES do
		local share = v[key .. "_share"]
		if kept[key] then
			said[key] = kept[key]
		elseif share and (math.abs(share - 100) > 0.005 or ((key == "pump" or key == "keel") and base[key] <= 0)) then
			said[key] = usual(kind, said, key) * share / 100
		end
	end
	return Hulls.make(kind, said)
end

-- The panel's values for a design, and the sizes the sliders can't reach.
function Dock.values(d)
	local base = Hulls.KINDS[d.kind]
	local v = { kind = d.kind, masts = tostring(d.masts), holds = tostring(d.holds) }
	local said = { length = d.length, masts = d.masts, holds = d.holds }
	local over = {}
	local function share(key, name, now, whole)
		local x = if whole > 0 then now / whole * 100 else 100
		v[name] = round(clamp(x, if key == "pump" or key == "rudder" or key == "keel" or key == "sail" then 0 else LEAST, MOST), 2)
		if math.abs(v[name] - x) > 0.05 then
			table.insert(over, key)
		end
	end
	for _, key in PICKED do
		v[key] = d[key]
		said[key] = d[key]
	end
	for _, key in PLAIN do
		v[key] = d[key]
		said[key] = d[key]
	end
	share("length", "size", d.length, base.length)
	for _, key in SHARES do
		share(key, key .. "_share", d[key], usual(d.kind, said, key))
		said[key] = d[key]
	end
	return v, over
end

-- Words -------------------------------------------------------------------

local function knots(speed)
	local n = Sea.knots(speed)
	n = if n < 20 then round(n, 1) else math.floor(n + 0.5)
	return if n == 1 then "1 knot" else `{n} knots`
end
Dock.knots = knots

-- A length, weight or rate as people say it.
local function metres(x)
	return if x < 0.995 then `{math.floor(x * 100 + 0.5)} cm` else `{Hulls.tidy(round(x, if x < 10 then 1 else 0))} m`
end
Dock.metres = metres

local function kilograms(x)
	if x >= 10000 then
		return `{Hulls.tidy(round(x / 1000, 0))} tonnes`
	elseif x >= 1000 then
		return `{Hulls.tidy(round(x / 1000, 1))} tonnes`
	end
	return `{math.floor(x + 0.5)} kg`
end
Dock.kilograms = kilograms

local function lasting(seconds)
	if seconds < 90 then
		return `{math.floor(seconds + 0.5)} seconds`
	elseif seconds < 5400 then
		return `{math.floor(seconds / 60 + 0.5)} minutes`
	end
	return `{Hulls.tidy(round(seconds / 3600, 1))} hours`
end
Dock.lasting = lasting

-- "Sloop, 9.4 m".
function Dock.title(d)
	return `{Hulls.KINDS[d.kind].label}, {Hulls.tidy(round(d.length, 1))} m`
end

-- The same in the middle of a sentence, with its "a": "a 9.4 m sloop".
function Dock.called(d)
	local long = Hulls.tidy(round(d.length, 1))
	local whole = math.floor(d.length)
	local an = string.sub(long, 1, 1) == "8" or whole == 11 or whole == 18
	return `{if an then "an" else "a"} {long} m {string.lower(Hulls.KINDS[d.kind].label)}`
end

-- What each slider's number comes to for this boat.
function Dock.sizes(d)
	local base = Hulls.KINDS[d.kind]
	local none = "none"
	return {
		length = `{Hulls.tidy(round(d.length, 1))} m long. A {string.lower(base.label)} is usually {Hulls.tidy(base.length)} m.`,
		beam = `{Hulls.tidy(round(d.beam, 1))} m wide`,
		depth = `{Hulls.tidy(round(d.depth, 1))} m from keel line to deck`,
		weight = kilograms(d.weight),
		keel = if d.keel > 0.02 then `{metres(d.keel)} below the hull` else none,
		ballast = `{math.floor(d.ballast + 0.5)}% of the weight sits low in the keel`,
		sail = if d.rig == "none" then none else `{math.floor(d.sail + 0.5)} m² of cloth`,
		mast = if d.rig == "none" then none else `{Hulls.tidy(round(d.mast, 1))} m tall`,
		power = if d.motor == "none" then none else `{if d.power < 10 then Hulls.tidy(round(d.power, 1)) else math.floor(d.power + 0.5)} kW, {math.floor(d.power * 1.341 + 0.5)} horsepower`,
		rudder = if d.rudder > 0 then `{Hulls.tidy(round(d.rudder, 2))} m²` else "steers by its motor",
		pump = if d.pump > 0 then `{Hulls.tidy(round(d.pump, 1))} litres a second` else none,
		crew = if d.crew > 0 then `{math.floor(d.crew + 0.5)} kg of crew leaning out` else none,
		walls = `{math.floor(d.walls + 0.5)}% of the way up`,
	}
end

-- Figures -----------------------------------------------------------------

-- The hardest force the boat carries all its sail in, across the wind.
local function full_sail_to(d, boat)
	local last = 0
	for force = 2, 12 do
		if Sails.settle(boat, wind_of(force), 90).reef < 0.999 then
			break
		end
		last = force
	end
	return last
end

-- Everything known about a design, worked out once for the page.
function Dock.know(d)
	local f = Hulls.figures(d)
	local rig = Sails.RIGS[d.rig]
	local know = { d = d, f = f, sails = d.rig ~= "none" and d.sail > 0 and f.floats, high = rig.high }
	if know.sails then
		know.boat = Hulls.sailer(d, f, rig.high)
		know.brisk = Sails.settle(know.boat, wind_of(5), 100)
	end
	know.ship = Damage.ship(d, f.volume)
	return know
end

local function planes(d)
	return Hulls.settings(d).planing
end

-- What is good or bad about the boat, the worst first: each has a `tone`
-- (error, warning, success or info), a few words and why.
function Dock.verdicts(k)
	local d, f = k.d, k.f
	local out = {}
	local function say(tone, words, why)
		table.insert(out, { tone = tone, words = words, why = why, icon = if tone == "error" then "alert" elseif tone == "warning" then "warning" else "circleCheck" })
	end
	if not f.floats then
		say("error", "Too heavy to float", `The hull lifts {kilograms(f.volume * Hulls.WATER)} and the boat weighs {kilograms(d.weight)}. Make it lighter, wider or deeper.`)
		return out
	end
	local side = f.side / d.depth
	if side < 0.12 and d.shape ~= "raft" then
		say("warning", "Sits very low", `Only {metres(f.side)} of side shows, so waves come aboard. Make it lighter or deeper.`)
	elseif side < 0.12 then
		say("accent", "Awash in waves", "A raft lies low, and waves wash over it. It can't fill, so that does no harm.")
	else
		say("success", "Floats well", `{metres(f.side)} of side shows over the water, and it carries {kilograms(f.spare)} more before it goes under.`)
	end
	if f.stiff <= 0 then
		say("error", "Falls over by itself", "It is top-heavy. Give it more beam, more weight in the keel or a lower mast.")
	elseif f.vanishes >= 150 then
		say("success", "Always comes back up", "It rights itself from any lean, even upside down.")
	elseif f.vanishes >= 105 then
		say("success", "Hard to capsize", `It comes back up from a lean of {math.floor(f.vanishes)}°.`)
	elseif f.vanishes >= 62 then
		say("accent", "Can be capsized", `It comes back up from a lean of {math.floor(f.vanishes)}°. Past that it goes over and stays there until put back.`)
	else
		say("warning", "Easy to tip over", `Past a lean of {math.floor(f.vanishes)}° it goes over. More beam or more weight in the keel helps.`)
	end
	if d.rig == "none" and d.motor == "none" then
		say("warning", "Nothing drives it", "Give it a rig or a motor. It can still be towed or drift.")
	end
	if k.sails then
		local to = full_sail_to(d, k.boat)
		k.full_to = to
		if to < 3 then
			say("warning", "Too much sail", "It has to reef in anything over a light breeze. Take some sail off, or give it more beam or keel weight.")
		elseif to >= 8 then
			say("accent", "Could carry more sail", `It keeps all its sail up in a {Sea.word(math.min(to, 12))}, so it is slow in light winds.`)
		else
			say("success", "Well matched sails", `It carries all its sail up to a {Sea.word(to)}, then reefs by itself.`)
		end
	end
	local rises = planes(d)
	if rises > 0 then
		if f.top_speed >= rises then
			say("success", "Rises onto the water", `It lifts at {knots(rises)} and tops out at {knots(f.top_speed)}.`)
		else
			say("warning", "Never gets up on the water", `It needs {knots(rises)} to rise and only makes {knots(f.top_speed)}. Give it more power or less weight.`)
		end
	end
	if d.shape == "raft" then
		say("success", "Can't be sunk", "Solid logs float whatever happens to them.")
	else
		-- A bad hole low down with nobody mending it, amidships and in the
		-- bow, whose flooding also pulls it down by the head.
		local middle = Dock.flooding(k, math.ceil(d.holds / 2), 40, 80, 0)
		local bow = if d.holds >= 2 then Dock.flooding(k, 1, 40, 80, 0) else middle
		local waves = if (Damage.OPEN[d.top] or 0) > 0.5 then " A big sea over the side fills it too." else ""
		if middle.state ~= "sinks" and bow.state ~= "sinks" then
			say("success", "Survives a bad hole", if d.holds >= 2 then "Holed low down and left alone, one hold fills and its walls keep the rest dry." else "Holed low down and left alone, it settles but stays up.")
		elseif middle.state ~= "sinks" then
			say("accent", "Survives a hole amidships", `Holed low in the bow and left alone, it goes down by the head and sinks in about {lasting(bow.seconds)}.{waves}`)
		else
			say("accent", if d.holds >= 2 then "Floods hold by hold" else "One open hull", `A bad hole low down sinks it in about {lasting(middle.seconds)} unless someone mends it.{waves}`)
		end
	end
	local order = { error = 1, warning = 2, accent = 3, success = 4 }
	table.sort(out, function(a, b)
		return order[a.tone] < order[b.tone]
	end)
	return out
end

-- The numbers under the drawing: each a few words and its value.
function Dock.figures(k)
	local d, f = k.d, k.f
	local out = {}
	local function row(label, value)
		table.insert(out, { label = label, value = value })
	end
	row("Needs water", `{metres(f.needs)} deep`)
	row("Side showing", metres(math.max(f.side, 0)))
	row("Carries", kilograms(math.max(f.spare, 0)))
	if d.motor ~= "none" then
		row(if d.motor == "oars" then "Under oars" else "Under power", knots(f.top_speed))
	end
	if k.sails then
		row("Under sail, force 5", knots(k.brisk.speed))
	end
	row("Rolls in", if f.rolls > 0 then `{Hulls.tidy(round(f.rolls, 1))} s` else "falls over")
	return out
end

-- Drawings ----------------------------------------------------------------
--
-- A drawing in a panel has the same lines whatever the boat, and only their
-- numbers move, so each line here has a fixed count of points. A line a
-- boat doesn't have is drawn at nothing.

local function put(out, name, ring, count, to)
	for i = 1, count do
		local p = ring[math.min(i, #ring)] or { 0, 0 }
		local x, y = to(p[1], p[2])
		out[name .. "x" .. i], out[name .. "y" .. i] = round(x, 1), round(y, 1)
	end
end

Dock.SIDE = { w = 640, h = 380, hull = 51, sails = 10, masts = 3, walls = 5 }

-- The boat from its side, bow to the left, afloat at rest.
function Dock.side(k)
	local d, f = k.d, k.f
	local size = Dock.SIDE
	local lines = Shapes.blueprint(d, Hulls.boxes(d))
	local left, right, low, high = math.huge, -math.huge, math.huge, -math.huge
	for _, group in { lines.side, lines.sails } do
		for _, ring in group do
			for _, p in ring do
				left, right = math.min(left, p[1]), math.max(right, p[1])
				low, high = math.min(low, p[2]), math.max(high, p[2])
			end
		end
	end
	local middle = if f.floats then f.middle else d.depth / 2
	-- Room for a person beside it, and for the marks of its sizes.
	high = math.max(high, middle + 2.4)
	local scale = math.min((size.w - 150) / (right - left), (size.h - 84) / (high - low))
	local spare = (size.h - 84) - (high - low) * scale
	local water = 26 + (high - middle) * scale + spare * 0.7
	local centre = (left + right) / 2
	local mid = size.w / 2 + 18
	local function to(z, y)
		return mid + (z - centre) * scale, water - (y - middle) * scale
	end
	local out = { water = round(water, 1), scale = round(scale, 3) }
	put(out, "h", lines.side[1], size.hull, to)
	-- The rest of the side lines by what they are, in the order drawn.
	local at = 2
	local box = nil
	for _, one in Hulls.boxes(d) do
		if one.name == "top" then
			box = one
		end
	end
	out.top = if box then 1 else 0
	put(out, "c", if box then lines.side[at] else { { 0, 0 } }, 4, to)
	if box then
		at += 1
	end
	local keel = d.keel > 0.02 and d.shape ~= "raft"
	out.fin = if keel then 1 else 0
	put(out, "k", if keel then lines.side[at] else { { 0, 0 } }, 4, to)
	if keel then
		at += 1
	end
	for i = 1, size.masts do
		local mast = lines.side[at + i - 1]
		out["m" .. i] = if mast then 1 else 0
		put(out, "m" .. i, mast or { { 0, 0 } }, 2, to)
	end
	for i = 1, size.sails do
		local sail = lines.sails[i]
		out["s" .. i] = if sail then 1 else 0
		put(out, "s" .. i, sail or { { 0, 0 } }, 4, to)
	end
	for i = 1, size.walls do
		local shown = i < d.holds and d.walls > 0
		local z = (i / d.holds - 0.5) * d.length * 0.9
		out["w" .. i] = if shown then 1 else 0
		put(out, "w" .. i, { { z, -d.depth * 0.42 }, { z, -d.depth * 0.42 + d.depth * 0.84 * d.walls / 100 } }, 2, to)
	end
	-- Its sizes, marked under and beside it.
	local x1 = to(-d.length / 2, 0)
	local x2 = to(d.length / 2, 0)
	local deep = water + f.needs * scale
	out.x1, out.x2, out.deep, out.under = round(x1, 1), round(x2, 1), round(deep, 1), round(math.min(math.max(deep, water + 14) + 20, size.h - 20), 1)
	out.middle = round((x1 + x2) / 2, 1)
	out.length_words = `{Hulls.tidy(round(d.length, 1))} m`
	out.needs_words = metres(f.needs)
	out.needs_y = round((water + deep) / 2 + 4, 1)
	local _, balance = to(0, f.centre)
	local weight_x = to(0, 0)
	out.gx, out.gy = round(weight_x, 1), round(balance, 1)
	-- A person 1.75 m tall, standing at the water's edge for size.
	out.person = round(scale * 1.75, 2)
	return out
end

Dock.END = { w = 440, h = 300, rings = 3, ring = 22 }

-- The boat from astern, leaned over by `heel` degrees, with the push of the
-- water and its weight: to the drawing's own scale.
function Dock.leaning(k, heel)
	local d, f = k.d, k.f
	local size = Dock.END
	local a = Hulls.floats(d)
	local boxes = Hulls.boxes(d)
	local lines = Shapes.blueprint(d, boxes)
	local wide = math.max(d.beam, (d.depth + d.keel) * 1.3, 0.5)
	local scale = math.min(size.w * 0.46 / wide, size.h * 0.42 / (d.depth + d.keel))
	local surface, arm, deep = Hulls.lean(a, heel)
	local water = size.h * 0.56
	local cx = size.w / 2
	local g = water + (surface or 0) * scale
	local out = { water = water, gx = cx, gy = round(g, 1), turn = heel }
	-- Drawn about its balance point, so the drawing turns as the boat does.
	local function to(x, y)
		return x * scale, -(y - a.centre) * scale
	end
	local rings, posts, cabin, deck = {}, {}, nil, nil
	for _, ring in lines.end_on do
		if #ring == 4 then
			cabin = ring
		elseif #ring == 2 and ring[1][2] == ring[2][2] then
			deck = ring
		elseif #ring == 2 then
			table.insert(posts, ring)
		else
			table.insert(rings, ring)
		end
	end
	if d.shape == "raft" then
		local w, h = d.beam / 2, d.depth / 2
		rings = { { { -w, h }, { -w, -h }, { w, -h }, { w, h } } }
	end
	for i = 1, size.rings do
		local ring = rings[i]
		out["r" .. i] = if ring then 1 else 0
		put(out, "r" .. i, ring or { { 0, 0 } }, size.ring, to)
	end
	out.top = if cabin then 1 else 0
	put(out, "c", cabin or { { 0, 0 } }, 4, to)
	out.deck = if deck then 1 else 0
	put(out, "d", deck or { { 0, 0 } }, 2, to)
	local fin, mast = nil, nil
	for _, post in posts do
		if post[2][2] < post[1][2] then
			fin = post
		else
			mast = post
		end
	end
	out.fin = if fin then 1 else 0
	put(out, "k", fin or { { 0, 0 } }, 2, to)
	out.mast = if mast then 1 else 0
	if mast then
		-- A tall mast is drawn as long as the sheet has room for.
		local up, side = math.cos(math.rad(heel)), math.abs(math.sin(math.rad(heel)))
		local room = math.min((if up > 0 then g else size.h - g) / math.max(math.abs(up), 0.01), size.w / 2 / math.max(side, 0.01)) - 10
		mast = { mast[1], { mast[2][1], math.min(mast[2][2], a.centre + room / scale) } }
	end
	put(out, "m", mast or { { 0, 0 } }, 2, to)
	local rights = arm > 0 or math.abs(heel) < 0.5
	out.up = if rights then 1 else 0
	out.over = if rights then 0 else 1
	out.bx = round(clamp(cx + arm * scale, 20, size.w - 20), 1)
	out.by = round(clamp(g - deep * scale, 20, size.h - 20), 1)
	out.arm = arm
	out.floats = surface ~= nil
	return out
end

-- Charts ------------------------------------------------------------------

-- How hard the boat comes back at each lean, and the lean a wind on its
-- sails holds it at, both as an arm in metres.
function Dock.righting(k, force)
	local d, f = k.d, k.f
	local rows = {}
	local push = 0
	if k.sails then
		local wind = wind_of(force)
		-- Square across the wind, all sail up, hauled in as a surprised
		-- crew has it.
		local pull = Sails.pull(d.rig, d.sail, wind, 80, Sails.best_sheet(d.rig, 80), 0)
		push = math.abs(pull.side) * k.boat.lever / (d.weight * GRAVITY)
	end
	local settles = nil
	for _, p in f.curve do
		local wind = push * math.cos(math.rad(math.min(p.heel, 90))) ^ 2
		table.insert(rows, { heel = p.heel, arm = round(p.arm, 4), wind = if p.heel <= 90 and k.sails then round(wind, 4) else nil })
		if k.sails and not settles and p.heel > 0 and p.arm >= wind then
			settles = p.heel
		end
	end
	local at_rest = nil
	if settles then
		local a, b = f.curve[math.floor(settles / 5)], f.curve[math.floor(settles / 5) + 1]
		local function wind(h)
			return push * math.cos(math.rad(h)) ^ 2
		end
		local da, db = wind(a.heel) - a.arm, b.arm - wind(b.heel)
		at_rest = a.heel + 5 * da / math.max(da + db, 1e-9)
	end
	return rows, at_rest
end

-- The boat's speed at every angle to the wind, as a drawing in rings of
-- speed and as words. The wind comes from the top.
Dock.POLAR = { w = 440, h = 440, points = 72 }

function Dock.polar(k, force)
	local size = Dock.POLAR
	local out = {}
	local wind = wind_of(force)
	local cx, cy = size.w / 2, size.h / 2
	local far = size.w / 2 - 34
	if not k.sails then
		for i = 1, size.points do
			out["px" .. i], out["py" .. i] = cx, cy
		end
		out.ring1, out.ring2, out.ring3, out.up, out.ux, out.uy, out.dx, out.dy = "", "", "", 0, cx, cy, cx, cy
		return out, nil
	end
	local polar = Sails.polar(k.boat, wind, 5)
	local top = math.max(Sea.knots(polar.top), 0.5)
	-- Three rings at whole numbers of knots that hold the fastest point.
	local step = 1
	for _, by in { 1, 2, 3, 4, 5, 8, 10, 15, 20, 30 } do
		step = by
		if by * 3 >= top then
			break
		end
	end
	local scale = far / (step * 3)
	local function speed_at(angle)
		local size_of = math.abs(angle)
		if size_of < 30 then
			-- Closer than any boat sails: it slows to nothing in the wind's eye.
			local first = polar.points[1]
			return Sea.knots(first.speed) * clamp((size_of - 12) / 18, 0, 1)
		end
		local i = math.min(math.floor((size_of - 30) / 5) + 1, #polar.points - 1)
		local a, b = polar.points[i], polar.points[i + 1]
		return Sea.knots(a.speed + (b.speed - a.speed) * (size_of - a.angle) / 5)
	end
	local function at(angle, speed)
		local r = math.rad(angle)
		return cx + math.sin(r) * speed * scale, cy - math.cos(r) * speed * scale
	end
	for i = 1, size.points do
		local angle = (i - 1) * 360 / size.points
		local x, y = at(angle, speed_at(if angle > 180 then 360 - angle else angle))
		out["px" .. i], out["py" .. i] = round(x, 1), round(y, 1)
	end
	for ring = 1, 3 do
		out["ring" .. ring] = `{step * ring} kn`
	end
	out.up = 1
	out.ux, out.uy = at(polar.up, Sea.knots(polar.up_speed))
	out.dx, out.dy = at(polar.down, Sea.knots(polar.down_speed))
	for _, key in { "ux", "uy", "dx", "dy" } do
		out[key] = round(out[key], 1)
	end
	return out, polar
end

-- What the motor pushes and what the water holds back, by speed.
function Dock.pushing(k)
	local d, f = k.d, k.f
	local rows = {}
	if not f.floats or d.power <= 0 then
		return rows
	end
	local a = Hulls.floats(d)
	local to = math.max(f.top_speed * 1.25, 1.5)
	local unit = if d.weight > 20000 then 1000 else 1
	for i = 0, 24 do
		local speed = to * i / 24
		table.insert(rows, {
			knots = round(Sea.knots(speed), 1),
			push = round(Hulls.push(d, speed) / unit, 2),
			drag = round((Hulls.drag(d, a, speed)) / unit, 2),
		})
	end
	return rows, if unit == 1000 then "kN" else "N"
end

-- Holes -------------------------------------------------------------------

Dock.HOLD = { w = 640, h = 300 }

-- Plays a holed boat's flooding in still water: how full each hold is and
-- how low and how far down by the bow it lies, moment by moment.
function Dock.flooding(k, hold, share, low, bail)
	local d, f, ship = k.d, k.f, k.ship
	local holds = Damage.dry(ship)
	local index = clamp(math.floor(hold + 0.5), 1, d.holds)
	-- The hole's size as a share of the biggest a blow can make here.
	local most = d.depth * d.length / d.holds * 0.06
	local area = most * (share / 100) ^ 2
	local high = -d.depth / 2 + (d.depth / 2 + f.middle) * (1 - low / 100) * 0.96
	Damage.breach(holds, index, area, high, 0)
	-- How the hull settles with water aboard, looked up between a few loads.
	local a = Hulls.floats(d)
	local dry = a.mass
	local all = ship.each * ship.holds
	local deeps = {}
	for i = 0, 24 do
		a.mass = dry + all * i / 24
		local at = Hulls.lean(a, 0)
		deeps[i] = if at then at + a.centre else nil
	end
	local function middle_at(water)
		local x = clamp(water / all, 0, 1) * 24
		local i = math.min(math.floor(x), 23)
		local from, to = deeps[i], deeps[i + 1]
		if not from or (not to and x > i) then
			return nil
		end
		return if to then from + (to - from) * (x - i) else from
	end
	-- How far the bow goes down for the water at each end.
	local stiff = d.weight * GRAVITY * d.length * d.length / (12 * math.max(f.draft, 0.05))
	local frames = {}
	local seconds, water, pitch = 0, 0, 0
	local rate0 = nil
	local middle = middle_at(0)
	local state = "stays up"
	local still = 0
	local last = 7200
	while seconds < last and middle do
		-- Small steps at first, longer as it goes on.
		local dt = clamp(seconds / 60, 0.25, 6)
		if #frames == 0 or seconds - frames[#frames].seconds >= math.max(seconds * 0.02, 0.5) then
			local frame = { seconds = seconds, water = water, middle = middle, pitch = pitch, holds = {} }
			for i, h in holds do
				frame.holds[i] = h.water / ship.each
			end
			table.insert(frames, frame)
		end
		local lean = math.rad(pitch)
		local flow = Damage.step(ship, holds, function(i)
			return middle - Damage.along(ship, i) * math.tan(lean)
		end, middle + math.abs(math.tan(lean)) * d.length * 0.45 - d.depth / 2, bail, dt)
		rate0 = rate0 or flow.entering
		local _, trim = Damage.moments(ship, holds, 0, pitch)
		pitch = pitch + (clamp(math.deg(trim / stiff), -28, 28) - pitch) * math.min(dt / 4, 1)
		still = if math.abs(flow.total - water) < all * 1e-5 * dt then still + dt else 0
		water = flow.total
		seconds += dt
		middle = middle_at(water)
		if still > 20 then
			break
		end
	end
	if not middle then
		state = "sinks"
	elseif water < all * 0.002 then
		state = "stays dry"
	end
	local holds_now = {}
	for i, h in holds do
		holds_now[i] = h.water / ship.each
	end
	table.insert(frames, { seconds = seconds, water = water, middle = middle, pitch = pitch, holds = holds_now, gone = middle == nil })
	return { state = state, seconds = seconds, water = water, frames = frames, rate = rate0 or 0, area = area, hold = index, high = high, all = all }
end

-- The boat in the flooding's drawing at a share of the way through it.
-- How many points across a hold's water is drawn with.
local TANK = 12

-- Where an outline's bottom and top are at `z` along it.
local function within(ring, z)
	local low, high = math.huge, -math.huge
	for i, a in ring do
		local b = ring[i % #ring + 1]
		if (a[1] <= z) ~= (b[1] <= z) then
			local y = a[2] + (b[2] - a[2]) * (z - a[1]) / (b[1] - a[1])
			low, high = math.min(low, y), math.max(high, y)
		end
	end
	if low > high then
		return 0, 0
	end
	return low, high
end

function Dock.holed(k, run, share)
	local d = k.d
	local size = Dock.HOLD
	local at = run.seconds * share / 100
	local frame = run.frames[#run.frames]
	for i = 1, #run.frames - 1 do
		if run.frames[i + 1].seconds > at then
			frame = run.frames[i]
			break
		end
	end
	local lines = Shapes.blueprint(d, Hulls.boxes(d))
	local scale = math.min((size.w - 90) / d.length, (size.h * 0.62) / (d.depth + d.keel + 0.5))
	local water = size.h * 0.52
	local middle = frame.middle or (d.depth / 2 + d.depth * 0.35)
	local out = { water = water, turn = round(-frame.pitch, 2), cx = size.w / 2, cy = round(water + middle * scale, 1) }
	local function to(z, y)
		return z * scale, -y * scale
	end
	local hull = lines.side[1]
	put(out, "h", hull, Dock.SIDE.hull, to)
	-- Water lies level however the hull does, so its surface slopes across
	-- the hull's own lines by as much as the hull is pitched.
	local slope = math.tan(math.rad(out.turn))
	local bow, stern = math.huge, -math.huge
	for _, p in hull do
		bow, stern = math.min(bow, p[1]), math.max(stern, p[1])
	end
	for i = 1, 6 do
		local there = i <= d.holds
		out["o" .. i] = if there then 1 else 0
		-- The end holds run out to the bow and the stern.
		local z1 = if i == 1 then bow + 0.01 else ((i - 1) / d.holds - 0.5) * d.length * 0.86
		local z2 = if i == d.holds then stern - 0.01 else (i / d.holds - 0.5) * d.length * 0.86
		local full = if there then clamp(frame.holds[i] or 0, 0, 1) else 0
		local floors, tops, wide, room = {}, {}, {}, 0
		for j = 1, TANK do
			-- Closer together towards the bow and the stern, where the hull bends.
			local t = (j - 1) / (TANK - 1)
			if i == 1 and i == d.holds then
				t = t * t * (3 - 2 * t)
			elseif i == 1 then
				t = t * t
			elseif i == d.holds then
				t = 1 - (1 - t) * (1 - t)
			end
			local z = z1 + (z2 - z1) * t
			local low, high = within(hull, z)
			floors[j] = { z, low }
			tops[j] = high
		end
		for j = 1, TANK do
			wide[j] = (floors[math.min(j + 1, TANK)][1] - floors[math.max(j - 1, 1)][1]) / 2
			room += (tops[j] - floors[j][2]) * wide[j]
		end
		local low, high = -d.depth * 2, d.depth * 2
		for _ = 1, 24 do
			local level, held = (low + high) / 2, 0
			for j, at_ in floors do
				held += (clamp(level + at_[1] * slope, at_[2], tops[j]) - at_[2]) * wide[j]
			end
			if held < room * full then
				low = level
			else
				high = level
			end
		end
		local ring = table.clone(floors)
		for j = TANK, 1, -1 do
			table.insert(ring, { floors[j][1], if full > 0 then clamp(low + floors[j][1] * slope, floors[j][2], tops[j]) else floors[j][2] })
		end
		put(out, "t" .. i, ring, TANK * 2, to)
		local wall = i < d.holds and d.walls > 0
		out["w" .. i] = if wall then 1 else 0
		out["wx" .. i] = round(z2 * scale, 1)
		out["wy" .. i] = round(-(floors[TANK][2] + (tops[TANK] - floors[TANK][2]) * d.walls / 100) * scale, 1)
		out["wf" .. i] = round(-floors[TANK][2] * scale, 1)
	end
	local hole = ((run.hold - 0.5) / d.holds - 0.5) * d.length * 0.86
	local low, high = within(hull, hole)
	out.hx = round(hole * scale, 1)
	out.hy = round(-clamp(run.high, low, high) * scale, 1)
	out.hr = round(clamp(math.sqrt(run.area / math.pi) * scale * 1.6, 4, 22), 1)
	return out, frame
end

return Dock
