-- The skills screen: a tab for each tree the hero may learn from, a card
-- about the skill pointed at with what its next rank gives and still
-- needs, and the abilities on the hero's keys, changed by dragging.
local json = require("../json")
local Bits = require("./bits")
local Icons = require("./icons")
local Trees = require("../trees")
local Rules = require("../../game/rules")
local fill = Bits.fill

local Skills = {}

-- How far apart skills stand across, in `em`, and half of one's height.
local ACROSS, HALF = 7.4, 1.8
-- The room a tree has before it scrolls, and how close and how far apart
-- its rows may stand to fill it.
local ROOM, CLOSE, FAR = 25, 5, 6.4
-- What stands above the middle of the first row and below the last.
local ABOVE, BELOW = 2, 2.6

local SCREEN = [==[
<div v-if="!screen.top" c-every="0.1" @every="close('rpg_skills')"></div>
<div class="rpg rpg-menu" v-show="screen.top">
<div class="rpg-win" c-trap>$(frame)
  <div class="rpg-top">
    <div class="rpg-crest" :class="'k' + me.rpg.class">$(crest)</div>
    <div class="rpg-who">
      <h1 class="rpg-title">Skills</h1>
      <div class="rpg-under"><b>Level {{ me.rpg.level }}</b><b class="rpg-spend" v-if="me.rpg.points > 0">{{ me.rpg.points }} {{ me.rpg.points == 1 ? 'point' : 'points' }} to spend</b><span class="rpg-dim" v-else>Rise a level for more points</span></div>
    </div>
    <div class="rpg-tabs"><button class="rpg-tab" accesskey="$(hero)" @click="open('rpg_hero')">Hero<span class="rpg-badge" v-if="me.rpg.raises > 0">{{ me.rpg.raises }}</span></button><span class="rpg-tab on">Skills</span></div><button class="rpg-x" aria-label="Close" accesskey="$(close)" @click="close()">$(cross)</button>
  </div>
  <div class="rpg-body rpg-plan"><div class="rpg-main">
    <div class="rpg-card rpg-trees" c-tabs="trees">
      <div class="rpg-row"><div class="rpg-tabs">$(tabs)</div>$(reset)</div>
      $(trees)
    </div>
    $(keys)</div>
    $(card)
  </div>
</div>
<div v-if="local.skill" c-every="0.2" @every="see($(ranks), $(who))"></div>
</div>
]==]

local TAB = [==[<button class="rpg-tab t-$(id)" c-tab="$(id)"$(when)>$(icon)$(name)</button>]==]

local RESET = [==[<button class="rpg-key" v-if="$(any)" c-hold="0.8s" @confirm="rpg('reset')">Hold to take points back</button>]==]

local TREE = [==[<div class="rpg-tree t-$(id)" c-tab-panel="$(id)"$(when)>
        $(about)<div class="rpg-board" style="--wide: $(width); width: $(width)em; height: $(height)em"><svg class="rpg-wires" viewBox="0 0 $(width) $(height)">$(wires)</svg>$(nodes)</div>
      </div>]==]

local NODE = [==[<template v-for="r in [$(rank)]"><button class="rpg-node" style="left: $(x)em; top: $(y)em" aria-label="$(name)" c-hold="0.45s" :class="{has: r > 0, full: r >= $(ranks), can: r < $(ranks) && $(can)}" @focus="pick($(n), $(all), $(who))" @pointerenter="pick($(n), $(all), $(who))" @confirm="rpg('learn', '$(id)')">$(icon)<div class="rpg-held"></div><b class="rpg-rank">{{ r }}/$(ranks)</b></button></template>]==]

