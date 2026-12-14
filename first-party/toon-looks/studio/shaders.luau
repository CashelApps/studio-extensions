-- These sources match game/shaders/*.glsl. Keep both copies in step.
return {
	cel = [==[// Toon Looks: light in flat steps, a coloured shade where light doesn't reach,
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
]==],
	ink = [==[// Toon Looks: ink lines where the depth jumps (outlines round every model,
// imported ones too) and where a surface turns sharply (creases), thinning
// and fading with distance. The sky gets none.
uniform float width = 1.0;
uniform float strength = 1.0;
uniform vec3 ink = vec3(0.06, 0.05, 0.08);
uniform float fade = 80.0;
uniform float creases = 1.0;

vec3 facing(vec2 uv) {
    return texture(iChannel2, uv).xyz * 2.0 - 1.0;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec3 colour = texture(iChannel0, uv).rgb;
    float here = cashel_metres(uv);
    float near = 1.0 - smoothstep(fade * 0.25, fade, here);
    // At least a whole pixel across, so thin lines fade with distance
    // rather than stop where the step falls inside one pixel.
    vec2 px = max(width * max(near, 0.35), 1.0) / iResolution.xy;
    vec2 dx = vec2(px.x, 0.0);
    vec2 dy = vec2(0.0, px.y);
    float across = abs(cashel_metres(uv - dx) + cashel_metres(uv + dx) - 2.0 * here);
    float down = abs(cashel_metres(uv - dy) + cashel_metres(uv + dy) - 2.0 * here);
    float jump = (across + down) / max(here, 0.1);
    vec3 n = facing(uv);
    float turn = 4.0 - dot(n, facing(uv - dx)) - dot(n, facing(uv + dx))
        - dot(n, facing(uv - dy)) - dot(n, facing(uv + dy));
    float edge = max(smoothstep(0.04, 0.16, jump), creases * smoothstep(0.6, 1.6, turn));
    edge = clamp(edge * strength * near, 0.0, 1.0);
    fragColor = vec4(mix(colour, ink, edge), 1.0);
}
]==],
	steps = [==[// Toon Looks: the whole picture's light in flat steps, each colour keeping its
// hue, with a little more saturation: a cel look that reaches every model,
// imported ones too.
uniform float levels = 4.0;
uniform float softness = 0.15;
uniform float saturation = 1.15;

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec3 colour = texture(iChannel0, uv).rgb;
    float value = max(max(colour.r, colour.g), colour.b);
    float x = value * levels;
    float f = fract(x);
    float s = max(softness, 0.001) * 0.5;
    float stepped = (x - f + smoothstep(0.5 - s, 0.5 + s, f)) / levels;
    vec3 flat_colour = colour / max(value, 0.0001) * stepped;
    float grey = dot(flat_colour, vec3(0.2126, 0.7152, 0.0722));
    fragColor = vec4(clamp(mix(vec3(grey), flat_colour, saturation), 0.0, 1.0), 1.0);
}
]==],
	halftone = [==[// Toon Looks: comic-book dots in the shade, bigger where it is darker, on a
// screen turned to an angle as a printed page's is.
uniform float size = 6.0;
uniform float angle = 0.785;
uniform float darkness = 0.6;
uniform vec3 ink = vec3(0.08, 0.06, 0.1);

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec3 colour = texture(iChannel0, uv).rgb;
    float light = dot(colour, vec3(0.2126, 0.7152, 0.0722));
    float s = sin(angle);
    float c = cos(angle);
    vec2 p = vec2(c * fragCoord.x - s * fragCoord.y, s * fragCoord.x + c * fragCoord.y) / max(size, 1.0);
    vec2 cell = fract(p) - 0.5;
    float radius = sqrt(clamp(1.0 - light / 0.5, 0.0, 1.0)) * 0.55;
    float spot = 1.0 - smoothstep(radius - 0.08, radius + 0.08, length(cell));
    fragColor = vec4(mix(colour, ink, spot * darkness), 1.0);
}
]==],
	hatch = [==[// Toon Looks: pencil hatching in the shade on warm paper, the lines crossing
// where it is darkest, with a still grain in the paper.
uniform float spacing = 5.0;
uniform float darkness = 0.7;
uniform vec3 paper = vec3(0.96, 0.93, 0.86);
uniform vec3 lead = vec3(0.18, 0.17, 0.2);
uniform float tint = 0.5;

float line(float t) {
    return 1.0 - smoothstep(0.15, 0.4, abs(fract(t) - 0.5) * 2.0);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec3 colour = texture(iChannel0, uv).rgb;
    float light = dot(colour, vec3(0.2126, 0.7152, 0.0722));
    float gap = max(spacing, 2.0);
    float first = line((fragCoord.x + fragCoord.y) / gap) * (1.0 - smoothstep(0.35, 0.6, light));
    float second = line((fragCoord.x - fragCoord.y) / gap) * (1.0 - smoothstep(0.12, 0.3, light));
    float grain = fract(sin(dot(fragCoord, vec2(12.9898, 78.233))) * 43758.5453);
    vec3 base = mix(paper, colour, tint) * (0.96 + 0.04 * grain);
    fragColor = vec4(mix(base, lead, max(first, second) * darkness), 1.0);
}
]==],
}
