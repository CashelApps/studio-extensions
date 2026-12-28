-- The recipe every shape is drawn by, run by the Studio's own makers with the
-- numbers from shapes.luau put in place of __L__: three.js for the shapes
-- themselves, then one of two endings. A game in 3D takes the model, and a flat
-- one takes the same shapes seen from the side as a picture (side_on.luau).

local side_on = require("./side_on")

local recipe = {}

local SHAPES = [==[
// A weapon or a weapon's part, drawn by the Weapon workshop from the numbers in
// L: its kind, its style, its measures and a few choices its seed made. It faces
// +Z with the hand that holds it at the origin; a part starts where it is
// fitted, and a workbench stands on the ground there.
import * as THREE from 'three';
__IMPORTS__

const L = __L__;

const { PI, sin, cos, max, min } = Math;
const flat = L.style === 'low_poly' || L.style === 'pixel';
const toy = L.style === 'toy';
const tale = L.style === 'storybook';
const future = L.style === 'sci_fi';

// How round this style's edges and turned parts are.
const EDGE = toy ? 2.6 : tale ? 1.5 : flat ? 0.55 : 1;
const sides = (n) => (flat ? max(6, Math.round(n / 3)) : n);

// A weapon is two models, so each takes a colour of its own: its body, with
// what no paint covers, and its second colour. A part is one.
const SECOND = new Set(['trim', 'accent']);
const bins = new Map();
function put(role, ...shapes) {
  if (L.piece && SECOND.has(role) !== (L.piece === 'second')) return;
  if (!bins.has(role)) bins.set(role, []);
  for (const g of shapes) {
    const plain = g.index ? g.toNonIndexed() : g;
    for (const name of Object.keys(plain.attributes)) {
      if (name !== 'position' && name !== 'normal') plain.deleteAttribute(name);
    }
    bins.get(role).push(plain);
  }
}

// ---- shapes ----

// How far from the corner `i` of `points` its rounding begins.
function rounding(points, i) {
  const n = points.length;
  const [z, y, r = 0] = points[i];
  const [pz, py] = points[(i + n - 1) % n];
  const [nz, ny] = points[(i + 1) % n];
  return min(toy && r > 0 ? max(r * 1.6, 0.0085) : r, Math.hypot(pz - z, py - y) * 0.48, Math.hypot(nz - z, ny - y) * 0.48);
}

// A path round `points`, each [z, y] or [z, y, r] for a corner rounded by r.
function trace(path, points) {
  const n = points.length;
  points.forEach(([z, y], i) => {
    const t = rounding(points, i);
    const towards = ([az, ay]) => {
      const long = Math.hypot(az - z, ay - y);
      return [z + ((az - z) / long) * t, y + ((ay - y) / long) * t];
    };
    const start = towards(points[(i + n - 1) % n]);
    if (i === 0) path.moveTo(...start);
    else path.lineTo(...start);
    if (t > 0) path.quadraticCurveTo(z, y, ...towards(points[(i + 1) % n]));
  });
  path.closePath();
  return path;
}

// How far in an outline can be drawn before it folds over itself: an edge
// between two corners gets shorter, a rounded corner tighter, and two edges
// across a wall meet.
function room(points) {
  const n = points.length;
  const line = points.map(([z, y], i) => {
    const [bz, by] = points[(i + 1) % n];
    const long = Math.hypot(bz - z, by - y) || 1e-9;
    return [(bz - z) / long, (by - y) / long, long];
  });
  const round = Math.sign(points.reduce((sum, [z, y], i) => sum + z * points[(i + 1) % n][1] - points[(i + 1) % n][0] * y, 0));
  // How much of an edge a corner takes for each metre in.
  const takes = line.map(([bz, by], i) => {
    const [az, ay] = line[(i + n - 1) % n];
    return (round * (az * by - ay * bz)) / max(1 + az * bz + ay * by, 0.05);
  });
  let most = 1;
  line.forEach(([, , long], i) => {
    const taken = takes[i] + takes[(i + 1) % n];
    if (taken > 0) most = min(most, (long * 0.9) / taken);
    const t = rounding(points, i);
    if (t > 0 && takes[i] > 0) most = min(most, (t * 1.4) / (takes[i] * Math.hypot(1, takes[i])));
  });
  points.forEach(([z, y], i) => line.forEach(([dz, dy, long], j) => {
    if ([0, 1, 2, n - 1].includes((j - i + n + 1) % n)) return;
    const t = max(0, min(long, (z - points[j][0]) * dz + (y - points[j][1]) * dy));
    most = min(most, Math.hypot(z - points[j][0] - t * dz, y - points[j][1] - t * dy) * 0.45);
  }));
  return most;
}

// A side outline `width` across, its edges cut by `edge`, moved `x` to the side.
function side(points, width, edge = 0.003, { x = 0, holes = [], wall = 0.03 } = {}) {
  const shape = trace(new THREE.Shape(), points);
  for (const hole of holes) shape.holes.push(trace(new THREE.Path(), hole));
  // The rounding goes no further in than the outline's corners and walls let it.
  const bevel = min(edge * EDGE, width * 0.45);
  const inward = min(bevel, wall * 0.36, room(points), toy ? 0.0085 : 0.02);
  const g = new THREE.ExtrudeGeometry(shape, {
    depth: max(width - 2 * bevel, 0.0002),
    bevelEnabled: bevel > 0.0002,
    bevelThickness: bevel,
    bevelSize: inward,
    bevelOffset: -inward,
    bevelSegments: flat ? 1 : toy ? 4 : 2,
    curveSegments: flat ? 2 : 6,
  });
  g.rotateY(-PI / 2);
  g.translate(width / 2 - bevel + x, 0, 0);
  return g;
}

// An outline seen from the front, [x, y], pulled along Z from z0 to z1.
function prism(points, z0, z1, edge = 0.002) {
  const shape = trace(new THREE.Shape(), points);
  const bevel = min(edge * EDGE, (z1 - z0) * 0.45);
  const inward = min(bevel, room(points));
  const g = new THREE.ExtrudeGeometry(shape, {
    depth: max(z1 - z0 - 2 * bevel, 0.0002),
    bevelEnabled: bevel > 0.0002,
    bevelThickness: bevel,
    bevelSize: inward,
    bevelOffset: -inward,
    bevelSegments: flat ? 1 : 2,
    curveSegments: flat ? 2 : 5,
  });
  g.translate(0, 0, z0 + bevel);
  return g;
}

// Turned about a line along Z at height y: `line` is [z, radius] from back to front.
function turned(line, { y = L.b ?? 0, x = 0, n = 28, roll = 0 } = {}) {
  const g = new THREE.LatheGeometry(line.map(([z, r]) => new THREE.Vector2(max(r, 0.00001), z)), sides(n));
  g.rotateX(PI / 2);
  g.rotateZ(roll);
  g.translate(x, y, 0);
  return g;
}

function tube(z0, z1, r, options) {
  const e = min(0.0015 * EDGE, r * 0.4, (z1 - z0) * 0.3);
  return turned([[z0, 0], [z0, r - e], [z0 + e, r], [z1 - e, r], [z1, r - e], [z1, 0]], options);
}

// A tube with an open front, bored `deep`.
function bored(z0, z1, r, hole, deep, options) {
  const e = min(0.0012 * EDGE, (r - hole) * 0.4);
  return turned([[z0, 0], [z0, r], [z1 - e, r], [z1, r - e], [z1, hole + e * 0.4], [z1 - e, hole], [z1 - deep, hole], [z1 - deep, 0]], options);
}

function box(w, h, d, x, y, z, edge = 0.0012) {
  return side([[z - d / 2, y - h / 2], [z + d / 2, y - h / 2], [z + d / 2, y + h / 2], [z - d / 2, y + h / 2]], w, edge, { x });
}

// A pin or a screw head across the weapon.
function pin(z, y, r, width, n = 14) {
  const g = new THREE.CylinderGeometry(r, r, width, sides(n));
  g.rotateZ(PI / 2);
  g.translate(0, y, z);
  return g;
}

// A bar from a to b, `r` thick.
function rod(a, b, r, n = 10, r1 = r) {
  const from = new THREE.Vector3(...a);
  const to = new THREE.Vector3(...b);
  const g = new THREE.CylinderGeometry(r1, r, from.distanceTo(to), sides(n));
  g.applyQuaternion(new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), to.clone().sub(from).normalize()));
  g.translate(...from.add(to).multiplyScalar(0.5).toArray());
  return g;
}

function each(from, to, step, draw) {
  const n = max(1, Math.round((to - from) / step));
  for (let i = 0; i < n; i++) draw(from + ((i + 0.5) * (to - from)) / n, i, n);
}

// ---- pieces every weapon shares ----

// The rail things clamp to: a bar with cross cuts.
function rail(z0, z1, y, up = 1, width = 0.02) {
  if (z1 - z0 < 0.015) return;
  const h = toy ? 0.009 : 0.0065;
  const step = toy ? 0.022 : flat ? 0.02 : 0.0105;
  put('steel', box(width * 0.72, h * 0.5, z1 - z0, 0, y + up * h * 0.25, (z0 + z1) / 2, 0.0006));
  each(z0, z1, step, (z) => {
    const d = step * 0.55;
    const a = width / 2;
    const at = (v) => y + up * v;
    const points = [[-a * 0.72, at(h * 0.35)], [-a, at(h * 0.62)], [-a * 0.82, at(h)], [a * 0.82, at(h)], [a, at(h * 0.62)], [a * 0.72, at(h * 0.35)]];
    put('steel', prism(up > 0 ? points.reverse() : points, z - d / 2, z + d / 2, 0.0004));
  });
}

// The hand grip, raked back, from its top at `y` down past the hand.
function grip({ y = 0.036, z = 0, long = 0.1, deep = 0.044, width = 0.032, role = 'trim' } = {}) {
  const lean = Math.tan((L.rake * PI) / 180);
  const at = (down, across) => [z + across - down * lean + 0.012 * lean, y - down];
  const f = toy ? 1.15 : 1;
  const d = deep * f;
  put(role, side([
    [...at(0, d * 0.62), 0.004], [...at(long * 0.3, d * 0.46), 0.014], [...at(long * 0.52, d * 0.52), 0.012],
    [...at(long * 0.96, d * 0.42), 0.008], [...at(long, -d * 0.5), 0.009], [...at(long * 0.55, -d * 0.45), 0.02],
    [...at(long * 0.16, -d * 0.4), 0.016], [...at(-0.002, -d * 0.62), 0.006],
  ], width * f, 0.007));
  // Side panels to hold on to, with grooves.
  if (tale) {
    each(0.02, long - 0.012, 0.0125, (down) => {
      const [gz, gy] = at(down, 0);
      const wrap = box(width * 1.06, 0.0075, d * 0.93, 0, 0, 0, 0.003);
      wrap.rotateX(-Math.atan(lean) * 0.4);
      wrap.translate(0, gy, gz);
      put('soft', wrap);
    });
  } else {
    const panel = (x) => side([
      [...at(long * 0.2, d * 0.28), 0.006], [...at(long * 0.86, d * 0.26), 0.006],
      [...at(long * 0.88, -d * 0.3), 0.006], [...at(long * 0.24, -d * 0.22), 0.008],
    ], 0.003, 0.001, { x });
    put('soft', panel(width * f * 0.5), panel(-width * f * 0.5));
    if (!flat) {
      each(long * 0.3, long * 0.82, 0.0068, (down) => {
        const [gz, gy] = at(down, -d * 0.02);
        put('soft', box(width * f + 0.0052, 0.0028, d * 0.42, 0, gy, gz, 0.0007));
      });
    }
  }
  return at;
}

