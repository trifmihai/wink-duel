// Finds every light in the camera picture, follows each one, and works out which player it belongs to.
//
// Each phone switches its flash off for a moment at its own fixed rhythm (PERIODS). Everyone knows every
// rhythm's start time, so a light belongs to a player when three winks in a row arrive at that player's times
// (two are enough once that player's delay is known).
// The delay between "switch off" and "seen on camera" is unknown and differs per phone, so only its
// steadiness matters: with the wrong player the delay drifts by at least 200 ms over three winks.
// If a phone's flash is very late or its clock is off, four winks in the right rhythm are enough whatever the delay.
const PERIODS=[540,640,760,900];      // average ms between winks, one per player slot. The first two players get the fastest.
const FAST=380;                         // two players whose flashes both answer quickly: 2.6 winks a second
const SLOW=[1080,1240,1420,1640];      // for a phone whose flash needs too long to switch for the fast rhythm
const SWING={380:70,540:125,640:125,760:160,900:160,1080:200,1240:200,1420:200,1640:200};     // gaps alternate long and short by this much, which a steadily blinking lamp can't copy
const winkAt=(t0,per,k)=>t0+k*per+(k&1)*SWING[per];   // when wink k starts. Any two gaps in a row last over a second (FAST: any three), so never more than 2 flashes in any second (FAST: 3).
const BIG=60, WHITE=246;               // a patch of more than BIG squares is searched for its pure white (WHITE) core
const WINK=200, dark=per=>per===FAST?160:WINK;      // ms the flash stays off
class Tracker{
  constructor(){this.tracks=[];this.lag={};this.sure={};this.guess=null;this.next=1;this.flicker=this.oddAt=-1e9;this.G=4;this.locks=[]}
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
      if(area<=BIG)out.push({x:(sx/area+.5)*G,y:(sy/area+.5)*G,area});
      else if(area<n*.6)this.core(s,gw,gh,out);
    }
    return out.sort((a,b)=>b.area-a.area).slice(0,16);
  }
  // A big bright patch: a flash up close, a window, or something lit by your own flash. Only a flash (or lamp) burns out
  // to pure white, so keep the pure white parts and drop the rest. Otherwise a lit shirt would hide the winks.
  core(s,gw,gh,out){
    const g=this.g,seen=this.seen,st=this.stack,G=this.G,cells=[s];let n=1;seen[s]=2;
    const near=(p,r,f)=>{const x=p%gw,y=p/gw|0;for(let j=-r;j<=r;j++)for(let i=-r;i<=r;i++){const a=x+i,b=y+j;if(a>=0&&b>=0&&a<gw&&b<gh)f(b*gw+a)}};
    for(let q=0;q<n;q++)near(cells[q],2,p=>{if(seen[p]===1){seen[p]=2;cells[n++]=p}});
    for(const c of cells){
      if(g[c]<WHITE||seen[c]===3)continue;
      let top=0,sx=0,sy=0,area=0;st[top++]=c;seen[c]=3;
      while(top){const p=st[--top];area++;sx+=p%gw;sy+=p/gw|0;near(p,1,q=>{if(seen[q]===2&&g[q]>=WHITE){seen[q]=3;st[top++]=q}})}
      if(area>1)out.push({x:(sx/area+.5)*G,y:(sy/area+.5)*G,area,big:true});
    }
  }
  r(area){return Math.sqrt(area/Math.PI)*this.G}         // radius of a light in picture pixels
  follow(blobs,t,opps){
    const H=this.H,pairs=[];
    this.touch(t);                                         // before matching: two lights may have passed each other since the last picture
    for(const k of this.tracks){
      const gone=(t-k.last)/1000,x=k.x+k.vx*Math.min(gone,.12),y=k.y+k.vy*Math.min(gone,.12);
      const gate=Math.min(.14,.05+.2*gone)*H+Math.max(0,this.r(k.size)-10);   // a light up close moves faster across the picture
      for(const b of blobs){const d=Math.hypot(b.x-x,b.y-y);if(d<gate)pairs.push([d+(k.gone?1e4:0),k,b])}
    }
    pairs.sort((a,b)=>a[0]-b[0]);                       // a light that is visible keeps its spot before one that is mid-wink
    const used=new Set(),hit=new Set();
    for(const [,k,b] of pairs){
      if(hit.has(k)||used.has(b))continue;hit.add(k);used.add(b);
      if(k.size>=4&&b.area<k.size*(k.size>40?.3:.42)){hit.delete(k);continue}      // only a glint (your own flash on their phone's glass): the light itself is off
      const dt=Math.max(1,t-k.last);
      if(k.gone){                                          // back after being dark
        const s=k.gone,d=t-s;k.gone=0;k.vx=(b.x-k.x)/dt*1000;k.vy=(b.y-k.y)/dt*1000;
        const w=k.ok&&opps.find(o=>o.id===k.who);if(w&&(k.away||d>(w.per===FAST?330:420))){k.soft=t;k.k=this.coming(w,t+30)-1}      // away for longer than a wink: it may be another light by now, so its next wink must prove it
        const left=k.away;k.away=0;                         // it was out of the picture, not dark: that says nothing about winks
        if(d>=70&&k.mixed!==1&&!left){                            // while lights overlap, going dark means nothing
          k.dark=k.dark.filter(x=>t-x<3000);k.dark.push(s);
          const o=opps.find(o=>o.id===k.who);if(o&&!k.mixed&&!this.fits(o,s,130))k.ok=false;
          if(opps.length&&!k.mixed&&!opps.some(o=>this.fits(o,s,130))&&++k.odd>=2){this.oddAt=t;this.blame=k;if(k.odd>=3)this.flicker=t}      // a light that keeps going dark when no player does: one wink is not proof for a while. Once can just be a fast turn.   // flickering lamps around: ask every light for three winks
          if(k.soft&&k.ok&&o&&d>=(o.per===FAST?80:110)&&d<=(o.per===FAST?330:420)&&this.fits(o,s,70)){this.claim(k,o,this.late(o,s),t)}
          if((d>=80||k.blur>70&&d+k.blur>=110)&&d<=520){k.dips.push({s,d,u:k.blur});if(k.dips.length>6)k.dips.shift();
            const [x,y,z]=k.dips.slice(-3);if(z&&!k.ok&&!opps.some(o=>this.lag[o.id]!=null&&[x,y,z].every(d=>this.fits(o,d.s,50)))&&z.s-x.s<2600&&Math.abs((z.s-y.s)-(y.s-x.s))<(opps.some(o=>o.per===FAST)&&z.s-x.s<1100?50:75)){this.flicker=t;this.blame=k}      // evenly blinking: a faulty lamp or an indicator, never a player
            this.match(k,t,opps)}
        }}
      else{k.vx=k.vx*.6+(b.x-k.x)/dt*400;k.vy=k.vy*.6+(b.y-k.y)/dt*400}
      k.x=b.x;k.y=b.y;k.last=t;k.size=k.size*.9+b.area*.1;
    }
    for(const k of this.tracks)if(!hit.has(k)&&!k.gone){k.gone=t;k.blur=t-k.last}   // blur: how unsure we are when it went dark
    this.tracks=this.tracks.filter(k=>t-k.last<700);
    for(const b of blobs)if(!used.has(b)){
      const k={n:this.next++,x:b.x,y:b.y,vx:0,vy:0,size:b.area,born:t,last:t,gone:0,dips:[],dark:[],odd:0,who:null,ok:false,soft:0,mixed:false,maybe:null,miss:0,k:0,good:0};
      const from=this.tracks.find(r=>r.mixed&&Math.hypot(r.x-b.x,r.y-b.y)<H*.08);   // splitting off from lights that overlapped
      if(from){k.mixed=1;k.maybe=new Set(from.maybe)}
      this.tracks.push(k);
    }
    this.check(t,opps);this.early(t,opps);
  }
  // Where to draw a light now: while it is mid-wink, keep it moving the way it was going.
  now(k,t){const s=k.gone?Math.min(.3,(t-k.last)/1000)*.9:0;return{x:k.x+k.vx*s,y:k.y+k.vy*s}}
  // Which wink of player o could this dip be, and how late did it arrive?
  late(o,s){
    const g=this.lag[o.id];
    if(g!=null){let r=null;const m=Math.round((s-o.t0-g)/o.per);for(let k=Math.max(0,m-1);k<=m+1;k++){const lag=s-winkAt(o.t0,o.per,k);if(!r||Math.abs(lag-g)<Math.abs(r.lag-g))r={k,lag}}return r}
    for(let k=Math.floor((s-o.t0)/o.per)+1,i=0;i<3&&k>=0;k--,i++){const lag=s-winkAt(o.t0,o.per,k);if(o.per===FAST?lag>=40&&lag<330:lag>=-40&&lag<375)return{k,lag}}return null}
  // A player's gaps alternate long and short. A lamp blinking steadily at the same average speed doesn't, however noisy the timing.
  uneven(c,a,b,k,o){return((b-a)-(a-c))*(k&1?1:-1)>SWING[o.per]}
  // Do the last four winks follow player o's rhythm, whatever the delay? One wink may be missing. If pictures were missing
  // when a light went dark, it may have done so any time since it was last seen (u).
  rhythm(k,o){
    const d=k.dips.slice(-4);if(d.length<4||k.dark.some(x=>x>d[0].s&&!d.some(q=>q.s===x)))return null;
    for(const odd of [0,1]){
      const at=j=>winkAt(0,o.per,j)-winkAt(0,o.per,odd);let j=odd,lo=-1e9,hi=1e9,fine=true;
      for(const q of d){const rel=q.s-d[0].s;
        if(q!==d[0]){let n=j+1;while(Math.abs(at(n+1)-rel)<Math.abs(at(n)-rel))n++;j=n}
        lo=Math.max(lo,rel-at(j)-Math.min(130,Math.max(0,q.u-40)));hi=Math.min(hi,rel-at(j));if(lo-hi>62)fine=false}
      if(!fine||j-odd>4||j-odd===3&&!(this.uneven(d[0].s,d[1].s,d[2].s,j-1,o)&&this.uneven(d[1].s,d[2].s,d[3].s,j,o)))continue;
      const s=d[3].s;let n=Math.max(0,Math.floor((s+300-o.t0)/o.per)+1);while(n>0&&((n&1)!==(j&1)||s-winkAt(o.t0,o.per,n)<-300))n--;
      const lag=s-winkAt(o.t0,o.per,n),me=o.self;
      if(me&&me.per===o.per){const two=2*o.per,m=((lag+o.t0-me.t0+40)%two+two)%two;if(m<(o.per===FAST?255:415))return null}      // your own flash in a mirror
      return{k:n,lag}
    }
    return null;
  }
  fits(o,s,ms){if(o.per===FAST)ms=Math.min(ms,85);const l=this.late(o,s),g=this.lag[o.id];return !!l&&(g==null||Math.abs(l.lag-g)<=ms)}
  match(k,t,opps){
    const d=k.dips,[c,a,b]=[d[d.length-3],d[d.length-2],d[d.length-1]],found=[];
    // The quick way. Once a player's delay is known, one wink at exactly the right moment is enough, if nobody else could have
    // winked then and nothing around is flickering. The next wink checks it: if that one is missing, the circle goes at once.
    if(!k.ok&&!k.mixed&&b.u<=105&&b.d>=(opps.some(o=>o.per===FAST)?80:110)&&b.d<=(opps.some(o=>o.per===FAST)?330:450)&&t-this.flicker>30000&&t-this.oddAt>6000){
      const f=opps.filter(o=>this.lag[o.id]!=null&&this.fits(o,b.s,55)&&!k.not?.has(o.id)&&k.dark.every(x=>this.fits(o,x,130))&&this.kept(k,o,b.s));
      const twin=this.tracks.some(r=>r!==k&&r.size>k.size&&Math.abs((r.gone||r.dips[r.dips.length-1]?.s||-1e9)-b.s)<70);      // the same wink on a bigger light: this one is its reflection
      if(f.length===1&&!twin&&opps.every(o=>o===f[0]||!this.fits(o,b.s,135)))return this.claim(k,f[0],this.late(f[0],b.s),t);
      // First meeting with the only opponent. If this phone has played before, it knows roughly how late a flash arrives: one wink at that moment will do.
      if(opps.length===1&&this.guess!=null&&this.lag[opps[0].id]==null&&k.dark.length===1&&!twin){const q=this.late(opps[0],b.s);if(q&&Math.abs(q.lag-this.guess)<=45)return this.claim(k,opps[0],q,t)}
      // Otherwise two winks in a row with the same delay.
      if(opps.length===1&&this.lag[opps[0].id]==null&&a&&a.u<=70&&k.dark.length===2){const p=this.late(opps[0],a.s),q=this.late(opps[0],b.s);if(p&&q&&q.k===p.k+1&&Math.abs(p.lag-q.lag)<=45)return this.claim(k,opps[0],q,t)}
    }
    if(a)for(const o of opps){
      const q=this.late(o,b.s),p=this.late(o,a.s),n=c&&this.late(o,c.s);if(!p||!q||q.k!==p.k+1)continue;
      const known=this.lag[o.id]!=null;
      if(known&&!k.dark.every(x=>this.fits(o,x,130)))continue;       // it also went dark when this player didn't wink: a flickering lamp
      if(known&&!k.mixed&&t-this.flicker>30000&&this.fits(o,a.s,70)&&this.fits(o,b.s,70)&&Math.abs(q.lag-p.lag)<=45)found.push([o,q]);
      else if(n&&p.k===n.k+1&&this.uneven(c.s,a.s,b.s,q.k,o)&&Math.max(n.lag,p.lag,q.lag)-Math.min(n.lag,p.lag,q.lag)<=95&&(!known||this.fits(o,b.s,170)))found.push([o,q]);
    }
    if(found.length===1)return this.claim(k,found[0][0],found[0][1],t);
    if(!found.length&&!k.mixed){
      const f=opps.map(o=>[o,this.rhythm(k,o)]).filter(([o,l])=>l&&(this.lag[o.id]==null||t-(this.sure[o.id]||0)>5000||this.fits(o,b.s,170)));
      if(f.length===1)return this.claim(k,f[0][0],f[0][1],t);
    }
    // Lights that just crossed: it can only be one of the players who crossed, so two winks are enough if they fit just one.
    const known=Object.values(this.lag);
    if(k.mixed===2&&known.length&&a&&a.u<=70&&b.u<=70){          // a wink that began while pictures were missing proves nothing
      const guess=known.reduce((x,y)=>x+y)/known.length;        // phones are alike, so a player not yet measured is probably about as late as the rest
      // Score each candidate on the last two winks together: both must arrive when that player's should, and one after the other.
      const f=opps.filter(o=>k.maybe.has('*')||k.maybe.has(o.id)).map(o=>{const l=this.late(o,b.s),p=a&&this.late(o,a.s),g=this.lag[o.id]??guess,row=l&&p&&l.k===p.k+1;
        return{o,l,row,new:this.lag[o.id]==null,off:l&&p?Math.max(Math.abs(l.lag-g),Math.abs(p.lag-g)):999,gap:row?Math.abs(l.lag-p.lag):999}}).sort((a,b)=>a.off-b.off);
      const [x,y]=f;if(!x||!x.row||x.off>90||x.gap>(x.new?70:90)||(y&&y.off<=135))return;      // someone else fits too, even if one of their winks went unseen: wait for the next wink
      this.claim(k,x.o,x.l,t);
    }
  }
  // Did this light also make the player's two winks before this one, if it was in view then?
  kept(k,o,s){
    const l=this.late(o,s),g=this.lag[o.id],near=o.per===FAST?60:100;
    for(const n of [l.k-1,l.k-2]){const due=winkAt(o.t0,o.per,n)+g;if(n>=0&&due-60>k.born&&s-due<2000&&!k.dark.some(x=>Math.abs(x-due)<near))return false}
    return true;
  }
  // How far along a light is: how many of its last winks came when some player's should have. For the marker shown before the circle.
  // Could this light still be a player? A lamp gives itself away by staying on when a player's wink is due.
  possible(k,t,opps){return !k.ok&&k.mixed!==1&&opps.some(o=>!k.not?.has(o.id)&&(this.lag[o.id]!=null||t-k.born<1500||k.dips.length>0))}
  closing(k,t,opps){
    if(k.ok||k.mixed===1||!k.dips.length||t-k.dips[k.dips.length-1].s>1900)return 0;let best=0;
    for(const o of opps){let n=0,p=null;for(let i=k.dips.length-1;i>=0&&n<3;i--){const l=this.late(o,k.dips[i].s);if(!l||p&&(Math.abs(l.lag-p.lag)>95||l.k>=p.k))break;n++;p=l}best=Math.max(best,n)}
    return best;
  }
  coming(o,from){const g=this.lag[o.id];let n=Math.max(0,Math.floor((from-g-o.t0)/o.per)-1);while(winkAt(o.t0,o.per,n)+g<from)n++;return n}      // the first wink of player o seen after `from`
  // Give a light to a player before it is proven, because it is where that player just was or went dark exactly on time.
  // Its next wink must arrive on time, or the circle goes at once.
  trust(k,o,t){
    const g=this.lag[o.id];if(g==null||k.mixed||k.not?.has(o.id)||this.tracks.some(r=>r!==k&&r.who===o.id&&r.ok&&!(r.gone&&t-r.last>300)))return false;
    for(const r of this.tracks)if(r!==k&&r.who===o.id){r.who=null;r.ok=false}
    k.who=o.id;k.ok=true;k.soft=t;k.k=this.coming(o,k.gone?k.gone-60:t+30)-1;k.miss=k.wins=k.evens=0;k.good=t;k.t0=o.key??o.t0;return true;
  }
  // A light that goes dark exactly when a player should: don't wait for it to come back.
  early(t,opps){
    if(t-this.flicker<30000||t-this.oddAt<6000)return;
    for(const k of this.tracks){
      const sure=k.ok&&k.soft&&k.soft<k.gone;                       // it was where they just were, and now it winks on time as well: proven
      if(!k.gone||k.ok&&!sure||k.mixed||k.tried===k.gone||t-k.gone<(sure?55:28)||t-k.gone>130||k.blur>70||k.gone-k.born<100)continue;k.tried=k.gone;
      if(k.x+k.vx*.15<this.W*.06||k.x+k.vx*.15>this.W*.94||k.y<this.H*.04||k.y>this.H*.96||Math.hypot(k.vx,k.vy)>this.H*.6)continue;      // it may just have left the picture
      if(this.tracks.some(r=>r!==k&&r.gone&&Math.abs(r.gone-k.gone)<20))continue;                      // several at once: something passed in front, or the picture blurred
      if(sure){const o=opps.find(o=>o.id===k.who);if(o&&this.fits(o,k.gone,50)&&k.dark.every(x=>this.fits(o,x,130)))this.claim(k,o,this.late(o,k.gone),t);continue}
      const f=opps.filter(o=>this.lag[o.id]!=null&&!k.not?.has(o.id)&&this.fits(o,k.gone,45)&&k.dark.every(x=>this.fits(o,x,130))&&this.kept(k,o,k.gone));
      if(f.length===1&&opps.every(o=>o===f[0]||!this.fits(o,k.gone,135)))this.trust(k,f[0],t);
    }
  }
  claim(k,o,l,t){
    const rival=this.tracks.find(r=>r!==k&&r.who===o.id&&r.ok);
    if(rival&&rival.size*1.3>k.size)return;             // same rhythm twice: a mirror image. The bigger light is the real one.
    for(const r of this.tracks)if(r!==k&&r.who===o.id){r.who=null;r.ok=false}
    if(k.who!==o.id||!k.ok||k.soft)this.locks.push({who:o.id,ms:Math.round(t-k.born),lag:Math.round(l.lag)});
    if(this.locks.length>200)this.locks.shift();
    if(this.blame===k)this.flicker=this.oddAt=-1e9;k.odd=0;        // the light that seemed to flicker was this player all along
    this.sure[o.id]=t;this.lag[o.id]=this.lag[o.id]==null||Math.abs(l.lag-this.lag[o.id])>170?l.lag:this.lag[o.id]*.7+l.lag*.3;
    k.who=o.id;k.ok=true;k.soft=0;k.mixed=false;k.maybe=null;k.miss=0;k.wins=0;k.not=null;k.k=l.k;k.good=t;k.t0=o.key??o.t0;
  }
  // How close counts as touching. A light not seen for a moment (mid-wink, or a dropped picture) may have moved on, so give
  // it more room the longer that lasts and the faster the two were moving.
  near(a,b,t,base){
    const unseen=x=>Math.max(0,t-x.last-(x.gone?0:45))/1000,s=Math.max(unseen(a),unseen(b)),v=x=>Math.min(.4*this.H,Math.hypot(x.vx,x.vy));
    return this.H*base+Math.max(.16*this.H,v(a)+v(b))*s+Math.max(0,this.r(a.size)+this.r(b.size)-20);
  }
  touch(t){
    // Lights that touch may swap places, so neither is trusted until it winks correctly again.
    for(const a of this.tracks)for(const b of this.tracks){
      if(a===b||t-b.born<150||b.size<a.size*.25)continue;
      if(Math.hypot(a.x-b.x,a.y-b.y)<this.near(a,b,t,.04)){a.maybe??=new Set([a.who||'*']);b.maybe??=new Set([b.who||'*']);for(const w of b.maybe)a.maybe.add(w);
        a.mixed=1;a.ok=false;a.dips.length=a.dark.length=0}
      }
  }
  check(t,opps){
    this.touch(t);
    for(const k of this.tracks)if(k.gone&&(k.x<0||k.y<0||k.x>this.W||k.y>this.H))k.away=1;
    for(const k of this.tracks){
      if(k.mixed===1&&!this.tracks.some(b=>b!==k&&Math.hypot(k.x-b.x,k.y-b.y)<this.near(k,b,t,.055))){k.mixed=2;k.dips.length=k.dark.length=0}
      if(!k.who)for(const o of opps){                     // was a wink due that this light didn't make?
        const g=this.lag[o.id];if(g==null||k.not?.has(o.id))continue;
        const wait=o.per===FAST?140:300,n=Math.floor((t-wait-g-o.t0)/o.per)+1;for(let i=n;i>=Math.max(0,n-1);i--){const due=winkAt(o.t0,o.per,i)+g;
          if(due+wait<t&&due-60>k.born){if(k.seen!==o.id+i&&!k.gone&&!k.dark.some(x=>Math.abs(x-due)<(o.per===FAST?95:150))){k.seen=o.id+i;(k.not??=new Set()).add(o.id)}break}}
      }
      if(!k.who)continue;
      const o=opps.find(p=>p.id===k.who);if(!o||k.t0!==(o.key??o.t0)){k.who=null;k.ok=false;k.dips.length=0;continue}
      if(k.mixed)continue;
      const lag=this.lag[o.id],n=k.k+1,due=winkAt(o.t0,o.per,n)+lag;
      if(k.soft&&t>due+100&&!k.gone&&!k.dark.some(x=>Math.abs(x-due)<95)){k.who=null;k.ok=false;k.soft=0;k.fooled=o.id;(k.not??=new Set()).add(o.id);continue}      // it stayed on when it should have winked: not a player
      if(t>due+dark(o.per)+(o.per===FAST?260:400)){                                // that wink should have been seen by now
        const d=k.dips.find(d=>Math.abs(d.s-due)<=(o.per===FAST?85:130));k.k=n;
        // Keep proving it: the last gaps must still alternate long and short, or this is a lamp that happens to blink at the same speed.
        const [x,y,z]=k.dips.slice(-3),even=z&&z===d&&y.s-x.s<o.per*1.5&&z.s-y.s<o.per*1.5&&((z.s-y.s)-(y.s-x.s))*(n&1?1:-1)<SWING[o.per]*(o.per===FAST?.3:.8);
        k.evens=even?(k.evens|0)+1:0;
        if(k.evens>(o.per===FAST?1:0)){k.evens=0;k.who=null;k.ok=false;k.dips.length=0;this.oddAt=this.flicker=t;this.blame=null;continue}
        if(d){k.miss=0;k.wins++;k.ok=true;k.soft=0;k.good=this.sure[o.id]=t;this.lag[o.id]=lag*.8+(d.s-due+lag)*.2}
        else if(o.per===FAST&&k.ok&&k.wins>2&&!k.miss)k.miss=1;      // well proven, and the next wink is only a moment away: allow one unclear wink
        else{k.ok=false;k.wins=0;if(++k.miss>1){k.who=null;k.dips.length=0}}
      }
    }
  }
}
if(typeof module!=='undefined')module.exports={Tracker,PERIODS,FAST,dark,SLOW,WINK,winkAt};
