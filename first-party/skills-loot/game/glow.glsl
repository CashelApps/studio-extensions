// Skills and Loot's light: soft in the middle and gone at its edges, for
// flashes, bolts and shots. It fades as `progress` goes from 0 to 1.
uniform vec3 tint = vec3(1.0, 0.75, 0.4);
uniform float progress = 0.0;
varying vec3 vNormal;
varying vec3 vViewPosition;

void main() {
  float facing = abs(dot(normalize(vNormal), normalize(vViewPosition)));
  float core = pow(facing, 5.0);
  float halo = pow(facing, 1.6) * 0.55;
  float left = 1.0 - progress;
  vec3 light = mix(tint * 1.6, vec3(1.0) + tint * 2.6, core);
  gl_FragColor = vec4(light, clamp((core + halo) * left, 0.0, 1.0));
}
