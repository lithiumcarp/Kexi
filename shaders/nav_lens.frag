#version 460 core
#include <flutter/runtime_effect.glsl>
// Circular refraction and spectral dispersion adapted from Quota Glass (MIT)
// and Kyant Backdrop, Copyright 2025 Kyant (Apache-2.0). See assets/licenses.
uniform vec2 u_size;
uniform vec2 u_origin;
uniform vec2 u_glass_size;
uniform float u_radius;
uniform float u_width;
uniform float u_amount;
uniform float u_dispersion;
uniform float u_depth;
uniform sampler2D u_texture;
out vec4 fragColor;

float sd(vec2 q, vec2 halfSize, float radius) {
  vec2 d = abs(q) - (halfSize - vec2(radius));
  return length(max(d, vec2(0))) + min(max(d.x,d.y),0.0) - radius;
}
float smoother(float t) {
  float z = clamp(t, 0.0, 1.0);
  return z * z * z * (z * (6.0 * z - 15.0) + 10.0);
}
vec2 normal(vec2 q, vec2 halfSize, float radius) {
  vec2 d = abs(q) - (halfSize - vec2(radius));
  vec2 s = vec2(q.x >= 0.0 ? 1.0 : -1.0, q.y >= 0.0 ? 1.0 : -1.0);
  float blend = max(0.4, min(u_width, radius) * 0.40);
  float gx = smoother(0.5 + (d.x - d.y) / (2.0 * blend));
  vec2 wall = vec2(gx, 1.0 - gx);
  vec2 arc = normalize(max(d, vec2(0.0001)));
  float roundness = smoother(length(max(d, vec2(0.0))) / blend);
  return s * normalize(mix(wall, arc, roundness));
}
vec4 sampleAt(vec2 p) {
  return texture(u_texture, clamp(p/u_size, vec2(.5)/u_size, vec2(1.0)-vec2(.5)/u_size));
}
void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 h = u_glass_size * .5;
  vec2 q = p - u_origin - h;
  float s = sd(q, h, u_radius);
  if(s<=-u_width || u_amount<=0.0) { fragColor = sampleAt(p); return; }
  float eased = smoother(1.0 + min(s,0.0)/max(u_width,.001));
  float amount = eased*min(u_amount, u_width*0.43);
  vec2 n = normalize(normal(q,h,u_radius) + u_depth*q/max(length(q),.001));
  vec2 t = p - amount*n;
  vec2 spread = -amount*n*u_dispersion*(q.x*q.y/max(h.x*h.y,.001));
  vec4 red = sampleAt(t+spread);
  vec4 orange = sampleAt(t+spread*(2.0/3.0));
  vec4 yellow = sampleAt(t+spread*(1.0/3.0));
  vec4 green = sampleAt(t);
  vec4 cyan = sampleAt(t-spread*(1.0/3.0));
  vec4 blue = sampleAt(t-spread*(2.0/3.0));
  vec4 purple = sampleAt(t-spread);
  float a=(red.a+orange.a+yellow.a+green.a+cyan.a+blue.a+purple.a)/7.0;
  vec3 rgb=vec3((red.r+orange.r+yellow.r)/3.5+purple.r/7.0,
    orange.g/7.0+(yellow.g+green.g+cyan.g)/3.5,(cyan.b+blue.b+purple.b)/3.0);
  fragColor=vec4(min(rgb,vec3(a)),a);
}
