-- What in the book uses an entry, so whoever changes it knows what else
-- changes with it.
local Rules = require("game/rules")

local Uses = {}

--- The names of everything that uses an entry of a section, each once.
function Uses.of(B, section: string, id: string): { string }
	local names = {}
	local function add(name)
		if not table.find(names, name) then
			table.insert(names, name)
		end
	end
	local function gives(list, name)
		for _, give in list do
			if (section == "stats" and give.stat == id) or (section == "abilities" and give.ability == id) then
				add(name)
			end
		end
	end
	local function in_steps(steps, name)
		if section == "stats" and steps and table.find(steps, "$" .. id) then
			add(name)
		end
	end
	for _, one in B.stats do
		in_steps(one.steps, one.name)
	end
	for _, one in B.abilities do
		in_steps(one.steps, one.name)
		if section == "buffs" and one.effect == id then
			add(one.name)
		end
	end
	for _, one in B.skills do
		gives(one.gives, one.name)
		if section == "skills" and table.find(one.needs, id) then
			add(one.name)
		end
	end
	for _, one in B.buffs do
		gives(one.gives, one.name)
	end
	for _, one in B.items do
		gives(one.gives, one.name)
		if (section == "rarities" and one.rarity == id) or (section == "classes" and table.find(one.classes, id)) then
			add(one.name)
		end
	end
	for _, one in B.affixes do
		if section == "stats" and one.stat == id then
			add(one.name)
		end
	end
	for _, one in B.classes do
		if
			(section == "abilities" and table.find(one.abilities, id))
			or (section == "trees" and table.find(one.trees, id))
			or (section == "items" and table.find(one.items, id))
			or (section == "stats" and (one.stats[id] or one.each_level[id]))
		then
			add(one.name)
		end
	end
	for _, one in B.loot do
		for _, rows in { one.always, one.drops } do
			for _, row in rows do
				if (section == "items" and row.item == id) or (section == "loot" and row.table == id) or (section == "rarities" and row.rarity == id) then
					add(one.name)
				end
			end
		end
	end
	return names
end

--- What is wrong with an entry, in a few words, or nothing.
function Uses.wrong(B, section: string, id: string): string
	local says = {}
	for _, problem in B.problems do
		if problem.section == section and problem.id == id and #says < 3 then
			local field = if problem.field ~= "" then `{Rules.plain_name(problem.field)} ` else ""
			table.insert(says, field .. problem.says)
		end
	end
	return table.concat(says, ". ")
end

return Uses