local CARD = [==[<div class="rpg-card rpg-tip">
        <div class="rpg-tip-in" v-if="local.skill">
          <div class="rpg-tip-top"><div class="rpg-fill"><div class="rpg-tip-name">{{ local.skill.name }}</div><div class="rpg-dim">{{ local.skill.kind }}</div></div></div>
          <div class="rpg-line"></div>
          <div class="rpg-scroll" c-list>
            <div class="rpg-tip-more" v-if="local.skill.about">{{ local.skill.about }}</div>
            <template v-if="local.now.length"><div class="rpg-head">Now</div><div class="rpg-tip-line" v-for="line in local.now" :key="line">{{ line }}</div></template>
            <template v-if="local.next.length"><div class="rpg-head">{{ local.now.length ? 'Next rank' : 'Gives' }}</div><div class="rpg-tip-line" v-for="line in local.next" :key="line">{{ line }}</div></template>
            <div class="rpg-tip-line" v-for="line in local.facts" :key="line">{{ line }}</div>
            <div v-for="need in local.needs" :key="need[0]" :class="need[1] ? 'rpg-good' : 'rpg-bad'">{{ need[0] }}</div>
          </div>
          <div class="rpg-does" v-if="local.skill.more"><button class="rpg-key" :class="local.skill.can ? 'go' : 'off'" accesskey="e pad:west" @click="rpg('learn', local.skill.id)">Learn <span class="rpg-hint">E</span></button><span class="rpg-dim">{{ local.skill.cost }}</span></div>
        </div>
        <div class="rpg-tip-none rpg-dim" v-else>Point at a skill to read about it. Hold it down to learn it.</div>
      </div>]==]

local KEYS = [==[<div class="rpg-card rpg-loadout" @drop="rpg('move')"><template v-for="h in [[$(held)]]">
        <div class="rpg-head">On your keys</div>
        <div class="rpg-hot">$(slots)</div>
        <div class="rpg-spares" c-drop="known" c-name="spare" c-order="game" c-many>$(spares)
<div class="rpg-dim rpg-spare-hint">Drag an ability onto a key.</div></div>
      </template></div>]==]

local SLOT = [==[<div class="rpg-slot" c-drop="hotbar" c-name="$(slot)" c-order="game"><div class="rpg-thing" v-if="h[$(at)] > 0" tabindex="0" c-drag="h-$(slot)" :class="'a' + h[$(at)]" @focus="ability(h[$(at)])" @pointerenter="ability(h[$(at)])">$(icons)</div><span class="rpg-cap" v-if="settings.control_labels.$(keys)$(slot)">{{ settings.control_labels.$(keys)$(slot) }}</span></div>]==]

local SPARE = [==[<div class="rpg-thing a$(n)" v-if="$(known) && $(free)" tabindex="0" c-drag="k-$(id)" aria-label="$(name)" @focus="ability($(n))" @pointerenter="ability($(n))">$(icon)</div>]==]

-- What the card says. The words for what a skill still needs are the ones
-- the game's own rules refuse with (`can_learn`), which the engine's test
-- of the plugin holds it to.
Skills.SCRIPT = [==[
const rankOf = (ranks, n) => Math.floor((ranks[Math.floor((n - 1) / 15)] || 0) / Math.pow(10, (n - 1) % 15)) % 10;
const spentOn = (ranks, tree) => {
  let sum = 0;
  for (const n in SKILLS) if (SKILLS[n].tree === tree) sum += SKILLS[n].cost * rankOf(ranks, Number(n));
  return sum;
};
// What a skill needs before it is learnt: [the words, whether it is met].
export const needsOf = (n, ranks, who) => {
  const skill = SKILLS[n], out = [];
  if (!skill) return out;
  if (skill.level > 1) out.push(["Needs level " + skill.level, who[0] >= skill.level]);
  for (const need of skill.needs) out.push(["Needs " + SKILLS[need].name, rankOf(ranks, need) > 0]);
  if (skill.points > 0) out.push(["Needs " + skill.points + " points in " + TREES[skill.tree], spentOn(ranks, skill.tree) >= skill.points]);
  return out;
};
const tell = (local, n, ranks, who) => {
  const skill = SKILLS[n], rank = rankOf(ranks, n), more = rank < skill.ranks;
  const needs = more ? needsOf(n, ranks, who) : [];
  local.skill = {
    n, id: skill.id, name: skill.name, about: skill.about, more,
    kind: TREES[skill.tree] + (skill.ranks > 1 ? " · rank " + rank + " of " + skill.ranks : more ? "" : " · learnt"),
    can: more && who[1] >= skill.cost && needs.every((need) => need[1]),
    cost: skill.cost === 1 ? "1 point" : skill.cost + " points",
  };
  local.now = rank > 0 ? skill.gives[rank - 1] : [];
  local.next = more ? skill.gives[rank] : [];
  local.facts = skill.teaches ? ABILITIES[skill.teaches].facts : [];
  // Once a skill is learnt, only what still stands in the way is worth a line.
  local.needs = rank > 0 ? needs.filter((need) => !need[1]) : needs;
  local.seen = ranks.join() + who.join();
};
export function pick(local, n, ranks, who) {
  if (SKILLS[n]) tell(local, n, ranks, who);
}
// The card follows what is learnt while it is read.
export function see(local, ranks, who) {
  if (!ranks || !who || !local.skill || !local.skill.n) return;
  if (local.seen !== ranks.join() + who.join()) tell(local, local.skill.n, ranks, who);
}
export function ability(local, n) {
  const one = ABILITIES[n];
  if (!one) return;
  local.skill = { n: 0, id: "", name: one.name, about: one.about, kind: "Ability", more: false, can: false, cost: "" };
  local.now = [];
  local.next = [];
  local.facts = one.facts;
  local.needs = [];
}
]==]

