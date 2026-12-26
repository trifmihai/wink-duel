// Runs the recording page on two simulated phones and checks what it saves. Needs: npm i playwright peer, and ffprobe.
// Run: node tests/record.js [folder: keeps the recorded clips and screenshots there]
const path=require('path'),fs=require('fs'),os=require('os'),{spawn,execFileSync}=require('child_process'),{chromium}=require('playwright');
const {align,run}=require('./align.js');
const ROOT=path.join(__dirname,'..'),OUT=process.argv[2]||fs.mkdtempSync(path.join(os.tmpdir(),'rec-')),PORT=9200+Math.floor(Math.random()*700);
const src=fs.readFileSync(path.join(__dirname,'play.js'),'utf8'),phone=src.slice(src.indexOf('const phone=')+12,src.indexOf('(async()=>{\n  const broker')).trim().replace(/;$/,'');      // the same simulated phone as the game tests
function clock(file,a,b){
  const m=align(file,a),y=run('-i',file,'-vf','crop=160:160:340:560,signalstats,metadata=print:key=lavfi.signalstats.YMAX:file=-','-f','null','-').toString().match(/YMAX=\d+/g).map(v=>+v.slice(5)),top=Math.max(...y);
  const off=b.torch.filter(t=>!t[2]).map(t=>t[1]).filter(o=>o>m.t[0]&&o<m.t.at(-1)-300),d=off.map(o=>m.t[m.t.findIndex((t,i)=>t>o-60&&y[i]<top*.7)]-o).filter(d=>d<330).sort((x,y)=>x-y),mid=d[d.length>>1];
  return[d.length>off.length*.8&&mid>20&&mid<170,`light seen going dark ${Math.round(mid)} ms after the switch, ${d.length} of ${off.length}, start moved ${Math.round(m.shift)} ms${m.sure?'':' (still scene, not sure)'}`];
}
(async()=>{
  const broker=spawn(process.execPath,[require.resolve('peer').replace(/dist.*/,'dist/bin/peerjs.js'),'--port',PORT,'--host','127.0.0.1'],{stdio:'ignore'}),R=[],ok=(n,v,x='')=>{R.push(!!v);console.log(v?'PASS':'FAIL',n,x)};
  const b=await chromium.launch({args:['--disable-features=WebRtcHideLocalIpsWithMdns,LocalNetworkAccessChecks,LocalNetworkAccessChecksWebRTC']}),ps=[],outside=[];
  const patch=`;{const P=window.Peer;window.Peer=function(id){const c={host:'127.0.0.1',port:${PORT},path:'/',secure:false,config:{iceServers:[]}};return id?new P(id,c):new P(c)}}`;
  for(const me of ['a','b']){
    const c=await b.newContext({viewport:{width:393,height:760},hasTouch:true,isMobile:true});
    await c.route('**/*',r=>{const u=new URL(r.request().url());if(u.port==PORT)return r.continue();if(u.host!=='127.0.0.1:8099'||r.request().method()!=='GET'){outside.push(u.href);return r.abort()}
      const f=path.join(ROOT,u.pathname.replace('/wink-duel/',''));if(!fs.existsSync(f))return r.fulfill({status:404,body:''});let body=fs.readFileSync(f);if(f.endsWith('peerjs.min.js'))body=body+patch;if(f.endsWith('.html'))body=body.toString().replace('wss://0.peerjs.com',`http://127.0.0.1:${PORT} ws://127.0.0.1:${PORT}`);r.fulfill({contentType:f.endsWith('.js')?'text/javascript':f.endsWith('woff2')?'font/woff2':'text/html',body})});
    const p=await c.newPage();p.on('pageerror',e=>ok('no page error',false,e.message));
    await p.exposeFunction('__relay',m=>{for(const q of ps)if(q!==p)q.evaluate(m=>window.__in?.(m),m).catch(()=>{})});
    await p.addInitScript(`(${phone})(${JSON.stringify({name:me,pos:{[me==='a'?'b':'a']:{x:60,y:0}},net:[30,150],lag:[20,60]})})`);await p.goto('http://127.0.0.1:8099/wink-duel/next/record.html');ps.push(p);
  }
  const [A,B]=ps,shot=(p,n)=>p.screenshot({path:path.join(OUT,n+'.png')}),has=(p,k)=>p.waitForFunction(k=>__rec().saved.includes(k),k,{timeout:30000}).then(()=>1,()=>0);
  await shot(A,'home');await A.click('#host');await A.waitForSelector('#room:not([hidden])');await A.waitForFunction(()=>/^[A-Z]{4}$/.test(document.getElementById('codeview').textContent));await shot(A,'code');
  await B.fill('#code',await A.textContent('#codeview'));await B.click('#join');await B.waitForSelector('#room:not([hidden])');
  await A.waitForSelector('#rec:not([disabled])',{timeout:15000});ok('both phones are ready',1);await A.click('[data-l=dark]');await A.click('[data-c="2"]');await B.waitForFunction(()=>document.getElementById('codeview').textContent==='Dark');await shot(A,'room');await shot(B,'target');
  // stop a clip half way: nothing is kept
  await A.click('#rec');await A.waitForTimeout(6000);await A.click('#stop');await A.waitForSelector('#room:not([hidden])');await B.waitForSelector('#room:not([hidden])',{timeout:8000});ok('a stopped clip is not kept',(await A.evaluate(()=>__rec().saved.length))+(await B.evaluate(()=>__rec().saved.length))===0);
  await A.click('#rec');await A.waitForTimeout(8000);await shot(A,'filming');await shot(B,'filmed');
  ok('both phones keep the clip',await has(A,'dark-2-A')&&await has(B,'dark-2-B'));await A.waitForTimeout(1500);
  const get=(p,k)=>p.evaluate(async k=>{const c=await __rec().store.get(k),u=await new Promise(r=>{const f=new FileReader();f.onload=()=>r(f.result);f.readAsDataURL(c.blob)});return{name:c.name,log:c.log,b64:u.split(',')[1]}},k);
  const logs=[];for(const [p,k] of [[A,'dark-2-A'],[B,'dark-2-B']]){
    const c=await get(p,k),f=path.join(OUT,c.name);fs.writeFileSync(f,Buffer.from(c.b64,'base64'));fs.writeFileSync(path.join(OUT,k+'.json'),JSON.stringify(c.log));logs.push(c.log);const l=c.log;
    const n=+execFileSync('ffprobe',['-v','error','-count_frames','-select_streams','v','-show_entries','stream=nb_read_frames','-of','csv=p=0',f]).toString().replace(/\D/g,''),inside=l.frames.filter(x=>x[0]>=l.at&&x[0]<l.at+15000);
    ok(k+' has 15 s of video',n>250,`${n} pictures, ${(l.bytes/1e6).toFixed(1)} MB`);ok('  time kept for every picture',Math.abs(inside.length-n)<n*.12,`${inside.length} of ${n}`);
    const off=l.torch.filter(t=>!t[2]).map(t=>t[1]);ok('  flash winks at the fast rhythm, at most 3 a second',l.per===380&&off.length>=30&&Math.max(...off.map(a=>off.filter(u=>u>=a&&u<a+1000).length))<=3,`${off.length} winks`);
    ok('  motion data',l.turn.length>200);ok('  has the other phone’s flash times',l.other?.torch.length>50);
  }
  // Is the shared clock right? The light in A's picture must go dark just after B says it switched off.
  const [,bl]=logs,file=path.join(OUT,'dark-2-A.'+(fs.existsSync(path.join(OUT,'dark-2-A.mp4'))?'mp4':'webm'));ok('the two phones share one clock',...clock(file,logs[0],bl));
  await A.waitForSelector('#save:not([hidden])');const names=await A.evaluate(async()=>(await __rec().files('dark')).map(f=>f.name+' '+f.type));ok('files to share',names.length===2&&/dark-data-A\.txt text\/plain/.test(names[1]),names.join(', '));await shot(A,'after');
  await A.click('#leave');await A.reload();await A.waitForSelector('#old:not([hidden])');ok('clips survive a reload',/Dark: 1/.test(await A.textContent('#oldlist')));await shot(A,'saved');
  ok('nothing is sent to anyone else',!outside.length,outside.join(' '));
  await b.close();broker.kill();console.log(`${R.filter(Boolean).length}/${R.length} passed`);process.exit(R.every(Boolean)?0:1);
})().catch(e=>{console.error(e);process.exit(1)});
