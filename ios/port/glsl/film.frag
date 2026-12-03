precision highp float;
varying vec2 vUv;
float h1(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
float rr(vec2 p,vec2 c,vec2 hf,float r){vec2 d=abs(p-c)-hf+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
uniform sampler2D uP,uGlow,uHalo,uNoise,uDustTex,uFlare;
uniform vec4 uDp[4],uDq[4],uSc[6],uSd[6],uLk,uLk2,uHr,uHq,uHp[8];
uniform vec3 uLkWb;
uniform vec2 uOut,uWeave,uOff1,uOff2;
uniform vec3 uWb,uBlack,uWhite,uGam,uKc,uTone,uM0,uM1,uM2,uShT,uHiT,uCh;uniform sampler2D uLut,uGrainTex;uniform float uLutOn,uLift,uGm,uGk,uGrho,uGskew;uniform vec4 uGrot;uniform vec2 uJit;
uniform float uCon,uSeed,uEv,uSat,uK,uGrain,uGs,uHal,uHalK,uHalCore,uHalNear,uHalE,uShoulder,uBloom,uBw,uFlicker,uOver,uSide,uFmt,uVig,uCa,uCorner,uT,uE,uFl,uFlash,uDsz,uGain,uOff,uSh,uHd,uVexp;
// second colour choice: look the colour up in a table (33 steps a side, laid out as 33 tiles in a row, one for each step of blue)
vec3 lut3(vec3 c){
  c=clamp(c,0.,1.);float n=33.,b=c.b*(n-1.),b0=floor(b),b1=min(b0+1.,n-1.);
  vec2 q=vec2((c.r*(n-1.)+.5)/n,(c.g*(n-1.)+.5)/n);
  return mix(texture2D(uLut,vec2((b0+q.x)/n,q.y)).rgb,texture2D(uLut,vec2((b1+q.x)/n,q.y)).rgb,b-b0);
}
float sig(float x,float k){
  float a=1./(1.+exp(k*.5)),b=1./(1.+exp(-k*.5));
  return (1./(1.+exp(-k*(x-.5)))-a)/(b-a);
}
// film flare: stray light that reached the film itself, in the cartridge or at the gate. It comes in from the film's edges.
// A little light fogs the red layer first, more reaches green, a lot reaches blue: red, then orange, then yellow, then white.
vec3 leak(vec2 q){
  float sd=uLk.w;
  float n1=texture2D(uNoise,vec2(q.y*.0105+sd,sd*.37)).r;
  float n2=texture2D(uNoise,vec2(q.x*.008+sd*.61,q.y*.015+sd*.13)).g;
  float n3=texture2D(uNoise,vec2(q.x*.035+sd*.29,q.y*.003+sd*.83)).b;
  float xn=max(q.x,-.25),xf=max(1.-q.x,-.25);
  float bump=1.+1.4*exp(-pow((q.y-uLk.y)/.28,2.));
  float E=uLk.x*exp(-xn/max(uLk.z*(.35+1.3*n1)*bump,.02));
  E+=uLk2.y*exp(-xf/max(uLk.z*(.35+1.3*(1.-n1))*bump,.02));
  float xh=uLk.x>=uLk2.y?xn:xf;
  E+=uLk2.z*exp(-pow(xh/.16,2.)-pow((q.y-uLk2.w)/.11,2.));
  E*=.55+.9*n2+.35*(n3-.5);
  E+=uLk2.x*(.8+.4*n2);
  return 2.6*(1.-exp(-max(E,0.)*vec3(3.0,1.1,.5)));
}
void main(){
  float W=uOut.x,H=uOut.y,m=min(W,H);
  vec2 P=vec2(vUv.x*W,(1.-vUv.y)*H);
  vec2 L=P;vec2 D=uOut;
  if(uSide>.5&&uSide<1.5){L=vec2(W-P.x,P.y);}
  else if(uSide>1.5&&uSide<2.5){L=vec2(P.y,P.x);D=vec2(H,W);}
  else if(uSide>2.5){L=vec2(H-P.y,P.x);D=vec2(H,W);}
  L+=uWeave*m;
  vec2 pl;float inside=1.;float d=-1000.;float fy=L.y;
  float gap=.014*m;
  vec2 rmin=vec2(0.),rsz=D;float per=D.y;
  if(uOver>.5){
    rmin=vec2(uT,uE);rsz=vec2(D.x-uT-uE*.7,D.y-2.*uE);
    per=rsz.y+gap;
    float yy=L.y-rmin.y;
    fy=yy-floor(yy/per)*per;
    pl=vec2((L.x-rmin.x)/rsz.x,fy/rsz.y);
    d=rr(vec2(L.x-rmin.x,fy),rsz*.5,rsz*.5,uCorner*m);
    inside=1.-smoothstep(-2.5,2.5,d);
  }else{
    pl=(L/D-.5)*.97+.5;
  }
  vec2 p=pl;
  if(uSide>.5&&uSide<1.5){p=vec2(1.-pl.x,pl.y);}
  else if(uSide>1.5&&uSide<2.5){p=vec2(pl.y,pl.x);}
  else if(uSide>2.5){p=vec2(pl.y,1.-pl.x);}
  vec2 uv=vec2(p.x,1.-p.y);
  vec2 cu=uv-.5;
  float r2=dot(cu,cu)*2.;
  // New grain (uGm = 2). Real grain is what the picture is made of, so it is looked up first: it nudges where the picture is read
  // (edges come out a hair ragged and alive, as on film) and is added later, layer by layer.
  // No two places in a frame share a pattern: the reading point drifts slowly across the frame, and every frame is turned and moved at random.
  vec3 f1=vec3(0.),f2=vec3(0.),f3=vec3(0.);float mtl=0.;vec2 jit=vec2(0.);
  if(uGm>1.5){
    vec2 gp=P/(1024.*uGs);
    vec2 wq=(texture2D(uGrainTex,gp/53.+uOff2).rg-.5)*(18./1024.);
    vec2 q0=vec2(dot(uGrot.xy,gp),dot(uGrot.zw,gp))+uOff1+wq;
    f1=texture2D(uGrainTex,q0).rgb-.5;                           // fine grain, a pattern of its own for each colour layer
    f2=texture2D(uGrainTex,q0.yx*.59+uOff2.yx).rgb-.5;           // clumps, about 1.7 times larger
    f3=texture2D(uGrainTex,q0*1.19+vec2(.613,.237)).rgb-.5;      // a little finer
    mtl=texture2D(uGrainTex,gp/7.3+uOff2*1.7).g-.5;              // slow unevenness
    jit=vec2(f1.r,f1.b)*uJit;
  }
  vec3 c;
  c.r=texture2D(uP,uv+jit+cu*uCa*r2).r;
  c.g=texture2D(uP,uv+jit).g;
  c.b=texture2D(uP,uv+jit-cu*uCa*r2).b;
  c=pow(c,vec3(2.2));
  vec3 gw=texture2D(uGlow,uv).rgb;gw*=gw;
  float gl1=dot(gw,vec3(.3,.5,.2));
  // Halation: only light strong enough to go right through the film bounces off its back and comes up again, red, as a thin ring
  // close round the lamp or the burnt-out edge. Ordinary bright things (a pale wall, a lit leaf) do not get one.
  vec3 hh=texture2D(uHalo,uv).rgb;  // eased: a smooth start, so even the faintest edge of the tail fades to nothing
  float hm=1.-(1.-mix(uHalCore,1.,smoothstep(.15,.5,hh.z)))*smoothstep(.35,1.,dot(c,vec3(.3,.5,.2)));   // a hot lamp at night glows right into its heart; a lit panel indoors keeps its own colour   // over the light itself the red barely shows (it is already full), but right next to it, it does: no dark gap
  // the light that came back up through the film: red mostly, some green, no blue (spektrafilm's figures), times how bright it really was
  float hv=hh.x*uHalE;
  c+=mix(vec3(.015,.0068,.0012)*hv,vec3(.0085)*hv,uBw)*uHal*hm*.35+gw*uBloom;   // part goes in as light, through the film's own colours ...   // red-orange, not pink: a touch more green than the bare figures, as the film's own curve pulls it towards magenta
  if(uFl>.5){vec3 fl=texture2D(uFlare,uv).rgb;c+=fl*fl*4.;}      // lens flare is light in the lens: it goes through the film like the rest of the picture
  float vg=clamp(1.-uVig*pow(min(r2,1.),uVexp),0.,1.);
  c*=exp2(uEv)*uFlicker*vg*uFlash;
  c*=uWb;
  vec3 lk=vec3(0.);
  if(uLk.x+uLk2.x+uLk2.y>.001){lk=leak(pl);c+=lk*uLkWb;}
  vec3 cl=c;
  float l=dot(c,vec3(.2126,.7152,.0722));
  c=mix(vec3(l),c,uSat);
  c*=1.-.14*clamp(length(c-l)/(l+.05),0.,1.)*(1.-uBw);
  vec3 g=pow(clamp(c,0.,8.),vec3(1./2.2));
  vec2 gq=P/(512.*uGs);
  g*=uGain;
  vec3 xo=g-uOff;
  g=.5*(xo+sqrt(xo*xo+.0025))/(1.-uOff);
  g=pow(max(g,vec3(.00001)),uGam);
  g=g/pow(1.+pow(g*uSh,vec3(4.)),vec3(.25));
  g=min(g,vec3(1.2));
  g=vec3(sig(g.r,uK*uKc.r),sig(g.g,uK*uKc.g),sig(g.b,uK*uKc.b));
  float le=dot(g,vec3(.299,.587,.114));
  g=mix(g,vec3(le),smoothstep(.72,1.05,le)*uHd);
  g=uBlack+g*(uWhite-uBlack);
  if(uLutOn>.5){g=lut3(pow(clamp(cl,0.,1.),vec3(1./2.2)));le=dot(g,vec3(.299,.587,.114));}
  if(uBw<.5){                                     // each film's own character on top: a colour mix, saturation, contrast, and a tint in the shadows and in the highlights
    g=clamp(vec3(dot(uM0,g),dot(uM1,g),dot(uM2,g)),0.,1.2);
    float y=dot(g,vec3(.299,.587,.114));
    g=mix(vec3(y),g,uCh.y);
    g=clamp(uCh.z+(g-uCh.z)*uCh.x,0.,1.2);
    y=clamp(dot(g,vec3(.299,.587,.114)),0.,1.);
    g+=uShT*(1.-smoothstep(0.,.55,y))+uHiT*smoothstep(.45,1.,y);
    g=clamp(g,0.,1.2);le=dot(g,vec3(.299,.587,.114));
  }
  // The film's shoulder: real film never jumps to pure white. Near the top it takes more and more light for less and less density,
  // so bright things ease in, and the brightest the film can show is its own clear base: a warm, creamy white, never the screen's flat white.
  if(uShoulder>0.){vec3 W=vec3(1.,.972,.925),kn=vec3(.80);vec3 o=kn+(W-kn)*(1.-exp(-max(g-kn,0.)/(W-kn)));g=mix(g,mix(g,o,step(kn,g)),uShoulder);
    // A lamp the phone burnt out to one flat colour is, on film, still brightest in its middle: film holds far more range than a phone.
    // Deep inside the light stays as it is; towards its edge it eases down and warms, so a lamp reads as a glowing ball, not a flat disc.
    float dm=smoothstep(.55,.95,hh.y),hot=smoothstep(.55,.85,dot(g,vec3(.299,.587,.114)))*smoothstep(.3,.5,hh.y)*smoothstep(.15,.5,hh.z);   // only on a hot light itself (not the glow round it, not a daylight sky)
    g=mix(g,g*mix(vec3(.98,.95,.9),vec3(1.),dm),hot*uShoulder*(1.-uBw*.6));
    // and the heart of a really hot light (a lamp at night, not a just-burnt daylight sky) is the film at its clearest: the brightest, warmest white it can show
    float hk=smoothstep(.35,.85,hh.z)*smoothstep(.25,.7,hh.y)*uShoulder;   // all the way to its rim, so no pale band is left between the heart and the glow
    g=mix(g,dot(g,vec3(.299,.587,.114))*mix(vec3(1.04,1.,.92),vec3(1.),uBw),hk*.8);   // no cool cast left at the rim
    g=mix(g,max(g,mix(vec3(.985,.95,.88),vec3(.96),uBw)),hk);
    le=dot(g,vec3(.299,.587,.114));}
  // ... and part is laid on after them, so the rim stays red-orange on every film (a pale or muted film's colours would otherwise turn it yellow or grey)
  {float hp=(1.-exp(-hh.x*uHalE*uHal*.013*hm))*(1.-.85*smoothstep(.55,.95,hh.y));/* round the light, not over it: a lit board stays white */g=1.-(1.-g)*(1.-mix(vec3(1.,.27,.07),vec3(.85),uBw)*hp);}
  g=clamp(mix(vec3(.46),g,1.+uCon*.55),0.,1.);   // v63: contrast, from a slide on the left half of the picture
  g=uLift+g*(1.-uLift);le=uLift+le*(1.-uLift);          // lifted blacks: film shown on a screen never reaches true black   // the table takes the picture as the camera gave it and returns the film's colour
  if(uBw>.5)g=vec3(dot(g,vec3(.299,.587,.114)))*uTone;
  // Grain, measured against a reference clip: one clumpy pattern shared by all three colours, a slow unevenness about seven grains wide,
  // and only soft colour clouds on top (film's three colour layers each have their own grain, but from a normal distance it reads as a gentle tint, not as coloured dots)
  if(uGm>1.5){
    // Strength follows the brightness of each colour layer: most in the middle tones, fading towards black and towards white
    // (measured on the reference clip, and what a physical grain model gives). Dark tones get sparse light specks, bright tones sparse dark ones.
    const float iS=5.32;                                           // the grain texture's spread, turned into units of one
    float Ls=(.80*f1.g+.52*f2.g+.30*f3.g+.30*mtl)*iS;              // the part all three layers share
    vec3 Ic=vec3(.80*f1.r+.60*f2.r,.80*f3.r+.60*f3.b,.74*f1.b+.67*f2.b)*iS;   // each layer's own grain; blue a little coarser
    vec3 nn=mix(sqrt(uGrho)*vec3(Ls)+sqrt(1.-uGrho)*Ic,vec3(Ls),uBw);
    vec3 v=clamp(mix(g,vec3(le),uBw),0.,1.);
    vec3 A=2.296*pow(v,vec3(.62))*pow(1.-v,vec3(.58));
    vec3 a=clamp(uGskew*(1.-2.*v)/sqrt(v*(1.-v)+.02)/5.5,-.3,.3);
    nn=(nn+a*(nn*nn-1.))/sqrt(1.+2.*a*a);
    g+=nn*A*uGrain*uGk;
  }else{
    vec3 n1=texture2D(uNoise,gq+uOff1).rgb-.5;
    vec3 n2=texture2D(uNoise,gq.yx/7.+uOff2).rgb-.5;
    vec3 n3=texture2D(uNoise,gq/2.05+uOff2.yx+.37).rgb-.5;
    vec3 gn=vec3(n1.g+n2.g*.235)*vec3(1.,1.,.92)+n3*vec3(.46,.36,.38)*(1.-uBw);
    g+=gn*uGrain*uGk*(1.-exp(-max(le,0.)/.2));
  }
  // film damage, laid over the grain: a few light hairs and specks, and hair-thin dark scratches along the film's direction of travel
  vec2 lp=pl*rsz;
  float u1=m/1080.;
  vec3 lc=vec3(0.);float dk=0.;
  for(int i=0;i<4;i++){
    vec4 a=uDp[i];vec4 b=uDq[i];
    vec2 q=lp-a.xy*rsz;
    float hs=a.w*.0445*m*uDsz;
    float cs=cos(a.z),sn=sin(a.z);
    vec2 r=vec2(q.x*cs+q.y*sn,-q.x*sn+q.y*cs)/hs;
    float ins=step(abs(r.x),.98)*step(abs(r.y),.98);
    vec2 cell=vec2(mod(b.x,8.),floor(b.x/8.));
    vec3 tx=texture2D(uDustTex,(cell+clamp(r,-.98,.98)*.5+.5)/vec2(8.,4.)).rgb*ins;
    lc=max(lc,tx*max(b.y,0.));
    dk=max(dk,dot(tx,vec3(.3333))*max(-b.y,0.));                 // a hair caught in the gate while filming blocked the light: it is dark
  }
  if(uHq.z>0.){                                   // a hair caught in the gate: it pokes in from the frame edge, wanders and curls, thins to its tip
    vec2 o=lp-uHr.xy*rsz;
    float bd=1e5,bt=0.;vec2 pa=uHp[0].xy*m;
    for(int k=0;k<8;k++){vec4 v=uHp[k];vec2 b1=v.zw*m;
      for(int e=0;e<2;e++){vec2 b=e==0?b1:(k<7?uHp[k+1].xy*m:b1);vec2 a=e==0?v.xy*m:b1,ab=b-a;float h=clamp(dot(o-a,ab)/max(dot(ab,ab),1e-4),0.,1.);float dd=length(o-a-ab*h);if(dd<bd){bd=dd;bt=(float(k*2+e)+h)/15.;}}}
    float wv=.75+.25*sin(bt*23.+uHq.w*5.)*sin(bt*7.3+uHq.w);                 // its thickness varies along its length
    float wd=uHq.y*m*(1.-.6*bt)*wv+.3;
    float core=1.-smoothstep(wd-.9,wd+.9,bd);
    float soft=.3*(1.-smoothstep(wd,wd*3.+2.5,bd));                          // it sits just off the film, so it casts a faint soft shadow round itself
    float hairA=max(core,soft)*(1.-smoothstep(.88,1.,bt));
    dk=max(dk,hairA*uHq.z);
  }
  float la=max(lc.r,max(lc.g,lc.b));
  float da=0.,dl=0.;
  for(int i=0;i<6;i++){
    vec4 a=uSc[i];vec4 b=uSd[i];
    float yy=lp.y-a.y*rsz.y,len=a.z*m,dx=lp.x-a.x*rsz.x;
    if(a.w>0.&&abs(dx)<4.*u1&&yy>-3.*u1&&yy<len+3.*u1){
      // a real scratch is never a ruled line: it wanders a little, swells and thins, and fades in and out along its length
      vec3 w1=texture2D(uNoise,vec2(b.y*.37,yy/(u1*22.*512.)+b.y)).rgb;        // slow changes along the scratch
      vec3 w2=texture2D(uNoise,vec2(b.y*.61+.2,yy/(u1*1.8*512.)+b.y*1.7)).rgb; // quick changes: the beads of a dotted scratch
      float cx=dx-(w1.r-.5)*1.6*u1-(w2.b-.5)*1.5*u1*b.x;                       // wander, well under a pixel either way; beads sit a little off line
      float bead=max(smoothstep(.53,.61,w2.g),smoothstep(.66,.72,w1.r));       // where a bead sits; now and then a solid stretch
      float wd=u1*b.z*mix(.26+.28*w1.g,.42+.7*smoothstep(.50,.72,w2.r),b.x);    // half width: a hairline, or beads of uneven size
      float line=1.-smoothstep(wd-.45*u1,wd+.45*u1,abs(cx));
      float seg=smoothstep(-1.5*u1,2.*u1,yy)*(1.-smoothstep(len-3.*u1,len+1.5*u1,yy));
      float dens=mix(.55+.9*w1.b,bead*(.8+.6*w1.b),b.x);                  // solid scratch: uneven darkness; dotted: only the beads
      float sv=line*seg*a.w*clamp(dens,0.,1.2);
      if(b.w>.5) dl=max(dl,sv); else da=max(da,sv);   // a scratch through the picture layer lets light through (light line); one on the back of the film is dark
    }
  }
  g*=mix(vec3(1.),mix(vec3(.45,.42,.30),vec3(.4),uBw),min(da,1.));
  g=mix(g,mix(vec3(.86,.97,.93),vec3(.95),uBw),min(dl*.85,1.));             // light scratches: pale, a little green-blue, where the top colour layers were scraped off
  g=g*(1.-la)+mix(lc*vec3(.97,.95,.90),vec3(la*.95),uBw);
  g*=1.-.88*min(dk*1.6,1.);
  vec3 outc=g;
  if(uOver>.5){
    vec3 nb=texture2D(uNoise,gq*1.7+uOff2).rgb-.5;
    vec3 base=vec3(.020,.017,.015)+nb.g*.014;
    base+=vec3(1.,.42,.14)*(.05+gl1*.9)*exp(-max(d,0.)/(.016*m));
    float dh;
    if(uFmt<.5){
      dh=rr(vec2(L.x,fy),vec2(uT*.5,rsz.y*.5),vec2(.045,.058)*m,.016*m);
    }else{
      float fy2=fy>rsz.y*.5?fy:fy+per;
      dh=rr(vec2(L.x,fy2),vec2(uT*.52,rsz.y+gap*.5),vec2(.047,.032)*m,.011*m);
    }
    base+=vec3(1.,.5,.2)*.5*exp(-max(dh,0.)/(.014*m));
    base+=mix(lk,vec3(dot(lk,vec3(.3,.5,.2))),uBw)*.42;
    base=mix(base,vec3(1.,.97,.9)*uFlicker,1.-smoothstep(-2.,2.,dh));
    outc=mix(base,g,inside);
  }
  gl_FragColor=vec4(clamp(outc,0.,1.),1.);
}