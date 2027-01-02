#include <flutter/runtime_effect.glsl>

// First two floats and first texture are supplied by ImageFilter.shader.
uniform vec2 u_size;
uniform float u_strength;
uniform float u_radius;
uniform float u_softness;
uniform sampler2D u_backdrop;
out vec4 frag_color;

vec4 sampleBackdrop(vec2 p) {
  vec2 uv = clamp(p / u_size, vec2(0.001), vec2(0.999));
  #ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
  #endif
  return texture(u_backdrop, uv);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 halfSize = u_size * 0.5;
  float r = min(halfSize.x, halfSize.y) * u_radius;
  vec2 centered = p - halfSize;
  vec2 core = halfSize - vec2(r);
  vec2 q = abs(centered) - core;
  vec2 outside = max(q, vec2(0.0));
  float sdf = length(outside) + min(max(q.x, q.y), 0.0) - r;
  vec2 normal = sign(centered) * (length(outside) > 0.001
      ? normalize(outside)
      : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0)));

  // A curved meniscus: samples shift inward most at the bevel, then
  // gradually relax into the magnified center. The source is the live
  // composited backdrop, not a static image or simulated reflection.
  float edge = 1.0 - smoothstep(0.0, max(2.0, r * 0.72), abs(sdf));
  vec2 samplePoint = halfSize + centered * (1.0 - 0.018 * u_strength);
  samplePoint -= normal * (edge * edge) * r * 0.28 * u_strength;
  // Frost the center so scrolling ledger text never competes with labels,
  // while the narrow curved rim preserves live displaced background detail.
  float b = u_softness * min(u_size.x, u_size.y) * mix(1.0, 0.38, edge);
  vec4 c = sampleBackdrop(samplePoint) * 0.22;
  c += sampleBackdrop(samplePoint + vec2(b, 0.0)) * 0.12;
  c += sampleBackdrop(samplePoint - vec2(b, 0.0)) * 0.12;
  c += sampleBackdrop(samplePoint + vec2(0.0, b)) * 0.12;
  c += sampleBackdrop(samplePoint - vec2(0.0, b)) * 0.12;
  c += sampleBackdrop(samplePoint + vec2(b, b)) * 0.075;
  c += sampleBackdrop(samplePoint - vec2(b, b)) * 0.075;
  c += sampleBackdrop(samplePoint + vec2(b, -b)) * 0.075;
  c += sampleBackdrop(samplePoint + vec2(-b, b)) * 0.075;
  frag_color = c;
}
