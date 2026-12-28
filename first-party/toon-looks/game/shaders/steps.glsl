// Toon Looks: the whole picture's light in flat steps, each colour keeping its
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