-- An expression for the rank a hero has in a skill, read from the packed
-- numbers its state keeps them in.
function Skills.rank(skill): string
	local at = skill.n - 1
	local word = at // 15
	local pair = `me.rpg.ranks_{word // 2 + 1}[{word % 2}]`
	return `floor({pair} / {string.format("%.0f", 10 ^ (at % 15))}) % 10`
end

-- Every packed number the book's skills use, as a list for the script.
local function packed(B): string
	local most = 0
	for _, skill in B.skills do
		most = math.max(most, skill.n)
	end
	local out = {}
	for word = 0, math.max(0, most - 1) // 15 do
		table.insert(out, `me.rpg.ranks_{word // 2 + 1}[{word % 2}]`)
	end
	return `[{table.concat(out, ", ")}]`
end

-- What an ability costs and does, in a few words each.
function Skills.facts(B, ability): { string }
	local out = {}
	local bars = Rules.bars(B)
	local bar = if ability.bar ~= "" then ability.bar else bars[1]
	if ability.cost > 0 and bar then
		local called = bar
		for _, stat in B.stats do
			if stat.bar == bar and stat.drives == "max_bar" then
				called = string.lower(stat.name)
			end
		end
		table.insert(out, `Costs {Rules.written(ability.cost)} {called}`)
	end
	if ability.cooldown > 0 then
		table.insert(out, `Ready again after {Rules.written(ability.cooldown)} s`)
	end
	if ability.cast > 0 then
		table.insert(out, `Takes {Rules.written(ability.cast)} s to cast`)
	end
	if ability.needs_level > 1 then
		table.insert(out, `Used from level {ability.needs_level}`)
	end
	return out
end

-- The book's words the card needs, as the script's constants.
function Skills.constants(B): string
	local skills, trees, abilities = {}, {}, {}
	for _, ability in B.abilities do
		abilities[tostring(ability.n)] = { name = ability.name, about = ability.about, facts = json.list(Skills.facts(B, ability)) }
	end
	for _, skill in B.skills do
		local needs, gives, teaches = {}, {}, 0
		for _, need in skill.needs do
			table.insert(needs, B.by.skills[need].n)
		end
		for rank = 1, skill.ranks do
			table.insert(gives, json.list(Rules.gives_lines(B, skill.gives, rank)))
		end
		for _, give in skill.gives do
			if give.ability and give.change == "" and teaches == 0 then
				teaches = B.by.abilities[give.ability].n
			end
		end
		skills[tostring(skill.n)] = {
			id = skill.id,
			name = skill.name,
			about = skill.about,
			tree = skill.tree,
			ranks = skill.ranks,
			cost = skill.cost,
			level = skill.needs_level,
			points = skill.needs_points,
			needs = json.list(needs),
			gives = json.list(gives),
			teaches = teaches,
		}
	end
	for _, tree in B.trees do
		trees[tree.id] = tree.name
	end
	return `const SKILLS = {json.rows(skills)};\nconst TREES = {json.rows(trees)};\nconst ABILITIES = {json.rows(abilities)};`
end

-- `v-if` for a tree only some classes learn from. A hero of no class may
-- learn from any.
local function allowed(B, tree): string
	local free, names = false, { "me.rpg.class == 0" }
	for _, class in B.classes do
		if #class.trees == 0 or table.find(class.trees, tree.id) then
			table.insert(names, `me.rpg.class == {class.n}`)
		else
			free = true
		end
	end
	return if free then ` v-if="{table.concat(names, " || ")}"` else ""
