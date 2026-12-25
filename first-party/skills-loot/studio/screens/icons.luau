-- The drawings the screens use for things with no picture of their own: an
-- item's kind, an ability's, a skill's, a stat's. Each is the inside of an
-- <svg viewBox="0 0 64 64">, in four tones the style sheet colours: `m` the
-- thing's own colour, `d` its shade, `l` its light and `a` the accent;
-- `s` and `t` are strokes in its colour and its shade.
local util = require("../util")
local PIXELS = require("./pixels")

local Icons = {}

Icons.DRAWN = {
	---------------------------------------------------------------- weapons
	sword = [[<path class="m" d="M57 5 59 7 57 17 28 46 20 38 47 9z"/><path class="d" d="M59 7 57 17 28 46 24 42z"/><path class="a" d="M13 34 16 31 35 50 32 53 27 51 15 39z"/><path class="w" d="M20 40 26 46 14 58 8 52z"/><circle class="a" cx="10" cy="56" r="5"/>]],
	dagger = [[<path class="m" d="M52 10 54 12 48 26 34 40 26 32 38 18z"/><path class="d" d="M54 12 48 26 34 40 30 36z"/><path class="a" d="M20 31 23 28 38 43 35 46z"/><path class="w" d="M26 37 31 42 17 56 12 51z"/><circle class="a" cx="13" cy="54" r="4"/>]],
	axe = [[<path class="w" d="M42 10 47 14 17 58 11 54z"/><path class="m" d="M36 12C46 4 56 6 61 13 57 14 55 18 55 23 55 29 57 34 60 37 51 42 41 40 35 32L40 25z"/><path class="d" d="M61 13C57 14 55 18 55 23 55 29 57 34 60 37 56 39 52 40 48 39 52 30 53 18 52 7 56 8 59 10 61 13z"/><path class="m" d="M33 13 22 10 25 24 34 26z"/><path class="d" d="M22 10 25 24 34 26 34 23 28 21z"/>]],
	hammer = [[<path class="w" d="M31 25 37 30 15 59 8 53z"/><path class="m" d="M27 6 58 29 47 43 16 20z"/><path class="d" d="M58 29 47 43 16 20 19 16 46 36 55 25z"/><path class="a" d="M32 10 38 14 26 28 21 24z"/><path class="l" d="M27 6 32 10 22 23 16 20z"/>]],
	bow = [[<path class="t" stroke-width="2" d="M14 10 54 50"/><path class="s" stroke-width="6" stroke-linecap="round" d="M12 8C32 6 58 32 56 52"/><path class="u" stroke-width="2" d="M13 7C31 6 57 31 57 50"/><path class="w" d="M10 51 13 54 42 25 39 22z"/><path class="l" d="M36 18 52 12 46 28 43 25 39 21z"/><path class="a" d="M6 48 14 46 18 50 16 58 11 58 11 53 6 53z"/>]],
	staff = [[<path class="w" d="M36 22 42 28 13 60 7 55z"/><path class="t" stroke-width="5" stroke-linecap="round" d="M36 29C27 23 26 10 35 6M36 29C44 34 56 33 58 24"/><circle class="m" cx="45" cy="17" r="10"/><path class="d" d="M54 13A10 10 0 0 1 38 24 13 13 0 0 0 54 13z"/><circle class="l" cx="42" cy="13" r="3.5"/>]],
	gun = [[<path class="m" d="M6 18H54L58 22V32H34L31 38H24L20 56H8L13 33C8 32 6 29 6 25z"/><path class="d" d="M58 26V32H34L31 38H24L20 56H15L20 34 28 30 30 26z"/><path class="a" d="M10 22H36V26H10z"/><path class="l" d="M54 18 58 22V25H46V18z"/><path class="t" stroke-width="3" d="M34 33C35 40 30 41 25 40"/>]],
	shield = [[<path class="m" d="M32 5C41 11 50 13 57 12 58 36 50 51 32 60 14 51 6 36 7 12 14 13 23 11 32 5z"/><path class="d" d="M32 5C41 11 50 13 57 12 58 36 50 51 32 60z"/><path class="u" stroke-width="3" d="M32 13C39 17 45 19 50 19 50 36 44 46 32 53 20 46 14 36 14 19 19 19 25 17 32 13z"/><path class="a" d="M32 23 36 30 44 31 38 37 39.500 45 32 41 24.500 45 26 37 20 31 28 30z"/>]],
	------------------------------------------------------------------- worn
	head = [[<path class="m" d="M32 8C47 8 55 19 55 34V52L43 58 39 44H25L21 58 9 52V34C9 19 17 8 32 8z"/><path class="d" d="M32 8C47 8 55 19 55 34V52L43 58 39 44H32z"/><path class="h" d="M14 30H28V36H19zM50 30H36V36H45z"/><path class="a" d="M28 4H36L38 30 32 44 26 30z"/><path class="d" d="M32 4H36L38 30 32 44z"/>]],
	chest = [[<path class="m" d="M20 7 27 14H37L44 7 58 14 54 29 49 27V54C39 59 25 59 15 54V27L10 29 6 14z"/><path class="d" d="M37 14 44 7 58 14 54 29 49 27V54C44 57 38 58 32 58V18z"/><path class="a" d="M15 43H49V48H15z"/><path class="u" stroke-width="2.500" d="M20 22C24 31 29 33 32 33 35 33 40 31 44 22M32 33V43"/>]],
	hand = [[<path class="m" d="M18 6H44L46 26 56 30C60 33 58 38 54 38L47 37 45 56C44 59 41 60 38 59L20 57C17 57 15 55 15 52L14 34z"/><path class="d" d="M33 6H44L46 26 56 30C60 33 58 38 54 38L47 37 45 56C44 59 41 60 38 59L31 58C36 42 36 24 33 6z"/><path class="a" d="M17 13H45L46 21H16z"/><path class="t" stroke-width="2.500" d="M22 42V54M30 43V55M38 42V55"/>]],
	legs = [[<path class="m" d="M16 6H48L53 58H38L33 28H31L26 58H11z"/><path class="d" d="M34 6H48L53 58H38L33 28z"/><path class="a" d="M15 11H49V17H15z"/><path class="l" d="M16 34 27 34 26 41 15 41zM37 34 49 34 50 41 38 41z"/>]],
	feet = [[<path class="m" d="M20 6H40V32C44 38 58 39 59 50V54H18L16 48z"/><path class="d" d="M31 6H40V32C44 38 58 39 59 50V54H40C38 42 32 38 31 30z"/><path class="w" d="M16 53H60V59H16z"/><path class="a" d="M18 6H42V14H18z"/><path class="u" stroke-width="2.500" d="M31 25H40M32 32H41M36 38 45 36"/>]],
	ring = [[<path class="e a" fill-rule="evenodd" d="M32 22A19 19 0 1 1 31.900 22zM32 29A12 12 0 1 0 32.100 29z"/><path class="e d" fill-rule="evenodd" d="M46 28A19 19 0 0 1 20 56 24 24 0 0 0 40 49 12 12 0 0 0 42 34z"/><path class="m" d="M23 4H41L48 13 32 29 16 13z"/><path class="l" d="M23 4 28 13H16zM32 4 36 13H28z"/><path class="d" d="M36 13H48L32 29z"/>]],
	neck = [[<path class="k" stroke-width="4" d="M10 6C10 28 20 36 32 38 44 36 54 28 54 6"/><path class="m" d="M32 32 44 45 32 60 20 45z"/><path class="l" d="M32 32 36 45H20z"/><path class="d" d="M36 45H44L32 60z"/>]],
	------------------------------------------------------------- used up
	potion = [[<path class="g" d="M25 10H39V24C49 28 55 35 55 43 55 53 45 60 32 60 19 60 9 53 9 43 9 35 15 28 25 24z"/><path class="m" d="M12 38C22 34 29 43 38 39 44 37 48 36 52 37 56 49 46 57 32 57 18 57 9 49 12 38z"/><path class="d" d="M52 37C56 49 46 57 32 57 27 57 22 56 19 54 34 55 46 48 48 36z"/><path class="w" d="M23 3H41V11H23z"/><path class="l" d="M19 34C15 38 14 43 16 48L20 46C19 42 20 39 23 36z"/><circle class="l" cx="34" cy="47" r="2.500"/><circle class="l" cx="41" cy="44" r="1.800"/>]],
	food = [[<path class="m" d="M32 18C40 11 55 15 55 32 55 47 44 60 37 58 34 57 30 57 27 58 20 60 9 47 9 32 9 15 24 11 32 18z"/><path class="d" d="M46 14C53 17 55 24 55 32 55 47 44 60 37 58 34 57 32 57 30 57 45 50 50 32 46 14z"/><path class="w" d="M30 18C30 12 32 8 37 4L40 7C36 10 34 13 34 18z"/><path class="n" d="M36 11C42 4 50 5 53 7 50 13 43 15 36 11z"/><path class="l" d="M17 26C18 22 21 20 25 20L25 24C22 24 20 27 20 31z"/>]],
	scroll = [[<path class="p" d="M14 12H46V46H54C54 54 50 57 46 57H20C15 57 14 53 14 49z"/><path class="d" d="M22 46H54C54 54 50 57 46 57H20C23 55 23 50 22 46z"/><path class="p" d="M14 12C14 6 6 6 6 12V18H14z"/><path class="d" d="M14 12C14 6 6 6 6 12V18H14z"/><path class="t" stroke-width="3" d="M20 20H40M20 27H40M20 34H34"/><circle class="m" cx="39" cy="40" r="5"/>]],
	book = [[<path class="m" d="M10 10C10 6 13 4 17 4H54V50H17C13 50 10 53 10 56z"/><path class="d" d="M10 10C10 6 13 4 17 4H20V50H17C13 50 10 53 10 56z"/><path class="p" d="M17 50H54V60H17C8 60 8 50 17 50z"/><path class="a" d="M37 14 40 22 48 23 42 29 44 37 37 33 30 37 32 29 26 23 34 22z"/>]],
	------------------------------------------------------------- treasure
	coin = [[<ellipse class="m" cx="25" cy="50" rx="19" ry="9"/><path class="d" d="M6 45V50C6 55 14 59 25 59 36 59 44 55 44 50V45C44 50 36 54 25 54 14 54 6 50 6 45z"/><ellipse class="m" cx="27" cy="41" rx="19" ry="9"/><path class="d" d="M8 37V42C8 47 16 51 27 51 38 51 46 47 46 42V37C46 42 38 46 27 46 16 46 8 42 8 37z"/><circle class="m" cx="41" cy="22" r="17"/><path class="d" d="M52 9A17 17 0 0 1 30 35 20 20 0 0 0 52 9z"/><circle class="u" stroke-width="2.500" cx="41" cy="22" r="11"/><path class="l" d="M41 14 44 22 41 30 38 22z"/>]],
	gem = [[<path class="m" d="M17 8H47L60 24 32 58 4 24z"/><path class="l" d="M17 8 22 24H4zM32 8 42 24H22z"/><path class="d" d="M47 8 60 24H42zM42 24H60L32 58z"/><path class="f" d="M22 24H42L32 58z"/>]],
	key = [[<path class="e m" fill-rule="evenodd" d="M20 6A14 14 0 1 1 19.900 6zM20 14A6 6 0 1 0 20.100 14z"/><path class="m" d="M26 28 32 23 58 50 58 58 50 58 50 52 44 52 44 46 38 46z"/><path class="d" d="M58 50V58H50V52H44V46H38L35 42 41 42 53 54z"/>]],
	material = [[<path class="m" d="M20 24H44L56 48H8z"/><path class="d" d="M44 24 56 48H40L36 24z"/><path class="l" d="M20 24H36L38 29H18z"/><path class="m" d="M10 48H54L58 56H6z"/><path class="d" d="M6 56H58L55 50H9z"/>]],
	box = [[<path class="w" d="M8 26C8 14 14 9 22 9H42C50 9 56 14 56 26V54H8z"/><path class="d" d="M8 30H56V54H8z"/><path class="a" d="M8 28H56V33H8zM12 11 18 9V54H12zM46 9 52 11V54H46z"/><path class="a" d="M26 25H38V38L32 42 26 38z"/><path class="h" d="M30.500 30H33.500V36H30.500z"/>]],
	bag = [[<path class="w" d="M22 18C8 28 5 40 8 49 10 57 18 59 32 59 46 59 54 57 56 49 59 40 56 28 42 18z"/><path class="d" d="M42 18C56 28 59 40 56 49 54 57 46 59 32 59 48 50 48 32 38 18z"/><path class="w" d="M18 5C24 9 28 5 32 5 36 5 40 9 46 5L41 17H23z"/><path class="a" d="M20 16H44V21H20z"/><path class="m" d="M32 29 36 37 44 38 38 44 40 52 32 48 24 52 26 44 20 38 28 37z"/>]],
	------------------------------------------------------------ abilities
	arrow = [[<path class="w" d="M12 48 16 52 48 20 44 16z"/><path class="m" d="M36 8 58 6 56 28 48 24 40 16z"/><path class="d" d="M58 6 56 28 48 24 44 20z"/><path class="m" d="M4 46 14 42 22 50 18 60 13 58 12 52 6 51z"/>]],
	orb = [[<circle class="m" cx="38" cy="26" r="17"/><path class="d" d="M54 20A17 17 0 0 1 25 37 22 22 0 0 0 54 20z"/><circle class="l" cx="33" cy="20" r="5"/><path class="s" stroke-width="5" stroke-linecap="round" d="M23 44 9 58M16 34 6 44M33 50 24 59"/>]],
	flame = [[<path class="m" d="M34 3C37 15 53 22 53 41 53 53 44 61 32 61 20 61 11 53 11 42 11 33 16 28 19 21 22 24 23 28 23 31 30 25 34 14 34 3z"/><path class="d" d="M34 3C37 15 53 22 53 41 53 53 44 61 32 61 46 50 44 30 34 3z"/><path class="l" d="M33 31C35 38 42 41 42 49 42 55 38 59 32 59 26 59 22 55 22 50 22 44 27 43 28 37 30 38 31 40 31 42 33 39 34 35 33 31z"/>]],
	frost = [[<path class="s" stroke-width="5" stroke-linecap="round" d="M32 5V59M8.600 18.500 55.400 45.500M8.600 45.500 55.400 18.500"/><path class="s" stroke-width="4" stroke-linecap="round" d="M24 9 32 16 40 9M24 55 32 48 40 55M9 28 19 25 17 14M55 36 45 39 47 50M9 36 19 39 17 50M55 28 45 25 47 14"/><path class="l" d="M32 24 39 28V36L32 40 25 36V28z"/>]],
	bolt = [[<path class="m" d="M38 3 12 36H28L22 61 53 25H36z"/><path class="d" d="M53 25 22 61 28 36H22L42 25z"/><path class="l" d="M38 3 12 36H18L36 14z"/>]],
	drop = [[<path class="m" d="M32 4C40 18 52 28 52 41 52 53 43 60 32 60 21 60 12 53 12 41 12 28 24 18 32 4z"/><path class="d" d="M32 4C40 18 52 28 52 41 52 53 43 60 32 60 28 60 25 59 22 58 40 56 46 34 32 4z"/><path class="l" d="M20 38C19 44 21 49 25 52L28 49C25 46 24 43 24 38z"/>]],
	leaf = [[<path class="m" d="M58 6C60 36 46 54 22 52 20 52 18 51 16 50L9 60 5 56 13 46C4 24 26 8 58 6z"/><path class="d" d="M58 6C60 36 46 54 22 52 20 52 18 51 16 50z"/><path class="u" stroke-width="2.500" d="M16 48 50 14M27 38V24M27 38H42M37 28V18M37 28H49"/>]],
	slash = [[<path class="m" d="M8 52C32 52 50 36 56 8 62 40 40 62 8 52z"/><path class="l" d="M8 52C32 52 50 36 56 8 55 38 38 56 8 52z"/><path class="s" stroke-width="3" stroke-linecap="round" d="M8 38C22 36 34 26 40 10M10 25C17 22 22 17 25 9"/>]],
	nova = [[<circle class="s" stroke-width="4" cx="32" cy="32" r="22"/><circle class="m" cx="32" cy="32" r="9"/><circle class="l" cx="30" cy="30" r="4"/><path class="m" d="M32 1 36 14H28zM32 63 28 50H36zM1 32 14 28V36zM63 32 50 36V28zM10 10 22 17 17 22zM54 54 42 47 47 42zM54 10 47 22 42 17zM10 54 17 42 22 47z"/>]],
	meteor = [[<path class="a" d="M62 2 47 34C44 45 32 50 22 44 12 38 14 24 24 20z"/><path class="l" d="M62 2 46 30 38 20z"/><circle class="m" cx="28" cy="36" r="14"/><path class="d" d="M41 32A14 14 0 0 1 17 45 18 18 0 0 0 41 32z"/><circle class="d" cx="24" cy="32" r="3.500"/><circle class="d" cx="32" cy="41" r="2.500"/><path class="s" stroke-width="4" stroke-linecap="round" d="M8 59H52M4 51 9 54"/>]],
	chain = [[<path class="s" stroke-width="4.500" stroke-linejoin="bevel" d="M11 13 25 23 21 32 39 30 36 42 52 51"/><circle class="m" cx="11" cy="13" r="8"/><circle class="m" cx="30" cy="31" r="7"/><circle class="m" cx="53" cy="51" r="8"/><circle class="l" cx="9" cy="11" r="3"/><circle class="l" cx="28.500" cy="29" r="2.700"/><circle class="l" cx="51" cy="49" r="3"/>]],
	heal = [[<path class="m" d="M23 6H41V23H58V41H41V58H23V41H6V23H23z"/><path class="d" d="M41 23H58V41H41V58H32C36 48 40 36 41 23z"/><path class="l" d="M23 6H29V29H6V23H23z"/>]],
	roar = [[<path class="m" d="M6 24H18L38 8V56L18 40H6z"/><path class="d" d="M6 33H38V56L18 40H6z"/><path class="s" stroke-width="5" stroke-linecap="round" d="M46 22C50 28 50 36 46 42M53 13C62 25 62 39 53 51"/>]],
	dash = [[<path class="m" d="M28 10 58 32 28 54 34 37H22V27H34z"/><path class="d" d="M58 32 28 54 34 37H22V32z"/><path class="s" stroke-width="5" stroke-linecap="round" d="M5 18H20M3 32H14M5 46H20"/>]],
	skull = [[<path class="m" d="M32 5C48 5 57 15 57 29 57 37 53 42 47 45V54L41 59H23L17 54V45C11 42 7 37 7 29 7 15 16 5 32 5z"/><path class="d" d="M32 5C48 5 57 15 57 29 57 37 53 42 47 45V54L41 59H36C48 46 50 20 32 5z"/><circle class="h" cx="22" cy="29" r="7"/><circle class="h" cx="42" cy="29" r="7"/><path class="h" d="M32 36 36 44H28zM25 49H27.500V59H25zM31 49H33.500V59H31zM37 49H39.500V59H37z"/>]],
	sun = [[<circle class="m" cx="32" cy="32" r="13"/><circle class="l" cx="28" cy="28" r="5"/><path class="s" stroke-width="5" stroke-linecap="round" d="M32 4V11M32 53V60M4 32H11M53 32H60M12 12 17 17M47 47 52 52M52 12 47 17M17 47 12 52"/>]],
	moon = [[<path class="m" d="M40 5C22 9 14 22 17 37 20 52 35 61 52 55 20 82-14 36 16 11 23 5 32 3 40 5z" transform="translate(3 0)"/><path class="a" d="M46 12 48.500 19 56 20 50.500 25 52 32 46 28 40 32 41.500 25 36 20 43.500 19z"/>]],
	star = [[<path class="m" d="M32 3 40 22 60 24 45 38 49 59 32 48 15 59 19 38 4 24 24 22z"/><path class="d" d="M32 3 40 22 60 24 45 38 49 59 32 48z"/><path class="l" d="M32 14 36 26 32 38 28 26z"/>]],
	--------------------------------------------------- stats and the rest
	heart = [[<path class="m" d="M32 58C12 44 4 34 4 22 4 6 25 2 32 17 39 2 60 6 60 22 60 34 52 44 32 58z"/><path class="d" d="M48 9C56 10 60 16 60 22 60 34 52 44 32 58 30 56 28 55 26 54 46 42 54 26 48 9z"/><path class="l" d="M10 22C10 16 14 12 19 12L19 17C16 17 14 19 14 23z"/>]],
	fist = [[<path class="m" d="M12 24C12 18 20 18 20 23 20 15 29 15 29 21 29 14 38 14 38 21 39 15 47 16 47 23L54 28C57 31 56 35 52 38L48 42V58H20V44C14 40 12 34 12 30z"/><path class="d" d="M38 21C39 15 47 16 47 23L54 28C57 31 56 35 52 38L48 42V58H36C40 46 40 34 38 21z"/><path class="t" stroke-width="2.500" d="M20 23V33M29 21V33M38 21V32M20 36C28 38 36 38 42 32"/><path class="a" d="M18 50H50V56H18z"/>]],
	eye = [[<path class="m" d="M2 32C12 16 22 11 32 11 42 11 52 16 62 32 52 48 42 53 32 53 22 53 12 48 2 32z"/><path class="d" d="M2 32C12 48 22 53 32 53 42 53 52 48 62 32 50 41 42 44 32 44 22 44 14 41 2 32z"/><circle class="h" cx="32" cy="31" r="12"/><circle class="a" cx="32" cy="31" r="7"/><circle class="l" cx="28" cy="27" r="3.500"/>]],
	feather = [[<path class="m" d="M58 5C60 24 52 42 30 48L19 47 17 36C22 16 38 5 58 5z"/><path class="d" d="M58 5C60 24 52 42 30 48L19 47z"/><path class="s" stroke-width="4" stroke-linecap="round" d="M7 59 19 45"/><path class="t" stroke-width="2.500" d="M18 47 46 17M27 38V28M27 38H38M35 29V20M35 29H45"/>]],
	hourglass = [[<path class="w" d="M10 4H54V12H10zM10 52H54V60H10z"/><path class="g" d="M15 12H49C49 24 40 28 36 32 40 36 49 40 49 52H15C15 40 24 36 28 32 24 28 15 24 15 12z"/><path class="m" d="M20 19H44C42 25 36 27 32 31 28 27 22 25 20 19zM31 32H33V42C41 44 45 47 46 52H18C19 47 23 44 31 42z"/><path class="d" d="M33 42C41 44 45 47 46 52H32z"/>]],
	clover = [[<path class="m" d="M31 30C20 32 10 27 11 18 12 11 20 10 24 14 21 7 28 3 34 6 41 10 38 22 33 29 41 21 53 20 56 28 58 35 52 39 47 37 51 42 47 49 41 48 34 47 32 38 32 31 29 41 22 48 15 45 9 42 10 35 15 33 8 32 8 26 12 24z"/><path class="s" stroke-width="4" stroke-linecap="round" d="M32 32C32 44 34 52 42 60"/><path class="l" d="M24 14 30 26 21 21zM47 37 36 32 46 31z"/>]],
	crown = [[<path class="m" d="M5 16 19 30 32 8 45 30 59 16 53 50H11z"/><path class="d" d="M32 8 45 30 59 16 53 50H32z"/><path class="m" d="M11 52H53V59H11z"/><circle class="l" cx="32" cy="40" r="4.500"/><circle class="l" cx="19" cy="41" r="3"/><circle class="l" cx="45" cy="41" r="3"/>]],
	hero = [[<circle class="m" cx="32" cy="19" r="13"/><path class="d" d="M39 8A13 13 0 0 1 27 31 17 17 0 0 0 39 8z"/><path class="m" d="M7 60C7 44 18 36 32 36 46 36 57 44 57 60z"/><path class="d" d="M42 38C51 41 57 48 57 60H36C42 54 44 46 42 38z"/>]],
	up = [[<path class="m" d="M32 8 56 34H42V56H22V34H8z"/>]],
	lock = [[<path class="s" stroke-width="6" d="M20 30V20C20 5 44 5 44 20V30"/><path class="m" d="M12 28H52V58H12z"/><path class="h" d="M29 38H35V49H29z"/>]],
	check = [[<path class="s" stroke-width="9" stroke-linecap="round" stroke-linejoin="round" d="M12 34 26 48 53 17"/>]],
}

