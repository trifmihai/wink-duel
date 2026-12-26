// Scores every method against the hand marks. node tools/score.js <results folder>
const fs=require('fs'),path=require('path'),DIR=process.argv[2],mid=(a,p=.5)=>a.length?[...a].sort((x,y)=>x-y)[Math.min(a.length-1,a.length*p|0)]:null;
function truth(L,t){const j=L.findIndex(l=>l[0]>t);if(j<0)return L.at(-1);if(!j)return L[0];const a=L[j-1],b=L[j],q=(t-a[0])/(b[0]-a[0]);if(a[1]==='out'||b[1]==='out')return q<.5?a:b;return[t,q<.5?a[1]:b[1],...[2,3,4,5].map(i=>a[i]+(b[i]-a[i])*q)]}
function score(rows,L){
  const s={seen:0,on:0,half:0,halfOn:0,pics:0,wrong:0,off:[],first:[],never:0};let since=null,out=0;
  for(const [t,all] of rows){if(t<0)continue;const q=truth(L,t),st=q[1],C=all.filter(c=>c.s==null||c.s>=.3);s.pics++;
    const on=C.filter(c=>st!=='out'&&Math.abs(c.x-q[2])<=Math.max(.05,q[4]*.75)&&Math.abs(c.y-q[3])<=Math.max(.035,q[5]*.65));if(C.length>on.length)s.wrong++;
    if(st==='out'||st==='hidden'){if(since!=null)s.never++;since=null;out=1;continue}
    if(out!==null){since=t;out=null}
    if(on.length&&since!=null){s.first.push(t-since);since=null}
    st==='half'?(s.half++,s.halfOn+=!!on.length):(s.seen++,s.on+=!!on.length);if(on.length)s.off.push(Math.min(...on.map(c=>Math.hypot((c.x-q[2])*.5625,c.y-q[3])/Math.max(.02,q[5])))*1.7)}      // metres, for a person 1.7 m tall
  if(since!=null)s.never++;return s;
}
module.exports={truth,score};
if(require.main===module){
  const files=fs.readdirSync(DIR),T={};for(const f of files.filter(f=>f.endsWith('.label.json'))){const key=f.slice(0,-11),L=JSON.parse(fs.readFileSync(path.join(DIR,f)));for(const g of files.filter(g=>g.startsWith(key+'.')&&!g.endsWith('.label.json')&&g.endsWith('.json'))){const r=JSON.parse(fs.readFileSync(path.join(DIR,g))),s=score(r.rows,L);for(const k of [key,key.split('-')[0]+', all','everything'])(T[k]??={},T[k][r.method]??=[]).push(s)}}
  const pc=(a,b)=>b?Math.round(100*a/b)+'%':'-';for(const k of Object.keys(T).sort()){console.log('\n'+k);console.table(Object.fromEntries(Object.entries(T[k]).map(([m,a])=>{const sum=f=>a.reduce((n,s)=>n+s[f],0),first=a.flatMap(s=>s.first),off=a.flatMap(s=>s.off);return[m,{'first circle ms':mid(first),'worst 5%':mid(first,.95),'never':sum('never'),'on player':pc(sum('on'),sum('seen')),'half hidden':pc(sum('halfOn'),sum('half')),'off by m':off.length?+mid(off).toFixed(2):null,'wrong pictures':pc(sum('wrong'),sum('pics'))}]})))}
}
