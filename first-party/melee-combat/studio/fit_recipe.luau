-- The recipe that measures a weapon somebody brought in: a model's surface or
-- a picture's solid pixels. It finds the way it is long, which end is the tip,
-- where a hand closes on it, which side is sharp and how long it is, and
-- prints them, all in the model's own metres or as shares of the picture's
-- longer side. It makes nothing anybody keeps.
local recipe = {}

local MEASURE = [==[
const ASK = __ASK__;
const { abs, max, min, sqrt, sign, floor } = Math;
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const unit = (a) => { const l = sqrt(dot(a, a)) || 1; return a.map((v) => v / l); };
const middle = (list) => [...list].sort((a, b) => a - b)[floor(list.length / 2)] ?? 0;

// The way a cloud of points spreads furthest, square to `off` when it is
// given, by multiplying its spread again and again.
function longest(points, off) {
  const m = [0, 0, 0];
  for (const p of points) for (let k = 0; k < 3; k++) m[k] += p[k] / points.length;
  const c = [0, 0, 0, 0, 0, 0, 0, 0, 0];
  for (const p of points) {
    let d = [p[0] - m[0], p[1] - m[1], p[2] - m[2]];
    if (off) { const o = dot(d, off); d = d.map((v, k) => v - off[k] * o); }
    for (let i = 0; i < 3; i++) for (let j = 0; j < 3; j++) c[i * 3 + j] += d[i] * d[j];
  }
  let way = [0.31, 0.83, 0.47];
  for (let n = 0; n < 60; n++) way = unit([0, 1, 2].map((i) => c[i * 3] * way[0] + c[i * 3 + 1] * way[1] + c[i * 3 + 2] * way[2] + 1e-12));
  return way;
}

// Most things are drawn straight along an axis, or a picture's corner: a way
// within eight degrees of one is meant to be it, or within sixteen for a head
// that hangs out on one side and pulls the middle of it over.
const headed = ['axe', 'hammer', 'spear', 'staff'].includes(ASK.style);
const NEAR = headed ? 0.96 : 0.99;
function straight(way, ways) {
  for (const one of ways) if (abs(dot(way, one)) > NEAR) return one.map((v) => v * sign(dot(way, one)));
  return way;
}

function spread(points, way) {
  let lo = Infinity, hi = -Infinity;
  for (const p of points) { const v = dot(p, way); lo = min(lo, v); hi = max(hi, v); }
  return [lo, hi];
}

const SLICES = 48;

function measure(points, flat, named) {
  const r = Math.SQRT1_2;
  const axes = flat ? [[1, 0, 0], [0, 1, 0], [r, r, 0], [-r, r, 0]] : [[1, 0, 0], [0, 1, 0], [0, 0, 1]];
  let ahead = straight(longest(points), axes);
  if (named.grip && named.tip) ahead = straight(unit(named.tip.map((v, k) => v - named.grip[k])), axes);
  let side = flat ? [ahead[1], -ahead[0], 0] : straight(longest(points, ahead), axes);
  side = unit(side.map((v, k) => v - ahead[k] * dot(side, ahead)));
  let across = cross(ahead, side);

  let [lo, hi] = spread(points, ahead);
  let slices;
  const cut = () => {
    [lo, hi] = spread(points, ahead);
    slices = Array.from({ length: SLICES }, () => ({ n: 0, a: Infinity, b: -Infinity, c: Infinity, d: -Infinity }));
    for (const p of points) {
      const s = slices[min(SLICES - 1, floor((dot(p, ahead) - lo) / (hi - lo + 1e-9) * SLICES))];
      const x = dot(p, side), z = dot(p, across);
      s.n++; s.a = min(s.a, x); s.b = max(s.b, x); s.c = min(s.c, z); s.d = max(s.d, z);
    }
    for (const s of slices) { s.w = s.n ? s.b - s.a : 0; s.t = s.n ? s.d - s.c : 0; }
  };
  cut();
  const most = (from, to) => {
    let far = 0;
    for (let i = floor(from * SLICES); i < floor(to * SLICES); i++) far = max(far, slices[i].w + slices[i].t);
    return far;
  };
  const share = (from, to, what) => {
    let sum = 0, n = 0;
    for (let i = floor(from * SLICES); i < floor(to * SLICES); i++) if (slices[i].n) { sum += what(slices[i]); n++; }
    return n ? sum / n : 0;
  };
  const usual = middle(slices.filter((s) => s.n).map((s) => s.w));
  // The guard: the widest place near an end, wider than what is on both
  // sides of it.
  const widest = () => {
    let at = -1;
    for (let i = 2; i < SLICES * 0.55; i++) if (slices[i].w > usual * 1.35 && (at < 0 || slices[i].w > slices[at].w)) at = i;
    return at;
  };

  // WHICH END IS THE TIP. Above 0 it is the one `ahead` points at already.
  let vote = 0;
  if (named.grip && named.tip) vote = 9;
  else if (named.grip) vote = sign((lo + hi) / 2 - dot(named.grip, ahead)) * 9;
  else if (named.tip) vote = sign(dot(named.tip, ahead) - (lo + hi) / 2) * 9;
  else if (headed) {
    // Its head is the widest part of it, however little of its length it is.
    const top = most(0.68, 1), foot = most(0, 0.32);
    vote = (top - foot) / (top + foot + 1e-9);
  } else {
    let at = 0;
    for (let i = 0; i < SLICES; i++) if (slices[i].w > slices[at].w) at = i;
    if (slices[at].w > usual * 1.35) vote += (at / (SLICES - 1) < 0.5 ? 1 : -1) * abs(at / (SLICES - 1) - 0.5) * 3;
    // A handle is rounder than a blade, and a blade comes to a point.
    const round = (s) => (s.w > 0 ? s.t / s.w : 0);
    if (!flat) vote += (share(0, 0.16, round) - share(0.84, 1, round)) * 0.8;
    vote += (share(0, 0.06, (s) => s.w) - share(0.94, 1, (s) => s.w)) / (usual + 1e-9) * 0.3;
  }
  const sure = abs(vote) > 0.12;
  // With nothing to tell by, the tip is up.
  if (!sure) vote = ahead[1] || -ahead[2] || ahead[0];
  if (ASK.other_end) {
    // Then whatever is named for the hand or the tip is wrong too.
    vote = -vote;
    named = {};
  }
  if (vote < 0) {
    ahead = ahead.map((v) => -v);
    across = cross(ahead, side);
    cut();
  }
  const long = hi - lo;
  const at = (i) => lo + (i + 0.5) / SLICES * long;
  const filled = (i) => {
    for (let d = 0; d < SLICES; d++) for (const j of [i - d, i + d]) if (slices[j]?.n) return slices[j];
    return slices[0];
  };
  const place = (along, x, z) => [0, 1, 2].map((k) => ahead[k] * along + side[k] * x + across[k] * z);

  // WHERE THE HAND IS.
  const guard = headed ? -1 : widest();
  let hand;
  if (named.grip) hand = max(lo, min(hi, dot(named.grip, ahead)));
  else if (guard > 0) hand = lo + (at(guard) - lo) * (ASK.style === 'greatsword' ? 0.68 : 0.55);
  else hand = lo + long * ({ axe: 0.25, hammer: 0.3, spear: 0.4, staff: 0.46 }[ASK.style] ?? 0.13);
  const near = filled(floor((hand - lo) / long * SLICES - 1e-6));
  const grip = named.grip ?? place(hand, (near.a + near.b) / 2, (near.c + near.d) / 2);

  // ITS SHARP EDGE.
  let first;
  let last = SLICES - 1;
  const haft = middle(slices.slice(floor((hand - lo) / long * SLICES * 0.5), max(3, floor(SLICES * 0.6))).filter((s) => s.n).map((s) => s.w));
  if (headed) {
    first = floor(SLICES * 0.55);
    while (first < last && slices[first].w < haft * 1.5) first++;
    if (first === last) first = floor(SLICES * 0.7);
  } else {
    first = guard > 0 ? min(last - 1, guard + 2) : min(last - 1, floor((hand - lo) / long * SLICES + SLICES * 0.12));
  }
  const middleOf = (near.a + near.b) / 2;
  let left = 0, right = 0;
  if (ASK.style === 'axe' || ASK.style === 'hammer') {
    // The side its head hangs out on.
    for (let i = first; i <= last; i++) if (slices[i].n) { left = max(left, middleOf - slices[i].a); right = max(right, slices[i].b - middleOf); }
    if (abs(left - right) < 0.12 * max(left, right)) left = right;
  } else if (!flat) {
    // The side where the blade is thinnest.
    const thin = [[Infinity, -Infinity], [Infinity, -Infinity]];
    for (const p of points) {
      const s = slices[min(SLICES - 1, floor((dot(p, ahead) - lo) / long * SLICES))];
      if (dot(p, ahead) < at(first) || dot(p, ahead) > at(floor(first + (last - first) * 0.7)) || s.w < 1e-9) continue;
      const x = (dot(p, side) - s.a) / s.w, z = dot(p, across) - (s.c + s.d) / 2;
      const one = x < 0.18 ? thin[0] : x > 0.82 ? thin[1] : null;
      if (one) { one[0] = min(one[0], z); one[1] = max(one[1], z); }
    }
    const [a, b] = thin.map(([p, q]) => max(0, q - p));
    if (a < b * 0.7) left = 1;
  }
  const sharp = left > right ? -1 : 1;
  const out = (i) => { const s = filled(i); return sharp < 0 ? s.a : s.b; };
  let edge;
  if (ASK.style === 'axe' || ASK.style === 'hammer') {
    let far = 0;
    for (let i = first; i <= last; i++) if (slices[i].n) far = sharp < 0 ? min(far, slices[i].a) : max(far, slices[i].b);
    const z = (filled(last - 1).c + filled(last - 1).d) / 2;
    edge = [place(at(first), far, z), place(hi, far, z)];
  } else {
    const end = filled(last), start = filled(first);
    edge = [
      place(at(first), ASK.style === 'staff' ? (start.a + start.b) / 2 : out(first), (start.c + start.d) / 2),
      named.tip ?? place(hi, (end.a + end.b) / 2, (end.c + end.d) / 2),
    ];
  }
  const tidy = (list) => list.map((v) => (abs(v) < 5e-5 ? 0 : Number(v.toFixed(4))));
  console.log(`fitted: ${JSON.stringify({ grip: tidy(grip), forward: tidy(ahead), edge_from: tidy(edge[0]), edge_to: tidy(edge[1]), long: Number(long.toFixed(5)), sure })}`);
}
]==]

