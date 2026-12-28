-- The class screen: a card for each class, with what it is good at and the
-- abilities it begins with. It opens itself for a hero of no class and
-- closes once they have one.
local Bits = require("./bits")
local Icons = require("./icons")
local fill = Bits.fill

local Class = {}

local SCREEN = [==[
<div v-if="me.rpg.class > 0" c-every="0.1" @every="close('rpg_class')"></div>
<div class="rpg rpg-menu" c-open-when="me.rpg.class == 0 && me.rpg.level > 0">
<div class="rpg-win rpg-win-pick" c-trap>$(frame)
  <div class="rpg-top"><div class="rpg-who rpg-ask"><h1 class="rpg-title">Who will you be?</h1></div></div>
  <div class="rpg-pick">$(cards)</div>
</div>
</div>
]==]

local CARD = [==[<div class="rpg-class k$(n)"><div class="rpg-crest">$(icon)</div><div class="rpg-title">$(name)</div><div class="rpg-dim rpg-about">$(about)</div><div class="rpg-meters">$(meters)</div><div class="rpg-kit">$(abilities)</div><button class="rpg-key go" aria-label="Choose $(name)" @click="rpg('class', '$(id)')">Choose</button></div>]==]

local METER = [==[<div class="rpg-meter"><span>$(name)</span><div><i style="width: $(part)%"></i></div></div>]==]

-- The most stats a card shows.
local METERS = 5

local function starts(class, stat): number
	return class.stats[stat.id] or stat.start
end

-- The class screen's markup, or nil for a book with nothing to choose.
function Class.markup(S): string?
	local B = S.B
	local classes = {}
	for _, class in B.classes do
		if class.playable then
			table.insert(classes, class)
		end
	end
	if #classes < 2 then
		return nil
	end
	-- The stats the classes differ in, those heroes raise first.
	local stats = {}
	for _, raised in { true, false } do
		for _, stat in B.stats do
			local differs = false
			for _, class in classes do
				differs = differs or starts(class, stat) ~= starts(classes[1], stat)
			end
			if differs and stat.raise == raised and stat.shown ~= "hidden" and not stat.steps and #stats < METERS then
				table.insert(stats, stat)
			end
		end
	end
	local cards = {}
	for _, class in classes do
		local meters, abilities = {}, {}
		for _, stat in stats do
			local most = 0
			for _, other in classes do
				most = math.max(most, starts(other, stat))
			end
			table.insert(meters, fill(METER, {
				name = Bits.words(stat.name),
				part = math.floor(if most > 0 then 100 * math.clamp(starts(class, stat) / most, 0, 1) else 0),
			}))
		end
		for _, id in class.abilities do
			local ability = B.by.abilities[id]
			table.insert(abilities, `<div class="rpg-slot" title="{Bits.words(ability.name)}"><div class="rpg-thing a{ability.n}">{Bits.icon(ability, Icons.of_ability(ability))}</div></div>`)
		end
		table.insert(cards, fill(CARD, {
			id = class.id,
			n = class.n,
			name = Bits.words(class.name),
			about = Bits.words(class.about),
			icon = Bits.icon(class, Icons.of_class(B, class)),
			meters = table.concat(meters, Bits.NEXT),
			abilities = table.concat(abilities, Bits.NEXT),
		}))
	end
	return fill(SCREEN, { frame = S.look.frame, cards = table.concat(cards, Bits.NEXT) })
end

return Class
