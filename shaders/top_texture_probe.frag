#version 460 core
#include <flutter/runtime_effect.glsl>
uniform vec2 u_size;
uniform vec2 u_origin;
uniform vec2 u_extent;
uniform float u_full_end;
uniform float u_sigma;
uniform vec2 u_direction;
uniform float u_active_start;
uniform float u_active_end;
uniform float u_cutoff;
uniform float u_edge_inset;
uniform float u_clear_sigma;
uniform sampler2D u_texture;
out vec4 fragColor;
void main() {
 vec4 previous = texture(u_texture, FlutterFragCoord().xy / u_size);
 float mark=dot(u_origin+u_extent,vec2(.001))+u_full_end+u_sigma+u_direction.y+u_active_start+u_active_end+u_cutoff+u_edge_inset+u_clear_sigma;
 fragColor=vec4(u_size.x/4096.,u_size.y/4096.,u_direction.x>.5?previous.r:0.,clamp(1.-abs(mark)*.0000001,.999,1.));
}
