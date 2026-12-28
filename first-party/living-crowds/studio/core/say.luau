-- Numbers as people read them.

local say = {}

-- A whole number with its thousands apart.
function say.count(n)
	local words = string.format("%d", n)
	while true do
		local apart, times = string.gsub(words, "^(-?%d+)(%d%d%d)", "%1,%2")
		words = apart
		if times == 0 then
			return words
		end
	end
end

-- Some of a thing whose word takes an s: "1 car", "24 cars".
function say.some(n, thing)
	return say.count(n) .. " " .. thing .. (if n == 1 then "" else "s")
end

function say.people(n)
	return if n == 1 then "1 person" else say.count(n) .. " people"
end

return say