--- Every drawing's name, in order.
Icons.NAMES = util.keys(Icons.DRAWN)

-- The drawings a set of screens is made with, and the size they are on.
local from, box = Icons.DRAWN, "0 0 64 64"

--- Makes the screens written from now on with the drawings as pixel art, for
--- a look made of pixels, or with the smooth ones.
function Icons.use(pixels: boolean?)
	if pixels then
		from, box = PIXELS, "0 0 16 16"
	else
		from, box = Icons.DRAWN, "0 0 64 64"
	end
end

--- An <svg> of a drawing. `more` adds attributes.
function Icons.svg(name: string, class: string?, more: string?): string
	local drawn = from[name] or from.star
	return `<svg class="rpg-ic{if class then " " .. class else ""}" viewBox="{box}"{if more then " " .. more else ""}>{drawn}</svg>`
end

-- Words in a name that say which drawing suits it, the first that fits.
local WORDS = {
	{ "sword", { "sword", "blade", "saber", "sabre", "katana", "rapier", "breaker" } },
	{ "dagger", { "dagger", "knife", "dirk", "shiv", "stiletto" } },
	{ "axe", { "axe", "hatchet", "cleaver", "halberd" } },
	{ "hammer", { "hammer", "mace", "maul", "club", "wrench", "morningstar" } },
	{ "bow", { "bow", "longbow", "crossbow", "sling" } },
	{ "staff", { "staff", "wand", "rod", "sceptre", "scepter", "cane" } },
	{ "gun", { "gun", "pistol", "rifle", "blaster", "shotgun", "smg", "cannon", "launcher" } },
	{ "shield", { "shield", "buckler", "aegis", "barrier" } },
	{ "head", { "head", "helm", "helmet", "hat", "cap", "hood", "crown", "mask", "visor" } },
	{ "chest", { "chest", "body", "armour", "armor", "shirt", "plate", "robe", "coat", "jacket", "suit", "vest", "tunic" } },
	{ "hand", { "hands", "gloves", "gauntlets", "bracers", "gloves", "mitts" } },
	{ "legs", { "legs", "trousers", "pants", "greaves", "leggings", "skirt" } },
	{ "feet", { "feet", "boots", "shoes", "sandals", "trainers", "sneakers" } },
	{ "ring", { "ring", "band", "signet" } },
	{ "neck", { "neck", "amulet", "necklace", "pendant", "charm", "talisman" } },
	{ "potion", { "potion", "elixir", "flask", "vial", "tonic", "medkit", "stim", "drink", "juice" } },
	{ "food", { "food", "apple", "bread", "meat", "berry", "fruit", "cake", "soup" } },
	{ "scroll", { "scroll", "map", "letter", "recipe", "note" } },
	{ "book", { "book", "tome", "grimoire", "manual" } },
	{ "coin", { "coin", "coins", "gold", "money", "credits", "credit", "cash", "token", "tokens" } },
	{ "gem", { "gem", "jewel", "ruby", "sapphire", "emerald", "diamond", "crystal", "shard", "stone" } },
	{ "key", { "key", "keycard" } },
	{ "arrow", { "arrow", "arrows", "ammo", "bullets", "bolts" } },
	{ "leaf", { "herb", "leaf", "flower", "seed", "plant" } },
	{ "material", { "material", "ore", "ingot", "bar", "iron", "wood", "scrap", "metal", "cloth", "leather" } },
	{ "box", { "box", "crate", "treasure" } },
	{ "bag", { "bag", "sack", "pouch" } },
}

