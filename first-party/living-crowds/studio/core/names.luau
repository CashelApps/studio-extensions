-- Names for a town's people, a list of given names and one of family names
-- for each kind of world. Everybody gets one of each, and a household
-- shares its family name.

local names = {}

names.LISTS = {
	{
		id = "everyday",
		label = "Today",
		given = { "Aisha", "Alex", "Amara", "Anna", "Ben", "Carlos", "Chen", "Clara", "Daniel", "Elena", "Emeka", "Emma", "Farah", "Finn", "Grace", "Hana", "Hugo", "Ines", "Isaac", "Jamal", "Jonas", "Kavya", "Kofi", "Laila", "Leo", "Lucia", "Maeve", "Marcus", "Maya", "Mei", "Milo", "Nadia", "Noah", "Omar", "Oscar", "Priya", "Rosa", "Ruby", "Sam", "Sofia", "Tariq", "Theo", "Tomas", "Wei", "Yara", "Yuki", "Zane", "Zoe" },
		family = { "Adeyemi", "Ahmed", "Andersson", "Baker", "Bauer", "Brennan", "Castro", "Chen", "Costa", "Cruz", "Diaz", "Dubois", "Evans", "Fischer", "Garcia", "Gupta", "Haddad", "Hansen", "Hughes", "Ito", "Jansen", "Kaur", "Kelly", "Khan", "Kim", "Kowalski", "Lee", "Lopez", "Marino", "Martin", "Mbeki", "Mensah", "Moreau", "Murphy", "Nguyen", "Novak", "Okafor", "Olsen", "Patel", "Petrov", "Reyes", "Rossi", "Santos", "Sato", "Silva", "Taylor", "Walsh", "Yilmaz" },
	},
	{
		id = "medieval",
		label = "Old town",
		given = { "Agnes", "Alard", "Aldith", "Alys", "Anselm", "Avice", "Bennet", "Bertram", "Cecily", "Clement", "Edith", "Edmund", "Eleanor", "Emmot", "Everard", "Geoffrey", "Gilbert", "Giles", "Godwin", "Gunnora", "Hamon", "Hawise", "Hugh", "Isolde", "Ivo", "Joan", "Jocelyn", "Lambert", "Mabel", "Marjory", "Matilda", "Milla", "Nicol", "Odo", "Osbert", "Oswin", "Perrin", "Philippa", "Ralf", "Rohese", "Sabina", "Simon", "Sybil", "Thomasin", "Tybalt", "Walter", "Wilmot", "Wymond" },
		family = { "Ashdown", "Atwell", "Barrow", "Brewer", "Carter", "Chandler", "Chapman", "Cooper", "Cotter", "Fairweather", "Fielding", "Fletcher", "Ford", "Fuller", "Greene", "Hayward", "Heath", "Hillman", "Hooper", "Kemp", "Lister", "Longstaff", "Marsh", "Mason", "Mercer", "Miller", "Palmer", "Potter", "Quill", "Reeve", "Sawyer", "Shepherd", "Skinner", "Slater", "Smith", "Tanner", "Thatcher", "Tiler", "Turner", "Tyler", "Underhill", "Wainwright", "Walker", "Weaver", "Webber", "Wells", "Woodward", "Wright" },
	},
	{
		id = "fantasy",
		label = "Far lands",
		given = { "Aeril", "Alenna", "Ardo", "Bram", "Brisa", "Caelis", "Corvan", "Dalia", "Doran", "Elowen", "Emrys", "Faelan", "Fenn", "Galen", "Garrick", "Hesper", "Ilsa", "Isen", "Jorun", "Kael", "Kestrel", "Lirien", "Lorcan", "Maelis", "Marek", "Miren", "Nerys", "Orla", "Orrin", "Perrin", "Quilla", "Rhosyn", "Rook", "Runa", "Sable", "Sorrel", "Tamsin", "Tavish", "Teska", "Thorne", "Ulric", "Vesna", "Wren", "Yarrow", "Ysolde", "Zarek", "Zephra", "Zora" },
		family = { "Amberfall", "Ashgrove", "Blackthorn", "Briarwood", "Brightwater", "Coldwell", "Copperhand", "Cragmoor", "Dawnridge", "Deepwell", "Duskwalker", "Elmshade", "Emberlane", "Fairwind", "Fallowmere", "Fernhollow", "Flintlock", "Frostvale", "Goldleaf", "Greenbottle", "Greymantle", "Hawksworth", "Hazelwood", "Highfield", "Honeywell", "Ironwood", "Kettleburn", "Larkspur", "Longstride", "Meadowlark", "Mistvale", "Moonbrook", "Mossfoot", "Nightingale", "Oakhand", "Pinewhistle", "Ravensong", "Redfern", "Riverstone", "Silverbrook", "Starling", "Stormcrest", "Summerfield", "Thistledown", "Underbough", "Wavecrest", "Whitlock", "Winterbourne" },
	},
	{
		id = "future",
		label = "The future",
		given = { "Ada", "Aris", "Axel", "Blaze", "Cade", "Cass", "Cira", "Cypher", "Dax", "Deshi", "Echo", "Eko", "Ember", "Flux", "Halo", "Indira", "Io", "Iris", "Jax", "Juno", "Kai", "Kenji", "Kira", "Lark", "Lux", "Lyra", "Mika", "Nova", "Nyx", "Onyx", "Orion", "Pax", "Pixel", "Quinn", "Raze", "Remy", "Rho", "Rune", "Sable", "Sol", "Tamsin", "Tycho", "Uma", "Vega", "Vex", "Wynn", "Zara", "Zenith" },
		family = { "Adeyo", "Arclight", "Asimi", "Bellwether", "Calder", "Castellan", "Chandra", "Corso", "Dekker", "Delacroix", "Drake", "Eklund", "Farrow", "Fujita", "Galloway", "Halden", "Holt", "Ibarra", "Ishikawa", "Jericho", "Kade", "Kessler", "Kovacs", "Laskari", "Locke", "Marlowe", "Mercer", "Moss", "Nakamura", "Nkemelu", "Oduya", "Okoro", "Orlov", "Park", "Quill", "Rao", "Reinholt", "Rourke", "Sagan", "Sandoval", "Sterling", "Takeda", "Tran", "Vance", "Varga", "Voss", "Wolfe", "Zhao" },
	},
}

-- The lists `id` names, or nil for people with none.
function names.of(id)
	for _, list in ipairs(names.LISTS) do
		if list.id == id then
			return list
		end
	end
	return nil
end

return names
