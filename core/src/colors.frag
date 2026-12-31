#version 320 es
// Written by skerry-core colors. %(note)s
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
uniform int wl_output;
layout(location = 0) out vec4 fragColor;

vec3 lin(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 enc(vec3 c) { return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }

void main() {
    vec4 px = texture(tex, v_texcoord);
    vec3 c = clamp(px.rgb, 0.0, 1.0);
    float hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b));
    float strength = 0.0;
    mat3 exact = mat3(1.0), rich = mat3(1.0);
    bool on = false;
%(cases)s
    // Greys have nothing to gain and stay as they are.
    if (on && hi - lo > 0.0005) {
        vec3 l = lin(c);
        float sat = (hi - lo) / hi;
        // Skin: from red to yellow, not very saturated. It gets less than the rest.
        float warm = c.r >= c.g && c.g >= c.b ? (c.g - c.b) / (hi - lo) : 0.0;
        float skin = smoothstep(0.15, 0.35, warm) * (1.0 - smoothstep(0.7, 0.95, warm)) * smoothstep(0.1, 0.25, sat) * (1.0 - smoothstep(0.55, 0.8, sat));
        // From what the panel does by itself towards the richer colour, only as far as the panel reaches: a pure
        // colour is already at the edge and stays there, everything below it gains.
        vec3 d = mix(rich * l, exact * l, strength > 0.0 ? max(skin, 1.0 - strength) : 1.0) - l;
        vec3 room = mix(l / max(-d, 1e-6), (1.0 - l) / max(d, 1e-6), step(0.0, d));
        float most = max(min(room.r, min(room.g, room.b)), 0.0);
        vec3 o = l + d * (strength > 0.0 ? 1.0 - exp(-most * 1.6) : min(1.0, most));
        c = enc(clamp(o, 0.0, 1.0));
    }
    // Less than half a step of noise: whole steps stay whole, everything between two steps is spread instead of banded.
    vec2 at = gl_FragCoord.xy;
    vec3 noise = vec3(fract(52.9829189 * fract(dot(at, vec2(0.06711056, 0.00583715)))), fract(52.9829189 * fract(dot(at + 47.0, vec2(0.06711056, 0.00583715)))), fract(52.9829189 * fract(dot(at + 113.0, vec2(0.06711056, 0.00583715)))));
    fragColor = vec4(c + (noise - 0.5) * 0.98 / %(steps)s, px.a);
}
