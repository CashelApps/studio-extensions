-- A character in the thick of a battle: its blows fell soldiers, the
-- regiments round it hurt it back, and its own army takes heart near it.
local Field = require(game.ReplicatedStorage["cashel-huge_battles-field"])

local max, min = math.max, math.min

function on_tick(self, dt)
	local battle = game.first_object("battle")
	if not battle or game.get(battle, "battle.phase") ~= Field.FIGHTING then
		return
	end
	local army = game.setting(self, "army")
	local wait = max(0, game.get(self, "battle_hero.wait") - dt)
	local x, y, z = game.position_xyz(self)
	if Field.flat(battle) then
		z = -y
	end

	local action = game.setting(self, "action")
	local swings = action == ""
	if not swings then
		local declared, held = pcall(game.held, self, action)
		swings = declared and held
	end
	if wait == 0 and swings then
		local fell = Field.strike(x, z, game.setting(self, "reach"), game.setting(self, "fells"), game.setting(self, "frightens"), army)
		if fell > 0 then
			game.set(self, "battle_hero.fells", game.get(self, "battle_hero.fells") + fell)
			game.emit_with("battle_hero_blow", { hero = self, count = fell })
		end
		-- With nobody in reach, one that strikes by itself looks again soon.
		wait = if fell > 0 or action ~= "" then game.setting(self, "every") else 0.2
	end
	game.set(self, "battle_hero.wait", wait)

	-- Ten times a second is enough for the crowd round it.
	local beat = max(1, math.floor(0.1 / dt + 0.5))
	if (game.tick() + self) % beat ~= 0 then
		return
	end
	local span = beat * dt
	local side = Field.side(army)
	local heart, reach = game.setting(self, "inspires"), game.setting(self, "inspire_reach")
	local pressed_by, friends = 0, {}
	for _, r in Field.all() do
		local far = Field.edge(r, x, z)
		if r.side ~= side then
			if far < 2 and r.mode ~= "fleeing" then
				pressed_by += 1
			end
		elseif far < reach and r.morale < r.k.morale then
			friends[#friends + 1] = r
		end
	end
	game.set(self, "battle_hero.pressed_by", pressed_by)
	if heart > 0 and #friends > 0 then
		local objects, morale, tired = {}, {}, {}
		for i, r in friends do
			objects[i], tired[i] = r.object, r.tired
			morale[i] = min(r.k.morale, r.morale + heart * span)
		end
		game.set_many(objects, "regiment.heart", morale, tired)
	end
	local hurt = game.setting(self, "hurt")
	if pressed_by > 0 and hurt > 0 and game.has(self, "health") then
		game.damage(self, hurt * span * min(2, pressed_by))
	end
end