// Where a finger's pad rests on the trigger's front.
let squeeze;

function trigger(z = 0.047, y = 0.034, { guard = true, low = 0.036, role = 'steel', long = 0.062 } = {}) {
  const s = toy ? 1.25 : 1;
  squeeze = [0, y - 0.014 * s, z + 0.0085];
  put(toy ? 'accent' : role === 'steel' ? 'bright' : role, side([
    [z - 0.004, y + 0.004], [z + 0.007, y + 0.004], [z + 0.006, y - 0.008 * s, 0.006], [z + 0.012, y - 0.024 * s, 0.002], [z + 0.007, y - 0.025 * s, 0.002],
    [z - 0.001, y - 0.011 * s, 0.006],
  ], 0.0075 * s, 0.0015));
  if (!guard) return;
  const a = z - 0.026;
  const b = z - 0.026 + long;
  const t = toy ? 0.008 : 0.0045;
  put(toy || future ? 'paint' : role, side([
    [a, y + 0.006], [a, y - low * s, 0.012], [b - 0.006, y - low * s, 0.014], [b, y + 0.006],
  ], 0.012 * s, 0.0015, { wall: t, holes: [[
    [a + t, y], [a + t, y - low * s + t, 0.009], [b - 0.006 - t, y - low * s + t, 0.011], [b - t, y],
  ]] }));
}

// A barrel from z0 to z1 with its crown, and rings or flutes along it.
function barrel(z0, z1, r, { role = 'steel', rings = 0, flutes = 0, y = L.b, x = 0 } = {}) {
  put(role, bored(z0, z1, r, r * 0.52, min(0.03, (z1 - z0) * 0.5), { n: 24, y, x }));
  put('dark', tube(z1 - min(0.03, (z1 - z0) * 0.5) - 0.002, z1 - min(0.03, (z1 - z0) * 0.5) + 0.0004, r * 0.54, { n: 16, y, x }));
  for (let i = 0; i < rings; i++) {
    const z = z0 + ((i + 1) * (z1 - z0)) / (rings + 1);
    put(role, tube(z - 0.003, z + 0.003, r * 1.28, { n: 24, y, x }));
  }
  for (let i = 0; i < flutes; i++) {
    const a = (i / flutes) * PI * 2;
    put('dark', rod([x + cos(a) * r * 0.99, y + sin(a) * r * 0.99, z0 + 0.03], [x + cos(a) * r * 0.99, y + sin(a) * r * 0.99, z1 - 0.045], r * 0.16, 6));
  }
}

// Screws and pins that hold a body together, seen from both sides.
function pins(width, ...places) {
  for (const [z, y, r = 0.0034] of places) {
    const big = r * (toy ? 2.1 : 1);
    put('bright', pin(z, y, big, width + 0.0016, 16));
    put('dark', box(width + 0.0022, big * 0.35, big * 1.3, 0, y, z, 0));
  }
}

// Cuts through both sides of a body, drawn as dark insets with a rim.
function vents(z0, z1, y, h, width, how) {
  if (how === 'none' || z1 - z0 < 0.03) return;
  const role = future ? 'glow' : 'dark';
  if (how === 'holes') {
    each(z0, z1, h * 1.75, (z) => put(role, pin(z, y, h * 0.42, width + 0.0012, 18)));
    return;
  }
  const lean = how === 'slant' ? h * 0.7 : 0;
  each(z0, z1, how === 'long' ? 0.058 : how === 'slant' ? 0.02 : 0.03, (z, i, n) => {
    const half = ((z1 - z0) / n) * (how === 'slant' ? 0.24 : 0.36);
    const r = min(h, half) * 0.45;
    put(role, side([
      [z - half - lean / 2, y - h / 2, r], [z + half - lean / 2, y - h / 2, r], [z + half + lean / 2, y + h / 2, r], [z - half + lean / 2, y + h / 2, r],
    ], width + 0.0012, 0.0003));
  });
}

// Small open sights for a weapon that wears none.
function irons(front, back, y, { h = 0.012, w = 0.016, foot } = {}) {
  const s = toy ? 1.5 : 1;
  if (foot) put('steel', side([[front - 0.012 * s, foot], [front + 0.012 * s, foot], [front + 0.005 * s, y + 0.001], [front - 0.007 * s, y + 0.001]], 0.007 * s, 0.001));
  put('steel', side([[front - 0.007 * s, y], [front + 0.005 * s, y], [front + 0.002, y + h * s, 0.001], [front - 0.003, y + h * s, 0.001]], 0.0035 * s, 0.0008));
  put('glow', box(0.0032 * s, 0.0032 * s, 0.001, 0, y + h * s - 0.003, front - 0.0045, 0.0003));
  for (const x of [-1, 1]) {
    put('steel', box(w * 0.32 * s, h * 0.9 * s, 0.008, x * w * 0.36 * s, y + h * 0.45 * s, back, 0.0008));
    put('glow', box(0.0026 * s, 0.0026 * s, 0.001, x * w * 0.34 * s, y + h * 0.62 * s, back - 0.0044, 0.0003));
  }
  put('steel', box(w * s, h * 0.34 * s, 0.01, 0, y + h * 0.17 * s, back, 0.0008));
}

// A strip of light let into both sides.
function strip(z0, z1, y, h, width) {
  put('dark', box(width + 0.0008, h * 1.9, z1 - z0 + h, 0, y, (z0 + z1) / 2, h * 0.3));
  put('glow', box(width + 0.0018, h, z1 - z0, 0, y, (z0 + z1) / 2, h * 0.2));
}

// ---- the long weapons ----

function rifle() {
  const { b, r0, r1, rt, w, h1, hr, m, br, mz, ml, my } = L;
  const mid = b - 0.012;
  // The upper half, on the bore line.
  put('paint', side([
    [r0, mid, 0.003], [r1, mid, 0.002], [r1, rt - 0.002, 0.003], [r0 + 0.03, rt, 0.006], [r0 + 0.006, rt - 0.004, 0.008], [r0, b + 0.006, 0.006],
  ], w, 0.004));
  // The lower half, with the well its magazine goes in.
  const f = mz + ml / 2;
  const k = mz - ml / 2;
  put(L.look2 === 'split' ? 'trim' : 'paint', side([
    [r0 + 0.004, mid + 0.001], [r0 + 0.004, mid - 0.018, 0.01], [r0 + 0.03, 0.034, 0.008], [k - 0.006, 0.033, 0.004], [k - 0.002, my, 0.003],
    [f + 0.003, my - 0.003, 0.004], [f + 0.007, 0.034, 0.01], [r1 - 0.002, mid - 0.012, 0.006], [r1 - 0.002, mid + 0.001],
  ], w * 0.94, 0.004));
  put('steel', box(w * 0.99, 0.0045, ml + 0.012, 0, my + 0.0005, mz + 0.001, 0.0015));
  put('dark', side([[k + 0.004, my - 0.004], [f - 0.003, my - 0.004], [f - 0.003, my + 0.004], [k + 0.004, my + 0.004]], w * 0.62, 0));
  // The port the cases leave by, on the right, with its bolt showing.
  put('dark', side([[0.03, b + 0.001, 0.003], [0.098, b + 0.001, 0.003], [0.098, b + 0.017, 0.003], [0.03, b + 0.017, 0.003]], 0.0012, 0.0002, { x: -w / 2 }));
  put('bright', side([[0.036, b + 0.004, 0.002], [0.082, b + 0.004, 0.002], [0.082, b + 0.014, 0.002], [0.036, b + 0.014, 0.002]], 0.0022, 0.0006, { x: -w / 2 }));
  put('steel', box(0.011, 0.007, 0.02, w / 2 + 0.004, rt - 0.01, r0 + 0.045, 0.002));
  put('steel', box(w * 0.7, 0.007, 0.02, 0, rt - 0.007, r0 - 0.004, 0.0025));
  if (!flat) {
    put('steel', side([[0.0, 0.043, 0.002], [0.02, 0.043, 0.002], [0.02, 0.049, 0.002], [0.0, 0.049, 0.002]], 0.004, 0.001, { x: w * 0.47 }));
    put('accent', pin(0.0, 0.046, 0.004, w * 0.98, 14));
  }
  pins(w * 0.95, [r0 + 0.02, 0.05], [r1 - 0.012, 0.05], [k - 0.02, 0.043, 0.0026], [0.022, 0.052, 0.0026]);
  // The handguard: a sleeve with flats and vents, its nose cut back below.
  const z0 = r1 - 0.004;
  const hw = w * 0.92;
  const nose = L.nose === 'cut' ? 0.03 : L.nose === 'step' ? 0.016 : 0;
  put(L.look2 === 'plain' ? 'paint' : 'trim', side([
    [z0, b - hr, 0.003], [h1 - nose, b - hr, 0.005], [h1, b - hr * 0.35, 0.004], [h1, rt - 0.003, 0.003], [z0, rt - 0.003, 0.002],
  ], hw, 0.006));
  put(L.look2 === 'plain' ? 'trim' : 'paint', side([[z0 + 0.008, b + hr * 0.42], [h1 - 0.006, b + hr * 0.42], [h1 - 0.006, rt - 0.001], [z0 + 0.008, rt - 0.001]], hw * 0.72, 0.003));
  vents(z0 + 0.016, h1 - nose - 0.012, b - hr * 0.34, hr * 0.62, hw, L.vents);
  if (future) strip(z0 + 0.01, h1 - 0.02, b + hr * 0.24, 0.0026, hw);
  barrel(h1 - 0.02, m, br, { rings: 0 });
  put('steel', tube(h1 + 0.012, h1 + 0.034, br * 1.5, { n: 20 }), box(0.012, 0.02, 0.016, 0, b + 0.012, h1 + 0.023, 0.002));
  put('steel', turned([[m - 0.036, br], [m - 0.034, br * 1.32], [m - 0.004, br * 1.32], [m - 0.001, br * 1.2], [m - 0.001, br * 0.7]], { n: 20 }));
  grip();
  trigger(0.047, 0.034, { long: k - 0.021 });
  rail(r0 + 0.028, h1 - 0.008, rt - 0.001);
  rail(z0 + 0.05, h1 - nose - 0.014, b - hr, -1);
  if (!L.sighted) irons(h1 - 0.022, r0 + 0.05, rt + 0.005, { h: 0.024 });
  stub();
}

// Where a stock goes: a short tube and its collar.
function stub() {
  const { r0, sy } = L;
  put('steel', tube(r0 - 0.014, r0 + 0.004, 0.0155, { y: sy, n: 20 }), tube(r0 - 0.026, r0 - 0.01, 0.0125, { y: sy, n: 20 }));
}

