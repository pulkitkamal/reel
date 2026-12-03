precision highp float;
varying vec2 vUv;
float h1(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
float rr(vec2 p,vec2 c,vec2 hf,float r){vec2 d=abs(p-c)-hf+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
uniform sampler2D uTex;
void main(){
  float s=0.;
  for(int j=0;j<4;j++)for(int i=0;i<4;i++){
    vec2 o=(vec2(float(i),float(j))+.5)/4.-.5;
    s+=dot(texture2D(uTex,vUv+o/8.).rgb,vec3(.299,.587,.114));
  }
  gl_FragColor=vec4(vec3(s/16.),1.);
}