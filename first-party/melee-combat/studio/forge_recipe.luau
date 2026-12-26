-- The recipe every weapon of the forge is drawn by, run by the Studio's own
-- makers on this computer with the numbers from forge.luau put in place of
-- __L__: three.js for the shapes, then one of two endings. One makes the model
-- and the other a picture of the same shapes, for a list, a shop or a flat game.
local recipe = {}

local SHAPES = [==[
// A weapon, drawn by Melee combat's forge from the numbers in L. It stands on
// its butt with its tip up, its flat sides to the front and the back, and the
// side its edge is on at +X, in metres.
import * as THREE from 'three';
__IMPORTS__

const L = __L__;

const { PI, sin, cos, max, min, abs, sqrt, pow, round, hypot } = Math;
const plain = L.look === 'low_poly' || L.look === 'pixel';
const toon = L.look === 'toon';
const sides = (n) => (plain ? max(6, round(n / 3)) : n);
const steps = (n) => (plain ? max(4, round(n / 3)) : n);
const lerp = (a, b, t) => a + (b - a) * t;
const hold = (v) => max(0, min(1, v));

// Every shape goes in the bin of what it is made of, as plain triangles.
const bins = new Map();
function put(role, ...shapes) {
  if (!bins.has(role)) bins.set(role, []);
  for (const g of shapes) {
    const loose = g.index ? g.toNonIndexed() : g;
    for (const name of Object.keys(loose.attributes)) {
      if (name !== 'position' && name !== 'normal') loose.deleteAttribute(name);
    }
    bins.get(role).push(loose);
  }
}

// Triangles a corner at a time, one bin's worth for each thing they are of.
class Skin {
  constructor() {
    this.of = new Map();
  }
  three(role, a, b, c) {
    const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2];
    const vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
    if (hypot(uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx) < 1e-10) return;
    if (!this.of.has(role)) this.of.set(role, []);
    this.of.get(role).push(...a, ...b, ...c);
  }
  four(role, a, b, c, d) {
    this.three(role, a, b, c);
    this.three(role, a, c, d);
  }
  done(move) {
    for (const [role, places] of this.of) {
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.Float32BufferAttribute(places, 3));
      if (move) g.applyMatrix4(move);
      g.computeVertexNormals();
      put(role, g);
    }
  }
}

// A flat thing with a face to the front and one to the back that meet round
// its rim. `at(u, v)` gives [x, y, half how thick it is there], with v from
// its back to its edge, and `role(u, v)` what each patch is made of.
function slab(us, vs, at, role, move) {
  const skin = new Skin();
  const grid = us.map((u) => vs.map((v) => at(u, v)));
  // Which way round the front's corners run.
  const [a, b, c] = [grid[0][0], grid[us.length - 1][0], grid[0][vs.length - 1]];
  const turn = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]) > 0;
  const near = ([x, y, h]) => [x, y, h];
  const far = ([x, y, h]) => [x, y, -h];
  const four = (r, p, q, s, t) => (turn ? skin.four(r, p, q, s, t) : skin.four(r, t, s, q, p));
  for (let i = 0; i + 1 < us.length; i++) {
    for (let j = 0; j + 1 < vs.length; j++) {
      const r = role((us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2);
      const [p, q, s, t] = [grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]];
      four(r, near(p), near(q), near(s), near(t));
      four(r, far(t), far(s), far(q), far(p));
    }
  }
  const last = [us.length - 1, vs.length - 1];
  for (let i = 0; i < last[0]; i++) {
    const r = (v) => role((us[i] + us[i + 1]) / 2, v);
    four(r(0.01), far(grid[i][0]), far(grid[i + 1][0]), near(grid[i + 1][0]), near(grid[i][0]));
    four(r(0.99), near(grid[i][last[1]]), near(grid[i + 1][last[1]]), far(grid[i + 1][last[1]]), far(grid[i][last[1]]));
  }
  for (let j = 0; j < last[1]; j++) {
    const r = (u) => role(u, (vs[j] + vs[j + 1]) / 2);
    four(r(0.01), near(grid[0][j]), near(grid[0][j + 1]), far(grid[0][j + 1]), far(grid[0][j]));
    four(r(0.99), far(grid[last[0]][j]), far(grid[last[0]][j + 1]), near(grid[last[0]][j + 1]), near(grid[last[0]][j]));
  }
  skin.done(move);
}

