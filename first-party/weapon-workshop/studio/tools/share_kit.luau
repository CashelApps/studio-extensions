-- The kit as words to copy: all of it, or one weapon with what goes on it.
-- Another game's workshop takes it with bring_kit, and the format pages say
-- how any other engine reads it. It changes nothing in the game.

local Rules = require("game/rules")
local common = require("../common")
local forms = require("../forms")
local kit_file = require("../kit_file")
local util = require("../util")

-- What a page's box holds.
local MOST = 48 * 1024

function run(input)
	local arguments = input.arguments or {}
	local kit = util.copy(common.need())
	local id = forms.chosen(arguments.share_what)
	local name = "The whole kit"
	if id then
		local weapon = common.need_entry(kit, "weapons", id)
		name = weapon.name
		local book = Rules.open(kit)
		local slots, parts = {}, {}
		for _, slot in Rules.every_slot(book, book.weapon[id]) do
			slots[slot] = true
			for _, part in Rules.parts_for(book, book.weapon[id], slot) do
				parts[part.id] = true
			end
		end
		local function only(list, keep)
			local out = {}
			for _, entry in list do
				if keep(entry) then
					table.insert(out, entry)
				end
			end
			return out
		end
		kit.weapons = { weapon }
		kit.slots = only(kit.slots, function(slot)
			return slots[slot.id]
		end)
		kit.parts = only(kit.parts, function(part)
			return parts[part.id]
		end)
		kit.builds = only(kit.builds, function(build)
			return build.weapon == id
		end)
		-- Words that name what stays behind would stop the kit it goes into.
		local words = {}
		for _, one in kit.weapons do
			words[one.id], words[one.class or ""] = true, true
			for _, tag in one.tags or {} do
				words[tag] = true
			end
		end
		local part_words = {}
		for _, part in kit.parts do
			part_words[part.id] = true
			for _, tag in part.tags or {} do
				part_words[tag] = true
			end
		end
		for _, part in kit.parts do
			part.fits = part.fits and only(part.fits, function(word)
				return words[word]
			end)
			part.blocks = part.blocks and only(part.blocks, function(word)
				return part_words[word] or slots[word]
			end)
			part.adds = part.adds and only(part.adds, function(slot)
				return slots[slot]
			end)
		end
		kit.used, kit.name = nil, weapon.name
	end
	local text = kit_file.to_json(kit)
	if #text > MOST then
		error(`{name} is {math.ceil(#text / 1024)} KB and the box holds {MOST // 1024}. {if id then "Copy modules/weapon-kit.luau from the game's files instead." else "Share one weapon at a time, or copy modules/weapon-kit.luau from the game's files."}`, 0)
	end
	local answer = common.tell(arguments, "share", `{name} is below, ready to copy.`, { share_text = text })
	answer.kit = text
	return answer
end
