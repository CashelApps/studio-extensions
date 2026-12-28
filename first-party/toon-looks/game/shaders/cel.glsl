// Toon Looks: light in flat steps, a coloured shade where light doesn't reach,
// a bright rim on the lit side and a hard shine. Worn as their "shader" by the
// game's materials Toon Looks turns toon and by the paints it gives plain
// shapes; the engine keeps shadows, ambient light and fog, and each material
// keeps its own colour and pictures.
uniform float bands = 3.0;
uniform float softness = 0.08;
uniform vec3 shade = vec3(0.42, 0.40, 0.62);
uniform float rim = 0.25;
uniform float shine = 0.3;

void main() {}

void light() {
    float lit = (dot(NORMAL, LIGHT) * 0.5 + 0.5) * ATTENUATION;
    float x = lit * bands;
    float f = fract(x);
    float level = min((x - f + smoothstep(1.0 - max(softness, 0.001), 1.0, f)) / max(bands - 1.0, 1.0), 1.0);
    vec3 glow = LIGHT_COLOR / 3.14159265;
    float edge = step(0.72, 1.0 - max(dot(NORMAL, VIEW), 0.0));
    DIFFUSE_LIGHT += (mix(shade, vec3(1.0), level) + rim * edge * level) * glow;
    vec3 half_way = normalize(LIGHT + VIEW);
    SPECULAR_LIGHT += shine * step(0.96, max(dot(NORMAL, half_way), 0.0)) * ATTENUATION * glow;
}