end

-- Wraps markup so `name` is the points spent on a tree, in as many steps as
-- the longest expression takes.
local function spent(skills, name: string, inside: string): string
	local steps, line = {}, ""
	for _, one in skills do
		local term = Skills.rank(one.skill)
		if one.skill.cost ~= 1 then
			term = `{one.skill.cost} * ({term})`
		end
		if #line + #term > 1800 then
			table.insert(steps, line)
			line = ""
		end
		line = if line == "" then term else `{line} + {term}`
	end
	table.insert(steps, line)
	for i = #steps, 1, -1 do
		local before = if i > 1 then `{name}{i - 1} + ` else ""
		local called = if i == #steps then name else `{name}{i}`
		inside = `<template v-for="{called} in [{before}{steps[i]}]">{inside}</template>`
	end
	return inside
end

-- A skill's icon, in the colour of the ability or stat it is about.
local function icon_of(B, skill): string
	local class = nil
	for _, give in skill.gives do
		if give.ability then
			class = `a{B.by.abilities[give.ability].n}`
		elseif give.stat then
			class = `s-{give.stat}`
		end
		if class then
			break
		end
	end
	return Bits.icon(skill, Icons.of_skill(B, skill), class)
end

local function em(n: number): string
	return string.format("%.4g", n)
end

-- The line from a skill to one that needs it, from edge to edge: a curve,
-- or square corners on a look made of pixels.
local function wire(from, to, square: boolean?): string
	local x1, y1, x2, y2 = from[1], from[2], to[1], to[2]
	if y1 == y2 then
		local side = if x1 < x2 then HALF else -HALF
		return `M{em(x1 + side)} {em(y1)}H{em(x2 - side)}`
	end
	local side = if y1 < y2 then HALF else -HALF
	y1, y2 = y1 + side, y2 - side
	if x1 == x2 then
		return `M{em(x1)} {em(y1)}V{em(y2)}`
	end
	local mid = em((y1 + y2) / 2)
	if square then
		return `M{em(x1)} {em(y1)}V{mid}H{em(x2)}V{em(y2)}`
	end
	return `M{em(x1)} {em(y1)}C{em(x1)} {mid} {em(x2)} {mid} {em(x2)} {em(y2)}`
end

local function tree_of(S, tree, all: string): string
	local B = S.B
	local placed, across, down = Trees.placed(B, tree.id)
	local step = math.clamp((ROOM - ABOVE - BELOW) / math.max(1, down - 1), CLOSE, FAR)
	local at = {}
	for _, one in placed do
		at[one.skill.id] = { (one.x - 0.5) * ACROSS, ABOVE + (one.y - 1) * step }
	end
	local wires, nodes = {}, {}
	local asks_spent = false
	for _, one in placed do
		local skill = one.skill
		local x, y = at[skill.id][1], at[skill.id][2]
		local can = { `me.rpg.points >= {skill.cost}` }
		if skill.needs_level > 1 then
			table.insert(can, `me.rpg.level >= {skill.needs_level}`)
		end
		if skill.needs_points > 0 then
			asks_spent = true
			table.insert(can, `spent >= {skill.needs_points}`)
		end
		for _, need in skill.needs do
			local rank = Skills.rank(B.by.skills[need])
			table.insert(can, `{rank} > 0`)
			local from = at[need]
			if from then
				table.insert(wires, `<path :class="\{lit: {rank} > 0}" d="{wire(from, at[skill.id], S.look.pixels)}"/>`)
			end
		end
		table.insert(nodes, fill(NODE, {
			id = skill.id,
			n = skill.n,
			name = Bits.words(skill.name),
			rank = Skills.rank(skill),
			ranks = skill.ranks,
			can = table.concat(can, " && "),
			x = em(x),
			y = em(y),
			all = all,
			who = "[me.rpg.level, me.rpg.points]",
			icon = icon_of(B, skill),
		}))
	end
	local inside = table.concat(nodes, Bits.NEXT)
	return fill(TREE, {
		id = tree.id,
		when = allowed(B, tree),
		about = if tree.about ~= "" then `<p class="rpg-dim rpg-tree-about">{Bits.words(tree.about)}</p>` else "",
		width = em(across * ACROSS),
		height = em(ABOVE + (down - 1) * step + BELOW),
		wires = table.concat(wires, Bits.NEXT),
		nodes = if asks_spent then spent(placed, "spent", inside) else inside,
	})
