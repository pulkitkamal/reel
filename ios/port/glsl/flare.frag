precision highp float;
varying vec2 vUv;
float h1(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
float rr(vec2 p,vec2 c,vec2 hf,float r){vec2 d=abs(p-c)-hf+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
uniform vec4 uS[3],uC[3];uniform vec2 uAsp;uniform float uA,uSeedF;
float lp(vec2 q,float e){q=abs(q)+1e-5;return pow(pow(q.x,e)+pow(q.y,e),1./e);}
vec3 ghost(vec2 p,vec2 s,float k,float rad,vec3 col,float amp,float soft,float rim){
  vec2 q=(p+s*k)/rad;
  float m=lp(q,1.5);
  vec3 e=1.-smoothstep(vec3(1.035,1.,.965)-soft,vec3(1.035,1.,.965)+soft,vec3(m));   // each colour a hair different in size: a faint coloured rim
  float mm=min(m,1.);
  float side=1.+.22*dot(q,normalize(s+1e-4));                                         // a little brighter on one side, as real ones are
  return mix(col,vec3(1.),.35)*e*mix(1.-.25*mm*mm,.45+.55*mm*mm,rim)*side*amp;
}
void main(){
  vec2 p=(vUv-.5)*uAsp;
  vec3 f=vec3(0.);
  for(int i=0;i<3;i++){
    vec4 S=uS[i];
    if(S.z<.003) continue;
    vec3 col=uC[i].rgb;
    vec2 s=(S.xy-.5)*uAsp;
    vec2 d=p-s;float r=length(d);float P=S.z;
    float wide=P*min(uA,1.);                                                          // the wide haze needs a strong light in a bright scene; in the dark it would fog the whole picture
    float glow=.55*sqrt(P)*exp(-r/.035)+wide*(.26*exp(-r/.10)+.085/(1.+pow(r/.20,2.)));
    // no drawn rays: a real lens gives a soft veil round the light, and rays only when a star filter is fitted (that is its own control)
    f+=col*vec3(1.,.90,.74)*glow*.8*P*uA;
    f+=col*vec3(1.,.86,.66)*.026*P*wide*uA;
    float G=pow(P,1.3)*smoothstep(.08,.35,P)*S.w*uA*smoothstep(.04,.2,length(s));   // glints are too weak to throw ghost spots
    if(G>.002){
      f+=G*col*( ghost(p,s, .55,.046,vec3(1.,.72,.42),.15,.48,.0)       // two faint, soft spots across the middle from the light; no row of coloured discs
               + ghost(p,s,1.22,.105,vec3(.72,.78,.86),.055,.42,.6) );
    }
  }
  f=min(f,vec3(4.));
  gl_FragColor=vec4(sqrt(f/4.)+(h1(gl_FragCoord.xy+uSeedF)-.5)/255.,1.);
}