function compact() {
  const { b, r0, r1, rt, w, h1, hr, m, br, mz, ml, my } = L;
  const f = mz + ml / 2;
  const k = mz - ml / 2;
  put('paint', side([
    [r0, b - 0.022, 0.006], [r0 + 0.02, 0.034, 0.012], [k - 0.004, 0.033, 0.004], [k - 0.002, my, 0.003], [f + 0.003, my, 0.004], [f + 0.008, 0.03, 0.008],
    [h1 - 0.012, b - hr, 0.012], [h1, b - hr * 0.2, 0.006], [h1, rt - 0.008, 0.007], [h1 - 0.02, rt, 0.006], [r0 + 0.012, rt, 0.01], [r0, rt - 0.016, 0.008],
  ], w, 0.006));
  // A second skin round the front, and a panel line where the halves meet.
  put('trim', side([
    [f + 0.016, b - hr * 0.86, 0.006], [h1 - 0.016, b - hr * 0.8, 0.01], [h1 - 0.01, b + 0.004, 0.004], [f + 0.03, b + 0.004, 0.004],
  ], w + 0.004, 0.003));
  if (!flat) put('dark', box(w + 0.0008, 0.0012, h1 - r0 - 0.03, 0, b + 0.0075, (h1 + r0) / 2, 0));
  vents(f + 0.034, h1 - 0.024, b - hr * 0.38, hr * 0.5, w + 0.004, L.vents);
  put('dark', side([[0.03, b + 0.011, 0.003], [0.08, b + 0.011, 0.003], [0.08, b + 0.024, 0.003], [0.03, b + 0.024, 0.003]], 0.0012, 0.0002, { x: -w / 2 }));
  put('bright', side([[0.034, b + 0.0135, 0.002], [0.07, b + 0.0135, 0.002], [0.07, b + 0.0215, 0.002], [0.034, b + 0.0215, 0.002]], 0.0022, 0.0006, { x: -w / 2 }));
  put('steel', box(0.02, 0.008, 0.012, w / 2 + 0.006, b + 0.018, h1 - 0.05, 0.003));
  if (future) strip(r0 + 0.03, k - 0.012, b - 0.004, 0.003, w);
  pins(w, [r0 + 0.02, 0.055], [k - 0.016, 0.046], [h1 - 0.03, rt - 0.012, 0.0026]);
  barrel(h1 - 0.012, m, br * 1.05);
  put('steel', turned([[h1 - 0.002, br * 1.7], [h1 + 0.01, br * 1.7], [h1 + 0.014, br * 1.1]], { n: 24 }));
  grip({ long: 0.098 });
  trigger(0.045, 0.034, { long: k - 0.019 });
  rail(r0 + 0.02, h1 - 0.02, rt - 0.001);
  rail(f + 0.02, h1 - 0.02, b - hr * 0.99, -1);
  if (!L.sighted) irons(h1 - 0.03, r0 + 0.035, rt + 0.005, { h: 0.018 });
  stub();
}

function marksman() {
  const { b, r0, r1, rt, w, h1, hr, m, br, mz, ml, my, sy } = L;
  const f = mz + ml / 2;
  const k = mz - ml / 2;
  // The chassis: one long body the barrelled action lies in.
  put('paint', side([
    [r0, sy - 0.016, 0.006], [r0 + 0.02, 0.034, 0.012], [k - 0.006, 0.032, 0.005], [k - 0.002, my, 0.003], [f + 0.003, my, 0.003], [f + 0.01, 0.03, 0.01],
    [h1 - 0.05, b - hr, 0.02], [h1, b - hr * 0.45, 0.01], [h1, b + 0.002, 0.004], [r0, b + 0.002, 0.004],
  ], w * 0.96, 0.006));
  if (L.vents !== 'none') {
    vents(f + 0.04, h1 - 0.055, b - hr * 0.42, hr * 0.44, w * 0.96, L.vents);
  }
  if (tale) put('bright', box(w * 1.0, 0.012, 0.03, 0, b - hr * 0.4, h1 - 0.01, 0.003));
  // The action and its bolt handle.
  put('steel', turned([[r0 + 0.004, 0], [r0 + 0.004, 0.012], [r0 + 0.012, 0.0165], [r1, 0.0175], [r1 + 0.004, 0.0165], [r1 + 0.004, 0]], { y: b + 0.006, n: 26 }));
  put('dark', side([[0.04, b + 0.004, 0.003], [0.11, b + 0.004, 0.003], [0.11, b + 0.016, 0.003], [0.04, b + 0.016, 0.003]], 0.006, 0.0002, { x: -0.0155 }));
  put('bright', rod([-0.014, b + 0.006, 0.014], [-0.05, b - 0.016, 0.004], 0.0036, 12));
  const knob = new THREE.SphereGeometry(0.0085, sides(16), sides(12));
  knob.translate(-0.053, b - 0.018, 0.003);
  put(future ? 'glow' : 'steel', knob);
  // A heavy barrel, fluted, free of the chassis.
  put('steel', turned([[r1, 0.0165], [r1 + 0.05, 0.0155], [r1 + 0.08, br * 1.25], [h1 + 0.05, br * 1.12], [m - 0.05, br], [m - 0.05, 0]], { n: 26 }));
  barrel(m - 0.052, m, br * 1.02);
  put('steel', turned([[m - 0.05, br], [m - 0.047, br * 1.55], [m - 0.012, br * 1.55], [m - 0.008, br * 1.1]], { n: 24 }));
  if (!flat) for (let i = 0; i < 6; i++) {
    const a = (i / 6) * PI * 2 + 0.3;
    put('dark', rod([cos(a) * br * 1.1, b + sin(a) * br * 1.1, r1 + 0.1], [cos(a) * br * 1.02, b + sin(a) * br * 1.02, m - 0.08], br * 0.14, 6));
  }
  if (future) strip(f + 0.03, h1 - 0.04, b - 0.006, 0.003, w * 0.96);
  pins(w * 0.96, [r0 + 0.018, b - 0.012], [k - 0.014, b - 0.02], [r1 + 0.02, b - 0.014]);
  grip({ long: 0.1, deep: 0.046 });
  trigger(0.047, 0.034, { long: k - 0.021 });
  rail(r0 + 0.016, r1 + 0.02, rt - 0.001);
  put('steel', box(0.016, 0.012, 0.028, 0, rt - 0.007, r0 + 0.03, 0.001), box(0.016, 0.012, 0.028, 0, rt - 0.007, r1 - 0.004, 0.001));
  if (!L.sighted) irons(m - 0.03, r0 + 0.04, rt + 0.005, { h: 0.012, foot: b + br * 1.3 });
  stub();
}

function shotgun() {
  const { b, r0, r1, rt, w, h1, m, br, mz, sy } = L;
  const low = b - br * 2.35;
  put('paint', side([
    [r0, sy - 0.018, 0.006], [r0 + 0.028, 0.034, 0.014], [0.08, 0.033, 0.01], [r1 - 0.006, low - br * 1.05, 0.006], [r1, low, 0.004], [r1, rt - 0.002, 0.004],
    [r0 + 0.05, rt, 0.012], [r0 + 0.012, rt - 0.012, 0.014], [r0, sy + 0.014, 0.008],
  ], w, 0.007));
  put('dark', side([[0.03, b - 0.004, 0.004], [0.105, b - 0.004, 0.004], [0.105, b + 0.013, 0.004], [0.03, b + 0.013, 0.004]], 0.0012, 0.0002, { x: -w / 2 }));
  put('bright', side([[0.034, b - 0.001, 0.003], [0.092, b - 0.001, 0.003], [0.092, b + 0.01, 0.003], [0.034, b + 0.01, 0.003]], 0.0022, 0.0006, { x: -w / 2 }));
  if (tale) for (const x of [-1, 1]) put('bright', side([[-0.03, 0.05, 0.008], [0.01, 0.045, 0.004], [0.09, 0.052, 0.01], [0.06, 0.062, 0.006], [-0.02, 0.064, 0.008]], 0.002, 0.0008, { x: (x * w) / 2 }));
  pins(w, [r0 + 0.03, 0.052], [0.0, 0.05, 0.003], [r1 - 0.016, 0.052]);
  // The barrel over its tube of shells, held together near the front.
  barrel(r1 - 0.004, m, br);
  put('steel', tube(r1 - 0.004, h1, br * 0.98, { y: low, n: 24 }));
  put('bright', turned([[h1 - 0.002, br * 1.08], [h1 + 0.012, br * 1.08], [h1 + 0.017, br * 0.7], [h1 + 0.017, 0]], { y: low, n: 24 }));
  put('steel', prism([[-br * 1.15, low - 0.004, 0.004], [br * 1.15, low - 0.004, 0.004], [br * 1.15, b + 0.004, 0.004], [-br * 1.15, b + 0.004, 0.004]], h1 - 0.034, h1 - 0.02, 0.002));
  // The pump: a sleeve with grooves to grip.
  const p0 = L.p0;
  const p1 = L.p1;
  const pr = br * 1.75;
  const line = [[p0, br], [p0, pr * 0.84], [p0 + 0.008, pr]];
  each(p0 + 0.014, p1 - 0.012, toy ? 0.026 : 0.014, (z, i, n) => {
    const h = ((p1 - p0 - 0.026) / n) * 0.5;
    line.push([z - h * 0.9, pr], [z - h * 0.55, pr * 0.86], [z + h * 0.55, pr * 0.86], [z + h * 0.9, pr]);
  });
  line.push([p1 - 0.008, pr], [p1, pr * 0.84], [p1, br]);
  put('trim', turned(line, { y: low - 0.002, n: 24 }));
  put('steel', box(0.004, 0.007, p0 - r1 + 0.03, br * 1.0, low + 0.004, (p0 + r1) / 2 - 0.01, 0.0008), box(0.004, 0.007, p0 - r1 + 0.03, -br * 1.0, low + 0.004, (p0 + r1) / 2 - 0.01, 0.0008));
  if (future) strip(r0 + 0.04, r1 - 0.02, b + 0.018, 0.0028, w);
  if (L.look2 === 'split' && !flat) {
    // A sleeve with holes round the barrel, against the heat.
    put('trim', turned([[r1 + 0.004, br * 1.02], [r1 + 0.004, br * 1.38], [p1 + 0.02, br * 1.38], [p1 + 0.02, br * 1.02]], { y: b + 0.001, n: 24 }));
    each(r1 + 0.018, p1 + 0.01, 0.022, (z) => put('dark', pin(z, b + br * 0.25, 0.0055, br * 2.8, 14)));
  }
  grip({ long: 0.1, deep: 0.046, role: 'trim' });
  trigger(0.046, 0.034, { long: 0.06 });
  rail(r0 + 0.05, r1 - 0.006, rt - 0.001);
  if (!L.sighted) {
    put('steel', box(0.005, 0.012, 0.014, 0, b + br + 0.004, m - 0.016, 0.001));
    const bead = new THREE.SphereGeometry(0.0036, sides(12), sides(8));
    bead.translate(0, b + br + 0.012, m - 0.016);
    put('glow', bead);
  }
  stub();
}

