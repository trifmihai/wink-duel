// Every sound is calculated here, so there are no recordings to load or license.
const Sound=(()=>{
  const SR=44100;
  const make=(sec,f)=>{const a=new Float32Array(SR*sec|0);f(a);let p=0;for(const v of a)p=Math.max(p,Math.abs(v));for(let i=0;i<a.length;i++)a[i]*=.95/p*Math.min(1,(a.length-i)/600);return a};
  let seed=7;const rnd=()=>(seed=(seed*16807)%2147483647)/1073741823.5-1;
  // Filtered noise burst: starts at `at`, fades at `decay` per second, keeps frequencies between lo and hi.
  const noise=(a,at,gain,decay,lo,hi,rise=0)=>{let l=0,h=0;const kl=1-Math.exp(-6.283*hi/SR),kh=1-Math.exp(-6.283*lo/SR);
    for(let i=at*SR|0;i<a.length;i++){const t=i/SR-at;l+=kl*(rnd()-l);h+=kh*(l-h);a[i]+=(l-h)*gain*Math.exp(-t*decay)*(rise?Math.min(1,t/rise):1)}};
  const tone=(a,at,gain,decay,f0,f1=f0,glide=20)=>{let p=0;for(let i=at*SR|0;i<a.length;i++){const t=i/SR-at;p+=6.283*(f1+(f0-f1)*Math.exp(-t*glide))/SR;a[i]+=Math.sin(p)*gain*Math.exp(-t*decay)*Math.min(1,t/.002)}};
  const echo=(a,...taps)=>{const d=a.slice();for(const [s,g] of taps){const n=s*SR|0;let l=0;for(let i=n;i<a.length;i++){l+=.18*(d[i-n]-l);a[i]+=l*g}}};
  const punch=(a,k)=>{for(let i=0;i<a.length;i++)a[i]=Math.tanh(a[i]*k)};
  const click=(a,at,g=1,f=2600)=>{noise(a,at,g*1.6,260,900,7000);tone(a,at,g*.35,120,f);tone(a,at,g*.4,70,f*.31)};
  const R={
    shot:()=>make(1.1,a=>{noise(a,0,3,70,700,12000);noise(a,0,2.6,16,60,1500);tone(a,0,1.5,15,150,46,28);noise(a,.02,.7,5,80,700);punch(a,1.7);echo(a,[.083,.3],[.171,.2],[.29,.12])}),
    hit:()=>make(.4,a=>{noise(a,0,1.6,60,300,2600);tone(a,0,.8,34,190,90);tone(a,.012,.5,30,1960);tone(a,.012,.3,36,3010)}),
    hurt:()=>make(.9,a=>{tone(a,0,1.5,9,120,52,20);noise(a,0,1.8,22,60,900);punch(a,1.6);tone(a,.03,.07,3.2,2900)}),
    empty:()=>make(.22,a=>{click(a,0,.8);click(a,.055,.45,2100)}),
    reload:()=>make(1,a=>{click(a,0,.6,1700);noise(a,.03,.35,18,500,3500);click(a,.3,1,1300);tone(a,.3,.5,50,140);noise(a,.52,.8,14,900,5200,.05);click(a,.68,1.1,2300)}),
    heart:()=>make(.6,a=>{for(const [t,g] of [[0,1],[.2,.75]]){tone(a,t,g,17,88,52);tone(a,t,g*.6,26,240,150);noise(a,t,g*1.3,38,120,700)}punch(a,1.6)}),   // small speakers can't play the deep part, so it has a knock too
    knockout:()=>make(1.5,a=>{tone(a,0,1.5,3.6,95,36,7);noise(a,0,1.6,9,40,700);punch(a,1.5);for(const [f,g] of [[523,.16],[784,.12],[1046,.08]])tone(a,.1,g,3.2,f)}),
    down:()=>make(1.6,a=>{tone(a,0,1.2,2.6,170,38,2.4);noise(a,0,1,7,40,600);noise(a,.35,1.2,14,50,400);tone(a,0,.35,3,510,150,2.4);punch(a,1.4)}),
    revive:()=>make(1.2,a=>{noise(a,0,.9,2.2,500,3200,.55);tone(a,.5,.5,5,196,392,9);tone(a,.6,.35,4,587)}),
    pickup:()=>make(1,a=>{for(const [t,f] of [[0,659],[.11,988]]){tone(a,t,.6,6,f);tone(a,t,.22,9,f*2.76);tone(a,t,.1,14,f*5.4)}}),
    tick:()=>make(.12,a=>click(a,0,.7,1500)),
  };
  const LEVEL={shot:.8,hit:.75,hurt:.95,empty:.5,reload:.6,heart:.9,knockout:.85,down:.85,revive:.6,pickup:.6,tick:.45};
  let ac,out;const buf={};
  return{
    raw:R,names:Object.keys(R),
    // Must be called from a tap. "playback" is what keeps sound on when the iPhone's silent switch is set.
    start(){
      try{if(navigator.audioSession)navigator.audioSession.type='playback'}catch{}
      if(ac)return ac.resume();
      ac=new (window.AudioContext||window.webkitAudioContext)();
      out=ac.createDynamicsCompressor();out.threshold.value=-10;out.ratio.value=5;out.connect(ac.destination);
      for(const n in R){const d=R[n](),b=ac.createBuffer(1,d.length,SR);b.getChannelData(0).set(d);buf[n]=b}
      ac.resume();
    },
    wake(){ac?.resume().catch(()=>{})},
    play(n,g=1){if(!ac||!buf[n])return;const s=ac.createBufferSource(),v=ac.createGain();s.buffer=buf[n];s.playbackRate.value=.97+Math.random()*.06;v.gain.value=LEVEL[n]*g;s.connect(v).connect(out);s.start();Sound.last=n;Sound.count=(Sound.count||0)+1},
  };
})();
if(typeof module!=='undefined')module.exports=Sound;
