-- Adds, copies, changes, moves or removes one attack of a fighter.
local Book = require("./book")
local Game = require("./game")
local Recipes = require("./recipes")
local Rules = require("../game/rules")
local Window = require("./window")

-- An id for an attack that its fighter doesn't use yet.
local function free(attacks, word)
	local used = {}
	for _, one in ipairs(attacks) do
		used[one.id or ""] = true
	end
	return Game.free_word(used, word)
end

-- The words of an attack a tool was given, with the two the window keeps in
-- a form of its own.
local function put(args, attack, phases)
	local out = Window.merge("a", args, attack)
	if args.own_colour == false or args.colour == "" then
		out.colour = nil
	elseif type(args.colour) == "string" then
		if not string.find(args.colour, "^#%x%x%x%x%x%x$") then
			error("A warning's colour is written as #rrggbb.", 0)
		end
		out.colour = string.lower(args.colour)
	end
	if type(args.phases) == "table" then
		local list = {}
		for _, n in ipairs(args.phases) do
			n = tonumber(n)
			if not n or n < 1 or n > phases or n % 1 ~= 0 then
				error("This fighter has " .. phases .. (phases == 1 and " phase" or " phases") .. ", so an attack can't be for phase " .. tostring(n) .. ".", 0)
			end
			list[#list + 1] = n
		end
		table.sort(list)
		-- Every phase is the same as none named.
		out.phases = #list > 0 and #list < phases and list or nil
	end
	return out
end

function run(input)
	local args = input.arguments or {}
	local found = Game.book()
	local raw = Book.copy(found.raw)
	local id = Window.fighter(found.book, args.fighter)
	local sheet, theirs = found.book.fighters[id], raw.fighters[id]
	theirs.attacks = type(theirs.attacks) == "table" and theirs.attacks or {}
	local attacks = theirs.attacks
	-- The ids as the rules read them, where the book left one out.
	for i, one in ipairs(attacks) do
		one.id = sheet.attacks[i] and sheet.attacks[i].id or one.id
	end
	local function done(what, attack, reason)
		local _, book = Window.apply({ raw = raw, reason = "Boss Fights: " .. reason, sel = { fighter = id, attack = attack }, saved = input.caller == "person" and "a" or nil })
		local now = book.fighters[id].attacks[Window.index(book.fighters[id], attack) or 0]
		local says = what
		if now then
			says ..= " " .. string.upper(string.sub(Rules.describe(now), 1, 1)) .. string.sub(Rules.describe(now), 2) .. "."
			for _, one in ipairs(Rules.check(book.fighters[id], (Window.player(Game.look())))) do
				if one.level ~= "tip" and one.attack > 0 and book.fighters[id].attacks[one.attack].id == attack then
					says ..= " " .. one.what .. " " .. one.fix
					break
				end
			end
		end
		return { says = says, fighter = id, attack = attack, page = "attacks" }
	end

	local from = Game.given(args.from)
	if args.new == true or from then
		if #attacks >= Rules.MOST_ATTACKS then
			error(sheet.name .. " has " .. Rules.MOST_ATTACKS .. " attacks, the most a fighter holds.", 0)
		end
		if from and not Recipes.ATTACKS[from] then
			error("There is no " .. from .. " to start from. Pick one of " .. Game.list(Recipes.ATTACK_ORDER, "or") .. ".", 0)
		end
		local attack = Recipes.fit_attack(from or "slam", (Window.player(Game.look())))
		attack = put(args, attack, #sheet.phases)
		attack.id = free(attacks, Game.word(Game.given(args.name) or attack.id, "attack"))
		attacks[#attacks + 1] = attack
		return done(`{sheet.name} has {attack.name} now.`, attack.id, "add " .. attack.name .. " to " .. sheet.name)
	end

	local named = Game.given(args.attack)
	local at = Window.index(sheet, named or Window.picked(found.book, Game.window()).attack)
	if not at then
		local ids = {}
		for i, one in ipairs(sheet.attacks) do
			ids[i] = one.id
		end
		error(sheet.name .. " has no attack called " .. (named or "that") .. ". It has " .. (#ids > 0 and Game.list(ids) or "none") .. ".", 0)
	end
	local name = sheet.attacks[at].name
	local own = sheet.attacks[at].id
	if args.remove == true then
		table.remove(attacks, at)
		for _, one in ipairs(attacks) do
			if one.next == own then
				one.next = nil
			end
		end
		local next_one = attacks[math.min(at, #attacks)]
		Window.apply({ raw = raw, reason = "Boss Fights: take " .. name .. " from " .. sheet.name, sel = { fighter = id, attack = next_one and next_one.id or "" } })
		return { says = `Took {name} from {sheet.name}. It has {#attacks} left.`, fighter = id, page = "attacks" }
	elseif args.copy == true then
		if #attacks >= Rules.MOST_ATTACKS then
			error(sheet.name .. " has " .. Rules.MOST_ATTACKS .. " attacks, the most a fighter holds.", 0)
		end
		local copy = put(args, Book.copy(attacks[at]), #sheet.phases)
		copy.name = Game.given(args.name) or string.sub(name, 1, 34) .. " copy"
		copy.id = free(attacks, own)
		table.insert(attacks, at + 1, copy)
		return done(`Made {copy.name}.`, copy.id, "copy " .. name)
	end
	attacks[at] = put(args, attacks[at], #sheet.phases)
	return done(`Saved {attacks[at].name or name}.`, own, "change " .. name .. " of " .. sheet.name)
end
