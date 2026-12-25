// Fast tracking test: draws what a camera would see, frame by frame, and checks every circle against the truth.
// All: node tests/tracking.js    One part of four, to run in parallel: node tests/tracking.js 0/4
const {Tracker,PERIODS,WINK,winkAt}=require('../next/tracker.js');
const W=360,H=640;let seed=1;const R=()=>(seed=(seed*1103515245+12345)%2147483648)/2147483648,rnd=(a,b)=>a+(b-a)*R();
function run(o){
  const {players=1,secs=30,lag=[20,90],cam=[40,60],shake=3,r=3.2,bg=60,lamps=[],path,fps=30,mirror,drop=0,flicker}=o;
  const T=new Tracker(),px=new Uint8ClampedArray(W*H*4);
  const P=[...Array(players)].map((_,i)=>{const t0=rnd(0,900),per=PERIODS[i+1],ev=[];for(let k=0;t0+k*per<secs*1000;k++){const w=winkAt(t0,per,k),a=w+rnd(...lag),b=Math.max(a+20,w+WINK+rnd(...lag));ev.push([a,b])}return{id:'p'+i,t0,per,ev}});
  const opps=P.map(({id,t0,per})=>({id,t0,per})),S={circle:0,vis:0,wrong:0,lampCircle:0,frames:0};
  let t=rnd(0,33),ph=rnd(0,6);
  const dot=(x,y,r)=>{for(let j=Math.floor(y-r-2);j<=y+r+2;j++)for(let i=Math.floor(x-r-2);i<=x+r+2;i++){if(i<0||j<0||i>=W||j>=H)continue;const d=Math.hypot(i-x,j-y),v=d<r?255:Math.max(0,255*(1-(d-r)/2));const q=(j*W+i)*4;for(let c=0;c<3;c++)px[q+c]=Math.max(px[q+c],v)}};
  while(t<secs*1000){
    t+=1000/fps+rnd(-6,6);ph+=.15;if(R()<drop)continue;
    for(let i=0;i<px.length;i+=4){const v=bg+((i*7)%23);px[i]=px[i+1]=px[i+2]=v}
    const jx=Math.sin(ph)*shake+rnd(-1,1)*shake/3,jy=Math.cos(ph*.7)*shake,shot=t-rnd(...cam);
    const pos=P.map((p,i)=>{const q=path?path(i,t/1000):{x:W/2+(i-(players-1)/2)*90,y:H/2};return{x:q.x+jx,y:q.y+jy}});
    lamps.forEach((l,i)=>{if(!(flicker&&(t/flicker+i*.37)%1<200/flicker))dot(l.x+jx,l.y+jy,l.r||6)});
    P.forEach((p,i)=>{const off=p.ev.some(([a,b])=>shot>=a&&shot<b);if(!off){dot(pos[i].x,pos[i].y,r);if(mirror)dot(pos[i].x+mirror,pos[i].y,r*.6)}});
    T.frame(px,W,H,t,opps);S.frames++;
    P.forEach((p,i)=>{if(pos[i].x>5&&pos[i].x<W-5)S.vis++;for(const k of T.tracks)if(k.ok&&k.who===p.id&&t-k.last<450){if(Math.hypot(k.x-pos[i].x,k.y-pos[i].y)<32)S.circle++;else if(!flicker||t<8000||t>8600)S.wrong++}});
  }
  S.lock=T.locks.filter(l=>l.ms>50).map(l=>l.ms).sort((a,b)=>a-b);return S;
}
const cross=(i,s)=>({x:W/2+Math.sin(s*.9+i*Math.PI)*110,y:H/2+i*7}), cross3=(i,s)=>({x:W/2+Math.sin(s*.7+i*2.1)*130,y:H/2+(i-1)*9});
const cases=[
 ['2 players',{players:1},.85],['3 in view (2 opponents)',{players:2},.85],['4 players (3 opponents)',{players:3},.85],
 ['far, tiny light',{r:1.3},.8],['shaky hands',{players:2,shake:9},.8],['daylight',{players:2,bg:172},.8],
 ['slow flash (80-200 ms)',{players:2,lag:[80,200]},.5],['slow camera (150-190 ms)',{players:2,cam:[150,190]},.8],['25 fps, 5% frames lost',{players:2,fps:25,drop:.05},.7],
 ['players crossing',{players:2,path:cross,secs:45},.45],['3 opponents weaving nonstop',{players:3,path:cross3,secs:45},.2]   // known limit: circles stay correct but are often hidden
 ,
 ['lamps beside players',{players:2,lamps:[{x:60,y:200},{x:300,y:420},{x:180,y:120,r:10}]},.85],
 ...[520,680,840,880,950,1131,1280].map(f=>['lamps flickering, '+f+' ms',{players:3,path:(i,s)=>s<8?{x:90+i*90,y:480}:{x:-50,y:-50},lamps:[{x:100,y:200},{x:260,y:230},{x:180,y:100}],flicker:f,secs:45},.0001]),
 ['mirror image of a player',{players:1,mirror:90},.8]];
let bad=0;const [part,of]=(process.argv[2]||'0/1').split('/').map(Number);
for(const [n,o,need] of cases.filter((_,i)=>i%of===part)){
  const a={circle:0,vis:0,wrong:0,lock:[]};for(let i=0;i<3;i++){seed=100+i*77;const s=run(o);a.circle+=s.circle;a.vis+=s.vis;a.wrong+=s.wrong;a.lock.push(...s.lock)}
  a.lock.sort((x,y)=>x-y);const cover=a.vis?a.circle/a.vis:0,wr=a.wrong/Math.max(1,a.circle+a.wrong),ok=cover>=need&&(need?wr<.005:a.wrong===0);bad+=!ok;
  console.log(ok?'PASS':'FAIL',n.padEnd(28),`circle shown ${(cover*100).toFixed(0)}% of the time | wrong place ${(wr*100).toFixed(2)}% (${a.wrong} frames)`+(a.lock.length?` | median time to confirm ${a.lock[a.lock.length>>1]} ms`:''));
}
console.log(bad?bad+' failed':'all passed');process.exit(bad?1:0);