function launcher() {
  const { b, r0, r1, rt, w, h1, m, br, sy } = L;
  // One wide tube, collars round it, a cone behind.
  put('paint', turned([
    [r0 - 0.012, 0], [r0 - 0.012, br * 0.74], [r0 - 0.03, br * 0.8], [r0 - 0.02, br * 1.02], [r0 + 0.03, br * 1.06], [r0 + 0.04, br], [r1, br], [r1 + 0.006, br * 1.08], [r1 + 0.05, br * 1.08],
    [r1 + 0.056, br], [h1, br], [h1 + 0.008, br * 1.1], [m - 0.012, br * 1.16], [m, br * 1.1], [m, br * 0.8], [m - 0.09, br * 0.78], [m - 0.09, 0],
  ], { n: 40 }));
  put('dark', turned([[m - 0.092, 0], [m - 0.0885, br * 0.77], [m - 0.0885, 0]], { n: 32 }), tube(r0 - 0.015, r0 - 0.011, br * 0.735, { n: 32 }));
  put('trim', turned([[r1 + 0.09, br * 0.98], [r1 + 0.092, br * 1.05], [h1 - 0.05, br * 1.05], [h1 - 0.048, br * 0.98]], { n: 40 }));
  put('steel', ...[r0 + 0.035, r1 + 0.028, h1 - 0.012].map((z) => turned([[z - 0.006, br], [z - 0.005, br * 1.1], [z + 0.005, br * 1.1], [z + 0.006, br]], { n: 40 })));
  put(future ? 'glow' : 'accent', turned([[m - 0.03, br * 1.12], [m - 0.029, br * 1.165], [m - 0.02, br * 1.17], [m - 0.019, br * 1.13]], { n: 40 }));
  // The spine that carries the grip, the sight and the trigger.
  put('paint', side([[-0.045, 0.034, 0.008], [0.1, 0.034, 0.012], [0.13, b - br * 0.8, 0.01], [-0.06, b - br * 0.8, 0.01]], w, 0.005));
  put('steel', side([[r0 + 0.06, b + br * 0.9], [r1 + 0.02, b + br * 0.9], [r1 + 0.01, rt, 0.004], [r0 + 0.07, rt, 0.004]], 0.02, 0.002));
  if (future) for (const x of [-1, 1]) put('glow', box(0.003, 0.004, 0.12, x * br * 1.0, b, (r1 + h1) / 2 - 0.02, 0.0006));
  pins(w, [-0.03, 0.046], [0.09, 0.046]);
  // A front grip under the tube.
  const at = L.p0;
  put('steel', box(0.024, 0.014, 0.05, 0, b - br - 0.004, at, 0.003));
  const front = side([[at - 0.016, b - br - 0.006, 0.004], [at + 0.017, b - br - 0.006, 0.004], [at + 0.014, b - br - 0.09, 0.01], [at - 0.015, b - br - 0.09, 0.01]], 0.03, 0.007);
  put('trim', front);
  if (!flat) each(b - br - 0.08, b - br - 0.022, 0.0085, (y) => put('soft', box(0.0318, 0.0036, 0.026, 0, y, at, 0.001)));
  grip({ long: 0.1 });
  trigger(0.046, 0.034, { long: 0.06 });
  rail(r0 + 0.074, r1 + 0.006, rt - 0.001);
  if (!L.sighted) irons(r1, r0 + 0.085, rt + 0.005, { h: 0.026 });
  // The pad it rests on, below however thick a tube.
  const under = b - br * 1.02;
  const low = min(sy - 0.035, under - 0.018);
  put('soft', side([[r0 + 0.01, under], [r0 + 0.1, under], [r0 + 0.09, low, 0.014], [r0 + 0.03, low, 0.014]], w * 1.1, 0.008));
}

// ---- the small ones ----

function pistol() {
  const { b, r0, rt, w, h1, m, br, my } = L;
  const base = b - 0.0105;
  // The slide.
  put('paint', side([
    [r0, base, 0.002], [h1, base, 0.002], [h1, rt - 0.007, 0.004], [h1 - 0.012, rt, 0.004], [r0 + 0.006, rt, 0.003], [r0, rt - 0.006, 0.003],
  ], w, 0.0042));
  each(r0 + 0.008, r0 + 0.034, toy ? 0.009 : 0.0044, (z) => {
    const cut = box(w + 0.0008, (rt - base) * 0.72, toy ? 0.004 : 0.0017, 0, (rt + base) / 2 - 0.0015, z, 0);
    put('dark', cut);
  });
  if (L.vents !== 'none') each(h1 - 0.034, h1 - 0.014, 0.0044, (z) => put('dark', box(w + 0.0008, (rt - base) * 0.6, 0.0017, 0, (rt + base) / 2 - 0.002, z, 0)));
  put('dark', side([[0.012, rt - 0.012, 0.003], [0.046, rt - 0.012, 0.003], [0.046, rt - 0.0005, 0.001], [0.012, rt - 0.0005, 0.001]], w * 0.62, 0, { x: -w * 0.2 }));
  put('bright', side([[0.014, rt - 0.011, 0.002], [0.044, rt - 0.011, 0.002], [0.044, rt - 0.001, 0.001], [0.014, rt - 0.001, 0.001]], w * 0.6, 0.0006, { x: -w * 0.2 }));
  // The frame under it, with a rail ahead of the trigger.
  put('trim', side([
    [r0 + 0.004, base + 0.001], [r0 - 0.012, base - 0.004, 0.004], [r0 - 0.004, base - 0.012, 0.006], [-0.02, 0.022, 0.006], [0.02, 0.022, 0.006], [0.03, 0.034, 0.005],
    [h1 - 0.008, 0.034, 0.004], [h1 - 0.004, base + 0.001],
  ], w * 0.92, 0.003));
  grip({ y: 0.03, z: 0.001, long: 0.088, deep: 0.05, width: w * 1.02 });
  trigger(0.046, 0.036, { low: 0.031, long: 0.062, role: 'trim' });
  if (!toy) each(0.075, h1 - 0.012, 0.011, (z) => put('trim', box(w * 0.98, 0.006, 0.0055, 0, 0.037, z, 0.0008)));
  pins(w * 0.93, [0.018, 0.047, 0.0022], [0.052, 0.047, 0.0022]);
  put('steel', box(w * 0.99, 0.006, 0.018, 0, 0.046, -0.002, 0.0015));
  put('steel', box(w * 0.4, 0.012, 0.01, 0, b + 0.002, r0 - 0.004, 0.002));
  barrel(h1 - 0.01, m, br);
  if (m - h1 < 0.004) put('steel', turned([[h1 - 0.001, br * 1.3], [h1 + 0.0006, br * 1.3], [h1 + 0.0006, br * 0.9]], { n: 22 }));
  if (future) strip(0.052, h1 - 0.04, b + 0.001, 0.0026, w);
  if (!L.sighted) irons(h1 - 0.01, r0 + 0.012, rt - 0.0005, { h: 0.0062, w: 0.015 });
  // The magazine's foot shows below the grip.
  const lean = Math.tan((L.rake * PI) / 180);
  const foot = box(w * 1.0, 0.01, 0.05, 0, 0, 0, 0.003);
  foot.translate(0, my + 0.0015, 0.0005 - 0.088 * lean + 0.012 * lean);
  put('trim', foot);
}

function ray() {
  const { b, r0, rt, w, h1, m, br } = L;
  // A smooth body with fins, a glass chamber and a stack of rings to the front.
  const R = (rt - b) * 0.98;
  put('paint', turned([
    [r0 - 0.03, 0], [r0 - 0.028, R * 0.34], [r0 - 0.012, R * 0.72], [r0 + 0.02, R], [r0 + 0.07, R * 1.04], [L.c0 - 0.01, R * 0.92], [L.c0, R * 0.7], [L.c0, 0],
  ], { n: 36 }));
  put('bright', ...[r0 + 0.02, r0 + 0.066].map((z) => turned([[z - 0.004, R], [z - 0.002, R * 1.1], [z + 0.002, R * 1.1], [z + 0.004, R]], { n: 36 })));
  put('steel', turned([[L.c0 - 0.004, R * 0.7], [L.c0 - 0.002, R * 0.86], [L.c0 + 0.006, R * 0.86], [L.c0 + 0.007, R * 0.5]], { n: 32 }));
  put('glass', turned([[L.c0 + 0.004, R * 0.62], [L.c0 + 0.016, R * 0.76], [L.c1 - 0.016, R * 0.76], [L.c1 - 0.004, R * 0.62]], { n: 32 }));
  put('glow', turned([[L.c0 + 0.004, 0.001], [L.c0 + 0.008, R * 0.26], [(L.c0 + L.c1) / 2, R * 0.38], [L.c1 - 0.008, R * 0.26], [L.c1 - 0.004, 0.001]], { n: 20 }));
  each(L.c0 + 0.012, L.c1 - 0.012, 0.011, (z) => put('bright', turned([[z - 0.0014, R * 0.4], [z, R * 0.47], [z + 0.0014, R * 0.4]], { n: 24 })));
  put('paint', turned([[L.c1 - 0.007, R * 0.5], [L.c1 - 0.006, R * 0.88], [L.c1 + 0.006, R * 0.94], [L.c1 + 0.02, R * 0.72], [h1, br * 1.5], [h1, 0]], { n: 32 }));
  // Rings that shrink towards the tip.
  const n = toy ? 3 : 4;
  for (let i = 0; i < n; i++) {
    const z = h1 + ((i + 0.4) * (m - h1)) / (n + 0.6);
    const r = R * (0.86 - i * 0.13);
    put(i % 2 ? 'paint' : 'bright', turned([[z - 0.004, br], [z - 0.0028, r], [z + 0.0028, r], [z + 0.004, br]], { n: 32 }));
  }
  put('steel', tube(h1 - 0.004, m - 0.01, br, { n: 20 }));
  put('glow', turned([[m - 0.012, 0.001], [m - 0.012, br * 1.1], [m - 0.004, br * 1.35], [m + 0.004, br * 0.9], [m + 0.007, 0]], { n: 24 }));
  // Fins: one above, one either side.
  for (const a of [PI / 2, PI / 2 + 2.05, PI / 2 - 2.05]) {
    const fin = side([[r0 - 0.034, R * 0.9, 0.006], [r0 + 0.01, R * 0.86], [r0 + 0.052, R * 0.98], [r0 + 0.02, R * 1.38, 0.01], [r0 - 0.03, R * 1.62, 0.006]], 0.007, 0.0024);
    fin.rotateZ(a - PI / 2);
    fin.translate(0, b, 0);
    if (a !== PI / 2 || !L.sighted) put('trim', fin);
  }
  put('paint', side([[-0.03, 0.03, 0.008], [0.03, 0.03, 0.01], [0.075, b - R * 0.7, 0.01], [-0.05, b - R * 0.7, 0.01]], w * 0.8, 0.006));
  put('steel', side([[L.s0, b + R * 0.86], [L.s1, b + R * 0.86], [L.s1 - 0.004, rt + 0.004, 0.003], [L.s0 + 0.004, rt + 0.004, 0.003]], 0.016, 0.002));
  rail(L.s0 + 0.002, L.s1 - 0.002, rt + 0.003);
  put('accent', pin(0.0, 0.046, 0.0055, w * 0.84, 18));
  grip({ y: 0.032, long: 0.094, deep: 0.044 });
  trigger(0.046, 0.033, { long: 0.056 });
}

