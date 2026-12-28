// Skills and Loot's beam over a rare drop: brightest at the ground, with
// slow bands of light rising through it, and thin where the drop floats so
// what it is still shows.
uniform vec3 tint = vec3(1.0, 0.65, 0.25);
uniform float time;
varying vec2 vUv;
varying vec3 vNormal;
varying vec3 vViewPosition;

void main() {
  float facing = abs(dot(normalize(vNormal), normalize(vViewPosition)));
  // It stands on the ground at its own middle.
  float up = clamp(vUv.y * 2.0 - 1.0, 0.0, 1.0);
  float body = pow(facing, 2.2) * pow(1.0 - up, 2.2);
  float thin = mix(0.35, 1.0, smoothstep(0.1, 0.34, up));
  float rising = 0.75 + 0.25 * sin(up * 18.0 - time * 2.4);
  vec3 light = tint * (1.2 + 1.8 * pow(facing, 6.0));
  gl_FragColor = vec4(light, clamp(body * thin * rising * 0.8, 0.0, 1.0));
}
