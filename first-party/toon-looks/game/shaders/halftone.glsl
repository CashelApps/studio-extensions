// Toon Looks: comic-book dots in the shade, bigger where it is darker, on a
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
