-- The saved designs on the Dockyard's Boats page.

local saved = require("./saved")

function run(_input)
	local rows, told = {}, {}
	for _, one in saved.all() do
		local row = saved.row(one)
		table.insert(rows, row)
		table.insert(told, `{row.name} ({row.words})`)
	end
	return {
		designs = rows, any = #rows > 0, none = #rows == 0,
		says = if #rows == 0 then "No design is saved yet." else `Saved designs: {table.concat(told, "; ")}.`,
	}
end
