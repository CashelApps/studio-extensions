-- The chest screen: what something opened holds beside the hero's own bag.
-- It opens itself when the hero opens a chest, a corpse or a stash whose
-- treasure stays in its own pack, and closes when they walk away.
local Bits = require("./bits")
local Hero = require("./hero")
local Icons = require("./icons")
local fill = Bits.fill

local Chest = {}

local SCREEN = [==[
<div v-if="!screen.top || me.rpg.open[0] < 0" c-every="0.1" @every="close('rpg_chest')"></div>
<div class="rpg rpg-menu" v-show="screen.top" c-open-when="me.rpg.open[0] >= 0 && game.tick - me.rpg.open[1] < 30" :c-reads="'#' + me.rpg.open[0]">
<template v-for="c in [objects['#' + me.rpg.open[0]]]"><div class="rpg-win" c-trap v-if="c && c.pack">$(frame)
  <div class="rpg-top">
    <div class="rpg-crest">$(box)</div>
    <div class="rpg-who"><h1 class="rpg-title">{{ c.name }}</h1><div class="rpg-dim">{{ c.pack.used == 0 ? 'Empty' : c.pack.used + (c.pack.used == 1 ? ' thing inside' : ' things inside') }}</div></div>
    $(purse)<button class="rpg-x" aria-label="Close" accesskey="$(close)" @click="rpg('close')">$(cross)</button>
  </div>
  <div class="rpg-body" @drop="rpg('move')"><div class="rpg-main">
    <div class="rpg-card rpg-chest">
      <div class="rpg-head"><span>Inside</span></div>
      <div class="rpg-scroll" c-list><div class="rpg-grid"><template v-for="p in c.pack.slots">$(inside)</template></div></div>
      <div class="rpg-does"><button class="rpg-key" :class="c.pack.used > 0 ? 'go' : 'off'" accesskey="r pad:north" @click="rpg('take_all')">Take all <span class="rpg-hint">R</span></button></div>
    </div>
    <div class="rpg-card rpg-bag">
      <div class="rpg-head"><span>Bag</span><span class="rpg-dim">{{ me.pack.used }} / {{ me.pack.size }}</span></div>
      <div class="rpg-scroll" c-list><div class="rpg-grid"><template v-for="p in me.pack.slots">$(bag)</template></div></div>
      <div class="rpg-does"><button class="rpg-key" @click="rpg('sort')">Sort</button></div>
    </div></div>
    $(card)
  </div>
  <div v-if="local.at" c-every="0.2" @every="again(local.from == 'chest' ? c.pack.slots[local.at - 1 - c.pack.worn.length] : me.pack.slots[local.at - 1 - me.pack.worn.length], me.pack.worn, [me.rpg.level, me.rpg.class])"></div>
</div></template>
</div>
]==]

local DOES = [==[<button class="rpg-key go" v-if="local.tip.from == 'chest'" accesskey="e pad:west" @click="rpg('take', local.tip.slot)">Take <span class="rpg-hint">E</span></button><button class="rpg-key go" v-else accesskey="e pad:west" @click="rpg('put', local.tip.slot)">Put in <span class="rpg-hint">E</span></button>]==]

-- The chest screen's markup and script.
function Chest.markup(S): (string, string)
	local coin = S.coin
	local markup = fill(SCREEN, {
		frame = S.look.frame,
		box = Icons.svg("box"),
		cross = Bits.CROSS,
		close = S.controls.hero_here,
		purse = if coin then `<div class="rpg-purse i-{coin.id}">{Icons.svg(Icons.of_item(coin))}<span>\{\{ number(me.pack.count['{coin.id}']) }}</span></div>` else "",
		inside = Hero.place(S, { group = "chest", from = "chest" }),
		bag = Hero.place(S, { group = "bag" }),
		card = Hero.card(S, DOES, "Point at anything to read about it. Drag things across, or press Take."),
	})
	return markup, Hero.script(S)
end

return Chest
