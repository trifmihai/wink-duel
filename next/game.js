{
const $=id=>document.getElementById(id), now=()=>performance.now(), wait=ms=>new Promise(r=>setTimeout(r,ms)), clamp=(v,a,b)=>Math.min(b,Math.max(a,v)), RAD=Math.PI/180;
// ---- your name. Stays on this phone and goes only to the phones in your duel.
const tidy=s=>String(s||'').replace(/[^\p{L}\p{N} ._-]/gu,'').trim().slice(0,10);
let named='';try{named=tidy(localStorage.name1)}catch{}const myName=()=>named;
$('name').value=named;$('name').oninput=()=>{named=tidy($('name').value);try{localStorage.name1=named}catch{}};$('name').onkeydown=e=>{if(e.key==='Enter')$('name').blur()};
// ---- rules
const DAMAGE=25, BULLETS=20, KOS=3, OUT=8000, OUT_MIN=4000, SHAKE_CUT=250, SAFE=2000, LIFE_GAIN=25;
const AIM=.09;                              // aiming circle radius / short side of the picture
const SKY_UP=45, SKY_AWAY=50, LIFE_AWAY=45; // degrees: reload circle height above the horizon, and its distance from where you aim
const PICTURE_LATE=80;                      // ms from the camera seeing something to the page getting it, when Safari doesn't say
const LIFE_STAYS=9000, LIFE_EVERY=[20000,34000];
const NAMES=['Host','Two','Three','Four'];
let mode=null, net=null, W=null, st=null, slot=0, bullets=BULLETS, tracker=new Tracker(), run=0;
let stream, track, last=-1e4, taken={}, feed={}, sky={reload:null,life:null}, lifeSeen=0, log=[], fps=[], frames=0, fpsAt=0, seenLights=0, phase='', startLife=100, testing=null;

// ---- camera and flash
const video=$('cam');
async function openCam(){
  stream=await navigator.mediaDevices.getUserMedia({audio:false,video:{facingMode:{ideal:'environment'},width:{ideal:1280},height:{ideal:720},frameRate:{ideal:30}}});
  track=stream.getVideoTracks()[0];video.srcObject=stream;await video.play();
}
const hasTorch=()=>!!track?.getCapabilities?.().torch;
let torchMs=[], chain=Promise.resolve(), wantLight=false, winkT, waiting=0, form=0, slowFlash=0, winks=[0,0], torchAt=-1e4;
let offs=[];                               // when the flash last went dark
const FORMS=[on=>({advanced:[{torch:on}]}),on=>({torch:on,advanced:[{torch:on}]})];         // Safari versions differ in which one they obey
const middle=a=>[...a].sort((x,y)=>x-y)[a.length>>1]||0;
// Switches the flash. Gives back true if it did, false if a wink had to be left out.
function light(on,wink){waiting++;return chain=chain.then(async()=>{
  if(!track||track.readyState!=='live')return false;
  const most=st?.per===FAST?3:2;             // safety limit, whatever the timers do: never more flashes than this within a second
  if(!on&&offs.length>=most){
    // The light changes a little after we ask. Expect that to go 35 ms faster than it ever has lately, to stay on the safe side.
    const early=1010-(now()+Math.max(0,Math.min(...torchMs.slice(-20),999)-35)-offs[offs.length-most]);
    if(wink&&early>80)return false;if(early>0)await wait(early);        // a wink can be skipped; going out for a knockout just waits
  }
  const t=torchAt=now();try{await track.applyConstraints(FORMS[form](on))}catch{}
  torchMs.push(Math.round(now()-t));if(torchMs.length>60)torchMs.shift();if(!on)offs=[...offs.slice(-2),now()];
  if(on&&torchMs.length===1){await wait(200);if(track?.getSettings().torch===false){form=1;try{await track.applyConstraints(FORMS[1](on))}catch{}}}     // only checked once: asking twice every time would halve the speed
  return true;
}).finally(()=>waiting--)}
// In the lobby: two short blinks, to learn how fast this phone's flash answers.
async function measure(){
  if(slowFlash)return;torchMs=[];const mine=run;
  for(let i=0;i<4;i++){await light(i%2===0);await wait(i%2?620:120);if(mine!==run||phase==='count'||phase==='play'){if(!wantLight)light(false);break}}
  if(torchMs.length>2)torchMs.shift();                  // the very first switch is always slower
  if(torchMs.length>2&&middle(torchMs)>165){slowFlash=1;if(st&&!st.t0)st.slow=1}
}
function steady(on){if(wantLight!==on){wantLight=on;light(on)}}
// Wink at this player's own rhythm, on the shared clock.
// With only two players both use the fastest rhythm, SHIFT apart, so neither phone's own flash hides the other's.
const SHIFT={[PERIODS[0]]:365,[FAST]:185}, rhythm=(slot,slow)=>slow?SLOW[slot]:W&&Object.keys(W.ps).length===2&&slot<2?(st?.nf||others().some(o=>o.st.nf)?PERIODS[0]:FAST):PERIODS[slot];
// The fast rhythm needs a flash that answers quickly and clocks that agree. If either phone can't, both use the normal one.
let noFast=0;const quick=()=>!noFast&&(fps[fps.length-1]??30)>=22&&!slowFlash&&(torchMs.length<3||middle(torchMs)<=110)&&(net.host||Math.min(...net.pings.map(p=>p.rtt),999)<=200);
function slower(){if(st.per!==FAST)return;st.per=null;setRhythm(100);winking();publish()}
function setRhythm(soon){                  // from now on, wink in this round's rhythm
  st.per??=rhythm(slot,st.slow);const t=net.time()+soon,shift=SHIFT[st.per],two=Object.keys(W?.ps||{}).length===2&&shift;
  st.t0=two?Math.max(1,Math.floor((t-slot*shift)/(2*st.per))*2*st.per+slot*shift):t;
}
function winking(){
  clearTimeout(winkT);if(!net||!st?.t0)return;
  if(!st.slow&&torchMs.length>=5&&middle(torchMs.slice(-8))>165){slowFlash=st.slow=1;st.per=null;setRhythm(100);publish()}      // this phone's flash can't keep up: use the slower rhythm, and tell the others
  if(st.per===FAST&&torchMs.length>=6&&middle(torchMs.slice(-8))>130){noFast=st.nf=1;return slower()}
  const per=st.per??=rhythm(slot,st.slow),T=net.time(),t0=st.t0;let k=Math.max(0,Math.floor((T-t0)/per)-1);while(winkAt(t0,per,k)<T+4)k++;const due=winkAt(t0,per,k);
  winkT=setTimeout(()=>{
    if(st?.t0&&wantLight&&net&&net.time()-due<70){
      const t=now();if(waiting)winks[1]++;else light(false,true).then(did=>{winks[did?0:1]++;if(did)setTimeout(()=>{if(wantLight)light(true)},dark(per)-(now()-t))});
    }
    winking()},due-T);
}
function closeCam(){wantLight=false;clearTimeout(winkT);stream?.getTracks().forEach(t=>t.stop());stream=track=null;video.srcObject=null}
let lock;const keepAwake=async()=>{try{lock=await navigator.wakeLock.request('screen')}catch{}};
document.addEventListener('visibilitychange',async()=>{
  if(document.hidden||!mode)return;
  keepAwake();Sound.wake();net?.resync();
  if(track?.readyState==='ended')try{await openCam()}catch{return leave('The camera stopped. Start again.')}
  video.play().catch(()=>{});if(wantLight)light(true);winking();
});

// ---- which way the phone points
let pose=null, poses=[], shakeAt=0;
addEventListener('deviceorientation',e=>{if(e.beta==null)return;
  const a=(e.alpha||0)*RAD,b=e.beta*RAD,g=(e.gamma||0)*RAD,[sa,ca,sb,cb,sg,cg]=[Math.sin(a),Math.cos(a),Math.sin(b),Math.cos(b),Math.sin(g),Math.cos(g)];
  pose={t:now(),x:[ca*cg-sa*sb*sg,sa*cg+ca*sb*sg,-cb*sg],y:[-sa*cb,ca*cb,sb],f:[-(ca*sg+sa*sb*cg),-(sa*sg-ca*sb*cg),-cb*cg]};
  poses.push(pose);if(poses.length>40)poses.shift();
});
addEventListener('devicemotion',e=>{
  const a=e.acceleration,t=now();if(!a||a.x==null||!st?.dead)return;
  if(Math.hypot(a.x,a.y,a.z)>13&&t-shakeAt>140){shakeAt=t;st.s.shake++;st.cut=Math.min(OUT-OUT_MIN,(st.cut||0)+SHAKE_CUT)}
});
const dot=(a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2];
// A direction exactly `away` degrees from where the phone points now and `up` degrees above the horizon, so everyone turns equally far.
function place(up,away){
  if(!pose)return null;
  const e=Math.asin(clamp(pose.f[2],-1,1)),az=Math.atan2(pose.f[1],pose.f[0]),u=up*RAD;
  const c=clamp((Math.cos(away*RAD)-Math.sin(e)*Math.sin(u))/Math.max(.02,Math.cos(e)*Math.cos(u)),-1,1),h=az+Math.acos(c)*(Math.random()<.5?-1:1);
  return[Math.cos(u)*Math.cos(h),Math.cos(u)*Math.sin(h),Math.sin(u)];
}
function project(d){const k=.785*Math.max(video.videoWidth,video.videoHeight)*screenK(),x=dot(d,pose.x),y=dot(d,pose.y),z=dot(d,pose.f),b=z>.05?bent(k*x/z,-k*y/z):{x:x*9999,y:-y*9999};return{...b,ahead:z>.05,ang:Math.atan2(-y,x)}}
const screenK=()=>Math.max(innerWidth/video.videoWidth,innerHeight/video.videoHeight);

// ---- the picture
const cv=document.createElement('canvas'),cx=cv.getContext('2d',{willReadFrequently:true});let short=360;
let fresh=false, seenAt=0, hintAt=0, lastPic=0;
let gaps={wink:0,other:0}, seen={looks:0,circle:0,closing:0,lights:0};      // for the shot log: longest gap between camera pictures near this phone's own winks and otherwise, and what was in view
function look(t){
  const w=video.videoWidth,h=video.videoHeight;if(w<160||h<160)return false;   // still starting up
  const k=short/Math.min(w,h),cw=Math.round(w*k),ch=Math.round(h*k);
  if(cv.width!==cw||cv.height!==ch){cv.width=cw;cv.height=ch;tracker.tracks=[]}
  if(lastPic){const g=Math.round(t-lastPic),w=lastPic-torchAt<250?'wink':'other';if(g<2000&&g>gaps[w])gaps[w]=g}lastPic=t;
  fresh=true;cx.drawImage(video,0,0,cw,ch);turned(cw,ch,shotAt);
  tracker.frame(cx.getImageData(0,0,cw,ch).data,cw,ch,t,mode==='practice'?[]:rivals());seenLights=tracker.tracks.length;
  if(mode!=='practice')remember(t);
  frames++;if(!fpsAt)fpsAt=t;
  if(t-fpsAt>10000){const f=frames*1000/(t-fpsAt);fps.push(+f.toFixed(1));frames=0;fpsAt=t;if(f<20&&phase==='play'&&!st.dead&&st.per===FAST){noFast=st.nf=1;slower()}if(f<25){if(short>270)short=270;else View.lighter()}}
  return true;
}
// When the phone turns, move every followed light by the same amount, so a circle never hangs where its light used to be.
// The picture arrives later than the motion sensors, so use where the phone pointed when it was taken.
let posed=null, shotAt=0;
function turned(cw,ch,at){
  let pose=null;for(const p of poses)if(!pose||Math.abs(p.t-at)<Math.abs(pose.t-at))pose=p;
  if(pose&&posed&&pose!==posed){
    const f=.785*Math.max(cw,ch);
    for(const k of tracker.tracks){
      const a=(k.x-cw/2)/f,b=-(k.y-ch/2)/f,d=[0,1,2].map(i=>posed.f[i]+posed.x[i]*a+posed.y[i]*b),z=dot(d,pose.f);
      if(z>.05){k.x=cw/2+f*dot(d,pose.x)/z;k.y=ch/2-f*dot(d,pose.y)/z}else k.x=-9999;
    }
  }
  if(pose)posed=pose;
}
// Where in the room each opponent was last seen, and which lights turned out to be lamps. When you turn back, the circle is there at once.
const FLAT={x:[1,0,0],y:[0,1,0],f:[0,0,1]};let mem={},lamps=[];
const toRoom=k=>{const f=.785*Math.max(cv.width,cv.height),p=posed||FLAT,a=(k.x-cv.width/2)/f,b=-(k.y-cv.height/2)/f,l=Math.hypot(1,a,b);return[0,1,2].map(i=>(p.f[i]+p.x[i]*a+p.y[i]*b)/l)};
const apart=(a,b)=>Math.acos(clamp(dot(a,b),-1,1))/RAD;
const isLamp=k=>!!k.dir&&lamps.some(l=>apart(l.d,k.dir)<3);
function remember(t){
  const R=rivals(),T=tracker.tracks;lamps=lamps.filter(l=>t-l.t<(posed?20000:700));
  for(const k of T)if(!k.gone){k.dir=toRoom(k);
    if(k.ok&&!k.soft){mem[k.who]={d:k.dir,t,size:k.size};lamps=lamps.filter(l=>apart(l.d,k.dir)>4)}
    else if(!k.who&&R.length&&!k.mixed&&R.every(o=>k.not?.has(o.id))&&!k.dips.length){const l=lamps.find(l=>apart(l.d,k.dir)<3);if(l){l.d=k.dir;l.t=t}else if(lamps.length<12)lamps.push({d:k.dir,t})}}
  for(const k of T)if(k.fooled){delete mem[k.fooled];k.fooled=null}      // that was a lamp, so they are not where they were: don't try the next light
  if(t-tracker.flicker<30000)return;                                     // something here blinks: only trust proven lights
  const lost=R.filter(o=>{const m=mem[o.id];return m&&t-m.t<(posed?5000:900)&&!T.some(k=>k.who===o.id&&k.ok&&!(k.gone&&t-k.last>300))}),room=m=>Math.min(20,6+12*(t-m.t)/1000);
  for(const o of lost){
    const m=mem[o.id],near=T.filter(k=>!k.gone&&!k.who&&!k.mixed&&!k.not?.has(o.id)&&!isLamp(k)&&!k.dark.length&&k.size<m.size*5+4&&k.size>m.size/5-1).map(k=>({k,d:apart(m.d,k.dir)})).filter(q=>q.d<room(m)).sort((a,b)=>a.d-b.d);
    if(near[0]&&(!near[1]||near[1].d>near[0].d*2+2)&&!lost.some(p=>p!==o&&apart(mem[p.id].d,near[0].k.dir)<room(mem[p.id])))tracker.trust(near[0].k,o,t);
  }
}
const others=()=>W?Object.entries(W.ps).filter(([id,p])=>id!==net.id&&p.st.rd===W.rd).map(([id,p])=>({id,...p})):[];
const rivals=()=>others().filter(p=>p.st.t0&&!p.st.dead).map(p=>({id:p.id,t0:p.st.t0-net.off,per:SWING[p.st.per]?p.st.per:rhythm(p.slot,p.st.slow),key:p.st.t0,self:st?.t0?{t0:st.t0-net.off,per:st.per}:null}));
const pxK=()=>screenK()*video.videoWidth/cv.width;
let sway=[0,0];                             // how far your breathing has shifted the picture on screen: circles shift with it
const bent=(x,y)=>View.on?View.bend(x-sway[0]*innerHeight/2,y+sway[1]*innerHeight/2):{x,y};
const place2=k=>{const s=pxK(),q=tracker.now(k,now());return bent((q.x-cv.width/2)*s,(q.y-cv.height/2)*s)};
const radius=()=>AIM*Math.min(video.videoWidth,video.videoHeight)*screenK()*View.zoom;
const around=(k,r)=>Math.max(r,Math.min(innerWidth*.36,tracker.r(k.size)*pxK()*View.zoom*1.15));   // a light up close gets a bigger circle
function targets(t){
  const r=radius();
  return tracker.tracks.filter(k=>mode==='practice'?t-k.born>300&&t-k.last<200:k.ok&&t-k.last<450)
    .map(k=>{const p=place2(k),o=mode==='practice'?null:others().find(o=>o.id===k.who);return{k,o,...p,d:Math.hypot(p.x,p.y),r:around(k,r)}}).filter(q=>(mode!=='practice'||q.k.size<cv.width*cv.height/320)&&q.k.x>0&&q.k.y>0&&q.k.x<cv.width&&q.k.y<cv.height&&(mode==='practice'||q.o&&!q.o.st.dead));
}

// ---- circles, arrow, screen
const NS='http://www.w3.org/2000/svg',ringBox=$('rings'),pool={};
const dashes=(n,of)=>{const w=100/of,on=n>0?((w-3)+' 3 ').repeat(n-1)+(w-3)+' 200':'0 200';return on};      // n of `of` pieces of a circle
const ICON={reload:'M-9 15V-5C-9-13-7-17-5-19H5C7-17 9-13 9-5V15ZM-9 8H9M-9 1H9M-9-6H9',life:'M-5-16H5V-5H16V5H5V16H-5V5H-16V-5H-5Z'};
function ring(key,x,y,r,{cls='',part=null,label=''}={}){
  let s=pool[key];
  if(!s){
    s=pool[key]=document.createElementNS(NS,'svg');s.setAttribute('viewBox','-50 -50 100 100');s.dataset.key=key;const scope=ICON[key];s.base='r '+(scope?'scope '+key:'p');
    s.innerHTML=(scope?'<circle class="rim" r="46"/><circle class="glass" r="40"/><circle class="edge" r="52"/><circle class="a" r="40"/><circle class="bg" r="33" pathLength="100"/><circle class="l" r="33" pathLength="100"/><path class="icon" d="'+ICON[key]+'"/>':'<circle class="o" r="46"/><circle class="a" r="46"/><circle class="o two" r="56"/><circle class="bg" r="56" pathLength="100"/><circle class="l" r="56" pathLength="100"/>')+'<g><rect y="0" height="21" rx="3"/><text y="14.6"></text></g>';
    s.bg=s.querySelector('.bg');s.l=s.querySelector('.l');s.two=s.querySelector('.two');s.tag=s.querySelector('g');ringBox.append(s);
  }
  if(s.style.display!==''||!s.now){s.style.display='';s.now={x,y,r:r*1.25}}      // new circles close in on the light
  const n=s.now,f=key[0]==='p'&&!calm?Math.min(1,.4+Math.hypot(x-n.x,y-n.y)/6):1;   // only trembles of a pixel or two are smoothed: anything more, and the circle is on the light in the same picture
  n.x+=(x-n.x)*f;n.y+=(y-n.y)*f;n.r+=(r-n.r)*(calm?1:.45);x=n.x;y=n.y;r=n.r;s.setAttribute('class',s.base+' '+cls+(now()-s.struck<130?' struck':''));
  const k=r/46;s.style.transform=`translate(${(innerWidth/2+x).toFixed(1)}px,${(innerHeight/2+y).toFixed(1)}px) scale(${k.toFixed(3)})`;
  s.bg.style.display=s.l.style.display=part?'':'none';if(s.two)s.two.style.display=part?'':'none';if(part){s.bg.setAttribute('stroke-dasharray',part.of?dashes(part.of,part.of):'100 0');s.l.setAttribute('stroke-dasharray',part.of?dashes(part.n,part.of):part.n+' 200')}
  s.tag.style.display=label?'':'none';if(label){s.tag.setAttribute('transform',`translate(0 58) scale(${(1/k).toFixed(3)})`);if(s.label!==label){s.label=label;s.tag.lastChild.textContent=label;const w=label.length*7.6+14;s.tag.firstChild.setAttribute('x',-w/2);s.tag.firstChild.setAttribute('width',w)}}
  s.used=true;
}
function draw(t){
  for(const k in pool)pool[k].used=false;
  const r=radius(),fighting=(phase==='play'||mode==='practice')&&!st?.dead;let point=null;
  if(fighting){
    for(const q of targets(t)){const safe=q.o&&q.o.st.prot>net.time();if(q.o)seenAt=t;ring('p'+(q.o?q.o.slot:q.k.n),q.x,q.y,q.r,{cls:(safe?'shield ':'')+(q.d<q.r?'on':''),part:q.o&&!W.rules.range?{n:Math.ceil(q.o.st.life/DAMAGE),of:4}:null,label:q.o&&(others().length>1||q.o.st.name)?nameOf(q.o.id):''})}
    if(mode!=='practice'){const R=rivals(),near=tracker.tracks.filter(k=>t-k.last<450&&tracker.possible(k,t,R)&&!isLamp(k)).map(k=>{const p=place2(k);return{k,d:Math.hypot(p.x,p.y)}}).sort((a,b)=>a.d-b.d)[0];
      for(const k of tracker.tracks){const n=t-k.last<450?tracker.closing(k,t,R):0;if(k.ok)continue;if(n)corners(k,n);else if(near?.k===k&&near.d<innerWidth*.5)corners(k,1)}}        // the light nearest your aim is marked the moment it comes into view
    for(const n of ['life','reload'])if(sky[n]&&pose){const p=project(sky[n]);sky[n].at=p;const on=p.ahead&&Math.hypot(p.x,p.y)<r*1.3;if(p.ahead)ring(n,p.x,p.y,r*1.3,{cls:on?'on':'',part:n==='reload'?{n:0,of:BULLETS}:{n:100*clamp(1-(t-sky.life.born)/LIFE_STAYS,0,1)},label:n==='reload'?'Reload':'+'+LIFE_GAIN+' life'});
      if(!p.ahead||Math.abs(p.x)>innerWidth/2-20||Math.abs(p.y)>innerHeight/2-20)point=p}
  }
  for(const k in pool)if(!pool[k].used){if(k[0]==='c'){pool[k].remove();delete pool[k]}else pool[k].style.display='none'}
  const show=point&&(mode==='practice'||W?.rules.arrow);$('arrow').hidden=!show;if(show)$('arrow').style.transform=`rotate(${point.ang}rad)`;
}
// A white circle, the moment a light that may be a player comes into view. It turns red when a blink proves it.
function corners(k,n){
  const key='c'+k.n;let s=pool[key];
  if(!s){s=pool[key]=document.createElementNS(NS,'svg');s.setAttribute('viewBox','-50 -50 100 100');s.innerHTML='<circle class="o" r="46"/><circle class="w" r="46"/>';s.dataset.key=key;ringBox.append(s)}
  const p=place2(k),r=around(k,radius()),q=s.now?.t>now()-200?s.now:s.now={r:r*1.25};q.r+=(r-q.r)*(calm?1:.45);q.t=now();
  s.style.display='';s.setAttribute('class','c'+(n>1?' two':''));s.style.transform=`translate(${(innerWidth/2+p.x).toFixed(1)}px,${(innerHeight/2+p.y).toFixed(1)}px) scale(${(q.r/46).toFixed(3)})`;s.used=true;
}
function tag(text,kind){const e=document.createElement('span');e.className='tag '+kind;e.textContent=text;$('tags').replaceChildren(e);setTimeout(()=>e.remove(),1700)}
let sayT;function say(s,ms=1600){clearTimeout(sayT);$('say').textContent=s;if(ms)sayT=setTimeout(()=>$('say').textContent='',ms)}
// ---- how the body and the camera react. Springs, so movements overlap smoothly instead of restarting.
const calm=matchMedia('(prefers-reduced-motion:reduce)').matches;
let adr=0, beatT=0, breathT=0;                // how worked up you are, 0 to 1. It drives your heart, your breathing and how steady you hold the camera.
const rush=x=>{adr=Math.min(1,adr+x)};
const fx={beat:0,punch:0,daze:0,crack:0,x:0,y:0,a:0,z:0,vx:0,vy:0,va:0,vz:0,expo:1,glow:0,haze:0,dead:0,fall:0,low:0,red:0,was:0};
let blinkAt=-1e4;const mayBlink=()=>now()-blinkAt>400&&!!(blinkAt=now());      // however fast you tap or get hit, the screen flashes at most 3 times a second
function kick(kind){
  const side=Math.random()<.5?-1:1,blink=mayBlink();
  if(kind==='shot'){fx.haze=Math.min(1,fx.haze+.5);if(calm)return void(blink&&(fx.glow=.25));if(blink){fx.glow=1;fx.expo=.72}fx.punch=.55;fx.vy=Math.min(560,fx.vy+430+130*adr);fx.vx+=side*90;fx.va+=side*14;fx.vz=Math.min(.75,fx.vz+.75)}
  else if(kind==='near'){if(!calm){fx.vx+=side*260;fx.va+=side*20;fx.punch=.4}}
  else{fx.red=1;fx.daze=1;fx.punch=1;if(blink)fx.expo=.6;if(!calm){fx.vx+=side*900;fx.vy-=520;fx.va-=side*62;fx.vz=Math.min(1.1,fx.vz+1.1)}}
  return blink;
}
function turnRate(){const a=poses[poses.length-1],b=poses[poses.length-3];return a&&b&&a.t>b.t&&now()-a.t<120?[dot(a.f,b.x)*1000/(a.t-b.t),dot(a.f,b.y)*1000/(a.t-b.t)]:[0,0]}
function paint(id){
  if(id!==run)return;requestAnimationFrame(()=>paint(id));
  const t=now(),dt=Math.min(.05,(t-fx.was)/1000||.016);fx.was=t;
  for(let i=0;i<3;i++){const h=dt/3;for(const [p,v,k,d] of [['x','vx',260,17],['y','vy',300,20],['a','va',240,15],['z','vz',220,22]]){fx[v]+=(-k*fx[p]-d*fx[v])*h;fx[p]+=fx[v]*h}}
  const out=!!st?.dead&&phase==='play',go=(n,to,s)=>fx[n]+=(to-fx[n])*(1-Math.exp(-dt/s));
  go('expo',1,.28);go('glow',0,.075);go('haze',0,.9);go('red',0,.7);go('beat',0,.13);go('punch',0,.075);go('daze',0,.75);go('crack',st&&!out?1:0,.12);
  if(phase==='play'||mode==='practice'){const rest=st?.life<=25&&!out?.75:(100-(st?.life??100))/220;adr+=(rest-adr)*(1-Math.exp(-dt/(adr>rest?5:1.5)));breathT+=dt*6.283*(.26+.34*adr)}else adr=0;go('dead',out?1:0,out?.35:.5);go('fall',out&&!calm?1:0,out?.22:.3);go('low',st&&st.life<=25&&!out&&phase==='play'?1:0,.6);
  const busy=fx.glow+fx.haze+fx.red+fx.punch>.02||Math.abs(fx.expo-1)>.01||(out?1-fx.dead:fx.dead)>.01;
  if(fresh||busy){const [a,b]=calm?[0,0]:turnRate();sway=calm?[0,0]:[Math.sin(breathT*.5)*(.003+.006*adr),Math.sin(breathT)*(.004+.009*adr)];View.draw(video,fresh,{expo:fx.expo,glow:fx.glow,haze:fx.haze,dead:fx.dead,fall:fx.fall,low:Math.max(fx.low*.55,fx.red),beat:fx.beat,punch:fx.punch,daze:calm?0:fx.daze,crack:fx.crack,sway,smear:[clamp(a*.016,-.05,.05),clamp(b*.016,-.05,.05)]});fresh=false}
  const still=Math.abs(fx.x)+Math.abs(fx.y)<.15&&Math.abs(fx.a)<.02&&Math.abs(fx.z)<.001;      // leave the layer alone while nothing pushes it
  $('view').style.transform=calm||still?'':`translate(${fx.x.toFixed(2)}px,${fx.y.toFixed(2)}px) rotate(${fx.a.toFixed(3)}deg) scale(${(1+Math.min(.06,Math.hypot(fx.x,fx.y)/260+Math.abs(fx.a)/50)+Math.max(0,fx.z)).toFixed(4)})`;
  if(late.length)settle(t);draw(t);
}
// ---- vibration. Shots tick through the invisible switch under your finger (#tap). Without a finger on the screen an iPhone
// only vibrates on iOS 18 to 26.4, so a hit or a knockout also plays a buzz deep enough to feel through the phone.
function buzz(times,ms=60){
  try{if(navigator.vibrate)return void navigator.vibrate(times.flatMap((t,i)=>i?[Math.max(20,t-times[i-1]-ms),ms]:[ms]))}catch{}
  $('tick').disabled=false;for(const t of times)setTimeout(()=>{if(mode)$('tap').click()},t);
}
function flash(cls,ms){const c=$('game').classList;c.remove(cls);void $('game').offsetWidth;c.add(cls);setTimeout(()=>c.remove(cls),ms)}
function hud(){
  if(!st)return;
  $('life').firstElementChild.textContent=st.life;$('life').lastElementChild.style.setProperty('--v',st.life+'%');
  const g=$('game').classList;g.toggle('low',st.life<=25&&!st.dead);g.toggle('dead',!!st.dead&&phase==='play');g.toggle('menu',phase==='lobby'||phase==='end');
  const a=$('ammo');if(a.children.length!==BULLETS)a.innerHTML='<i></i>'.repeat(BULLETS);[...a.children].forEach((e,i)=>e.className=i<bullets?'':'x');a.dataset.n=`[${bullets}/${BULLETS}]`;
  if(!W)return;
  const s=$('score');s.replaceChildren(...Object.entries(W.ps).sort((a,b)=>(b[0]===net.id)-(a[0]===net.id)||a[1].slot-b[1].slot).map(([id])=>{const e=document.createElement('span'),b=document.createElement('b');b.textContent=id===net.id?'You':nameOf(id);e.append(b);for(let i=0;i<KOS;i++){const d=document.createElement('i');if(i<(W.ko[id]||0))d.className='k';e.append(d)}return e}));
  s.hidden=W.rules.range||phase==='lobby';
}
setInterval(()=>{if(!mode)return;const d=new Date(),p=n=>String(n).padStart(2,'0');$('osd').textContent=`${d.getFullYear()}-${p(d.getMonth()+1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}\nBODY ${slot+1}  ${myName()}`},500);
const nameOf=id=>W.ps[id]?.st.name||(Object.keys(W.ps).length===2?'Them':NAMES[W.ps[id]?.slot]||'Someone');

// ---- tapping
function score(id){
  st.s.hit++;rush(.08);if(id)st.dmg[id]=(st.dmg[id]||0)+1;
  setTimeout(()=>{Sound.play('hit');Sound.play('kick',.6);buzz([0,45,90]);$('mark').classList.add('go');setTimeout(()=>$('mark').classList.remove('go'),90);
    const s=pool['p'+(W?.ps[id]?.slot)];if(s&&id)s.struck=now()},55);
}
// Shots at a light that wasn't confirmed yet. If its next blink proves it is a player, the shot counts after all.
let late=[];
function settle(t){
  late=late.filter(({k,e,t:at})=>{
    const o=k.ok&&!k.soft&&others().find(o=>o.id===k.who),done=r=>{e.result=r;e.waited=Math.round(t-at);testing?.shot(e);publish();hud()};
    if(!st||st.dead||phase!=='play')return e.result='too late',false;
    if(o){if(o.st.dead||o.st.prot>net.time())done('protected');else{e.who=NAMES[o.slot];score(o.id);done('hit')}return false}
    if(t-at<1500&&t-k.last<700)return true;
    done('light not confirmed');return false;
  });
}
function tap(){
  Sound.wake();const t=now();if(st?.dead&&phase==='play')return true;      // while you're out, a tap is a heartbeat under your finger
  if(!st||st.dead||(phase!=='play'&&mode!=='practice'))return;
  if(testing&&(late.length||!testing.ready()))return;
  last=t;const r=radius();
  if(bullets<=0){
    const p=sky.reload&&pose&&project(sky.reload);
    if(p&&p.ahead&&Math.hypot(p.x,p.y)<r*1.3){reload();return true}
    st.s.dry++;Sound.play('empty');say(sky.reload?'Empty. Raise your phone to the reload circle and tap it.':'Reloading…');return;
  }
  const free=W?.rules.range;if(!free)bullets--;
  st.s.shot++;Sound.play('shot');Sound.play('kick');rush(.05);Sound.play('casing',1,.36+Math.random()*.2,.35);kick('shot');
  const p=sky.life&&pose&&project(sky.life),q=targets(t).sort((a,b)=>a.d-b.d)[0],e={n:st.s.shot,at:Math.round(t),lights:seenLights};
  if(p&&p.ahead&&Math.hypot(p.x,p.y)<r*1.3){
    e.result='life pickup';
    if(mode==='practice'){st.s.pick++;gain()}else{st.claim={n:lifeSeen,ms:Math.round(t-sky.life.born)};sky.life=null}
  }else if(q&&q.d<q.r){
    e.off=+(q.d/q.r).toFixed(2);e.size=Math.round(q.k.size);
    if(q.o){e.who=NAMES[q.o.slot];e.lag=Math.round(tracker.lag[q.o.id]);e.sinceWink=Math.round(t-q.k.good)}
    if(q.o&&q.o.st.prot>net.time()){e.result='protected';say('They just got up. Give them a second.')}
    else if(q.k.soft){e.result='waiting';late.push({k:q.k,e,t})}      // where they just were, but not proven yet: their next blink decides
    else{e.result='hit';score(q.o?.id)}
  }else{
    const R=mode==='practice'?[]:rivals(),k=tracker.tracks.filter(k=>!k.ok&&k.mixed!==1&&t-k.last<450).map(k=>{const p=place2(k);return{k,d:Math.hypot(p.x,p.y),r:around(k,r)}}).filter(q=>q.d<q.r).sort((a,b)=>a.d-b.d)[0]?.k;
    e.result='miss';if(k&&tracker.possible(k,t,R)){e.result='waiting';late.push({k,e,t})}      // it may be a player who hasn't blinked yet: the next blink decides
  }
  if(e.result==='miss'||e.result==='waiting'){const o=q?.o;if(o&&q.d<q.r*3.2)st.near[o.id]=(st.near[o.id]||0)+1}      // close enough for them to hear it go past
  log.push(e);if(e.result!=='waiting')testing?.shot(e);publish();
  if(bullets===0)setTimeout(empty,260);
  hud();return true;
}
function empty(){
  if(!st||st.dead||bullets>0||sky.reload)return;
  sky.reload=place(SKY_UP,SKY_AWAY);
  if(!sky.reload){say('Reloading…',3000);const s=st;return void setTimeout(()=>{if(st===s&&bullets===0&&!st.dead)reload()},3000)}   // no motion sensors
  Sound.play('empty');say('Empty. Raise your phone to the reload circle and tap it.',3500);
}
function reload(){bullets=BULLETS;sky.reload=null;st.s.rel++;Sound.play('reload');tag('+'+BULLETS+' bullets','good');say('',0);publish();hud()}
function gain(){View.crack(-1);st.life=Math.min(100,st.life+LIFE_GAIN);sky.life=null;Sound.play('pickup');tag('+'+LIFE_GAIN+' life','good');publish();hud()}

// ---- life and revival
function hurt(from){
  st.life=Math.max(0,st.life-DAMAGE);st.s.got++;tag('-'+DAMAGE+' life','bad');if(kick('hurt'))flash('hurt',120);publish();
  rush(.45);
  if(st.life>0){View.crack(1);Sound.play('crack',1,.03);Sound.play('hurt');Sound.play('kick');Sound.play('buzz',1,.05);buzz([0,40,80,130,190,270]);Sound.muffle(550,1.8);return}
  st.kod[from]=(st.kod[from]||0)+1;st.dead=net.time()+OUT;st.cut=0;st.t0=0;steady(false);sky.reload=sky.life=null;Sound.play('down');Sound.play('pulse',1,.35);buzz([0,40,80,120,160,550,600,750,1300,1350,1500,2350,2550,3450,3650]);Sound.muffle(420);
  say(`${nameOf(from)==='Them'?'They':nameOf(from)} knocked you out. Shake to get up faster.`,4000);
}
function revive(){
  View.crack(0);adr=.35;st.dead=0;st.cut=0;st.life=100;bullets=BULLETS;setRhythm(80);st.prot=W.rules.prot?net.time()+SAFE:0;steady(true);winking();$('big').hidden=true;Sound.play('revive');Sound.muffle(420,1.6);say(st.prot?'You’re up. Safe for 2 seconds.':'You’re up.');publish();hud();
}
let beatAt=0, clothAt=0, paceAt=0;
function pulse(){                             // ten times a second
  if(!st)return;const t=now();
  if(st.dead){const left=st.dead-(st.cut||0)-net.time();if(phase!=='play')return;if(left<=0)revive();else{$('big').hidden=false;$('big').textContent=Math.ceil(left/1000)}}
  // Your heart: from about 60 beats a minute to 150. You hear it once you're in trouble, and feel it when you're nearly out.
  if(!st.dead&&phase==='play'&&t-beatAt>60000/(60+90*adr)){beatAt=t;const low=st.life<=25;if(adr>.3)fx.beat=Math.min(1,adr*1.1);if(W.rules.heart&&(low||adr>.5)){Sound.play('heart',low?1:.55*adr);if(low)buzz([0,190])}}
  if(t-paceAt>700){paceAt=t;Sound.pace(adr)}
  if(phase==='count'){const n=Math.ceil((W.at-net.time())/1000);if(n>0&&n<4&&$('big').textContent!==String(n)){$('big').hidden=false;$('big').textContent=n;Sound.play('tick')}}
  if(mode==='practice'&&!sky.life&&pose&&t>lifeSeen){lifeSeen=t+22000;const d=place(12,LIFE_AWAY);if(d){d.born=t;sky.life=d}}
  if(sky.life&&t-sky.life.born>LIFE_STAYS)sky.life=null;
  const on=mode==='practice'||phase==='play';
  Sound.mood(!on?'off':st.dead?'down':phase==='play'&&W.rules.heart&&(st.life<=25||adr>.72)?'hard':'calm');
  if(on&&t-clothAt>650&&Math.hypot(...turnRate())>2.6){clothAt=t;Sound.play('cloth')}
  if(phase==='play'&&!st.dead){const R=rivals();seen.looks++;seen.circle+=tracker.tracks.some(k=>k.ok);seen.closing+=tracker.tracks.some(k=>tracker.closing(k,t,R)>0);seen.lights+=tracker.tracks.length>0}
  // Their light blinks but never gets a circle: this pair of phones can't manage the fast rhythm, so both slow down.
  if(phase==='play'&&!st.dead&&!st.nf&&!noFast&&tracker.locks.length<=lockN&&t-roundAt>12000&&others().some(o=>o.st.per===FAST)&&tracker.tracks.some(k=>k.dips.length>=4)){noFast=st.nf=1;slower();publish()}
  if(phase==='play'&&!st.dead&&!testing&&bullets>0&&t-seenAt>8000&&t-hintAt>14000){hintAt=t;say(tracker.tracks.length?'Hold still on their light until the circle appears.':'Turn until you see their flash.',3000)}
}
setInterval(pulse,100);

// ---- the match
const blank=(rd,t0)=>({rd,slow:slowFlash,name:myName(),near:{},life:startLife,dead:0,prot:0,t0,dmg:{},kod:{},again:0,s:{shot:0,hit:0,dry:0,rel:0,pick:0,shake:0,got:0}});
function newRound(rd){
  st=blank(rd,0);st.nf=quick()?0:1;setRhythm(150);roundAt=now();lockN=tracker.locks.length;late=[];View.crack(0);adr=0;bullets=BULLETS;taken={};feed={};sky.reload=sky.life=null;last=-1e4;lifeSeen=W.pick?.n||0;seenAt=hintAt=W.at-net.off;Sound.muffle(16000);$('over').hidden=true;$('sheet').hidden=true;
  steady(true);winking();publish();testing=W.rules.range?accuracyTest():null;
}
let roundAt=0,lockN=0;
let sendT;function publish(){                // at most every 40 ms
  if(!net||mode==='practice')return;
  sendT??=setTimeout(()=>{sendT=null;if(!net||!st)return;if(net.host){members[net.id]={slot:0,st};hub()}else net.tell(st)},40);
}
function onWorld(w){
  if(!mode)return;
  const before=phase;W=w;slot=w.ps[net.id]?.slot??slot;phase=w.ph;
  if((phase==='count'||phase==='play')&&st.rd!==w.rd)newRound(w.rd);
  if((phase==='count'||phase==='play')&&!st.dead&&st.t0&&others().some(o=>o.st.nf))slower();
  if(phase==='play'){
    if(before!=='play'){$('big').hidden=true;$('big').textContent='';Sound.play('tick',1.4);if(!testing)say(st.s.shot?'':'Find their flash. A circle means you can fire.',3500)}
    for(const o of others()){
      const n=o.st.dmg?.[net.id]|0,p=taken[o.id]|0;taken[o.id]=n;
      for(let i=p;i<n;i++)if(!st.dead&&net.time()>st.prot&&!w.rules.range)hurt(o.id);
      const shots=o.st.s?.shot|0,k0=feed['s'+o.id];if(k0!=null&&shots>k0){const k=tracker.tracks.find(k=>k.who===o.id);Sound.play('far',1,0,k?clamp((k.x/cv.width-.5)*1.6,-.8,.8):0)}feed['s'+o.id]=shots;   // you hear them fire
      const by=o.st.near?.[net.id]|0,b0=feed['n'+o.id]??by;if(by>b0&&!st.dead){const d=(Math.random()<.5?-1:1)*(.5+Math.random()*.4);Sound.play('whiz',1,.03,d);kick('near');rush(.14);buzz([0])}feed['n'+o.id]=by;
      const mine=o.st.kod?.[net.id]|0;if(mine>(feed[o.id]|0)){Sound.play('knockout');Sound.play('kick',1,.06);Sound.play('kick',.8,.3);buzz([60,100,140,300,340]);fx.punch=.8;$('mark').classList.add('ko');setTimeout(()=>$('mark').classList.remove('ko'),500);say(`${nameOf(o.id)==='Them'?'They’re':nameOf(o.id)+' is'} out`)}feed[o.id]=mine;
    }
    const k=w.pick;
    if(k&&k.n>lifeSeen&&!k.who&&!st.dead&&pose){lifeSeen=k.n;const d=place(12,LIFE_AWAY);d.born=now();sky.life=d;say('Life! First to shoot it gets it.')}
    if(k?.who&&feed.pick!==k.n){feed.pick=k.n;sky.life=null;if(k.who===net.id){st.s.pick++;if(!st.dead)gain()}else say(`${nameOf(k.who)==='Them'?'They':nameOf(k.who)} got the life`)}
  }
  if(phase==='lobby'){if(before!=='lobby'){st=blank(w.rd,0);steady(false);$('over').hidden=true;$('big').hidden=true;bullets=BULLETS;sky.reload=sky.life=null;publish()}lobby()}else $('sheet').hidden=true;
  if(phase==='end'&&before!=='end')finish();
  hud();
}
function lobby(){
  const n=Object.keys(W.ps).length,crew=()=>`${n} players in: `+Object.entries(W.ps).sort((a,b)=>a[1].slot-b[1].slot).map(([id,p])=>id===net.id?'you':p.st.name||NAMES[p.slot]).join(', ');$('sheet').hidden=false;$('showcode').textContent=net.code;
  $('sheettext').textContent=(W.note?W.note+' ':'')+(net.host?(n<2?'Friends open the link or type this code':`${crew()}${n<MAX?'. Room for '+(MAX-n)+' more':''}`):`${crew()}. Waiting for the host to start.`);
  $('go').hidden=!net.host||n<2;$('invite').hidden=!net.host||n>=MAX;
}
function finish(){
  Sound.muffle(16000);  st.t0=0;steady(false);sky.reload=sky.life=null;$('big').hidden=true;$('over').hidden=false;$('game').classList.remove('dead');say('',0);
  $('res').textContent=W.win===net.id?'You win':`${nameOf(W.win)==='Them'?'They win':nameOf(W.win)+' wins'}`;Sound.play(W.win===net.id?'pickup':'down');
  const T=W.rules.titles?titles():{};
  $('list').replaceChildren(...Object.entries(W.ps).sort((a,b)=>(W.ko[b[0]]||0)-(W.ko[a[0]]||0)).map(([id,p])=>{
    const d=document.createElement('div'),b=document.createElement('b'),k=document.createElement('b'),s=document.createElement('small'),x=p.st.s||{},n=W.ko[id]||0;
    b.textContent=(id===net.id?'You':nameOf(id))+(T[id]?`, ${T[id]}`:'');k.textContent=n;s.textContent=`${n} ${n===1?'knockout':'knockouts'}, ${+x.hit||0} of ${+x.shot||0} shots landed`;d.append(b,k,s);return d}));
  $('again').textContent='Play again';$('again').disabled=false;$('again').hidden=false;$('copy').textContent='Copy shot log';
}
// Each title goes to whoever did it most. Worked out the same way on every phone.
function titles(){
  const P=Object.entries(W.ps).sort((a,b)=>a[1].slot-b[1].slot).map(([id,p])=>({id,...p.st.s})),out={};
  const list=[['the Human Cocktail Shaker',p=>p.shake>9?p.shake/8:0],['Thief of Life',p=>p.pick>1?p.pick*2:0],['Dry Trigger Finger',p=>p.dry>3?p.dry/2:0],['Enemy of Lamps',p=>p.shot>9&&p.hit/p.shot<.3?3:0],['Sniper, Allegedly',p=>p.shot>5&&p.hit/p.shot>.7?3:0],['Ceiling Inspector',p=>p.rel>2?p.rel*.7:0],['Walking Bullseye',p=>p.got>7?p.got/4:0]];
  const all=[];for(const [name,f] of list)for(const p of P){const v=f(p)||0;if(v)all.push([v,name,p.id])}
  all.sort((a,b)=>b[0]-a[0]);const used=new Set();for(const [,n,id] of all)if(!out[id]&&!used.has(n)){out[id]=n;used.add(n)}
  const spare=['Mostly Harmless','Innocent Bystander','Just Here for the Flash','Pacifist'];for(const p of P)out[p.id]??=spare.shift();return out;
}

// ---- host only: the referee
let members={}, hs=null;
function hub(){
  if(!net?.host||!hs)return;
  const t=net.time(),ids=Object.keys(members),inRound=ids.filter(id=>members[id].st.rd===hs.rd);
  if(hs.ph==='count'&&t>=hs.at)hs.ph='play';
  if(hs.ph==='play'){
    for(const v of inRound)for(const [a,n] of Object.entries(members[v].st.kod||{})){const key=v+a,d=(n|0)-(hs.kod[key]|0);if(d>0){hs.kod[key]=n|0;hs.ko[a]=(hs.ko[a]||0)+d}}
    const p=hs.pick;
    if(!hs.rules.range){
      if(!p||p.who||t>p.end){if(!hs.next)hs.next=t+LIFE_EVERY[0]+Math.random()*(LIFE_EVERY[1]-LIFE_EVERY[0]);if(t>hs.next){hs.next=0;hs.pick={n:(p?.n||0)+1,end:t+LIFE_STAYS+1500};hs.claim=0}}
      else{   // everyone's reaction time counts, not how fast their connection is
        const c=inRound.map(id=>[id,members[id].st.claim]).filter(([,c])=>c&&c.n===p.n).sort((a,b)=>a[1].ms-b[1].ms);
        if(c.length){hs.claim||=t;if(t-hs.claim>400||c.length===inRound.length)p.who=c[0][0]}
      }
    }
    const win=Object.keys(hs.ko).filter(id=>members[id]).sort((a,b)=>hs.ko[b]-hs.ko[a])[0];
    if(win&&hs.ko[win]>=KOS){hs.ph='end';hs.win=win}
  }
  if(hs.ph!=='lobby'&&ids.length<2){hs.ph='lobby';hs.note='Everyone else left.'}
  if(hs.ph==='end'&&ids.every(id=>members[id].st.again===hs.rd))begin();
  const w={k:'w',ph:hs.ph,rd:hs.rd,at:hs.at,win:hs.win,rules:hs.rules,pick:hs.pick,ko:hs.ko,note:hs.note,ps:Object.fromEntries(ids.map(id=>[id,{slot:members[id].slot,st:members[id].st}]))};
  net.share(w);onWorld(JSON.parse(JSON.stringify(w)));
}
function begin(){Object.assign(hs,{ph:'count',rd:hs.rd+1,at:net.time()+3600,win:null,pick:null,next:0,kod:{},ko:{},note:''})}
// Only plain numbers are taken from other phones.
function clean(s){const num=v=>Number.isFinite(+v)?+v:0,map=o=>Object.fromEntries(Object.entries(o&&typeof o==='object'?o:{}).slice(0,6).map(([k,v])=>[String(k).slice(0,12),num(v)]));
  return{name:tidy(s.name),near:map(s.near),rd:num(s.rd),slow:num(s.slow),nf:num(s.nf),per:num(s.per),life:clamp(num(s.life),0,100),dead:num(s.dead),prot:num(s.prot),t0:num(s.t0),again:num(s.again),dmg:map(s.dmg),kod:map(s.kod),s:Object.fromEntries(Object.entries(s.s||{}).slice(0,10).map(([k,v])=>[String(k).slice(0,8),num(v)])),claim:s.claim?{n:num(s.claim.n),ms:num(s.claim.ms)}:null}}

// ---- accuracy test: tells you what to do for each shot, so the log can be scored
function accuracyTest(){
  const plan=[2,5,10].map(m=>{const a=[...Array(40)].map((_,i)=>i<20);for(let i=39;i>0;i--){const j=Math.random()*(i+1)|0;[a[i],a[j]]=[a[j],a[i]]}return{m,a}});
  let d=0,i=0,hold=true,paused=0;const out=[];
  const ask=()=>{if(d>2){const sum=plan.map(({m})=>{const s=out.filter(o=>o.m===m),a=s.filter(o=>o.aim),b=s.filter(o=>!o.aim);return`${m} m: ${a.filter(o=>o.hit).length}/${a.length} hits, ${b.filter(o=>o.hit).length}/${b.length} false`});say(sum.join('\n')+'\nTap × when you have copied the log.',0);$('say').style.whiteSpace='pre-line';$('over').hidden=false;$('res').textContent='Test done';$('list').textContent=sum.join(' · ');$('again').hidden=true;$('copy').textContent='Copy shot log';return}
    say(hold?`Stand ${plan[d].m} metres apart, then tap`:`${plan[d].m} m, shot ${i+1} of 40: ${plan[d].a[i]?'HIT them':'MISS, aim beside them'}`,0)};
  setTimeout(ask,50);
  return{out,ready(){if(d>2)return false;if(hold){hold=false;last=now();paused=now();ask();return false}return now()-paused>400},
    shot(e){const aim=plan[d].a[i];e.metres=plan[d].m;e.asked=aim?'hit':'miss';out.push({m:plan[d].m,aim,hit:e.result==='hit'});if(++i>=40){i=0;d++;hold=true}setTimeout(ask,350)}};
}

// ---- starting and leaving
const tell=s=>{$('msg').textContent=s;$('msg').hidden=!s};
const OPT=['arrow','prot','heart','titles','range'];
try{for(const o of OPT){const v=localStorage.getItem('wd-'+o);if(v!=null&&o!=='range')$('o-'+o).checked=v==='1'}}catch{}
for(const o of OPT)$('o-'+o).onchange=e=>{try{localStorage.setItem('wd-'+o,e.target.checked?'1':'0')}catch{}};
function loop(id){
  if(id!==run)return;
  const t=now();try{look(t)}catch(e){console.error(e)}
  const next=(t,m)=>{const c=m?.captureTime,n=now();shotAt=c>0&&n-c>0&&n-c<300?c:n-PICTURE_LATE;loop(id)};video.requestVideoFrameCallback?video.requestVideoFrameCallback(next):requestAnimationFrame(next);
}
async function start(m){
  const typed=$('code').value.trim().toUpperCase();
  if(m==='join'&&typed.length!==4)return tell('Type the 4-letter code from the other phone.'),$('code').focus();
  const btn=['host','join','prac'];btn.forEach(i=>$(i).disabled=true);tell('Starting the camera…');
  let bad='',noMotion=false;
  try{Sound.start()}catch{}
  try{const a=window.DeviceOrientationEvent?.requestPermission?.(),b=window.DeviceMotionEvent?.requestPermission?.();noMotion=(await a)==='denied'||(await b)==='denied'}catch{noMotion=true}
  try{await openCam()}catch(e){bad=e.name==='NotFoundError'?'No camera found on this device.':'The camera is blocked. Open this page in Safari and allow the camera. If you said no before: iPhone Settings, Apps, Safari, Camera.'}
  if(!bad&&m!=='practice'){
    if(!hasTorch())bad="This browser won't let the page use the flash. Use Safari on iOS 17.4 or later. Practice still works.";
    else{
      tell('Connecting…');net=new Net();members={};hs=null;st=blank(-1,0);W=null;phase='';mode='wait';
      const on={state:(id,s,slot)=>{members[id]={slot,st:clean(s)};hub()},gone:id=>{delete members[id];hub()},tick:hub,world:w=>{if(mode)onWorld(w)},end:leave};
      try{
        if(m==='join')net.mine=st;
        await net.open(m==='host',typed,on);
        if(m==='host'){members[net.id]={slot:0,st};hs={ph:'lobby',rd:0,at:0,win:null,rules:Object.fromEntries(OPT.map(o=>[o,$('o-'+o).checked])),pick:null,kod:{},ko:{},note:''}}
      }catch(e){net?.close();net=null;mode=null;bad=e.message==='nocode'?`No duel found with code ${typed}. Check it on the other phone.`:e.message==='full'?'That duel already has 4 players.':"Couldn't connect the phones. Put them on the same Wi-Fi and try again."}
    }
  }
  btn.forEach(i=>$(i).disabled=false);
  if(bad){closeCam();return tell(bad)}
  tell('');mode=m==='practice'?m:'duel';log=[];fps=[];frames=fpsAt=lastPic=0;gaps={wink:0,other:0};seen={looks:0,circle:0,closing:0,lights:0};tracker=new Tracker();try{const g=parseFloat(localStorage.late1);tracker.guess=g>0&&g<400?g:null}catch{}mem={};lamps=[];$('say').style.whiteSpace='';
  $('home').hidden=true;Menu.stop();$('game').hidden=false;$('over').hidden=true;$('sheet').hidden=true;$('big').hidden=true;keepAwake();if(!View.on)View.start($('lens'));$('lens').hidden=!View.on;Object.assign(fx,{x:0,y:0,a:0,z:0,vx:0,vy:0,va:0,vz:0,dead:0,fall:0,haze:0});loop(++run);paint(run);
  if(mode==='practice'){st=blank(0,0);st.life=50;phase='';W=null;bullets=BULLETS;sky.reload=sky.life=null;lifeSeen=now()+9000;$('score').replaceChildren();hud();say(noMotion?'Motion is off, so reloading takes 3 seconds.':'Aim at any lamp and tap.',3500)}
  else{measure();if(net.host)hub();else if(W)onWorld(W);if(noMotion)say('Motion is off: reloading takes 3 seconds and shaking won’t work.',4000)}
}
function leave(why=''){
  try{const l=Object.values(tracker.lag);if(l.length&&tracker.locks.length>2)localStorage.late1=Math.round(middle(l))}catch{}      // how late flashes reach this phone: makes the next first circle faster
  run++;Sound.muffle(16000);Sound.mood('off');mode=null;phase='';clearTimeout(sendT);sendT=null;net?.close();net=null;W=st=null;hs=null;members={};testing=null;closeCam();lock?.release?.().catch(()=>{});
  $('game').className='';$('game').hidden=true;$('home').hidden=false;Menu.start($('scene'));$('tags').replaceChildren();say('',0);tell(typeof why==='string'?why:'');
}
for(const b of document.querySelectorAll('.tabs button'))b.onclick=()=>{for(const c of document.querySelectorAll('.tabs button')){const on=c===b;c.setAttribute('aria-selected',on);$(c.getAttribute('aria-controls')).hidden=!on}};
Menu.start($('scene'));
$('host').onclick=()=>start('host');$('prac').onclick=()=>start('practice');
$('joinform').onsubmit=e=>{e.preventDefault();$('code').blur();start('join')};
$('go').onclick=()=>{if(hs&&Object.keys(members).length>1){begin();hub()}};
$('again').onclick=()=>{st.again=W.rd;$('again').disabled=true;$('again').textContent='Waiting for the others…';publish()};
$('leave').onclick=()=>leave();
$('invite').onclick=async()=>{const url=location.href.split('#')[0]+'#'+net.code;try{if(navigator.share)await navigator.share({title:'Wink Duel',text:'Duel me. Open in Safari:',url});else{await navigator.clipboard.writeText(url);$('invite').lastElementChild.textContent='Link copied'}}catch{}};
$('copy').onclick=async()=>{const s=track?.getSettings?.()||{};try{await navigator.clipboard.writeText(JSON.stringify({v:4,camera:[video.videoWidth,video.videoHeight,s.frameRate],analysed:cv.width,lens:View.on,sound:Sound.state,fps,torchMs,slow:slowFlash,winks,gaps,seen,clock:net?.pings?.map(p=>[Math.round(p.rtt),Math.round(p.off)]),lag:tracker.lag,confirmed:tracker.locks,shots:log,rhythm:[st?.per,st?.nf,others?.().map(o=>[o.st.per,o.st.nf])],browser:navigator.userAgent}));$('copy').textContent='Copied'}catch{$('copy').textContent="Couldn't copy"}};
$('game').addEventListener('pointerdown',e=>{if(!e.target.closest('button,#sheet,#over')){$('tick').disabled=!tap();if(!$('tick').disabled)st?.dead?buzz([0]):buzz([25,65])}});
window.__log=()=>({feel:{adr:+adr.toFixed(2),cracks:View.cracks,near:others().reduce((n,o)=>n+(o.st.near?.[net?.id]|0),0)},offs,winks,fps,torchMs,confirmed:tracker.locks,shots:log,tracker,rivals:W?rivals():[]});      // the same data as Copy shot log, for the tests
document.addEventListener('gesturestart',e=>e.preventDefault());
const invited=()=>{const c=location.hash.slice(1).toUpperCase();if(/^[A-Z]{4}$/.test(c)){$('code').value=c;tell(`You're invited to duel ${c}. Tap Join a duel.`)}};
addEventListener('hashchange',invited);invited();
}
