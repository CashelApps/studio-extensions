-- What the Dockyard's pages show, worked out from a design: the sliders
-- turned into a boat and back, its figures and charts, and what is good or
-- bad about it in plain words. What its stages mark over the game is
-- stage.luau's.
--
-- Plain rules and numbers, touching no game: the read tools beside it
-- answer with these, and any other engine's Dockyard could too.

local Hulls = require("game/hulls")
local Sails = require("game/sails")
local Damage = require("game/damage")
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
		planing = if d.planing > 0 then Dock.knots(d.planing) else "Never: she stays down in the water",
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

-- The flooding the Holes page asks for, by the names of its sliders: which
-- hold, how big and how low the hole is, and who bails. The answer's second
-- word is how much the pump and the people clear, kilograms a second.
function Dock.holed(k, args)
	-- A pair of hands bails about half a litre a second with a bucket.
	local bail = k.d.pump + (args.hole_crew or 0) * 0.5
	return Dock.flooding(k, math.min(args.hole_hold or 1, k.d.holds), args.hole_size or 40, args.hole_low or 60, bail), bail
end

-- The flooding's moment a share of the way through it, in hundredths.
function Dock.moment(run, share)
	local at = run.seconds * share / 100
	for i = 1, #run.frames - 1 do
		if run.frames[i + 1].seconds > at then
			return run.frames[i]
		end
	end
	return run.frames[#run.frames]
end

return Dock
