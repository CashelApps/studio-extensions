-- The designs a person saved for this game, kept in the plugin's own notes.

local Hulls = require("game/hulls")

local saved = {}

local KEY, MOST = "designs", 40

-- The list, each { name, words }.
function saved.all()
	local kept = studio.read_store({ key = KEY })
	return if type(kept) == "table" then kept else {}
end

function saved.find(name)
	local plain = string.lower(name)
	for i, one in saved.all() do
		if string.lower(one.name) == plain then
			return one, i
		end
	end
	return nil, nil
end

-- Keeps a design under `name`, in place of one that had it.
function saved.keep(name, words)
	local list = saved.all()
	local _, at = saved.find(name)
	if at then
		list[at] = { name = name, words = words }
	elseif #list >= MOST then
		error(`You have {MOST} saved designs, as many as fit. Forget one first.`, 0)
	else
		table.insert(list, { name = name, words = words })
	end
	studio.write_store({ key = KEY, value = list })
	return at ~= nil
end

function saved.forget(name)
	local list = saved.all()
	local _, at = saved.find(name)
	if not at then
		return false
	end
	table.remove(list, at)
	studio.write_store({ key = KEY, value = if #list > 0 then list else nil })
	return true
end

-- One design as a row of the page.
function saved.row(one)
	local d = Hulls.read(one.words)
	return {
		name = one.name, words = one.words,
		kind = if d then `{Hulls.KINDS[d.kind].label}, {Hulls.tidy(math.floor(d.length * 10 + 0.5) / 10)} m` else "No longer reads",
	}
end

return saved
