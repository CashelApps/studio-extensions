-- The weather behaviour: plays a weather plan written in plain words
-- (sea.luau reads it) on a Cashel world. Put it on one object of the
-- scene, such as its water or its world settings. It turns the wind,
-- raises and settles the sea, brings in cloud, rain and mist, and throws
-- lightning; the boats feel its gusts where they are (aboard.luau).

local Sea = require(game.ReplicatedStorage["cashel-boats_and_sea-sea"])
local Aboard = require(game.ReplicatedStorage["cashel-boats_and_sea-aboard"])
local put = Aboard.put

local KIND = "cashel.boats_and_sea.weather"
-- How many times a second the wind and the sky move on.
local TURNS = 6

local function clamp(x, low, high)
	return math.max(low, math.min(high, x))
end

-- The plan it plays: one a rule of the game sent it, or its own setting's.
local function plan_of(self)
	local sent = game.kept("boats.plan")
	local plan = sent and Sea.read_plan(sent)
	return plan or Sea.read_plan(game.setting(self, "plan", KIND)) or Sea.read_plan("breeze 60")
end

-- Every body of water the weather raises.
local function waters(self)
	local only = game.setting(self, "water", KIND)
	local out = {}
	for _, one in if only ~= "" then Aboard.named(only) else game.objects() do
		if game.water(one) then
			table.insert(out, one)
		end
	end
	return out
end

-- The engine eases a sea into its new waves over ten seconds, so it is
-- told a new height only when it is a real step away and those are done.
local function raise(self, now, tick, rate)
	local scale = game.setting(self, "waves", KIND)
	if scale <= 0 then
		return
	end
	local height = clamp(now.waves * scale, 0, 20)
	local last = game.get(self, "boats_weather.waves")
	local since = tick - game.get(self, "boats_weather.raised")
	if math.abs(height - last) < math.max(0.05, last * 0.06) or (since < 11 * rate and last >= 0) then
		return
	end
	put(self, "boats_weather.waves", height)
	put(self, "boats_weather.raised", tick)
	for _, sea in waters(self) do
		local red, green, blue, clear = game.water(sea)
		-- Long seas come slower: a chop slaps, a storm's waves roll.
		local a_minute = 60 / math.max(3.6 * math.sqrt(math.max(height, 0.05)), 1.6)
		game.set_water(sea, red, green, blue, clear, height, a_minute, clamp(0.15 + now.force / 9, 0, 1))
	end
end

local function sky(self, now)
	if not game.setting(self, "sky", KIND) then
		return
	end
	game.set_lighting("cloud_cover", now.cloud)
	game.set_lighting("rain", now.rain)
	game.set_lighting("ground_wetness", clamp(now.rain * 1.4, 0, 1))
	-- Murk: a clear day has none, and in a hurricane or fog the far boats go.
	local murk = clamp(1 - now.clear, 0, 1)
	if murk > 0.02 then
		game.set_lighting("fog_density", 0.28 * murk * murk)
	else
		game.clear_lighting("fog_density")
	end
end

-- Lightning: every few seconds, somewhere near the players, the sky
-- brightens for a moment and the game hears where it struck, so a rule
-- can thunder, or strike a mast. `passed` is the seconds since it last
-- looked.
local function strike(self, now, tick, passed)
	local flash = game.get(self, "boats_weather.flash")
	if flash > 0 then
		local since = tick - flash
		local lit = if since < 3 then 1.6 elseif since < 6 then 0.3 elseif since < 9 then 1.1 else 0
		if since >= 9 then
			put(self, "boats_weather.flash", 0)
			game.clear_lighting("exposure_compensation")
		else
			game.set_lighting("exposure_compensation", lit)
		end
		return
	end
	local every = game.setting(self, "lightning_every", KIND)
	if not now.lightning or every <= 0 or game.random() > passed / every then
		return
	end
	put(self, "boats_weather.flash", tick)
	local near = Aboard.all("boats_ship")
	local x, z = 0, 0
	if #near > 0 then
		local at_x, _, at_z = game.position_xyz(near[game.random(#near)])
		x, z = at_x, at_z
	end
	local a, far = game.random() * math.pi * 2, 60 + game.random() * 700
	game.emit_with("boats_lightning", { x = x + math.sin(a) * far, z = z - math.cos(a) * far, metres = math.floor(far) }, self)
end

function on_tick(self, _dt)
	local tick, rate = game.tick(), game.tick_rate()
	local began = game.get(self, "boats_weather.began")
	if began < 0 then
		began = tick
		put(self, "boats_weather.began", tick)
		put(self, "boats_weather.moved", tick)
		Aboard.keep("boats.sky", self)
	end
	if tick % math.max(math.floor(rate / TURNS), 1) ~= 0 and game.get(self, "boats_weather.flash") == 0 then
		return
	end
	local now = Sea.now(plan_of(self), (tick - began) / rate, game.setting(self, "from", KIND), game.setting(self, "ease", KIND))
	local passed = (tick - game.get(self, "boats_weather.moved")) / rate
	strike(self, now, tick, passed)
	put(self, "boats_weather.blown", (game.get(self, "boats_weather.blown") + now.wind * passed) % 1000000)
	put(self, "boats_weather.moved", tick)
	local wx, wz = Sea.vector(now.wind, now.from)
	game.set_wind(clamp(wx, -100, 100), 0, clamp(wz, -100, 100))
	raise(self, now, tick, rate)
	sky(self, now)
	local was = math.floor(game.get(self, "boats_weather.force") + 0.5)
	local force = math.floor(now.force + 0.5)
	if force ~= was then
		game.emit_with(if force > was then "boats_wind_rises" else "boats_wind_drops", { force = force, word = now.word }, self)
	end
	put(self, "boats_weather.force", now.force)
	put(self, "boats_weather.wind", now.wind)
	put(self, "boats_weather.from", now.from)
	put(self, "boats_weather.rain", now.rain)
	put(self, "boats_weather.left", now.left)
	put(self, "boats_weather.next", now.next_force or -1)
	put(self, "boats_weather.gusty", game.setting(self, "gusty", KIND))
	put(self, "boats_weather.lightning", now.lightning)
end

function on_event(self, name)
	if name == "boats_weather" then
		-- A rule of the game's own changes the weather: { plan = "storm 180
		-- from west with lightning" }, or no plan to go back to its own.
		local sent = game.event_data()
		local plan = type(sent) == "table" and type(sent.plan) == "string" and Sea.read_plan(sent.plan)
		if plan then
			game.keep("boats.plan", Sea.write_plan(plan))
		else
			game.keep("boats.plan")
		end
		put(self, "boats_weather.began", game.tick())
	end
end
