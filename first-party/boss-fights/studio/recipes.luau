-- Fights to start from. Each is a whole one: its fighters with their
-- attacks and phases, the waves they come in and a plain body to stand in
-- until the game has its own. They are written for a player with 100 health
-- who walks 5 metres a second; `fit` makes one right for the game's player,
-- and keeps every attack one that can be dodged.
local Rules = require("../game/rules")

local Recipes = {}

---------------------------------------------------------------------------
-- Attacks used by more than one fighter, and offered on their own.
---------------------------------------------------------------------------

local ATTACKS = {
	sweep = {
		about = "A wide swing at whoever stands in front",
		id = "sweep", name = "Sweep", shape = "cone", at = "ahead", radius = 4.2, angle = 130, near = 0, far = 4,
		warn = 0.9, lock = 0.7, damage = 16, push = 6, cooldown = 1.6, rest = 0.7, weight = 3,
	},
	slam = {
		about = "A heavy blow on the ground ahead",
		id = "slam", name = "Slam", shape = "circle", at = "ahead", radius = 2.6, near = 1, far = 5.2,
		warn = 1, lock = 0.65, damage = 22, push = 8, cooldown = 3.5, rest = 1, weight = 2,
	},
	drop = {
		about = "A circle that follows the player, then lands",
		id = "drop", name = "Falling rock", shape = "circle", at = "target", radius = 2.2, near = 0, far = 16,
		warn = 1.2, lock = 0.75, damage = 16, push = 4, cooldown = 4, rest = 0.6,
	},
	rain = {
		about = "Circles all round the player, one after another",
		id = "rain", name = "Rain of embers", shape = "circle", at = "around", radius = 1.7, count = 7, every = 0.2,
		spread = 5.5, near = 0, far = 20, warn = 1.1, lock = 0.7, damage = 14, push = 3, cooldown = 7, rest = 1,
	},
	shockwave = {
		about = "A ring round the fighter: step in close to be safe",
		id = "shockwave", name = "Shockwave", shape = "ring", at = "self", radius = 7.5, inner = 2.8, near = 2.5, far = 7.8,
		warn = 1.3, damage = 18, push = 9, cooldown = 8, rest = 1.1,
	},
	waves = {
		about = "Three rings that run outwards, each to be stepped through",
		id = "waves", name = "Three waves", shape = "ring", at = "self", radius = 3.4, inner = 1.4, count = 3, every = 0.55,
		spread = 3, near = 0, far = 10, warn = 1.2, damage = 16, push = 6, cooldown = 9, rest = 1.2,
	},
	charge = {
		about = "A line the fighter runs along",
		id = "charge", name = "Charge", shape = "line", at = "ahead", length = 11, width = 2.2, near = 4.5, far = 11,
		warn = 0.95, lock = 0.55, strike = 0.45, lunge = 9.5, damage = 22, push = 10, cooldown = 6, rest = 1.4,
	},
	beam = {
		about = "A long, thin line across the ground",
		id = "beam", name = "Beam", shape = "line", at = "ahead", length = 18, width = 1.5, near = 3, far = 17,
		warn = 1.1, lock = 0.5, strike = 0.4, damage = 20, push = 4, cooldown = 7, rest = 1.1,
	},
	spokes = {
		about = "Lines out of the fighter in every direction",
		id = "spokes", name = "Spokes", shape = "line", at = "self", length = 15, width = 1.4, count = 6, every = 0,
		near = 0, far = 14, warn = 1.2, strike = 0.3, damage = 18, push = 5, cooldown = 6, rest = 1,
	},
	star = {
		about = "A cross on the player, then the same turned",
		id = "star", name = "Star", shape = "cross", at = "target", length = 6.5, width = 1.3, count = 2, every = 0.6,
		near = 0, far = 18, warn = 1.2, lock = 0.7, damage = 17, push = 4, cooldown = 8, rest = 1,
	},
	burst = {
		about = "A circle round the fighter that throws players back",
		id = "burst", name = "Burst", shape = "circle", at = "self", radius = 3.6, near = 0, far = 3.4,
		warn = 1.05, damage = 14, push = 13, cooldown = 4.5, rest = 0.7, weight = 2,
	},
	bolts = {
		about = "Three shots in a fan",
		id = "bolts", name = "Bolts", shape = "shot", at = "ahead", radius = 0.35, length = 18, speed = 11, count = 3, every = 0,
		fan = 14, near = 3, far = 17, warn = 0.7, lock = 0.4, damage = 9, push = 3, cooldown = 1.8, rest = 0.6, weight = 3,
	},
	volley = {
		about = "Slow shots out in every direction, to walk between",
		id = "volley", name = "Volley", shape = "shot", at = "self", radius = 0.35, length = 18, speed = 6, count = 12, every = 0,
		near = 0, far = 17, warn = 0.8, damage = 10, push = 3, cooldown = 4, rest = 0.8, weight = 2,
	},
	thrust = {
		about = "A quick, narrow lunge",
		id = "thrust", name = "Thrust", shape = "line", at = "ahead", length = 4.8, width = 1, near = 0, far = 4.6,
		warn = 0.75, lock = 0.55, strike = 0.15, lunge = 2.4, damage = 13, push = 3, cooldown = 1.4, rest = 0.6, weight = 3,
	},
}
Recipes.ATTACKS = ATTACKS
Recipes.ATTACK_ORDER = {
	"sweep", "slam", "thrust", "charge", "drop", "rain", "burst", "shockwave", "waves", "beam", "spokes", "star", "bolts", "volley",
}

