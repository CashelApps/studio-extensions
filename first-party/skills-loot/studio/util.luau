-- Small helpers the tools share.
local util = {}

--- A table's keys in order, so the same input always makes the same edits.
function util.keys(of): { any }
	local out = {}
	for key in of or {} do
		table.insert(out, key)
	end
	table.sort(out, function(a, b)
		return tostring(a) < tostring(b)
	end)
	return out
end

--- A name as an id: `Red potion` is `red-potion`.
function util.slug(text: string): string
	local out = string.lower(text)
	out = string.gsub(out, "[^%w]+", "-")
	out = string.gsub(out, "^%-+", "")
	out = string.gsub(out, "%-+$", "")
	return string.sub(out, 1, 48)
end

--- `one`, `one and two` or `one, two and three`.
function util.listed(words: { string }): string
	if #words < 2 then
		return words[1] or ""
	end
	return table.concat(words, ", ", 1, #words - 1) .. " and " .. words[#words]
end

--- `1 item`, `2 items`.
function util.count(n: number, one: string, many: string?): string
	return `{n} {if n == 1 then one else many or one .. "s"}`
end

--- What a tool was given, or nil for one left out or empty.
function util.given(value)
	if value == nil or value == "" then
		return nil
	end
	return value
end

--- Whether a list holds `value`.
function util.holds(list, value): boolean
	return list ~= nil and table.find(list, value) ~= nil
end

--- One table with the keys of both; the second's win.
function util.with(base, more)
	local out = {}
	for key, value in base or {} do
		out[key] = value
	end
	for key, value in more or {} do
		out[key] = value
	end
	return out
end

return util
