// River Tools' water surface: long streaks that run downstream with the
// water, and white foam where it is fast, shallow or tumbling. The
// current gives the direction and speed even across level ground.
// The engine still moves the water, floats things on it, lights it
// and draws what is under it and its reflections: this only shades it.
varying vec3 vWorldNormal;
varying vec3 vWorldPosition;

// How much white water to draw: 0 for none, 1 for all of it. It is a
// knob tune_game_settings tries.
uniform float foam_amount = 1.0;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void main() {
  vec3 n = normalize(vWorldNormal);
  float steep = length(n.xz);
  vec2 current = cashel_waterFlow;
  float speed = length(current);
  vec2 along = speed > 0.001 ? current / speed : vec2(0.0, 1.0);
  vec2 across = vec2(-along.y, along.x);
  vec2 p = vWorldPosition.xz;
  float s = dot(p, along);
  float c = dot(p, across);
  float streaks = noise(vec2(s * 0.35 - time * speed * 0.35, c * 2.2));
  streaks = smoothstep(0.62, 0.95, streaks);
  float shallow = 1.0 - smoothstep(0.15, 0.9, cashel_waterDepth);
  float rough = smoothstep(0.02, 0.12, steep);
  float churn = noise((p - current * time) * 1.7);
  float foam = clamp(streaks * 0.35 + (shallow * 0.6 + rough * 0.8) * churn, 0.0, 1.0) * foam_amount;
  cashel_foam = max(cashel_foam, foam);
  csm_Roughness = mix(csm_Roughness, max(csm_Roughness, 0.25), foam);
  csm_DiffuseColor.rgb *= 1.0 + 0.15 * streaks;
}
