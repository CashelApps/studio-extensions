-- The end of the recipe for a flat game: the same shapes the models are made
-- of, seen from the side (a workbench from its front) and drawn as a picture.
-- It stands in for recipe.luau's own ending, which makes a model of them.
--
-- One picture holds a row of views down the page, all one size:
--   1. the whole thing in its colours, for a card or a game's own object;
--   2. its light and shade alone, with everything no finish covers;
--   3. where a finish's first colour goes, or a part's colour;
--   4. on a weapon, where its second colour goes.
-- The bench screen lays 2 over 3 and 4, each in the finish's colour, so every
-- finish shows from one picture.
return [==[
// ---- the picture ----

const PIXEL = L.style === 'pixel';
const TOON = toy || tale;
const INK = tale ? [0.22, 0.13, 0.08] : toy ? [0.1, 0.1, 0.17] : [0.08, 0.08, 0.14];
const SS = PIXEL ? 1 : 2;

const hex = (n) => (typeof n === 'string' ? parseInt(n.slice(1), 16) : n);
const rgb = (n) => [(hex(n) >> 16 & 255) / 255, (hex(n) >> 8 & 255) / 255, (hex(n) & 255) / 255];

// What each material looks like: its colour, how much it shines, whether it
// is bare metal, and which colour of a finish covers it (1 or 2).
function stuff() {
  const wood = tale || (L.wood && !future && !toy);
  const weapon = L.kind in weapons;
  const main = L.kind === 'bench' ? 0 : 1;
  const own = {
    paint: { c: L.tones[0], shine: toy ? 0.9 : future ? 0.6 : 0.28, tone: main },
    trim: weapon ? { c: L.tones[1], shine: wood ? 0.12 : 0.22, tone: 2 } : { c: wood ? 0x6b472b : toy ? 0x565c6c : 0x33363c, shine: 0.25 },
    accent: weapon ? { c: L.tones[1], shine: 0.5, tone: 2 } : { c: L.glow, shine: 0.5 },
    timber: { c: future ? 0x5b6675 : toy ? 0xffd04a : tale ? 0xa87442 : 0x8a6642, shine: 0.1 },
    steel: { c: tale ? 0x77756f : toy ? 0x5b6272 : 0x575c64, shine: 0.6, metal: 0.8 },
    bright: { c: tale ? 0xd2a452 : 0xb9bdc4, shine: 0.9, metal: 1 },
    soft: { c: tale ? 0x71492c : 0x2c2e32, shine: 0.06 },
    dark: { c: 0x14151a, shine: 0, flat: true },
    glow: { c: L.glow, shine: 0, flat: true, lit: true },
    glass: { c: 0x9fc4d8, shine: 1, clear: true },
  };
  for (const s of Object.values(own)) s.c = rgb(s.c);
  return own;
}

// Every triangle that faces the one looking, in the picture's own space:
// across, down and away, with the way each corner faces.
function gather() {
  const turn = new THREE.Matrix4();
  if (L.kind === 'charm') turn.makeRotationY(-PI / 2);
  else if (L.kind === 'bench') turn.makeRotationZ(0.42).multiply(new THREE.Matrix4().makeRotationY(-PI / 2));
  else if (L.over) turn.makeRotationZ(-PI / 2);
  const moved = L.kind === 'charm' || L.kind === 'bench' || L.over;
  const kinds = stuff();
  const lists = [];
  let n = 0;
  for (const [role, shapes] of [...bins].sort(([a], [b]) => (a < b ? -1 : 1))) {
    for (const g of shapes) {
      if (moved) g.applyMatrix4(turn);
      lists.push([kinds[role], g.attributes.position.array]);
      n += g.attributes.position.count / 3;
    }
  }
  const at = new Float32Array(n * 9);
  // Each triangle's own facing, as long as the triangle is big.
  const face = new Float32Array(n * 3);
  const of = new Uint8Array(n);
  const table = [];
  let k = 0;
  for (const [kind, p] of lists) {
    let which = table.indexOf(kind);
    if (which < 0) which = table.push(kind) - 1;
    for (let i = 0; i < p.length; i += 9) {
      const ay = p[i + 1], az = p[i + 2];
      const ey = p[i + 4] - ay, ez = p[i + 5] - az, fy = p[i + 7] - ay, fz = p[i + 8] - az;
      const nx = ey * fz - ez * fy;
      if (nx >= -1e-12) continue;
      const ax = p[i], ex = p[i + 3] - ax, fx = p[i + 6] - ax;
      const o = k * 9;
      at[o] = az; at[o + 1] = ay; at[o + 2] = ax;
      at[o + 3] = az + ez; at[o + 4] = ay + ey; at[o + 5] = ax + ex;
      at[o + 6] = az + fz; at[o + 7] = ay + fy; at[o + 8] = ax + fx;
      face[k * 3] = ex * fy - ey * fx;
      face[k * 3 + 1] = ez * fx - ex * fz;
      face[k * 3 + 2] = -nx;
      of[k++] = which;
    }
  }
  n = k;
  // A corner faces the way its neighbours of a like slope do, the big ones
  // most, so a wide flat side stays flat and a turned one is round.
  const way = new Float32Array(n * 9);
  const long = new Float32Array(n);
  for (let t = 0; t < n; t++) {
    const a = face[t * 3], b = face[t * 3 + 1], c = face[t * 3 + 2];
    long[t] = Math.sqrt(a * a + b * b + c * c);
  }
  const places = 65536;
  const first = new Int32Array(flat ? 0 : places).fill(-1);
  const next = new Int32Array(flat ? 0 : n * 3);
  const near = (v) => Math.round(v * 20000);
  const spot = new Int32Array(flat ? 0 : n * 3);
  for (let c = 0; !flat && c < n * 3; c++) {
    const o = c * 3;
    const h = Math.imul(near(at[o]), 73856093) ^ Math.imul(near(at[o + 1]), 19349663) ^ Math.imul(near(at[o + 2]), 83492791) ^ of[(c / 3) | 0];
    spot[c] = h;
    const s = (h ^ (h >>> 16)) & (places - 1);
    next[c] = first[s];
    first[s] = c;
  }
  for (let c = 0; c < n * 3; c++) {
    const t = (c / 3) | 0, f = t * 3;
    const a = face[f], b = face[f + 1], d = face[f + 2];
    let x = a, y = b, v = d;
    if (!flat) {
      const h = spot[c], like = long[t] * 0.83;
      for (let q = first[(h ^ (h >>> 16)) & (places - 1)]; q >= 0; q = next[q]) {
        if (spot[q] !== h || q === c) continue;
        const u = (q / 3) | 0, e = u * 3;
        if (u !== t && a * face[e] + b * face[e + 1] + d * face[e + 2] > like * long[u]) {
          x += face[e]; y += face[e + 1]; v += face[e + 2];
        }
      }
    }
    const m = 1 / Math.sqrt(x * x + y * y + v * v);
    way[c * 3] = x * m; way[c * 3 + 1] = y * m; way[c * 3 + 2] = v * m;
  }
  return { at, way, of, table, n };
}

function picture() {
  const { at, way, of, table, n } = gather();
  // How big it is. Where it is held or fitted is always inside.
  let z0 = 0, z1 = 0, y0 = 0, y1 = 0;
  for (let i = 0; i < n * 9; i += 3) {
    const z = at[i], y = at[i + 1];
    if (z < z0) z0 = z; else if (z > z1) z1 = z;
    if (y < y0) y0 = y; else if (y > y1) y1 = y;
  }
  const wide = z1 - z0, tall = y1 - y0;
  const views = L.kind === 'bench' ? 1 : L.kind in weapons ? 4 : 3;
  const scale = L.kind === 'bench' ? (PIXEL ? 56 : 330) : PIXEL ? 190 : views === 4 ? min(700 / wide, 480 / tall) : min(300 / max(wide, tall), 4000);
  const pad = PIXEL ? 2 : TOON ? 5 : future ? 8 : 3;
  const W = Math.ceil(wide * scale) + pad * 2;
  const H = Math.ceil(tall * scale) + pad * 2;
  const left = (W / scale - wide) / 2 - z0;
  const top = (H / scale - tall) / 2 + y1;
  const w = W * SS, h = H * SS, k = scale * SS;

  // Which triangle each dot of the picture shows, the nearest, and the
  // nearest of glass over it.
  const near = new Float32Array(w * h).fill(1e9);
  const shown = new Int32Array(w * h).fill(-1);
  const pane = new Int32Array(w * h).fill(-1);
  for (let i = 0; i < n * 9; i += 3) {
    at[i] = (at[i] + left) * k;
    at[i + 1] = (top - at[i + 1]) * k;
  }
  for (const clear of [false, true]) {
    const into = clear ? pane : shown;
    for (let t = 0; t < n; t++) {
      if (!table[of[t]].clear === clear) continue;
      const o = t * 9;
      const ax = at[o], ay = at[o + 1], ad = at[o + 2];
      const bx = at[o + 3], by = at[o + 4], bd = at[o + 5];
      const cx = at[o + 6], cy = at[o + 7], cd = at[o + 8];
      const area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay);
      if (area > -1e-9 && area < 1e-9) continue;
      const dx = ((bd - ad) * (cy - ay) - (cd - ad) * (by - ay)) / area;
      const dy = ((cd - ad) * (bx - ax) - (bd - ad) * (cx - ax)) / area;
      const from = max(0, Math.ceil(min(ay, by, cy) - 0.5));
      const to = min(h - 1, Math.ceil(max(ay, by, cy) - 0.5) - 1);
      for (let y = from; y <= to; y++) {
        const v = y + 0.5;
        let l = 1e9, r = -1e9;
        if ((ay <= v) !== (by <= v)) { const x = ax + ((v - ay) * (bx - ax)) / (by - ay); if (x < l) l = x; if (x > r) r = x; }
        if ((by <= v) !== (cy <= v)) { const x = bx + ((v - by) * (cx - bx)) / (cy - by); if (x < l) l = x; if (x > r) r = x; }
        if ((cy <= v) !== (ay <= v)) { const x = cx + ((v - cy) * (ax - cx)) / (ay - cy); if (x < l) l = x; if (x > r) r = x; }
        const s = max(0, Math.ceil(l - 0.5));
        const e = min(w - 1, Math.ceil(r - 0.5) - 1);
        let d = ad + (s + 0.5 - ax) * dx + (v - ay) * dy;
        for (let x = s, i = y * w + s; x <= e; x++, i++, d += dx) {
          if (d < near[i]) {
            if (!clear) near[i] = d;
            into[i] = t;
          }
        }
      }
    }
  }

  // How shut in each place is by what stands nearer beside it.
  const cw = W >> 1, ch = H >> 1, step = SS * 2;
  const shut = new Float32Array(cw * ch);
  if (!PIXEL) {
    const far = new Float32Array(cw * ch);
    for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) far[y * cw + x] = near[y * step * w + x * step + 1];
    const deep = 0.022 * (L.kind === 'bench' ? 8 : 1);
    const round = [];
    for (const [r, m] of [[1.5, 0.5], [4, 0.7]]) for (let i = 0; i < 6; i++) round.push([Math.round(cos(i * PI / 3 + r) * r), Math.round(sin(i * PI / 3 + r) * r), m]);
    for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) {
      const d = far[y * cw + x];
      if (d > 1e8) continue;
      let sum = 0;
      for (let i = 0; i < 12; i++) {
        const q = round[i];
        const a = x + q[0], b = y + q[1];
        if (a < 0 || b < 0 || a >= cw || b >= ch) continue;
        const gap = d - far[b * cw + a] - 0.0012;
        if (gap > 0) sum += (gap > deep ? 1 : gap / deep) * q[2] * (b < y ? 1.3 : 0.7);
      }
      shut[y * cw + x] = min(0.62, sum * 0.13);
    }
  }

  // The light: high, from the front left of the one looking.
  const lx = -0.36, ly = 0.74, lv = 0.57;
  const hx = -0.203, hy = 0.418, hv = 0.886;
  const grain = new Float32Array(1024);
  let roll = (L.seed * 7919 + 17) % 233280;
  for (let i = 0; i < 1024; i++) {
    roll = (roll * 9301 + 49297) % 233280;
    grain[i] = roll / 233280 - 0.5;
  }
  // The dot's colour over whatever is under it: `out` gets how much light
  // [red, green, blue, how solid] for a painted one, or its own colour.
  const out = [0, 0, 0, 0];
  let tone = 0;
  const seen = new Float32Array(9);
  function light(t, i, x, y) {
    const o = t * 9;
    const kind = table[of[t]];
    tone = kind.tone || 0;
    const c = kind.c;
    if (kind.flat) {
      out[0] = c[0]; out[1] = c[1]; out[2] = c[2]; out[3] = 1;
      if (kind.lit) for (let a = 0; a < 3; a++) out[a] = c[a] + (1 - c[a]) * 0.35;
      return;
    }
    let nx = way[o], ny = way[o + 1], nv = way[o + 2];
    if (!flat) {
      const ax = at[o], ay = at[o + 1], bx = at[o + 3], by = at[o + 4], cx = at[o + 6], cy = at[o + 7];
      const area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay);
      const px = x + 0.5 - ax, py = y + 0.5 - ay;
      const b = (px * (cy - ay) - (cx - ax) * py) / area;
      const g = ((bx - ax) * py - px * (by - ay)) / area;
      const a = 1 - b - g;
      nx = nx * a + way[o + 3] * b + way[o + 6] * g;
      ny = ny * a + way[o + 4] * b + way[o + 7] * g;
      nv = nv * a + way[o + 5] * b + way[o + 8] * g;
      const m = 1 / Math.sqrt(nx * nx + ny * ny + nv * nv + 1e-12);
      nx *= m; ny *= m; nv *= m;
    }
    const day = max(0, nx * lx + ny * ly + nv * lv);
    let glint = max(0, nx * hx + ny * hy + nv * hv);
    const dim = PIXEL ? 0 : shut[min(ch - 1, y / step | 0) * cw + min(cw - 1, x / step | 0)];
    let m, white;
    if (PIXEL) {
      const v = day + ny * 0.12;
      m = v > 0.72 ? 1.16 : v > 0.42 ? 0.96 : v > 0.16 ? 0.72 : 0.5;
      white = kind.metal && v > 0.8 ? 0.3 : 0;
    } else if (TOON) {
      const v = day + ny * 0.1 - dim * 0.8 + (tale ? grain[(x * 7 + (y >> 1) * 131) & 1023] * 0.1 : 0);
      m = v > 0.78 ? 1.1 : v > 0.4 ? 0.97 : v > 0.14 ? 0.76 : 0.58;
      glint = glint ** 24;
      white = kind.shine > 0.4 && glint > 0.55 ? (toy ? 0.55 : 0.3) * kind.shine : 0;
    } else {
      m = 0.5 + 0.17 * ny + 0.62 * day;
      if (kind.metal) {
        // Bare metal shows the sky above, a dark line where the ground
        // starts and a little of the ground.
        const e = ny > 0.05 ? 0.62 + 0.75 * ny * (1.35 - ny) : ny > -0.2 ? 0.5 + (ny + 0.2) * 0.5 : 0.62 + ny * 0.3;
        m = m * (1 - kind.metal * 0.6) + e * 1.25 * kind.metal * 0.6;
      }
      if (flat) {
        m += grain[(t >> 1) & 1023] * 0.1;
        white = 0;
      } else {
        // A little unevenness, and a rubbed edge where it turns away.
        m += grain[(x * 3 + y * 57) & 1023] * 0.022 + grain[((x >> 5) * 13 + (y >> 1) * 7) & 1023] * 0.05 * (kind.metal || L.wear);
        white = kind.shine * 0.55 * glint ** 28 + (ny > 0.35 && nv < 0.86 ? 0.1 + L.wear * 0.2 : 0);
      }
      m *= 1 - dim;
    }
    // Over a colour c this is c·(1 − solid) + light.
    if (m > 1) {
      white = max(white, (m - 1) * 0.7);
      m = 1;
    }
    if (tone) {
      const solid = 1 - m * (1 - white);
      const l = solid > 0 ? white / solid : 0;
      out[0] = l; out[1] = l; out[2] = l; out[3] = solid;
    } else {
      for (let a = 0; a < 3; a++) out[a] = c[a] * m * (1 - white) + white;
      out[3] = 1;
    }
  }

  // Each view as red, green and blue already times how solid it is.
  const shade = new Float32Array(W * H * 4);
  const cover = [null, new Float32Array(W * H), new Float32Array(W * H)];
  const lit = new Float32Array(cw * ch);
  let anyLit = false;
  const jump = 0.005 * (L.kind === 'bench' ? 6 : 1);
  const share = 1 / (SS * SS);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const p = (y * W + x) * 4;
    let last = -1, depth = 0, wasTone = 0, l0 = 0, l1 = 0, l2 = 0, l3 = 0;
    for (let j = 0; j < SS; j++) for (let i = 0; i < SS; i++) {
      const sx = x * SS + i, sy = y * SS + j;
      const q = sy * w + sx;
      const t = shown[q];
      if (t >= 0) {
        // One light does for dots of one surface.
        if (last < 0 || of[t] !== of[last] || Math.abs(near[q] - depth) > 0.0016 || flat) {
          if (t !== last) light(t, q, sx, sy);
          wasTone = tone;
          l0 = out[0]; l1 = out[1]; l2 = out[2]; l3 = out[3];
          if (TOON) {
            // A thin line where one piece ends in front of another.
            const a = sx > 1 ? near[q - 2] : 1e9, b = sx < w - 2 ? near[q + 2] : 1e9;
            const c = sy > 1 ? near[q - 2 * w] : 1e9, d = sy < h - 2 ? near[q + 2 * w] : 1e9;
            const mine = near[q];
            if ((mine - a > jump) || (mine - b > jump) || (mine - c > jump) || (mine - d > jump)) {
              const s = tale ? 0.62 : 0.72;
              const solid = 1 - (1 - l3) * (1 - s);
              l0 = (l0 * l3 * (1 - s) + INK[0] * s) / solid;
              l1 = (l1 * l3 * (1 - s) + INK[1] * s) / solid;
              l2 = (l2 * l3 * (1 - s) + INK[2] * s) / solid;
              l3 = solid;
            }
          }
          last = t; depth = near[q];
        }
        shade[p] += l0 * l3 * share; shade[p + 1] += l1 * l3 * share; shade[p + 2] += l2 * l3 * share; shade[p + 3] += l3 * share;
        if (wasTone) cover[wasTone][p >> 2] += share;
        if (table[of[t]].lit) {
          anyLit = true;
          lit[min(ch - 1, y >> 1) * cw + min(cw - 1, x >> 1)] += share * 0.25;
        }
      }
      if (pane[q] >= 0) {
        light(pane[q], q, sx, sy);
        const a = 0.2 + 0.35 * max(0, out[0] - 0.5);
        const solid = a * share;
        shade[p] = shade[p] * (1 - solid) + out[0] * solid; shade[p + 1] = shade[p + 1] * (1 - solid) + out[1] * solid;
        shade[p + 2] = shade[p + 2] * (1 - solid) + out[2] * solid; shade[p + 3] = shade[p + 3] * (1 - solid) + solid;
      }
    }
  }

  // Light spills a little from what glows.
  if (anyLit && !PIXEL && !flat) {
    const c = rgb(L.glow);
    const reach = future ? 4 : 2;
    let from = lit;
    for (const [dx, dy] of [[1, 0], [0, 1], [1, 0], [0, 1]]) {
      const to = new Float32Array(cw * ch);
      for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) {
        const v = from[y * cw + x];
        if (v === 0) continue;
        const each = v / (reach * 2 + 1);
        for (let r = -reach; r <= reach; r++) {
          const a = x + dx * r, b = y + dy * r;
          if (a >= 0 && b >= 0 && a < cw && b < ch) to[b * cw + a] += each;
        }
      }
      from = to;
    }
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const fx = max(0, min(cw - 1.001, (x - 0.5) / 2)), fy = max(0, min(ch - 1.001, (y - 0.5) / 2));
      const ix = fx | 0, iy = fy | 0, i = iy * cw + ix;
      const g = (from[i] * (1 - fx + ix) + from[i + 1] * (fx - ix)) * (1 - fy + iy) + (from[i + cw] * (1 - fx + ix) + from[i + cw + 1] * (fx - ix)) * (fy - iy);
      if (g < 0.004) continue;
      const s = min(0.7, g * (future ? 1.3 : 0.9));
      const p = (y * W + x) * 4;
      for (let a = 0; a < 3; a++) shade[p + a] = shade[p + a] * (1 - s) + c[a] * s;
      shade[p + 3] = shade[p + 3] * (1 - s) + s;
    }
  }

  // A line of ink round the outside.
  if (TOON || PIXEL) {
    const r = PIXEL ? 1 : toy ? 2.6 : 1.9;
    const ink = new Float32Array(W * H);
    const full = new Float32Array(W * H);
    for (let i = 0; i < W * H; i++) full[i] = max(min(1, shade[i * 4 + 3]), cover[1][i], cover[2][i]);
    const reach = Math.ceil(r);
    for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
      const i = y * W + x;
      const f = full[i];
      if (f < 0.05 || (full[i - 1] > 0.95 && full[i + 1] > 0.95 && full[i - W] > 0.95 && full[i + W] > 0.95)) continue;
      const thick = tale ? r * (0.75 + 0.9 * (grain[((x >> 3) * 5 + (y >> 3) * 37) & 1023] + 0.5) * 0.6) : r;
      for (let dy = -reach; dy <= reach; dy++) for (let dx = -reach; dx <= reach; dx++) {
        const a = x + dx, b = y + dy;
        if (a < 0 || b < 0 || a >= W || b >= H) continue;
        const s = PIXEL ? (Math.abs(dx) + Math.abs(dy) < 2 ? 1 : 0) : min(1, max(0, thick + 0.5 - Math.sqrt(dx * dx + dy * dy))) * f;
        const j = b * W + a;
        if (s > ink[j]) ink[j] = s;
      }
    }
    for (let i = 0; i < W * H; i++) {
      const s = ink[i] * (1 - full[i]);
      if (s <= 0) continue;
      const p = i * 4;
      for (let a = 0; a < 3; a++) shade[p + a] += INK[a] * s;
      shade[p + 3] = min(1, shade[p + 3] + s);
    }
  }

  // The views, one to a frame. A row of 8-bit numbers rounds what it is given
  // and keeps it from 0 to 255.
  const all = Array.from({ length: views }, () => new Uint8ClampedArray(W * H * 4));
  const [whole, over, first, second] = all;
  const [r1, g1, b1] = rgb(L.tones[0]), [r2, g2, b2] = rgb(L.tones[1]);
  for (let i = 0, p = 0; i < W * H; i++, p += 4) {
    const s = shade[p + 3], a = cover[1][i], b = cover[2][i];
    if (s + a + b === 0) continue;
    const under = (1 - s) * 255, solid = s + (a + b) * (1 - s), k = 1 / solid;
    whole[p] = (shade[p] * 255 + (r1 * a + r2 * b) * under) * k;
    whole[p + 1] = (shade[p + 1] * 255 + (g1 * a + g2 * b) * under) * k;
    whole[p + 2] = (shade[p + 2] * 255 + (b1 * a + b2 * b) * under) * k;
    whole[p + 3] = solid * 255;
    if (views === 1) continue;
    if (s > 0) {
      const k = 255 / s;
      over[p] = shade[p] * k; over[p + 1] = shade[p + 1] * k; over[p + 2] = shade[p + 2] * k; over[p + 3] = s * 255;
    }
    if (a > 0) {
      first[p] = first[p + 1] = first[p + 2] = 255; first[p + 3] = a * 255;
    }
    if (b > 0 && second) {
      second[p] = second[p + 1] = second[p + 2] = 255; second[p + 3] = b * 255;
    }
  }
  const sheet = new Sheet(W, H, { columns: 1 });
  all.forEach((view, i) => sheet.add(Canvas.fromPixels(view, W, H), ['whole', 'shade', 'main', 'second'][i]));
  // How many metres a view is across and down, where its middle is from the
  // hand that holds it or the place it is fitted, and its size in dots.
  const say = (v) => v.toFixed(5);
  console.log(`side on: ${say(W / scale)} ${say(H / scale)} ${say(W / scale / 2 - left)} ${say(top - H / scale / 2)} ${views} ${W} ${H}`);
  return sheet;
}

export default function build() {
  (weapons[L.kind] ?? parts[L.kind] ?? things[L.kind])();
  return picture();
}
]==]
