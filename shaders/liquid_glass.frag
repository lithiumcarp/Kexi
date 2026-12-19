#version 460 core
#include <flutter/runtime_effect.glsl>

// Liquid lens after Kyant0/AndroidLiquidGlass (Apache-2.0, "backdrop"):
// Refraction lives in a rounded edge band, with a gentle split of red and
// blue at the corners. The body stays aligned with the backdrop.
uniform vec2 u_size;
uniform vec2 u_glass_origin;
uniform vec2 u_glass_size;
uniform float u_radius;
uniform float u_refraction;  // refraction amount, px
uniform float u_band;        // refraction height, px
uniform vec2 u_view_size;
uniform sampler2D u_texture;
out vec4 fragColor;

float sdRoundedRect(vec2 q, float r) {
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

float smoother(float t) {
  float z = clamp(t, 0.0, 1.0);
  return z * z * z * (z * (6.0 * z - 15.0) + 10.0);
}

vec2 gradSdRoundedRect(vec2 c, vec2 q, float blend) {
  vec2 s = vec2(c.x >= 0.0 ? 1.0 : -1.0, c.y >= 0.0 ? 1.0 : -1.0);
  float gx = smoother(0.5 + (q.x - q.y) / (2.0 * blend));
  vec2 inner = vec2(gx, 1.0 - gx);
  vec2 arc = normalize(max(q, vec2(0.0001)));
  float roundness = smoother(length(max(q, vec2(0.0))) / blend);
  return s * normalize(mix(inner, arc, roundness));
}

vec3 saturate3(vec3 c, float s) {
  float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
  return clamp(mix(vec3(l), c, s), 0.0, 1.0);
}

vec4 tap(vec2 p) {
  vec2 inset = 0.5 / u_size;
  vec2 uv = clamp(p / u_size, inset, 1.0 - inset);
  // The Impeller backdrop is a render-pass texture. Its origin matches
  // FlutterFragCoord on both Vulkan and OpenGLES.
  return texture(u_texture, uv);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  // All fragments use the same origin. An unknown render-pass extent has
  // no reliable offset, so sample it without bending the backdrop.
  vec2 tolerance = vec2(1.0);
  bool viewportInput = all(lessThanEqual(abs(u_size - u_view_size), tolerance));
  bool surfaceInput = all(lessThanEqual(abs(u_size - u_glass_size), tolerance));
  if (!viewportInput && !surfaceInput) {
    fragColor = tap(p);
    return;
  }
  vec2 origin = viewportInput ? u_glass_origin : vec2(0.0);
  vec2 halfSize = u_glass_size * 0.5;
  float radius = min(u_radius, min(halfSize.x, halfSize.y));
  vec2 c = (p - origin) - halfSize;
  vec2 q = abs(c) - (halfSize - vec2(radius));
  float sd = sdRoundedRect(q, radius);
  float height = max(u_band, 1.0);
  if (sd <= -height || u_refraction <= 0.0) {
    fragColor = tap(p);
    return;
  }
  float t = smoother(1.0 + min(sd, 0.0) / height);
  // Zero first and second derivatives at both ends. Even at the peak, the
  // displacement slope stays below one, so the edge cannot fold over itself.
  float d = t * min(u_refraction, height * 0.43);
  vec2 normal = gradSdRoundedRect(c, q, max(0.4, min(height, radius) * 0.40));
  vec4 base = tap(p - d * normal);
  fragColor = vec4(min(saturate3(base.rgb, 1.0 + t * 0.08), vec3(base.a)), base.a);
}