local function by_words(...): string?
	for _, text in { ... } do
		if text and text ~= "" then
			local said = " " .. string.gsub(string.lower(text), "[^%a]+", " ") .. " "
			for _, row in WORDS do
				for _, word in row[2] do
					if string.find(said, " " .. word .. " ", 1, true) then
						return row[1]
					end
				end
			end
		end
	end
	return nil
end

local function chosen(entry): string?
	local name = entry.icon
	return if name and Icons.DRAWN[name] then name else nil
end

--- The drawing for an item.
function Icons.of_item(item): string
	return chosen(item) or by_words(item.kind ~= "weapon" and item.kind or nil, item.id, item.name) or (if item.kind == "weapon" then "sword" else "bag")
end

local BY_TYPE = {
	fire = "flame",
	burn = "flame",
	heat = "flame",
	frost = "frost",
	ice = "frost",
	cold = "frost",
	storm = "bolt",
	lightning = "bolt",
	shock = "bolt",
	electric = "bolt",
	poison = "drop",
	acid = "drop",
	blood = "drop",
	nature = "leaf",
	holy = "sun",
	light = "sun",
	shadow = "moon",
	dark = "moon",
	arcane = "star",
}
local BY_KIND = {
	shot = "arrow",
	area = "meteor",
	around = "nova",
	cone = "slash",
	chain = "chain",
	self = "roar",
	dash = "dash",
	summon = "skull",
	own = "star",
}

