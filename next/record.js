// Records what the game's camera really sees: video, motion sensors and flash times from two iPhones on one shared clock.
// A (the phone that starts) films and moves. B is the target and mostly holds still. Nothing is uploaded: files leave the phone only when the player shares them.
{
const $=id=>document.getElementById(id),now=()=>performance.now(),wait=ms=>new Promise(r=>setTimeout(r,ms)),r1=v=>Math.round(v*10)/10,r2=v=>v==null?null:Math.round(v*100)/100;
const LEN=15000,LIGHTS={sun:'Sun',indoor:'Indoors',dusk:'Dusk',dark:'Dark'};
const CLIPS=[['1 m','Stand 1 metre apart.'],['3 m','Stand 3 metres apart, about 4 steps.'],['5 m','Stand 5 metres apart, about 7 steps, next to a wall, door or tree.'],['10 m','Stand 10 metres apart, about 13 steps. No room? Skip this one.'],['Extra','Stand 4 metres apart, with a lamp or window somewhere near. Ask someone to walk between you if you can.']];
const MOVES=[[0,'Aim at your friend'],[3,'Swing side to side, fast'],[7.5,'Turn right away from them'],[9.5,'Turn back and aim'],[12,'Walk slowly sideways, keep aiming']],STILL=[[0,'Point your phone at your friend and stand still']];
const cuesFor=(clip,a)=>clip===3?(a?[...MOVES.slice(0,4),[12,'Stand still, keep aiming']]:[...STILL,[11,'Step half behind the wall, door or tree']]):clip===5?(a?[[0,'Aim at your friend'],[5,'Keep aiming while someone walks between you'],[10,'Point at the lamp or window'],[12.5,'Back to your friend']]:[[0,'Point your phone at your friend and walk side to side']]):a?MOVES:STILL;

// ---- storage, so nothing is lost if the page reloads
const store=(()=>{let d;const open=()=>d??=new Promise((ok,no)=>{const q=indexedDB.open('wink-clips',1);q.onupgradeneeded=()=>q.result.createObjectStore('c');q.onsuccess=()=>ok(q.result);q.onerror=()=>no(q.error)});
  const run=async(mode,f)=>{const db=await open();return new Promise((ok,no)=>{const t=db.transaction('c',mode),r=f(t.objectStore('c'));t.oncomplete=()=>ok(r.result);t.onerror=t.onabort=()=>no(t.error)})};
  return{put:(k,v)=>run('readwrite',s=>s.put(v,k)),get:k=>run('readonly',s=>s.get(k)),del:k=>run('readwrite',s=>s.delete(k)),keys:()=>run('readonly',s=>s.getAllKeys())}})();
let saved=[];const refresh=async()=>{try{saved=(await store.keys()).map(String)}catch{saved=[]}old();paint()};

// ---- camera and flash: the same steps as the game
const video=$('v');let stream,track,form=0,torchMs=[],offs=[],chain=Promise.resolve(),torch=[],winkT,wantLight=false;
const FORMS=[on=>({advanced:[{torch:on}]}),on=>({torch:on,advanced:[{torch:on}]})],middle=a=>[...a].sort((x,y)=>x-y)[a.length>>1]||0;
async function openCam(){stream=await navigator.mediaDevices.getUserMedia({audio:false,video:{facingMode:{ideal:'environment'},width:{ideal:1280},height:{ideal:720},frameRate:{ideal:30}}});track=stream.getVideoTracks()[0];video.srcObject=stream;await video.play()}
function closeCam(){wantLight=false;clearTimeout(winkT);stream?.getTracks().forEach(t=>t.stop());stream=track=null;video.srcObject=null}
let waiting=0;function light(on,wink){waiting++;return chain=chain.then(async()=>{
  if(track?.readyState!=='live')return false;
  if(!on&&offs.length>=3){const early=1010-(now()+Math.max(0,Math.min(...torchMs.slice(-20),999)-35)-offs[offs.length-3]);if(wink&&early>80)return false;if(early>0)await wait(early)}      // never more than 3 flashes in a second
  const t=now();try{await track.applyConstraints(FORMS[form](on))}catch{}const e=now();torchMs.push(Math.round(e-t));if(torchMs.length>60)torchMs.shift();if(!on)offs=[...offs.slice(-2),e];
  if(job)torch.push([r1(t+net.off),r1(e+net.off),on?1:0]);
  if(on&&torchMs.length===1){await wait(200);if(track?.getSettings().torch===false){form=1;try{await track.applyConstraints(FORMS[1](on))}catch{}}}
  return true}).finally(()=>waiting--)}
function winking(){
  clearTimeout(winkT);if(!job)return;const {per,t0}=job,T=net.time();let k=Math.max(0,Math.floor((T-t0)/per)-1);while(winkAt(t0,per,k)<T+4)k++;const due=winkAt(t0,per,k);
  winkT=setTimeout(()=>{if(job&&wantLight&&!waiting&&net.time()-due<70){const t=now();light(false,true).then(did=>did&&setTimeout(()=>{if(wantLight)light(true)},dark(per)-(now()-t)))}winking()},due-T);
}

// ---- recording one clip
let net,role,W,st,members={},hs,job=null,sel={light:null,clip:1},heard=0;
const small=document.createElement('canvas'),sx=small.getContext('2d',{willReadFrequently:true});small.width=10;small.height=18;
let frames=[],turn=[],motion=[];
addEventListener('deviceorientation',e=>{if(job&&e.beta!=null)turn.push([r1(net.time()),r2(e.alpha),r2(e.beta),r2(e.gamma),r2(e.webkitCompassHeading)])});
addEventListener('devicemotion',e=>{if(job&&e.rotationRate)motion.push([r1(net.time()),r1(e.rotationRate.alpha),r1(e.rotationRate.beta),r1(e.rotationRate.gamma),r2(e.accelerationIncludingGravity?.x),r2(e.accelerationIncludingGravity?.y),r2(e.accelerationIncludingGravity?.z)])});
// A tiny copy of every picture is kept with its exact time, to line the video up with the sensors later.
function frame(id,m){
  if(job?.id!==id)return;const t=now();sx.drawImage(video,0,0,10,18);const p=sx.getImageData(0,0,10,18).data;let s='';for(let i=0;i<p.length;i+=4)s+=String.fromCharCode((p[i]*2+p[i+1]*5+p[i+2])>>3);
  frames.push([r1(t+net.off),m?.captureTime?r1(m.captureTime+net.off):null,m?.mediaTime!=null?Math.round(m.mediaTime*1e4)/1e4:null,btoa(s)]);next(id);
}
const next=id=>video.requestVideoFrameCallback?video.requestVideoFrameCallback((t,m)=>frame(id,m)):requestAnimationFrame(()=>frame(id));
const MIME=()=>['video/mp4;codecs=avc1.4d0029','video/mp4','video/webm;codecs=vp8','video/webm'].find(m=>window.MediaRecorder?.isTypeSupported(m))||'';
async function run(r){
  if(job)return;const a=role==='A',slot=a?0:1,per=r.per,shift=per===FAST?185:365,mine=per>1000?SLOW[slot]:per;
  job={...r,per:mine,t0:per>1000?r.at-2000+slot*300:r.at-2000+slot*shift,stop:false};const id=job.id;[frames,turn,motion,torch]=[[],[],[],[]];
  $('stage').hidden=false;$('room').hidden=true;$('stop').hidden=!a;$('cue').textContent=cuesFor(r.clip,a)[0][1];
  let lock;navigator.wakeLock?.request('screen').then(l=>lock=l).catch(()=>{});
  const parts=[],opt={videoBitsPerSecond:8e6},mime=MIME();if(mime)opt.mimeType=mime;let rec,started=null,bad='';
  try{rec=new MediaRecorder(stream,opt);rec.ondataavailable=e=>e.data.size&&parts.push(e.data);rec.onstart=()=>started??=r1(net.time());rec.onerror=e=>bad=e.error?.name||'error'}catch(e){bad=e.name}
  wantLight=true;light(true);winking();next(id);
  const cues=cuesFor(r.clip,a);let on=false,shown=-1;
  while(true){
    const t=net.time()-r.at;
    if(!on&&t>=-250&&rec){on=true;try{rec.start()}catch(e){bad=e.name}}
    if(job.stop||t>=LEN||hs?.stop===id||W?.stop===id)break;
    if(t<0)$('left').textContent=`Starts in ${Math.ceil(-t/1000)}`;else{$('left').replaceChildren(Object.assign(document.createElement('b'),{textContent:'● '}),`${Math.ceil((LEN-t)/1000)}`);const i=cues.findLastIndex(c=>c[0]*1000<=t);if(i!==shown){shown=i;$('cue').textContent=cues[i][1]}}
    await wait(50);
  }
  const cut=net.time()-r.at<LEN-300,done=job;
  if(rec&&on&&rec.state!=='inactive')await new Promise(ok=>{rec.onstop=ok;setTimeout(ok,4000);try{rec.stop()}catch{ok()}});
  wantLight=false;clearTimeout(winkT);await light(false);job=null;lock?.release?.().catch(()=>{});
  $('stage').hidden=true;$('room').hidden=false;
  if(cut||bad||!parts.length){st.last={id,bad:cut?'stopped':bad||'no video'};$('status').textContent=cut?'Stopped. Nothing was saved, record it again.':'This phone could not record the video ('+(bad||'empty')+'). Try again.';publish();return paint()}
  const blob=new Blob(parts,{type:(rec.mimeType||mime||'video/mp4').split(';')[0]}),ext=blob.type.includes('webm')?'webm':'mp4',key=`${r.light}-${r.clip}-${role}`;
  const log={v:1,id,key,light:r.light,clip:r.clip,role,at:r.at,len:LEN,per:mine,t0:done.t0,started,video:[video.videoWidth,video.videoHeight],bytes:blob.size,type:rec.mimeType,camera:track?.getSettings?.()||{},off:r2(net.off),pings:net.pings.map(p=>[Math.round(p.rtt),r1(p.off)]),torchMs:torchMs.slice(-40),torch,frames,turn,motion};
  try{await store.put(key,{name:`${key}.${ext}`,blob,log});$('status').textContent=`Clip saved on this phone, ${(blob.size/1e6).toFixed(0)} MB.`}catch(e){$('status').textContent='This phone is out of space for videos. Send the finished ones, then delete them here.';st.last={id,bad:'space'};publish();return refresh()}
  // The other phone needs these to know when this flash was off and which way this phone pointed.
  st.last={id,per:mine,t0:done.t0,torch,turn:turn.filter((_,i)=>i%6===0).slice(0,170)};publish();
  if(a)sel.clip=Math.min(5,r.clip+1);await refresh();link();
}
// Put the other phone's flash times next to our own, once both have arrived.
async function link(){const o=Object.values(W?.ps||{}).find(p=>p.role!==role)?.st.last;if(!o||o.bad||o.id===heard)return;for(const k of saved){const c=await store.get(k);if(c?.log.id===o.id){heard=o.id;c.log.other=o;await store.put(k,c);return}}}

// ---- the two phones
const publish=()=>{if(!net)return;if(net.host){members[net.id]={role:'A',st};hub()}else net.tell(st)};
function hub(){if(!hs)return;W={k:'w',rec:hs.rec,stop:hs.stop,sel,ps:Object.fromEntries(Object.entries(members).map(([id,m])=>[id,{role:m.role,st:m.st}]))};net.share(W);onWorld(W)}
function onWorld(w){W=w;if(!net.host)sel=w.sel||sel;if(w.rec&&w.rec.id!==st.seen&&net.time()<w.rec.at+3000&&st.ready){st.seen=w.rec.id;publish();run(w.rec)}link();paint()}
const other=()=>Object.values(W?.ps||{}).find(p=>p.role!==role);
async function ready(){                                  // learn how fast this flash answers
  torchMs=[];for(let i=0;i<4;i++){await light(i%2===0);await wait(i%2?620:120)}if(torchMs.length>2)torchMs.shift();const m=middle(torchMs);st.ms=m;st.ready=1;publish();paint()}
async function start(host){
  const code=$('code').value.trim().toUpperCase(),say=s=>{$('msg').textContent=s;$('msg').hidden=!s};if(!host&&code.length!==4)return say('Type the 4-letter code from the other phone.');
  $('host').disabled=$('join').disabled=true;say('Starting the camera…');let err='';
  try{await Promise.all([window.DeviceOrientationEvent?.requestPermission?.(),window.DeviceMotionEvent?.requestPermission?.()])}catch{}
  try{await openCam();if(!track.getCapabilities?.().torch)err='This browser can’t control the flash. Use Safari on iOS 17.4 or later.';else if(!window.MediaRecorder)err='This browser can’t record video. Update iOS and use Safari.'}catch{err='The camera is blocked. Open this page in Safari and allow the camera.'}
  if(!err){say('Connecting…');role=host?'A':'B';net=new Net();members={};heard=0;st={ready:0,ms:0,seen:0,last:null};hs=host?{rec:null,stop:0}:null;W=null;if(!host)net.mine=st;
    const on={state:(id,s)=>{if(Object.values(members).some(m=>m.role==='B')&&!members[id])return;members[id]={role:'B',st:s};hub()},gone:id=>{delete members[id];hub()},tick:hub,world:onWorld,end:()=>leave('Lost the connection to the other phone. Your clips are saved.')};
    try{await net.open(host,code,on)}catch(e){net.close();net=null;err=e.message==='nocode'?`No recording found with code ${code}.`:'Couldn’t connect the phones. Put them on the same Wi-Fi and try again.'}}
  $('host').disabled=$('join').disabled=false;if(err){closeCam();return say(err)}
  say('');$('home').hidden=true;$('room').hidden=false;sel.light??=Object.keys(LIGHTS).find(l=>!saved.some(k=>k.startsWith(l)))||'indoor';$('status').textContent='';if(host)publish();paint();ready();
}
function leave(why=''){if(job)job.stop=true;net?.close();net=null;W=hs=null;closeCam();$('stage').hidden=$('room').hidden=true;$('home').hidden=false;$('msg').textContent=why;$('msg').hidden=!why;refresh()}

// ---- saving
async function files(l){const out=[],logs=[];for(const k of saved.filter(k=>k.startsWith(l+'-'))){const c=await store.get(k);if(!c)continue;out.push(new File([c.blob],c.name,{type:c.blob.type}));logs.push(c.log)}
  if(logs.length)out.push(new File([JSON.stringify({v:1,phone:navigator.userAgent,screen:[innerWidth,innerHeight,devicePixelRatio],clips:logs})],`${l}-data-${logs[0].role}.txt`,{type:'text/plain'}));return out}
let pack={};async function prepare(l){const n=saved.filter(k=>k.startsWith(l+'-')).length;if(pack[l]?.n!==n)pack[l]={n,files:await files(l)};return pack[l].files}      // ready before the tap: Safari only opens the menu straight after one
async function share(l){
  const f=pack[l]?.files||await prepare(l);
  if(navigator.canShare?.({files:f}))try{return await navigator.share({files:f})}catch(e){if(e.name==='AbortError')return}
  for(const x of f){const a=document.createElement('a');a.href=URL.createObjectURL(x);a.download=x.name;a.click();setTimeout(()=>URL.revokeObjectURL(a.href),60000);await wait(400)}
}
const count=l=>{const n=saved.filter(k=>k.startsWith(l+'-')).length;return n+(n===1?' clip':' clips')};
function old(){
  const by=Object.keys(LIGHTS).filter(l=>saved.some(k=>k.startsWith(l+'-')));$('old').hidden=!by.length;$('oldlist').textContent=by.map(l=>`${LIGHTS[l]}: ${count(l)}`).join(', ');
  $('oldb').replaceChildren(...by.flatMap(l=>{prepare(l);const s=document.createElement('button'),d=document.createElement('button');s.textContent=`Save or send ${LIGHTS[l]}`;s.onclick=()=>share(l);
    d.textContent=`Delete ${LIGHTS[l]} from this page`;d.onclick=async()=>{if(!d.dataset.sure){d.dataset.sure=1;d.textContent='Already sent them? Tap again to delete';return}for(const k of saved.filter(k=>k.startsWith(l+'-')))await store.del(k);delete pack[l];refresh()};return[s,d]}));
}

// ---- the room screen
function paint(){
  if(!net||job)return;const o=other(),a=role==='A',l=sel.light,c=sel.clip,both=!!o&&st.ready&&o.st.ready,n=saved.filter(k=>k.startsWith(l+'-')).length;
  $('who').textContent=a?(o?'You film. Your friend is the target.':'On your friend’s phone, open this page and type this code:'):'You are the target. Your friend’s phone starts each clip.';
  $('codeview').textContent=a?net.code:LIGHTS[l]||'';$('hostui').hidden=!a||!o;
  if(!$('lights').children.length){$('lights').replaceChildren(...Object.entries(LIGHTS).map(([k,t])=>{const b=document.createElement('button');b.textContent=t;b.dataset.l=k;b.onclick=()=>{sel.light=k;sel.clip=[1,2,3,4,5].find(i=>!saved.includes(`${k}-${i}-A`))||1;hub()};return b}));
    $('clips').replaceChildren(...CLIPS.map(([t],i)=>{const b=document.createElement('button');b.textContent=t;b.dataset.c=i+1;b.onclick=()=>{sel.clip=i+1;hub()};return b}))}
  for(const b of $('lights').children)b.setAttribute('aria-pressed',b.dataset.l===l);
  for(const b of $('clips').children){b.setAttribute('aria-pressed',+b.dataset.c===c);b.className=saved.includes(`${l}-${b.dataset.c}-A`)?'done':''}
  $('ct').textContent=o?`${CLIPS[c-1][0]}, ${LIGHTS[l].toLowerCase()}`:'';$('ci').textContent=o?CLIPS[c-1][1]+' Face each other. The screen tells you what to do.':'';
  $('rec').hidden=!a||!o;$('rec').disabled=!both;$('rec').textContent=both?'Record 15 seconds':'Testing the flashes…';
  const bad=o?.st.last?.bad;if(a&&bad&&bad!=='stopped')$('status').textContent='The other phone could not save its video. Yours is fine.';
  $('save').hidden=$('savehelp').hidden=!n;$('save').textContent=a?`Save ${LIGHTS[l]} to Files, ${count(l)}`:`Send ${LIGHTS[l]} to your friend, ${count(l)}`;$('savehelp').firstChild.textContent=a?'In the menu that opens, choose “Save to Files”. Don’t pick Photos, it can shrink the videos.':'In the menu that opens, choose AirDrop and pick your friend’s phone.';if(n)prepare(l);
}
$('host').onclick=()=>start(true);$('jf').onsubmit=e=>{e.preventDefault();$('code').blur();start(false)};$('leave').onclick=()=>leave();
$('rec').onclick=()=>{const o=other();if(!o||job)return;const m=Math.max(st.ms,o.st.ms);hs.stop=0;hs.rec={id:Date.now(),light:sel.light,clip:sel.clip,at:net.time()+4000,per:m<=110?FAST:m<=165?PERIODS[0]:SLOW[0]};hub()};
$('stop').onclick=()=>{if(job&&hs){hs.stop=job.id;hub()}};$('save').onclick=()=>share(sel.light);
document.addEventListener('visibilitychange',()=>{if(document.hidden&&job)job.stop=true;else net?.resync()});

// ---- speed check: how long each body detector needs on this phone, and whether it sees the person
$('speed').onclick=async()=>{
  const LIB='https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@1.5.0',M='https://storage.googleapis.com/mediapipe-models/',secs=+new URLSearchParams(location.search).get('secs')||15,rows=[],out=s=>$('out').textContent=rows.map(r=>`${r.name}: ${r.error||`${r.fps} fps, ${r.ms} ms, slowest ${r.p90} ms, person seen ${r.seen}%`}`).join('\n')+'\n'+(s||'');
  const L=[['finder small','ObjectDetector','object_detector/efficientdet_lite0/int8/1/efficientdet_lite0.tflite'],['finder','ObjectDetector','object_detector/efficientdet_lite0/float16/1/efficientdet_lite0.tflite'],['finder old','ObjectDetector','object_detector/ssd_mobilenet_v2/float16/1/ssd_mobilenet_v2.tflite'],['body lite','PoseLandmarker','pose_landmarker/pose_landmarker_lite/float16/1/pose_landmarker_lite.task']];
  $('speed').disabled=true;$('copy').hidden=true;document.body.className='speed';let lock;try{out('Starting the camera…');await openCam();navigator.wakeLock?.request('screen').then(l=>lock=l).catch(()=>{});
    document.body.insertBefore(video,document.body.firstChild);Object.assign(video.style,{width:'100%',maxHeight:'34vh',objectFit:'cover'});scrollTo(0,0);
    const lib=await import(LIB+'/vision_bundle.mjs'),fs=await lib.FilesetResolver.forVisionTasks(LIB+'/wasm'),c=document.createElement('canvas'),x=c.getContext('2d',{willReadFrequently:true});
    const go=(name,f)=>new Promise(ok=>{const ms=[],t0=now();let n=0,seen=0;const step=()=>{const k=360/Math.min(video.videoWidth,video.videoHeight);c.width=video.videoWidth*k|0;c.height=video.videoHeight*k|0;x.drawImage(video,0,0,c.width,c.height);x.getImageData(0,0,c.width,c.height);n++;
        if(f){const a=now();try{if(f(c,a))seen++}catch(e){rows.push({name,error:e.message.slice(0,80)});return ok()}ms.push(now()-a)}
        const t=now()-t0;if(t>secs*1000){ms.splice(0,3);ms.sort((a,b)=>a-b);rows.push({name,fps:r1(n*1000/t),ms:Math.round(ms[ms.length>>1]||0),p90:Math.round(ms[ms.length*.9|0]||0),seen:Math.round(100*seen/n)});return ok()}
        out(`Testing ${name}, ${Math.ceil(secs-t/1000)} s. Keep the person in view.`);video.requestVideoFrameCallback?video.requestVideoFrameCallback(step):requestAnimationFrame(step)};step()});
    await go('camera only');
    for(const [name,kind,file] of L)for(const delegate of ['GPU','CPU']){out(`Loading ${name}…`);let d;const o={baseOptions:{modelAssetPath:M+file,delegate},runningMode:'VIDEO'};Object.assign(o,kind==='ObjectDetector'?{scoreThreshold:.3,maxResults:5,categoryAllowlist:['person']}:{numPoses:3});
      try{d=await lib[kind].createFromOptions(fs,o)}catch(e){rows.push({name:`${name} ${delegate}`,error:'did not start'});continue}
      await go(`${name} ${delegate}`,(c,t)=>{const r=d.detectForVideo(c,t);return(r.detections||r.landmarks).length>0});try{d.close()}catch{}await wait(300)}
    out('Done. Copy the result and paste it to Claude.');$('copy').hidden=false;$('copy').onclick=async()=>{await navigator.clipboard.writeText(JSON.stringify({trial:'speed',phone:navigator.userAgent,rows}));$('copy').textContent='Copied'};
  }catch(e){out(e.name==='NotAllowedError'?'The camera is blocked. Open this page in Safari and allow the camera.':'Could not finish: '+e.message)}
  document.body.className='';$('out').scrollIntoView({block:'center'});closeCam();video.removeAttribute('style');$('stage').prepend(video);lock?.release?.().catch(()=>{});$('speed').disabled=false;
};
refresh();
window.__rec=()=>({net,W,st,saved,store,files,role});      // for the tests
}
