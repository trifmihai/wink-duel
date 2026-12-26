// Gives every picture of a recorded clip its time on the two phones' shared clock.
// Each video picture is matched with the tiny copies the page kept while filming, whose exact times are in the log.
const {execFileSync}=require('child_process');
const run=(...a)=>execFileSync('ffmpeg',['-v','error',...a],{maxBuffer:1<<30,stdio:['ignore','pipe','ignore']});
function align(file,log){
  const pts=execFileSync('ffprobe',['-v','error','-select_streams','v','-show_entries','frame=pts_time','-of','csv=p=0',file]).toString().match(/[\d.]+/g).map(v=>v*1000);
  const w=10,h=18,n=w*h,raw=run('-i',file,'-vf',`scale=${w}:${h}:flags=area,format=gray`,'-fps_mode','passthrough','-f','rawvideo','-'),N=Math.min(pts.length,raw.length/n|0),L=log.frames.map(f=>[f[0],Buffer.from(f[3],'base64')]);
  const diff=(a,b,i,j)=>{let s=0;for(let k=0;k<n;k++)s+=Math.abs(a[i+k]-b[j+k]);return s/n};
  // Try start times around the logged one; the best is where moving pictures agree.
  const cost=s=>{let c=0,m=0,j=0;for(let i=0;i<N;i+=2){const t=s+pts[i];while(j<L.length-1&&Math.abs(L[j+1][0]-t)<=Math.abs(L[j][0]-t))j++;if(Math.abs(L[j][0]-t)<60){c+=diff(raw,L[j][1],i*n,0);m++}}return m>N/4?c/m:1e9};
  let best=[1e9,log.started??log.at],worst=0;for(let d=-300;d<=300;d+=8){const c=cost((log.started??log.at)+d);if(c<best[0])best=[c,(log.started??log.at)+d];if(c<1e9)worst=Math.max(worst,c)}
  return{t:pts.slice(0,N).map(p=>p+best[1]),shift:best[1]-(log.started??log.at),fit:best[0],worst,sure:worst>best[0]*1.3+.3};
}
module.exports={align,run};
