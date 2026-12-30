// Turns the web game's calculated sounds into sound files for the app, with the same room echo. Usage: node sounds.js out-folder
const fs=require('fs'),path=require('path'),Sound=require('../next/sound.js'),SR=44100,out=process.argv[2];fs.mkdirSync(out,{recursive:true});
const WET={shot:.5,far:.9,casing:.35,knockout:.6,whiz:.4,crack:.12,reload:.22,empty:.25,pickup:.2,tick:.3};
let seed=11;const rnd=()=>(seed=(seed*16807)%2147483647)/1073741823.5-1;
// The echo of a concrete room: a few early reflections, then a tail that loses its brightness.
const N=1<<17,echo=(()=>{const n=SR*.95|0,d=new Float64Array(N);let l=0;for(let i=0;i<n;i++){const t=i/SR;l+=(.5*Math.exp(-t*4)+.05)*(rnd()-l);d[i]=t<.012?0:l*Math.exp(-t*6.2)*.55}
  for(const [t,g] of [[.013,.5],[.021,-.38],[.034,.3],[.047,-.22],[.068,.17]])d[t*SR|0]+=g;return d})();
function fft(re,im,back){const n=re.length;for(let i=1,j=0;i<n;i++){let b=n>>1;for(;j&b;b>>=1)j^=b;j^=b;if(i<j){[re[i],re[j]]=[re[j],re[i]];[im[i],im[j]]=[im[j],im[i]]}}
  for(let len=2;len<=n;len<<=1){const a=2*Math.PI/len*(back?1:-1),cr=Math.cos(a),ci=Math.sin(a),h=len/2;for(let i=0;i<n;i+=len){let wr=1,wi=0;for(let k=0;k<h;k++){const p=i+k,q=p+h,xr=re[q]*wr-im[q]*wi,xi=re[q]*wi+im[q]*wr;re[q]=re[p]-xr;im[q]=im[p]-xi;re[p]+=xr;im[p]+=xi;const t=wr*cr-wi*ci;wi=wr*ci+wi*cr;wr=t}}}
  if(back)for(let i=0;i<n;i++){re[i]/=n;im[i]/=n}}
const E=[echo.slice(),new Float64Array(N)];fft(...E);
function wet(a,g){const re=new Float64Array(N),im=new Float64Array(N);re.set(a);fft(re,im);for(let i=0;i<N;i++){const r=re[i]*E[0][i]-im[i]*E[1][i];im[i]=re[i]*E[1][i]+im[i]*E[0][i];re[i]=r}fft(re,im,true);
  const n=Math.min(N,a.length+(SR*.6|0)),o=new Float32Array(n);for(let i=0;i<n;i++)o[i]=((a[i]||0)+re[i]*.5*g)*Math.min(1,(n-i)/4000);return o}
const K=Sound.kit;
// Sounds only the app has: a flashbang, the ringing in your ears after it, and the fizz of a Copycat, which grows for exactly 1.5 seconds.
const MORE={
  flashbang(){const n=SR*1.9|0,a=new Float32Array(n);let l=0,b=0,ph=0;for(let i=0;i<n;i++){const t=i/SR,w=rnd();l+=.32*(w-l);b+=.03*(w-b);ph+=2*Math.PI*(34+95*Math.exp(-t*16))/SR;
    a[i]=Math.tanh(2.6*(w*Math.exp(-t*70)+.9*l*Math.exp(-t*13)+1.25*Math.sin(ph)*Math.exp(-t*6.5)+3.2*b*Math.exp(-t*3)))*.95*Math.min(1,(n-i)/9000)}return a},
  fizz(){const n=SR*1.5|0,a=new Float32Array(n);let l=0,h=0,s=0,c=0,d=.006;for(let i=0;i<n;i++){const t=i/SR,q=t/1.5,w=rnd();l+=.45*(w-l);h=w-l;if(Math.abs(rnd())<.0011+.004*q)c=.9;c*=.992;s+=d*((Math.abs(rnd())>.5?1:.35)-s);
    a[i]=Math.tanh(1.7*(h*(.45+.75*q)*(.5+.6*s)+c*w*.8+.16*q*Math.sin(6.28318*(900*t+500*t*t))))*Math.min(1,t/.02)*Math.min(1,(n-i)/500)*.8}return a},
  // The classes. The Assassin's rifle: a crack that hurts, a long way for the echo, and the bolt. The Tank's gun: short, low and heavy, because it fires all the time.
  sniper(){return K.make(1.7,a=>{K.noise(a,0,14,60,1800,14000,.0002);K.noise(a,.001,6,15,420,5200,.001);K.tone(a,0,1.1,12,230,70,30,.001);K.noise(a,.02,2.6,4.6,260,2400,.008);K.punch(a,2.6);K.noise(a,.21,.34,10,350,2600,.012);K.part(a,.46,.12,1500);K.part(a,.63,.14,1150)})},
  heavy(){return K.make(.85,a=>{K.noise(a,0,5,70,500,5600,.0004);K.noise(a,.001,6,24,130,1300,.001);K.tone(a,0,3,17,260,88,26,.001);K.punch(a,4.2);K.metal(a,.012,.05,430,17);K.part(a,.075,.16,760)})},
  // Reloading, in three sounds nobody can mix up: the slide locks open on an empty weapon, the magazine goes out and the next one in, and the bullets that follow.
  lock(){return K.make(.5,a=>{K.part(a,0,1.2,1500);K.metal(a,.002,.3,2300,14);K.part(a,.09,.9,1050);K.metal(a,.092,.2,1700,18)})},
  magazine(){return K.make(.75,a=>{K.part(a,0,.7,1250);K.noise(a,.05,.9,15,350,2600,.03);K.part(a,.3,1.1,820);K.tone(a,.3,.9,38,170,95,30,.001);K.metal(a,.303,.12,1500,24)})},
  feed(){return K.make(.12,a=>{K.part(a,0,.7,1750);K.metal(a,.001,.14,2600,60)})},
  // Going dark: everything around you is pulled down and shut off.
  cloak(){return K.make(1.8,a=>{let p=[0,0,0,0],l=0,b=0;for(let i=0;i<a.length;i++){const t=i/SR,q=t/1.8,f=1500*Math.exp(-t*2.1)+95,e=Math.min(1,t/.03)*(1-q)**1.4,x=K.rnd(),c=1-Math.exp(-6.283*(f*2.2)/SR);l+=c*(x-l);b+=c*.25*(l-b);
    let s=0;for(const [j,m] of [1,1.007,1.5,2.02].entries()){p[j]+=6.283*f*m/SR;s+=Math.sin(p[j])*[.5,.45,.22,.14][j]}a[i]=((l-b)*1.9+s*.5*(.75+.25*Math.sin(6.283*(17-7*q)*t)))*e}K.noise(a,0,1.6,40,900,9000,.001);K.tone(a,.06,.9,5,120,46,8,.02)})},
  // The shield: it winds up, then stands there like a door.
  ward(){return K.make(1.5,a=>{let p=0;for(let i=0;i<SR*.32;i++){const t=i/SR,q=t/.32;p+=6.283*(85+260*q*q)/SR;a[i]+=Math.tanh(2.4*Math.sin(p))*.55*q**1.3}K.noise(a,.02,.7,7,500,4200,.26);K.noise(a,.32,4,40,200,3600,.0006);K.tone(a,.32,2.2,7,150,58,16,.001);K.metal(a,.32,.36,390,5);K.metal(a,.325,.16,585,6)})},
  block(){return K.make(.6,a=>{K.noise(a,0,2.6,90,700,6500,.0004);K.tone(a,0,1.3,24,300,130,30,.001);K.metal(a,0,.42,560,13);K.metal(a,.004,.16,835,16)})},
  shatter(){return K.make(1.4,a=>{K.noise(a,0,4,28,300,7000,.0005);K.tone(a,0,1.8,6,520,60,9,.001);K.metal(a,0,.3,390,9);for(let i=0;i<14;i++){const t=.02+(K.rnd()*.5+.5)**2*.55,g=.55*Math.exp(-t*3.4);K.noise(a,t,g*1.3,170,2400,10000,.0004);K.tone(a,t,g*.24,70,1500+K.rnd()*900,undefined,20,.0006)}})},
  ringing(){const n=SR*3.4|0,a=new Float32Array(n);for(let i=0;i<n;i++){const t=i/SR,e=Math.min(1,t/.08)*Math.exp(-t*1.25)*Math.min(1,(n-i)/9000);a[i]=e*(.5*Math.sin(6.28318*3650*t)+.22*Math.sin(6.28318*3658*t)+.12*Math.sin(6.28318*5210*t))}return a}};
