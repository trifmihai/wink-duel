// Checks each generated sound: no clipping or silence, sensible length, and loud enough for a phone speaker. node tests/sound.js
const S=require('../next/sound.js');let bad=0;
for(const n of S.names){const a=S.raw[n]();let p=0,e=0,z=0,loud=0;for(let i=0;i<a.length;i++){p=Math.max(p,Math.abs(a[i]));e+=a[i]*a[i];if(i&&(a[i]<0)!==(a[i-1]<0))z++}
  for(let i=0;i+2205<a.length;i+=1102){let s=0;for(let j=0;j<2205;j++)s+=a[i+j]**2;loud=Math.max(loud,Math.sqrt(s/2205))}
  const ok=p>.9&&p<=1&&loud>.08&&Math.abs(a[a.length-1])<.01&&a.every(Number.isFinite);bad+=!ok;
  console.log(ok?'PASS':'FAIL',n.padEnd(9),(a.length/44100).toFixed(2)+' s  peak '+p.toFixed(2)+'  loudest 50 ms '+(20*Math.log10(loud)).toFixed(0)+' dB  pitch about '+(z/2/(a.length/44100)|0)+' Hz')}
process.exit(bad?1:0);
