-- What a game's HUD gains: the hero's health, bars, level and hotbar at
-- the bottom, effects on them, numbers over hits, bars over foes, labels on
-- drops, a word for what was just picked up and a cheer for a new level.
-- Every part can be left out.
local Bits = require("./bits")
local Icons = require("./icons")
local Rules = require("../../game/rules")
local fill = Bits.fill

local Hud = {}

-- The parts, in the order they are drawn, with what each one is.
Hud.PARTS = {
	{ "gauges", "Health and the bars, such as mana." },
	{ "hotbar", "The abilities in their slots, with keys and waits." },
	{ "level", "The level and the experience towards the next." },
	{ "effects", "The lasting effects on the hero, with the seconds left." },
	{ "buttons", "Buttons that open the hero and skills screens, and the purse." },
	{ "numbers", "Numbers over every hit and heal." },
	{ "foes", "The level and health of foes just hit." },
	{ "drops", "The name of gear on the ground, in its rarity's colour." },
	{ "opens", "Over the chest the hero stands by, the key that opens it." },
	{ "news", "What was just picked up, and each new level." },
}

-- The corners the buttons and the purse may sit in, the first unless a game
-- has something of its own there.
Hud.CORNERS = { "bottom_right", "bottom_left", "top_right", "top_left" }

local NUMBERS = [==[
<template v-for="o in [objects['rpg-hits'].rpg_hits]">
  <template v-for="(h, i) in [$(hits)]">
    <div class="rpg-pin rpg-hit" v-if="h[0][0] > 0 && (game.tick - h[0][0]) * $(tick) < 0.8" :key="i + '-' + h[0][0]" :class="{crit: h[0][2] % 2 >= 1, heal: h[0][2] % 4 >= 2}" :c-at="$(at)"><b>{{ h[0][2] % 4 >= 2 ? '+' : '' }}{{ number(h[0][1]) }}</b></div>
  </template>
</template>]==]

local FOES = [==[
<template v-for="o in [objects['rpg-hits'].rpg_hits]">
  <template v-for="f in [$(foes)]">
    <div class="rpg-pin rpg-foe" v-if="f[1] > 0 && f[2] % 1 > 0 && (game.tick - f[1]) * $(tick) < 5" :key="f[0]" :c-at="'#' + f[0]" c-at-height="$(over)"><b v-if="f[2] >= 1">{{ floor(f[2]) }}</b><div class="rpg-bar" :style="{'--f': 100 * (f[2] % 1) + '%'}"><div class="rpg-bar-ghost"></div><div class="rpg-bar-fill"></div></div></div>
  </template>
</template>]==]

local DROPS = [==[
<template v-for="o in [objects['rpg-labels'].rpg_labels]">
  <template v-for="d in [$(drops)]">
    <div class="rpg-pin rpg-drop" v-if="d[1] > 0" :key="d[0]" :class="'r' + d[1] % 100" :c-at="'#' + d[0]" c-at-height="$(over)">$(names)</div>
  </template>
</template>]==]

local OPENS = [==[
<template v-for="n in [me.rpg.rose[1]]">
  <button class="rpg-pin rpg-opens" v-if="n >= 0" :key="n" :class="{off: n % 2 == 1}" :c-at="'#' + floor(n / 2)" c-at-height="$(over)" @click="press('use')"><span class="rpg-cap">{{ settings.control_labels.use }}</span>{{ n % 2 == 1 ? 'Locked' : 'Open' }}</button>
</template>]==]

local ORB = [==[<div class="rpg-orb $(class)" :class="{'rpg-low': $(points) < 0.3 * $(most)}" :style="{'--f': 100 * clamp($(points) / $(most), 0, 1) + '%'}"><div class="rpg-glass"><div class="rpg-juice"></div></div><div class="rpg-shine"></div>$(rim)<b class="rpg-orb-n" title="$(name)">{{ number(ceil($(points))) }}</b></div>]==]

local BAR = [==[<div class="rpg-bar rpg-fill $(class)" :class="{'rpg-low': $(points) < 0.3 * $(most)}" :style="{'--f': 100 * clamp($(points) / $(most), 0, 1) + '%', '--rpg-bar': 'linear-gradient(var(--c), var(--c-deep))'}"><div class="rpg-bar-ghost"></div><div class="rpg-bar-fill"></div><span class="rpg-bar-n">{{ number(ceil($(points))) }} / {{ number($(most)) }}</span></div>]==]

local HOTBAR = [==[<div class="rpg-hot"><template v-for="s in [$(slots)]"><template v-for="w in [{left: max(0, floor(s.w / 1000000) - game.tick), of: max(1, s.w % 1000000)}]"><button class="rpg-spot" :key="s.i" :class="['a' + s.n, {short: $(short), ready: s.n > 0 && w.left == 0}]" @click="press('$(keys)' + s.i)">$(icons)<div class="rpg-sweep" v-if="w.left > 0" :style="{'--at': 100 * (1 - w.left / w.of) + '%'}"></div><span class="rpg-count" v-if="w.left > 0">{{ ceil(w.left * $(tick)) }}</span><span class="rpg-cap" v-if="s.k">{{ s.k }}</span></button></template></template></div>]==]