function foam() {
  const { b, r0, r1, rt, w, h1, hr, m, br, mz, ml, my } = L;
  const f = mz + ml / 2;
  const k = mz - ml / 2;
  // Two bright shells screwed together, thick and round.
  put('paint', side([
    [r0, b - 0.028, 0.014], [r0 + 0.028, 0.036, 0.016], [k - 0.006, 0.034, 0.008], [k - 0.004, my, 0.006], [f + 0.006, my, 0.006], [f + 0.014, 0.036, 0.014],
    [h1 - 0.03, b - hr, 0.02], [h1, b - hr * 0.3, 0.012], [h1, rt - 0.02, 0.014], [h1 - 0.04, rt, 0.016], [0.02, rt, 0.012], [r0 + 0.02, rt - 0.008, 0.02], [r0 - 0.004, rt - 0.03, 0.016],
  ], w, 0.006));
  put('trim', side([
    [f + 0.03, b - hr * 0.72, 0.012], [h1 - 0.045, b - hr * 0.72, 0.014], [h1 - 0.026, b + 0.004, 0.012], [0.06, b + 0.016, 0.012], [0.05, b - 0.008, 0.01], [f + 0.016, b - 0.012, 0.012],
  ], w + 0.006, 0.003));
  // The slide you pull to load it.
  put('accent', side([[r0 + 0.04, rt - 0.006, 0.004], [0.13, rt - 0.006, 0.004], [0.12, rt + 0.016, 0.008], [r0 + 0.052, rt + 0.016, 0.008]], w * 0.62, 0.004));
  each(r0 + 0.06, r0 + 0.12, 0.014, (z) => put('trim', box(w * 0.68, 0.014, 0.006, 0, rt + 0.006, z, 0.002)));
  // A window that shows the next one waiting.
  put('dark', side([[0.045, b + 0.021, 0.006], [0.115, b + 0.021, 0.006], [0.115, b + 0.034, 0.006], [0.045, b + 0.034, 0.006]], w + 0.001, 0.0003));
  put('accent', side([[0.05, b + 0.0235, 0.004], [0.1, b + 0.0235, 0.004], [0.1, b + 0.0315, 0.004], [0.05, b + 0.0315, 0.004]], w + 0.002, 0.0006));
  pins(w, [r0 + 0.03, 0.06], [k - 0.014, 0.05], [f + 0.03, 0.048], [h1 - 0.03, rt - 0.022], [0.0, rt - 0.02]);
  // A fat muzzle in the colour that says it is a toy.
  put('accent', turned([[h1 - 0.012, br * 0.9], [h1 - 0.01, br * 1.5], [m - 0.016, br * 1.45], [m - 0.012, br * 1.7], [m - 0.002, br * 1.7], [m, br * 1.55], [m, br], [m - 0.05, br * 0.95], [m - 0.05, 0]], { n: 32 }));
  put('dark', tube(m - 0.052, m - 0.048, br * 0.94, { n: 24 }));
  grip({ long: 0.1, deep: 0.046, width: 0.034 });
  trigger(0.05, 0.036, { long: k - 0.014 > 0.05 ? k - 0.018 : 0.052 });
  rail(0.14, h1 - 0.05, rt - 0.001, 1, 0.024);
  rail(f + 0.05, h1 - 0.045, b - hr + 0.001, -1, 0.024);
  if (!L.sighted) irons(h1 - 0.05, 0.15, rt + 0.008, { h: 0.012 });
  stub();
}

function crossbow() {
  const { b, r0, r1, rt, w, h1, m, sy } = L;
  // The tiller: one long piece of wood with a groove along its top.
  put('paint', side([
    [r0, sy - 0.016, 0.008], [r0 + 0.03, 0.036, 0.016], [0.09, 0.036, 0.02], [0.15, b - 0.026, 0.03], [h1 - 0.02, b - 0.024, 0.01], [h1, b - 0.012, 0.006], [h1, b - 0.002, 0.004],
    [0.05, b, 0.01], [r0 + 0.04, b + 0.006, 0.02], [r0, sy + 0.016, 0.008],
  ], w, 0.006));
  put('dark', box(0.006, 0.003, h1 - 0.06, 0, b - 0.0008, (h1 + 0.06) / 2, 0));
  put('bright', side([[h1 - 0.05, b - 0.03, 0.004], [h1 + 0.008, b - 0.02, 0.004], [h1 + 0.008, b + 0.006, 0.004], [h1 - 0.05, b + 0.002, 0.003]], w * 1.12, 0.003));
  put('bright', side([[0.03, b - 0.02, 0.004], [0.07, b - 0.02, 0.004], [0.07, b + 0.003, 0.004], [0.03, b + 0.003, 0.004]], w * 1.08, 0.003), box(w * 1.06, 0.008, 0.012, 0, b - 0.012, 0.15, 0.002));
  // The nut that holds the string, and the limbs, bent back.
  put('steel', pin(0.052, b + 0.002, 0.009, 0.014, 18));
  const reach = L.reach;
  const back = L.bend;
  const zl = h1 - 0.024;
  const limb = (t) => new THREE.Vector3(t * reach, b - 0.008 + Math.abs(t) ** 2 * 0.004, zl - back * t * t + (Math.abs(t) > 0.86 ? (Math.abs(t) - 0.86) * back * 1.5 : 0));
  const n = flat ? 6 : 14;
  for (const s of [-1, 1]) {
    for (let i = 0; i < n; i++) {
      const a = limb((s * i) / n);
      const c = limb((s * (i + 1)) / n);
      const thick = 0.0125 * (1 - 0.55 * ((i + 0.5) / n));
      const piece = new THREE.BoxGeometry(a.distanceTo(c) * 1.04, thick * 2.1, thick);
      piece.applyQuaternion(new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(1, 0, 0), c.clone().sub(a).normalize()));
      piece.translate(...a.clone().add(c).multiplyScalar(0.5).toArray());
      put(tale || L.look2 === 'split' ? 'trim' : 'steel', piece);
    }
    const tip = limb(s);
    const cap = new THREE.SphereGeometry(0.0075, sides(14), sides(10));
    cap.translate(tip.x, tip.y, tip.z);
    put('bright', cap);
    put('soft', rod([tip.x, tip.y, tip.z], [s * 0.006, b + 0.006, 0.056], 0.0016, 6));
  }
  each(0, 1, 0.2, (t) => put('soft', tube(zl - 0.02 + t * 0.026, zl - 0.017 + t * 0.026, 0.0165, { y: b - 0.008, n: 16 })));
  // A bolt lying ready, and the stirrup you put your foot in.
  put('soft', tube(0.066, m - 0.02, 0.0036, { y: b + 0.0045, n: 10 }));
  put('steel', turned([[m - 0.022, 0.0036], [m - 0.018, 0.0072], [m + 0.012, 0.0004]], { y: b + 0.0045, n: 8 }));
  for (const a of [0.5, 2.6, 4.7]) {
    const vane = side([[0.07, 0.003], [0.115, 0.003], [0.1, 0.014, 0.003], [0.074, 0.014, 0.004]], 0.0014, 0.0003);
    vane.rotateZ(a);
    vane.translate(0, b + 0.0045, 0);
    put('accent', vane);
  }
  const loop = new THREE.TorusGeometry(0.036, 0.0038, sides(10), sides(28), PI);
  loop.scale(1, 1.15, 1);
  loop.rotateX(PI / 2);
  loop.translate(0, b - 0.012, h1 + 0.004);
  put('steel', loop);
  pins(w, [r0 + 0.03, sy], [0.11, 0.054]);
  grip({ long: 0.098, deep: 0.044 });
  trigger(0.047, 0.036, { long: 0.06 });
  put('steel', box(0.014, rt - b, 0.07, 0, (rt + b) / 2, -0.03, 0.002));
  rail(r0 + 0.02, 0.02, rt - 0.001);
  if (!L.sighted) irons(0.012, r0 + 0.03, rt + 0.005, { h: 0.014 });
  if (future) strip(0.17, h1 - 0.08, b - 0.013, 0.003, w);
  stub();
}

// ---- parts: each starts where it is fitted ----

const clamp = (long, up = 1, width = 0.026) => {
  put('steel', box(width, 0.011, long, 0, up * 0.0035, 0, 0.002));
  put('bright', pin(long * 0.22, up * 0.002, 0.0036, width + 0.006, 12), pin(-long * 0.22, up * 0.002, 0.0036, width + 0.006, 12));
};

