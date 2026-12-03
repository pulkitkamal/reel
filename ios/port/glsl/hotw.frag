precision highp float;
varying vec2 vUv;
float h1(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
float rr(vec2 p,vec2 c,vec2 hf,float r){vec2 d=abs(p-c)-hf+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
uniform sampler2D uA,uB,uC,uD;uniform float uArea,uBn,uBd,uEmax,uReal,uRealDay,uRealExp;   // uReal: the iPhone app knows the camera's real exposure (0 here)
void main(){
  float a=texture2D(uA,vUv).r,b=texture2D(uB,vUv).r,m=0.;
  for(int j=0;j<4;j++)for(int i=0;i<4;i++){vec3 c=texture2D(uC,(vec2(float(i),float(j))+.5)/4.).rgb;m+=min(dot(c*c,vec3(.3,.5,.2)),.2);}   // bright parts count only so much: a lit sign in a dark room is still a dark scene
  float day=uReal>.5?uRealDay:smoothstep(.04,.14,m/16.);       // the iPhone app: day or night from the camera's own exposure, not guessed from the picture
  float w=a*max(1.-uArea*day*smoothstep(.22,.6,b),.06);          // how hot this burnt-out spot is likely to be. In the dark anything burnt out is a light far brighter than the film holds (a lamp, a lit sign, a screen); only in daylight is a big white area just a sky, barely over
  vec3 c=texture2D(uC,vUv).rgb;float y=dot(c*c,vec3(.3,.5,.2));    // the light here, as light (not as picture values)
  vec2 n=texture2D(uD,vUv).rg;float near=max(n.y-n.x,0.)/max(1.-n.x,.05);   // how bright it is just round the burnt-out spot, leaving the spot itself out
  float lamp=mix(mix(.2,1.,smoothstep(.04,.18,near)),1.,day);    // v59: a real lamp always comes with a soft glow of light round it in the phone's picture (its lens spreads it); white text on a screen, or a white mark on a dark page, has a hard edge straight to dark. Only the lamp is far brighter than white.
  float E=y*(1.+(mix(uBn,uBd,day)-1.)*w*lamp);                    // the phone cut it off at white; the film saw far more. Stretch it back.
  if(uReal>.5) E*=uRealExp;                                       // the iPhone app: the camera's quick exposure changes taken back out, so a light's glow stays put
  gl_FragColor=vec4(E/uEmax,w*(1.-day)*(1.-day),0.,1.);          // red: light reaching the film (scaled to fit); green: the heart of a hot light at night
}