// A round thing that follows a way through the front plane: `way` is its
// [x, y, how thick] a place at a time, `squash` how deep it is for its width.
function limb(role, way, { n = 20, squash = 1, z = 0 } = {}) {
  const skin = new Skin();
  const k = sides(n);
  const rings = way.map(([x, y, r], i) => {
    const a = way[max(0, i - 1)], b = way[min(way.length - 1, i + 1)];
    const long = hypot(b[0] - a[0], b[1] - a[1]) || 1;
    const [tx, ty] = [(b[0] - a[0]) / long, (b[1] - a[1]) / long];
    return Array.from({ length: k }, (_, j) => {
      const t = (j / k) * PI * 2;
      return [x + ty * r * cos(t), y - tx * r * cos(t), z + r * squash * sin(t)];
    });
  });
  for (let i = 0; i + 1 < rings.length; i++) {
    for (let j = 0; j < k; j++) {
      const q = (j + 1) % k;
      skin.four(role, rings[i][j], rings[i + 1][j], rings[i + 1][q], rings[i][q]);
    }
  }
  const cap = (ring, [x, y], front) => {
    for (let j = 0; j < k; j++) {
      const q = (j + 1) % k;
      if (front) skin.three(role, [x, y, z], ring[q], ring[j]);
      else skin.three(role, [x, y, z], ring[j], ring[q]);
    }
  };
  cap(rings[0], way[0], false);
  cap(rings[rings.length - 1], way[way.length - 1], true);
  skin.done();
}

// A straight round thing between two heights, its corners taken off.
function drum(role, y0, y1, r, options = {}) {
  const e = min(r * 0.25, (y1 - y0) * 0.3, 0.004 * L.chunk);
  limb(role, [[0, y0, r - e], [0, y0 + e, r], [0, y1 - e, r], [0, y1, r - e]], options);
}

// A block with its corners taken off.
function block(role, w, h, d, x, y, z = 0, cut = 0.004) {
  const c = min(cut * L.chunk, w * 0.3, h * 0.3, d * 0.3);
  const shape = new THREE.Shape();
  const [a, b] = [w / 2 - c, h / 2 - c];
  shape.moveTo(-a, -b).lineTo(a, -b).lineTo(a, b).lineTo(-a, b).closePath();
  const g = new THREE.ExtrudeGeometry(shape, { depth: d - 2 * c, bevelEnabled: true, bevelThickness: c, bevelSize: c, bevelSegments: toon ? 3 : 1 });
  g.translate(x, y, z - d / 2 + c);
  put(role, g);
}

function ball(role, r, x, y, z = 0, tall = 1, deep = 1) {
  const g = new THREE.SphereGeometry(r, sides(24), sides(16));
  g.scale(1, tall, deep);
  g.translate(x, y, z);
  put(role, g);
}

function gem(r, x, y, z = 0) {
  const g = plain ? new THREE.OctahedronGeometry(r) : new THREE.IcosahedronGeometry(r, toon ? 2 : 1);
  g.scale(1, 1.25, 1);
  g.translate(x, y, z);
  put('gem', g);
}

const evenly = (n, from = 0, to = 1) => Array.from({ length: n + 1 }, (_, i) => lerp(from, to, i / n));

// ---- blades ----

