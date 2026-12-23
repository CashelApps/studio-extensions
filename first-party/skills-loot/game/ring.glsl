// Skills and Loot's mark on the ground: a circle, or a slice of one, that
// closes in as a warning or bursts outward and fades.
//   tint      its colour
//   progress  how far through its life it is, from 0 to 1
//   form      x is 1 for a warning and 0 for a burst; y is the share of a
//             circle it covers, for a cone in front of its user
uniform vec3 tint = vec3(1.0, 0.6, 0.25);
uniform float progress = 0.0;
uniform vec2 form = vec2(0.0, 1.0);
varying vec2 vUv;

const float PI = 3.14159265;

float band(float at, float middle, float width) {
  return 1.0 - smoothstep(0.0, width, abs(at - middle));
}

void main() {
  vec2 p = vUv * 2.0 - 1.0;
  float r = length(p);
  // How far round from straight ahead, 0 to 1.
  float round = abs(atan(p.x, p.y)) / PI;
  float slice = form.y >= 0.999 ? 1.0 : 1.0 - smoothstep(form.y - 0.015, form.y, round);
  float inside = (1.0 - smoothstep(0.985, 1.0, r)) * slice;

  float rim = band(r, 0.965, 0.035);
  if (form.y < 0.999) {
    rim = max(rim, band(round, form.y - 0.012, 0.012) * step(0.08, r));
  }

  // A warning: a clear edge, and a fill that reaches it as it goes off.
  float reach = smoothstep(0.0, 1.0, progress);
  float fill = (1.0 - smoothstep(reach - 0.02, reach, r)) * (0.16 + 0.26 * r);
  float front = band(r, reach, 0.05) * 0.8;
  float warning = max(max(rim * 0.95, fill), front) * smoothstep(0.0, 0.08, progress);

  // A burst: a bright front that runs out ahead of its own fading trail.
  float out_to = 1.0 - pow(1.0 - progress, 3.0);
  float wave = band(r, out_to * 0.97, 0.05 + 0.05 * (1.0 - progress));
  float trail = smoothstep(out_to - 0.55, out_to, r) * (1.0 - step(out_to, r)) * 0.55;
  float burst = (wave + trail) * (1.0 - progress) * (1.0 - progress * 0.3);

  float strength = mix(burst, warning, form.x) * inside;
  vec3 glow = tint * (1.6 + 2.2 * max(front * form.x, wave * (1.0 - form.x)));
  gl_FragColor = vec4(glow, clamp(strength, 0.0, 1.0));
}
