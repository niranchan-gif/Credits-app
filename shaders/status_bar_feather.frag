#include <flutter/runtime_effect.glsl>

// Input is a strongly Gaussian-blurred live backdrop. No sharp-source
// texture, glyph edge, or displaced duplicate is sampled in this pass.
uniform vec2 u_size;
uniform float u_height_px;
uniform sampler2D u_backdrop;
out vec4 frag_color;

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 uv = clamp(p / u_size, vec2(0.0), vec2(1.0));
  float height = max(1.0, min(u_height_px, u_size.y));
  float y = clamp(p.y / height, 0.0, 1.0);
  // Preserve a fully filtered status region; reveal the actual content
  // only at its lower boundary, rather than reflecting its text.
  float opacity = 1.0 - smoothstep(0.76, 1.0, y);
  #ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
  #endif
  frag_color = texture(u_backdrop, uv) * opacity;
}