// A blade from y0 to y1. Single: a back and one edge at +X. Otherwise both
// sides are sharp. It bows towards its edge, waves, and has teeth, as asked.
function blade(y0, y1, width, { thick = L.thick, single = L.single, point = L.point, taper = L.taper, curve = L.curve, leaf = false, move } = {}) {
  const long = y1 - y0;
  const half = width / 2;
  const teeth = L.teeth;
  const tip = min(0.9, (point * width) / long);
  let us = [...evenly(steps(L.wave || curve ? 26 : 8), 0, 1 - tip), ...evenly(steps(10), 1 - tip, 1).slice(1)];
  if (teeth) {
    for (let i = 0; i < teeth; i++) us.push(0.08 + ((0.98 - tip - 0.08) * (i + 0.02)) / teeth, 0.08 + ((0.98 - tip - 0.08) * (i + 0.98)) / teeth);
    us = [...new Set(us)].sort((a, b) => a - b);
  }
  // Across: from the back to the edge, and how thick each place is.
  const glow = L.glow !== null && !L.wave;
  const across = single
    ? [[0, 0.72], [0.1, 0.95], [0.34, 1], [0.62, 0.9], [1, 0]]
    : [[0, 0], [0.24, 0.86], [0.4, 1], [0.46, 0.5], [0.54, 0.5], [0.6, 1], [0.76, 0.86], [1, 0]];
  const vs = across.map(([v]) => v);
  const deep = new Map(across.map(([v, h]) => [v, h]));
  const groove = (u) => (u > 0.02 && u < min(0.72, 1 - tip) ? 1 : 0);
  slab(us, vs, (u, v) => {
    const s = u > 1 - tip ? hold((1 - u) / tip) : 1;
    const body = leaf ? lerp(0.3, 1, pow(sin((PI / 2) * min(1, u / 0.3)), 0.8)) : lerp(1, taper, min(1, u / (1 - tip)));
    let back = -half * body, edge = half * body;
    if (single) edge = lerp(back + width * 0.04, edge, pow(s, 0.55));
    else if (!leaf) [back, edge] = [back * pow(s, 0.9), edge * pow(s, 0.9)];
    else [back, edge] = [back * pow(s, 0.8), edge * pow(s, 0.8)];
    if (teeth && u > 0.08 && u < 0.98 - tip) {
      const bite = (((u - 0.08) / (0.98 - tip - 0.08)) * teeth) % 1;
      if (v === 1) edge -= width * 0.3 * bite;
    }
    let x = lerp(back, edge, v) + curve * long * u * (1 - u);
    if (L.wave) x += L.wave * width * 0.3 * sin(u * PI * 2 * 4.5) * min(1, u * 6) * s;
    let h = deep.get(v);
    if (!single && v > 0.4 && v < 0.6 && !groove(u)) h = 1;
    return [x, lerp(y0, y1, u), (thick / 2) * h * lerp(1, 0.72, u) * lerp(0.35, 1, pow(s, 0.7))];
  }, (u, v) => {
    if (single) return v > 0.62 ? 'edge' : glow && v > 0.34 && groove(u) ? 'glow' : 'metal';
    if (v < 0.24 || v > 0.76) return 'edge';
    return glow && v > 0.46 && v < 0.54 && groove(u) ? 'glow' : 'metal';
  }, move);
}

// ---- what a hand holds ----

// The wrapped part, its middle at the hand: rounds of leather or cord.
function wrap(y0, y1, r, squash = 0.82) {
  const turns = plain ? 1 : max(3, round((y1 - y0) / (toon ? 0.02 : 0.0125)));
  const way = [[0, y0, r * 0.94]];
  for (let i = 0; i < turns; i++) {
    const at = (t) => lerp(y0, y1, (i + t) / turns);
    const belly = 1 + 0.07 * sin((PI * (i + 0.5)) / turns);
    if (plain) way.push([0, at(0.5), r * 1.08]);
    else way.push([0, at(0.12), r * belly * 0.99], [0, at(0.5), r * belly * 1.045], [0, at(0.88), r * belly * 0.99], [0, at(1), r * belly * 0.945]);
  }
  way.push([0, y1, r * 0.94]);
  limb('grip', way, { n: 22, squash });
}

function pommel(y, r) {
  const kind = L.pommel;
  if (kind === 'ball') ball('trim', r * 1.35, 0, y + r * 0.9, 0, 0.92);
  else if (kind === 'disc') {
    const g = new THREE.CylinderGeometry(r * 1.75, r * 1.75, r * 1.3, sides(28));
    g.rotateX(PI / 2);
    g.translate(0, y + r * 1.4, 0);
    put('trim', g);
    if (L.gem !== null) for (const z of [-1, 1]) gem(r * 0.75, 0, y + r * 1.4, z * r * 0.62);
  } else if (kind === 'ring') {
    const g = new THREE.TorusGeometry(r * 1.45, r * 0.42, sides(12), sides(30));
    g.translate(0, y + r * 1.5, 0);
    put('trim', g);
  } else if (kind === 'spike') limb('trim', [[0, y, r * 0.05], [0, y + r * 2.6, r * 1.05], [0, y + r * 3.1, r * 1.05]], { n: 14 });
  else if (kind === 'gem') {
    drum('trim', y + r * 1.5, y + r * 2.1, r * 1.1);
    gem(r * 1.1, 0, y + r * 1.1);
  } else drum('trim', y, y + r * 0.8, r * 1.06, { squash: 0.86 });
}

