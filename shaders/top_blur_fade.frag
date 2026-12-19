#version 460 core
#include <flutter/runtime_effect.glsl>
uniform vec2 u_size;
uniform float u_origin_y;
uniform float u_full_end;
uniform float u_height;
uniform sampler2D u_texture;
out vec4 fragColor;
void main() {
  vec2 p=FlutterFragCoord().xy;
  float start=clamp(u_full_end,0.0,u_height*.99999);
  float alpha=1.0-smoothstep(start,u_height,p.y-u_origin_y);
  // Exclude the intermediate texture's outer guard texel. Alpha then blends
  // the fixed native Gaussian back into the original live scene via srcOver.
  vec2 uv=clamp(p,vec2(1.5),u_size-vec2(1.5))/u_size;
  fragColor=texture(u_texture,uv)*alpha;
}
