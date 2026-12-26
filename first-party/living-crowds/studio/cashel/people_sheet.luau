-- People for a flat game: every one of them on one sheet, each walking,
-- standing and cheering seen from the front, from behind and from the side.
-- The sheet is drawn by the Studio from the recipe below, in dots for pixel
-- art or in smooth shapes with one even line round them.

local sheet = {}

-- How tall a grown-up is in the metres `people` measures them in.
sheet.GROWN = 1.7

-- How big a frame is in each style, and how many dots a metre of somebody
-- takes. A frame has room over their heads for arms held up.
local STYLES = {
	blocky = { pixel = true, wide = 16, high = 28, metre = 12.5 },
	rounded = { pixel = false, wide = 48, high = 112, metre = 48 },
}

-- The fewest dots a metre that still show a child's legs, and the tallest
-- anybody is.
local LEAST, TALLEST = 9, 1.92

-- `style` for a game whose grown-ups are `tall`. In one drawn in `dots` of
-- its own to a tile, people are drawn as many dots high as they take there,
-- or a half or a third of them, so each of theirs is a whole number of the
-- game's.
local function styled(tall, style, dots)
	local look = STYLES[style] or STYLES.rounded
	if not look.pixel or (dots or 0) <= 0 then
		return look
	end
	local own = tall * dots / sheet.GROWN
	local metre = math.max(LEAST, own / math.max(1, math.round(own / look.metre)))
	-- Somebody many dots tall is broader too.
	local wide = if metre * TALLEST < 26.5 then look.wide else look.wide + 4
	return { pixel = true, wide = wide, high = math.round(TALLEST * metre) + 4, metre = metre }
end

-- What each of a person's frames shows, in the order `POSES` in the recipe
-- draws them, and how many a second of each are shown. Somebody walking
-- keeps step with the ground, however fast that is.
local CLIPS = {
	{ key = "walk_down", frames = 4, rate = 6 },
	{ key = "walk_up", frames = 4, rate = 6 },
	{ key = "walk_side", frames = 4, rate = 6 },
	{ key = "idle_down", frames = 1, rate = 1 },
	{ key = "idle_up", frames = 1, rate = 1 },
	{ key = "idle_side", frames = 1, rate = 1 },
	{ key = "cheer_down", frames = 2, rate = 4 },
	{ key = "cheer_up", frames = 2, rate = 4 },
	{ key = "cheer_side", frames = 2, rate = 4 },
	-- A crowd mirrors what is seen from the side for whoever goes left. An
	-- object can't be, so somebody made real who looked left stands so.
	{ key = "idle_left", frames = 1, rate = 1 },
}