--- The drawing for an ability.
function Icons.of_ability(ability): string
	if chosen(ability) then
		return ability.icon
	end
	if ability.heals then
		return "heal"
	end
	local type_ = BY_TYPE[string.lower(ability.type)]
	if type_ and (ability.kind == "shot" or ability.kind == "around" or ability.kind == "chain" or ability.kind == "own") then
		return type_
	end
	if ability.kind == "shot" and ability.type ~= "" then
		return "orb"
	end
	return BY_KIND[ability.kind] or type_ or "star"
end

local BY_DRIVE = {
	max_health = "heart",
	health_regen = "heal",
	max_bar = "drop",
	bar_regen = "orb",
	damage = "fist",
	defence = "shield",
	crit_chance = "eye",
	crit_damage = "bolt",
	haste = "hourglass",
	speed = "feather",
	leech = "drop",
	luck = "clover",
	resist = "shield",
}
local STAT_WORDS = {
	fist = { "might", "strength", "power", "force", "brawn", "attack" },
	feather = { "agility", "dexterity", "speed", "quickness", "reflexes", "finesse" },
	book = { "mind", "intellect", "intelligence", "wisdom", "will", "focus", "magic", "tech", "hacking" },
	heart = { "vitality", "stamina", "constitution", "endurance", "health", "toughness" },
	clover = { "luck", "fortune" },
	star = { "charisma", "spirit", "faith", "charm" },
	eye = { "perception", "aim", "accuracy", "precision" },
}