const RAW={...Sound.raw,...MORE},names=[...Sound.names,...Object.keys(MORE)];WET.flashbang=.5;WET.sniper=.8;WET.heavy=.4;WET.block=.25;WET.shatter=.3;WET.lock=.3;WET.magazine=.22;WET.feed=.15;
for(const n of names){
  let a=RAW[n]();if(n==='air')a=a.slice(0,SR*3.5|0);if(WET[n])a=wet(a,WET[n]);
  let p=0;for(const v of a)p=Math.max(p,Math.abs(v));const k=p>.98?.98/p:1,b=Buffer.alloc(44+a.length*2);
  b.write('RIFF',0);b.writeUInt32LE(36+a.length*2,4);b.write('WAVEfmt ',8);b.writeUInt32LE(16,16);b.writeUInt16LE(1,20);b.writeUInt16LE(1,22);b.writeUInt32LE(SR,24);b.writeUInt32LE(SR*2,28);b.writeUInt16LE(2,32);b.writeUInt16LE(16,34);b.write('data',36);b.writeUInt32LE(a.length*2,40);
  for(let i=0;i<a.length;i++)b.writeInt16LE(Math.max(-32767,Math.min(32767,a[i]*k*32767|0)),44+i*2);
  fs.writeFileSync(path.join(out,n+'.wav'),b);
}
// What there is to pick from in the Sounds menu: every sound also deeper and higher. The first is the normal one.
const PICK=['shot','far','reload','empty','casing','whiz','hit','knockout','hurt','down','revive','hard','flashbang','ringing','crack','heart','pickup','sniper','heavy','cloak','ward','block','shatter'],options={pain:[],death:[],theirs:[]};
for(const k in options)options[k].push({id:'none',name:'None',files:[]});
for(const n of PICK){options[n]=[{id:'own',name:'Normal',files:[n]}];
  const w=fs.readFileSync(path.join(out,n+'.wav')),m=(w.length-44)/2;
  for(const [id,name,r] of [['low','Deeper',.8],['high','Higher',1.25]]){const c=Math.floor(m/r),b=Buffer.alloc(44+c*2);w.copy(b,0,0,44);b.writeUInt32LE(36+c*2,4);b.writeUInt32LE(c*2,40);
    for(let i=0;i<c;i++){const x=i*r,j=Math.min(m-1,x|0),f=x-j;b.writeInt16LE(Math.round(w.readInt16LE(44+j*2)*(1-f)+w.readInt16LE(44+Math.min(m-1,j+1)*2)*f),44+i*2)}
    fs.writeFileSync(path.join(out,n+'-'+id+'.wav'),b);options[n].push({id,name,files:[n+'-'+id]})}}
fs.writeFileSync(path.join(out,'options.json'),JSON.stringify(options));
console.log(names.length+' sounds, '+PICK.length*2+' variations');