local RECIPE = [==[
// People for a crowd in a flat game: a row for each, with a walk, a stand
// and a cheer seen from the front, from behind and from the side.
import { Canvas, Sheet } from 'cashel/draw';

const { pixel, wide, high, tall, people } = PEOPLE;

// The poses in the order they stand in a row: which way somebody is seen,
// how far their near leg is forward from -1 to 1, how high they are lifted
// and whether their arms are up.
const WAYS = ['down', 'up', 'side'];
const POSES = [];
for (const way of WAYS) {
	for (const [step, lift] of [[1, 0], [0, 1], [-1, 0], [0, 1]]) POSES.push({ way, step, lift, walks: true });
}
for (const way of WAYS) POSES.push({ way, step: 0, lift: 0 });
for (const way of WAYS) {
	for (const lift of [0, 2]) POSES.push({ way, step: 0, lift, arms: true });
}
POSES.push({ way: 'side', step: 0, lift: 0, left: true });

// A colour made darker, or lighter with `by` over 1.
function shade(colour, by) {
	const parts = [1, 3, 5].map((at) => parseInt(colour.slice(at, at + 2), 16));
	const to = by > 1 ? 255 : 0;
	const share = by > 1 ? by - 1 : 1 - by;
	return `#${parts.map((v) => Math.round(v + (to - v) * share).toString(16).padStart(2, '0')).join('')}`;
}

const DARK = '#1e1a2b';

// Somebody in pixels, their feet on the canvas's last row but one.
function dotted(who, pose) {
	const c = new Canvas(wide, high);
	const { way } = pose;
	const side = way === 'side';
	const mid = wide / 2;
	const whole = Math.round(who.tall * tall);
	const more = whole < 27 ? 0 : 2;
	const head = (whole < 17 ? 6 : 8) + more;
	const legs = Math.max(2, Math.round((whole - head) * 0.38));
	const body = whole - head - legs;
	const bulk = (who.broad > 1.15 ? 10 : who.broad < 0.86 ? 6 : 8) + more;
	const across = side ? bulk - 2 : bulk;
	const foot = high - 1 - (pose.arms ? pose.lift : 0);
	const hip = foot - legs - (pose.walks ? pose.lift : 0);
	const top = hip - body;
	const crown = top - head;
	const left = mid - across / 2;
	const [cloth, trousers] = [who.top, who.bottom];
	const far = shade(trousers, 0.72);
	const sleeve = shade(cloth, 0.8);
	const shoe = shade(trousers, 0.5);

	// Legs, the far one first.
	const leg = (x, width, up, colour) => {
		c.rect(x, hip, width, foot - hip - up, colour);
		c.rect(x, foot - up - 1, width, 1, shoe);
	};
	if (side) {
		const reach = pose.step * 2;
		for (const [by, colour] of [[-reach, far], [reach, trousers]]) {
			for (let row = 0; row < foot - hip; row += 1) {
				const along = Math.round((by * (row + 1)) / (foot - hip));
				c.rect(mid - 1 + along - (across > 6 ? 1 : 0), hip + row, across > 6 ? 3 : 2, 1, row === foot - hip - 1 ? shoe : colour);
			}
		}
	} else {
		const width = bulk / 2 - 1;
		leg(left, width, pose.step > 0 ? 2 : 0, trousers);
		leg(mid + 1, width, pose.step < 0 ? 2 : 0, far);
	}

	// What hangs behind the body: the far arm from the side.
	const swing = pose.step;
	const arm = Math.max(3, body - 1);
	const hang = (x, width, lift, colour) => {
		c.rect(x, top + 1, width, arm - lift, colour);
		c.rect(x, top + 1 + arm - lift - 1, width, 1, who.skin);
	};
	const raise = (x, colour) => {
		c.rect(x, crown - 1, 2, top + 2 - crown + 1, colour);
		c.rect(x, crown - 2, 2, 2, who.skin);
	};

	// The body, with a coat or a dress down over the legs.
	c.rect(left, top, across, body, { fill: cloth });
	c.rect(left + across - 2, top + 1, 2, body - 1, shade(cloth, 0.88));
	if (who.long) {
		const hem = Math.round(legs * 0.6);
		c.rect(left - (side ? 0 : 1), hip - 1, across + (side ? 0 : 2), hem + 1, cloth);
		c.rect(left - (side ? 0 : 1), hip + hem - 1, across + (side ? 0 : 2), 1, sleeve);
	} else {
		c.rect(left, hip - 1, across, 1, shade(trousers, 0.85));
	}

	// Arms.
	if (pose.arms) {
		if (side) raise(mid, sleeve);
		else {
			raise(left - 2, sleeve);
			raise(left + across, sleeve);
		}
	} else if (side) {
		const by = Math.round(-swing * 2);
		for (let row = 0; row < arm; row += 1) {
			c.rect(mid - 1 + Math.round((by * row) / arm), top + 1 + row, 2, 1, row === arm - 1 ? who.skin : sleeve);
		}
	} else {
		hang(left - 2, 2, swing > 0 ? 0 : swing < 0 ? 1 : 0, sleeve);
		hang(left + across, 2, swing < 0 ? 0 : swing > 0 ? 1 : 0, sleeve);
	}

	// The head and what is on it.
	const face = side ? head - 1 : head;
	const x = Math.floor(mid - face / 2);
	const hair = who.hair === 'none' ? who.skin : who.hairs;
	c.rect(x, crown, face, head, { fill: who.skin, radius: 2 });
	if (way === 'up') {
		c.rect(x, crown, face, head - 2, { fill: hair, radius: 2 });
		if (who.hair === 'long') c.rect(x, crown + 3, face, head - 1, hair);
	} else {
		if (who.hair !== 'none') {
			c.rect(x, crown, face, 3, { fill: hair, radius: 1 });
			if (side) c.rect(x, crown + 1, 3, who.hair === 'long' ? head : head - 3, hair);
			else if (who.hair === 'long') {
				c.rect(x - 1, crown + 2, 2, head - 1, hair);
				c.rect(x + face - 1, crown + 2, 2, head - 1, hair);
			} else {
				c.rect(x, crown + 2, 1, 2, hair);
				c.rect(x + face - 1, crown + 2, 1, 2, hair);
			}
		}
		const eyes = crown + Math.floor(head / 2);
		if (side) c.rect(x + face - 2, eyes, 1, 2, DARK);
		else {
			const apart = head > 6 ? 3 : 2;
			c.rect(mid - apart, eyes, 1, 2, DARK);
			c.rect(mid + apart - 1, eyes, 1, 2, DARK);
		}
	}
	if (who.hair === 'bun') c.rect(side ? x - 1 : mid - 2, crown - (side ? 0 : 2), side ? 3 : 4, 3, { fill: hair, radius: 1 });
	if (who.hair === 'hat') {
		c.rect(x, crown - 2, face, 4, { fill: who.bottom, radius: 1 });
		c.rect(x - 1, crown + 1, face + 2, 1, shade(who.bottom, 0.7));
	}
	return c.outline(DARK);
}

// Somebody in smooth shapes with one even outline, in metres.
function drawn(who, pose) {
	const c = new Canvas(wide, high);
	const { way } = pose;
	const side = way === 'side';
	const scale = tall;
	const line = Math.max(1.5, scale * 0.045);
	const whole = who.tall * 0.94;
	const head = 0.09 * whole + 0.23;
	const legs = (whole - head) * 0.4;
	const bulk = 0.3 * whole * who.broad * 0.86 + 0.04;
	const across = side ? bulk * 0.74 : bulk;
	const bob = pose.arms ? pose.lift * 0.05 : pose.lift * 0.035;
	const foot = 0.05 + (pose.arms ? bob : 0);
	const hip = foot + legs + (pose.arms ? 0 : bob);
	const neck = hip + (whole - head - legs);
	const middle = neck + head * 0.46;
	const X = (x) => wide / 2 + x * scale;
	const Y = (y) => high - y * scale;
	const { skin, top: cloth, bottom: trousers } = who;
	const limb = scale * bulk * 0.27;
	const shapes = [];
	const stroke = (points, width, colour) => shapes.push((grow, dark) => {
		const path = c.path();
		points.forEach(([x, y], i) => (i ? path.lineTo(X(x), Y(y)) : path.moveTo(X(x), Y(y))));
		path.stroke(dark ?? colour, { width: width + grow * 2, cap: 'round', join: 'round', smooth: true });
	});
	const oval = (x, y, w, h, colour) => shapes.push((grow, dark) => {
		c.ellipse(X(x) - (w * scale) / 2 - grow, Y(y) - (h * scale) / 2 - grow, w * scale + grow * 2, h * scale + grow * 2, { fill: dark ?? colour, smooth: true });
	});
	const box = (x, y, w, h, round, colour) => shapes.push((grow, dark) => {
		c.rect(X(x) - (w * scale) / 2 - grow, Y(y + h) - grow, w * scale + grow * 2, h * scale + grow * 2, { fill: dark ?? colour, radius: round * scale + grow, smooth: true });
	});

	const sleeve = shade(cloth, 0.86);
	const far = shade(trousers, 0.78);
	const shoulder = neck - bulk * 0.2;
	const reach = legs * 0.42 * pose.step;
	const arm = (neck - hip) * 0.86;

	// Legs, the far one first, each with its shoe.
	const leg = (x, to, up, colour) => {
		stroke([[x, hip], [to, foot + up + limb / scale / 2]], limb, colour);
		const long = side ? 0.05 : 0;
		stroke([[to - long * 0.2, foot + up + 0.02], [to + long * 1.3, foot + up + 0.02]], limb * 0.86, shade(trousers, 0.5));
	};
	if (side) {
		leg(0, -reach, pose.lift && pose.walks ? 0.05 : 0, far);
		leg(0, reach, 0, trousers);
	} else {
		leg(-bulk * 0.24, -bulk * 0.24, pose.step > 0 ? 0.09 : 0, trousers);
		leg(bulk * 0.24, bulk * 0.24, pose.step < 0 ? 0.09 : 0, trousers);
	}

	const hand = (x, y) => oval(x, y, (limb / scale) * 0.95, (limb / scale) * 0.95, skin);
	const limbs = (from, to) => {
		stroke([from, to], limb * 0.86, sleeve);
		hand(...to);
	};
	if (side && !pose.arms) limbs([0, shoulder], [reach * 0.9, shoulder - arm * 0.92]);
	if (!side && !pose.arms) {
		const out = across / 2 + 0.01;
		limbs([-out, shoulder], [-out - 0.03, shoulder - arm + (pose.step < 0 ? 0.06 : 0)]);
		limbs([out, shoulder], [out + 0.03, shoulder - arm + (pose.step > 0 ? 0.06 : 0)]);
	}

	if (who.hair === 'long' && way === 'down') box(0, neck - head * 0.4, head * 1.14, head * 1.2, head * 0.34, who.hairs);

	// The body, with a coat or a dress down over the legs.
	const low = who.long ? hip - legs * 0.55 : hip - 0.02;
	if (who.long) {
		shapes.push((grow, dark) => {
			const [w, g] = [across / 2, grow / scale];
			c.polygon([
				[X(-w * 0.8 - g), Y(neck - 0.1)], [X(w * 0.8 + g), Y(neck - 0.1)],
				[X(w * 1.22 + g), Y(low - g)], [X(-w * 1.22 - g), Y(low - g)],
			], { fill: dark ?? cloth, smooth: true });
		});
	}
	box(0, who.long ? hip - 0.02 : low, across, neck - (who.long ? hip - 0.02 : low), across * 0.32, cloth);
	if (side && !pose.arms) limbs([0, shoulder], [-reach * 0.9, shoulder - arm * 0.92]);

	// Hair behind the head, the head, then the hair in front.
	const round = head * 1.02;
	const hair = who.hairs;
	const back = side ? -head * 0.16 : 0;
	if (who.hair === 'long' && side) box(back * 1.6, neck - head * 0.34, head * 0.7, head * 1.05, head * 0.32, hair);
	if (who.hair === 'bun') oval(side ? -head * 0.52 : 0, middle + head * (side ? 0.34 : 0.58), head * 0.44, head * 0.44, hair);
	oval(0, middle, round, round, skin);
	if (way === 'up') {
		if (who.hair !== 'none') oval(0, middle + head * 0.06, round * 1.03, round * 0.98, hair);
		if (who.hair === 'long') box(0, neck - head * 0.34, head * 1.06, head * 0.95, head * 0.3, hair);
	} else {
		if (who.hair !== 'none' && who.hair !== 'hat') {
			// A cap of hair down to a fringe.
			shapes.push((grow, dark) => {
				const r = (round * 1.04 * scale) / 2 + grow;
				const [cx, cy] = [X(back * 0.35), Y(middle + head * 0.03)];
				const path = c.path().arc(cx, cy, r, Math.PI * (side ? 0.78 : 0.98), Math.PI * (side ? 1.84 : 2.02));
				path.quadTo(cx + (side ? r * 0.2 : 0), cy - r * (side ? 0.42 : 0.3), cx - r * (side ? 0.3 : 0.98), cy + (side ? r * 0.2 : 0)).close();
				path.fill(dark ?? hair, { smooth: true });
			});
		}
		const [gap, up] = [side ? 0 : head * 0.19, middle - head * 0.06];
		const eye = (x) => shapes.push((grow, dark) => {
			if (!dark) c.ellipse(X(x) - scale * head * 0.05, Y(up) - scale * head * 0.09, scale * head * 0.1, scale * head * 0.18, { fill: DARK, smooth: true });
		});
		if (side) eye(head * 0.28);
		else {
			eye(-gap);
			eye(gap);
		}
	}
	if (who.hair === 'hat') {
		box(0, middle + head * 0.2, head * 0.92, head * 0.52, head * 0.2, trousers);
		stroke([[-head * 0.62 + (side ? 0.02 : 0), middle + head * 0.22], [head * 0.62 + (side ? 0.03 : 0), middle + head * 0.22]], head * 0.13 * scale, shade(trousers, 0.75));
	}
	if (pose.arms) {
		const out = side ? 0.02 : across / 2 + 0.01;
		const over = middle + head * 0.72 - pose.lift * 0.02;
		if (!side) limbs([-out, shoulder], [-out - 0.07, over]);
		limbs([out, shoulder], [out + 0.07, over]);
	}

	for (const shape of shapes) shape(line, DARK);
	for (const shape of shapes) shape(0);
	return c;
}

export default function build() {
	const sheet = new Sheet(wide, high, { columns: POSES.length });
	for (const who of people) {
		for (const pose of POSES) {
			const canvas = pixel ? dotted(who, pose) : drawn(who, pose);
			if (pose.left) canvas.flip('x');
			sheet.add(canvas);
		}
	}
	return sheet;
}
]==]

