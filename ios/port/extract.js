// pull the shader sources out of the web app exactly as the page builds them
const fs=require('fs');const src=fs.readFileSync('/home/claude/super8/app.js','utf8');
const names=['COMMON','VS','FS_PREP','FS_MIX','FS_BLUR','FS_HSRC','FS_MIX2','FS_HOTW','FS_HMIX','FS_HOT','FS_FX','FS_LUM','FS_FLARE','FS_FILM'];
const out={};
for(const n of names){
  const re=new RegExp('^const '+n+'\\s*=','m');const m=re.exec(src);if(!m){console.log('missing',n);continue;}
  // find the end: the statement ends at the first ";\n" after a closing backtick at depth 0
  let i=m.index+m[0].length,inT=false,depth=0;
  for(;i<src.length;i++){const ch=src[i];
    if(inT){ if(ch==='\\'){i++;continue;} if(ch==='`'){inT=false;continue;} if(ch==='$'&&src[i+1]==='{'){depth++;} continue;}
    if(ch==='`'){inT=true;continue;} if(ch===';'&&depth===0) break; }
  out[n]=src.slice(m.index+m[0].length,i);
}
fs.writeFileSync('exprs.json',JSON.stringify(out,null,1));
for(const n in out) console.log(n,out[n].length,out[n].slice(0,60).replace(/\n/g,' '));