function guard(y, w) {
  const kind = L.guard;
  const t = 0.011 * L.chunk;
  if (kind === 'none') {
    drum('trim', y - t, y + t * 0.4, L.grip_wide * 1.18, { squash: 0.86 });
    return;
  }
  if (kind === 'disc') {
    drum('trim', y - t * 0.5, y + t * 0.5, w * 0.36, { n: 36, squash: 0.92 });
    drum('metal', y - t * 0.9, y + t * 0.9, L.grip_wide * 1.25, { squash: 0.86 });
    return;
  }
  const arm = (side) => {
    const reach = (side * w) / 2;
    if (kind === 'wings') {
      limb('trim', [0, 0.25, 0.5, 0.75, 1].map((u) => [reach * u, y + w * 0.2 * u * u, t * lerp(1.15, 0.35, u)]), { n: 12, squash: 0.9 });
    } else if (kind === 'hooks') {
      limb('trim', [0, 0.3, 0.6, 0.85, 1].map((u) => [reach * u, y - w * 0.22 * u * u, t * lerp(1.1, 0.55, u)]), { n: 12, squash: 0.9 });
      ball('trim', t * 0.85, reach, y - w * 0.22);
    } else {
      limb('trim', [0, 0.5, 0.88, 1].map((u) => [reach * u, y, t * lerp(1, u > 0.9 ? 0.9 : 0.72, u)]), { n: 12, squash: 0.95 });
      ball('trim', t * 1.05, reach, y);
    }
  };
  arm(-1);
  arm(1);
  block('trim', L.grip_wide * 2.6, t * 2.5, max(L.thick * 2.2, L.grip_wide * 1.9), 0, y, 0, 0.003);
  if (L.gem !== null) for (const z of [-1, 1]) gem(t * 0.85, 0, y, z * max(L.thick * 1.1, L.grip_wide * 0.95));
}

// A long handle: wood from the butt to `to`, wrapped where it is held.
function haft(to) {
  const r = L.grip_wide;
  const [a, b] = L.wrap;
  // A staff grew that way, but is straight where it is held and under its head.
  const grown = L.kind === 'staff' && !plain ? 1 : 0;
  const bend = (y) => grown * 0.007 * hold(max(a - y, y - b) / 0.08) * hold((to - r * 8 - y) / 0.1);
  limb('haft', evenly(steps(26), 0.012, to).map((y, i) => [bend(y) * sin(i * 1.7 + L.seed), y, r * (1 + grown * 0.05 * sin(i * 2.9 + L.seed))]), { n: 18 });
  drum('trim', 0, r * 1.6, r * 1.22);
  if (L.pommel === 'spike') limb('trim', [[0, -r * 3, r * 0.05], [0, 0.002, r * 1.0]], { n: 12 });
  wrap(a, b, r * 1.12, 1);
  for (const y of [a, b]) drum('trim', y - r * 0.28, y + r * 0.28, r * 1.26);
}

function hilt() {
  const [a, b] = L.wrap;
  pommel(0, L.grip_wide);
  wrap(a, b, L.grip_wide);
  guard(L.neck - 0.008 * L.chunk, L.guard_wide);
}

// ---- weapons ----

const bladed = () => {
  hilt();
  blade(L.neck, L.tip, L.width);
};