local LEVEL = [==[<div class="rpg-grow"><b class="rpg-medal">{{ me.rpg.level }}</b><div class="rpg-xp rpg-fill" :style="{'--f': (me.rpg.xp[1] > 0 ? 100 * clamp(me.rpg.xp[0] / me.rpg.xp[1], 0, 1) : 100) + '%'}"><div></div></div></div>]==]

local EFFECTS = [==[<div class="rpg-buffs" v-if="me.rpg_abilities.buffs_1[0] > 0"><template v-for="b in [me.rpg_abilities.buffs_1[0], me.rpg_abilities.buffs_1[1], me.rpg_abilities.buffs_2[0], me.rpg_abilities.buffs_2[1]]"><template v-for="e in [{n: floor(b / 100) % 100, ends: floor(b / 10000), many: b % 100}]"><div class="rpg-buff" v-if="b > 0 && e.ends > game.tick" :key="e.n" :class="'e' + e.n">$(icons)<span v-if="e.ends < 99999999">{{ ceil((e.ends - game.tick) * $(tick)) }}</span><b v-if="e.many > 1">x{{ e.many }}</b></div></template></template></div>]==]

local CAST = [==[
<div class="rpg-cast" v-if="me.rpg_abilities.casting > 0 && me.rpg_abilities.cast[0] > game.tick"><b class="rpg-lit">$(names)</b><div class="rpg-bar" :style="{'--f': 100 * clamp((game.tick - me.rpg_abilities.cast[1]) / max(1, me.rpg_abilities.cast[0] - me.rpg_abilities.cast[1]), 0, 1) + '%'}"><div class="rpg-bar-fill"></div></div></div>]==]

local NEWS = [==[
<template v-for="p in [me.pack.slots[me.rpg.news[0] - 1 - me.pack.worn.length]]">
  <div class="rpg-news" v-if="me.rpg.news[1] > 0 && (game.tick - me.rpg.news[1]) * $(tick) < 3.5 && p.id" :key="me.rpg.news[1]" :class="'r' + (p.numbers.rarity || 0)"><div class="rpg-thing" :class="'i-' + p.id">$(icons)</div><div><b>{{ p.name }}</b><span v-if="p.count > 1"> x{{ p.count }}</span></div></div>
</template>
<div class="rpg-rose" v-if="me.rpg.rose[0] > 0 && (game.tick - me.rpg.rose[0]) * $(tick) < 3.2" :key="me.rpg.rose[0]"><div class="rpg-rose-word">Level {{ me.rpg.level }}</div><div class="rpg-rose-rule"></div><div class="rpg-rose-more" v-if="me.rpg.points > 0">{{ me.rpg.points }} skill {{ me.rpg.points == 1 ? 'point' : 'points' }} to spend</div></div>]==]

local BUTTONS = [==[
<div class="rpg-calls$(corner)" v-if="me.rpg.level > 0">$(purse)<button class="rpg-call"$(hero_key) :class="{new: me.rpg.raises > 0}" title="Hero" @click="open('rpg_hero')">$(hero)$(hero_cap)<span class="rpg-badge" v-if="me.rpg.raises > 0">{{ me.rpg.raises }}</span></button>$(skills)</div>]==]

local PURSE = [==[<div class="rpg-coin i-$(id)" v-if="me.pack.count['$(id)'] > 0">$(icon)<b>{{ number(me.pack.count['$(id)']) }}</b></div>]==]

local SKILLS = [==[<button class="rpg-call"$(skills_key) :class="{new: me.rpg.points > 0}" title="Skills" @click="open('rpg_skills')">$(icon)$(skills_cap)<span class="rpg-badge" v-if="me.rpg.points > 0">{{ me.rpg.points }}</span></button>]==]

-- `[o.hit_1, o.at_1], [o.hit_2, o.at_2]` and so on.
local function each(count, say)
	local out = {}
	for n = 1, count do
		table.insert(out, say(n))
	end
	return table.concat(out, ", ")
end

-- The abilities whose cost no skill changes, so the HUD can say when a bar
-- is too low for one.
local function costs(S)
	local changed = {}
	for _, skill in S.B.skills do
		for _, give in skill.gives do
			if give.ability and give.change == "cost" then
				changed[give.ability] = true
			end
		end
	end
	local bars = Rules.bars(S.B)
	local by = {}
	for _, ability in S.B.abilities do
		local bar = if ability.bar ~= "" then ability.bar else bars[1]
		if bar and ability.cost > 0 and not changed[ability.id] and S.bars[bar] then
			by[bar] = by[bar] or {}
			table.insert(by[bar], ability)
		end
	end
	local out = {}
	for _, bar in Bits.keys(by) do
		local list = Bits.by_number(by[bar], 0, function(ability)
			return ability.cost
		end)
		table.insert(out, `({list}[s.n] || 0) > me.{bar}.points`)
	end
	return if #out > 0 then table.concat(out, " || ") else "false"
end

local function key(control: string?): string
	return if control then ` accesskey="{control}"` else ""
end

