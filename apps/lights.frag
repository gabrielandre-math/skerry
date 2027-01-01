#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float time; float power; float shape;
  vec2 size; float unit; float turn;
  vec4 one; vec4 two; vec4 three; vec4 ink;
  float rainbow; float corner; float px; float lit;
};
layout(binding = 1) uniform sampler2D words;
const float TAU = 6.2831853;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float wave(float x) { return 0.5 + 0.5 * cos(TAU * x); }
float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
// How strong the light is at a point, and where that point is in the rainbow.
vec2 lamp(vec2 uv) {
  vec2 c = uv - 0.5, cell = floor(uv * size / unit);
  float t = time, way = atan(c.y, c.x) / TAU, far = length(c * vec2(1.0, size.y / size.x * 1.6));
  if (shape < 0.5) return vec2(0.0);
  if (shape < 1.5) return vec2(1.0, uv.x);
  if (shape < 2.5) return vec2(0.06 + 0.94 * pow(wave(t * 0.28), 1.3), uv.x);
  if (shape < 3.5) return vec2(1.0, t * 0.12);
  if (shape < 4.5) { float d = turn < 0.5 ? uv.x : turn < 1.5 ? -uv.x : turn < 2.5 ? uv.y : -uv.y; return vec2(0.28 + 0.72 * wave(d * 1.4 - t * 0.4), d - t * 0.25); }
  if (shape < 5.5) { float d = turn < 0.5 ? -way : way; return vec2(0.12 + 0.88 * pow(wave(d - t * 0.38), 1.6), d - t * 0.25); }
  if (shape < 6.5) { float d = turn < 0.5 ? far : -far; return vec2(0.1 + 0.9 * pow(wave(d * 2.2 - t * 0.5), 2.0), d * 1.3 - t * 0.25); }
  if (shape < 7.5) { float k = hash(cell), f = t * (0.35 + 0.3 * k) + k * 9.0; float on = step(0.52, hash(cell + floor(f))); return vec2(on * exp(-fract(f) * 3.4), hash(cell + 3.0)); }
  if (shape < 8.5) { float row = floor(uv.y * 6.0), x = mod(row, 2.0) < 0.5 ? uv.x : 1.0 - uv.x, d = (row + x) / 6.0; return vec2(pow(fract(d - t * 0.13), 7.0), d - t * 0.13); }
  if (shape < 9.5) return vec2(1.0 - smoothstep(0.05, 0.3, abs(uv.y - 0.5 - 0.34 * sin(TAU * (uv.x * 1.2 - t * 0.3)))), uv.x - t * 0.1);
  if (shape < 10.5) { float k = hash(vec2(cell.x, 7.0)); return vec2(pow(1.0 - fract(t * (0.25 + 0.3 * k) + k * 5.0 - uv.y * 0.8), 5.0), k); }
  if (shape < 11.5) { float d = turn < 0.5 ? uv.x : 1.0 - uv.x; return vec2(pow(1.0 - fract(t * 0.3 - d), 6.0), d - t * 0.2); }
  if (shape < 12.5) { float k = hash(cell), f = t * (0.35 + 0.3 * k) + k * 9.0; return vec2(1.0 - step(0.6, hash(cell + floor(f))) * exp(-fract(f) * 3.4), uv.x); }
  // The edge of the assistant: each lamp by itself, all of them as one, and a light that only goes up and down.
  if (shape < 13.5) return vec2(0.62 + 0.38 * cos(TAU * (way - 2.0 * t / 5.2)), 0.0);
  if (shape < 14.5) return vec2(0.62 + 0.38 * cos(TAU * (-2.0 * t / 5.2)), 0.0);
  return vec2(0.62 + 0.38 * cos(TAU * (-2.0 * t / 5.2)), 0.0);
}
vec3 edge(float way) {
  vec3 w = pow(0.5 + 0.5 * cos(TAU * (way + time / 5.2 - vec3(0.0, 0.3333, 0.6667))), vec3(1.5));
  return (one.rgb * w.x + two.rgb * w.y + three.rgb * w.z) / (w.x + w.y + w.z);
}
void main() {
  vec2 uv = qt_TexCoord0, c = uv - 0.5, l = lamp(uv);
  vec3 color = one.rgb;
  if (rainbow > 0.5) color = 0.12 + 0.88 * clamp(abs(fract(l.y + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
  else if (shape > 12.5 && shape < 13.5) color = edge(atan(c.y, c.x) / TAU);
  else if (shape > 13.5 && shape < 14.5) color = edge(0.0);
  float a = l.x * power;
  if (lit > 0.0) {
    // The letters: the light comes through them, over what they look like with none.
    float word = texture(words, uv).a;
    fragColor = vec4(mix(ink.rgb * ink.a, color, a * lit) * word, mix(ink.a, 1.0, a * lit) * word) * qt_Opacity;
  } else {
    // Under the keys only: there is no light where the keyboard is just plastic.
    if (lit < 0.0) a *= texture(words, uv).a;
    else a *= 1.0 - smoothstep(-px, px, box(c * size, size * 0.5, corner));
    fragColor = vec4(color * a, a) * qt_Opacity;
  }
}
