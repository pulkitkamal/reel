const {chromium}=require('/opt/npm-tools/node_modules/playwright');const fs=require('fs');
(async()=>{const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--enable-unsafe-swiftshader','--use-gl=angle','--use-angle=swiftshader','--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream']});
const p=await b.newPage({viewport:{width:390,height:763}});
await p.addInitScript(()=>{window.__sh=[];for(const C of [WebGLRenderingContext,window.WebGL2RenderingContext].filter(Boolean)){const o=C.prototype.shaderSource;C.prototype.shaderSource=function(s,t){__sh.push(t);return o.call(this,s,t);};}
 try{localStorage.setItem('reel8tips','1');localStorage.setItem('reel8slid','1');}catch(e){}});
await p.goto('http://localhost:8765/super8/index.html');await p.waitForFunction(()=>window.__reel8&&__reel8.frames>3,null,{timeout:90000});await p.waitForTimeout(2000);await p.evaluate(()=>{__reel8.S.diffAmt=.5;});await p.waitForTimeout(3000);
const sh=await p.evaluate(()=>__sh);fs.writeFileSync('shaders.json',JSON.stringify(sh));console.log(sh.length,'sources');
const isGL2=await p.evaluate(()=>{const c=document.querySelector('canvas#cv')||document.querySelector('canvas');return !!(c&&c.getContext('webgl2'));});console.log('gl2?',isGL2);
await b.close();})();