local MODEL = [==[
export const surfaces = false;

export default function build() {
  const model = loadModel(ASK.asset);
  model.updateMatrixWorld(true);
  const sheets = [];
  const named = {};
  let whole = 0;
  const p = new THREE.Vector3();
  model.traverse((node) => {
    if (node === model) return;
    const name = (node.name ?? '').toLowerCase();
    // A point somebody named says it better than any measuring.
    const part = /(^|[^a-z])(grip|hand|handle|hilt)(_?point)?([^a-z]|$)/.test(name) ? 'grip' : /(^|[^a-z])(tip|blade_?end)([^a-z]|$)/.test(name) ? 'tip' : null;
    if (part && !named[part]) {
      if (node.isMesh) { if (part === 'grip') new THREE.Box3().setFromObject(node).getCenter(p); else return; } else if (node.children.length === 0) node.getWorldPosition(p); else return;
      named[part] = p.toArray();
    }
    if (!node.isMesh) return;
    const { index, attributes: { position } } = node.geometry;
    const count = floor((index ? index.count : position.count) / 3);
    sheets.push({ node, index, position, count });
    whole += count;
  });
  for (const { node } of sheets) node.updateWorldMatrix(true, false);
  // Every triangle, or evenly some of them when there are very many.
  const step = max(1, Math.ceil(whole / 90000));
  const corners = [];
  const areas = [];
  let area = 0;
  const [a, b, c, u, v] = [0, 1, 2, 3, 4].map(() => new THREE.Vector3());
  for (const { node, index, position, count } of sheets) {
    for (let t = 0; t < count; t += step) {
      const [i, j, k] = index ? [index.getX(t * 3), index.getX(t * 3 + 1), index.getX(t * 3 + 2)] : [t * 3, t * 3 + 1, t * 3 + 2];
      a.fromBufferAttribute(position, i).applyMatrix4(node.matrixWorld);
      b.fromBufferAttribute(position, j).applyMatrix4(node.matrixWorld);
      c.fromBufferAttribute(position, k).applyMatrix4(node.matrixWorld);
      const size = u.subVectors(b, a).cross(v.subVectors(c, a)).length() / 2;
      if (!(size > 0)) continue;
      area += size;
      areas.push(area);
      corners.push([a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z]);
    }
  }
  if (corners.length === 0) throw new Error('the model has no surface to measure');
  // Points spread evenly over its surface, so a blade of two big triangles
  // counts as much as a carved hilt.
  const points = [];
  const N = 20000;
  for (let n = 0, at = 0; n < N; n++) {
    const want = (n + 0.5) / N * area;
    while (areas[at] < want && at < areas.length - 1) at++;
    let s = (n * 0.7548776662466927) % 1, t = (n * 0.5698402909980532) % 1;
    if (s + t > 1) { s = 1 - s; t = 1 - t; }
    const q = corners[at];
    points.push([0, 1, 2].map((k) => q[k] + (q[k + 3] - q[k]) * s + (q[k + 6] - q[k]) * t));
  }
  measure(points, false, named);
  const scene = new THREE.Group();
  scene.add(new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.1, 0.1), new THREE.MeshStandardMaterial()));
  return { scene };
}
]==]

