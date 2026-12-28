-- Ready-made worlds to dig. Each is only settings, the same ones a person
-- can write themselves, so any part of one can be changed afterwards.
--
-- `layers` and `veins` are what lies under the land, `ground` what each of
-- its grounds is to dig, `looks` how each is drawn, `hud` the look of the
-- game's screen that suits it, and `tools` and `bags` what a player digs
-- and carries with.

local TOOLS = "Shovel: power 1, bite 0.9, reach 3.5; Pick: power 2, bite 1, reach 3.5, tier 1, price 60; Drill: power 4, bite 1.2, reach 4, tier 2, price 600; Laser: power 8, bite 1.5, reach 8, tier 3, price 6000"
local BAGS = "Pouch: room 40; Satchel: room 100, price 50; Pack: room 250, price 400; Cart: room 800, price 3000"

local Presets = {}

Presets.LIST = {
	{
		id = "gold_rush",
		name = "Gold rush hills",
		icon = "coin",
		about = "Green hills over earth, sandstone and rock. Coal near the top, gold and crystal for those who go deep.",
		hud = "plain",
		surface = "Grass",
		layers = "all 0.4, Ground 2.5, Sandstone 8, Rock, wavy 0.8",
		veins = "Basalt: in Sandstone Rock, shape seams, share 0.05/0.02, size 3, from 3, to 45; Brick: in Sandstone Rock, share 0.02/0.045, size 2.5, from 7, to 70; CrackedLava: in Rock, shape threads, share 0.006/0.02, size 2, from 16, to 90; Glacier: in Rock, share 0.002/0.015, size 2, from 32, to 120",
		ground = "Grass LeafyGrass: hard 0.4, gives Dirt, worth 0.1; Ground: hard 0.6, gives Dirt, worth 0.1, called Earth; Mud: hard 0.6, gives Dirt, worth 0.1; Sand: hard 0.4, gives Sand, worth 0.2; Sandstone: hard 1.2, gives Stone, worth 0.4; Rock: hard 2, gives Stone, worth 0.4; Basalt: hard 2, gives Coal 4, worth 3, called Coal, ore, colour #3a3a44; Brick: hard 3, tier 1, gives Iron 4, worth 8, called Iron ore, ore, colour #b5653a; CrackedLava: hard 4, tier 2, gives Gold 3, worth 45, called Gold ore, ore, colour #f2b632; Glacier: hard 5, tier 3, gives Crystal 2, worth 160, called Crystal, ore, colour #5fd0f0; Concrete: hard never; all: hard 2, gives Stone, worth 0.4",
		looks = {
			Grass = "grass, colour #6f9e3f",
			Ground = "earth, colour #7a5436",
			Sandstone = "stone, colour #c98f55",
			Rock = "stone, colour #77736c",
			Basalt = "stone, colour #26262c, roughness 0.35",
			Brick = "stone, colour #b5653a, variation 0.8",
			CrackedLava = "stone, colour #f2b632, roughness 0.25",
			Glacier = "stone, colour #5fd0f0, roughness 0.12",
		},
	},
	{
		id = "deep_mine",
		name = "The deep mine",
		icon = "chart",
		about = "Two hundred metres down, layer after layer, each harder and richer. Made for games about going one step deeper.",
		hud = "industrial",
		surface = "Grass",
		layers = "all 0.4, Ground 4, Limestone 18, Rock 40, Slate, wavy 1.5",
		veins = "Basalt: in Limestone, shape seams, share 0.06, size 3, from 4, to 30; Brick: in Limestone Rock, share 0.03/0.05, size 3, from 12, to 70; CrackedLava: in Rock Slate, shape threads, share 0.01/0.03, size 2.5, from 30, to 130; Ice: in Slate, share 0.01/0.03, size 2, from 65, to 170; Glacier: in Slate, share 0.004/0.02, size 2, from 100, to 220",
		ground = "Grass LeafyGrass: hard 0.4, gives Dirt, worth 0.1; Ground: hard 0.6, gives Dirt, worth 0.1, called Earth; Mud: hard 0.6, gives Dirt, worth 0.1; Limestone: hard 1.4, gives Stone, worth 0.4; Rock: hard 2.4, tier 1, gives Stone, worth 0.6; Slate: hard 5, tier 2, gives Deep stone, worth 1.5; Basalt: hard 1.8, gives Coal 4, worth 3, called Coal, ore, colour #3a3a44; Brick: hard 3, tier 1, gives Iron 4, worth 10, called Iron ore, ore, colour #b5653a; CrackedLava: hard 5, tier 2, gives Gold 3, worth 60, called Gold ore, ore, colour #f2b632; Ice: hard 7, tier 3, gives Diamond 2, worth 260, called Diamond, ore, colour #a9dcf0; Glacier: hard 9, tier 4, gives Starstone, worth 1500, called Starstone, ore, colour #a66bff; Concrete: hard never; all: hard 2.4, gives Stone, worth 0.6",
		tools = "Shovel: power 1, bite 0.9, reach 3.5; Pick: power 2, bite 1, reach 3.5, tier 1, price 60; Drill: power 4, bite 1.2, reach 4, tier 2, price 700; Laser: power 9, bite 1.5, reach 8, tier 3, price 7000; Core driller: power 20, bite 2, reach 10, tier 4, price 60000",
		bags = "Pouch: room 40; Satchel: room 100, price 60; Pack: room 300, price 600; Cart: room 1000, price 5000; Rail truck: room 4000, price 40000",
		looks = {
			Grass = "grass, colour #6f9e3f",
			Ground = "earth, colour #7a5436",
			Limestone = "stone, colour #d8cbb0",
			Rock = "stone, colour #77736c",
			Slate = "stone, colour #4b5968",
			Basalt = "stone, colour #26262c, roughness 0.35",
			Brick = "stone, colour #b5653a, variation 0.8",
			CrackedLava = "stone, colour #f2b632, roughness 0.25",
			Ice = "stone, colour #a9dcf0, roughness 0.1",
			Glacier = "stone, colour #a66bff, roughness 0.12",
		},
	},
	{
		id = "ice_caverns",
		name = "Ice caverns",
		icon = "spark",
		about = "Deep snow over blue ice. Soft going at first, then slick tunnels with frost gems frozen into the walls.",
		hud = "plain",
		surface = "Snow",
		layers = "all 1.8, Ice 7, Slate 14, Rock, wavy 1.2",
		veins = "Salt: in Ice, share 0.03, size 2, from 3, to 12; Brick: in Slate Rock, share 0.03/0.05, size 2.5, from 9, to 60; Glacier: in Ice Slate Rock, share 0.006/0.02, size 2, from 6, to 70; CrackedLava: in Rock, shape threads, share 0.004/0.014, size 2, from 24, to 90",
		ground = "Snow: hard 0.25, gives Snow, worth 0.05; Grass LeafyGrass Ground: hard 0.6, gives Dirt, worth 0.1; Ice: hard 1, gives Ice, worth 0.3; Slate: hard 2.2, gives Stone, worth 0.5; Rock: hard 2.6, gives Stone, worth 0.5; Salt: hard 1.2, gives Moonstone 2, worth 7, called Moonstone, ore, colour #ffffff; Brick: hard 3, tier 1, gives Copper 4, worth 7, called Copper ore, ore, colour #b5653a; Glacier: hard 3.4, tier 1, gives Frost gem 2, worth 60, called Frost gem, ore, colour #5fd0f0; CrackedLava: hard 5, tier 2, gives Ember 2, worth 190, called Frozen ember, ore, colour #f2622a; Concrete: hard never; all: hard 2.2, gives Stone, worth 0.5",
		looks = {
			Snow = "snow",
			Ice = "stone, colour #a9dcf0, roughness 0.12, bumps 0.4",
			Slate = "stone, colour #4b5968",
			Rock = "stone, colour #77736c",
			Salt = "stone, colour #f2f6fb, roughness 0.2",
			Brick = "stone, colour #b5653a, variation 0.8",
			Glacier = "stone, colour #5fd0f0, roughness 0.08",
			CrackedLava = "stone, colour #f2622a, roughness 0.3",
		},
		swatch = { Snow = "#f2f6fb" },
	},
	{
		id = "desert_tombs",
		name = "Desert tombs",
		icon = "map",
		about = "Metres of loose sand over old sandstone. Pottery and bronze near the top, turquoise and gold where the tombs lie.",
		hud = "storybook",
		surface = "Sand",
		layers = "all 3, Sandstone 12, Limestone, wavy 0.6",
		veins = "Brick: in Sand Sandstone, share 0.025, size 2, from 1.5, to 14; WoodPlanks: in Sandstone, shape seams, share 0.02, size 2, from 4, to 18; Glacier: in Sandstone Limestone, share 0.01/0.03, size 2, from 9, to 60; CrackedLava: in Limestone, share 0.006/0.02, size 2.4, from 18, to 80",
		ground = "Sand: hard 0.3, gives Sand, worth 0.1; Grass LeafyGrass Ground: hard 0.5, gives Dirt, worth 0.1; Sandstone: hard 1.3, gives Stone, worth 0.4; Limestone: hard 2, gives Stone, worth 0.4; Brick: hard 1.6, gives Pottery 2, worth 7, called Old pottery, ore, colour #b5653a; WoodPlanks: hard 1.6, gives Timber 3, worth 4, called Coffin timber, ore, colour #7a5436; Glacier: hard 3, tier 1, gives Turquoise 3, worth 34, called Turquoise, ore, colour #5fd0f0; CrackedLava: hard 4, tier 2, gives Tomb gold 3, worth 110, called Tomb gold, ore, colour #f2b632; Concrete: hard never; all: hard 2, gives Stone, worth 0.4",
		tools = "Trowel: power 1, bite 0.9, reach 3; Spade: power 2, bite 1, reach 3.5, tier 1, price 70; Pickaxe: power 4, bite 1.1, reach 3.5, tier 2, price 600; Steam drill: power 9, bite 1.5, reach 5, tier 3, price 5000",
		looks = {
			Sand = "sand, colour #e6c98a",
			Sandstone = "stone, colour #c98f55",
			Limestone = "stone, colour #d8cbb0",
			Brick = "stone, colour #b5653a, variation 0.6",
			WoodPlanks = "planks, colour #7a5436",
			Glacier = "stone, colour #5fd0f0, roughness 0.2",
			CrackedLava = "stone, colour #f2b632, roughness 0.2",
		},
	},
	{
		id = "candy_planet",
		name = "Candy planet",
		icon = "star",
		about = "Pink icing, mint sponge, chocolate and wafer, with jelly and honeycomb to dig out. Best in a cartoon game.",
		hud = "cartoon",
		surface = "Snow",
		layers = "all 0.8, LeafyGrass 2.5, Ground 6, Sandstone 10, Mud, wavy 1.4",
		veins = "Brick: in LeafyGrass Ground, share 0.05, size 2.6, from 1, to 20; CrackedLava: in Ground Sandstone, shape seams, share 0.03/0.04, size 2.5, from 5, to 40; Ice: in Sandstone Mud, share 0.015/0.03, size 2.2, from 12, to 60; Glacier: in Mud, share 0.006/0.02, size 2.4, from 22, to 80",
		ground = "Snow: hard 0.3, gives Icing, worth 0.2, called Icing; LeafyGrass Grass: hard 0.5, gives Sponge, worth 0.3, called Mint sponge; Ground: hard 0.9, gives Chocolate, worth 0.5, called Chocolate; Sandstone: hard 1.3, gives Wafer, worth 0.7, called Wafer; Mud: hard 2, gives Dark chocolate, worth 1, called Dark chocolate; Brick: hard 1, gives Jelly 3, worth 2, called Jelly, ore, colour #f04468; CrackedLava: hard 2, tier 1, gives Honeycomb 3, worth 9, called Honeycomb, ore, colour #f2b632; Ice: hard 3, tier 2, gives Mint drop 3, worth 38, called Mint drops, ore, colour #9be3c0; Glacier: hard 4, tier 2, gives Star sugar 2, worth 260, called Star sugar, ore, colour #a66bff; Concrete: hard never; all: hard 1.5, gives Wafer, worth 0.7",
		tools = "Spoon: power 1, bite 0.9, reach 3.5; Fork: power 2, bite 1.1, reach 3.5, tier 1, price 60; Whisk drill: power 4, bite 1.3, reach 4, tier 2, price 600; Bubble blaster: power 9, bite 1.7, reach 9, tier 3, price 5000",
		bags = "Paper bag: room 40; Lunch box: room 100, price 50; Picnic basket: room 250, price 400; Sweet cart: room 800, price 3000",
		looks = {
			Snow = "snow, cover_colour #ff9ec4, colour #ff9ec4",
			LeafyGrass = "earth, colour #9be3c0",
			Ground = "earth, colour #7a5436",
			Sandstone = "stone, colour #c98f55",
			Mud = "earth, colour #4a2c20",
			Brick = "stone, colour #f04468, roughness 0.1",
			CrackedLava = "stone, colour #f2b632, roughness 0.15",
			Ice = "stone, colour #a9dcf0, roughness 0.1",
			Glacier = "stone, colour #a66bff, roughness 0.1",
		},
		style = "toon",
	},
	{
		id = "volcano",
		name = "Volcano island",
		icon = "flame",
		about = "Black ash and basalt over hot rock. Quick to start, tough at the bottom, with glowing ember stone in long threads.",
		hud = "industrial",
		surface = "Asphalt",
		layers = "all 1, Asphalt 3, Basalt 14, Slate, wavy 1.6",
		veins = "Salt: in Asphalt Basalt, shape seams, share 0.04, size 2.4, from 2, to 18; Brick: in Basalt, share 0.03/0.05, size 2.6, from 5, to 40; CrackedLava: in Basalt Slate, shape threads, share 0.012/0.04, size 3, from 10, to 80; Glacier: in Slate, share 0.006/0.02, size 2, from 24, to 90",
		ground = "Asphalt: hard 0.5, gives Ash, worth 0.1, called Ash; Grass LeafyGrass Ground Sand: hard 0.5, gives Dirt, worth 0.1; Basalt: hard 1.8, gives Stone, worth 0.5; Slate: hard 2.8, gives Stone, worth 0.6, called Hot rock; Salt: hard 1.2, gives Sulphur 4, worth 3, called Sulphur, ore, colour #e6c98a; Brick: hard 3, tier 1, gives Iron 4, worth 8, called Iron ore, ore, colour #b5653a; CrackedLava: hard 4, tier 2, gives Ember stone 3, worth 40, called Ember stone, ore, colour #f2622a; Glacier: hard 5, tier 3, gives Fire opal 2, worth 170, called Fire opal, ore, colour #f04468; Concrete: hard never; all: hard 2, gives Stone, worth 0.5",
		looks = {
			Asphalt = "gravel, colour #4b4650",
			Basalt = "stone, colour #26262c",
			Slate = "stone, colour #5a3630",
			Salt = "stone, colour #e6c98a",
			Brick = "stone, colour #b5653a, variation 0.8",
			CrackedLava = "stone, colour #f2622a, roughness 0.3",
			Glacier = "stone, colour #f04468, roughness 0.1",
		},
	},
	{
		id = "moon_base",
		name = "Moon base",
		icon = "globe",
		about = "Grey dust over broken rock. Dig out buried ice for the base and star metal for the way home.",
		hud = "sci_fi",
		surface = "Salt",
		layers = "all 1.4, Salt 2, Rock 12, Slate, wavy 1",
		veins = "Ice: in Salt Rock, share 0.03/0.04, size 2.6, from 2, to 40; Brick: in Rock, share 0.03/0.05, size 2.6, from 6, to 50; CrackedLava: in Rock Slate, shape threads, share 0.006/0.02, size 2, from 14, to 80; Glacier: in Slate, share 0.004/0.02, size 2.4, from 26, to 110",
		ground = "Salt Sand: hard 0.35, gives Moon dust, worth 0.1, called Moon dust; Grass LeafyGrass Ground: hard 0.5, gives Dirt, worth 0.1; Rock: hard 1.8, gives Moon rock, worth 0.4, called Moon rock; Slate: hard 2.8, gives Moon rock, worth 0.4, called Deep rock; Ice: hard 1.4, gives Water ice 3, worth 3, called Buried ice, ore, colour #a9dcf0; Brick: hard 3, tier 1, gives Titanium 4, worth 9, called Titanium ore, ore, colour #b5653a; CrackedLava: hard 4, tier 2, gives Fuel glass 3, worth 48, called Fuel glass, ore, colour #f2b632; Glacier: hard 6, tier 3, gives Star metal 2, worth 180, called Star metal, ore, colour #a66bff; Concrete: hard never; all: hard 2, gives Moon rock, worth 0.4",
		tools = "Hand scoop: power 1, bite 0.9, reach 3.5; Core drill: power 2, bite 1, reach 4, tier 1, price 70; Rock cutter: power 4, bite 1.3, reach 6, tier 2, price 700; Plasma cutter: power 9, bite 1.6, reach 10, tier 3, price 6500",
		bags = "Sample pouch: room 40; Suit pack: room 100, price 60; Cargo pack: room 250, price 450; Rover bed: room 900, price 3500",
		looks = {
			Salt = "sand, colour #b9b8b4",
			Rock = "stone, colour #77736c",
			Slate = "stone, colour #4b5968",
			Ice = "stone, colour #a9dcf0, roughness 0.1",
			Brick = "stone, colour #b5653a, variation 0.8",
			CrackedLava = "stone, colour #f2b632, roughness 0.15",
			Glacier = "stone, colour #a66bff, roughness 0.12",
		},
	},
	{
		id = "crystal_deep",
		name = "Crystal deep",
		icon = "sparkles",
		about = "Moss and mud over dark purple stone, thick with amethyst, moonstone and sunstone. A place to wander and gather.",
		hud = "storybook",
		surface = "LeafyGrass",
		layers = "all 0.5, Mud 3, Slate 16, Basalt, wavy 2",
		veins = "Glacier: in Mud Slate Basalt, share 0.04/0.06, size 3, from 2, to 60; Ice: in Slate Basalt, share 0.02/0.04, size 2.4, from 6, to 70; CrackedLava: in Slate Basalt, shape threads, share 0.01/0.03, size 2.4, from 10, to 80; Brick: in Basalt, share 0.006/0.02, size 2.2, from 24, to 90",
		ground = "LeafyGrass Grass: hard 0.4, gives Moss, worth 0.1, called Moss; Mud Ground: hard 0.5, gives Mud, worth 0.1; Slate: hard 1.4, gives Night stone, worth 0.4, called Night stone; Basalt: hard 2.4, gives Night stone, worth 0.4, called Deep stone; Glacier: hard 1.6, gives Amethyst 3, worth 2, called Amethyst, ore, colour #a66bff; Ice: hard 2.4, tier 1, gives Moonstone 3, worth 11, called Moonstone, ore, colour #a9dcf0; CrackedLava: hard 3.4, tier 2, gives Sunstone 3, worth 38, called Sunstone, ore, colour #f2b632; Brick: hard 5, tier 3, gives Heartstone 2, worth 190, called Heartstone, ore, colour #f04468; Concrete: hard never; all: hard 2, gives Night stone, worth 0.4",
		looks = {
			LeafyGrass = "grass, colour #6f9e3f, length 1.4",
			Mud = "earth, colour #4a2c20",
			Slate = "stone, colour #3a2f58",
			Basalt = "stone, colour #26262c",
			Glacier = "stone, colour #a66bff, roughness 0.08",
			Ice = "stone, colour #a9dcf0, roughness 0.08",
			CrackedLava = "stone, colour #f2b632, roughness 0.12",
			Brick = "stone, colour #f04468, roughness 0.1",
		},
	},
	{
		id = "sandpit",
		name = "Free digging",
		icon = "play",
		about = "No ore, no shop and nothing too hard: quick, soft ground for building games, hide and seek, or tunnels in a battle.",
		hud = "cartoon",
		surface = "Grass",
		layers = "all 0.4, Ground 5, Sandstone 12, Rock, wavy 0.8",
		veins = "",
		ground = "Ground: hard 0.25, gives Dirt, called Earth; Concrete: hard never; all: hard 0.25, gives Dirt",
		tools = "Shovel: power 1, bite 1.3, reach 5",
		bags = "Bag: room 1000",
		looks = {
			Grass = "grass, colour #6f9e3f",
			Ground = "earth, colour #7a5436",
			Sandstone = "stone, colour #c98f55",
			Rock = "stone, colour #77736c",
		},
		free = true,
	},
}

for _, preset in Presets.LIST do
	preset.tools = preset.tools or TOOLS
	preset.bags = preset.bags or BAGS
	Presets[preset.id] = preset
end

-- The preset called `word`, by its id or its name, or nil.
function Presets.named(word)
	if type(word) ~= "string" then
		return nil
	end
	local wanted = string.gsub(string.lower(word), "[^a-z0-9]", "")
	for _, preset in Presets.LIST do
		if string.gsub(preset.id, "_", "") == wanted or string.gsub(string.lower(preset.name), "[^a-z0-9]", "") == wanted then
			return preset
		end
	end
	return nil
end

return Presets
