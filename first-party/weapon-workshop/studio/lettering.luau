-- The letters of the workshop's screens. A game that holds no font draws no
-- words at all, so the workshop gives such a game one: the free family its
-- look is set in, or plain pixel letters of its own when there is no internet
-- to fetch one with. A game that has fonts keeps to its own unless somebody
-- asks for the look's.

local bench_screen = require("./bench_screen")
local game = require("./game")

local lettering = {}

--- The option that sets the workshop's screens in the game's own letters.
lettering.GAME = bench_screen.GAME_FONT

--- The family the workshop draws itself.
lettering.OWN = "Workshop Pixels"

-- Each character and then its rows from the top, one digit of base 32 for
-- the five dots of a row: seven rows stand on the line and two hang below.
local LETTERS = [==[
	Aehhvhhh Buhhuhhu Cehggghe Duhhhhhu Evgguggv Fvgguggg Gehgnhhf Hhhhvhhh Ie44444e J72222ic Khikokih
	Lggggggv Mhrllhhh Nhppljjh Oehhhhhe Puhhuggg Qehhhlid Ruhhukih Sfgge11u Tv444444 Uhhhhhhe Vhhhhha4
	Whhhllrh Xhha4ahh Yhha4444 Zv1248gv a00e1fhf bgguhhhu c00egghe d11fhhhf e00ehvge f68u8888 g00fhhhf1e
	hgguhhhh i40c444e j2062222ic kggikoki lc44444e m00qllhh n00uhhhh o00ehhhe p00uhhhugg q00fhhhf11
	r00mpggg s00fge1u t88u8896 u00hhhhf v00hhha4 w00hhlla x00ha4ah y00hhhhf1e z00v248v 0ehjlphe 14c4444e
	2eh1248v 3eh161he 426aiv22 5vgu11he 6egguhhe 7v124444 8ehhehhe 9ehhf11e .0000044 ,00000448 :0440440
	;0440448 !4444404 ?eh12404 '440 "aa0 -000v0 +044v440 =00v0v0 /11248gg (2488842 )8422248 %pp248jj
	&cik8lid *04lel40 #aavavaa _0000000v <248g842 >8421248 °ciic0 ×00ha4ah ’448 –000v0 …000000l
]==]

local DIGITS = "0123456789abcdefghijklmnopqrstuv"

-- One row of dots as the font's description writes it, moved `left` dots.
local function dots(row: number, left: number): string
	local out = {}
	for at = 0, 4 do
		local bit = 4 - at - left
		out[at + 1] = if bit >= 0 and bit32.btest(row, bit32.lshift(1, bit)) then "#" else "."
	end
	return table.concat(out)
end

--- The workshop's own letters as `add_game_font` takes a drawn font.
function lettering.drawn(): string
	local lines = { `font "{lettering.OWN}"`, "grid 5 9", "baseline 7", "advance 6", "line-gap 1", "glyph space width 4", "....." }
	for word in string.gmatch(LETTERS, "%S+") do
		local ends = utf8.offset(word, 2) :: number
		local rows, all = {}, 0
		for digit in string.gmatch(string.sub(word, ends), ".") do
			local row = (string.find(DIGITS, digit, 1, true) :: number) - 1
			table.insert(rows, row)
			all = bit32.bor(all, row)
		end
		-- Each is as wide as it is drawn, so an i takes less room than an m.
		local left = bit32.countlz(all) - 27
		local wide = 5 - left - bit32.countrz(all)
		table.insert(lines, string.format("glyph U+%04X width %d", utf8.codepoint(word), wide + 1))
		for _, row in rows do
			table.insert(lines, dots(row, left))
		end
	end
	return table.concat(lines, "\n") .. "\n"
end

-- A family's or a font file's name with only what tells families apart:
-- `Fredoka[wdth,wght].ttf` and `BarlowCondensed-Bold.ttf` are `fredoka` and
-- `barlowcondensed`.
local function plain(name: string): string
	name = string.gsub(string.lower(name), "%.[to]tf$", "")
	name = string.gsub(string.gsub(name, "%[.*$", ""), "%-[%a%d]+$", "")
	return (string.gsub(name, "[^%w]", ""))
end

--- The names of the fonts the game holds.
function lettering.held(): { string }
	local out = {}
	local assets = game.main().assets
	if type(assets) == "table" then
		for _, asset in assets do
			if type(asset) == "table" and asset.kind == "font" then
				table.insert(out, tostring(asset.name))
			end
		end
	end
	table.sort(out)
	return out
end

--- A family's name a screen can be set in, from what a person typed.
function lettering.named(words: string): string
	if #words > 60 or string.find(words, "[^%w %-_]") then
		error("Give the font by its family's name, such as Fredoka: letters, numbers, spaces and dashes.", 0)
	end
	return words
end

--- Adds the edits that put what the screens' words need in the game to
--- `edits`, for screens made with `options`, and changes `options.font` when
--- it has to. Gives what to say of it, or nil.
function lettering.ready(options, edits): string?
	local held = lettering.held()
	if options.font == lettering.GAME then
		if #held > 0 then
			return nil
		end
		options.font = nil
	end
	local family = options.font or bench_screen.LOOKS[options.look or "field"].family
	for _, name in held do
		if plain(name) == plain(family) then
			return nil
		end
	end
	local ok, got = pcall(studio.add_game_font, { family = family })
	if ok and got.made then
		for _, edit in got.add or {} do
			table.insert(edits, edit)
		end
		return `Its words are in {got.family or family}, a free font that is in the game now`
	end
	local why = string.gsub(tostring(if ok then got.problem else got), "%.?%s*$", "")
	if #held > 0 then
		return `The font {family} couldn't be fetched ({why}), so its words are in one the game has. Press its look on the Players' screen page to try again`
	end
	local drew, own = pcall(studio.add_game_font, { description = lettering.drawn() })
	if drew and own.made then
		for _, edit in own.add or {} do
			table.insert(edits, edit)
		end
		return `The font {family} couldn't be fetched ({why}), so its words are in plain pixel letters for now. Press its look on the Players' screen page to try again`
	end
	return `The game has no font, so the workshop's screen shows no words: {why}. Add one on the Screens tab`
end

return lettering
