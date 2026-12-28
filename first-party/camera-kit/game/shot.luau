-- Camera shot (cashel.camera-kit): one way of seeing the game. A shot moves
-- nothing itself: the camera director on the game's camera reads every
-- shot's settings and its `camera_shot` state each tick and shows the live
-- one with the highest priority.
--
-- A game switches a shot from any script by its state,
-- `game.set(shot, "camera_shot.on", false)`, or raises it over the others
-- for a while with `game.set(shot, "camera_shot.boost", 100)`. Or it sends
-- the shot an event, as a trigger, a button or a screen can:
-- `game.emit("camera_on", shot)`, `"camera_off"` or `"camera_toggle"`.

function on_event(self, name, source)
  if name == "camera_on" then
    game.set(self, "camera_shot.on", true)
  elseif name == "camera_off" then
    game.set(self, "camera_shot.on", false)
  elseif name == "camera_toggle" then
    game.set(self, "camera_shot.on", not game.get(self, "camera_shot.on"))
  end
end
