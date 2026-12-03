precision highp float;
varying vec2 vUv;
float h1(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
float rr(vec2 p,vec2 c,vec2 hf,float r){vec2 d=abs(p-c)-hf+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
uniform sampler2D uTex;uniform vec2 uPx;
float mx(vec2 o){vec3 c=texture2D(uTex,vUv+o*uPx).rgb;return max(c.r,max(c.g,c.b));}
void main(){float m=max(max(mx(vec2(-.5,-.5)),mx(vec2(.5,-.5))),max(mx(vec2(-.5,.5)),mx(vec2(.5,.5))));   // the brightest of the four picture pixels: a thin neon tube still counts as burnt out
  vec3 c=texture2D(uTex,vUv).rgb;
  gl_FragColor=vec4(smoothstep(.93,.995,m),dot(c,vec3(.3,.5,.2)),0.,1.);}