const parts = {
  dot() {
    const s = L.size;
    clamp(0.045 * s);
    const h = 0.032 * s;
    put('paint', side([[-0.026 * s, 0.006], [0.026 * s, 0.006], [0.03 * s, 0.014 * s, 0.003], [-0.03 * s, 0.014 * s, 0.003]], 0.027 * s, 0.003, { wall: 0.007 * s }));
    // An open frame, its glass, and the dot in the middle of it.
    const a = 0.0155 * s;
    const frame = (k) => [[-a * k, h * 0.42 - a * (k - 1)], [a * k, h * 0.42 - a * (k - 1)], [a * k, h * 1.42 + a * (k - 1), 0.007 * s], [-a * k, h * 1.42 + a * (k - 1), 0.007 * s]];
    const hood = trace(new THREE.Shape(), frame(1.24));
    hood.holes.push(trace(new THREE.Path(), frame(1)));
    const g = new THREE.ExtrudeGeometry(hood, { depth: 0.018 * s, bevelEnabled: true, bevelThickness: 0.0014, bevelSize: 0.0012, bevelOffset: -0.0012, bevelSegments: flat ? 1 : 2, curveSegments: flat ? 2 : 6 });
    g.translate(0, 0, -0.004 * s);
    put('paint', g);
    put('glass', prism(frame(0.99), 0.012 * s, 0.0132 * s, 0));
    const dot = new THREE.SphereGeometry(0.0013 * s, 10, 8);
    dot.translate(0, h * 0.92, 0.0112 * s);
    put('glow', dot);
    put('steel', pin(-0.014 * s, 0.0115 * s, 0.0052 * s, 0.036 * s, 18));
  },
  scope() {
    const s = L.size;
    const y = 0.036 * s;
    const long = 0.13 * s * L.length;
    const r = 0.0135 * s;
    put('paint', turned([
      [-long, r * 1.2], [-long + 0.002, r * 1.42], [-long * 0.72, r * 1.45], [-long * 0.62, r * 1.02], [-long * 0.18, r], [-long * 0.17, r * 1.2], [long * 0.17, r * 1.2], [long * 0.18, r],
      [long * 0.42, r], [long * 0.62, r * 1.7], [long * 0.98, r * 1.75], [long, r * 1.66], [long, r * 1.5], [long * 0.92, r * 1.46], [long * 0.92, 0],
    ], { y, n: 34 }));
    put('dark', turned([[-long + 0.008, 0], [-long + 0.008, r * 1.18], [-long, r * 1.2]].reverse(), { y, n: 30 }));
    put('glass', turned([[long * 0.93, r * 1.44], [long * 0.95, r * 0.8], [long * 0.957, 0.0001]], { y, n: 30 }));
    put('glow', turned([[long * 0.925, r * 1.2], [long * 0.93, r * 0.4], [long * 0.93, 0.0001]], { y, n: 30 }));
    put('soft', ...[-0.92, -0.84, -0.76].map((k) => turned([[long * k - 0.002, r * 1.42], [long * k, r * 1.56], [long * k + 0.002, r * 1.42]], { y, n: 30 })));
    // The knobs, above and to the side.
    const knob = (turn) => {
      const g = new THREE.CylinderGeometry(r * 0.72, r * 0.78, r * 1.1, sides(20));
      const cap = new THREE.CylinderGeometry(r * 0.58, r * 0.72, r * 0.25, sides(20));
      g.translate(0, r * 1.6, 0);
      cap.translate(0, r * 2.24, 0);
      for (const k of [g, cap]) {
        k.rotateZ(turn);
        k.translate(0, y, 0);
      }
      put('steel', g);
      put('bright', cap);
    };
    knob(0);
    knob(PI / 2);
    for (const z of [-long * 0.4, long * 0.32]) {
      put('steel', turned([[z - 0.007, r * 0.98], [z - 0.006, r * 1.22], [z + 0.006, r * 1.22], [z + 0.007, r * 0.98]], { y, n: 30 }));
      put('steel', box(0.018 * s, y - r * 0.8, 0.013, 0, (y - r * 0.8) / 2, z, 0.002), box(0.028, 0.009, 0.018, 0, 0.0035, z, 0.002));
      put('bright', pin(z, 0.002, 0.0036, 0.034, 12));
    }
  },
  ring() {
    const s = L.size;
    clamp(0.034 * s);
    const y = 0.03 * s;
    const g = new THREE.TorusGeometry(0.0155 * s, 0.0024 * s, sides(12), sides(34));
    g.translate(0, y, 0);
    put('paint', g);
    put('steel', box(0.012 * s, y - 0.016 * s, 0.012 * s, 0, (y - 0.014 * s) / 2, 0, 0.002));
    for (const a of [0, PI / 2, PI, -PI / 2]) {
      put('steel', rod([cos(a) * 0.0148 * s, y + sin(a) * 0.0148 * s, 0], [cos(a) * 0.006 * s, y + sin(a) * 0.006 * s, 0], 0.0008 * s, 6));
    }
    const dot = new THREE.SphereGeometry(0.0015 * s, 10, 8);
    dot.translate(0, y, 0);
    put('glow', dot);
  },
  quiet() {
    const r = 0.0185 * L.size;
    const long = 0.17 * L.length * L.size;
    const line = [[-0.012, r * 0.62], [-0.01, r * 0.8], [0.008, r * 0.82], [0.012, r]];
    for (let i = 0; i < 4; i++) {
      const z = long * (0.62 + i * 0.075);
      line.push([z - 0.004, r], [z - 0.003, r * 0.93], [z + 0.003, r * 0.93], [z + 0.004, r]);
    }
    line.push([long - 0.003, r], [long, r * 0.88], [long, r * 0.4], [long - 0.02, r * 0.38], [long - 0.02, 0]);
    put('paint', turned(line, { y: 0, n: 32 }));
    put('dark', tube(long - 0.022, long - 0.0196, r * 0.39, { y: 0, n: 18 }));
    if (future) put('glow', turned([[long * 0.3, r * 0.99], [long * 0.302, r * 1.03], [long * 0.34, r * 1.03], [long * 0.342, r * 0.99]], { y: 0, n: 32 }));
  },
  brake() {
    const r = 0.0165 * L.size;
    const long = 0.062 * L.length * L.size;
    put('paint', turned([[-0.01, r * 0.6], [-0.008, r * 0.86], [0.006, r * 0.9], [0.01, r], [long - 0.003, r * 1.02], [long, r * 0.92], [long, r * 0.45], [long - 0.012, r * 0.42], [long - 0.012, 0]], { y: 0, n: flat ? 24 : 8, roll: PI / 8 }));
    put('dark', tube(long - 0.0135, long - 0.0116, r * 0.43, { y: 0, n: 16 }));
    for (let i = 0; i < 3; i++) {
      const z = long * (0.34 + i * 0.22);
      put(future ? 'glow' : 'dark', side([[z - long * 0.06, -r * 0.55, 0.002], [z + long * 0.05, -r * 0.55, 0.002], [z + long * 0.07, r * 0.6, 0.002], [z - long * 0.04, r * 0.6, 0.002]], r * 2.06, 0.0002));
    }
  },
  flare() {
    const r = 0.017 * L.size;
    const long = 0.09 * L.length * L.size;
    put('paint', turned([[-0.01, r * 0.6], [-0.008, r * 0.85], [long * 0.35, r * 0.9], [long * 0.7, r * 1.25], [long, r * 2.05], [long + 0.003, r * 1.98], [long, r * 1.8], [long * 0.72, r * 1.02], [long * 0.4, r * 0.62], [long * 0.4, 0]], { y: 0, n: 34 }));
    put('bright', turned([[long * 0.3, r * 0.86], [long * 0.31, r * 1.05], [long * 0.36, r * 1.05], [long * 0.37, r * 0.86]], { y: 0, n: 34 }));
    put('dark', tube(long * 0.4 - 0.001, long * 0.4 + 0.001, r * 0.6, { y: 0, n: 20 }));
  },
  long_barrel() {
    const r = 0.0125 * L.size;
    const long = 0.16 * L.length * L.size;
    put('steel', bored(-0.012, long, r, r * 0.5, 0.03, { y: 0, n: 26 }));
    put('dark', tube(long - 0.032, long - 0.0296, r * 0.52, { y: 0, n: 16 }));
    put('paint', turned([[0.0, r], [0.002, r * 1.35], [long * 0.55, r * 1.35], [long * 0.56, r]], { y: 0, n: 26 }));
    each(0.012, long * 0.52, 0.02, (z) => put(future ? 'glow' : 'dark', pin(z, 0, r * 0.42, r * 2.76, 14)));
    put('steel', turned([[long - 0.03, r], [long - 0.028, r * 1.25], [long - 0.006, r * 1.25], [long - 0.004, r]], { y: 0, n: 26 }));
  },
  foregrip() {
    const s = L.size;
    const h = 0.085 * s;
    clamp(0.044 * s, -1);
    put('paint', side([[-0.017 * s, -0.006], [0.018 * s, -0.006], [0.0135 * s, -0.02 * s, 0.008], [0.0155 * s, -h * 0.55, 0.02], [0.0135 * s, -h, 0.007], [-0.014 * s, -h, 0.007], [-0.0155 * s, -h * 0.55, 0.02], [-0.013 * s, -0.02 * s, 0.008]], 0.029 * s, 0.008));
    if (!flat) each(-h * 0.88, -0.026 * s, 0.0085 * s, (y) => put('soft', box(0.0304 * s, 0.0036 * s, 0.0312 * s, 0, y, 0, 0.0055)));
    put('steel', box(0.024 * s, 0.005, 0.022 * s, 0, -h - 0.0005, 0, 0.002));
  },
  angled() {
    const s = L.size;
    put('steel', box(0.026, 0.011, 0.088 * s, 0, -0.0035, 0, 0.002));
    put('paint', side([[-0.046 * s, -0.007], [0.05 * s, -0.007], [0.052 * s, -0.013 * s, 0.004], [0.012 * s, -0.024 * s, 0.016], [-0.032 * s, -0.05 * s, 0.01], [-0.048 * s, -0.046 * s, 0.008], [-0.05 * s, -0.02 * s, 0.01]], 0.028 * s, 0.006, { wall: 0.011 * s }));
    // Ridges along the slope the hand pulls against.
    const slope = (z) => (z < 0.012 ? -0.024 + (z - 0.012) * 0.59 : -0.024 + (z - 0.012) * 0.275);
    if (!flat) each(-0.024, 0.042, 0.0095, (z) => {
      const ridge = box(0.0288 * s, 0.0032 * s, 0.0045 * s, 0, 0, 0, 0.0012);
      ridge.rotateX(-Math.atan(z < 0.012 ? 0.59 : 0.275));
      ridge.translate(0, slope(z) * s, z * s);
      put('soft', ridge);
    });
  },
  legs() {
    const s = L.size;
    clamp(0.036 * s, -1);
    put('paint', box(0.032 * s, 0.016 * s, 0.026 * s, 0, -0.014 * s, 0, 0.004));
    for (const x of [-1, 1]) {
      const a = [x * 0.013 * s, -0.018 * s, 0];
      const k = [x * 0.05 * s, -0.1 * s * L.length, 0.012 * s];
      const e = [x * 0.075 * s, -0.17 * s * L.length, 0.02 * s];
      put('steel', rod(a, k, 0.0055 * s, 14), rod(k, e, 0.0036 * s, 12));
      put('paint', rod([k[0] - x * 0.004 * s, k[1] + 0.012 * s, k[2] - 0.0015 * s], [k[0] + x * 0.0015 * s, k[1] - 0.004 * s, k[2]], 0.0074 * s, 14));
      const foot = new THREE.SphereGeometry(0.0085 * s, sides(16), sides(10));
      foot.scale(1, 0.7, 1.2);
      foot.translate(...e);
      put('soft', foot);
    }
  },
  light() {
    const s = L.size;
    const up = L.up ?? -1;
    clamp(0.034 * s, up);
    const y = up * 0.021 * s;
    const r = 0.0112 * s;
    put('paint', turned([[-0.04 * s, 0], [-0.04 * s, r * 0.82], [-0.037 * s, r * 0.95], [0.012 * s, r * 0.95], [0.018 * s, r * 1.28], [0.036 * s, r * 1.34], [0.039 * s, r * 1.22], [0.039 * s, r * 1.02], [0.031 * s, r * 0.96], [0.031 * s, 0]], { y, n: 28 }));
    put('glow', turned([[0.0318 * s, r * 0.95], [0.035 * s, r * 0.6], [0.0362 * s, 0.0001]], { y, n: 24 }));
    if (!flat) each(-0.033 * s, 0.006 * s, 0.006 * s, (z) => put('soft', turned([[z - 0.0016 * s, r * 0.94], [z - 0.001 * s, r * 1.05], [z + 0.001 * s, r * 1.05], [z + 0.0016 * s, r * 0.94]], { y, n: 28 })));
  },
  box_mag() {
    const s = L.size;
    const h = 0.135 * s * L.length;
    const d = 0.058 * s;
    const bend = L.bend ?? 0.03;
    // A curved box: rows of an outline that swings forward as it goes down.
    const at = (t) => bend * t * t * s;
    const n = flat ? 4 : 10;
    const front = [];
    const back = [];
    for (let i = 0; i <= n; i++) {
      const t = i / n;
      const y = 0.022 * s - t * (h + 0.022 * s);
      front.push([d / 2 + at(t), y - at(t) * 0.12]);
      back.unshift([-d / 2 + at(t), y - at(t) * 0.32]);
    }
    put('paint', side([...back, ...front], 0.024 * s, 0.003));
    if (!toy) for (let i = 2; i < n; i += flat ? 1 : 2) {
      const t = (i + 0.4) / n;
      const y = 0.022 * s - t * (h + 0.022 * s);
      const rib = box(0.0262 * s, 0.0045 * s, d * 0.8, 0, 0, 0, 0.0014);
      rib.rotateX((-at(t) * 3.45) / s);
      rib.translate(0, y - at(t) * 0.22, at(t));
      put('paint', rib);
    }
    const foot = box(0.029 * s, 0.01 * s, d * 1.1, 0, 0, 0, 0.003);
    foot.rotateX(-bend * 3.45);
    foot.translate(0, -h - 0.002 - bend * 0.22 * s, at(1));
    put('trim', foot);
    put('bright', tube(-d * 0.42, d * 0.36, 0.0052 * s, { y: 0.024 * s, n: 14 }));
    if (toy || future) put(future ? 'glow' : 'accent', side([[-d * 0.1 + at(0.4), -h * 0.2, 0.004], [d * 0.12 + at(0.4), -h * 0.2, 0.004], [d * 0.14 + at(0.8), -h * 0.74, 0.004], [-d * 0.08 + at(0.8), -h * 0.74, 0.004]], 0.0252 * s, 0.0004));
  },
  drum() {
    const s = L.size;
    const r = 0.056 * s * Math.sqrt(L.length);
    put('trim', side([[-0.027 * s, 0.022 * s], [0.027 * s, 0.022 * s], [0.027 * s, -0.03 * s, 0.004], [-0.027 * s, -0.03 * s, 0.004]], 0.024 * s, 0.003));
    const y = -0.022 * s - r;
    const can = new THREE.CylinderGeometry(r, r, 0.052 * s, sides(44));
    can.rotateZ(PI / 2);
    can.translate(0, y, 0.004);
    const rim = (x) => {
      const g = new THREE.TorusGeometry(r * 0.985, 0.0036 * s, sides(10), sides(44));
      g.rotateY(PI / 2);
      g.translate(x * 0.026 * s, y, 0.004);
      return g;
    };
    put('paint', can, rim(1), rim(-1));
    for (const x of [-1, 1]) {
      for (let i = 0; i < (flat ? 4 : 8); i++) {
        const a = (i / (flat ? 4 : 8)) * PI * 2;
        put('paint', rod([x * 0.0265 * s, y + cos(a) * r * 0.34, 0.004 + sin(a) * r * 0.34], [x * 0.0265 * s, y + cos(a) * r * 0.86, 0.004 + sin(a) * r * 0.86], 0.0028 * s, 8));
      }
      const hub = new THREE.CylinderGeometry(r * 0.24, r * 0.28, 0.008 * s, sides(24));
      hub.rotateZ((-x * PI) / 2);
      hub.translate(x * 0.029 * s, y, 0.004);
      put(future ? 'glow' : 'bright', hub);
    }
  },
  cell() {
    const s = L.size;
    const h = 0.085 * s * L.length;
    put('steel', side([[-0.026 * s, 0.016 * s], [0.026 * s, 0.016 * s], [0.026 * s, -0.008 * s, 0.003], [-0.026 * s, -0.008 * s, 0.003]], 0.024 * s, 0.003));
    const g = new THREE.CylinderGeometry(0.0165 * s, 0.0165 * s, h * 0.72, sides(26));
    g.translate(0, -h * 0.45, 0);
    put('glow', g);
    const cap = (y, k) => {
      const c = new THREE.CylinderGeometry(0.021 * s * k, 0.021 * s, 0.013 * s, sides(26));
      c.translate(0, y, 0);
      return c;
    };
    put('paint', cap(-0.012 * s, 1), cap(-h * 0.88, 1), cap(-h * 0.96, 0.7));
    for (let i = 0; i < 4; i++) {
      const a = (i / 4) * PI * 2 + PI / 4;
      put('paint', rod([cos(a) * 0.0185 * s, -0.01 * s, sin(a) * 0.0185 * s], [cos(a) * 0.0185 * s, -h * 0.86, sin(a) * 0.0185 * s], 0.0028 * s, 8));
    }
  },
  stock() {
    const s = L.size;
    const long = 0.215 * s * L.length;
    // Thin and short enough to end inside the stock, whatever its size.
    put('steel', tube(-0.03 * s, 0.002, 0.0145 * min(1, s), { y: 0, n: 22 }));
    if (tale || L.look2 === 'plain') {
      put('paint', side([[0.0, 0.017 * s, 0.006], [0.0, -0.018 * s, 0.008], [-long * 0.35, -0.028 * s, 0.03], [-long, -0.092 * s, 0.012], [-long - 0.004, 0.012 * s, 0.01], [-long * 0.6, 0.017 * s, 0.03]], 0.036 * s, 0.01));
    } else {
      put('paint', side([[-0.02 * s, 0.018 * s, 0.006], [-0.02 * s, -0.018 * s, 0.006], [-long * 0.42, -0.026 * s, 0.012], [-long * 0.74, -0.086 * s, 0.014], [-long, -0.09 * s, 0.006], [-long, 0.02 * s, 0.006]], 0.034 * s, 0.006, { holes: [[[-long * 0.55, -0.021 * s, 0.008], [-long * 0.86, -0.021 * s, 0.006], [-long * 0.86, -0.068 * s, 0.008], [-long * 0.76, -0.066 * s, 0.01]]] }));
      put('trim', side([[-long * 0.3, 0.014 * s, 0.004], [-long * 0.92, 0.016 * s, 0.004], [-long * 0.9, 0.029 * s, 0.008], [-long * 0.36, 0.027 * s, 0.01]], 0.031 * s, 0.006));
      if (future) strip(-long * 0.5, -long * 0.1, 0, 0.0028, 0.034 * s);
      pins(0.034 * s, [-long * 0.2, -0.008 * s]);
    }
    put('soft', side([[-long + 0.001, 0.021 * s, 0.006], [-long + 0.001, -0.093 * s, 0.006], [-long - 0.015 * s, -0.096 * s, 0.008], [-long - 0.017 * s, 0.02 * s, 0.008]], 0.037 * s, 0.006));
  },
  frame_stock() {
    const s = L.size;
    const long = 0.2 * s * L.length;
    const r = 0.0056 * s;
    put('steel', tube(-0.019 * s, 0.002, 0.0145 * min(1, s), { y: 0, n: 22 }));
    put('paint', box(0.034 * s, 0.03 * s, 0.02 * s, 0, 0, -0.026 * s, 0.005));
    put('steel', rod([0, 0.006 * s, -0.03 * s], [0, 0.009 * s, -long], r, 14), rod([0, -0.009 * s, -0.03 * s], [0, -0.03 * s, -long * 0.45], r, 14), rod([0, -0.03 * s, -long * 0.45], [0, -0.072 * s, -long], r, 14), rod([0, 0.009 * s, -long * 0.62], [0, -0.044 * s, -long * 0.66], r * 0.8, 12));
    put('paint', side([[-long + 0.004, 0.022 * s, 0.006], [-long + 0.004, -0.086 * s, 0.006], [-long - 0.012 * s, -0.09 * s, 0.008], [-long - 0.014 * s, 0.021 * s, 0.008]], 0.03 * s, 0.005));
    put('soft', side([[-long - 0.009 * s, 0.017 * s, 0.005], [-long - 0.009 * s, -0.082 * s, 0.005], [-long - 0.018 * s, -0.082 * s, 0.006], [-long - 0.019 * s, 0.016 * s, 0.006]], 0.0315 * s, 0.004));
    if (!flat) put('soft', rod([0, 0.0068 * s, -long * 0.3], [0, 0.0086 * s, -long * 0.9], r * 1.75, 14));
  },
  charm() {
    // A little star on a chain, for luck.
    const s = L.size;
    const n = 4;
    for (let i = 0; i < n; i++) {
      const link = new THREE.TorusGeometry(0.0042 * s, 0.0011 * s, sides(8), sides(16));
      if (i % 2) link.rotateY(PI / 2);
      link.scale(0.75, 1.2, 0.75);
      link.translate(0, -0.004 * s - i * 0.0078 * s, 0);
      put('bright', link);
    }
    const shape = new THREE.Shape();
    for (let i = 0; i < 10; i++) {
      const a = (i / 10) * PI * 2 + PI / 2;
      const r = (i % 2 ? 0.0066 : 0.0145) * s;
      if (i) shape.lineTo(cos(a) * r, sin(a) * r);
      else shape.moveTo(cos(a) * r, sin(a) * r);
    }
    const g = new THREE.ExtrudeGeometry(shape, { depth: 0.003 * s, bevelEnabled: true, bevelThickness: 0.0022 * s, bevelSize: 0.0022 * s, bevelSegments: flat ? 1 : 4 });
    g.translate(0, -0.048 * s, -0.0015 * s);
    put('paint', g);
  },
};