local PICTURE = [==[
export default function build() {
  const drawn = picture(ASK.asset);
  const { width, height } = drawn;
  const dots = drawn.pixels();
  const side = max(width, height);
  const step = max(1, floor(sqrt(width * height / 40000)));
  const points = [];
  for (let y = 0; y < height; y += step) {
    for (let x = 0; x < width; x += step) {
      if (dots[(y * width + x) * 4 + 3] > 100) points.push([(x + 0.5 - width / 2) / side, (height / 2 - y - 0.5) / side, 0]);
    }
  }
  if (points.length < 8) throw new Error('the picture is empty');
  if (points.length > width * height / step / step * 0.93) throw new Error('the picture has no see-through background, so its weapon has no outline to measure');
  console.log(`picture: ${width} ${height}`);
  measure(points, true, {});
  // Something has to be drawn, though nobody keeps it.
  const canvas = new Canvas(8, 8);
  canvas.rect(0, 0, 8, 8, { fill: '#ffffff' });
  return canvas;
}
]==]

local function whole(imports: string, ending: string, ask: string): string
	local source = string.gsub(MEASURE, "__ASK__", function()
		return ask
	end, 1)
	return imports .. source .. ending
end

--- The recipe that measures a model. `ask` is JSON: the `asset`, the `style`
--- it is fought with and whether `other_end` is the tip.
function recipe.model(ask: string): string
	return whole("import * as THREE from 'three';\nimport { loadModel } from 'cashel/model';\n", MODEL, ask)
end

--- The recipe that measures a picture, asked the same way.
function recipe.picture(ask: string): string
	return whole("import { Canvas, picture } from 'cashel/draw';\n", PICTURE, ask)
end

return recipe
