-- The hero screen: who the hero is, what they wear, their stats, their bag
-- and a card about whatever is pointed at, with drag and drop between the
-- bag and what is worn.
local json = require("../json")
local Bits = require("./bits")
local Icons = require("./icons")
local Rules = require("../../game/rules")
local fill = Bits.fill

local Hero = {}

-- One place of a pack and the thing in it, for the bag, what is worn and a
-- chest. `p` is the place.
local PLACE = [==[<div class="rpg-slot $(class)" :key="p.slot" c-drop="$(group)" :c-name="p.slot" c-order="game"$(accept)>$(empty)<div class="rpg-thing" v-if="p.id" tabindex="0" :c-drag="$(drag)" :c-kind="p.worn_on || 'loose'" :aria-label="p.name" :class="['i-' + p.id, 'r' + (p.numbers.rarity || 0)]" @focus="pick(p, me.pack.worn, [me.rpg.level, me.rpg.class]$(from))" @pointerenter="look(p, me.pack.worn, [me.rpg.level, me.rpg.class]$(from))">$(icons)<b class="rpg-many" v-if="p.count > 1">{{ p.count }}</b></div></div>]==]

local SCREEN = [==[
<div v-if="!screen.top" c-every="0.1" @every="close('rpg_hero')"></div>
<div class="rpg rpg-menu" v-show="screen.top">
<div class="rpg-win" c-trap>$(frame)
  <div class="rpg-top">
    <div class="rpg-crest" :class="'k' + me.rpg.class">$(crest)</div>
    <div class="rpg-who">
      <h1 class="rpg-title">$(title)</h1>
      <div class="rpg-under"><b>Level {{ me.rpg.level }}</b><div class="rpg-xp rpg-fill" :style="{'--f': (me.rpg.xp[1] > 0 ? 100 * clamp(me.rpg.xp[0] / me.rpg.xp[1], 0, 1) : 100) + '%'}"><div></div></div><span class="rpg-dim" v-if="me.rpg.xp[1] > 0">{{ number(me.rpg.xp[0]) }} / {{ number(me.rpg.xp[1]) }} XP</span></div>
    </div>
    $(tabs)$(purse)<button class="rpg-x" aria-label="Close" accesskey="$(close)" @click="close()">$(cross)</button>
  </div>
  <div class="rpg-body"><div class="rpg-main">
    <div class="rpg-card rpg-self">
      <div class="rpg-doll"><div class="rpg-figure" style="grid-row: 1 / span $(rows)" :class="'k' + me.rpg.class">$(figure)</div><template v-for="p in me.pack.worn">$(worn)</template></div>
      <div class="rpg-stats"><div class="rpg-line"></div>
      <div class="rpg-head"><span>Stats</span><span class="rpg-badge" v-if="me.rpg.raises > 0">{{ me.rpg.raises }} to spend</span></div>
      <div class="rpg-scroll" c-list>$(stats)</div></div>
    </div>
    <div class="rpg-card rpg-bag" @drop="rpg('move')" @pointerleave="look(local.at ? $(picked) : null, me.pack.worn, [me.rpg.level, me.rpg.class])">
      <div class="rpg-head"><span>Bag</span><span class="rpg-dim">{{ me.pack.used }} / {{ me.pack.size }}</span></div>
      <div class="rpg-scroll" c-list><div class="rpg-grid"><template v-for="p in me.pack.slots">$(bag)</template></div></div>
      <div class="rpg-does"><button class="rpg-key" @click="rpg('sort')">Sort</button></div>
    </div></div>
    $(card)
  </div>
</div>
<div v-if="local.at" c-every="0.2" @every="again($(picked), me.pack.worn, [me.rpg.level, me.rpg.class])"></div>
</div>
]==]

