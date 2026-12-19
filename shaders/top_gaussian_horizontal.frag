#version 460 core
#include <flutter/runtime_effect.glsl>
uniform vec2 u_size;
uniform vec2 u_origin;
uniform vec2 u_extent;
uniform float u_full_end;
uniform float u_sigma;
uniform vec2 u_direction;
uniform float u_tail_start;
uniform float u_plane_padding;
uniform vec2 u_low_size;
uniform float u_cutoff;
uniform float u_reference;
uniform float u_prefilter;
uniform vec4 u_cache0;
uniform vec4 u_cache1;
uniform vec2 u_variance;
uniform vec2 u_scale;
uniform sampler2D u_texture;
out vec4 fragColor;

float radiusStrength(float y){
  float start=clamp(u_full_end,0.0,u_extent.y*.99999);
  float t=clamp((y-start)/max(u_extent.y-start,.0001),0.0,1.0);
  if(t<=0.0)return 1.0;
  if(t>=1.0)return 0.0;
  float eased=t*t*(3.0-2.0*t);
  return clamp((exp(2.5649493574615367*(1.0-eased))-1.0)/12.0,0.0,1.0);
}
vec4 source(vec2 p){
  // Composed-filter intermediates have an outer guard texel. Repeating that
  // texel inside the kernel darkens screen edges; repeat the valid neighbour.
  // The original prepass still samples its full half-texel-centred source.
  const bool original=false;
  float inset=original?.5:1.5;
  vec2 lo=vec2(inset),hi=u_size-vec2(inset);
  if(original){
    // A route's fractional horizontal translation leaves pixels outside its
    // live page. Extend the valid page edge, never the temporary frame margin.
    lo.x=min(max(lo.x,u_origin.x+1.5),hi.x);
    hi.x=min(hi.x,u_origin.x+u_extent.x-1.5);
    hi.x=max(hi.x,lo.x);
  }
  return texture(u_texture,clamp(p,lo,hi)/u_size);
}
// Anti-alias the ORIGINAL source exactly once before the coarse lattice.
// Discrete Gaussian prefilters folded through bilinear sampling: 4/9 reads.
vec4 lowpass(vec2 p){
  if(u_prefilter<.5){
    const float d=.478;
    return (source(p+vec2(d,d))+source(p+vec2(d,-d))+
      source(p+vec2(-d,d))+source(p-vec2(d,d)))*.25;
  }
  const float d=1.3209,center=.3036,side=.3482;
  vec4 value=source(p)*center*center;
  value+=(source(p+vec2(d,0))+source(p-vec2(d,0))+
    source(p+vec2(0,d))+source(p-vec2(0,d)))*center*side;
  value+=(source(p+vec2(d,d))+source(p+vec2(d,-d))+
    source(p+vec2(-d,d))+source(p-vec2(d,d)))*side*side;
  return value;
}
// Samples are always adjacent texels in the INPUT plane. Folding the two
// Gaussian weights into a bilinear read is valid at both resolutions.
vec4 gaussian(vec2 p,float sigma,vec2 direction,vec2 lo,vec2 hi){
  lo=max(lo,vec2(1.5));hi=min(hi,u_size-vec2(1.5));
  vec4 value=texture(u_texture,clamp(p,lo,hi)/u_size);
  if(sigma<.15)return value;
  float radius=min(ceil(u_cutoff*sigma),256.0);
  float q=exp(-.5/(sigma*sigma)),qStep=q*q,previous=1.0,weightSum=1.0;
  for(int i=0;i<128;i++){
    float x=float(2*i+1);if(x>radius)break;
    float a=previous*q;q*=qStep;
    float b=a*q;q*=qStep;previous=b;
    if(x+1.0>radius)b=0.0;
    float weight=a+b,offset=x+b/max(weight,.0000001);
    value+=(texture(u_texture,clamp(p+direction*offset,lo,hi)/u_size)+
      texture(u_texture,clamp(p-direction*offset,lo,hi)/u_size))*weight;
    weightSum+=2.0*weight;
  }
  return value/weightSum;
}
void main(){
  vec2 p=FlutterFragCoord().xy,local=p-u_origin;
  const bool prepass=false;
  vec2 scale=u_scale;
  float halo=u_cache0.x;
  vec2 plane=u_cache0.yz;
  float tailSigma=u_cache0.w;
  float tailHalo=u_cache1.x;
  float rawTop=u_cache1.y;
  float rawLength=u_cache1.z;
  float rawStart=u_origin.y+u_cache1.w;
  // A very small intermediate/viewport uses the dense Gaussian, retaining a
  // continuous radius instead of constructing overlapping or inverted planes.
  bool dense=u_reference>.5||u_low_size.x<3.0||u_low_size.y<3.0||
    plane.x+2.0>u_size.x||rawTop+rawLength+2.0>u_size.y;
  if(dense){fragColor=gaussian(p,u_sigma*radiusStrength(local.y),vec2(1,0),vec2(.5),u_size-vec2(.5));return;}
  float preVariance=u_prefilter<.5?.478:1.367;
  // Compensate discrete prefilter and bilinear reconstruction variance. The
  // finite, multi-scale kernels are compared against a dense Gaussian control.
  vec2 variance=u_variance;
  // Allow the compositor's fractional clip rounding without a black edge.
  if(local.x< -2.0||local.y< -2.0||local.x>u_extent.x+2.0||local.y>u_extent.y+2.0){fragColor=vec4(0);return;}
  local=clamp(local,vec2(.5),u_extent-vec2(.5));p=u_origin+local;
  float sigma=u_sigma*radiusStrength(local.y);
  float blend=smoothstep(tailSigma*.60,tailSigma,sigma);
  vec4 coarse=vec4(0),fine=vec4(0);
  if(blend>0.0){
    vec2 center=(local+vec2(halo))*scale;
    float residual=sqrt(max(0.0,sigma*sigma-variance.x))*scale.x;
    coarse=gaussian(center,residual,vec2(1,0),vec2(.5),plane-vec2(.5));
  }
  if(blend<1.0){
    vec2 center=vec2(p.x,rawTop+tailHalo+local.y-u_tail_start);
    fine=gaussian(center,sigma,vec2(1,0),vec2(.5,rawTop+tailHalo-1.5),
      vec2(u_size.x-.5,rawTop+rawLength-.5));
  }
  // Gaussian radius varies, opacity does not simulate the gradient. Preserve
  // premultiplied alpha, including page transitions on a translucent source.
  fragColor=mix(fine,coarse,blend);
}