--- The drawing for a stat.
function Icons.of_stat(stat): string
	if chosen(stat) then
		return stat.icon
	end
	if stat.drives == "resist" and BY_TYPE[string.lower(stat.against)] then
		return BY_TYPE[string.lower(stat.against)]
	end
	if BY_DRIVE[stat.drives] then
		return BY_DRIVE[stat.drives]
	end
	local said = string.lower(stat.id .. " " .. stat.name)
	for _, name in util.keys(STAT_WORDS) do
		for _, word in STAT_WORDS[name] do
			if string.find(said, word, 1, true) then
				return name
			end
		end
	end
	return "star"
end

--- The drawing for a skill: its own, or that of the first thing it gives.
function Icons.of_skill(B, skill): string
	if chosen(skill) then
		return skill.icon
	end
	for _, give in skill.gives do
		if give.ability and B.by.abilities[give.ability] then
			return Icons.of_ability(B.by.abilities[give.ability])
		elseif give.stat and B.by.stats[give.stat] then
			return Icons.of_stat(B.by.stats[give.stat])
		end
	end
	return "star"
end

--- The drawing for a skill tree: its own, or that of its first skill which
--- teaches an ability, else of its first skill.
function Icons.of_tree(B, tree): string
	if chosen(tree) then
		return tree.icon
	end
	local first = nil
	for _, skill in B.skills do
		if skill.tree == tree.id then
			first = first or skill
			for _, give in skill.gives do
				if give.ability then
					return Icons.of_skill(B, skill)
				end
			end
		end
	end
	return if first then Icons.of_skill(B, first) else "star"
end

--- The drawing for a class: its own, or that of the first ability it knows.
function Icons.of_class(B, class): string
	if chosen(class) then
		return class.icon
	end
	for _, id in class.abilities do
		if B.by.abilities[id] then
			return Icons.of_ability(B.by.abilities[id])
		end
	end
	return "hero"
end

return Icons
