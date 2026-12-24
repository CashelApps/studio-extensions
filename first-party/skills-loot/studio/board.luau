-- The canvas a skill tree is drawn on in the window: a card for each skill
-- where the tree has it, and an arrow from each skill to what it opens.
local Forms = require("./forms")
local Rules = require("game/rules")
local Trees = require("./trees")
local Uses = require("./uses")
local Icons = require("./screens/icons")
local util = require("./util")

local Board = {}

--- The panel that keeps it.
Board.PART = "book"

-- How far apart two places of a tree are on the canvas.
local WIDE, TALL = 216, 236

--- The cards and arrows of a tree.
function Board.of(B, id: string)
	local cards, items = {}, {}
	for _, one in Trees.placed(B, id) do
		local skill = one.skill
		local more = {}
		if skill.ranks > 1 then
			table.insert(more, `{skill.ranks} ranks`)
		end
		if skill.needs_level > 0 then
			table.insert(more, `level {skill.needs_level}`)
		end
		if skill.needs_points > 0 then
			table.insert(more, `{skill.needs_points} points`)
		end
		local line = Rules.gives_lines(B, skill.gives, 1)[1] or "Gives nothing yet"
		local wrong = Uses.wrong(B, "skills", skill.id)
		table.insert(cards, {
			id = skill.id,
			title = string.sub(skill.name, 1, 80),
			line = string.sub(if #more > 0 then `{line} · {table.concat(more, " · ")}` else line, 1, 160),
			picture = Forms.picture(Icons.of_skill(B, skill)),
			position = { x = (one.x - 1) * WIDE, y = (one.y - 1) * TALL },
			mark = if wrong ~= "" then "warning" else nil,
			why = if wrong ~= "" then wrong else nil,
		})
		for _, need in skill.needs do
			table.insert(items, { id = `{need}-{skill.id}`, kind = "arrow", from = need, to = skill.id })
		end
	end
	return cards, items
end

--- The tree the panel has drawn, by its id, or nil. A panel keeps only what
--- its parts show, so the tree goes first in the request the canvas is given.
function Board.tree(panel): string?
	local request = panel.board_view and panel.board_view.request
	return if request then string.match(request, "^(%S+) ") else nil
end

--- Draws a tree into the panel's values: the one asked for, or the first.
--- `view` is where the canvas goes to, everything when it is left out.
function Board.draw(panel, B, id: string?, view)
	local tree = B.by.trees[id or ""] or B.trees[1]
	if not tree then
		panel.board_cards, panel.board_items, panel.board_view = nil, nil, nil
		return
	end
	local before = if panel.board_view then string.match(panel.board_view.request or "", "%d+$") else nil
	panel.board_cards, panel.board_items = Board.of(B, tree.id)
	panel.board_view = util.with(view or { fit = true }, { request = `{tree.id} {(tonumber(before) or 0) + 1}` })
end

--- Draws the tree the window has open again, for a tool that changed the
--- book from outside it.
function Board.again(B)
	local panel = studio.read_panel({ part = Board.PART }) or {}
	Board.draw(panel, B, Board.tree(panel))
	studio.write_panel({ part = Board.PART, state = panel })
end

--- Where each skill stands on the tree now that the person has moved some:
--- its column and row, from 1, none sharing a place with another.
function Board.places(panel, B)
	local moved = type(panel.board) == "table" and type(panel.board.places) == "table" and panel.board.places or {}
	local taken, out = {}, {}
	for _, card in (Board.of(B, Board.tree(panel) or "")) do
		local place = moved[card.id] or card.position
		local x = math.clamp(math.floor(place.x / WIDE + 0.5) + 1, 1, 24)
		local y = math.clamp(math.floor(place.y / TALL + 0.5) + 1, 1, 24)
		while taken[`{x} {y}`] do
			x += 1
		end
		taken[`{x} {y}`] = true
		table.insert(out, { id = card.id, at = { x, y } })
	end
	return out
end

--- Whether the person moved a skill to another place than the book has.
function Board.is_moved(panel, B): boolean
	local at = {}
	for _, one in Trees.placed(B, Board.tree(panel) or "") do
		at[one.skill.id] = one
	end
	for _, place in Board.places(panel, B) do
		if place.at[1] ~= at[place.id].x or place.at[2] ~= at[place.id].y then
			return true
		end
	end
	return false
end

return Board
