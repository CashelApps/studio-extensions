-- Quest talk (Dialogue and Quest Kit): a conversation's <<quest_start>>
-- command reaches this character's scripts as the event `quest_start`,
-- from the talking player. With a quest's id after it, that quest's own
-- object gives it to them. On its own it hands out the quest this
-- character holds, as the kit's first quests do: while that quest is
-- waiting (status 0), the player takes it, as the missions guide's
-- payphone does.
function on_event(self, name, source, note)
	if name ~= "quest_start" or not source then
		return
	end
	if note and note ~= "" then
		local ok, holder = pcall(game.find, "quest_" .. note)
		if ok and holder then
			game.emit_with("quest_take", source, holder)
			return
		end
	end
	if game.has(self, "mission") and game.get(self, "mission.status") == 0 then
		game.set(self, "mission.crew_1", source + 1)
	end
end
