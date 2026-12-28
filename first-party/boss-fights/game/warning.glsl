// A warning on the ground: the shape an attack will hit, filling up as the
// strike comes, then a flash as it lands. It is worked out from the shape's
// own numbers, so its edge is sharp at any size and is the edge that hurts.
varying vec2 vUv;

// The shape's number (1 circle, 2 ring, 3 cone, 4 line, 5 cross, 6 shot)
// and 8 times its look (0 clean, 1 runes, 2 stripes, 3 pixels); how far out
// it reaches, its hole, and a cone's whole angle in radians.
uniform vec4 form = vec4(1.0, 2.5, 0.0, 1.57);
// The plane's own two sides, and a line's or cross's length and width, metres.
uniform vec4 area = vec4(6.0, 6.0, 8.0, 1.5);
// Its colour, linear, and how strongly it is drawn.
uniform vec4 tint = vec4(1.0, 0.05, 0.02, 1.0);
// 0 as the warning begins, 1 as the strike lands and 2 once that has faded.
uniform float fill = 0.0;

float slab(vec2 p, vec2 most) {
  vec2 d = abs(p) - most;
  return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// How far a point is outside the shape's edge (below 0 inside it), and how
// far along the strike it lies, 0 to 1.
vec2 lie(vec2 p, float kind) {
  float r = length(p);
  if (kind < 1.5) {
    return vec2(r - form.y, r / form.y);
  }
  if (kind < 2.5) {
    float wide = max(form.y - form.z, 0.01);
    return vec2(abs(r - (form.y + form.z) * 0.5) - wide * 0.5, (r - form.z) / wide);
  }
  if (kind < 3.5) {
    if (form.w > 6.28) {
      return vec2(r - form.y, r / form.y);
    }
    float a = form.w * 0.5;
    vec2 c = vec2(cos(a), sin(a));
    vec2 q = vec2(p.x, abs(p.y));
    float side = length(q - c * clamp(dot(q, c), 0.0, form.y));
    float out_ = c.x * q.y - c.y * q.x;
    return vec2(max(r - form.y, side * (out_ < 0.0 ? -1.0 : 1.0)), r / form.y);
  }
  if (kind > 4.5 && kind < 5.5) {
    float d = min(slab(p, vec2(area.z, area.w * 0.5)), slab(p, vec2(area.w * 0.5, area.z)));
    return vec2(d, max(abs(p.x), abs(p.y)) / area.z);
  }
  return vec2(slab(p, vec2(area.z, area.w) * 0.5), p.x / area.z + 0.5);
}

void main() {
  float look = floor(form.x / 8.0 + 0.01);
  float kind = form.x - look * 8.0;
  vec2 p = (vUv - 0.5) * area.xy;
  if (look > 2.5) {
    // Pixels: the shape in squares of an eighth of a metre.
    p = (floor(p * 8.0) + 0.5) / 8.0;
  }
  vec2 s = lie(p, kind);
  float d = s.x;
  float soft = look > 2.5 ? 0.002 : max(fwidth(d), 0.012);
  float warn = min(fill, 1.0);
  float gone = clamp(fill - 1.0, 0.0, 1.0);

  float inside = 1.0 - smoothstep(-soft, soft, d);
  float line = 1.0 - smoothstep(0.045, 0.045 + soft * 2.0, abs(d + 0.05));
  // Light gathers along the edge.
  float rim = exp(min(d, 0.0) * 2.2);
  float swept = 1.0 - smoothstep(-0.01, 0.01, s.y - warn);
  float front = exp(-abs(s.y - warn) * 22.0) * swept;

  float mark = 0.0;
  if (look > 0.5 && look < 1.5) {
    // Runes: two thin lines and a turning band of strokes inside the edge.
    float round_ = atan(p.y, p.x) / 6.2832 + time * 0.03;
    float along = kind < 3.5 ? round_ * floor(form.y * 9.0) : (p.x + p.y) * 1.6 + time * 0.25;
    float stroke = step(0.35, fract(along)) * step(fract(along * 0.5 + 0.2), 0.8);
    float band = smoothstep(0.02, 0.05, -d - 0.16) * (1.0 - smoothstep(0.02, 0.05, -d - 0.36));
    float second = 1.0 - smoothstep(0.02, 0.02 + soft * 2.0, abs(d + 0.46));
    mark = max(band * stroke * 0.75, second * 0.7);
  } else if (look > 1.5 && look < 2.5) {
    // Stripes, as round a danger zone.
    mark = smoothstep(0.42, 0.5, abs(fract((p.x + p.y) * 0.9 - time * 0.35) - 0.5) * 2.0) * 0.32;
  }

  // The last moments beat, so a player hears the strike coming with their eyes.
  float beat = 1.0 + 0.35 * sin(time * 26.0) * smoothstep(0.72, 0.95, warn);
  float shown = smoothstep(0.0, 0.05, fill);
  float alpha = inside * (0.13 + 0.25 * rim + 0.2 * swept + 0.4 * front + mark) + line * 0.9 * beat;
  vec3 colour = tint.rgb * (1.1 + 0.9 * line * beat + 0.8 * front * inside + mark);
  colour += vec3(0.18) * line;

  if (gone > 0.0) {
    // The blow: its own colour burning hot at the edge, never a white sheet,
    // which in a dark game would hide the ground and everyone on it.
    float flash = pow(1.0 - gone, 2.5);
    float fade = 1.0 - smoothstep(0.0, 1.0, gone);
    alpha = inside * ((0.4 + 0.35 * rim) * flash + 0.18 * fade * rim) + line * fade;
    colour = tint.rgb * (1.2 + 1.3 * flash) + vec3(0.3) * flash * (0.3 + 0.7 * rim) + vec3(0.4) * line * flash;
  }
  gl_FragColor = vec4(colour, clamp(alpha, 0.0, 1.0) * shown * tint.w);
}
