#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 uv;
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
void main() {
    uv = qt_MultiTexCoord0;
    // To the left or right it is the same pour, with the axes swapped.
    bool turned = across > 0.5;
    vec4 box = turned ? area.yxwz : area;
    vec2 goal = turned ? spot.yx : spot;
    vec2 at = turned ? uv.yx : uv;
    float bottom = box.y + box.w;
    bool below = goal.y > box.y + box.w * 0.5;
    float back = below ? box.y : bottom;
    float front = below ? bottom : box.y;
    float v = below ? at.y : 1.0 - at.y;
    // First the near edge is drawn to the icon, then the rest is poured after it.
    float bend = smoothstep(0.0, 0.46, way);
    // It gathers speed and goes in at full speed, so nothing hangs over the icon.
    float p = clamp((way - 0.16) / 0.84, 0.0, 1.0);
    float pour = p * p * (1.55 - 0.55 * p);
    float y = mix(mix(back, goal.y, pour), mix(front, goal.y, bend), v);
    float s = clamp(1.1 * (y - back) / (goal.y - back), 0.0, 1.0);
    float c = s * s * (3.0 - 2.0 * s) * bend;
    float l = mix(box.x, goal.x - mouth * 0.5, c);
    float r = mix(box.x + box.z, goal.x + mouth * 0.5, c);
    gl_Position = qt_Matrix * vec4(turned ? vec2(y, mix(l, r, at.x)) : vec2(mix(l, r, at.x), y), 0.0, 1.0);
}