-- The card about what is pointed at. The words in it are worked out by the
-- screen's script, `CARD_SCRIPT`.
local CARD = [==[<div class="rpg-card rpg-tip">
      <div class="rpg-tip-in" v-if="local.tip" :class="'r' + local.tip.r">
        <div class="rpg-tip-top"><div class="rpg-slot"><div class="rpg-thing" :class="['i-' + local.tip.id, 'r' + local.tip.r]">$(icons)</div></div><div class="rpg-fill"><div class="rpg-tip-name">{{ local.tip.name }}</div><div class="rpg-dim">{{ local.tip.kind }}</div></div></div>
        <div class="rpg-line"></div>
        <div class="rpg-scroll" c-list>
          <div class="rpg-tip-line" v-for="line in local.tip.lines" :key="line">{{ line }}</div>
          <div class="rpg-tip-more" v-if="local.tip.about">{{ local.tip.about }}</div>
          <div class="rpg-bad" v-for="need in local.tip.needs" :key="need">{{ need }}</div>
          <template v-if="local.tip.other"><div class="rpg-line"></div><div class="rpg-dim">Next to {{ local.tip.other }}</div><div v-for="v in local.tip.versus" :key="v[0]" :class="v[1] ? 'rpg-good' : 'rpg-bad'">{{ v[0] }}</div></template>
          <div class="rpg-tip-worth" v-if="local.tip.price">Worth {{ number(local.tip.price) }}</div>
        </div>
        <div class="rpg-does">$(does)</div>
      </div>
      <div class="rpg-tip-in" v-else-if="local.about"><div class="rpg-tip-name">{{ local.about.name }}</div><div class="rpg-line"></div><div>{{ local.about.says }}</div></div>
      <div class="rpg-tip-none rpg-dim" v-else>$(none)</div>
    </div>]==]

local DOES = [==[<button class="rpg-key go" v-if="local.tip.wear" accesskey="e" @click="press('$(wear)', local.tip.slot)">Wear <span class="rpg-hint">E</span></button><button class="rpg-key go" v-if="local.tip.worn" accesskey="e" @click="press('$(wear)', local.tip.slot)">Take off <span class="rpg-hint">E</span></button><button class="rpg-key go" v-if="local.tip.use" accesskey="e" @click="press('$(eat)', local.tip.slot)">Use <span class="rpg-hint">E</span></button><button class="rpg-key" v-if="!local.tip.worn" accesskey="x" @click="press('$(drop)', local.tip.slot)">Drop <span class="rpg-hint">X</span></button>]==]

local STAT = [==[<div class="rpg-stat s-$(id)" @pointerenter="about('$(id)')">$(icon)<span class="rpg-fill">$(name)</span><b>{{ number(round(me.stats.$(id), 1)) }}$(unit)</b>$(plus)</div>]==]
local PLUS = [==[<button class="rpg-plus" v-if="me.rpg.raises > 0" aria-label="Raise $(name)" @focus="about('$(id)')" @click="rpg('raise', '$(id)', 1)">+</button>]==]

