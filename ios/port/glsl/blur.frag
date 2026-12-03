precision highp float;
varying vec2 vUv;
float h1(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
float rr(vec2 p,vec2 c,vec2 hf,float r){vec2 d=abs(p-c)-hf+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
uniform sampler2D uTex;uniform vec2 uDir;uniform float uThr;
vec3 s(vec2 uv){
  vec3 c=texture2D(uTex,uv).rgb;
  if(uThr>0.){c=c*c;c=max(c-uThr,0.)/(1.-uThr);c=sqrt(c);}
  return c;
}
void main(){
  vec3 c=s(vUv)*.227;
  c+=(s(vUv+uDir)+s(vUv-uDir))*.194;
  c+=(s(vUv+uDir*2.)+s(vUv-uDir*2.))*.122;
  c+=(s(vUv+uDir*3.)+s(vUv-uDir*3.))*.054;
  c+=(s(vUv+uDir*4.)+s(vUv-uDir*4.))*.016;
  gl_FragColor=vec4(c,1.);
}