-- How wide and high the pictures of people in `style` are in a game whose
-- grown-ups are `tall`, drawn in `dots` to a tile when it is pixel art.
function sheet.size(tall, style, dots)
	local look = styled(tall, style, dots)
	local dot = tall / (sheet.GROWN * look.metre)
	return { look.wide * dot, look.high * dot }
end

-- The sheet of `made`, which `people.make` answered, for a game whose
-- grown-ups are `tall`, drawn in `dots` to a tile when it is pixel art: the
-- recipe that draws it, how big each picture is and the animations of
-- person `i`.
function sheet.of(made, tall, dots)
	local look = styled(tall, made.style, dots)
	local rows = {}
	for _, person in ipairs(made) do
		table.insert(
			rows,
			string.format(
				'{tall:%.2f,broad:%.2f,hair:"%s",long:%s,skin:"%s",hairs:"%s",top:"%s",bottom:"%s"}',
				person.tall,
				person.broad,
				person.hair,
				tostring(person.long),
				person.skin,
				person.hairs,
				person.top,
				person.bottom
			)
		)
	end
	local layout = string.format(
		"{pixel:%s,wide:%d,high:%d,tall:%g,people:[%s]}",
		tostring(look.pixel),
		look.wide,
		look.high,
		look.metre,
		table.concat(rows, ",")
	)
	local each = 0
	for _, clip in ipairs(CLIPS) do
		each += clip.frames
	end
	local from, to = string.find(RECIPE, "= PEOPLE;", 1, true)
	return {
		recipe = string.sub(RECIPE, 1, from - 1) .. "= " .. layout .. ";" .. string.sub(RECIPE, to + 1),
		size = sheet.size(tall, made.style, dots),
		animations = function(i)
			local at = (i - 1) * each
			local clips = {}
			for _, clip in ipairs(CLIPS) do
				local frames = {}
				for _ = 1, clip.frames do
					table.insert(frames, at)
					at += 1
				end
				table.insert(clips, string.format('{"key":"%s","frames":[%s],"frameRate":%d,"repeat":-1}', clip.key, table.concat(frames, ","), clip.rate))
			end
			return string.format('{"frameWidth":%d,"frameHeight":%d,"anims":[%s]}', look.wide, look.high, table.concat(clips, ","))
		end,
	}
end

return sheet
