#version 440
layout(location = 0) in vec2 uv;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float way;
    float mouth;
    float curve;
    vec4 area;
    vec2 spot;
    float across;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 size = area.zw;
    vec2 q = abs(uv * size - size * 0.5) - size * 0.5 + curve;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - curve;
    float soft = max(fwidth(d), 0.001);
    float a = clamp(0.5 - d / soft, 0.0, 1.0);
    color = texture(source, uv) * a * qt_Opacity * (1.0 - 0.9 * smoothstep(0.88, 1.0, way));
}
