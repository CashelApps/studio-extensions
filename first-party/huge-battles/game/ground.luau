-- A patch of battlefield says what it is in its settings, and the battle
-- reads every one whose `battle_ground.on` is true. A script tells one that
-- it no longer counts, such as a wood that burnt down or a marsh that dried,
-- with `game.emit("battle_ground_off", wood)`, and that it does again with
-- "battle_ground_on".
function on_event(self, name)
	if name == "battle_ground_off" then
		game.set(self, "battle_ground.on", false)
	elseif name == "battle_ground_on" then
		game.set(self, "battle_ground.on", true)
	end
end
