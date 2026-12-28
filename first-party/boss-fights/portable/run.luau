-- Holds a copy of the rules to the answer sheet. In plain Lua, from this
-- folder: `lua run.luau`. It needs nothing but Lua 5.1 or later.
local Run = {}

local function same(a, b)
	if type(a) == "number" and type(b) == "number" then
		return a == b or math.abs(a - b) <= 1e-6 * math.max(1, math.abs(a), math.abs(b))
	elseif type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	-- Only what the sheet asks for is looked at, so rules that answer more
	-- still pass.
	for key, want in pairs(a) do
		if not same(want, b[key]) then
			return false
		end
	end
	return #a == 0 or #a == #b
end

-- How many cases were right, and a line for each that wasn't.
function Run.check(rules, sheet)
	local right, wrong = 0, {}
	local book = rules.read(sheet.book)
	-- What a case gives by name instead of in full.
	local function given(v)
		if type(v) ~= "table" then
			return v
		elseif v.fighter_of then
			return book.fighters[v.fighter_of]
		elseif v.attack_of then
			return book.fighters[v.attack_of].attacks[v.attack]
		elseif v.fight_of then
			return book.fights[v.fight_of]
		elseif v.waves_of then
			return book.fights[v.waves_of].waves
		elseif v.whole_book then
			return book
		elseif v.player then
			return rules.player(v.player)
		elseif v.none then
			return {}
		end
		return v
	end
	for i, case in ipairs(sheet.cases) do
		local give = {}
		for n, v in ipairs(case.give) do
			give[n] = given(v)
		end
		local answer
		if case.steps then
			-- One record, thought about again and again.
			answer = {}
			local s = rules.fresh(give[1], 0)
			for n, step in ipairs(case.steps) do
				if step.hurt then
					answer[n] = { broke = rules.hurt(give[1], s, step.now, case.rate, step.hurt), mode = s.mode }
				else
					local out = rules.think(give[1], give[2], s, step.now, case.rate, step.see)
					answer[n] = {
						go = out.go, gap = out.gap, event = out.event, attack = out.attack, mode = s.mode, phase = s.phase,
						call = out.call, calls = out.count or 0,
					}
				end
			end
		else
			answer = { rules[case.call]((unpack or table.unpack)(give)) }
		end
		if same(case.want, answer) then
			right = right + 1
		else
			wrong[#wrong + 1] = "case " .. i .. " (" .. (case.about or case.call) .. ") is not as the sheet says"
		end
	end
	return right, wrong
end

if arg and io and dofile then
	-- `studio/json.luau` reads the sheet; it is plain Lua too.
	local rules, json = dofile("../game/rules.luau"), dofile("../studio/json.luau")
	local file = assert(io.open("answers.json"))
	local sheet = assert(json.read(file:read("*a")))
	file:close()
	local right, wrong = Run.check(rules, sheet)
	for _, line in ipairs(wrong) do
		print(line)
	end
	print(right .. " of " .. #sheet.cases .. " right")
	os.exit(#wrong == 0 and 0 or 1)
end

return Run
