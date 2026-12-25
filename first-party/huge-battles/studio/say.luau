-- Small helpers the battle's tools share: reading what a person typed, and
-- what the planner's window shows.
local Say = {}

Say.PANEL = "battles"

-- A text argument, or nil when it is absent or empty.
function Say.given(value): string?
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	return if trimmed ~= "" then trimmed else nil
end

-- A whole number argument, or nil. Text from a form's box counts too.
function Say.whole(value): number?
	local n = if type(value) == "string" then tonumber(value) else value
	if type(n) ~= "number" or n ~= n or math.abs(n) > 1e9 then
		return nil
	end
	return math.floor(n + 0.5)
end

function Say.number(value): number?
	local n = if type(value) == "string" then tonumber(value) else value
	if type(n) ~= "number" or n ~= n or math.abs(n) > 1e9 then
		return nil
	end
	return n
end

-- "heavy_cavalry" as people write it: "Heavy cavalry".
function Say.title(name: string): string
	local words = string.gsub(name, "_", " ")
	return string.upper(string.sub(words, 1, 1)) .. string.sub(words, 2)
end

-- 12400 as "12,400".
function Say.count(n: number): string
	local digits = string.format("%d", math.floor(n + 0.5))
	while true do
		local more, changed = string.gsub(digits, "^(-?%d+)(%d%d%d)", "%1,%2")
		digits = more
		if changed == 0 then
			return digits
		end
	end
end

function Say.some(n: number, one: string, many: string?): string
	return `{Say.count(n)} {if n == 1 then one else many or one .. "s"}`
end

-- Text held to `most` characters, without cutting one in half.
function Say.cut(text: string, most: number): string
	if #text <= most then
		return text
	end
	local stop = most - 3
	while stop > 0 do
		local byte = string.byte(text, stop + 1)
		if byte < 0x80 or byte >= 0xC0 then
			break
		end
		stop -= 1
	end
	return string.sub(text, 1, stop) .. "..."
end

-- A few names in a row: "a, b and c", or "a, b and 4 more".
function Say.list(names: { string }, most: number?): string
	local shown = math.min(#names, most or 6)
	if shown < #names then
		return `{table.concat(names, ", ", 1, shown)} and {#names - shown} more`
	elseif shown <= 1 then
		return names[1] or ""
	end
	return `{table.concat(names, ", ", 1, shown - 1)} and {names[shown]}`
end

-- What the window keeps. Reads see it as the run started.
function Say.kept()
	local state = studio.read_panel({ part = Say.PANEL })
	return if type(state) == "table" then state else {}
end

-- Shows `values` in the window and leaves the rest of what it keeps.
function Say.show(values)
	local state = Say.kept()
	for key, value in values do
		state[key] = value
	end
	studio.write_panel({ part = Say.PANEL, state = state })
end

-- What a banner in the window says.
function Say.banner(status: string, title: string, more: string?)
	return { status = status, title = Say.cut(title, 200), description = Say.cut(more or "", 300) }
end

return Say