-- What the card says, worked out from the book. The same sums as the
-- game's rules (`gear_name`, `gear_lines`, `price`): change the two
-- together.
Hero.CARD_SCRIPT = [==[
const minus = "−";
const written = (n) => {
  const m = Math.floor(Math.abs(n) * 10 + 0.5) / 10;
  const whole = String(Math.floor(m)).replace(/\B(?=(\d{3})+$)/g, ",");
  const tenth = Math.floor(m * 10 + 0.5) % 10;
  return (n < 0 && m > 0 ? minus : "") + whole + (tenth > 0 ? "." + tenth : "");
};
const signed = (n, percent) => (n < 0 ? "" : "+") + written(n) + (percent ? "%" : "");
const power = (item, num) => (RARITIES[num.rarity] ? RARITIES[num.rarity][1] : 1) * (1 + item.grows / 100 * (Math.max(1, num.level || 1) - 1));
// What a piece of gear's affixes give: [the affix, how much].
const affixes = (num) => {
  const found = [];
  for (let i = 1; i <= 5; i++) {
    const packed = num["affix_" + i] || 0;
    const affix = AFFIXES[Math.floor(packed / 1000)];
    if (packed > 0 && affix) {
      const value = affix.from + (affix.to - affix.from) * (packed % 1000) / 999 + affix.each * (Math.max(1, num.level || 1) - 1);
      const whole = affix.from % 1 === 0 && affix.to % 1 === 0;
      found.push([affix, whole ? Math.floor(value + 0.5) : Math.floor(value * 10 + 0.5) / 10]);
    }
  }
  return found;
};
export const nameOf = (place) => {
  const item = ITEMS[place.id];
  const words = (item && item.name) || place.name;
  let before = "", after = "";
  for (const [affix] of affixes(place.numbers || {})) {
    if (affix.before) before = before || affix.name + " ";
    else after = after || " " + affix.name;
  }
  return before + words + after;
};
export const linesOf = (place) => {
  const item = ITEMS[place.id], num = place.numbers || {}, lines = [];
  if (!item) return lines;
  if (num.damage > 0) lines.push(written(num.damage) + " damage");
  const times = power(item, num);
  for (const give of item.gives) {
    if (give.says) { lines.push(give.says); continue; }
    const to = give.ability ? "" : " " + STATS[give.stat][0];
    const by = give.ability ? give.ability + ": " : "", of = give.ability ? " " + give.change : "";
    const percent = give.stat && STATS[give.stat][1];
    if (give.add) lines.push(by + signed(give.add * times, percent) + to + of);
    if (give.percent) lines.push(by + signed(give.percent * times, true) + to + of + (percent ? " in all" : ""));
  }
  for (const [affix, value] of affixes(num)) lines.push(signed(value, affix.percent || STATS[affix.stat][1]) + " " + STATS[affix.stat][0]);
  return lines;
};
export const priceOf = (place) => {
  const item = ITEMS[place.id];
  return item ? Math.floor(item.price * power(item, place.numbers || {}) + 0.5) : 0;
};
// What it adds to each stat, for comparing two.
const totals = (place) => {
  const sum = {}, item = ITEMS[place.id], num = place.numbers || {};
  const add = (key, by) => { sum[key] = (sum[key] || 0) + by; };
  if (num.damage) add("damage", num.damage);
  if (!item) return sum;
  const times = power(item, num);
  for (const give of item.gives) {
    if (give.stat && give.add) add(give.stat, give.add * times);
    if (give.stat && give.percent) add(give.stat + "%", give.percent * times);
  }
  for (const [affix, value] of affixes(num)) add(affix.stat + (affix.percent ? "%" : ""), value);
  return sum;
};
const versus = (place, other) => {
  const a = totals(place), b = totals(other), out = [];
  for (const key of new Set([...Object.keys(a), ...Object.keys(b)])) {
    const by = Math.floor(((a[key] || 0) - (b[key] || 0)) * 10 + 0.5) / 10;
    if (by === 0) continue;
    const id = key.replace("%", ""), stat = STATS[id];
    out.push([signed(by, stat && (stat[1] || id !== key)) + " " + (stat ? stat[0] : "damage"), by > 0]);
  }
  return out.slice(0, 8);
};
const tell = (local, place, worn, hero, from) => {
  const item = ITEMS[place.id], num = place.numbers || {};
  const needs = [];
  if (item && item.level > hero[0]) needs.push("Needs level " + item.level);
  if (item && item.classes.length && !item.classes.includes(hero[1])) needs.push("Only for " + item.classes.map((n) => CLASSES[n]).join(" or "));
  const other = !place.worn && place.worn_on ? worn.find((one) => one.worn === place.worn_on && one.id) : null;
  const rarity = RARITIES[num.rarity];
  local.about = null;
  local.tip = {
    from: from || "", slot: place.slot, key: place.key, id: place.id, r: num.rarity || 0, picture: place.picture || "",
    name: nameOf(place),
    kind: [rarity && rarity[0], place.worn_on || (item && item.kind) || place.use, num.level ? "level " + num.level : ""].filter(Boolean).join(" · "),
    lines: linesOf(place).slice(0, 12), about: (item && item.about) || "", needs,
    other: other ? nameOf(other) : "", versus: other ? versus(place, other) : [],
    price: priceOf(place), worn: !!place.worn, wear: !place.worn && !!place.worn_on, use: !place.worn_on && USES.includes(place.use),
  };
};
// Pointed at: said on the card until the pointer goes elsewhere.
export function look(local, place, worn, hero, from) {
  if (place && place.id) tell(local, place, worn, hero, from);
}
// Pressed or reached with the pad: kept on the card.
export function pick(local, place, worn, hero, from) {
  if (place && place.id) { local.at = place.slot; local.from = from || ""; tell(local, place, worn, hero, from); }
}
// Whether what the card tells of is still there: a sword put on leaves the
// slot to what was worn.
export function again(local, place, worn, hero) {
  if (!place || !place.id) { local.at = 0; if (local.tip) local.tip = null; return; }
  const tip = local.tip;
  if (tip && tip.slot === place.slot && tip.from === local.from && tip.key !== place.key) tell(local, place, worn, hero, local.from);
}
export function about(local, id) {
  if (!STATS[id]) return;
  local.tip = null;
  local.at = 0;
  local.about = { name: STATS[id][0], says: STATS[id][2] };
}
]==]

