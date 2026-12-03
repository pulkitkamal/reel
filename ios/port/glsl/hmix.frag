precision highp float;
varying vec2 vUv;
float h1(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
float rr(vec2 p,vec2 c,vec2 hf,float r){vec2 d=abs(p-c)-hf+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
uniform sampler2D uA,uB,uC,uD;
void main(){vec2 a=texture2D(uA,vUv).rg;gl_FragColor=vec4((.55*a.x+.65*texture2D(uB,vUv).r+.45*texture2D(uC,vUv).r)/1.65,texture2D(uD,vUv).r,a.y,1.);}