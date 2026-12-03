precision highp float;
varying vec2 vUv;
float h1(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
float rr(vec2 p,vec2 c,vec2 hf,float r){vec2 d=abs(p-c)-hf+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
uniform sampler2D uTex;uniform float uSrcA,uPicA,uZoom,uMirror,uClean,uCk;uniform vec2 uPx;
// When the picture is enlarged (zoom), the camera's own noise is enlarged with it and starts to look like coarse grain.
// This evens out small differences between neighbouring points (flat walls, skies) and leaves edges and real detail alone.
vec3 clean(vec2 q,vec3 c0){
  vec3 acc=c0;float ws=1.;
  for(int j=-2;j<=2;j++)for(int i=-2;i<=2;i++){
    if(i==0&&j==0) continue;
    vec3 c=texture2D(uTex,q+vec2(float(i),float(j))*uPx).rgb,d=c-c0;
    float w=exp(-dot(d,d)*uCk-float(i*i+j*j)*.11);
    acc+=c*w;ws+=w;
  }
  return mix(c0,acc/ws,uClean);
}
void main(){
  vec2 q=(vUv-.5)/uZoom;
  if(uSrcA>uPicA)q.x*=uPicA/uSrcA;else q.y*=uSrcA/uPicA;
  q+=.5;if(uMirror>.5)q.x=1.-q.x;
  vec3 c=texture2D(uTex,q).rgb;
  if(uClean>.001) c=clean(q,c);
  gl_FragColor=vec4(c,1.);
}