// A tongue of fire: `long` from the origin, fattest a fifth of the way along,
// leant off the way ahead by `lean` and turned about it by `roll`.
function tongue(role, long, r, lean = 0, roll = 0) {
  const g = turned([[-long * 0.12, 0], [long * 0.03, r * 0.72], [long * 0.2, r], [long * 0.58, r * 0.56], [long, 0]], { y: 0, n: 12 });
  g.rotateX(-lean);
  g.rotateZ(roll);
  put(role, g);
}

// Things that are nothing to hold. A bench rests on the ground at the origin
// with its front along +Z.
const things = {
  // What a shot throws out at the muzzle, seen for an instant: a white-hot heart
  // with tongues of fire round it. The muzzle is at the origin.
  flash() {
    const wild = (i) => { const n = sin(L.seed * 12.99 + i * 78.23) * 43758.55; return n - Math.floor(n); };
    if (L.style === 'pixel') {
      // Blocks in steps: a heart, arms up, down and across, and one ahead.
      put('hot', box(0.075, 0.075, 0.09, 0, 0, 0, 0), box(0.14, 0.034, 0.05, 0, 0, -0.004, 0), box(0.034, 0.14, 0.05, 0, 0, -0.004, 0), box(0.045, 0.045, 0.12, 0, 0, 0.1, 0));
      put('glow', box(0.115, 0.115, 0.05, 0, 0, 0.012, 0), box(0.23, 0.05, 0.04, 0, 0, 0.008, 0), box(0.05, 0.23, 0.04, 0, 0, 0.008, 0), box(0.03, 0.03, 0.1, 0, 0, 0.2, 0));
      for (const [x, y] of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) put('glow', box(0.03, 0.03, 0.03, x * 0.085, y * 0.085, 0, 0));
    } else if (future || L.energy) {
      // A lance of light through two rings, the second wider and fainter.
      tongue('hot', 0.34, 0.026);
      for (let i = 0; i < 3; i++) tongue('glow', 0.17, 0.012, 1.1, (i / 3) * PI * 2 + wild(0) * 2);
      for (const [z, r, thick] of [[0.02, 0.06, 0.008], [0.09, 0.085, 0.004]]) {
        const ring = new THREE.TorusGeometry(r, thick, sides(10), sides(48));
        ring.translate(0, 0, z);
        put('glow', ring);
      }
    } else if (toy || tale) {
      // A comic star: fat points all round, long and short by turns.
      const points = tale ? 10 : 8;
      tongue('hot', 0.2, 0.05);
      for (let i = 0; i < points; i++) tongue(i % 2 ? 'hot' : 'glow', i % 2 ? 0.1 : 0.17, tale ? 0.022 : 0.032, 1.32, (i / points) * PI * 2 + 0.2);
    } else {
      // Gas let out at the muzzle: a long tongue ahead, a few beside it, and
      // short ragged ones to the sides.
      tongue('hot', 0.3, 0.03);
      const beside = 4;
      const round = 6;
      for (let i = 0; i < beside; i++) tongue('glow', 0.16 + wild(i) * 0.08, 0.02, 0.3 + wild(i + 9) * 0.16, ((i + wild(i + 20) * 0.6) / beside) * PI * 2);
      for (let i = 0; i < round; i++) tongue(i % 3 ? 'glow' : 'hot', 0.075 + wild(i + 30) * 0.075, 0.0125, 0.95 + wild(i + 40) * 0.5, ((i + wild(i + 50) * 0.7) / round) * PI * 2);
    }
  },
  // A workbench a grown player stands at, with a board of tools behind it.
  bench() {
    const w = 1.56;
    const d = 0.7;
    const h = 0.93;
    const thick = toy ? 0.085 : tale ? 0.07 : 0.05;
    const leg = toy ? 0.11 : tale ? 0.09 : 0.06;
    const legs = tale || flat ? 'timber' : future || toy ? 'paint' : 'steel';
    put('timber', box(w, thick, d, 0, h - thick / 2, 0, 0.009));
    for (const x of [-1, 1]) {
      for (const z of [-1, 1]) put(legs, box(leg, h - thick, leg, x * (w / 2 - leg * 0.75), (h - thick) / 2, z * (d / 2 - leg * 0.75), 0.006));
      put(legs, box(leg * 0.7, leg * 0.8, d - leg * 2, x * (w / 2 - leg * 0.75), 0.2, 0, 0.004));
    }
    put('timber', box(w - leg * 2.6, 0.028, d * 0.8, 0, 0.225, 0, 0.005));
    // Drawers on the right, each with a pull.
    const dw = 0.44;
    const x0 = w / 2 - leg * 1.4 - dw / 2;
    const top = h - thick;
    put('paint', box(dw, 0.46, d - 0.12, x0, top - 0.23, -0.01, 0.006));
    for (let i = 0; i < 3; i++) {
      const y = top - 0.084 - i * 0.146;
      put('trim', box(dw - 0.04, 0.126, 0.018, x0, y, d / 2 - 0.064, 0.005));
      put('bright', box(0.15, 0.014, 0.016, x0, y + 0.02, d / 2 - 0.046, 0.004));
    }
    // Boxes and a roll of cloth on the shelf.
    put('trim', box(0.34, 0.17, 0.3, -0.45, 0.325, 0.02, 0.008));
    put('accent', box(0.35, 0.035, 0.31, -0.45, 0.415, 0.02, 0.006));
    put('paint', box(0.26, 0.12, 0.28, -0.1, 0.3, -0.03, 0.008));
    // The board behind, and what hangs on it.
    const bz = -d / 2 + 0.03;
    const by = h + 0.36;
    put('paint', box(w - 0.06, 0.6, 0.026, 0, by, bz, 0.006));
    put('timber', box(w, 0.045, 0.05, 0, by + 0.32, bz, 0.006), box(w, 0.04, 0.045, 0, by - 0.3, bz, 0.005));
    for (const x of [-1, 1]) put('timber', box(0.045, 0.72, 0.05, x * (w / 2 - 0.022), h + 0.34, bz, 0.006));
    const z = bz + 0.034;
    const hang = (x, y) => put('bright', rod([x, y, bz + 0.01], [x, y + 0.004, z + 0.02], 0.005, 8));
    // A hammer, a spanner, three drivers, a square and a coil of cable.
    hang(-0.62, by + 0.17);
    put('timber', rod([-0.62, by - 0.17, z], [-0.62, by + 0.13, z], 0.013, 12));
    put('steel', box(0.13, 0.042, 0.036, -0.612, by + 0.142, z, 0.006));
    hang(-0.44, by + 0.18);
    put('steel', box(0.026, 0.27, 0.011, -0.44, by + 0.0, z, 0.003));
    for (const y of [0.15, -0.15]) {
      const ring = new THREE.TorusGeometry(0.024, 0.0095, sides(10), sides(22), PI * (y > 0 ? 1.55 : 2));
      ring.rotateZ(y > 0 ? PI * 0.72 : 0);
      ring.translate(-0.44, by + y, z);
      put('steel', ring);
    }
    for (let i = 0; i < 3; i++) {
      const x = -0.28 + i * 0.075;
      hang(x, by + 0.15);
      put(i % 2 ? 'accent' : 'trim', rod([x, by + 0.03, z], [x, by + 0.14, z], 0.0145, 12));
      put('steel', rod([x, by - 0.1 + i * 0.03, z], [x, by + 0.03, z], 0.0045, 8));
    }
    put('bright', box(0.018, 0.26, 0.007, 0.03, by + 0.03, z, 0.002), box(0.17, 0.02, 0.007, 0.106, by - 0.09, z, 0.002));
    hang(0.32, by + 0.12);
    for (let i = 0; i < 3; i++) {
      const coil = new THREE.TorusGeometry(0.076 - i * 0.007, 0.0085, sides(10), sides(30));
      coil.translate(0.32, by + 0.05, z + i * 0.006);
      put('soft', coil);
    }
    // A shelf of small tins at the board's end.
    put('timber', box(0.32, 0.018, 0.09, 0.56, by - 0.07, z + 0.02, 0.003));
    for (let i = 0; i < 3; i++) {
      const tin = new THREE.CylinderGeometry(0.036, 0.036, 0.085, sides(22));
      tin.translate(0.47 + i * 0.09, by - 0.018, z + 0.024);
      put(i === 1 ? 'accent' : 'trim', tin);
    }
    // A mat to work on, a vice, and a lamp over them.
    put('soft', box(0.66, 0.006, 0.4, -0.06, h + 0.003, 0.06, 0.002));
    const vx = -w / 2 + 0.2;
    put('steel', box(0.13, 0.05, 0.18, vx, h + 0.025, d / 2 - 0.16, 0.006), box(0.15, 0.075, 0.032, vx, h + 0.085, d / 2 - 0.2, 0.005), box(0.15, 0.075, 0.032, vx, h + 0.085, d / 2 - 0.09, 0.005));
    put('bright', rod([vx, h + 0.06, d / 2 - 0.09], [vx, h + 0.06, d / 2 + 0.045], 0.011, 14), rod([vx - 0.07, h + 0.06, d / 2 + 0.035], [vx + 0.07, h + 0.06, d / 2 + 0.035], 0.0055, 10));
    const lx = w / 2 - 0.16;
    const base = new THREE.CylinderGeometry(0.07, 0.078, 0.022, sides(28));
    base.translate(lx, h + 0.011, -0.16);
    put('trim', base);
    put('bright', rod([lx, h + 0.02, -0.16], [lx + 0.02, h + 0.34, -0.22], 0.008, 10), rod([lx + 0.02, h + 0.34, -0.22], [lx - 0.2, h + 0.5, -0.06], 0.008, 10));
    const shade = new THREE.CylinderGeometry(0.03, 0.088, 0.1, sides(28), 1, true);
    const lined = shade.clone();
    lined.scale(-0.96, 1, 0.96);
    const cap = new THREE.CylinderGeometry(0.032, 0.032, 0.03, sides(22));
    cap.translate(0, 0.06, 0);
    const bulb = new THREE.SphereGeometry(0.036, sides(20), sides(14));
    bulb.translate(0, -0.03, 0);
    for (const g of [shade, lined, cap, bulb]) {
      g.rotateZ(-0.22);
      g.translate(lx - 0.225, h + 0.45, -0.045);
    }
    put('paint', shade, lined, cap);
    put('glow', bulb);
    if (future) {
      put('glow', box(w - 0.05, 0.01, 0.012, 0, h - thick * 0.5, d / 2 + 0.002, 0.002), box(w - 0.12, 0.008, 0.008, 0, by + 0.27, z - 0.016, 0.002));
    }
  },
};

