// Renders a real picture through the web engine (effects off) to compare against the baked table.
const {chromium}=require('/opt/npm-tools/node_modules/playwright');const fs=require('fs');
const st=process.argv[2]||'200T';
(async()=>{const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--enable-unsafe-swiftshader','--use-gl=angle','--use-angle=swiftshader']});
const p=await (await b.newContext({viewport:{width:393,height:852},deviceScaleFactor:1})).newPage();
await p.addInitScript(()=>{try{localStorage.setItem('reel8tips','1');}catch(e){}});
await p.goto('http://localhost:8765/super8/index.html');await p.waitForTimeout(2500);
const u=await p.evaluate(async(st)=>{const R=__reel8,S=R.S;
  Object.assign(S,{grainAmt:0,halAmt:0,bloomAmt:0,vigAmt:0,breathAmt:0,weaveAmt:0,dmgAmt:0,diffAmt:0,smudgeAmt:0,ae:false,burn:false,lens:false,move:false,con:0,ev:0,filter:4});S.stockBy.s8=st;
  const im=new Image();im.src='/test/img/china_p.jpg';await im.decode();
  const c=document.createElement('canvas');c.width=1320;c.height=990;const x=c.getContext('2d');
  const s=Math.max(1320/im.width,990/im.height);x.drawImage(im,(1320-im.width*s)/2,(990-im.height*s)/2,im.width*s,im.height*s);
  window.__src=c.toDataURL('image/png');
  R.still(c);R.paint();await new Promise(r=>setTimeout(r,350));await R.snap();return [await R.snap(),window.__src];},st);
fs.writeFileSync('/tmp/chk_web_'+st+'.png',Buffer.from(u[0].split(',')[1],'base64'));fs.writeFileSync('/tmp/chk_src.png',Buffer.from(u[1].split(',')[1],'base64'));
await b.close();})();
