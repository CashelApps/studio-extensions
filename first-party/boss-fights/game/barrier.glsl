// The wall of light that shuts an arena: it rises out of the ground, brightest
// where it stands on it, with slow strands running up and a soft top.
varying vec2 vUv;
varying vec3 vPosition;

// Its colour, linear, and how strongly it is drawn.
uniform vec4 tint = vec4(1.0, 0.22, 0.05, 1.0);
// 0 while the way is open and 1 while it is shut.
uniform float shut = 1.0;

float roll(vec2 p) {
  return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

float cloud(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(roll(i), roll(i + vec2(1.0, 0.0)), f.x), mix(roll(i + vec2(0.0, 1.0)), roll(i + vec2(1.0, 1.0)), f.x), f.y);
}

void main() {
  // Along the wall by where it stands, so two walls that meet join up.
  float along = vPosition.x + vPosition.z;
  // A wall's own picture runs from its top down.
  float up = 1.0 - vUv.y;
  float mist = cloud(vec2(along * 0.7, vPosition.y * 0.55 - time * 0.45)) * 0.6
    + cloud(vec2(along * 1.9 + 7.0, vPosition.y * 1.1 - time * 0.9)) * 0.4;
  float strand = pow(cloud(vec2(along * 3.2, vPosition.y * 0.25 - time * 0.7)), 4.0);
  // It rises as it shuts.
  float top = shut * (0.72 + 0.28 * mist);
  float there = 1.0 - smoothstep(top * 0.35, max(top, 0.001), up);
  float foot = exp(-up * 9.0);
  float line = exp(-abs(up - 0.012) * 160.0);
  float alpha = there * (0.16 + 0.34 * mist + 0.5 * strand) + (foot * 0.45 + line * 0.5) * shut;
  vec3 colour = tint.rgb * (0.9 + 1.1 * strand + 1.4 * foot) + vec3(0.35) * line;
  gl_FragColor = vec4(colour, clamp(alpha, 0.0, 0.92) * step(0.001, shut) * tint.w);
}
