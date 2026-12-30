// Every sound is calculated here, so there are no recordings to load or license.
// They are played the way a chest camera would hear them: through one room echo and one overloaded microphone,
// which goes dull for a moment after a hit. To use a recording instead, replace that entry in R.
const Sound=(()=>{
  const SR=44100;
  let seed=7;const rnd=()=>(seed=(seed*16807)%2147483647)/1073741823.5-1;
  const make=(sec,f,peak=.95)=>{const a=new Float32Array(SR*sec|0);f(a);let p=0;for(const v of a)p=Math.max(p,Math.abs(v));const out=Math.min(a.length*.3,4000);for(let i=0;i<a.length;i++)a[i]*=peak/p*Math.min(1,(a.length-i)/out);return a};
  // Two-pole filters sound far smoother than a simple one.
  const band=(lo,hi)=>{let a=0,b=0,c=0,d=0;const h=1-Math.exp(-6.283*hi/SR),l=1-Math.exp(-6.283*lo/SR);return x=>{a+=h*(x-a);b+=h*(a-b);c+=l*(b-c);d+=l*(b-c-d);return b-c-d}};
  // A burst of filtered noise. It darkens as it fades, the way real impacts do.
  const noise=(a,at,gain,decay,lo,hi,rise=.0006,dark=.35)=>{const f=band(lo,hi),g=band(lo,Math.max(lo*1.5,hi*dark));
    for(let i=at*SR|0;i<a.length;i++){const t=i/SR-at,e=Math.exp(-t*decay)*Math.min(1,t/rise);if(t>rise&&e<1e-4)break;const n=rnd(),m=Math.exp(-t*decay*.8);a[i]+=(f(n)*m+g(n)*(1-m)*1.6)*gain*e}};
  const tone=(a,at,gain,decay,f0,f1=f0,glide=20,rise=.003)=>{let p=0;for(let i=at*SR|0;i<a.length;i++){const t=i/SR-at,e=Math.exp(-t*decay);if(e<1e-4)break;p+=6.283*(f1+(f0-f1)*Math.exp(-t*glide))/SR;a[i]+=Math.sin(p)*gain*e*Math.min(1,t/rise)}};
  const punch=(a,k)=>{let p=0;for(const v of a)p=Math.max(p,Math.abs(v));for(let i=0;i<a.length;i++)a[i]=Math.tanh(a[i]/p*k)};
  const metal=(a,at,g,f,d=60)=>{for(const [m,k] of [[1,1],[1.52,.6],[2.31,.45],[3.17,.25],[4.4,.12]])tone(a,at,g*k,d*(.7+m*.3),f*m*(1+rnd()*.012),undefined,20,.0008)};
  const part=(a,at,g,f=1500)=>{noise(a,at,g*3,150,350,6500);metal(a,at,g*.22,f,95);tone(a,at,g*.4,75,190,120)};   // a gun part moving
  const casing=(a,at,g,f)=>{let t=at,k=g,gap=.17;for(let i=0;i<6;i++){metal(a,t,k,f*(1+rnd()*.03),26+i*5);noise(a,t,k*.5,260,2500,9000);t+=gap;gap*=.62;k*=.62}};
  const breath=(sec,rate,g)=>make(sec,a=>{const n=[band(320,900),band(1100,2100),band(2600,5200)];for(let i=0;i<a.length;i++){const t=(i/SR*rate)%1,inn=t<.4,q=inn?t/.4:(t-.46)/.42;const e=q>0&&q<1?Math.sin(Math.PI*Math.pow(q,inn?.8:.55))**1.6:0,x=rnd();a[i]=(n[0](x)*(inn?.5:1.1)+n[1](x)*(inn?.9:.6)+n[2](x)*(inn?.55:.18))*e*g*(inn?.75:1)}});
  const R={
    shot:()=>make(1.6,a=>{noise(a,0,6,85,900,9500,.0003);noise(a,.001,5,24,120,2600,.001);tone(a,0,2.6,17,170,48,34,.0012);noise(a,.012,2,7,60,900,.006);punch(a,3.2);part(a,.052,.1,1250);part(a,.094,.13,1650)}),
    far:()=>make(1.5,a=>{noise(a,0,2.6,13,90,1300,.004);tone(a,0,1.1,14,120,52,22,.005);noise(a,.05,1.1,4.2,70,520,.05);punch(a,1.5)}),
    casing:()=>make(1,a=>casing(a,0,.8,2900)),
    hit:()=>make(.45,a=>{noise(a,0,3,48,140,1700,.001);tone(a,0,1,32,165,75,30);noise(a,.004,.7,90,1800,5200)}),
    hurt:()=>make(1.6,a=>{tone(a,0,2.6,8.5,115,44,18,.002);noise(a,0,4,26,70,1400,.0008);noise(a,.05,1,9,60,420,.02);punch(a,2.4);tone(a,.06,.035,1.9,3150,3150,20,.12)}),
    empty:()=>make(.3,a=>{part(a,0,.8,1900);part(a,.045,.4,1500)}),
    reload:()=>make(1.25,a=>{part(a,0,.55,1150);noise(a,.05,.8,16,350,2600,.03);part(a,.34,1,900);tone(a,.34,.8,42,150,95);noise(a,.6,1,17,500,3400,.045);part(a,.72,1.15,1400);metal(a,.725,.05,2300,30)}),
    heart:()=>make(.7,a=>{for(const [t,g] of [[0,1],[.23,.7]]){tone(a,t,g,15,72,46,20,.012);tone(a,t,g*.5,24,165,110,20,.008);noise(a,t,g*.9,34,70,380,.01)}punch(a,1.3)}),   // the 165 Hz part is what a phone speaker can play
    knockout:()=>make(1.7,a=>{noise(a,0,3,22,90,1500,.001);tone(a,0,1.6,5,105,40,9);noise(a,.24,2.4,14,70,900,.008);tone(a,.24,1.2,12,80,45);punch(a,1.5)}),
    down:()=>make(2.2,a=>{noise(a,0,3.4,20,70,1300,.001);tone(a,0,2,6,125,40,11);noise(a,.42,3.4,13,60,800,.006);tone(a,.42,1.8,11,90,42);noise(a,.55,1.2,9,300,2600,.02);noise(a,.82,1.3,18,70,700,.006);punch(a,1.9)}),
    revive:()=>make(1.5,a=>{const f=band(500,2400),g=band(1500,5200);for(let i=0;i<a.length*.6;i++){const q=i/(a.length*.6),x=rnd();a[i]+=(f(x)+g(x)*.7)*Math.sin(Math.PI*q**1.5)*1.6}noise(a,.95,1.2,16,200,2200,.02);part(a,1.06,.25,1100)}),   // a sharp breath in, then gear settling
    pickup:()=>make(.9,a=>{noise(a,0,1.5,20,500,4200,.03);part(a,.13,.5,1500);noise(a,.22,1.2,11,350,2400,.05);tone(a,.24,.12,7,523,523,20,.03);tone(a,.24,.07,7,784,784,20,.03)}),
    // A deep buzz at the pitch of a phone's vibration motor, strong enough to feel in the hand. Safari can't vibrate an iPhone by itself.
    pulse:()=>make(3.6,a=>{for(const [t,g] of [[0,1],[.2,.75],[.95,.85],[1.15,.6],[2,.6],[2.2,.4],[3.1,.35],[3.3,.22]]){const n=SR*.17|0,s=SR*t|0;for(let i=0;i<n;i++){const q=i/n,x=i/SR;a[s+i]+=Math.tanh(2.6*(Math.sin(6.283*158*x)+.5*Math.sin(6.283*79*x)))*g*Math.min(1,q*9)*(1-q)**.7}}}),
    buzz:()=>make(.34,a=>{for(let i=0;i<a.length;i++){const x=i/SR,q=i/a.length;a[i]=Math.tanh(2.6*(Math.sin(6.283*158*x)+.5*Math.sin(6.283*79*x)))*Math.min(1,q*14)*(1-q)**.8}}),
 // What you feel rather than hear: a short shove as low as a phone speaker can go. Under every shot and every hit.
    kick:()=>make(.2,a=>{let p=0;for(let i=0;i<a.length;i++){const x=i/SR,q=i/a.length;p+=6.283*(132+95*Math.exp(-x*38))/SR;a[i]=Math.tanh(3*(Math.sin(p)+.45*Math.sin(p*.5)))*Math.min(1,x/.002)*(1-q)**1.5}}),
    // A bullet that just missed: the snap as it passes, then the air closing behind it.
    whiz:()=>make(.55,a=>{noise(a,0,3.2,150,1500,9000,.0003);noise(a,.004,1.5,34,700,4200,.002);const f=band(500,2600);for(let i=0;i<a.length;i++){const t=i/SR;a[i]+=f(rnd())*1.5*Math.exp(-t*9)*Math.min(1,t/.03)*(1+.5*Math.sin(6.283*(190*t-150*t*t)))}}),
    crack:()=>make(.6,a=>{noise(a,0,3,130,1800,9500,.0004);for(let i=0;i<9;i++){const t=.004+(rnd()*.5+.5)**2*.22,g=.5*Math.exp(-t*7);noise(a,t,g*1.6,210,2600,10000,.0004);tone(a,t,g*.3,120,2400+rnd()*1100,undefined,20,.0006)}tone(a,0,.8,60,240,120)}),
    tick:()=>make(.16,a=>{part(a,0,.8,1250)}),
    cloth:()=>make(.5,a=>{noise(a,0,1,9,260,2300,.09);noise(a,.13,.7,14,500,3600,.05)}),
    air:()=>make(4,a=>{const f=band(45,240),g=band(300,1500);for(let i=0;i<a.length;i++){const x=rnd();a[i]=f(x)+g(x)*.05}const n=SR*.5|0,e=a.length-n;for(let i=0;i<n;i++){const k=i/n;a[i]=a[i]*Math.sqrt(k)+a[e+i]*Math.sqrt(1-k)}a.fill(0,e)}),
    calm:()=>breath(3.6,1/3.6,1),
    hard:()=>breath(1.7,1/1.7,1),
  };
  const LEVEL={shot:1,far:.5,casing:.13,hit:.6,hurt:1,empty:.5,reload:.6,heart:.95,knockout:.8,down:1,pulse:.9,buzz:.7,kick:.85,whiz:.55,crack:.5,revive:.5,pickup:.45,tick:.35,cloth:.16,air:.1,calm:.05,hard:.2};
  const WET={shot:.5,far:.9,casing:.35,knockout:.6,whiz:.4,crack:.12,reload:.22,empty:.25,pickup:.2,tick:.3};       // how much room echo
  const INSIDE=new Set(['hurt','pulse','buzz','kick','crack','down','heart','revive']);     // felt in your own body, so never dulled
  const VARY={shot:.05,far:.08,casing:.14,cloth:.3,hit:.08,whiz:.2,crack:.12,kick:.06};
  let ac,out,dull,near,room,beds={},mood;const buf={};
  // The echo of a concrete room: a few early reflections, then a tail that loses its brightness.
  const echo=()=>{const SR=ac.sampleRate,n=SR*.95|0,b=ac.createBuffer(2,n,SR);      // must match the phone's own rate (48000 on iPhones) or Safari refuses it
    for(let c=0;c<2;c++){const d=b.getChannelData(c);let l=0;for(let i=0;i<n;i++){const t=i/SR;l+=(.5*Math.exp(-t*4)+.05)*(rnd()-l);d[i]=t<.012?0:l*Math.exp(-t*6.2)*.55}
    for(const [t,g] of [[.013,.5],[.021,-.38],[.034,.3],[.047,-.22],[.068,.17]])d[(t+c*.0017)*SR|0]+=g}return b};
  function bed(n){const s=ac.createBufferSource(),g=ac.createGain();s.buffer=buf[n];s.loop=true;if(n==='air')s.loopEnd=3.5;g.gain.value=0;s.connect(g).connect(dull);s.start();g.src=s;return beds[n]=g}
  const to=(p,v,s)=>{p.cancelScheduledValues(ac.currentTime);p.setTargetAtTime(v,ac.currentTime,s)};
  return{
    raw:R,names:Object.keys(R),kit:{SR,rnd,make,band,noise,tone,punch,metal,part},      // kit: what the app's own sounds are made with
    // Must be called from a tap. "playback" is what keeps sound on when the iPhone's silent switch is set.
    start(){
      try{if(navigator.audioSession)navigator.audioSession.type='playback'}catch{}
      if(ac)return ac.resume();
      ac=new (window.AudioContext||window.webkitAudioContext)();ac.resume();
      const comp=ac.createDynamicsCompressor(),mic=ac.createWaveShaper(),lowcut=ac.createBiquadFilter();
      comp.threshold.value=-16;comp.knee.value=12;comp.ratio.value=6;comp.attack.value=.002;comp.release.value=.22;   // loud shots push everything else down for a moment
      const curve=new Float32Array(1025);for(let i=0;i<1025;i++){const x=i/512-1;curve[i]=Math.tanh(x*1.5)/Math.tanh(1.5)*.95}mic.curve=curve;
      lowcut.type='highpass';lowcut.frequency.value=70;
      dull=ac.createBiquadFilter();dull.type='lowpass';dull.frequency.value=16000;dull.Q.value=.4;
      dull.connect(lowcut).connect(comp).connect(mic).connect(ac.destination);out=dull;near=lowcut;
      for(const n in R){const d=R[n](),b=ac.createBuffer(1,d.length,SR);b.getChannelData(0).set(d);buf[n]=b}
      try{const c=ac.createConvolver(),back=ac.createGain();c.normalize=false;c.buffer=echo();back.gain.value=.5;c.connect(back).connect(dull);room=c}catch(e){console.warn('no echo',e)}      // without the echo everything else still plays
    },
    wake(){if(ac&&ac.state!=='running')ac.resume().catch(()=>{})},
    get state(){return ac?ac.state+' '+ac.sampleRate+' '+Object.keys(buf).length:'none'},
    // delay in seconds, dir -1 (left) to 1 (right)
    play(n,g=1,delay=0,dir=0){
      if(!ac||!buf[n])return;const t=ac.currentTime+delay,s=ac.createBufferSource(),v=ac.createGain();s.buffer=buf[n];s.playbackRate.value=1+(Math.random()-.5)*2*(VARY[n]??.025);v.gain.value=LEVEL[n]*g;s.connect(v);
      let end=v;if(dir&&ac.createStereoPanner){end=ac.createStereoPanner();end.pan.value=dir;v.connect(end)}end.connect(INSIDE.has(n)?near:out);
      if(WET[n]&&room){const w=ac.createGain();w.gain.value=WET[n];end.connect(w).connect(room)}
      s.start(t);if(!/cloth|casing|buzz|pulse|kick|crack|whiz/.test(n)){Sound.last=n;Sound.count=(Sound.count||0)+1}},
    // Ears: everything goes dull at once and clears over `sec` seconds.
    muffle(hz,sec){if(!ac)return;const f=dull.frequency,t=ac.currentTime;f.cancelScheduledValues(t);f.setValueAtTime(hz,t);if(sec)f.exponentialRampToValueAtTime(16000,t+sec)},
    // Breathe faster (x: 0 calm to 1 fighting for your life).
    pace(x){if(!ac||!beds.calm)return;to(beds.calm.src.playbackRate,1+x*.55,.8);to(beds.hard.src.playbackRate,.9+x*.3,.8);if(mood==='calm')to(beds.calm.gain,LEVEL.calm*(1+x*2),.6)},
    // The quiet layer underneath: room air and your own breathing. off, calm, hard or down.
    mood(m){if(!ac||m===mood)return;mood=m;for(const n of ['air','calm','hard']){const g=(beds[n]||bed(n)).gain;to(g,m==='off'?0:n==='air'?LEVEL.air:n==='calm'?(m==='calm'?LEVEL.calm:0):(m==='hard'?LEVEL.hard:m==='down'?LEVEL.hard*1.5:0),n==='air'?.8:.35)}},
  };
})();
if(typeof module!=='undefined')module.exports=Sound;