const weapons = {
  sword: bladed,
  greatsword() {
    bladed();
    // A blunt stretch above the guard, with two small horns to catch a blade.
    for (const s of [-1, 1]) limb('metal', [[s * L.width * 0.2, L.neck + L.width * 1.5, L.width * 0.2], [s * L.width * 0.6, L.neck + L.width * 1.72, L.width * 0.12], [s * L.width * 1.05, L.neck + L.width * 2.2, L.width * 0.015]], { n: 10, squash: 0.35 });
  },
  curved_sword: bladed,
  dagger: bladed,
  spear() {
    const r = L.grip_wide;
    haft(L.neck - r * 3);
    limb('metal', [[0, L.neck - r * 5, r * 1.25], [0, L.neck - r * 4.6, r * 1.32], [0, L.neck - r * 2.5, r * 1.1], [0, L.neck + r * 2, r * 0.72], [0, L.neck + r * 6, r * 0.12]], { n: 18 });
    drum('trim', L.neck - r * 5.2, L.neck - r * 4.4, r * 1.45);
    if (L.guard !== 'none') for (const s of [-1, 1]) limb('metal', [[0, L.neck - r, r * 0.55], [(s * L.guard_wide) / 2, L.neck + L.guard_wide * (L.guard === 'hooks' ? -0.25 : 0.18), r * 0.08]], { n: 8, squash: 0.6 });
    blade(L.neck, L.tip, L.width, { leaf: true });
    // A tassel under the head.
    if (L.cloth !== null) {
      for (let i = 0; i < 9; i++) {
        const t = (i / 9) * PI * 2;
        const [x, z] = [cos(t) * r * 1.5, sin(t) * r * 1.5];
        limb('cloth', [[x, L.neck - r * 5, r * 0.4], [x * 1.7, L.neck - r * 9, r * 0.55], [x * 1.45, L.neck - r * 15 - (i % 3) * r, r * 0.12]], { n: 7, z });
      }
    }
  },
  axe() {
    haft(L.tip);
    const [h, r] = [L.width, L.grip_wide];
    const y = L.tip - h * 0.5;
    const long = L.reach_out;
    drum('metal', y - h * 0.3, y + h * 0.3, r * 1.45);
    const bit = (s) => slab([0, 0.12, 0.3, 0.5, 0.66, 0.8, 1], evenly(steps(14)), (u, v) => {
      const w = 2 * v - 1;
      const tall = lerp(h * 0.34, h, pow(u, 1.7));
      const x = r * 0.4 + (long - r * 0.4) * u - long * 0.2 * u * u * w * w;
      const drop = L.beard * h * 0.3 * u * u * (w < 0 ? 1 : 0.35);
      return [s * x, y - drop + (tall / 2) * w, max(0, (L.thick / 2) * pow(1 - u, 0.75) * lerp(1, 0.9, w * w))];
    }, (u, v) => (u > 0.8 ? 'edge' : L.glow !== null && u > 0.66 && v > 0.12 && v < 0.88 ? 'glow' : 'metal'));
    bit(1);
    if (L.double) bit(-1);
    else if (L.spike) limb('metal', [[-r, y, r * 1.05], [-long * 0.9, y - h * 0.08, r * 0.06]], { n: 10 });
    else block('metal', long * 0.32, h * 0.36, L.thick * 1.25, -long * 0.16 - r * 0.9, y);
    if (L.spike) blade(L.tip - 0.01, L.tip + h * 0.95, h * 0.26, { leaf: true, curve: 0 });
    else drum('trim', L.tip - r * 0.5, L.tip + r * 0.5, r * 1.25);
  },
  hammer() {
    haft(L.tip - L.width * 0.4);
    const [h, r] = [L.width, L.grip_wide];
    const y = L.tip - h / 2;
    const long = L.reach_out;
    const deep = L.thick;
    block('metal', long * 1.3, h * 0.86, deep * 0.86, 0, y, 0, 0.008);
    for (const s of L.spike ? [1] : [-1, 1]) {
      block('trim', long * 0.12, h * 0.95, deep * 0.95, s * long * 0.62, y, 0, 0.006);
      block('edge', long * 0.32, h, deep, s * long * 0.84, y, 0, 0.012);
    }
    if (L.spike) limb('edge', [[-long * 0.6, y, h * 0.36], [-long * 0.8, y, h * 0.26], [-long * 1.35, y - h * 0.16, h * 0.03]], { n: 8 });
    block('trim', r * 3.2, h * 1.08, deep * 1.04, 0, y, 0, 0.005);
    if (L.glow !== null) for (const s of [-1, 1]) for (const f of [-1, 1]) block('glow', long * 0.24, h * 0.12, 0.004, s * long * 0.34, y, (f * deep * 0.86) / 2, 0.001);
    if (L.gem !== null) for (const f of [-1, 1]) gem(r * 0.95, 0, y, (f * deep * 1.04) / 2);
    drum('trim', L.tip + h * 0.02, L.tip + h * 0.1, r * 1.3);
  },
  mace() {
    haft(L.neck + L.width * 0.2);
    const [w, r] = [L.width, L.grip_wide];
    const mid = (L.neck + L.tip) / 2;
    const tall = L.tip - L.neck;
    limb('metal', [[0, L.neck, r * 1.5], [0, mid, r * 1.95], [0, L.tip - tall * 0.04, r * 1.2]], { n: 20 });
    const fins = plain ? 6 : 8;
    for (let i = 0; i < fins; i++) {
      const turn = new THREE.Matrix4().makeRotationY((i / fins) * PI * 2);
      slab([0, 0.55, 0.82, 1], evenly(steps(8)), (u, v) => {
        const s = 2 * v - 1;
        return [lerp(r * 0.5, max(r * 1.7, (w / 2) * (1 - 0.6 * pow(abs(s), 1.25))), u), mid + (tall / 2) * s * lerp(0.98, 0.86, u), L.thick * lerp(1, 0.28, u)];
      }, (u) => (u > 0.8 ? 'edge' : L.glow !== null && u > 0.55 ? 'glow' : 'metal'), turn);
    }
    drum('trim', L.neck - r * 0.8, L.neck + r * 0.5, r * 1.6);
    if (L.spike) limb('edge', [[0, L.tip - tall * 0.12, r * 0.9], [0, L.tip + tall * 0.45, r * 0.05]], { n: 10 });
    else ball('trim', r * 0.95, 0, L.tip);
  },
  staff() {
    haft(L.neck);
    const [w, r] = [L.width, L.grip_wide];
    const y = L.neck + w * 0.5;
    drum('trim', L.neck - r * 1.6, L.neck + r * 0.4, r * 1.4);
    // Two horns that nearly close round what floats between them.
    for (const s of [-1, 1]) {
      limb('haft', evenly(steps(16)).map((u) => {
        const t = -PI / 2 + s * u * PI * 0.86;
        return [cos(t) * w * 0.5, y + sin(t) * w * 0.5, r * lerp(0.95, 0.14, u)];
      }), { n: 12 });
    }
    gem(w * 0.26, 0, y);
    for (const s of [-1, 1]) drum('trim', L.neck - r * (5 + s * 1.2) - r * 0.2, L.neck - r * (5 + s * 1.2) + r * 0.2, r * 1.15);
  },
  claws() {
    const r = L.grip_wide;
    limb('grip', [[-r * 3.4, L.hand, r * 0.8], [-r * 3, L.hand, r], [r * 3, L.hand, r], [r * 3.4, L.hand, r * 0.8]], { n: 16 });
    for (const s of [-1, 1]) limb('metal', [[s * r * 3.3, L.hand, r * 0.62], [s * r * 3.2, L.neck, r * 0.7]], { n: 10 });
    block('metal', r * 8, r * 2.2, r * 1.5, 0, L.neck, 0, 0.003);
    for (const s of [-1, 0, 1]) blade(L.neck, L.tip - abs(s) * 0.02, L.width, { single: true, move: new THREE.Matrix4().makeRotationZ(0).setPosition(s * r * 2.7, 0, 0) });
  },
};

]==]