-- One of those attacks, with some of it changed.
local function attack(name, changes)
	local out = {}
	for key, value in pairs(ATTACKS[name]) do
		if key ~= "about" then
			out[key] = value
		end
	end
	for key, value in pairs(changes or {}) do
		out[key] = value
	end
	return out
end
Recipes.attack = attack

---------------------------------------------------------------------------
-- Those who come to help
---------------------------------------------------------------------------

local function soldier(name, body)
	return {
		name = name, role = "soldier", health = 40, sight = 18, keep = 1.9, speed = 3.4, turn = 300,
		attacks = {
			attack("sweep", { id = "cut", name = "Cut", radius = 2.4, angle = 90, far = 2.2, warn = 0.7, lock = 0.55, damage = 9, push = 3, cooldown = 1.8, rest = 0.6 }),
			attack("thrust", { id = "lunge", name = "Lunge", near = 2, far = 4.6, warn = 0.75, damage = 10, cooldown = 4, weight = 1 }),
		},
	}, body or "soldier"
end

local function archer(name)
	return {
		name = name, role = "shooter", health = 26, sight = 20, keep = 9, speed = 3, turn = 260,
		attacks = {
			attack("bolts", { id = "arrow", name = "Arrow", count = 1, damage = 9, cooldown = 2.6, warn = 0.75, lock = 0.35, speed = 13 }),
		},
	}, "archer"
end

local function critter(name)
	return {
		name = name, role = "helper", health = 18, sight = 20, keep = 1.4, speed = 5.2, turn = 420,
		attacks = {
			attack("burst", { id = "snap", name = "Snap", radius = 1.6, far = 1.5, warn = 0.75, damage = 7, push = 3, cooldown = 1.6, rest = 0.8 }),
		},
	}, "critter"
end

---------------------------------------------------------------------------
-- The fights
---------------------------------------------------------------------------