-- A small label naming the key that opens a screen.
local function cap(control: string?): string
	return if control then `<span class="rpg-cap">{string.upper(control)}</span>` else ""
end

-- The HUD's markup. `S` is what `write.luau` found out about the game.
function Hud.markup(S): string
	local B, parts = S.B, S.parts
	local out = {}
	local function add(markup, values)
		values = values or {}
		values.tick = Bits.TICK
		table.insert(out, fill(markup, values))
	end
	local over = if S.flat then "1.1" else S.over
	if parts.foes then
		add(FOES, {
			over = over,
			foes = each(6, function(n)
				return `o.foe_{n}`
			end),
		})
	end
	if parts.drops and #B.items > 0 then
		local gear = {}
		for i, item in B.items do
			if item.gear then
				table.insert(gear, { at = i, item = item })
			end
		end
		if #gear > 0 then
			add(DROPS, {
				over = if S.flat then "0.7" else "0.6",
				drops = each(12, function(n)
					return `o.drop_{n}`
				end),
				names = Bits.said("floor(d[1] / 100)", gear, "at", function(one)
					return one.item.name
				end),
			})
		end
	end
	if parts.opens then
		add(OPENS, { over = if S.flat then "1" else "1.1" })
	end
	if parts.numbers then
		add(NUMBERS, {
			at = if S.flat then "[h[1][0], h[1][1]]" else "h[1]",
			hits = each(16, function(n)
				return `[o.hit_{n}, o.at_{n}]`
			end),
		})
	end
	if parts.news then
		add(NEWS, { icons = Bits.icons("p.id", B.items, "id", Icons.of_item, "bag", "p.picture") })
	end
	if parts.hotbar and S.casts then
		add(CAST, {
			names = Bits.said("me.rpg_abilities.casting", B.abilities, "n", function(ability)
				return ability.name
			end),
		})
	end

	-- The dock: the first gauge, the hotbar with the level under it, and the
	-- second gauge.
	local gauges = {}
	if parts.gauges then
		if S.health then
			table.insert(gauges, { points = "me.health.points", most = S.health.most, class = S.health.class, name = "Health" })
		end
		for _, bar in Bits.keys(S.bars) do
			local how = S.bars[bar]
			table.insert(gauges, { points = `me.{bar}.points`, most = how.most, class = how.class, name = how.name })
		end
	end
	local mid = {}
	if parts.effects and #S.effects > 0 then
		table.insert(mid, fill(EFFECTS, {
			tick = Bits.TICK,
			icons = Bits.icons("e.n", S.effects, "n", function(effect)
				return effect.icon
			end),
		}))
	end
	local orbs = S.look.gauges == "orbs"
	local bars = {}
	for i, gauge in gauges do
		gauge.rim = S.look.rim
		if not orbs or i > 2 then
			table.insert(bars, fill(BAR, gauge))
		end
	end
	if #bars > 0 then
		table.insert(mid, `<div class="rpg-gauges">{table.concat(bars, Bits.NEXT)}</div>`)
	end
	if parts.hotbar and S.slots > 0 then
		table.insert(mid, fill(HOTBAR, {
			tick = Bits.TICK,
			keys = S.keys,
			short = costs(S),
			slots = each(S.slots, function(n)
				local word = (n - 1) // 4
				local place = 1000 ^ ((n - 1) % 4)
				return `\{i: {n}, n: floor(me.rpg_abilities.slots[{word}] / {string.format("%.0f", place)}) % 1000, w: me.rpg_abilities.wait_{(n - 1) // 2 + 1}[{(n - 1) % 2}], k: settings.control_labels.{S.keys}{n}}`
			end),
			icons = Bits.icons("s.n", S.abilities, "n", Icons.of_ability),
		}))
	end
	if parts.level then
		table.insert(mid, LEVEL)
	end
	if #mid > 0 or #gauges > 0 then
		table.insert(out, `<div class="rpg-dock" v-if="me.rpg.level > 0">`)
		if orbs and gauges[1] then
			table.insert(out, fill(ORB, gauges[1]))
		end
		table.insert(out, `<div class="rpg-mid">{table.concat(mid, Bits.NEXT)}</div>`)
		if orbs and gauges[2] then
			table.insert(out, fill(ORB, gauges[2]))
		end
		table.insert(out, "</div>")
	end
	if parts.buttons then
		local coin = S.coin
		add(BUTTONS, {
			corner = if S.corner ~= Hud.CORNERS[1] then ` {S.corner}` else "",
			purse = if coin then fill(PURSE, { id = coin.id, icon = Icons.svg(Icons.of_item(coin)) }) else "",
			hero_key = key(S.controls.hero),
			hero = Icons.svg("bag"),
			hero_cap = cap(S.controls.hero_key),
			skills = if #B.skills > 0 then fill(SKILLS, { skills_key = key(S.controls.skills), skills_cap = cap(S.controls.skills_key), icon = Icons.svg("star") }) else "",
		})
	end
	local lift = if S.lift > 0 then ` style="--rpg-lift: {S.lift}vh"` else ""
	return `<div class="rpg rpg-hud"{lift}>\n{table.concat(out, "\n")}\n</div>`
end

return Hud
