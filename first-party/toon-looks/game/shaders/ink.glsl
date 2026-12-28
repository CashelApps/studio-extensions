// Toon Looks: ink lines where the depth jumps (outlines round every model,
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