-- What an item gives as the script reads it.
local function gives_of(B, gives)
	local out = {}
	for _, give in gives do
		if give.stat then
			table.insert(out, { stat = give.stat, add = give.add, percent = give.percent })
		end
		if give.ability then
			local ability = B.by.abilities[give.ability]
			if give.change == "" then
				table.insert(out, { says = `Teaches {ability.name}` })
			else
				table.insert(out, { ability = ability.name, change = give.change, add = give.add, percent = give.percent })
			end
		end
	end
	return json.list(out)
end

-- The book's words and numbers the card needs, as the script's constants.
function Hero.constants(B): string
	local items, affixes, rarities, stats, classes = {}, {}, {}, {}, {}
	for _, item in B.items do
		local for_classes = {}
		for _, id in item.classes do
			table.insert(for_classes, B.by.classes[id].n)
		end
		items[item.id] = {
			name = if item.name ~= Rules.plain_name(item.id) then item.name else "",
			about = item.about,
			kind = item.kind,
			gives = gives_of(B, item.gives),
			grows = item.gives_each_level,
			level = item.needs_level,
			classes = json.list(for_classes),
			price = item.price,
		}
	end
	for _, affix in B.affixes do
		if affix.stat then
			affixes[tostring(affix.n)] = {
				name = affix.name,
				before = affix.goes == "before",
				stat = affix.stat,
				from = affix.from,
				to = affix.to,
				each = affix.each_level,
				percent = affix.percent,
			}
		end
	end
	for _, rarity in B.rarities do
		rarities[tostring(rarity.n)] = { rarity.name, rarity.power }
	end
	for _, stat in B.stats do
		stats[stat.id] = { stat.name, stat.shown == "percent", stat.about }
	end
	for _, class in B.classes do
		classes[tostring(class.n)] = class.name
	end
	local out = {}
	for _, row in { { "ITEMS", items }, { "AFFIXES", affixes }, { "RARITIES", rarities }, { "STATS", stats }, { "CLASSES", classes } } do
		table.insert(out, `const {row[1]} = {json.rows(row[2])};`)
	end
	return table.concat(out, "\n")
end

-- One place of a pack, for the hero and chest screens.
function Hero.place(S, how): string
	local B = S.B
	return fill(PLACE, {
		class = how.class or "",
		group = how.group,
		accept = how.accept or "",
		empty = how.empty or "",
		drag = how.drag or "p.key",
		from = if how.from then `, '{how.from}'` else "",
		icons = Bits.icons("p.id", B.items, "id", Icons.of_item, "bag", "p.picture"),
	})
end

-- The card, for the hero and chest screens: `does` are its buttons.
function Hero.card(S, does: string, none: string): string
	return fill(CARD, {
		icons = Bits.icons("local.tip.id", S.B.items, "id", Icons.of_item, "bag", "local.tip.picture"),
		does = does,
		none = none,
	})
end

