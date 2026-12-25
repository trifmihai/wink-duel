// Finds every light in the camera picture, follows each one, and works out which player it belongs to.
//
// Each phone switches its flash off for a moment at its own fixed rhythm (PERIODS). Everyone knows every
// rhythm's start time, so a light belongs to a player when three winks in a row arrive at that player's times
// (two are enough once that player's delay is known).
// The delay between "switch off" and "seen on camera" is unknown and differs per phone, so only its
// steadiness matters: with the wrong player the delay jumps by at least 200 ms from one wink to the next.
const PERIODS=[680,880,1080,1280];    // average ms between winks, one per player slot
const SWING=160;                      // gaps alternate long and short by this much, which a steadily blinking lamp can't copy
const winkAt=(t0,per,k)=>t0+k*per+(k&1)*SWING;   // when wink k starts. Never more than 2 in any second.
const WINK=240;                       // ms the flash stays off
class Tracker{
  constructor(){this.tracks=[];this.lag={};this.next=1;this.flicker=-1e9;this.G=4;this.locks=[]}
  // px: RGBA bytes, W x H. t: ms. opps: [{id,t0,per}] for players whose flash is winking now, on the same clock as t.
  frame(px,W,H,t,opps){this.W=W;this.H=H;this.follow(this.find(px,W,H),t,opps);return this.tracks}
  find(px,W,H){
    const G=this.G,gw=W/G|0,gh=H/G|0,n=gw*gh;
    if(this.n!==n){this.n=n;this.g=new Uint8Array(n);this.seen=new Uint8Array(n);this.stack=new Int32Array(n)}
    const g=this.g,seen=this.seen,st=this.stack,hist=new Uint32Array(256);g.fill(0);seen.fill(0);
    for(let y=0;y<gh*G;y++){const row=(y/G|0)*gw;let i=y*W*4;for(let x=0;x<gw*G;x++,i+=4){const l=(px[i]*2+px[i+1]*5+px[i+2])>>3,c=row+(x/G|0);if(l>g[c])g[c]=l}}
    for(let i=0;i<n;i++)hist[g[i]]++;
    let m=0,c=0;while((c+=hist[m])<n/2)m++;
    const th=Math.min(250,Math.max(200,m+45)),out=[];
    for(let s=0;s<n;s++){
      if(g[s]<th||seen[s])continue;
      let top=0,sx=0,sy=0,area=0;st[top++]=s;seen[s]=1;
      while(top){const p=st[--top],x=p%gw,y=p/gw|0;area++;sx+=x;sy+=y;
        for(let j=-2;j<=2;j++)for(let i=-2;i<=2;i++){const a=x+i,b=y+j;if(a<0||b<0||a>=gw||b>=gh)continue;const q=b*gw+a;if(!seen[q]&&g[q]>=th){seen[q]=1;st[top++]=q}}}
      if(area<n*.05)out.push({x:(sx/area+.5)*G,y:(sy/area+.5)*G,area});   // bigger than that is a window or the sky
    }
    return out.sort((a,b)=>b.area-a.area).slice(0,16);
  }
  follow(blobs,t,opps){
    const H=this.H,pairs=[];
    for(const k of this.tracks){
      const gone=(t-k.last)/1000,x=k.x+k.vx*Math.min(gone,.12),y=k.y+k.vy*Math.min(gone,.12);
      const gate=Math.min(.14,.05+.2*gone)*H;
      for(const b of blobs){const d=Math.hypot(b.x-x,b.y-y);if(d<gate)pairs.push([d+(k.gone?1e4:0),k,b])}
    }
    pairs.sort((a,b)=>a[0]-b[0]);                       // a light that is visible keeps its spot before one that is mid-wink
    const used=new Set(),hit=new Set();
    for(const [,k,b] of pairs){
      if(hit.has(k)||used.has(b))continue;hit.add(k);used.add(b);
      const dt=Math.max(1,t-k.last);
      if(k.gone){                                          // back after being dark
        const s=k.gone,d=t-s;k.gone=0;k.vx=k.vy=0;
        if(d>=70&&k.mixed!==1){                            // while lights overlap, going dark means nothing
          k.dark=k.dark.filter(x=>t-x<3000);k.dark.push(s);
          const o=opps.find(o=>o.id===k.who);if(o&&!k.mixed&&!this.fits(o,s,130))k.ok=false;
          if(opps.length&&!opps.some(o=>this.fits(o,s,130))&&++k.odd>=3)this.flicker=t;   // flickering lamps around: ask every light for three winks
          if(d>=110&&d<=420){k.dips.push({s,d});if(k.dips.length>6)k.dips.shift();this.match(k,t,opps)}
        }}
      else{k.vx=k.vx*.6+(b.x-k.x)/dt*400;k.vy=k.vy*.6+(b.y-k.y)/dt*400}
      k.x=b.x;k.y=b.y;k.last=t;k.size=k.size*.9+b.area*.1;
    }
    for(const k of this.tracks)if(!hit.has(k)&&!k.gone)k.gone=t;
    this.tracks=this.tracks.filter(k=>t-k.last<700);
    for(const b of blobs)if(!used.has(b)){
      const k={n:this.next++,x:b.x,y:b.y,vx:0,vy:0,size:b.area,born:t,last:t,gone:0,dips:[],dark:[],odd:0,who:null,ok:false,mixed:false,maybe:null,miss:0,k:0,good:0};
      const from=this.tracks.find(r=>r.mixed&&Math.hypot(r.x-b.x,r.y-b.y)<H*.08);   // splitting off from lights that overlapped
      if(from){k.mixed=1;k.maybe=new Set(from.maybe)}
      this.tracks.push(k);
    }
    this.check(t,opps);
  }
  // Which wink of player o could this dip be, and how late did it arrive?
  late(o,s){for(let k=Math.floor((s-o.t0)/o.per)+1,i=0;i<3&&k>=0;k--,i++){const lag=s-winkAt(o.t0,o.per,k);if(lag>=-60&&lag<460)return{k,lag}}return null}
  fits(o,s,ms){const l=this.late(o,s),g=this.lag[o.id];return !!l&&(g==null||Math.abs(l.lag-g)<=ms)}
  match(k,t,opps){
    const d=k.dips,[c,a,b]=[d[d.length-3],d[d.length-2],d[d.length-1]],found=[];
    if(a)for(const o of opps){
      const q=this.late(o,b.s),p=this.late(o,a.s),n=c&&this.late(o,c.s);if(!p||!q||q.k!==p.k+1)continue;
      const known=this.lag[o.id]!=null;
      if(known&&!k.dark.every(x=>this.fits(o,x,130)))continue;       // it also went dark when this player didn't wink: a flickering lamp
      if(known&&t-this.flicker>30000&&this.fits(o,a.s,70)&&this.fits(o,b.s,70)&&Math.abs(q.lag-p.lag)<=45)found.push([o,q]);
      else if(n&&p.k===n.k+1&&Math.max(n.lag,p.lag,q.lag)-Math.min(n.lag,p.lag,q.lag)<=105&&(!known||this.fits(o,b.s,170)))found.push([o,q]);
    }
    if(found.length===1)return this.claim(k,found[0][0],found[0][1],t);
    // Lights that just crossed: it can only be one of the players who crossed, so one wink is enough if it fits just one.
    const known=Object.values(this.lag);
    if(k.mixed===2&&known.length){
      const guess=known.reduce((x,y)=>x+y)/known.length;        // phones are alike, so a player not yet measured is probably about as late as the rest
      const f=opps.filter(o=>k.maybe.has('*')||k.maybe.has(o.id)).map(o=>{const l=this.late(o,b.s),g=this.lag[o.id];
        return{o,l,new:g==null,off:l?Math.abs(l.lag-(g??guess)):999}}).sort((a,b)=>a.off-b.off);
      const [x,y]=f;if(!x||x.off>90||(y&&y.off<=170))return;
      if(x.new){const p=a&&this.late(x.o,a.s);if(!p||x.l.k!==p.k+1||Math.abs(x.l.lag-p.lag)>70)return}   // not measured yet: ask for two winks
      this.claim(k,x.o,x.l,t);
    }
  }
  claim(k,o,l,t){
    const rival=this.tracks.find(r=>r!==k&&r.who===o.id&&r.ok);
    if(rival&&rival.size*1.3>k.size)return;             // same rhythm twice: a mirror image. The bigger light is the real one.
    for(const r of this.tracks)if(r!==k&&r.who===o.id){r.who=null;r.ok=false}
    if(k.who!==o.id||!k.ok)this.locks.push({who:o.id,ms:Math.round(t-k.born),lag:Math.round(l.lag)});
    if(this.locks.length>200)this.locks.shift();
    this.lag[o.id]=this.lag[o.id]==null?l.lag:this.lag[o.id]*.7+l.lag*.3;
    k.who=o.id;k.ok=true;k.mixed=false;k.maybe=null;k.miss=0;k.k=l.k;k.good=t;
  }
  // How close counts as touching. A light that is mid-wink may have moved, so give it more room the longer it is dark.
  near(a,b,t,base){return this.H*(base+.16*Math.max(a.gone?t-a.gone:0,b.gone?t-b.gone:0)/1000)}
  check(t,opps){
    // Lights that touch may swap places, so neither is trusted until it winks correctly again.
    for(const a of this.tracks)for(const b of this.tracks){
      if(a===b||t-b.born<150||b.size<a.size*.25)continue;
      if(Math.hypot(a.x-b.x,a.y-b.y)<this.near(a,b,t,.04)){a.maybe??=new Set([a.who||'*']);b.maybe??=new Set([b.who||'*']);for(const w of b.maybe)a.maybe.add(w);
        a.mixed=1;a.ok=false;a.dips.length=a.dark.length=0}
      }
    for(const k of this.tracks){
      if(k.mixed===1&&!this.tracks.some(b=>b!==k&&Math.hypot(k.x-b.x,k.y-b.y)<this.near(k,b,t,.055))){k.mixed=2;k.dips.length=k.dark.length=0}
      if(!k.who)continue;
      const o=opps.find(p=>p.id===k.who);if(!o){k.who=null;k.ok=false;k.dips.length=0;continue}
      if(k.mixed)continue;
      const lag=this.lag[o.id],n=k.k+1,due=winkAt(o.t0,o.per,n)+lag;
      if(t>due+WINK+260){                                // that wink should have been seen by now
        const d=k.dips.find(d=>Math.abs(d.s-due)<=130);k.k=n;
        if(d){k.miss=0;k.ok=true;k.good=t;this.lag[o.id]=lag*.8+(d.s-due+lag)*.2}
        else{k.ok=false;if(++k.miss>1){k.who=null;k.dips.length=0}}
      }
    }
  }
}
if(typeof module!=='undefined')module.exports={Tracker,PERIODS,WINK,winkAt};
