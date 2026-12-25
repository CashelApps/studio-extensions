-- The game's characters as Skills and Loot sees them: who has levels, whose
-- loot is whose, and the moves a character's model can make.
local Things = require("./things")
local Rules = require("game/rules")
local game = require("./game")
local json = require("./json")
local util = require("./util")

local Heroes = {}

--- The clips an object's model has, with those of what hangs under it, in
--- order and each once.
function Heroes.clips(object): { string }
	local assets = game.main().assets
	local names, seen = {}, {}
	if type(assets) ~= "table" then
		return names
	end
	local function add(id)
		local asset = assets[id]
		local model = type(asset) == "table" and asset.model
		for _, clip in (type(model) == "table" and type(model.animations) == "table" and model.animations) or {} do
			local name = if type(clip) == "table" then clip.name else clip
			if type(name) == "string" and not seen[name] then
				seen[name] = true
				table.insert(names, name)
			end
		end
	end
	-- A sprite's own animations, as Phaser or Aseprite writes them.
	local function add_sheet(text: string)
		local read, sheet = pcall(json.decode, text)
		if not read or type(sheet) ~= "table" then
			return
		end
		local meta = type(sheet.meta) == "table" and sheet.meta or sheet
		for _, list in { sheet, sheet.anims or {}, meta.frameTags or {} } do
			for _, one in if type(list) == "table" then list else {} do
				local name = type(one) == "table" and (one.key or one.name)
				if type(name) == "string" and not seen[name] then
					seen[name] = true
					table.insert(names, name)
				end
			end
		end
	end
	local function walk(node)
		for key, value in node do
			if key == "sprite_animations" and type(value) == "string" then
				add_sheet(value)
			elseif key ~= "id" and key ~= "name" and type(value) == "string" then
				add(value)
			end
		end
		for _, child in (type(node.children) == "table" and node.children) or {} do
			if type(child) == "table" then
				walk(child)
			end
		end
	end
	if type(object.node) == "table" then
		walk(object.node)
	end
	return names
end

--- What an object is to Skills and Loot, or nil for one it has no part in:
--- its class, level, abilities and loot table.
function Heroes.of(B, object)
	local _, levels = game.behaviour_of(object, Things.LEVELS)
	local _, abilities = game.behaviour_of(object, Things.ABILITIES)
	local _, treasure = game.behaviour_of(object, Things.TREASURE)
	if not (levels or abilities or treasure) then
		return nil
	end
	local class = levels and util.given(levels.settings.class)
	local loot = treasure and util.given(treasure.settings.table)
	local entry = class and B.by.classes[class]
	local drops = loot and B.by.loot[loot]
	local wrong = {}
	if class and not entry then
		table.insert(wrong, `its class {class} isn't in the book`)
	end
	if treasure and not loot then
		table.insert(wrong, "it has no loot table yet")
	elseif loot and not drops then
		table.insert(wrong, `its loot table {loot} isn't in the book`)
	end
	return {
		id = object.id,
		name = object.name,
		player = object.player,
		levels = levels ~= nil,
		class = class or "",
		class_name = if entry then entry.name elseif levels and object.player then "The player picks" else "",
		level = if levels then levels.settings.level or 1 else 0,
		tough = if levels then levels.settings.tough or 100 else 100,
		fierce = if levels then levels.settings.fierce or 100 else 100,
		abilities = abilities ~= nil,
		loot = loot or "",
		loot_name = if drops then drops.name else loot or "",
		when = if treasure then treasure.settings.when or "beaten" else "",
		wrong = table.concat(wrong, ", "),
	}
end

--- Every one of them in the game, the players first.
function Heroes.all(B)
	local players, others = {}, {}
	for _, object in game.objects() do
		local one = Heroes.of(B, object)
		if one then
			table.insert(if one.player then players else others, one)
		end
	end
	for _, one in others do
		table.insert(players, one)
	end
	return players
end

--- A hero for the rules to work out, levelled up sensibly: every skill
--- point it would have by then spent on what opens first, one tree after
--- another, but for the `keeps` points it has still to spend. `gear` is a
--- list of item ids, worn at the hero's level.
function Heroes.build(B, how)
	local level = math.clamp(math.floor(how.level or 1), 1, B.levels.most)
	local class = B.by.classes[how.class or ""]
	local hero = { class = if class then class.id else nil, level = level, ranks = {}, raised = {}, gear = {}, buffs = {} }
	local points = Rules.points_at(B, level)
	local left = points
	if how.skills then
		for id, rank in how.skills do
			local skill = B.by.skills[id]
			if not skill then
				error(`The book has no skill called {id}.`, 0)
			end
			hero.ranks[id] = math.clamp(math.floor(rank), 0, skill.ranks)
		end
		local _, all = Rules.spent(B, hero.ranks)
		left -= all
	else
		-- The trees of its class come first in the order the class names them.
		local skills = {}
		for _, tree in if class and #class.trees > 0 then class.trees else {} do
			for _, skill in B.by.trees[tree].skills do
				table.insert(skills, skill)
			end
		end
		skills = if #skills > 0 then skills else B.skills
		local more, keeps = true, how.keeps or 0
		while more and left > keeps do
			more = false
			for _, skill in skills do
				if left - skill.cost >= keeps and Rules.can_learn(B, hero, left, skill.id) then
					hero.ranks[skill.id] = (hero.ranks[skill.id] or 0) + 1
					left -= skill.cost
					more = true
				end
			end
		end
	end
	if how.stats then
		for id, spent in how.stats do
			if not B.by.stats[id] then
				error(`The book has no stat called {id}.`, 0)
			end
			hero.raised[id] = math.max(0, math.floor(spent))
		end
	end
	for _, id in how.gear or {} do
		local item = B.by.items[id]
		if not item then
			error(`The book has no item called {id}.`, 0)
		end
		local numbers = { rarity = 0, level = level, damage = math.floor(item.damage + item.damage_each_level * (level - 1) + 0.5) }
		local rarity = B.by.rarities[item.rarity or ""] or B.rarities[1]
		if item.gear and rarity then
			numbers.rarity = rarity.n
			numbers.damage = math.floor((item.damage + item.damage_each_level * (level - 1)) * rarity.power + 0.5)
		end
		table.insert(hero.gear, { id = id, numbers = numbers })
	end
	return hero, left
end

return Heroes