local MODEL = [==[
// ---- the model ----

// One mesh for each thing it is made of.
function materials() {
  const style = L.look;
  const old = { wear: L.wear, age: L.wear * 0.7, dirt: L.wear * 0.4 };
  const calm = { wear: L.wear * 0.5, age: L.wear * 0.5, dirt: L.wear * 0.4 };
  const made = (name, kind, options) => surface(kind, { style, name, seed: L.seed, ...options });
  const bare = (name, options) => new THREE.MeshStandardMaterial({ name, ...options });
  const lit = (name, colour, much) => bare(name, { color: 0x050505, emissive: new THREE.Color(colour), emissiveIntensity: much, roughness: 0.4 });
  // What its blade or head is of.
  const head = (name, colour, sharp) => ({
    metal: () => made(name, 'metal', { color: colour, finish: sharp ? 'polished' : L.kind === 'hammer' || L.kind === 'axe' ? 'hammered' : 'brushed', roughness: sharp ? 0.2 : 0.36, ...(sharp ? calm : old) }),
    stone: () => made(name, 'stone', { color: colour, cut: 'natural', roughness: 0.85, ...old }),
    wood: () => made(name, 'wood', { color: colour, ...old }),
    bone: () => bare(name, { color: colour, roughness: sharp ? 0.42 : 0.62, metalness: 0 }),
    crystal: () => bare(name, { color: colour, roughness: 0.08, metalness: 0.1, emissive: new THREE.Color(colour), emissiveIntensity: sharp ? 0.55 : 0.22 }),
  })[L.made_of]();
  return {
    metal: () => head('metal', L.metal, false),
    edge: () => head('edge', L.edge, true),
    trim: () => made('trim', 'metal', { color: L.trim, finish: 'polished', roughness: 0.3, ...calm }),
    grip: () => made('grip', 'leather', { color: L.leather, finish: 'smooth', roughness: 0.8, ...calm }),
    haft: () => made('haft', 'wood', { color: L.wood, ...calm }),
    cloth: () => made('cloth', 'cloth', { color: L.cloth ?? '#8a2a2a', ...calm }),
    gem: () => lit('gem', L.gem ?? L.glow ?? '#66ccff', 1.8),
    glow: () => lit('glow', L.glow ?? '#ffffff', 3.2),
  };
}

export default function build() {
  weapons[L.kind]();
  const scene = new THREE.Group();
  scene.name = L.name;
  const material = materials();
  for (const [role, shapes] of [...bins].sort(([a], [b]) => (a < b ? -1 : 1))) {
    const whole = mergeGeometries(shapes);
    const mesh = new THREE.Mesh(mergeVertices(plain ? whole : toCreasedNormals(whole, 0.6), 1e-5), material[role]());
    mesh.name = role;
    scene.add(mesh);
  }
  for (const [name, y] of [['grip_point', L.hand], ['tip', L.tip]]) {
    const point = new THREE.Group();
    point.name = name;
    point.position.set(0, y, 0);
    scene.add(point);
  }
  return { scene };
}
]==]

