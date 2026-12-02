// Bakes every web film into a 33x33x33 colour table: colour slices go through the web app's own engine with every effect off.
const {chromium}=require('/opt/npm-tools/node_modules/playwright');const fs=require('fs');
const only=process.argv[2]?process.argv[2].split(','):null;
(async()=>{const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--enable-unsafe-swiftshader','--use-gl=angle','--use-angle=swiftshader']});
const p=await (await b.newContext({viewport:{width:393,height:852},deviceScaleFactor:1})).newPage();
await p.addInitScript(()=>{try{localStorage.setItem('reel8tips','1');}catch(e){}});
await p.goto('http://localhost:8765/super8/index.html');await p.waitForTimeout(2500);
const stocks=only||await p.evaluate(()=>__reel8.FORMATS.s8.stocks);
for(const st of stocks){
  const t0=Date.now();const out=Buffer.alloc(33*33*33*4);
  for(let bl=0;bl<33;bl++){
    const vals=await p.evaluate(async([st,bl])=>{
      const R=__reel8,S=R.S;
      Object.assign(S,{grainAmt:0,halAmt:0,bloomAmt:0,vigAmt:0,breathAmt:0,weaveAmt:0,dmgAmt:0,diffAmt:0,smudgeAmt:0,ae:false,burn:false,lens:false,move:false,con:0,ev:0,filter:4});
      S.stockBy.s8=st;
      const W=1320,H=990,bw=34,bh=25,ox=99,oy=82;
      const c=document.createElement('canvas');c.width=W;c.height=H;const x=c.getContext('2d');
      x.fillStyle=`rgb(128,128,${Math.round(bl/32*255)})`;x.fillRect(0,0,W,H);
      for(let j=0;j<33;j++)for(let i=0;i<33;i++){x.fillStyle=`rgb(${Math.round(i/32*255)},${Math.round(j/32*255)},${Math.round(bl/32*255)})`;x.fillRect(ox+i*bw,oy+j*bh,bw,bh);}
      R.still(c);R.paint();await new Promise(r=>setTimeout(r,350));
      await R.snap();const u=await R.snap();
      const im=new Image();im.src=u;await im.decode();
      const k=document.createElement('canvas');k.width=im.width;k.height=im.height;const y=k.getContext('2d');y.drawImage(im,0,0);
      const d=y.getImageData(0,0,k.width,k.height).data,OW=k.width,OH=k.height,res=[];
      for(let j=0;j<33;j++)for(let i=0;i<33;i++){
        const px=(ox+(i+.5)*bw)/W,py=(oy+(j+.5)*bh)/H;
        const qx=((px-.5)/.97+.5)*OW,qy=((py-.5)/.97+.5)*OH;
        let r=0,g=0,bb=0,n=0;
        for(let dy=-3;dy<=3;dy++)for(let dx=-4;dx<=4;dx++){const o=((Math.round(qy)+dy)*OW+Math.round(qx)+dx)*4;r+=d[o];g+=d[o+1];bb+=d[o+2];n++;}
        res.push(Math.round(r/n),Math.round(g/n),Math.round(bb/n));
      }
      return res;
    },[st,bl]);
    for(let j=0;j<33;j++)for(let i=0;i<33;i++){const o=((bl*33+j)*33+i)*4,v=(j*33+i)*3;out[o]=vals[v];out[o+1]=vals[v+1];out[o+2]=vals[v+2];out[o+3]=255;}
  }
  const name=st==='B&W'?'BW':st;
  fs.writeFileSync('/home/claude/ios/bake/web_'+name+'.bin',out);
  console.log(st,((Date.now()-t0)/1000).toFixed(0)+'s');
}
await b.close();})();
