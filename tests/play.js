// Plays the real game page on 2 to 4 simulated phones. Each phone's camera shows the OTHER phones' actual flash state,
// with delays, hand shake and lamps. The test "player" only taps, tilts and shakes.
// Needs: npm i playwright peer   Run: node tests/play.js <part> [folder for screenshots]
const path=require('path'),fs=require('fs'),{spawn}=require('child_process');
const {chromium}=require('playwright'),ROOT=path.join(__dirname,'..'),PART=process.argv[2]||'match',OUT=process.argv[3];
const PORT=9200+Math.floor(Math.random()*700);
const phone=cfg=>{
  const rnd=(a,b)=>a+Math.random()*(b-a),W=720,H=1280;
  const S=window.SIM={torch:{},mine:false,toggles:[],pos:cfg.pos||{},lamps:cfg.lamps||[],shake:cfg.shake??4,cross:false,bg:cfg.bg||'#3a4038',wrong:0,right:0,was:{},up:0,turn:0,t:0,flicker:0,seen:0,since:0};
  addEventListener('load',()=>{const d=CanvasRenderingContext2D.prototype.drawImage;CanvasRenderingContext2D.prototype.drawImage=function(...a){if(a[0] instanceof HTMLVideoElement){S.since||=performance.now();S.seen++}return d.apply(this,a)}});
  {const A=window.AudioContext;window.AudioContext=function(){return new A({sampleRate:48000})}}      // what iPhones use
  window.__in=m=>setTimeout(()=>S.torch[m.id]=m.on,rnd(...cfg.cam||[40,60]));
  {const s=RTCDataChannel.prototype.send;const due=new WeakMap();RTCDataChannel.prototype.send=function(d){const t=Math.max((due.get(this)||0)+.1,performance.now()+rnd(...cfg.net));due.set(this,t);setTimeout(()=>{try{s.call(this,d)}catch{}},t-performance.now())}}
  const c=document.createElement('canvas');c.width=W;c.height=H;const x=c.getContext('2d');let ph=rnd(0,6);
  const spot=(px,py,r)=>{const g=x.createRadialGradient(px,py,0,px,py,r*2.2);g.addColorStop(0,'#fff');g.addColorStop(.45,'#fff');g.addColorStop(1,'rgba(255,255,255,0)');x.fillStyle=g;x.fillRect(px-3*r,py-3*r,6*r,6*r)};
  const at=id=>{const p=S.pos[id];if(!p)return null;if(!S.cross)return p;const i=Object.keys(S.pos).indexOf(id),m=S.mix=Math.min(1,(S.mix||0)+.01);return{x:p.x*(1-m)+m*Math.sin(S.t*.9+i*Math.PI)*210,y:p.y*(1-m)+m*i*14}};   // players start walking, they don't jump
  // True perspective. The lens differs a little from what the game assumes, and the picture is 70 ms behind the motion sensors.
  const F=.74*H,see=p=>{const a=S.v.turn*Math.PI/180,u=S.v.up*Math.PI/180,X=p.x/F,Y=p.y/F,x1=X*Math.cos(a)-Math.sin(a),z1=X*Math.sin(a)+Math.cos(a),y2=Y*Math.cos(u)+z1*Math.sin(u),z2=z1*Math.cos(u)-Y*Math.sin(u);return z2>.1?{x:F*x1/z2,y:F*y2/z2}:{x:9e3,y:9e3}},views=[];
  setInterval(()=>{S.t+=.033;views.push({up:S.up,turn:S.turn});if(views.length>3)views.shift();S.v=views[0];ph+=.15;x.fillStyle=S.bg;x.fillRect(0,0,W,H);x.fillStyle='#565b4c55';for(let i=0;i<7;i++)x.fillRect(i*110,640+i*17,60,300);
    const jx=Math.sin(ph)*S.shake+rnd(-1,1)*S.shake/3,jy=Math.cos(ph*.7)*S.shake;const pts={};for(const id in S.pos){const q=see(at(id));pts[id]={x:q.x+jx,y:q.y+jy}}
    for(const l of S.lamps)if(!l.f||(S.t*1000/l.f)%1>200/l.f){const q=see(l);spot(360+q.x+jx,640+q.y+jy,l.r||14)}
    for(const id in S.pos)if(S.torch[id])spot(360+pts[id].x,640+pts[id].y,cfg.spot||8);
    // Every circle on screen is compared with where that player really is, allowing 0.2 s for the picture to reach the screen.
    for(const id in S.pos){(S.was[id]??=[]).push([pts[id].x,pts[id].y]);if(S.was[id].length>20)S.was[id].shift()}
    if(window.PLAYERS&&!document.getElementById('game').hidden){const k=Math.max(innerWidth/W,innerHeight/H);
      for(const e of document.querySelectorAll('svg.r')){if(e.style.display==='none'||!/^p\d$/.test(e.dataset.key))continue;const id=PLAYERS[+e.dataset.key[1]],b=e.children[0].getBoundingClientRect();
        const X=(b.x+b.width/2-innerWidth/2)/k,Y=(b.y+b.height/2-innerHeight/2)/k,h=(S.was[id]||[]).slice(-7).map(q=>{const p=View.bend(q[0]*k,q[1]*k);return[p.x/k,p.y/k]});h.some(q=>Math.hypot(X-q[0],Y-q[1])<Math.max(70,(cfg.spot||0)*1.2))?S.right++:(S.wrong++,(S.bad??=[]).push({t:Math.round(performance.now()),id,ring:[X|0,Y|0],real:h.at(-1)?.map(v=>v|0),before:h[0]?.map(v=>v|0),up:+S.up.toFixed(1),turn:+S.turn.toFixed(1),cross:S.cross}))}}
    if(!cfg.noMotion)dispatchEvent(new DeviceOrientationEvent('deviceorientation',{alpha:(360-S.turn)%360,beta:90+S.up,gamma:0}))},33);
  const make=()=>{const s=c.captureStream(30),tr=s.getVideoTracks()[0];
    tr.getCapabilities=()=>cfg.torch===false?{}:{torch:true};tr.getSettings=()=>({frameRate:30,torch:S.mine});
    tr.applyConstraints=async k=>{const on=k.torch??k.advanced?.[0]?.torch;await new Promise(r=>setTimeout(r,rnd(...cfg.lag)));if(S.mine!==on)S.toggles.push([performance.now(),on]);S.mine=on;window.__relay({id:cfg.name,on})};return s};
  Object.defineProperty(navigator,'mediaDevices',{value:{getUserMedia:async()=>{if(cfg.deny)throw new DOMException('no','NotAllowedError');return make()}}});
  S.jolt=()=>dispatchEvent(new DeviceMotionEvent('devicemotion',{acceleration:{x:20,y:3,z:2}}));
};
(async()=>{
  const broker=spawn(process.execPath,[require.resolve('peer').replace(/dist.*/,'dist/bin/peerjs.js'),'--port',PORT,'--host','127.0.0.1'],{stdio:'ignore'});
  const b=await chromium.launch({args:['--disable-features=WebRtcHideLocalIpsWithMdns,LocalNetworkAccessChecks,LocalNetworkAccessChecksWebRTC']});
  const R=[],ok=(n,v,x='')=>{R.push(!!v);console.log(v?'PASS':'FAIL',n,x)};
  const patch=`;{const P=window.Peer;window.Peer=function(id){const c={host:'127.0.0.1',port:${PORT},path:'/',secure:false,config:{iceServers:[]}};return id?new P(id,c):new P(c)}}`;
  const N=['a','b','c','d'];
  async function phones(n,o={}){
    const ps=[],cs=[];
    for(let i=0;i<n;i++){
      const c=await b.newContext({viewport:{width:393,height:760},hasTouch:true,isMobile:true,reducedMotion:o.calm?'reduce':'no-preference'});cs.push(c);
      await c.route('**/*',r=>{const u=new URL(r.request().url());if(u.port==PORT)return r.continue();if(u.host!=='127.0.0.1:8099')return r.abort();
        let f=u.pathname.replace('/wink-duel/','');if(f.endsWith('/'))f+='index.html';if(f.endsWith('woff2'))return r.fulfill({contentType:'font/woff2',body:fs.readFileSync(path.join(ROOT,f))});let body=fs.readFileSync(path.join(ROOT,f),'utf8');if(f.endsWith('peerjs.min.js'))body+=patch;
        r.fulfill({contentType:f.endsWith('.js')?'text/javascript':'text/html',body})});
      const p=await c.newPage();p.on('pageerror',e=>{if(!R.err)ok('no page error',false,e.message);R.err=1});p.on('console',m=>m.type()==='error'&&!/Failed to load|ERR_/.test(m.text())&&ok('no console error',false,m.text()));
      const me=N[i],rest=N.slice(0,n).filter(x=>x!==me);
      const pos=Object.fromEntries(rest.map((id,j)=>[id,{x:(j-(rest.length-1)/2)*200+(rest.length===2?100:0),y:0}]));  // the first other player is in the middle
      await p.exposeFunction('__relay',m=>{for(const q of ps)if(q!==p&&!q.isClosed())q.evaluate(m=>window.__in?.(m),m).catch(()=>{})});
      await p.addInitScript(phone,{name:me,pos,net:[30,150],lag:[20,90],...o});await p.goto('http://127.0.0.1:8099/wink-duel/next/');ps.push(p);
      if(!o.fullLens)await p.addInitScript(()=>addEventListener('load',()=>{View.lighter(.15);Menu.small(.15)}));await p.evaluate(s=>{View.lighter(s);Menu.small(s)},o.fullLens?1:.15);   // no graphics chip here: draw the lens effect small
    }
    ps.close=async()=>{for(const p of ps)console.log('  camera pictures handled per second:',await p.evaluate(()=>(SIM.seen*1000/(performance.now()-SIM.since)).toFixed(0)).catch(()=>'closed'));await Promise.all(cs.map(c=>c.close()))};return ps;
  }
  const T=(p,s)=>p.textContent(s),set=(p,o)=>p.evaluate(o=>Object.assign(SIM,o),o),life=async p=>+await T(p,'#life b'),ammo=p=>p.locator('#ammo i:not(.x)').count();
  const tapS=p=>p.dispatchEvent('#game','pointerdown'),until=(p,f,a,ms=12000)=>p.waitForFunction(f,a,{timeout:ms}).then(()=>true,()=>false);
  const kos=(p,i)=>p.evaluate(i=>document.querySelectorAll('#score span')[i]?.querySelectorAll('.k').length,i);
  async function join(ps){
    await ps[0].click('#host');await ps[0].waitForSelector('#sheet:not([hidden])');const code=await T(ps[0],'#showcode');
    for(const p of ps.slice(1)){await p.fill('#code',code.toLowerCase());await p.click('#join');await p.waitForSelector('#sheet:not([hidden])')}return code;
  }
  async function play(ps){const code=await join(ps);await until(ps[0],n=>document.querySelectorAll('#score span').length===n,ps.length);if(OUT&&PART==='match')await ps[0].screenshot({path:OUT+'/n-lobby.png'});
    if(ps.lobby)await ps[0].waitForTimeout(ps.lobby);await ps[0].click('#go');for(const p of ps){await p.evaluate(n=>window.PLAYERS=['a','b','c','d'].slice(0,n),ps.length);await until(p,()=>document.getElementById('big').hidden&&document.getElementById('sheet').hidden)}return code}
  const locked=(p,ms)=>until(p,()=>[...document.querySelectorAll('svg.r.on:not(.shield)')].some(e=>e.style.display!=='none'&&/^p/.test(e.dataset.key)),null,ms);
  // Follow the arrow the way a person would, until the circle is in the middle, then tap.
  async function chase(p,key){for(let i=0;i<120;i++){const s=await p.evaluate(k=>{const e=[...document.querySelectorAll('svg.r')].find(e=>e.dataset.key===k&&e.style.display!=='none');if(e){const b=e.children[0].getBoundingClientRect(),x=b.x+b.width/2-innerWidth/2,y=b.y+b.height/2-innerHeight/2;if(Math.hypot(x,y)<18)return 'on';SIM.turn+=Math.sign(x)*Math.min(5,Math.abs(x)*.05);SIM.up-=Math.sign(y)*Math.min(5,Math.abs(y)*.05);return}
      const a=document.getElementById('arrow');if(!a.hidden){const r=parseFloat(a.style.transform.slice(7));SIM.turn+=Math.cos(r)*5;SIM.up-=Math.sin(r)*5}},key);if(s==='on')return true;await p.waitForTimeout(45)}return false}
  const level=p=>set(p,{up:0,turn:0});
  const reload=async p=>{const f=await chase(p,'reload');await p.waitForTimeout(80);if(f)await tapS(p);await p.waitForTimeout(150);await level(p);return f&&await ammo(p)===20};
  const wrong=async ps=>{let w=0,r=0;for(const p of ps){const s=await p.evaluate(()=>[SIM.wrong,SIM.right,SIM.bad||[]]);if(process.env.WHY)for(const e of s[2])console.log('  wrong',JSON.stringify(e));w+=s[0];r+=s[1]}return[w,r]};
  const flashes=async p=>{const t=await p.evaluate(()=>SIM.toggles.filter(t=>!t[1]).map(t=>t[0]));let m=0;for(const a of t){const g=t.filter(u=>u>=a&&u<a+1000);if(g.length>2)console.log('  busy second, gaps',g.map(u=>u-a|0)+'');m=Math.max(m,g.length)}return m};

  const parts={
    async match(){                                                // a whole 2-player match: life, bullets, reload, knockout, revive, win, rematch
      const ps=await phones(2),[p,q]=ps;if(OUT)await p.screenshot({path:OUT+'/n-home.png'});await play(ps);
      ok('a circle appears on the opponent',await locked(p,6000));ok('no fire button',await p.locator('#fire').count()===0);{const s=await p.evaluate(()=>[Sound.state,Sound.count]);ok('sound runs at the iPhone rate',/^running 48000/.test(s[0])&&s[1]>0,s.join(', '))}
      if(OUT)await p.screenshot({path:OUT+'/n-play.png'});
      {const c=()=>p.evaluate(()=>document.getElementById('tick').checked),a=await c();await p.touchscreen.tap(200,420);await p.waitForTimeout(60);ok('a real tap fires and flips the vibration switch',await c()!==a&&await ammo(p)===19);}
      await until(q,()=>document.querySelector('#life b').textContent==='75');ok('a hit takes 25 life',await life(q)===75&&await ammo(p)===19);
      if(OUT)await q.screenshot({path:OUT+'/n-hurt.png'});
      for(let i=0;i<3;i++){await p.waitForTimeout(480);await locked(p);await tapS(p)}
      ok('4 hits knock out',await until(q,()=>document.getElementById('game').classList.contains('dead')));await p.waitForTimeout(500);
      if(OUT)await q.screenshot({path:OUT+'/n-down.png'});
      ok('screen is solid red while out',await q.evaluate(()=>getComputedStyle(document.getElementById('red')).opacity)==='1');ok('flash is off while out',!(await q.evaluate(()=>SIM.mine)));ok('knockout is counted on both phones',await kos(p,0)===1&&await kos(q,1)===1);
      const b0=await ammo(q);await tapS(q);ok("can't fire while out",await ammo(q)===b0);
      const t=Date.now();await until(q,()=>!document.getElementById('game').classList.contains('dead'));const s=(Date.now()-t)/1000;ok('gets up after 8 seconds without shaking',s>6.3&&s<8.3,s.toFixed(1)+' s after the check');
      ok('back with full life and bullets',await life(q)===100&&await ammo(q)===20);
      await set(p,{turn:60});await p.waitForTimeout(300);{const n=await ammo(p),left=await p.evaluate(async()=>{for(let i=0;i<10;i++){document.getElementById('game').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));await new Promise(r=>setTimeout(r,70))}return document.querySelectorAll('#ammo i:not(.x)').length});ok('every tap fires, even 14 a second',n-left===10,`${n} to ${left}`)}
      for(let i=0;i<20&&await ammo(p)>0;i++)await tapS(p);await set(p,{turn:0});
      await p.waitForTimeout(500);const e0=await life(q);await tapS(p);await p.waitForTimeout(300);ok('empty gun does nothing',await life(q)===e0);
      if(OUT){await set(p,{up:32});await p.waitForTimeout(150);await p.screenshot({path:OUT+'/n-reload.png'});await level(p)}
      ok('reload by finding the circle above',await reload(p));
      for(let n=0;n<40&&await p.isHidden('#over');n++){if(await ammo(p)===0)await reload(p);if(await locked(p,9000))await tapS(p);await q.evaluate(()=>SIM.jolt());await p.waitForTimeout(480)}
      await until(q,()=>!document.getElementById('over').hidden);
      ok('first to 3 knockouts wins, both phones agree',await T(p,'#res')==='You win'&&await T(q,'#res')==='They win');ok('same titles on both phones',(await T(p,'#list')).replace(/You|Them/g,'')===(await T(q,'#list')).replace(/You|Them/g,''),(await T(p,'#list')).slice(0,60));
      if(OUT)await p.screenshot({path:OUT+'/n-end.png'});await p.waitForTimeout(400);ok('flashes off after the match',!(await p.evaluate(()=>SIM.mine))&&!(await q.evaluate(()=>SIM.mine)));
      ok('never more than 3 flashes a second',Math.max(await flashes(p),await flashes(q))<=3,'most in any second: '+Math.max(await flashes(p),await flashes(q)));
      await p.click('#again');await q.click('#again');ok('rematch starts clean',await until(p,()=>document.getElementById('over').hidden&&document.querySelectorAll('#score .k').length===0&&document.querySelector('#life b').textContent==='100'));
      const [w,r]=await wrong(ps);ok('circles only on the opponent',w===0&&r>100,`${w} wrong of ${w+r}`);await ps.close()},
    async revive(){                                               // shaking, protection, leaving
      const ps=await phones(2),[p,q]=ps;await play(ps);await locked(p);
      for(let i=0;i<4;i++){if(i){await p.waitForTimeout(480);await locked(p,3000)}await tapS(p)}
      await until(q,()=>document.getElementById('game').classList.contains('dead'));const t=Date.now();
      const iv=setInterval(()=>q.evaluate(()=>SIM.jolt()).catch(()=>{}),160);await until(q,()=>!document.getElementById('game').classList.contains('dead'));clearInterval(iv);const s=(Date.now()-t)/1000;
      ok('hard shaking gets you up in 4 seconds, never sooner',s>3.4&&s<4.8,s.toFixed(1)+' s');
      ok('protected after reviving',(await T(q,'#say')).includes('Safe'));
      await locked(p,9000);await tapS(p);ok('can be hit again after protection',await until(q,()=>document.querySelector('#life b').textContent==='75',null,4000));
      for(let i=0;i<2;i++){await p.waitForTimeout(480);if(await ammo(p)===0)await reload(p);await locked(p);await tapS(p)}
      await q.waitForTimeout(500);const n=await q.evaluate(()=>Sound.count);await q.waitForTimeout(2700);ok('heartbeat when life is low',await life(q)===25&&await q.evaluate(()=>Sound.count)-n>=2&&await q.evaluate(()=>Sound.last)==='heart');
      await q.click('#leave');ok('notices the opponent leaving',await until(p,()=>!document.getElementById('sheet').hidden&&document.getElementById('sheettext').textContent.includes('left'),null,9000));await ps.close()},
    async three(){                                                // three phones in view: every hit must go to the right player
      const ps=await phones(3),[p,q,r]=ps;await play(ps);await locked(p,8000);await p.waitForTimeout(1500);
      ok('both opponents have circles at once',await until(p,()=>[...document.querySelectorAll('svg.r')].filter(e=>e.style.display!=='none'&&/^p/.test(e.dataset.key)).length===2,null,6000));if(OUT)await p.screenshot({path:OUT+'/n-three.png'});
      await tapS(p);await p.waitForTimeout(700);ok('hit goes to the player aimed at',await life(q)===75&&await life(r)===100);
      await set(p,{turn:200/18});await p.waitForTimeout(300);await locked(p);await tapS(p);await p.waitForTimeout(700);ok('turn, and the hit goes to the other',await life(q)===75&&await life(r)===75);
      await level(p);for(const x of ps)await set(x,{cross:true});let shots=0;for(let i=0;i<26;i++){if(await locked(p,900)){await tapS(p);shots++;if(await ammo(p)===0)await reload(p)}await p.waitForTimeout(300)}
      const [w,g]=await wrong(ps);ok('players crossing: no circle on the wrong player',w/(w+g)<.003&&g>200,`${w} wrong of ${w+g}, ${shots} shots`);await ps.close()},
    async four(){
      const ps=await phones(4);await play(ps);await ps[0].waitForTimeout(5500);const n=await ps[0].evaluate(()=>[...document.querySelectorAll('svg.r')].filter(e=>e.style.display!=='none').length);ok('four players: three circles at once',n===3,n);
      const [w,g]=await wrong(ps);ok('four players: circles correct',w===0&&g>50,`${w} wrong of ${w+g}`);
      const five=(await phones(1))[0];await five.fill('#code',await ps[0].evaluate(()=>document.getElementById('showcode').textContent));await five.click('#join');ok('a fifth player is turned away',await until(five,()=>msg.textContent.includes('already has 4')));await ps.close()},
    async lamps(){
      const ps=await phones(2,{lamps:[{x:0,y:-210},{x:-200,y:150,f:830},{x:230,y:60,f:600}]}),[p,q]=ps;await play(ps);await locked(p,8000);
      await set(p,{up:-210/18});for(let i=0;i<6;i++){await p.waitForTimeout(700);if(await ammo(p)===0)await reload(p);await set(p,{up:210/18,turn:0});await p.waitForTimeout(150);await tapS(p)}
      await p.waitForTimeout(500);ok('shooting lamps does nothing',await life(q)===100,'life '+await life(q));const [w,g]=await wrong(ps);ok('lamps never get a circle',w===0,`${w} wrong of ${w+g}`);await ps.close()},
    async trap(){
      const ps=await phones(2),[p,q]=ps;ps.lobby=2500;await play(ps);await locked(p,8000);
      await level(p);let red=0;for(let i=0;i<7;i++){       // they walked off while you looked away, and a new lamp shines where they stood
        await locked(p,8000);if(await ammo(p)<3)await reload(p);await locked(p,8000);const was=await life(q);await set(p,{turn:60});await p.waitForTimeout(i%2?1200:450);await p.evaluate(()=>{SIM.keep=SIM.pos;SIM.right0=SIM.right;SIM.pos={};SIM.lamps=[...SIM.lamps,{x:0,y:0,r:8}];SIM.turn=0});
        const ms=await p.evaluate(()=>new Promise(ok=>{let on=0,shot=0,t0=performance.now(),l=t0;const f=()=>{const n=performance.now(),v=[...document.querySelectorAll('svg.r.on')].some(e=>e.style.display!=='none'&&/^p/.test(e.dataset.key));if(v){on+=n-l;if(!shot){shot=1;document.getElementById('game').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}))}}l=n;n-t0>2500?ok(on|0):requestAnimationFrame(f)};f()}));red=Math.max(red,ms);
        if(await life(q)!==was)red=9999,console.log(await p.evaluate(()=>JSON.stringify(__log().shots.slice(-3))));await p.evaluate(()=>{SIM.lamps.pop();SIM.pos=SIM.keep})}
      ok('a lamp where they stood: shots at it never count, circle leaves quickly',red<700,`${red} ms at most`);await ps.close()},
    async slow(){
      const ps=await phones(2,{net:[150,400],lag:[80,200]}),[p,q]=ps;await play(ps);let hits=0;for(let i=0;i<6;i++){const a=await life(q);if(await locked(p,6000)){await tapS(p);await q.waitForTimeout(1100);if(await life(q)!==a)hits++}if(await q.evaluate(()=>document.getElementById('game').classList.contains('dead')))await until(q,()=>!document.getElementById('game').classList.contains('dead'))}
      ok('slow connection and flash: aimed shots land',hits>=5,hits+' of 6');const [w]=await wrong(ps);ok('slow connection: circles correct',w===0,w);await ps.close()},
    async late(){                                                 // flashes that take 0.2 or 0.3 s to answer
      for(const lag of [[170,240],[280,350]]){const ps=await phones(2,{lag}),[p,q]=ps;ps.lobby=4000;await play(ps);const t=Date.now();ok(`flash needs ${lag.join(' to ')} ms: a circle appears`,await locked(p,9000)&&await locked(q,9000),((Date.now()-t)/1000).toFixed(1)+' s');
        let n=0;for(let i=0;i<24;i++){n+=await p.evaluate(()=>[...document.querySelectorAll('svg.r')].some(e=>e.style.display!=='none'&&/^p/.test(e.dataset.key)));await p.waitForTimeout(250)}
        ok('and stays',n>=20,`${n} of 24 looks`);ok('under 3 flashes a second',Math.max(await flashes(p),await flashes(q))<3);if(process.env.WHY)console.log(await p.evaluate(()=>JSON.stringify([__log().winks,__log().torchMs.slice(-6)])));const [w]=await wrong(ps);ok('circles correct',w===0,w);await ps.close()}},
    async quick(){                                                // the opponent steps into view: marker at once, circle soon, an early shot still counts
      const ps=await phones(2),[p,q]=ps;ps.lobby=2500;await play(ps);await locked(p,8000);const mark=[],ring=[];let hits=0,n=0;
      for(let i=0;i<9;i++){await set(p,{turn:40});await p.waitForTimeout(900+i*70);await set(p,{turn:0});
        const r=await p.evaluate(tap=>new Promise(ok=>{const t=performance.now(),o={};const f=()=>{const n=performance.now()-t,v=[...document.querySelectorAll('#rings svg')].filter(e=>e.style.display!=='none'),near=e=>{const b=e.getBoundingClientRect();return Math.abs(b.x+b.width/2-innerWidth/2)<40};
            if(!o.mark&&v.some(e=>/^[cp]/.test(e.dataset.key)&&near(e))){o.mark=n;if(tap)document.getElementById('game').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}))}if(!o.ring&&v.some(e=>/^p/.test(e.dataset.key)&&near(e)))o.ring=n;if(o.ring||n>4000)return ok(o);requestAnimationFrame(f)};f()}),i%3===0);
        if(r.mark)mark.push(r.mark|0);ring.push(r.ring?r.ring|0:4000);if(i%3===0){n++;await p.waitForTimeout(700);hits=await p.evaluate(()=>__log().shots.filter(s=>s.result==='hit').length)}}
      const med=a=>[...a].sort((x,y)=>x-y)[a.length>>1];ok('back in view: marked at once',med(mark)<350,`median ${med(mark)} ms`);ok('back in view: circle at once',med(ring)<350,`median ${med(ring)} ms, all ${ring}`);
      if(process.env.WHY)console.log(await p.evaluate(()=>JSON.stringify(__log().shots)));ok('a shot before the circle still counts',hits===n&&await life(q)===100-25*n,`${hits} of ${n}, life ${await life(q)}`);const [w,g]=await wrong(ps);ok('circles correct',w===0,`${w} wrong of ${w+g}`);const f=Math.max(await flashes(p),await flashes(q)),per=await p.evaluate(()=>__log().rivals[0]?.per);ok('fast rhythm in use, never more than 3 flashes a second',f===3&&per===380,`most ${f}, rhythm ${per}`);await ps.close()},
    async follow(){                                               // swinging the phone about: the circle must sit on the light in every picture
      const ps=await phones(2,{lamps:[{x:330,y:-330}]}),[p]=ps;ps.lobby=2500;await play(ps);await locked(p,8000);await p.waitForTimeout(1200);
      const o=await p.evaluate(()=>new Promise(done=>{const t0=performance.now(),d=[],o={on:0,off:0};const f=()=>{const t=(performance.now()-t0)/1000;if(t>14){d.sort((a,b)=>a-b);return done({...o,n:d.length,mid:+d[d.length>>1]?.toFixed(1),most:+d[d.length*.95|0]?.toFixed(1)})}
        SIM.turn=16*Math.sin(t*4.2);SIM.up=7*Math.sin(t*2.7);const T=__log().tracker,s=Math.max(innerWidth/720,innerHeight/1280)*720/T.W,e=[...document.querySelectorAll('svg.r')].find(e=>e.style.display!=='none'&&/^p/.test(e.dataset.key));e?o.on++:o.off++;
        const k=T.tracks.find(k=>k.ok&&!k.gone);if(e&&k){const m=new DOMMatrix(e.style.transform),q=View.bend((k.x-T.W/2)*s,(k.y-T.H/2)*s);d.push(Math.hypot(m.e-innerWidth/2-q.x,m.f-innerHeight/2-q.y))}requestAnimationFrame(f)};f()}));
      ok('swinging: circle sits on the light',o.mid<=6&&o.most<=14,`off by ${o.mid} points, 19 in 20 within ${o.most}`);ok('swinging: circle stays',o.on/(o.on+o.off)>.85,`shown ${(o.on/(o.on+o.off)*100).toFixed(0)}% of the time`);
      const [w,g]=await wrong(ps);ok('circles correct',w<=2,`${w} wrong of ${w+g}`);await ps.close()},
    async feel(){                                                 // names, near misses, cracks, heart, and nothing that flashes
      const ps=await phones(2),[p,q]=ps;ps.lobby=2500;await p.fill('#name','Mihai<b>');await q.fill('#name','Alex');
      await play(ps);await locked(p);ok('names show on the other phone',(await T(q,'#score')).includes('Mihaib')&&(await T(p,'#score')).includes('Alex'),await T(p,'#score'));if(OUT)await p.screenshot({path:OUT+'/f-play.png'});
      const adr=x=>x.evaluate(()=>__log().feel);const calm0=(await adr(q)).adr;
      await set(p,{turn:7});await p.waitForTimeout(500);for(let i=0;i<4;i++){await tapS(p);await p.waitForTimeout(120)}await p.waitForTimeout(500);
      const f=await adr(q);ok('a near miss is heard by the one it was meant for',f.near>=1&&await life(q)===100,JSON.stringify(f));ok('and makes the heart beat faster',f.adr>calm0+.1,`${calm0} to ${f.adr}`);
      await level(p);for(let n=1;n<=3;n++){await locked(p,5000);await tapS(p);await until(q,v=>+document.querySelector('#life b').textContent===v,100-25*n);if(OUT){await q.waitForTimeout(n===3?900:60);await q.screenshot({path:OUT+`/f-hit${n}.png`})}}
      ok('three hits, three cracks',(await adr(q)).cracks===3);
      await locked(p,5000);await tapS(p);await until(q,()=>document.getElementById('game').classList.contains('dead'));ok('says who did it',(await T(q,'#say')).startsWith('Mihaib knocked'),await T(q,'#say'));if(OUT){await p.waitForTimeout(80);await p.screenshot({path:OUT+'/f-ko.png'})}
      await until(q,()=>!document.getElementById('game').classList.contains('dead'),null,12000);ok('lens is whole again after getting up',(await adr(q)).cracks===0);const [w,g]=await wrong(ps);ok('circles correct',w===0,`${w} wrong of ${w+g}`);await ps.close()},
    async close(){                                                // 1 metre apart: a glare filling a third of the picture's width
      const ps=await phones(2,{spot:95,shake:9}),[p,q]=ps;await play(ps);const t=Date.now();ok('1 metre: a circle appears',await locked(p,6000),((Date.now()-t)/1000).toFixed(1)+' s');if(OUT)await p.screenshot({path:OUT+'/n-close.png'});
      let hits=0;for(let i=0;i<3;i++){const a=await life(q);await locked(p,4000);await tapS(p);if(await until(q,a=>+document.querySelector('#life b').textContent<a,a,1500))hits++;await p.waitForTimeout(400)}
      ok('1 metre: shots land',hits===3,hits+' of 3');if(process.env.WHY)console.log(await p.evaluate(()=>JSON.stringify(window.__log?.())));ok('the other phone hears the shots',await q.evaluate(()=>['far','hurt','heart'].includes(Sound.last)));const [w,g]=await wrong(ps);ok('1 metre: circles correct',w===0&&g>25,`${w} wrong of ${w+g}`);
      ok('bodycam lens is running',await p.evaluate(()=>View.on&&!document.getElementById('lens').hidden));await ps.close()},
    async aim(){                                                  // the accuracy test mode, scored
      const ps=await phones(2),[p,q]=ps;await p.click('#t-opt');await p.click('#o-range');await p.click('#t-duel');await play(ps);await locked(p,8000);let hit=0,aimed=0,fals=0,missed=0;
      await tapS(p);await p.waitForTimeout(600);
      for(let i=0;i<40;i++){const want=(await T(p,'#say')).includes('HIT');await set(p,{turn:want?0:9});await p.waitForTimeout(want?160:220);if(want)await locked(p,5000);const n=await p.evaluate(()=>Sound.count);await p.evaluate(()=>window.H=0);const m=p.waitForFunction(()=>document.getElementById('mark').classList.contains('go'),null,{timeout:+process.env.WAIT||330,polling:15}).then(()=>1,()=>0);await tapS(p);const got=await m;if(want&&!got&&process.env.WHY)console.log('  missed',await p.evaluate(()=>JSON.stringify(__log().shots.at(-1))+' torch '+__log().torchMs.slice(-6)+' said '+document.getElementById('say').textContent));want?(aimed++,hit+=got):(missed++,fals+=got);await p.waitForTimeout(280)}
      ok('accuracy test: aimed shots land',hit/aimed>=.9,`${hit} of ${aimed}`);ok('accuracy test: deliberate misses miss',fals/missed<=.05,`${fals} of ${missed}`);ok('accuracy test: no damage, no bullets used',await life(q)===100&&await ammo(p)===20);
      ok('moves on to 5 metres',(await T(p,'#say')).includes('5 metres'));await ps.close()},
    async pickup(){                                               // life pickup: first to shoot it gains 25
      const ps=await phones(2),[p,q]=ps;for(const x of ps)await x.evaluate(()=>{const r=Math.random;window.__r=r});
      await play(ps);await locked(q);await tapS(q);await p.waitForTimeout(600);const a=await life(p);
      const see=await until(p,()=>[...document.querySelectorAll('svg.r')].some(e=>e.dataset.key==='life'&&e.style.display!=='none')||!document.getElementById('arrow').hidden,null,38000);ok('a life pickup appears for both',see&&await until(q,()=>[...document.querySelectorAll('svg.r')].some(e=>e.dataset.key==='life'&&e.style.display!=='none')||!document.getElementById('arrow').hidden,null,1500));
      const f=await chase(p,'life');if(OUT)await p.screenshot({path:OUT+'/n-life.png'});await tapS(p);ok('shooting it gives 25 life',f&&await until(p,v=>+document.querySelector('#life b').textContent===v,Math.min(100,a+25),3000),`${a} to ${await life(p)}`);
      ok('the other phone is told',await until(q,()=>document.getElementById('say').textContent.includes('got the life'),null,2000));ok('and loses it',await until(q,()=>![...document.querySelectorAll('svg.r')].some(e=>e.dataset.key==='life'&&e.style.display!=='none'),null,300));await ps.close()},
    async edges(){                                                // the first version's checks, on this version
      let ps=await phones(2),[p,q]=ps;await q.fill('#code','ZZZZ');await q.click('#join');ok('wrong code explained',await until(q,()=>msg.textContent.includes('No duel found')));
      await p.click('#host');await p.waitForSelector('#sheet:not([hidden])');const k=await T(p,'#showcode');await q.goto('http://127.0.0.1:8099/wink-duel/next/#'+k);await q.reload();await q.click('#join');ok('joins from a link',await until(p,()=>!document.getElementById('go').hidden));
      await p.click('#go');await until(q,()=>document.getElementById('sheet').hidden);await q.reload();await q.click('#join');ok('comes back after a reload',await until(q,()=>!document.getElementById('game').hidden,null,15000));await p.click('#leave');ok('told when the host leaves',await until(q,()=>document.getElementById('msg').textContent.includes('Lost'),null,14000));await ps.close();
      ps=await phones(1,{torch:false});await ps[0].click('#host');ok('no flash control explained',await until(ps[0],()=>msg.textContent.includes('17.4')));await ps.close();
      ps=await phones(1,{deny:true});await ps[0].click('#host');ok('camera refusal explained',await until(ps[0],()=>msg.textContent.includes('Safari')));await ps.close();
      ps=await phones(1,{lamps:[{x:0,y:0}],noMotion:true,calm:true});[p]=ps;await p.click('#prac');await p.waitForTimeout(900);for(let i=0;i<20;i++)await tapS(p);ok('practice: 20 bullets, then empty',await ammo(p)===0);ok('without motion sensors it reloads by itself',await until(p,()=>document.querySelectorAll('#ammo i:not(.x)').length===20,null,4500));
      await tapS(p);await p.waitForTimeout(60);ok('Reduce Motion stops the shaking',await p.evaluate(()=>document.getElementById('view').style.transform===''));await ps.close()},
  };
  const stop=setTimeout(()=>{ok('finished in time',false);process.exit(1)},105000);
  try{await parts[PART]()}catch(e){ok('ran to the end',false,e.message.split('\n')[0])}
  clearTimeout(stop);await b.close();broker.kill();console.log(`${PART}: ${R.filter(Boolean).length}/${R.length} passed`);process.exit(R.every(Boolean)?0:1);
})();
