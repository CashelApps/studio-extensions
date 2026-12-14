-- The words tool: every word a tree can use, for the popup's table and
-- for the assistant, with the other names people know them by.
local Common = require("./common")
local Trees = Common.Trees

function run(input)
	local rows = Trees.word_rows()
	local others = {}
	for other, word in Trees.ALIASES do
		others[word] = others[word] or {}
		table.insert(others[word], other)
	end
	for _, row in rows do
		local names = others[row.word]
		if names then
			table.sort(names)
			row.also = table.concat(names, ", ")
		else
			row.also = ""
		end
	end
	Common.show({ word_rows = rows })
	local names = {}
	for _, row in rows do
		table.insert(names, row.word)
	end
	return {
		words = rows,
		says = `{#rows} words: {table.concat(names, ", ")}. A tree is one line: a word, what it takes, then the parts it holds in brackets, split by commas; or an outline, one word a line with its parts indented under it.`,
	}
end