-- The drawing of an empty worn slot, by what is worn there.
local WORN = {
	hand = "sword",
	["off-hand"] = "shield",
	offhand = "shield",
	shield = "shield",
	weapon = "sword",
	head = "head",
	helmet = "head",
	hat = "head",
	chest = "chest",
	body = "chest",
	armour = "chest",
	hands = "hand",
	gloves = "hand",
	legs = "legs",
	feet = "feet",
	boots = "feet",
	ring = "ring",
	finger = "ring",
	neck = "neck",
	amulet = "neck",
	back = "bag",
	belt = "box",
	trinket = "gem",
}

-- The hero screen's markup and script.
function Hero.markup(S): (string, string)
	local B = S.B
	local shown, raised, rest = {}, {}, {}
	for _, stat in B.stats do
		if stat.shown ~= "hidden" then
			table.insert(if stat.raise then raised else rest, stat)
		end
	end
	for _, list in { raised, rest } do
		for _, stat in list do
			local values = {
				id = stat.id,
				name = Bits.words(stat.name),
				icon = Icons.svg(Icons.of_stat(stat)),
				unit = if stat.shown == "percent" then "%" else "",
			}
			values.plus = if stat.raise then fill(PLUS, values) else ""
			table.insert(shown, fill(STAT, values))
		end
	end
	local empties = {}
	for _, kind in S.worn do
		local drawn = WORN[string.lower(kind)] or "gem"
		empties[drawn] = empties[drawn] or { drawn = drawn, kinds = {} }
		if not table.find(empties[drawn].kinds, kind) then
			table.insert(empties[drawn].kinds, kind)
		end
	end
	local rows = {}
	for _, drawn in Bits.keys(empties) do
		table.insert(rows, {
			values = empties[drawn].kinds,
			draw = function(when)
				return Icons.svg(drawn, nil, when)
			end,
		})
	end
	local empty = `<div class="rpg-empty" v-if="!p.id">{Bits.choose("p.worn", rows, Icons.svg("gem"))}</div>`
	local crest = Bits.icons("me.rpg.class", B.classes, "n", function(class)
		return Icons.of_class(B, class)
	end, "hero")
	local coin = S.coin
	local markup = fill(SCREEN, {
		frame = S.look.frame,
		crest = crest,
		title = if #B.classes > 0
			then Bits.said("me.rpg.class", B.classes, "n", function(class)
				return class.name
			end) .. "<template v-else>Hero</template>"
			else "Hero",
		tabs = if #B.skills > 0
			then `<div class="rpg-tabs"><span class="rpg-tab on">Hero</span><button class="rpg-tab" accesskey="{S.controls.skills_here}" @click="open('rpg_skills')">Skills<span class="rpg-badge" v-if="me.rpg.points > 0">\{\{ me.rpg.points }}</span></button></div>`
			else "",
		purse = if coin then `<div class="rpg-purse i-{coin.id}">{Icons.svg(Icons.of_item(coin))}<span>\{\{ number(me.pack.count['{coin.id}']) }}</span></div>` else "",
		close = S.controls.hero_here,
		cross = Bits.CROSS,
		figure = if S.flat then crest else `<c-model class="rpg-live" object="{S.hero}" camera-orbit="195deg 82deg 95%"></c-model>`,
		worn = Hero.place(S, { group = "worn", class = "rpg-on", accept = ' :c-accept="p.worn"', empty = empty }),
		stats = table.concat(shown, Bits.NEXT),
		bag = Hero.place(S, { group = "bag" }),
		rows = math.max(1, math.ceil(#S.worn / 2)),
		picked = "(local.at <= me.pack.worn.length ? me.pack.worn[local.at - 1] : me.pack.slots[local.at - 1 - me.pack.worn.length])",
		card = Hero.card(S, fill(DOES, S.controls), "Point at anything here to read about it. Drag things to move, wear or swap them."),
	})
	return markup, Hero.script(S)
end

-- The script of the card, for the hero and chest screens.
function Hero.script(S): string
	return Hero.constants(S.B) .. `\nconst USES = {json.encode(json.list(S.uses))};\n` .. Hero.CARD_SCRIPT
end

return Hero
