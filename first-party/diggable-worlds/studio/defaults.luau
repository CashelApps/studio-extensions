-- What the kit's parts go by until a game says otherwise. A test holds
-- them to the parts' own settings.
return {
	ground = "Grass: hard 0.4, gives Dirt, worth 0.1; Ground: hard 0.6, gives Dirt, worth 0.1, called Earth; Mud: hard 0.5, gives Dirt, worth 0.1; Sand: hard 0.4, gives Sand, worth 0.2; Snow: hard 0.3, gives Snow; Sandstone: hard 1.2, gives Stone, worth 0.5; Limestone: hard 1.4, gives Stone, worth 0.5; Rock: hard 2, gives Stone, worth 0.5; Slate: hard 2.5, gives Stone, worth 0.5; Basalt: hard 2, gives Coal 4, worth 3, called Coal, colour #3a3a40, ore; Brick: hard 3, tier 1, gives Iron 4, worth 8, called Iron ore, colour #b5653a, ore; CrackedLava: hard 4, tier 2, gives Gold 3, worth 45, called Gold ore, colour #f2b632, ore; Glacier: hard 5, tier 3, gives Crystal 2, worth 120, called Crystal, colour #7fd8ff, ore; Concrete: hard never; all: hard 2, gives Stone, worth 0.5",
	tools = "Shovel: power 1, bite 0.9, reach 3.5; Pick: power 2, bite 1, reach 3.5, tier 1, price 60; Drill: power 4, bite 1.2, reach 4, tier 2, price 600; Laser: power 8, bite 1.5, reach 8, tier 3, price 6000",
	bags = "Pouch: room 40; Satchel: room 100, price 50; Pack: room 250, price 400; Cart: room 800, price 3000",
	mine_layers = "Grass 1, Ground 6, Sandstone 14, Rock",
	mine_veins = "Basalt: share 0.05, size 2, from 2; Brick: share 0.03, size 2, from 10; CrackedLava: share 0.01/0.03, from 30, to 100; Glacier: share 0.015, from 60",
}