const weapons = { rifle, compact, marksman, shotgun, launcher, pistol, ray, foam, crossbow };

]==]

local MODEL = [==[
// ---- the model ----

// Each material is one mesh. `paint` is pale so a finish's colour shows true
// on it, and its worn edges are paler still.

const looks = {
  field: 'realistic', sci_fi: 'realistic', toy: 'toon', low_poly: 'low_poly', pixel: 'pixel', storybook: 'hand_drawn',
};

function materials() {
  const style = looks[L.style] ?? 'realistic';
  const wear = L.wear;
  const old = { wear, age: wear * 0.6, dirt: wear * 0.5 };
  const calm = { wear: wear * 0.4, age: wear * 0.4, dirt: wear * 0.4 };
  const make = (name, kind, options) => surface(kind, { style, name, seed: L.seed, ...options });
  const plain = (name, options) => new THREE.MeshStandardMaterial({ name, ...options });
  const wood = tale || (L.wood && !future && !toy);
  const pale = { color: 0xd2d2d0, accent: 0xffffff };
  const tint = L.piece === 'second';
  const planks = L.kind === 'crossbow' && wood;
  const table = {
    paint: () => make('paint', planks ? 'wood' : 'painted_metal', { ...(planks ? { color: 0xeae2d6 } : L.main ? { color: L.main } : pale), roughness: toy ? 0.35 : future ? 0.4 : 0.55, ...old }),
    trim: () => (wood ? make('trim', 'wood', { color: tint ? 0xeae2d6 : 0x5d3c22, ...calm })
      : make('trim', 'painted_metal', { ...(tint ? pale : { color: toy ? 0x4a4f5c : 0x26282c, accent: 0x7d828a }), roughness: 0.72, ...calm })),
    accent: () => make('accent', 'painted_metal', { ...(tint ? { color: 0xf4f4f2, accent: 0xffffff } : { color: L.glow, accent: 0xffffff }), roughness: 0.4, ...calm }),
    timber: () => (future || toy ? make('timber', 'painted_metal', { color: toy ? 0xffd04a : 0x515b69, accent: 0xaab4c2, roughness: 0.5, ...calm })
      : make('timber', 'wood', { color: tale ? 0x9a6a3a : 0x7b5836, ...calm })),
    steel: () => make('steel', 'metal', { color: tale ? 0x6b6a66 : 0x3f4247, roughness: 0.42, ...calm }),
    bright: () => make('bright', 'metal', { color: tale ? 0xc79a4a : 0xa3a6ab, roughness: 0.28, ...calm }),
    soft: () => make('soft', 'leather', { color: tale ? 0x6a4428 : 0x1d1e20, finish: tale ? 'smooth' : 'pebbled', roughness: 0.85, ...calm }),
    dark: () => plain('dark', { color: 0x070708, roughness: 0.95, metalness: 0 }),
    glow: () => plain('glow', { color: 0x050505, emissive: new THREE.Color(L.glow), emissiveIntensity: L.kind === 'flash' ? (toy || tale || L.style === 'pixel' ? 3.5 : 9) : future ? 2.4 : 1.4, roughness: 0.5 }),
    hot: () => plain('hot', { color: 0x050505, emissive: new THREE.Color(L.hot ?? '#ffffff'), emissiveIntensity: 24, roughness: 0.5 }),
    glass: () => plain('glass', { color: 0x9fc4d8, roughness: 0.06, metalness: 0, transparent: true, opacity: 0.28 }),
  };
  return (role) => table[role]();
}

export default function build() {
  const scene = new THREE.Group();
  scene.name = L.name;
  (weapons[L.kind] ?? parts[L.kind] ?? things[L.kind])();
  const material = materials();
  for (const [role, shapes] of [...bins].sort(([a], [b]) => (a < b ? -1 : 1))) {
    let g = mergeGeometries(shapes);
    g = flat ? g : toCreasedNormals(g, 0.6);
    const mesh = new THREE.Mesh(mergeVertices(g, 1e-5), material(role));
    mesh.name = role;
    scene.add(mesh);
  }
  for (const [name, at, facing = [0, 0, 1]] of [...(L.points ?? []), ...(squeeze ? [['trigger', squeeze]] : [])]) {
    const p = new THREE.Group();
    p.name = name;
    p.position.set(...at);
    p.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, 1), new THREE.Vector3(...facing).normalize());
    scene.add(p);
  }
  return { scene };
}
]==]

local MODEL_IMPORTS = [[
import { mergeGeometries, mergeVertices, toCreasedNormals } from 'three/addons/utils/BufferGeometryUtils.js';
import { surface } from 'cashel/model';

export const surfaces = false;]]

local PICTURE_IMPORTS = "import { Canvas, Sheet } from 'cashel/draw';"

local function whole(imports: string, ending: string, numbers: string): string
	local source = string.gsub(SHAPES, "__IMPORTS__", function()
		return imports
	end, 1)
	source = string.gsub(source, "__L__", function()
		return numbers
	end, 1)
	return source .. ending
end

--- The recipe of a model, from the numbers of a shape written as JSON.
function recipe.model(numbers: string): string
	return whole(MODEL_IMPORTS, MODEL, numbers)
end

--- The recipe of a flat game's picture of the same shape. Its numbers also say
--- `tones`, the two colours it is shown in on its own, and `over` for a part
--- that is fitted to a weapon's side.
function recipe.picture(numbers: string): string
	return whole(PICTURE_IMPORTS, side_on, numbers)
end

return recipe