-- Each gives its fighters (the first leads), its waves by their places in
-- that list and how it is won. `strikes` makes its blows as heavy as a fair
-- fight wants: practice fights on paper set it.
local FIGHTS = {
	guardian = {
		label = "Guardian", wide = 24, icon = "shield", strikes = 0.85, name = "The Gatekeeper",
		about = "Slow and heavy. Wide swings, a shockwave that is safe up close, a charge, and guards at half health.",
		make = function()
			local guard, guard_body = soldier("Gate guard")
			return {
				{
					id = "gatekeeper", body = "giant", raw = {
						name = "The Gatekeeper", title = "Last of the wall", role = "boss", health = 600, sight = 20, keep = 2.6,
						speed = 2.8, turn = 170, stance = 90, stagger = 2.4,
						attacks = {
							attack("sweep"), attack("slam"), attack("shockwave"), attack("charge"),
							attack("waves", { phases = { 2 }, weight = 1.5 }),
						},
						phases = {
							{ name = "On guard" },
							{ name = "Unbound", at = 0.5, speed = 1.25, damage = 1.15, pace = 1.25, roar = 1.4, call = "guard", count = 2 },
						},
					},
				},
				{ id = "guard", body = guard_body, raw = guard },
			}, { { { 1, 1 } } }, { win = "boss", turns = 1 }
		end,
	},
	beast = {
		label = "Beast", wide = 28, icon = "paw", strikes = 0.65, name = "Old Thornback",
		about = "Fast and wild. Bites in twos, pounces from afar, whips its tail and gets quicker as it is hurt.",
		make = function()
			local cub, cub_body = critter("Thornling")
			return {
				{
					id = "thornback", body = "beast", raw = {
						name = "Old Thornback", title = "Terror of the hollow", role = "boss", health = 520, sight = 22, keep = 2,
						speed = 4.6, turn = 320, stance = 70, stagger = 2,
						attacks = {
							attack("sweep", { id = "bite", name = "Bite", radius = 2.8, angle = 80, far = 2.7, warn = 0.75, lock = 0.55, damage = 12, cooldown = 1.3, rest = 0.5, next = "rake" }),
							attack("sweep", { id = "rake", name = "Rake", radius = 3.2, angle = 110, far = 3.2, warn = 0.85, lock = 0.7, damage = 12, rest = 0.9, weight = 0 }),
							attack("drop", { id = "pounce", name = "Pounce", radius = 2.4, near = 3, far = 11, warn = 1, lock = 0.6, lunge = 8, strike = 0.35, damage = 18, push = 8, rest = 1.1, weight = 2 }),
							attack("burst", { id = "tail", name = "Tail whip", radius = 3.3, far = 2.6, warn = 1.1, weight = 1 }),
							attack("charge", { id = "stampede", name = "Stampede", length = 13, width = 2, near = 3.5, far = 14, lunge = 12, damage = 20, phases = { 2, 3 } }),
						},
						phases = {
							{ name = "Prowling" },
							{ name = "Wounded", at = 0.6, speed = 1.15, pace = 1.2, roar = 0.8, call = "cub", count = 2 },
							{ name = "Frenzied", at = 0.25, speed = 1.3, damage = 1.1, pace = 1.45, roar = 1 },
						},
					},
				},
				{ id = "cub", body = cub_body, raw = cub },
			}, { { { 1, 1 } } }, { win = "boss" }
		end,
	},
	caster = {
		label = "Caster", wide = 28, icon = "flame", strikes = 0.95, name = "The Ember Seer",
		about = "Keeps away and fills the ground with fire. Bolts, a rain of embers, a beam, and a burst for those who get close.",
		make = function()
			return {
				{
					id = "seer", body = "robed", raw = {
						name = "The Ember Seer", title = "Who saw it burn", role = "boss", health = 380, sight = 24, keep = 8.5,
						speed = 3.2, turn = 260, stance = 50, stagger = 2.6,
						attacks = {
							attack("bolts"), attack("rain"), attack("beam"), attack("burst"),
							attack("star", { phases = { 2 }, weight = 2 }),
						},
						phases = {
							{ name = "Kindled" },
							{ name = "Ablaze", at = 0.5, speed = 1.1, damage = 1.1, pace = 1.35, roar = 1.2, call = "ember", count = 2 },
						},
					},
				},
				{
					id = "ember", body = "critter", raw = {
						name = "Ember", role = "shooter", health = 16, sight = 20, keep = 7, speed = 3, turn = 300,
						attacks = { attack("bolts", { id = "spark", name = "Spark", count = 1, damage = 7, speed = 9, cooldown = 2.8, warn = 0.8 }) },
					},
				},
			}, { { { 1, 1 } } }, { win = "boss" }
		end,
	},
	engine = {
		label = "Engine", wide = 32, icon = "gear", strikes = 0.85, name = "The Old Engine", stands = true,
		about = "Never moves. Spokes, rings and slow shots make patterns to walk through, more of them as it breaks.",
		make = function()
			return {
				{
					id = "engine", body = "engine", raw = {
						name = "The Old Engine", title = "Still running", role = "boss", health = 560, sight = 26, keep = 6,
						speed = 0, turn = 90, stance = 80, stagger = 3,
						attacks = {
							attack("spokes"), attack("volley"), attack("waves"),
							attack("drop", { id = "mortar", name = "Mortar", count = 4, every = 0.45, radius = 1.9, cooldown = 5, damage = 13 }),
							attack("burst", { id = "vent", name = "Vent", radius = 4, far = 3.8, warn = 1.15 }),
						},
						phases = {
							{ name = "Turning over" },
							{ name = "Overheating", at = 0.6, pace = 1.25, roar = 0.8 },
							{ name = "Coming apart", at = 0.25, pace = 1.5, damage = 1.1, roar = 1 },
						},
					},
				},
			}, { { { 1, 1 } } }, { win = "boss" }
		end,
	},
	duelist = {
		label = "Duelist", wide = 20, icon = "bolt", strikes = 0.95, name = "Corrin Vale",
		about = "One against one. Quick chains of three with a long rest after, and a stance that breaks when hit at the right time.",
		make = function()
			return {
				{
					id = "duelist", body = "knight", raw = {
						name = "Corrin Vale", title = "The last duelist", role = "boss", health = 540, sight = 20, keep = 2.6,
						speed = 4.2, turn = 340, stance = 45, stance_back = 8, stagger = 2.6,
						attacks = {
							attack("thrust", { next = "slash" }),
							attack("sweep", { id = "slash", name = "Slash", radius = 3, angle = 120, far = 3.2, warn = 0.75, lock = 0.6, damage = 12, rest = 0.6, weight = 0, next = "finish" }),
							attack("slam", { id = "finish", name = "Finishing blow", radius = 2.2, near = 0, far = 4.4, warn = 0.9, damage = 20, rest = 1.5, weight = 0 }),
							attack("charge", { id = "dash", name = "Dash", length = 9.5, width = 1.2, near = 3.2, far = 10, lunge = 8.5, strike = 0.25, warn = 0.75, lock = 0.45, damage = 16, cooldown = 4, rest = 0.9, weight = 2 }),
							attack("burst", { id = "whirl", name = "Whirl", radius = 3, far = 2.8, warn = 1.1, cooldown = 6, phases = { 2 }, weight = 2 }),
						},
						phases = {
							{ name = "Measured" },
							{ name = "In earnest", at = 0.45, speed = 1.15, pace = 1.3, damage = 1.1, roar = 0.8 },
						},
					},
				},
			}, { { { 1, 1 } } }, { win = "boss" }
		end,
	},
	summoner = {
		label = "Summoner", wide = 26, icon = "users", strikes = 0.95, name = "Mother Hollow",
		about = "Weak alone and never alone. Her brood comes first, then more at every third of her health.",
		make = function()
			local brood, brood_body = critter("Hollow child")
			return {
				{
					id = "mother", body = "robed", raw = {
						name = "Mother Hollow", title = "She has many children", role = "boss", health = 320, sight = 24, keep = 8,
						speed = 2.6, turn = 220, stance = 60, stagger = 2.5,
						attacks = {
							attack("drop", { id = "grasp", name = "Grasp", count = 3, every = 0.5, radius = 1.9, damage = 13 }),
							attack("sweep", { id = "wail", name = "Wail", radius = 8.5, angle = 50, near = 0, far = 8, warn = 1.15, lock = 0.85, damage = 14, cooldown = 5, rest = 1, weight = 2 }),
							attack("burst"),
						},
						phases = {
							{ name = "Watching" },
							{ name = "Calling", at = 0.66, roar = 1.2, call = "brood", count = 3 },
							{ name = "Grieving", at = 0.33, pace = 1.3, roar = 1.2, call = "brood", count = 4 },
						},
					},
				},
				{ id = "brood", body = brood_body, raw = brood },
			}, { { { 2, 4 } }, { { 1, 1 }, { 2, 2 } } }, { win = "boss", turns = 2 }
		end,
	},
	twins = {
		label = "Two at once", wide = 26, icon = "layers", strikes = 0.7, name = "The Bridge Wardens",
		about = "Two leaders, one quick and one heavy, who take turns so there is always a way through. Both get a bar.",
		make = function()
			return {
				{
					id = "ash", body = "knight", raw = {
						name = "Warden Ash", role = "elite", health = 260, sight = 22, keep = 2.6, wait = 6, speed = 4, turn = 320,
						stance = 40, stagger = 2.2,
						attacks = {
							attack("thrust"), attack("charge", { id = "dash", name = "Dash", length = 9, width = 1.2, near = 3.2, far = 9.5, lunge = 8, warn = 0.8, damage = 15, cooldown = 4, rest = 0.9 }),
							attack("bolts", { id = "knives", name = "Knives", near = 5, damage = 7, cooldown = 5 }),
						},
						phases = { { name = "Together" }, { name = "Alone", at = 0.4, pace = 1.3, speed = 1.1, roar = 0.6 } },
					},
				},
				{
					id = "oak", body = "giant", raw = {
						name = "Warden Oak", role = "elite", health = 340, sight = 22, keep = 2.8, wait = 7, speed = 2.7, turn = 180,
						stance = 80, stagger = 2.4,
						attacks = { attack("sweep"), attack("slam"), attack("shockwave") },
						phases = { { name = "Together" }, { name = "Alone", at = 0.4, pace = 1.25, damage = 1.1, roar = 0.8 } },
					},
				},
			}, { { { 1, 1 }, { 2, 1 } } }, { win = "all", turns = 1, rest = 0.6 }
		end,
	},
	patrol = {
		label = "Patrol", wide = 22, icon = "flag", strikes = 1.4, name = "The Road Patrol", group = true,
		about = "Three soldiers and an archer who take turns: one steps in while the rest circle. Then a second group.",
		make = function()
			local man, man_body = soldier("Road soldier")
			local bow, bow_body = archer("Road archer")
			local captain = soldier("Road captain")
			captain.role, captain.health, captain.stance, captain.speed = "elite", 90, 30, 3.2
			captain.attacks[#captain.attacks + 1] = attack("slam", { damage = 18, rest = 0.9 })
			return {
				{ id = "captain", body = "knight", raw = captain },
				{ id = "soldier", body = man_body, raw = man },
				{ id = "archer", body = bow_body, raw = bow },
			}, { { { 2, 3 }, { 3, 1 } }, { { 1, 1 }, { 2, 2 }, { 3, 1 } } }, { win = "all", turns = 1, far_turns = 1 }
		end,
	},
	swarm = {
		label = "Swarm", wide = 24, icon = "particles", strikes = 2.4, name = "The Nest", group = true,
		about = "Many small, quick fighters in four waves, three attacking at a time, and a big one at the end.",
		make = function()
			local small, small_body = critter("Nestling")
			local big = critter("Broodguard")
			big.role, big.health, big.speed, big.keep = "elite", 110, 3, 2.2
			big.attacks = { attack("burst", { radius = 2.8, far = 2.6 }), attack("charge", { length = 8, width = 1.8, far = 8.5, lunge = 7, damage = 16 }) }
			return {
				{ id = "broodguard", body = "beast", raw = big },
				{ id = "nestling", body = small_body, raw = small },
			}, { { { 2, 4 } }, { { 2, 6 } }, { { 2, 8 } }, { { 1, 1 }, { 2, 4 } } }, { win = "all", turns = 3, rest = 0.25, between = 1.5 }
		end,
	},
}
Recipes.FIGHTS = FIGHTS
Recipes.ORDER = { "guardian", "beast", "caster", "engine", "duelist", "summoner", "twins", "patrol", "swarm" }

-- Fighters to start one from: the helpers, and whoever leads each fight.
Recipes.SHEETS = { "soldier", "archer", "critter" }
for _, id in ipairs(Recipes.ORDER) do
	Recipes.SHEETS[#Recipes.SHEETS + 1] = id
end

-- One of those: its sheet as a book writes it, and its body. It comes alone,
-- so a leader calls nobody.
function Recipes.sheet(from)
	if from == "soldier" then
		return soldier("Soldier")
	elseif from == "archer" then
		return archer("Archer")
	elseif from == "critter" then
		return critter("Critter")
	end
	local lead = FIGHTS[from].make()[1]
	for _, phase in ipairs(lead.raw.phases or {}) do
		phase.call, phase.count = nil, nil
	end
	return lead.raw, lead.body, FIGHTS[from].strikes
end

---------------------------------------------------------------------------
-- Making one right for the game
---------------------------------------------------------------------------

Recipes.DIFFICULTIES = {
	gentle = { damage = 0.75, health = 0.75, warn = 1.2 },
	fair = { damage = 1, health = 1, warn = 1 },
	hard = { damage = 1.15, health = 1.1, warn = 0.95 },
}

local function whole(v, least)
	return math.max(least or 0, math.floor(v + 0.5))
end

local function hundredths(v)
	return math.floor(v * 100 + 0.5) / 100
end

-- Sets fields of a fighter's sheet until nothing in it is unfair to
-- `player`. It answers how many attacks it changed.
function Recipes.mend(raw, player)
	local changed = {}
	for _ = 1, 4 do
		local fighter = Rules.fighter(raw, "fighter")
		local again = false
		for _, one in ipairs(Rules.check(fighter, player)) do
			if one.level == "unfair" and one.attack > 0 and #one.set > 0 then
				for _, set in ipairs(one.set) do
					raw.attacks[one.attack][set.key] = hundredths(set.value)
				end
				changed[one.attack] = true
				again = true
			end
		end
		if not again then
			break
		end
	end
	local n = 0
	for _ in pairs(changed) do
		n = n + 1
	end
	return n
end

-- One sheet for this player and difficulty, at `size` times its own. The
-- ground a player can cover sets the sizes of attacks as well as the
-- warnings, so a slow game's fight is smaller, not only slower.
local function fit_sheet(raw, player, hard, strikes, size)
	strikes = strikes * hard.damage * player.health / 100
	raw.health = math.min(999, whole(raw.health * hard.health * player.hit / 10, 1))
	if raw.stance then
		raw.stance = whole(raw.stance * player.hit / 10, 1)
	end
	raw.speed = hundredths(raw.speed * math.max(0.5, math.min(2.5, player.speed / 5)))
	for _, key in ipairs({ "keep", "wait", "sight" }) do
		raw[key] = raw[key] and hundredths(raw[key] * size)
	end
	for _, a in ipairs(raw.attacks) do
		a.damage = whole(a.damage * strikes, 1)
		a.warn = hundredths(a.warn * hard.warn)
		a.lock = a.lock and hundredths(a.lock * hard.warn)
		for _, key in ipairs({ "radius", "inner", "length", "width", "near", "far", "spread", "lunge" }) do
			a[key] = a[key] and hundredths(a[key] * size)
		end
	end
	Recipes.mend(raw, player)
end

-- A recipe's fighters for this player and difficulty.
function Recipes.fit(recipe, player, difficulty, size)
	local hard = Recipes.DIFFICULTIES[difficulty] or Recipes.DIFFICULTIES.fair
	local people, waves, fight = FIGHTS[recipe].make()
	for _, one in ipairs(people) do
		fit_sheet(one.raw, player, hard, FIGHTS[recipe].strikes, size or 1)
	end
	return people, waves, fight
end

-- One of the sheets to start from, for this player.
function Recipes.fit_sheet(from, player, size)
	local raw, body, strikes = Recipes.sheet(from)
	fit_sheet(raw, player, Recipes.DIFFICULTIES.fair, strikes or 1, size or 1)
	return raw, body
end

-- One attack for this player: its warning long enough to walk out of.
function Recipes.fit_attack(name, player)
	local raw = { name = "One", attacks = { attack(name) } }
	raw.attacks[1].damage = whole(raw.attacks[1].damage * player.health / 100, 1)
	Recipes.mend(raw, player)
	return raw.attacks[1]
end

return Recipes
