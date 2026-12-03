precision highp float;
varying vec2 vUv;
float h1(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
float rr(vec2 p,vec2 c,vec2 hf,float r){vec2 d=abs(p-c)-hf+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
uniform sampler2D uTex;uniform vec2 uPx;
vec4 hot(vec2 q){
  vec3 c=texture2D(uTex,q).rgb;
  float mx=max(c.r,max(c.g,c.b)),lum=dot(c,vec3(.299,.587,.114));
  float h=smoothstep(.955,.995,mx)*smoothstep(.60,.85,lum);
  return vec4(c*h,h);
}
void main(){
  gl_FragColor=(hot(vUv+uPx*vec2(-1.,-1.))+hot(vUv+uPx*vec2(1.,-1.))+hot(vUv+uPx*vec2(-1.,1.))+hot(vUv+uPx*vec2(1.,1.)))*.25;
}