end

-- An expression for whether a hero knows an ability, or "true" when that is
-- more than an expression holds: the game checks it again as it lands.
local function known(S, ability): string
	local B = S.B
	local any = {}
	if not ability.everyone then
		for _, class in B.classes do
			if table.find(class.abilities, ability.id) then
				table.insert(any, `me.rpg.class == {class.n}`)
			end
		end
		for _, skill in B.skills do
			for _, give in skill.gives do
				if give.ability == ability.id and give.change == "" then
					table.insert(any, `{Skills.rank(skill)} > 0`)
				end
			end
		end
		for _, item in B.items do
			for _, give in item.gives do
				if give.ability == ability.id and give.change == "" then
					for i, kind in S.worn do
						if kind == item.kind then
							table.insert(any, `me.pack.worn[{i - 1}].id == '{item.id}'`)
						end
					end
				end
			end
		end
		if #any == 0 then
			return "false"
		end
	end
	local out = if #any > 0 then `({table.concat(any, " || ")})` else "true"
	if ability.needs_level > 1 then
		out = `{out} && me.rpg.level >= {ability.needs_level}`
	end
	return if #out > 1700 then "true" else out
end

-- The abilities on the hero's keys and those on none.
local function keys_of(S): string
	if S.slots == 0 or #S.B.abilities == 0 then
		return ""
	end
	local held, slots, spares = {}, {}, {}
	for slot = 1, S.slots do
		table.insert(held, `floor(me.rpg_abilities.slots[{(slot - 1) // 4}] / {string.format("%.0f", 1000 ^ ((slot - 1) % 4))}) % 1000`)
		table.insert(slots, fill(SLOT, {
			slot = slot,
			at = slot - 1,
			keys = S.keys,
			icons = Bits.icons(`h[{slot - 1}]`, S.abilities, "n", Icons.of_ability),
		}))
	end
	for _, ability in S.B.abilities do
		local knows = known(S, ability)
		if knows ~= "false" then
			local free = {}
			for slot = 1, S.slots do
				table.insert(free, `h[{slot - 1}] != {ability.n}`)
			end
			table.insert(spares, fill(SPARE, {
				id = ability.id,
				n = ability.n,
				name = Bits.words(ability.name),
				known = knows,
				free = table.concat(free, " && "),
				icon = Bits.icon(ability, Icons.of_ability(ability)),
			}))
		end
	end
	return fill(KEYS, { held = table.concat(held, ", "), slots = table.concat(slots, Bits.NEXT), spares = table.concat(spares, Bits.NEXT) })
end

-- The skills screen's markup and script.
function Skills.markup(S): (string, string)
	local B = S.B
	local all = packed(B)
	local tabs, trees = {}, {}
	for _, tree in B.trees do
		local any = false
		for _, skill in B.skills do
			any = any or skill.tree == tree.id
		end
		if any then
			table.insert(tabs, fill(TAB, {
				id = tree.id,
				name = Bits.words(tree.name),
				icon = Bits.icon(tree, Icons.of_tree(B, tree)),
				when = allowed(B, tree),
			}))
			table.insert(trees, tree_of(S, tree, all))
		end
	end
	local some = {}
	for word in string.gmatch(string.sub(all, 2, -2), "[^,]+") do
		table.insert(some, `{(string.gsub(word, "^ ", ""))} > 0`)
	end
	local markup = fill(SCREEN, {
		frame = S.look.frame,
		crest = Bits.icons("me.rpg.class", B.classes, "n", function(class)
			return Icons.of_class(B, class)
		end, "hero"),
		hero = S.controls.hero_here,
		close = S.controls.skills_here,
		cross = Bits.CROSS,
		tabs = table.concat(tabs, Bits.NEXT),
		reset = if S.resets then fill(RESET, { any = table.concat(some, " || ") }) else "",
		trees = table.concat(trees, "\n      "),
		card = CARD,
		keys = keys_of(S),
		ranks = all,
		who = "[me.rpg.level, me.rpg.points]",
	})
	return markup, Skills.constants(B) .. "\n" .. Skills.SCRIPT
end

return Skills
