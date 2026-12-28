// Toon Looks: pencil hatching in the shade on warm paper, the lines crossing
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