local MODEL_IMPORTS = [[
import { mergeGeometries, mergeVertices, toCreasedNormals } from 'three/addons/utils/BufferGeometryUtils.js';
import { surface } from 'cashel/model';

export const surfaces = false;]]

local PICTURE = [==[
// ---- the picture ----

const rgb = (hex) => [1, 3, 5].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255);

// Each thing's colour, how much of it is bare metal and whether it is lit.
const LOOKS = {
  metal: [L.metal, L.made_of === 'metal' ? 0.9 : 0.15],
  edge: [L.edge, L.made_of === 'metal' ? 1 : 0.25],
  trim: [L.trim, 0.8],
  grip: [L.leather, 0],
  haft: [L.wood, 0.05],
  cloth: [L.cloth ?? '#8a2a2a', 0],
  gem: [L.gem ?? L.glow ?? '#66ccff', 0, true],
  glow: [L.glow ?? '#ffffff', 0, true],
};

// Its light and shade are worked out for each flat patch: a blade is flat
// patches, and the round parts have enough of them.
export default function build() {
  weapons[L.kind]();
  const pixel = L.look === 'pixel';
  const more = pixel ? 1 : 3;
  const size = (pixel ? L.dots : 256) * more;
  const turn = new THREE.Matrix4();
  if (!L.upright) turn.makeRotationZ(-PI / 4).multiply(new THREE.Matrix4().makeRotationY(-0.42));
  const patches = [];
  const box = new THREE.Box3();
  const [a, b, c] = [new THREE.Vector3(), new THREE.Vector3(), new THREE.Vector3()];
  const [u, v] = [new THREE.Vector3(), new THREE.Vector3()];
  for (const [role, shapes] of [...bins].sort(([p], [q]) => (p < q ? -1 : 1))) {
    for (const g of shapes) {
      const at = g.attributes.position;
      for (let i = 0; i < at.count; i += 3) {
        const up = (at.getY(i) + at.getY(i + 1) + at.getY(i + 2)) / 3 / L.tip;
        a.fromBufferAttribute(at, i).applyMatrix4(turn);
        b.fromBufferAttribute(at, i + 1).applyMatrix4(turn);
        c.fromBufferAttribute(at, i + 2).applyMatrix4(turn);
        for (const p of [a, b, c]) box.expandByPoint(p);
        const n = u.subVectors(b, a).cross(v.subVectors(c, a)).normalize();
        if (n.z <= 0.001) continue;
        patches.push([(a.z + b.z + c.z) / 3 + max(a.z, b.z, c.z) * 0.001, role, n.x, n.y, n.z, a.x, a.y, b.x, b.y, c.x, c.y, up]);
      }
    }
  }
  patches.sort((p, q) => p[0] - q[0]);
  const rim = pixel ? 1 : toon || L.look === 'hand_drawn' ? 4 : 1;
  const wide = max(box.max.x - box.min.x, box.max.y - box.min.y);
  const scale = (size - 2 * (rim + 2) * more) / wide;
  const [mx, my] = [(box.max.x + box.min.x) / 2, (box.max.y + box.min.y) / 2];
  const canvas = new Canvas(size, size);
  for (const [, role, nx, ny, nz, ...at] of patches) {
    const [colour, metal, lit] = LOOKS[role];
    const up = at.pop();
    const own = rgb(colour);
    const day = max(0, nx * -0.42 + ny * 0.62 + nz * 0.66);
    let light = lit ? 1.15 : 0.42 + 0.72 * day;
    let white = 0;
    if (metal && !lit) {
      // Bare metal shows bright sky one way and dark ground the other, and
      // brightens towards its tip.
      const sky = 0.55 + 0.6 * nx * -0.9 + 0.35 * ny + 0.2 * sin(up * 9);
      light = lerp(light, 0.5 + 0.62 * sky, metal * 0.65);
      white = metal * 0.55 * pow(max(0, nx * -0.24 + ny * 0.36 + nz * 0.9), 18);
    }
    if (toon || pixel || L.look === 'hand_drawn') {
      light = light > 0.95 ? 1.08 : light > 0.7 ? 0.9 : 0.66;
      white = white > 0.3 ? 0.35 : 0;
    }
    const painted = own.map((k) => round(255 * hold(k * light + white * (1 - k * light) + (lit ? 0.12 : 0))));
    const dots = [];
    for (let i = 0; i < 6; i += 2) dots.push([size / 2 + (at[i] - mx) * scale, size / 2 - (at[i + 1] - my) * scale]);
    canvas.polygon(dots, { fill: painted, stroke: painted, strokeWidth: 1 });
  }
  if (rim > 1 || pixel) canvas.outline(L.look === 'hand_drawn' ? '#3a2418' : '#15141f', pixel ? 1 : rim);
  // How many metres it is across, and where the hand and the edge's ends are
  // on it, from its middle, with 0.5 at its border.
  console.log(`forged: ${(size / scale).toFixed(5)} ${((0 - mx) * scale / size).toFixed(5)} ${((0 - my) * scale / size).toFixed(5)}`);
  if (more === 1) return canvas;
  const from = canvas.pixels();
  const side = size / more;
  const to = new Uint8ClampedArray(side * side * 4);
  for (let y = 0, o = 0; y < side; y++) {
    for (let x = 0; x < side; x++, o += 4) {
      let r = 0, g = 0, b = 0, s = 0;
      for (let j = 0; j < more; j++) {
        for (let i = 0, p = ((y * more + j) * size + x * more) * 4; i < more; i++, p += 4) {
          const k = from[p + 3];
          r += from[p] * k; g += from[p + 1] * k; b += from[p + 2] * k; s += k;
        }
      }
      if (s === 0) continue;
      to[o] = r / s; to[o + 1] = g / s; to[o + 2] = b / s; to[o + 3] = s / (more * more);
    }
  }
  return Canvas.fromPixels(to, side, side);
}
]==]

local function whole(imports: string, ending: string, numbers: string): string
	local source = string.gsub(SHAPES, "__IMPORTS__", function()
		return imports
	end, 1)
	source = string.gsub(source, "__L__", function()
		return numbers
	end, 1)
	return source .. ending
end

--- The recipe of a weapon's model, from its numbers written as JSON.
function recipe.model(numbers: string): string
	return whole(MODEL_IMPORTS, MODEL, numbers)
end

--- The recipe of its picture, from the same numbers. They also say `upright`
--- for one a flat game draws in a hand, and `dots`, how many a pixel art
--- picture is across.
function recipe.picture(numbers: string): string
	return whole("import { Canvas } from 'cashel/draw';", PICTURE, numbers)
end

return recipe
