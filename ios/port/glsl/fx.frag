precision highp float;
varying vec2 vUv;
float h1(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
float rr(vec2 p,vec2 c,vec2 hf,float r){vec2 d=abs(p-c)-hf+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
uniform sampler2D uTex,uDiff,uSmH,uDirt,uStk;uniform float uDf,uSm,uAsp;uniform vec2 uSmK;
void main(){
  vec3 c=texture2D(uTex,vUv).rgb;
  if(uDf>0.){                                        // a mist filter: light spreads softly out of the bright parts, and the darks lift a little
    vec3 b=texture2D(uDiff,vUv).rgb;
    c=mix(c,1.-(1.-c)*(1.-b*.8),uDf);
    c=mix(c,b,uDf*.22);
  }
  if(uSm>0.){                                        // a greasy front glass: it does nothing to the picture itself, only to strong light that falls on it.
    vec3 hz=texture2D(uSmH,vUv).rgb;                 // Each lamp (or the sun, or a white sky) is spread into a soft haze around it, and drawn out
    vec3 sk=texture2D(uStk,vUv).rgb;                 // into a streak across the way the glass was wiped. Away from strong light the picture stays clean.
    vec2 q=vUv-.5;float a=uAsp;                      // the dirt picture only varies how thick the grease is from place to place: no spots of its own
    if(a<1.){q=vec2(q.y,-q.x);a=1./a;}
    if(a<1.7778) q.x*=a/1.7778; else q.y*=1.7778/a;
    float dt=dot(texture2D(uDirt,q*.35+.5).rgb,vec3(.3333));
    vec3 L=hz*uSmK.x+sk*uSmK.y;
    L=L/(1.+14.*dot(hz,vec3(.3333)));                // a big bright area (a white sky) only veils the picture gently; a lamp in the dark smears hard
    float l=dot(L,vec3(.3333));
    vec3 x=min(mix(vec3(l),L,.35)*(.7+.6*dt)*uSm,vec3(.85));   // the smear takes some of the colour of the light
    c=1.-(1.-c)*(1.-x);                              // light laid over the picture: it lifts the darks and hardly touches the brights
  }
  gl_FragColor=vec4(c,1.);
}