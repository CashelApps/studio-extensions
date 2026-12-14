-- Quest talk (Dialogue and Quest Kit): a conversation's <<quest_start>>
-- command reaches this character's scripts as the event `quest_start`,
-- from the talking player. While the quest it holds is waiting (status 0),
-- that player takes it, as the missions guide's payphone does.
function on_event(self, name, source, note)
	if name == "quest_start" and source and game.get(self, "mission.status") == 0 then
		game.set(self, "mission.crew_1", source + 1)
	end
end
